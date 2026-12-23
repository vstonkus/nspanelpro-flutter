import 'dart:async';

import 'package:flutter/widgets.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import 'echo.dart';
import 'light_controls.dart';

/// Tapping a light, the same on every card that shows one.
///
/// What a tap asked for is shown at once instead of after the round trip to
/// the lamp (150 ms and more on the panel). HA's answer clears it, and so
/// does the echo time without one: then the lamp did not follow.
mixin LightTap<T extends StatefulWidget> on EchoMixin<T> {
  LightControls get controls;
  int get echoMs => controls.c.intOr('echo_ms', 1500);

  bool? _asked;
  Timer? _askedTimer;

  /// The level the light had when it was last on, to fill the card to.
  double _lastLevel = 1;

  void toggleLight() {
    final s = controls.current;
    if (s == null || !controls.capabilities.available) return;
    _askedTimer?.cancel();
    _askedTimer = Timer(Duration(milliseconds: echoMs), () {
      if (mounted) setState(() => _asked = null);
    });
    // the state it now shows, not `toggle`: a second tap before the lamp has
    // answered the first would come out the wrong way round
    final want = !(_asked ?? s.isOn);
    setState(() => _asked = want);
    controls.call(want ? 'turn_on' : 'turn_off');
  }

  /// Another light took this card's place.
  void forgetTap() => _asked = null;

  /// On or off, and how bright, as the card should show it now.
  ({bool on, double level}) shownLight(HaState? s) {
    final real = s?.isOn ?? false;
    if (_asked == real) _asked = null;
    final on = _asked ?? real;
    if (real) _lastLevel = controls.entityValue(s);
    return (
      on: on,
      level: display(on && !real ? _lastLevel : controls.entityValue(s)),
    );
  }

  @override
  void dispose() {
    _askedTimer?.cancel();
    super.dispose();
  }
}
