import 'dart:async';

import 'package:flutter/widgets.dart';

/// Local value vs. incoming state.
///
/// `_local` is the value under the user's finger, or the one they just let go
/// of. For `echoMs` after a change, incoming state loses to it, so a slow
/// round-trip can never yank the fill backwards under a hand. `display()` is
/// the one place that resolves it - read values through it, never from the
/// entity directly.
mixin EchoMixin<T extends StatefulWidget> on State<T> {
  double? _local;
  Timer? _localTimer;
  bool dragging = false;

  double display(double entityValue) => _local ?? entityValue;

  /// The value now stands for something else; what was held is not it.
  void forgetLocal() {
    _localTimer?.cancel();
    if (_local != null) setState(() => _local = null);
  }

  /// During a drag: track the finger, no timers, no service calls.
  void setLocal(double v) {
    _localTimer?.cancel();
    setState(() => _local = v);
  }

  /// After a change was sent: keep showing it until HA has had time to echo.
  /// After that the card shows what is, also when the device did not follow
  /// and HA has nothing new to say.
  void holdLocal(double v, int echoMs) {
    setLocal(v);
    _localTimer = Timer(Duration(milliseconds: echoMs), () {
      if (mounted && !dragging) setState(() => _local = null);
    });
  }

  @override
  void dispose() {
    _localTimer?.cancel();
    super.dispose();
  }
}
