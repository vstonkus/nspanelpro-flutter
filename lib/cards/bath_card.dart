import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../ui/theme.dart';
import '../util/icons.dart';
import 'entrance_scene.dart';
import 'env.dart';
import 'press.dart';
import 'room_card.dart';
import 'vacuum_page.dart';

/// `custom:nspanel-bath-card`: a bathroom on one screen. Its lights as tall
/// sliders with their sensor under them, and beside them extra ventilation
/// for a while, a towel rail and a robot vacuum. Every part can be left out.
class BathCard extends StatelessWidget {
  const BathCard({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final auto = _part('auto'), air = _part('air');
    final towels = _part('towels'), vacuum = _part('vacuum');
    final automation = auto?.str('entity');
    final lights = config.maps('lights').take(3).toList();
    final left = [
      if (lights.isNotEmpty)
        Expanded(
          flex: 326,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _spaced([
              for (final l in lights)
                Expanded(
                  child: RoomLight(
                    key: ValueKey(l['entity']),
                    config: {'automation': ?automation, ...l},
                    env: env,
                    dims: l.boolOr('dim', true),
                    narrow: lights.length > 2,
                    large: lights.length < 3,
                  ),
                ),
            ], wide: true),
          ),
        ),
      if (auto != null)
        Expanded(
          flex: 76,
          child: _AutoTile(config: auto, env: env),
        ),
    ];
    final right = [
      if (air != null)
        Expanded(
          child: _AirTile(config: air, env: env),
        ),
      if (towels != null)
        Expanded(
          child: _TowelTile(config: towels, env: env),
        ),
      if (vacuum != null)
        Expanded(
          child: VacuumTile(config: vacuum, env: env),
        ),
    ];
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 38,
          child: RoomHeader(config: config, env: env),
        ),
        const SizedBox(height: _gap),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _spaced([
              for (final side in [left, right])
                if (side.isNotEmpty)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _spaced(side),
                    ),
                  ),
            ], wide: true),
          ),
        ),
      ],
    );
    // measured for one screen, as the room card
    final scale = MediaQuery.textScalerOf(context).scale(100) / 100;
    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale.clamp(.8, 1.15))),
      child: LayoutBuilder(
        builder: (_, box) => SizedBox(
          height: config['height'] is num || !box.maxHeight.isFinite
              ? config.numOr('height', 456)
              : box.maxHeight,
          child: body,
        ),
      ),
    );
  }

  CardConfig? _part(String key) {
    final v = config[key];
    return v is Map ? v.cast<String, dynamic>() : null;
  }

  static List<Widget> _spaced(List<Widget> tiles, {bool wide = false}) => [
    for (final (i, t) in tiles.indexed) ...[
      if (i > 0) SizedBox(width: wide ? _gap : 0, height: wide ? 0 : _gap),
      t,
    ],
  ];
}

/// Whether the sensor runs the lights.
class _AutoTile extends StatelessWidget {
  const _AutoTile({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context), id = config.str('entity') ?? '';
    final script = config.str('start');
    return ValueListenableBuilder<HaState?>(
      valueListenable: env.states.listen(id),
      builder: (_, s, _) {
        final there = s != null && !s.isBroken, on = there && s.isOn;
        return Press(
          wide: true,
          icon: on ? MdiIcons.motionSensor : MdiIcons.motionSensorOff,
          iconSize: 36,
          label: config.titleOr(tr.lightAuto),
          labelSize: 17,
          note: !there
              ? tr.noConnection
              : on
              ? tr.on
              : tr.off,
          noteColor: there ? entranceWarn : Ns.muted,
          iconColor: entranceWarn,
          enabled: there,
          selected: on,
          selectedColor: Ns.mint,
          sayDone: false,
          color: Ns.surface,
          run: () => !on && script != null
              // turn_on does not wait: the script may run for minutes
              ? env.conn.callService('script', 'turn_on', {'entity_id': script})
              : env.conn.callService(
                  'automation',
                  on ? 'turn_off' : 'turn_on',
                  {'entity_id': id},
                ),
        );
      },
    );
  }
}

/// More air for a while: only from the usual mode, and back to it with a
/// second press. Home Assistant holds the timer; this shows what is left.
class _AirTile extends StatefulWidget {
  const _AirTile({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  State<_AirTile> createState() => _AirTileState();
}

class _AirTileState extends State<_AirTile> {
  Timer? _tick;

  String get _mode => widget.config.str('entity') ?? '';
  String get _timer => widget.config.str('timer') ?? '';

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  /// Minutes, counted up: 1 until the very end. Draws itself again when the
  /// number changes, and only then.
  int? _left(HaState? timer) {
    _tick?.cancel();
    if (timer?.state != 'active') return null;
    final end = DateTime.tryParse('${timer!.attributes['finishes_at']}');
    if (end == null) return null;
    final ms = end.difference(DateTime.now()).inMilliseconds;
    if (ms <= 0) return null;
    _tick = Timer(Duration(milliseconds: ms % 60000 + 50), () {
      if (mounted) setState(() {});
    });
    return (ms / 60000).ceil();
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context), c = widget.config, env = widget.env;
    final from = c.str('from') ?? 'normal', to = c.str('to') ?? 'intensive';
    return ListenableBuilder(
      listenable: Listenable.merge([
        env.states.listen(_mode),
        env.states.listen(_timer),
      ]),
      builder: (_, _) {
        final s = env.states.get(_mode), timer = env.states.get(_timer);
        final there = s != null && !s.isBroken;
        final running = there && s.state == to && timer?.state == 'active';
        final left = running ? _left(timer) : null;
        return Press(
          wide: true,
          icon: mdi(c.str('icon'), MdiIcons.fan),
          iconSize: 38,
          iconColor: Ns.sky,
          label: c.titleOr(friendlyName(s, _mode)),
          labelSize: 18,
          note: !there
              ? tr.noConnection
              : [
                  tr.climatePreset(s.state, air: true),
                  if (left != null) tr.minutes(left),
                ].join(' · '),
          // somebody else's choice is left alone
          enabled: there && (running || s.state == from),
          selected: running,
          selectedColor: Ns.sky,
          sayDone: false,
          color: Ns.surface,
          run: () => running
              ? env.conn.callService('select', 'select_option', {
                  'entity_id': _mode,
                  'option': from,
                })
              : env.conn.callService('script', 'turn_on', {
                  'entity_id': c.str('start') ?? '',
                }),
        );
      },
    );
  }
}

/// A switch; without an `entity` it says that it is still to be connected.
class _TowelTile extends StatelessWidget {
  const _TowelTile({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context), id = config.str('entity') ?? '';
    return ValueListenableBuilder<HaState?>(
      valueListenable: env.states.listen(id),
      builder: (_, s, _) {
        final there = s != null && !s.isBroken, on = there && s.isOn;
        return Press(
          wide: true,
          icon: mdi(config.str('icon'), MdiIcons.radiator),
          iconSize: 38,
          label: config.titleOr(friendlyName(s, id)),
          labelSize: 18,
          note: id.isEmpty
              ? tr.notConnected
              : !there
              ? tr.noConnection
              : on
              ? tr.on
              : tr.off,
          enabled: there,
          selected: on,
          sayDone: false,
          color: Ns.surface,
          run: () => env.conn.callService(
            'homeassistant',
            on ? 'turn_off' : 'turn_on',
            {'entity_id': id},
          ),
        );
      },
    );
  }
}
