import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'states.dart';
import 'transport.dart';

enum HaStatus { connecting, online, offline, authFailed }

typedef TransportFactory = Future<HaTransport> Function();

/// The Home Assistant websocket, and nothing else.
///
/// Auth handshake, a `subscribe_entities` for exactly the entities the panel
/// looks at, call_service, and generic subscribeMessage for the weather
/// forecast. Reconnects with backoff.
class HaConnection {
  HaConnection({
    required this.transportFactory,
    required this.token,
    required this.states,
  }) {
    states.onWanted = _entitiesWanted;
  }

  final TransportFactory transportFactory;
  final String token;
  final HaStates states;

  final ValueNotifier<HaStatus> status = ValueNotifier(HaStatus.connecting);

  /// Called after every successful auth, so the app can (re)load the
  /// dashboard config on each reconnect. It does not wait for the states:
  /// the two are asked for at the same time.
  void Function()? onReady;

  HaTransport? _t;
  StreamSubscription<String>? _listen;
  int _id = 1;
  final _pending = <int, Completer<dynamic>>{};
  final _subs = <int, void Function(dynamic)>{};

  /// Counts successful connections. Subscriptions do not survive a socket,
  /// so anything that subscribes once per connection compares against this.
  int generation = 0;
  Duration _backoff = const Duration(seconds: 1);
  Timer? _retryTimer;
  bool _closed = false;
  bool _authed = false;

  bool get isOnline => _authed;

  Future<void> start() => _connect();

  Future<void> dispose() async {
    _closed = true;
    _retryTimer?.cancel();
    await _listen?.cancel();
    await _t?.close();
    _failPending();
  }

  Future<void> _connect() async {
    if (_closed) return;
    status.value = HaStatus.connecting;
    try {
      _t = await transportFactory();
    } catch (_) {
      _retry();
      return;
    }
    _listen = _t!.messages.listen(
      _onMessage,
      onDone: () {
        if (!_closed) _retry();
      },
      onError: (_) {
        if (!_closed) _retry();
      },
    );
  }

  void _failPending() {
    for (final c in _pending.values) {
      if (!c.isCompleted) c.completeError(StateError('socket closed'));
    }
    _pending.clear();
    _subs.clear();
    _awaitingFirst.clear();
    _subscribed.clear();
  }

  void _retry() {
    _authed = false;
    status.value = HaStatus.offline;
    _failPending();
    _retryTimer?.cancel();
    // Back off, but never so far that a panel left overnight takes minutes to
    // notice HA came back.
    _retryTimer = Timer(_backoff, _connect);
    _backoff = Duration(milliseconds: min(_backoff.inMilliseconds * 2, 15000));
  }

  void _onMessage(String raw) {
    final dynamic msg;
    try {
      msg = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (msg is! Map) return;
    switch (msg['type']) {
      case 'auth_required':
        _t!.send(jsonEncode({'type': 'auth', 'access_token': token}));
      case 'auth_invalid':
        _closed = true;
        status.value = HaStatus.authFailed;
      case 'auth_ok':
        _authed = true;
        _backoff = const Duration(seconds: 1);
        generation++;
        _subscribed.clear();
        // entities first: they are what the cards on screen are waiting for
        _syncEntities();
        status.value = HaStatus.online;
        onReady?.call();
      case 'result':
        final c = _pending.remove(msg['id']);
        if (c == null) return;
        if (msg['success'] == true) {
          c.complete(msg['result']);
        } else {
          final err = msg['error'];
          c.completeError(
            StateError(err is Map ? '${err['message']}' : 'call failed'),
          );
        }
      case 'event':
        _subs[msg['id']]?.call(msg['event']);
    }
  }

  Future<dynamic> send(Map<String, dynamic> payload) {
    if (!_authed || _t == null) {
      return Future.error(StateError('not connected'));
    }
    final id = _id++;
    final c = Completer<dynamic>();
    _pending[id] = c;
    _t!.send(jsonEncode({'id': id, ...payload}));
    return c.future;
  }

  /// One frame for a binary handler, as HA's protocol has it: the handler
  /// id as the first byte, then the payload. An empty payload (the id alone)
  /// ends that handler's stream - for the voice pipeline, the end of speech.
  /// Dropped while offline: a run does not survive the socket anyway.
  void sendBinary(int handlerId, List<int> payload) {
    if (!_authed || _t == null) return;
    final frame = Uint8List(payload.length + 1)
      ..[0] = handlerId
      ..setRange(1, payload.length + 1, payload);
    _t!.sendBytes(frame);
  }

  /// Same shape as the frontend's connection.subscribeMessage. Resolves to an
  /// unsubscribe function.
  Future<Future<void> Function()> subscribe(
    Map<String, dynamic> payload,
    void Function(dynamic event) onEvent,
  ) {
    if (!_authed || _t == null) {
      return Future.error(StateError('not connected'));
    }
    final id = _id++;
    _subs[id] = onEvent;
    final c = Completer<dynamic>();
    _pending[id] = c;
    _t!.send(jsonEncode({'id': id, ...payload}));
    return c.future
        .then(
          (_) => () async {
            _subs.remove(id);
            try {
              await send({'type': 'unsubscribe_events', 'subscription': id});
            } catch (_) {
              // already gone; nothing to release
            }
          },
        )
        .catchError((Object e) {
          _subs.remove(id);
          throw e;
        });
  }

  /// What this socket is subscribed to already.
  final _subscribed = <String>{};
  bool _syncQueued = false;

  /// A card on a page built later asks for its entity then. Gathered for a
  /// microtask, so a page of cards is one request.
  void _entitiesWanted() {
    if (!_authed || _syncQueued) return;
    _syncQueued = true;
    scheduleMicrotask(() {
      _syncQueued = false;
      _syncEntities();
    });
  }

  /// Subscribes to the wanted entities this socket does not follow yet. HA
  /// answers with their states and then sends only what changes in them, so
  /// the rest of the house never reaches the panel.
  void _syncEntities() {
    if (!_authed) return;
    final ids = states.wanted.difference(_subscribed).toList();
    if (ids.isEmpty) return;
    _subscribed.addAll(ids);
    final of = generation;
    subscribe(
      {'type': 'subscribe_entities', 'entity_ids': ids},
      (ev) => _onEntities(ev, ids),
    ).then<void>((_) {}).catchError((Object e) {
      debugPrint('subscribe_entities failed: $e');
      // a dead socket subscribes again when it is back
      if (of == generation) _subscribed.removeAll(ids);
    });
    _awaitingFirst.add(ids);
  }

  /// Subscriptions whose first event, the states as they are, is still due.
  final _awaitingFirst = <List<String>>{};

  void _onEntities(dynamic ev, List<String> ids) {
    if (ev is! Map) return;
    final added = ev['a'], changed = ev['c'], removed = ev['r'];
    if (added is Map) {
      for (final e in added.entries) {
        if (e.value is Map) {
          states.update(
            e.key as String,
            HaState.compressed(e.key as String, e.value as Map),
          );
        }
      }
    }
    if (_awaitingFirst.remove(ids)) {
      // gone from HA while the panel was away
      for (final id in ids) {
        if (added is! Map || !added.containsKey(id)) states.update(id, null);
      }
    }
    if (changed is Map) {
      for (final e in changed.entries) {
        if (e.value is Map) states.applyDiff(e.key as String, e.value as Map);
      }
    }
    if (removed is List) {
      for (final id in removed) {
        states.update(id as String, null);
      }
    }
  }

  /// False when HA refused it (a wrong alarm code, say) or the socket is
  /// down; the reason goes to the log. Most cards fire and forget; the alarm
  /// card's keypad needs the answer.
  Future<bool> callService(
    String domain,
    String service, [
    Map<String, dynamic>? data,
  ]) async {
    try {
      await send({
        'type': 'call_service',
        'domain': domain,
        'service': service,
        'service_data': data ?? const {},
      });
      return true;
    } catch (e) {
      debugPrint('call_service $domain.$service failed: $e');
      return false;
    }
  }

  /// The id of the user whose token the panel holds, for a `user` visibility
  /// condition. Asked once per connection and only when such a condition
  /// exists; null when HA did not answer.
  Future<String?> currentUserId() {
    if (_userFor != generation || _user == null) {
      _userFor = generation;
      _user = send({'type': 'auth/current_user'})
          .then<String?>((r) => (r as Map?)?['id']?.toString())
          .catchError((Object e) {
        debugPrint('auth/current_user failed: $e');
        _userFor = -1; // ask again next time
        return null;
      });
    }
    return _user!;
  }

  Future<String?>? _user;
  int _userFor = -1;

  Future<Map<String, dynamic>> fetchLovelace(String? urlPath) async {
    final r = await send({
      'type': 'lovelace/config',
      'url_path': (urlPath == null || urlPath.isEmpty) ? null : urlPath,
      'force': false,
    });
    return (r as Map).cast<String, dynamic>();
  }
}
