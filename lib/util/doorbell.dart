import 'dart:async';

import 'package:flutter/foundation.dart';

import '../ha/states.dart';
import 'display_controller.dart';

/// Someone is at the door: rings when [entity] goes from off to on, wakes the
/// panel, and stays [ringing] for [show] or until it is dismissed.
///
/// Only a real off to on counts. The first state after a start or a
/// reconnect, and a sensor coming back from `unavailable`, are not a visitor.
class Doorbell {
  Doorbell({
    required HaStates states,
    required String entity,
    required this.show,
    required this.display,
    this.bringToFront,
  }) : _source = states.listen(entity) {
    _last = _source.value?.state;
    _source.addListener(_changed);
  }

  final Duration show;
  final DisplayController display;

  /// Another app has the screen: the panel cannot wake itself from there.
  final VoidCallback? bringToFront;

  final ringing = ValueNotifier<bool>(false);

  final ValueNotifier<HaState?> _source;
  String? _last;
  Timer? _close;

  void _changed() {
    final now = _source.value?.state;
    final before = _last;
    _last = now;
    if (before == 'off' && now == 'on') _ring();
  }

  void _ring() {
    debugPrint('doorbell: ringing');
    if (!display.foreground) bringToFront?.call();
    display.hold('doorbell');
    ringing.value = true;
    _close?.cancel();
    _close = Timer(show, () => _end(touched: false));
  }

  /// A tap on the picture.
  void dismiss() => _end(touched: true);

  void _end({required bool touched}) {
    _close?.cancel();
    if (!ringing.value) return;
    debugPrint('doorbell: closed (${touched ? 'tap' : 'time'})');
    display.release(touched: touched);
    ringing.value = false;
  }

  void dispose() {
    _close?.cancel();
    _source.removeListener(_changed);
    if (ringing.value) display.release(touched: true);
    ringing.dispose();
  }
}
