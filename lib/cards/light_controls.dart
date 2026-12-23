import 'package:flutter/material.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../ui/theme.dart';
import '../util/color.dart';
import '../l10n/strings.dart';
import 'env.dart';
import 'light_capabilities.dart';

/// Shared light policy and commands for a light card and switch-tile details.
/// Echo and gestures belong to their widgets; capability checks live here.
class LightControls {
  const LightControls(this.c, this.env);
  final CardConfig c;
  final PanelEnv env;
  String get entity => c.str('entity') ?? '';
  HaState? get current => env.states.get(entity);
  LightCapabilities get capabilities => LightCapabilities(current);

  /// The config's presets, or the default three named in [t].
  List<CardConfig> presets([Strings t = Strings.en]) => c['presets'] is List
      ? c.maps('presets')
      : !capabilities.brightness
      ? const []
      : [
          {'name': t.lightLow, 'brightness_pct': 15},
          {'name': t.lightMid, 'brightness_pct': 50},
          {'name': t.lightFull, 'brightness_pct': 100},
        ];

  double entityValue(HaState? s) {
    if (s == null || !s.isOn) return 0;
    final b = s.numAttr('brightness');
    return b == null ? 1 : (b / 255).clamp(0.0, 1.0);
  }

  /// The colour to paint the card in: the bulb's own when it has one and is
  /// on, otherwise the configured accent. An explicit accent always wins.
  Color accent(HaState? s) {
    final explicit = parseHex(c.str('accent'));
    if (explicit != null) return explicit;
    if (c.boolOr('follow_color', true) && s != null && s.isOn) {
      final own = parseHex(activeEffect(s)?.str('color'));
      if (own != null) {
        return readableTint([own.r * 255, own.g * 255, own.b * 255]);
      }
      final rgb = s.attributes['rgb_color'];
      if (rgb is List && rgb.length >= 3 && rgb.every((x) => x is num)) {
        return readableTint(rgb.cast<num>());
      }
    }
    return Ns.amber;
  }

  /// The preset whose `effect` is running now. Its `color` is what the lamp
  /// shows: `rgb_color` does not follow effects on every lamp.
  CardConfig? activeEffect(HaState? s) {
    final now = s?.isOn == true ? s!.attributes['effect'] : null;
    if (now == null) return null;
    return c.maps('presets').where((p) => p['effect'] == now).firstOrNull;
  }

  /// The config for the lamp's page. White lights that can be warm or cool
  /// get those there, inside what the lamp can do, and a slider between them
  /// when it says how warm it is; the others keep the three levels.
  CardConfig sheetConfig(Strings tr) {
    final caps = capabilities;
    if (c['presets'] is List || !caps.temperature) return c;
    CardConfig at(String name, double k) => {
      'name': name,
      'icon': 'mdi:thermometer',
      'color_temp_kelvin': kelvin(k),
    };
    return {
      ...c,
      'temperature_slider': caps.modes.contains('color_temp'),
      'presets': [
        at(tr.lightWarm, 2700),
        at(tr.lightNeutral, 4000),
        at(tr.lightCool, 6500),
      ],
    };
  }

  /// What the slider rounds to, and one press beside it.
  static const kelvinStep = 50;

  /// The warmest and the coolest this lamp can be.
  ({double lo, double hi}) get kelvinRange {
    final s = current;
    final lo = s?.numAttr('min_color_temp_kelvin')?.toDouble() ?? 2700;
    final hi = s?.numAttr('max_color_temp_kelvin')?.toDouble() ?? 6500;
    return (lo: lo, hi: hi > lo ? hi : lo + 1);
  }

  /// To the nearest step, and inside what the lamp can do.
  int kelvin(double k) {
    final (:lo, :hi) = kelvinRange;
    return ((k / kelvinStep).round() * kelvinStep).clamp(lo.ceil(), hi.floor());
  }

  /// With an `automation` that runs this light off a sensor, a hand on it
  /// turns that off first, or it would soon have it its own way.
  Future<bool> _byHand() async {
    final id = c.str('automation');
    if (id == null || env.states.get(id)?.isOn != true) return true;
    return env.conn.callService('automation', 'turn_off', {'entity_id': id});
  }

  Future<void> call(String service, [Map<String, dynamic>? data]) async {
    if (!capabilities.available || !await _byHand()) return;
    await env.conn.callService('light', service, {
      'entity_id': entity,
      ...?data,
    });
  }

  void commit(double v) {
    if (!capabilities.available || !capabilities.brightness) return;
    final pct = (v * 100).round();
    if (pct == 0) {
      call('turn_off');
    } else {
      call('turn_on', {'brightness_pct': pct});
    }
  }

  Future<void> applyPreset(CardConfig p) async {
    if (!capabilities.allowsPreset(current, p)) return;
    if (p['scene'] != null) {
      if (!await _byHand()) return;
      await env.conn.callService('scene', 'turn_on', {
        'entity_id': p['scene'],
      });
      return;
    }
    final pct = (p['brightness_pct'] as num?)?.toInt();
    if (pct == 0) {
      call('turn_off');
      return;
    }
    final data = <String, dynamic>{};
    if (pct != null) data['brightness_pct'] = pct;
    for (final k in ['color_temp_kelvin', 'rgb_color', 'effect']) {
      if (p[k] != null) data[k] = p[k];
    }
    call('turn_on', data);
  }
}
