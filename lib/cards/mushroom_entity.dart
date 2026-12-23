import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../ui/mushroom.dart';
import '../ui/theme.dart';
import '../util/color.dart';
import '../util/fmt.dart';
import '../util/icons.dart';
import 'env.dart';
import 'mushroom.dart';
import 'tap_action.dart';
import 'visible.dart';

const _switches = {'switch', 'input_boolean', 'light', 'fan'};

/// HA's `isActive`, as far as a colour goes: on, open, playing, a reading.
bool _active(HaState? s) =>
    s != null &&
    !s.isBroken &&
    !const {
      'off',
      'closed',
      'not_home',
      'idle',
      'standby',
      'paused',
      'locked',
      'disarmed',
      'docked',
    }.contains(s.state);

/// HA's own icon for a kind of entity that says nothing about itself.
String _icon(HaState? s, String entity) {
  final own = s?.attr<String>('icon');
  if (own != null) return own;
  final on = s?.state == 'on';
  if (s?.attr<String>('device_class') == null) {
    switch (entity.split('.').first) {
      case 'light':
        return 'mdi:lightbulb';
      case 'switch' || 'input_boolean':
        return on ? 'mdi:toggle-switch-variant' : 'mdi:toggle-switch-variant-off';
      case 'binary_sensor':
        return on ? 'mdi:checkbox-marked-circle' : 'mdi:radiobox-blank';
      case 'fan':
        return 'mdi:fan';
    }
  }
  return classIcon(s, entity);
}

/// A reading with its unit, or the state in words.
String _stateText(HaState? s, Strings tr) {
  if (s == null) return tr.unavailable;
  final n = s.isBroken ? null : s.numeric;
  if (n == null) return tr.state(s.state);
  final unit = s.attr<String>('unit_of_measurement') ?? '';
  return unit.isEmpty ? fmt(n) : '${fmt(n)}${unit == '%' ? '' : ' '}$unit';
}

/// What a tap or hold does; null does nothing. Without a setting of its own
/// it is [standard], which is `more-info` as in Mushroom.
VoidCallback? _run(
  BuildContext context,
  CardConfig c,
  PanelEnv env,
  String key, {
  String standard = 'more-info',
  VoidCallback? toggle,
}) {
  final entity = c.str('entity') ?? '';
  final own = c[key];
  final action = hasTapAction(own)
      ? (own as Map).cast<String, dynamic>()
      : {'action': standard};
  switch (action['action']) {
    case 'more-info':
      return detailsOf(context, c, env);
    case 'toggle':
      return toggle ?? () => runTapAction(env, entity, action);
    case 'perform-action' || 'call-service':
      return () => runTapAction(env, entity, action);
    default:
      return null;
  }
}

/// `custom:mushroom-entity-card`: any entity, its state, and what the card
/// was told to do on a tap.
class MushroomEntity extends StatefulWidget {
  const MushroomEntity({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  State<MushroomEntity> createState() => _MushroomEntityState();
}

class _MushroomEntityState extends State<MushroomEntity> {
  CardConfig get c => widget.config;
  String get entity => c.str('entity') ?? '';

  /// What a tap asked for, shown until HA has it or did not follow.
  String? _asked;
  Timer? _wait;

  @override
  void didUpdateWidget(MushroomEntity old) {
    super.didUpdateWidget(old);
    if (old.config['entity'] != c['entity']) _asked = null;
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  void _toggle() {
    final now = _asked ?? widget.env.states.get(entity)?.state;
    if (_switches.contains(entity.split('.').first)) {
      _wait?.cancel();
      _wait = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _asked = null);
      });
      setState(() => _asked = now == 'on' ? 'off' : 'on');
    }
    widget.env.conn.callService('homeassistant', 'toggle', {
      'entity_id': entity,
    });
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    return ValueListenableBuilder<HaState?>(
      valueListenable: widget.env.states.listen(entity),
      builder: (context, s, _) {
        if (_asked == s?.state) _asked = null;
        final broken = s == null || s.state == 'unavailable';
        final on = _asked == null ? _active(s) : _asked == 'on';
        return MushroomCard(
          icon: mdi(c.str('icon') ?? _icon(s, entity)),
          color: on ? mushroomColor(c.str('icon_color')) ?? Mush.blue : null,
          name: c.titleOr(friendlyName(s, entity)),
          state: _asked == null ? _stateText(s, tr) : tr.state(_asked!),
          broken: broken,
          vertical: c.str('layout') == 'vertical',
          onTap: _run(context, c, widget.env, 'tap_action', toggle: _toggle),
          onHold: _run(context, c, widget.env, 'hold_action', toggle: _toggle),
        );
      },
    );
  }
}

/// `custom:mushroom-chips-card`: small pills in a row, wrapping. The chips
/// that show or do something here are drawn (`entity`, `light`, `weather`,
/// `alarm-control-panel`, `action`, `conditional`); those for a browser
/// (`menu`, `back`, `quickbar`, `template`) are left out.
class MushroomChips extends StatelessWidget {
  const MushroomChips({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  static const _drawn = {
    'entity',
    'light',
    'weather',
    'alarm-control-panel',
    'action',
    'conditional',
  };

  @override
  Widget build(BuildContext context) {
    final chips = [
      for (final c in config.maps('chips'))
        if (_drawn.contains(c['type'])) c,
    ];
    return VisibleCards(
      cards: chips,
      env: env,
      builder: (_, shown) => Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: switch (config.str('alignment')) {
          'end' => WrapAlignment.end,
          'center' => WrapAlignment.center,
          'justify' => WrapAlignment.spaceBetween,
          _ => WrapAlignment.start,
        },
        children: [for (final i in shown) keyed(i, _chip(chips[i]))],
      ),
    );
  }

  Widget _chip(CardConfig c) {
    if (c['type'] != 'conditional') return _Chip(config: c, env: env);
    final inner = c['chip'];
    return inner is Map && _drawn.contains(inner['type'])
        ? _chip(inner.cast<String, dynamic>())
        : const SizedBox.shrink();
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) {
    final c = config, entity = c.str('entity') ?? '';
    if (c['type'] == 'action') {
      return _pill(
        context,
        icon: mdi(c.str('icon'), Icons.touch_app),
        color: mushroomColor(c.str('icon_color')),
        text: '',
        onTap: _run(context, c, env, 'tap_action', standard: 'none'),
      );
    }
    final tr = L.of(context);
    return ValueListenableBuilder<HaState?>(
      valueListenable: env.states.listen(entity),
      builder: (context, s, _) {
        final light = c['type'] == 'light';
        final weather = c['type'] == 'weather';
        final accent = mushroomColor(c.str('icon_color'));
        final degrees = s?.numAttr('temperature');
        final text = weather
            ? [
                if (c.boolOr('show_conditions', false))
                  tr.condition(s?.state ?? ''),
                if (c.boolOr('show_temperature', false) && degrees != null)
                  '${fmt(degrees, 0)} ${s?.attr<String>('temperature_unit') ?? '°'}',
              ].join(' ')
            : switch (c.str('content_info') ?? 'state') {
                'none' => '',
                'name' => c.titleOr(friendlyName(s, entity)),
                _ => _stateText(s, tr),
              };
        return _pill(
          context,
          icon: mdi(
            c.str('icon') ??
                (weather ? weatherIcons[s?.state] : null) ??
                _icon(s, entity),
          ),
          color: !_active(s)
              ? null
              : accent ?? (light ? Ns.gold : (weather ? null : Mush.blue)),
          text: text,
          onTap: _run(
            context,
            c,
            env,
            'tap_action',
            standard: light ? 'toggle' : 'more-info',
          ),
        );
      },
    );
  }

  Widget _pill(
    BuildContext context, {
    required IconData icon,
    required Color? color,
    required String text,
    required VoidCallback? onTap,
  }) {
    final k = Mush.scaleOf(context);
    final height = 40 * k;
    return Semantics(
      button: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.lightImpact();
                onTap();
              },
        child: Container(
          constraints: BoxConstraints(minHeight: height, minWidth: height),
          padding: EdgeInsets.symmetric(horizontal: 12 * k, vertical: 6),
          decoration: BoxDecoration(
            color: Ns.surface,
            borderRadius: BorderRadius.circular(height / 2),
            border: Border.all(color: Mush.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20 * k, color: color ?? Ns.muted),
              if (text.isNotEmpty) ...[
                SizedBox(width: 6 * k),
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Ns.text,
                      fontSize: 14 * k,
                      fontWeight: FontWeight.w700,
                      fontFeatures: Ns.tabular,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
