import 'dart:async';

import 'package:flutter/widgets.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../ui/mushroom.dart';
import '../util/fmt.dart';
import 'env.dart';

const climateModeIcons = {
  'off': 'mdi:power',
  'heat': 'mdi:fire',
  'cool': 'mdi:snowflake',
  'heat_cool': 'mdi:sun-snowflake-variant',
  'auto': 'mdi:thermostat-auto',
  'dry': 'mdi:water-percent',
  'fan_only': 'mdi:fan',
};

Color? climateModeColor(String? mode) => switch (mode) {
  'cool' => Mush.blue,
  'heat' => Mush.deepOrange,
  'heat_cool' || 'auto' => Mush.green,
  'dry' => Mush.orange,
  'fan_only' => Mush.teal,
  _ => null,
};

/// What a thermostat's card and its page both do. A value that was asked for
/// is shown at once and kept until HA has it, or [_wait] has passed. It has
/// nothing to dispose: its timers are short, and the last taps on plus are to
/// be sent even when the card goes away under them.
class ClimateControl extends ChangeNotifier {
  ClimateControl(this.c, this.env);
  final CardConfig c;
  final PanelEnv env;

  /// An air conditioner behind an infrared or serial bridge takes its time.
  static const _wait = Duration(seconds: 4);

  /// Taps on plus and minus are gathered into one command.
  static const _settle = Duration(milliseconds: 700);

  String get entity => c.str('entity') ?? '';
  HaState? get _state => env.states.get(entity);

  String? _mode, _fan, _preset;

  /// Counts modes and presets asked for; the last one wins.
  int _order = 0;
  double? _target;
  Timer? _modeTimer, _fanTimer, _presetTimer, _targetTimer, _sendTimer;

  String modeOf(HaState? s) {
    if (_mode == s?.state) _mode = null;
    return _mode ?? s?.state ?? 'off';
  }

  String? fanOf(HaState? s) {
    final real = s?.attr<String>('fan_mode');
    if (_fan == real) _fan = null;
    return _fan ?? real;
  }

  String? presetOf(HaState? s) {
    final real = s?.attr<String>('preset_mode');
    if (_preset == real) _preset = null;
    return _preset ?? real;
  }

  /// The presets of [wanted] this device has, in that order.
  List<String> presets(HaState? s, List<String> wanted) {
    final all = s?.attributes['preset_modes'];
    return [
      for (final p in wanted)
        if (all is List && all.contains(p)) p,
    ];
  }

  /// [on]: the mode to start it with first, for a unit that is off. A preset
  /// alone does not start every unit.
  Future<void> setPreset(String to, {String? on}) async {
    final asked = ++_order;
    _preset = to;
    _presetTimer?.cancel();
    _presetTimer = Timer(_wait, () => _forget(() => _preset = null));
    notifyListeners();
    if (on != null) {
      final started = await _setMode(on);
      // another one was picked meanwhile, or off
      if (!started || asked != _order) return;
    }
    await _call('set_preset_mode', {'preset_mode': to});
  }

  /// Null when it has no single setpoint now.
  double? targetOf(HaState? s) {
    final real = s?.numAttr('temperature');
    if (_target == real && _sendTimer == null) _target = null;
    return _target ?? real;
  }

  double step(HaState? s) {
    final v = c.numOr('step', s?.numAttr('target_temp_step') ?? .5);
    return v > 0 ? v : .5;
  }

  ({double min, double max}) range(HaState? s) {
    final min = s?.numAttr('min_temp') ?? 7;
    final max = s?.numAttr('max_temp') ?? 35;
    return (min: min, max: max > min ? max : min + 1);
  }

  bool can(String mode) {
    final all = _state?.attributes['hvac_modes'];
    return all is List && all.contains(mode);
  }

  /// The modes the card was given, else all the device has; never `off`.
  List<String> modes(HaState? s) {
    final all = (s?.attributes['hvac_modes'] as List? ?? const [])
        .whereType<String>()
        .toList();
    final own = c.listOr('hvac_modes').map((m) => '$m');
    return [
      for (final m in own.isEmpty ? all : own.where(all.contains))
        if (m != 'off') m,
    ];
  }

  Future<bool> _call(String service, Map<String, dynamic> data) =>
      env.conn.callService('climate', service, {'entity_id': entity, ...data});

  void setMode(String mode) {
    _order++;
    _setMode(mode);
  }

  Future<bool> _setMode(String mode) {
    if (mode == 'off' && _sendTimer != null) {
      // off is the last word: a setpoint sent after it starts some units again
      _sendTimer!.cancel();
      _sendTimer = null;
      _target = null;
    }
    _mode = mode;
    _modeTimer?.cancel();
    _modeTimer = Timer(_wait, () => _forget(() => _mode = null));
    final sent = _call('set_hvac_mode', {'hvac_mode': mode});
    notifyListeners();
    return sent;
  }

  /// On is the one mode the card was given. HA's own `climate.toggle` would
  /// pick one by itself, heating included. With more to choose from it is not
  /// the panel's guess either: false, and nothing was sent.
  bool toggle() {
    final s = _state;
    if (s == null || s.isBroken) return true;
    if (modeOf(s) != 'off') {
      setMode('off');
      return true;
    }
    final on = modes(s);
    if (on.length != 1) return false;
    setMode(on.single);
    return true;
  }

  /// A mode's own button: that mode, or off when it is running already.
  void press(String mode) => setMode(modeOf(_state) == mode ? 'off' : mode);

  void nextFan() {
    final s = _state;
    final all = (s?.attributes['fan_modes'] as List? ?? const [])
        .whereType<String>()
        .toList();
    if (all.isEmpty) return;
    final to = all[(all.indexOf(fanOf(s) ?? '') + 1) % all.length];
    _fan = to;
    _fanTimer?.cancel();
    _fanTimer = Timer(_wait, () => _forget(() => _fan = null));
    _call('set_fan_mode', {'fan_mode': to});
    notifyListeners();
  }

  /// To [t], rounded to what the thermostat takes. [now] skips the wait for
  /// more taps.
  void setTarget(double t, {bool now = false}) {
    final s = _state, r = range(s), by = step(s);
    _target = ((t / by).round() * by).clamp(r.min, r.max);
    _sendTimer?.cancel();
    _targetTimer?.cancel();
    if (now) {
      _send();
    } else {
      _sendTimer = Timer(_settle, _send);
    }
    notifyListeners();
  }

  /// Under a finger: shown, not sent.
  void previewTarget(double t) {
    final by = step(_state);
    _sendTimer?.cancel();
    _sendTimer = null;
    _targetTimer?.cancel();
    _targetTimer = Timer(_wait, () => _forget(() => _target = null));
    _target = (t / by).round() * by;
    notifyListeners();
  }

  void _send() {
    _sendTimer?.cancel();
    _sendTimer = null;
    _targetTimer = Timer(_wait, () => _forget(() => _target = null));
    _call('set_temperature', {'temperature': _target});
  }

  void _forget(VoidCallback what) {
    what();
    notifyListeners();
  }

  String stateText(HaState? s, Strings tr) {
    final mode = modeOf(s);
    final now = s?.numAttr('current_temperature');
    final label = tr.hvacMode(mode) ?? tr.state(mode);
    return now == null
        ? label
        : '$label - ${fmt(now, 1)} ${s?.attr<String>('temperature_unit') ?? '°C'}';
  }
}
