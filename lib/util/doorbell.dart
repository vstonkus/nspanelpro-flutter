import 'dart:async';

import 'package:flutter/foundation.dart';

import '../ha/states.dart';

/// One `doorbell` entry of setup.json.
@immutable
class DoorbellConfig {
  const DoorbellConfig({
    required this.entity,
    required this.camera,
    this.name = '',
    this.stream = '',
    this.intercom = false,
    this.script = '',
    this.scriptName = '',
    this.scriptIcon = '',
    this.sound = _defaultSound,
    this.quiet = '',
    this.show = const Duration(seconds: 30),
  });

  /// The binary_sensor that goes on when the button is pressed.
  final String entity;

  /// The stills: there at once, and all there is without a [stream].
  final String camera;

  /// A camera Home Assistant serves over WebRTC; empty for stills only.
  final String stream;
  final String name;

  /// Offer to talk, through [stream].
  final bool intercom;

  /// `script.…` behind the second button; empty for no such button.
  final String script;
  final String scriptName;
  final String scriptIcon;
  final Duration show;

  /// What the panel plays on a ring, as in an announcement; empty for silence.
  final String sound;

  /// While this entity is `on` a ring only shows the camera; empty for never.
  final String quiet;
  static const _defaultSound = 'sound:doorbell';

  bool get hasButtons => intercom || script.isNotEmpty;

  /// Null without a usable entity and camera.
  static DoorbellConfig? parse(Object? raw) {
    if (raw is! Map) return null;
    String str(String k) => raw[k]?.toString().trim() ?? '';
    String id(String k, [String domain = '']) {
      final v = str(k);
      return v.contains('.') && v.startsWith(domain) ? v : '';
    }

    final entity = id('entity');
    final stream = id('stream', 'camera.');
    final camera = id('camera', 'camera.');
    if (entity.isEmpty || (camera.isEmpty && stream.isEmpty)) return null;
    final seconds = raw['seconds'];
    final sound = switch (raw['sound']) {
      null || true => _defaultSound,
      false => '',
      // a bare name is one of the built-in sounds
      final s =>
        '$s'.contains(RegExp('[:/]')) || '$s'.trim().isEmpty
            ? '$s'.trim()
            : 'sound:${'$s'.trim()}',
    };
    return DoorbellConfig(
      entity: entity,
      camera: camera.isEmpty ? stream : camera,
      stream: stream,
      name: str('name'),
      intercom: raw['intercom'] == true && stream.isNotEmpty,
      script: id('script', 'script.'),
      scriptName: str('script_name'),
      scriptIcon: str('script_icon'),
      sound: sound,
      quiet: id('quiet'),
      show: Duration(
        seconds: (seconds is num ? seconds.round() : 30).clamp(5, 600),
      ),
    );
  }

  /// One entry or a list of them; what cannot be used is left out.
  static List<DoorbellConfig> parseAll(Object? raw) => [
    for (final e in raw is List ? raw : [raw]) ?parse(e),
  ];
}

/// Someone is at the door: [showing] is set from the moment a doorbell's
/// sensor goes from off to on, for its `seconds` or until it is dismissed. It
/// leaves the screen itself alone: waking a dark panel is up to Home Assistant.
///
/// Only a real off to on counts. The first state after a start or a
/// reconnect, and a sensor coming back from `unavailable`, are not a visitor.
///
/// A second doorbell takes the screen from the first, which then is [waiting];
/// during a conversation ([talking]) it is the second one that waits.
class Doorbells {
  Doorbells({
    required this.states,
    required List<DoorbellConfig> bells,
    this.onRing,
    this.play,
    this.stopPlaying,
  }) {
    for (final bell in bells) {
      if (bell.quiet.isNotEmpty) states.listen(bell.quiet);
      final source = states.listen(bell.entity);
      var last = source.value?.state;
      void changed() {
        final now = source.value?.state;
        final before = last;
        last = now;
        if (before == 'off' && now == 'on') _ring(bell);
      }

      source.addListener(changed);
      _unlisten.add(() => source.removeListener(changed));
    }
  }

  final HaStates states;
  final VoidCallback? onRing;

  /// Plays a sound and completes when it ended or was stopped.
  final Future<void> Function(String sound)? play;
  final Future<void> Function()? stopPlaying;

  static const _chimes = 3;
  static const _chimePause = Duration(milliseconds: 1500);
  Timer? _chimeAgain;

  /// Which ring the chime is for; null when it is quiet.
  Object? _chiming;
  Future<void>? _stopping;

  /// A few times over, until someone reacts.
  void _chime(DoorbellConfig bell) {
    hush();
    final play = this.play;
    if (bell.sound.isEmpty || play == null) return;
    if (bell.quiet.isNotEmpty && states.get(bell.quiet)?.state == 'on') {
      debugPrint('doorbell: no chime, ${bell.quiet} is on');
      return;
    }
    final ring = _chiming = Object();
    var left = _chimes;
    Future<void> once() async {
      // the player is shared: not while it is still stopping
      await _stopping;
      if (_chiming != ring) return;
      await play(bell.sound);
      if (_chiming != ring) return;
      if (--left == 0) {
        _chiming = null;
      } else {
        _chimeAgain = Timer(_chimePause, once);
      }
    }

    unawaited(once());
  }

  /// Someone noticed: no more chimes for this ring.
  void hush() {
    if (_chiming == null) return;
    _chiming = null;
    _chimeAgain?.cancel();
    _stopping = stopPlaying?.call();
  }

  final showing = ValueNotifier<DoorbellConfig?>(null);
  final waiting = ValueNotifier<DoorbellConfig?>(null);

  final _unlisten = <VoidCallback>[];
  Timer? _close;
  bool _talking = false;

  /// While true the view stays; the time starts over when it ends.
  bool get talking => _talking;
  set talking(bool on) {
    if (on == _talking) return;
    _talking = on;
    if (on) {
      hush();
      _close?.cancel();
    } else {
      touched();
    }
  }

  void _ring(DoorbellConfig bell) {
    debugPrint('doorbell: ${bell.entity} ringing');
    onRing?.call();
    // not over a conversation: whoever talks is looking at the panel
    if (!_talking) _chime(bell);
    final current = showing.value;
    if (current == null || identical(current, bell)) {
      showing.value = bell;
      touched();
    } else if (_talking) {
      waiting.value = bell;
    } else {
      _show(bell, thenWaiting: current);
    }
  }

  /// The time starts over: a ring, or a button was used.
  void touched() {
    _close?.cancel();
    final bell = showing.value;
    if (bell == null || _talking) return;
    _close = Timer(bell.show, () {
      waiting.value = null;
      dismiss();
    });
  }

  void _show(DoorbellConfig bell, {DoorbellConfig? thenWaiting}) {
    _talking = false;
    waiting.value = thenWaiting;
    showing.value = bell;
    touched();
  }

  /// To the door that waits; the one showing waits instead.
  void swap() {
    final next = waiting.value;
    if (next != null) _show(next, thenWaiting: showing.value);
  }

  /// Closes the one showing; one that waits comes next.
  void dismiss() {
    if (showing.value == null) return;
    final next = waiting.value;
    if (next != null) return _show(next);
    _close?.cancel();
    hush();
    _talking = false;
    debugPrint('doorbell: closed');
    showing.value = null;
  }

  void dispose() {
    _close?.cancel();
    hush();
    for (final u in _unlisten) {
      u();
    }
    showing.dispose();
    waiting.dispose();
  }
}
