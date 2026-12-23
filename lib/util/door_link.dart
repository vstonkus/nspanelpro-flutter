import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../ha/connection.dart';
import 'device.dart';

enum LinkState { connecting, live, ended }

/// One WebRTC connection to a camera. [state] goes to `ended` when it could
/// not be made or was lost; [close] is always needed.
abstract class DoorLink {
  ValueNotifier<LinkState> get state;

  /// The picture, once `live`.
  Widget? get picture;

  /// Opens the microphone and lets the door be heard; done once both are
  /// connected. Throws when that does not work.
  Future<void> talk();

  /// Ends [talk], also one that is still connecting; done once the
  /// microphone is free.
  Future<void> quiet();
  Future<void> close();
}

/// Opens [camera]: its picture and, with [intercom], a line to talk over that
/// stays silent both ways until [DoorLink.talk].
typedef DoorLinkOpener = DoorLink Function(
  String camera, {
  required bool intercom,
});

DoorLinkOpener haDoorLinks(HaConnection conn) =>
    (camera, {required intercom}) => _HaDoorLink(conn, camera, intercom);

/// Home Assistant passes the offer to its go2rtc; picture and sound then go
/// between the panel and go2rtc directly.
///
/// The line to talk over is part of the offer from the start: go2rtc has to
/// reconnect to the camera when one is added to a running stream, which takes
/// seconds and freezes the picture. It has no microphone on it until [talk].
class _HaDoorLink implements DoorLink {
  _HaDoorLink(this._conn, this._camera, this._intercom) {
    _connected.future.ignore();
    _limit = Timer(_connectLimit, () => _end('no connection in time'));
    unawaited(_open().catchError((Object e) => _end('$e')));
  }

  static const _connectLimit = Duration(seconds: 12);

  final HaConnection _conn;
  final String _camera;
  final bool _intercom;

  @override
  final state = ValueNotifier(LinkState.connecting);

  RTCPeerConnection? _pc;
  RTCVideoRenderer? _renderer;
  RTCRtpSender? _sender;
  MediaStreamTrack? _door;
  MediaStream? _mic;
  final _connected = Completer<void>();

  /// Counts [talk] and [quiet]: a step of an older one gives up.
  int _turn = 0;
  bool _talking = false;
  Future<void> Function()? _unsubscribe;
  Timer? _limit;
  bool _closed = false;
  bool _answered = false;
  final _early = <RTCIceCandidate>[];

  @override
  Widget? get picture =>
      _renderer == null || _closed ? null : RTCVideoView(_renderer!);

  String get _what => 'doorbell: $_camera';

  void _end(String why) {
    if (_closed || state.value == LinkState.ended) return;
    debugPrint('$_what ended: $why');
    if (!_connected.isCompleted) _connected.completeError(StateError(why));
    state.value = LinkState.ended;
  }

  void _live() {
    if (_closed || state.value != LinkState.connecting) return;
    _limit?.cancel();
    debugPrint('$_what live');
    state.value = LinkState.live;
  }

  /// [close] waits for this before it releases anything: a link can be closed
  /// while the microphone or the connection is still being opened.
  Future<void> _open() async {
    try {
      await _connect();
    } finally {
      _opened.complete();
    }
  }

  final _opened = Completer<void>();

  Future<void> _connect() async {
    final r = _renderer = RTCVideoRenderer();
    await r.initialize();
    r.onFirstFrameRendered = _live;
    if (_intercom) {
      // the call line comes up while the panel is ringing, and with the audio
      // focus it would stop that sound
      await Helper.setAndroidAudioConfiguration(
        AndroidAudioConfiguration(manageAudioFocus: false),
      );
    }
    if (_closed) return;

    final pc = _pc = await createPeerConnection({'iceServers': <Object>[]});
    // it would record as soon as the talk line is connected
    if (_intercom && !await Device.webrtcRecorder(false)) {
      // nothing is sent before talk() either way
      debugPrint('$_what: the recorder runs before the intercom button');
    }
    if (_closed) return;
    pc.onConnectionState = (s) {
      switch (s) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          if (!_connected.isCompleted) _connected.complete();
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
        case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          _end(s.name);
        default:
      }
    };
    pc.onTrack = (e) {
      if (_closed) return;
      if (e.track.kind == 'audio') {
        _door = e.track..enabled = _talking;
      } else if (e.streams.isNotEmpty) {
        _renderer?.srcObject = e.streams.first;
      }
    };
    final gathered = Completer<void>();
    pc.onIceGatheringState = (s) {
      if (s == RTCIceGatheringState.RTCIceGatheringStateComplete &&
          !gathered.isCompleted) {
        gathered.complete();
      }
    };

    final recv = RTCRtpTransceiverInit(
      direction: TransceiverDirection.RecvOnly,
    );
    await pc.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
      init: recv,
    );
    if (_intercom) {
      // two lines: the door's sound and ours are in different codecs, and
      // go2rtc answers one shared line with ours only
      final door = await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: recv,
      );
      door.receiver.track?.enabled = false;
      final ours = await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendOnly),
      );
      _sender = ours.sender;
    }
    // the plugin asks for sound too unless told not to
    await pc.setLocalDescription(
      await pc.createOffer({
        'mandatory': {
          'OfferToReceiveAudio': _intercom,
          'OfferToReceiveVideo': true,
        },
        'optional': <Object>[],
      }),
    );
    // all addresses go along in the offer; on a home network that is instant
    await gathered.future.timeout(const Duration(seconds: 1), onTimeout: () {});
    if (_closed) return;
    final offer = await pc.getLocalDescription();
    if (_closed) return;
    _unsubscribe = await _conn.subscribe({
      'type': 'camera/webrtc/offer',
      'entity_id': _camera,
      'offer': offer!.sdp,
    }, _signal);
  }

  Future<void> _signal(dynamic event) async {
    final pc = _pc;
    if (_closed || pc == null || event is! Map) return;
    try {
      switch (event['type']) {
        case 'answer':
          await pc.setRemoteDescription(
            RTCSessionDescription(event['answer'] as String, 'answer'),
          );
          _answered = true;
          for (final c in _early) {
            if (!_closed) await pc.addCandidate(c);
          }
          _early.clear();
        case 'candidate':
          final c = event['candidate'] as Map;
          final candidate = RTCIceCandidate(
            c['candidate'] as String?,
            c['sdpMid'] as String? ?? '0',
            (c['sdpMLineIndex'] as num?)?.toInt() ?? 0,
          );
          if ((candidate.candidate ?? '').isEmpty) return;
          _answered ? await pc.addCandidate(candidate) : _early.add(candidate);
        case 'error':
          _end('${event['code']}: ${event['message']}');
      }
    } catch (e) {
      _end('$e');
    }
  }

  // ---- talking ---------------------------------------------------------------

  Future<void> _steps = Future.value();

  /// One at a time: a microphone that is still opening must not end up on the
  /// line after the hang-up that came in between.
  Future<void> _step(Future<void> Function() run) {
    final done = _steps.then((_) => run());
    _steps = done.catchError((Object _) {});
    return done;
  }

  @override
  Future<void> talk() async {
    final turn = ++_turn;
    bool current() => !_closed && turn == _turn;
    await _step(() async {
      if (!current()) return;
      _mic ??= await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': false,
      });
    });
    await _connected.future;
    await _step(() async {
      if (!current()) return;
      await Device.webrtcRecorder(true);
      await _sender!.replaceTrack(_mic!.getAudioTracks().first);
      if (!current()) return;
      _talking = true;
      _door?.enabled = true;
      debugPrint('$_what talking');
    });
  }

  @override
  Future<void> quiet() {
    _turn++;
    _silence();
    return _step(_releaseMic);
  }

  /// At once, whatever the rest takes.
  void _silence() {
    _talking = false;
    _door?.enabled = false;
    for (final t in _mic?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = false;
    }
  }

  Future<void> _releaseMic() async {
    final mic = _mic;
    if (mic == null) return;
    _mic = null;
    for (final t in mic.getAudioTracks()) {
      t.enabled = false;
    }
    await _quietly(() async => _sender?.replaceTrack(null));
    await Device.webrtcRecorder(false);
    for (final t in mic.getTracks()) {
      await _quietly(t.stop);
    }
    await _quietly(mic.dispose);
    debugPrint('$_what microphone closed');
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _limit?.cancel();
    if (!_connected.isCompleted) _connected.completeError(StateError('closed'));
    await quiet();
    await _opened.future;
    await _quietly(() async => _unsubscribe?.call());
    await _quietly(() async => _renderer?.srcObject = null);
    await _quietly(() async {
      await _pc?.close();
      await _pc?.dispose();
    });
    await _quietly(() async => _renderer?.dispose());
    debugPrint('$_what closed');
  }

  Future<void> _quietly(Future<void> Function() release) async {
    try {
      await release();
    } catch (e) {
      debugPrint('$_what: closing: $e');
    }
  }
}
