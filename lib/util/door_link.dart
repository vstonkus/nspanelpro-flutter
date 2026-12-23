import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../ha/connection.dart';

enum LinkState { connecting, live, ended }

/// One WebRTC connection to a camera. [state] goes to `ended` when it could
/// not be made or was lost; [close] is always needed.
abstract class DoorLink {
  ValueNotifier<LinkState> get state;

  /// The picture, once `live`; null for a talk link.
  Widget? get picture;
  Future<void> close();
}

/// Opens [camera]: its picture, or with [talk] its sound and our microphone.
/// Two links, so that a ring alone never opens the microphone or the door's
/// speaker.
typedef DoorLinkOpener = DoorLink Function(String camera, {required bool talk});

DoorLinkOpener haDoorLinks(HaConnection conn) =>
    (camera, {required talk}) => _HaDoorLink(conn, camera, talk);

/// Home Assistant passes the offer to its go2rtc; picture and sound then go
/// between the panel and go2rtc directly.
class _HaDoorLink implements DoorLink {
  _HaDoorLink(this._conn, this._camera, this._talk) {
    _limit = Timer(_connectLimit, () => _end('no connection in time'));
    unawaited(_open().catchError((Object e) => _end('$e')));
  }

  static const _connectLimit = Duration(seconds: 12);

  final HaConnection _conn;
  final String _camera;
  final bool _talk;

  @override
  final state = ValueNotifier(LinkState.connecting);

  RTCPeerConnection? _pc;
  RTCVideoRenderer? _renderer;
  MediaStream? _mic;
  Future<void> Function()? _unsubscribe;
  Timer? _limit;
  bool _closed = false;
  bool _answered = false;
  final _early = <RTCIceCandidate>[];

  @override
  Widget? get picture =>
      _renderer == null || _closed ? null : RTCVideoView(_renderer!);

  String get _what => 'doorbell: $_camera ${_talk ? "talk" : "picture"}';

  void _end(String why) {
    if (_closed || state.value == LinkState.ended) return;
    debugPrint('$_what ended: $why');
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
    if (_talk) {
      _mic = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': false,
      });
    } else {
      final r = _renderer = RTCVideoRenderer();
      await r.initialize();
      r.onFirstFrameRendered = _live;
    }
    if (_closed) return;

    final pc = _pc = await createPeerConnection({'iceServers': <Object>[]});
    if (_closed) return;
    pc.onConnectionState = (s) {
      switch (s) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          if (_talk) _live();
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
        case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          _end(s.name);
        default:
      }
    };
    pc.onTrack = (e) {
      if (!_closed && !_talk && e.streams.isNotEmpty) {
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

    final recv = RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly);
    if (_talk) {
      // two lines: the door's sound and ours are in different codecs, and
      // go2rtc answers one shared line with ours only
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: recv,
      );
      await pc.addTransceiver(
        track: _mic!.getAudioTracks().first,
        init: RTCRtpTransceiverInit(
          direction: TransceiverDirection.SendOnly,
          streams: [_mic!],
        ),
      );
    } else {
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
        init: recv,
      );
    }
    // the plugin asks for the other kind too unless told not to, and a ring
    // would play what goes on outside
    await pc.setLocalDescription(
      await pc.createOffer({
        'mandatory': {
          'OfferToReceiveAudio': _talk,
          'OfferToReceiveVideo': !_talk,
        },
        'optional': <Object>[],
      }),
    );
    // all addresses go along in the offer; on a home network that is instant
    await gathered.future.timeout(
      const Duration(seconds: 1),
      onTimeout: () {},
    );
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

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _limit?.cancel();
    // the microphone first, whatever the rest takes
    _muteMic();
    await _opened.future;
    _muteMic();
    await _quietly(() async => _unsubscribe?.call());
    await _quietly(() async => _renderer?.srcObject = null);
    await _quietly(() async {
      await _pc?.close();
      await _pc?.dispose();
    });
    await _quietly(() async {
      for (final t in _mic?.getTracks() ?? const <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _mic?.dispose();
    });
    await _quietly(() async => _renderer?.dispose());
    debugPrint('$_what closed');
  }

  void _muteMic() {
    for (final t in _mic?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = false;
    }
  }

  Future<void> _quietly(Future<void> Function() release) async {
    try {
      await release();
    } catch (e) {
      debugPrint('$_what: closing: $e');
    }
  }
}
