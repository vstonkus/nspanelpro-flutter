import 'dart:async';

import 'package:flutter/foundation.dart';

import '../ha/states.dart';

/// Someone is at the door: [ringing] from the moment [entity] goes from off to
/// on, for [show] or until it is dismissed. It leaves the screen itself alone:
/// waking a dark panel is up to Home Assistant.
///
/// Only a real off to on counts. The first state after a start or a
/// reconnect, and a sensor coming back from `unavailable`, are not a visitor.
class Doorbell {
  Doorbell({
    required HaStates states,
    required String entity,
    required this.show,
    this.onRing,
  }) : _source = states.listen(entity) {
    _last = _source.value?.state;
    _source.addListener(_changed);
  }

  final Duration show;
  final VoidCallback? onRing;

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
    onRing?.call();
    ringing.value = true;
    _close?.cancel();
    _close = Timer(show, dismiss);
  }

  void dismiss() {
    _close?.cancel();
    if (!ringing.value) return;
    debugPrint('doorbell: closed');
    ringing.value = false;
  }

  void dispose() {
    _close?.cancel();
    _source.removeListener(_changed);
    ringing.dispose();
  }
}
