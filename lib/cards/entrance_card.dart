import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../util/icons.dart';
import 'entrance_scene.dart';
import 'env.dart';
import 'room_card.dart';

/// `custom:nspanel-entrance-card`: the way in and out on one screen. A picture
/// of the garage and the gate as they stand, their buttons, a row of lights,
/// a mode, a "leaving" script, and whether the windows and doors are shut.
class EntranceCard extends StatelessWidget {
  const EntranceCard({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final garage = _part(config, 'garage'), gate = _part(config, 'gate');
    final mode = _part(config, 'mode'), leave = _part(config, 'leave');
    final lights = config.maps('lights').take(4).toList();
    final openings = config.maps('openings').take(6).toList();
    final alone = config['height'] is! num;
    final lightMode = _part(config, 'light_mode');
    final gateButtons = [
      for (final b in gate?.maps('buttons').take(3) ?? const <CardConfig>[])
        (b, _slidesLeft(gate!)),
    ];
    Widget gateButton((CardConfig, bool) b, {bool big = false}) =>
        _GateButton(config: b.$1, env: env, left: b.$2, big: big);
    final modeTile = mode == null ? null : _ModeTile(config: mode, env: env);
    final leaveTile = leave == null
        ? null
        : _LeaveTile(config: leave, env: env);
    final lightRow = [
      if (lightMode != null)
        (3, _LightMode(config: lightMode, env: env))
      else
        for (final l in lights)
          (
            1,
            RoomLight(
              key: ValueKey(l['entity']),
              config: l,
              env: env,
              dims: l.boolOr('dim', true),
              narrow: lights.length > 3,
            ),
          ),
    ];
    final lastRow = [
      if (modeTile != null) (1, modeTile),
      if (leaveTile != null) (1, leaveTile),
      if (openings.isNotEmpty) (2, _Openings(items: openings, env: env)),
    ];
    final both = _part(config, 'both');
    final big = config.boolOr('big', false);
    final small = big || config.str('picture') == 'small';
    final List<(int, List<(int, Widget)>)> rows = big
        ? [
            (
              104,
              [
                if (garage != null)
                  (1, _DoorButton.open(config: garage, env: env, big: true)),
                if (both != null) (1, _BothButton(config: both, env: env)),
                if (gateButtons.isNotEmpty)
                  (1, gateButton(gateButtons.first, big: true)),
              ],
            ),
            (
              70,
              [
                if (garage != null) ...[
                  (1, _DoorButton.stop(config: garage, env: env)),
                  (1, _DoorButton.close(config: garage, env: env)),
                ],
                for (final b in gateButtons.skip(1)) (1, gateButton(b)),
              ],
            ),
            (74, lightRow),
            (72, lastRow),
          ]
        : [
            (
              small ? 96 : 72,
              [
                if (garage != null)
                  (1, _GarageButtons(config: garage, env: env)),
                if (gateButtons.isNotEmpty)
                  (1, _row([for (final b in gateButtons) gateButton(b)])),
              ],
            ),
            (small ? 128 : 98, lightRow),
            (small ? 104 : 76, lastRow),
          ];
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: small ? 104 : 186,
          child: _Picture(
            config: config,
            env: env,
            garage: garage,
            gate: gate,
            small: small,
            // over the margin of the page, to the edges of the screen
            bleed: alone ? Ns.gap : 0,
          ),
        ),
        for (final (height, tiles) in rows)
          if (tiles.isNotEmpty) ...[
            const SizedBox(height: _gap),
            Expanded(
              flex: height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _spaced([
                  for (final (flex, tile) in tiles)
                    Expanded(flex: flex, child: tile),
                ]),
              ),
            ),
          ],
      ],
    );
    // measured for one screen, as the room card
    final scale = MediaQuery.textScalerOf(context).scale(100) / 100;
    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale.clamp(.8, 1.15))),
      child: LayoutBuilder(
        builder: (_, box) => SizedBox(
          height: !alone || !box.maxHeight.isFinite
              ? config.numOr('height', 456)
              : box.maxHeight,
          child: body,
        ),
      ),
    );
  }

  static List<Widget> _spaced(List<Widget> tiles) => [
    for (final (i, t) in tiles.indexed) ...[
      if (i > 0) const SizedBox(width: _gap),
      t,
    ],
  ];

  static Widget _row(List<Widget> tiles) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: _spaced([for (final t in tiles) Expanded(child: t)]),
  );
}

CardConfig? _part(CardConfig c, String key) {
  final v = c[key];
  return v is Map ? v.cast<String, dynamic>() : null;
}

bool _slidesLeft(CardConfig gate) => gate.str('slides') != 'right';

// ---- what stands how -------------------------------------------------------

typedef _Stand = ({double? open, String text, bool calm});

_Stand _garageStand(HaState? s, Strings tr) {
  if (s == null || s.isBroken) {
    return (open: null, text: tr.noConnection, calm: false);
  }
  final shut = s.state == 'closed';
  final at = s.numAttr('current_position') ?? (shut ? 0 : 100);
  final open = (at / 100).clamp(0.0, 1.0);
  final word = tr.state(s.state);
  return (
    open: open,
    text: shut || open >= 1 && s.state == 'open'
        ? word
        : '$word ${(open * 100).round()}%',
    calm: shut,
  );
}

/// The gate has a sensor with words of its own; `closed` and `open` say which
/// is which. A word nobody listed is drawn ajar: not shut, for sure.
_Stand _gateStand(CardConfig gate, HaState? s, Strings tr) {
  if (s == null || s.isBroken) {
    return (open: null, text: tr.noConnection, calm: false);
  }
  bool among(String key, String usual) =>
      (gate[key] == null
              ? [usual]
              : gate[key] is List
              ? gate.listOr(key)
              : [gate[key]])
          .any((w) => '$w'.toLowerCase() == s.state.toLowerCase());
  final shut = among('closed', 'closed');
  return (
    open: shut
        ? 0
        : among('open', 'open')
        ? 1
        : .35,
    text: tr.state(s.state),
    calm: shut,
  );
}

// ---- the picture -----------------------------------------------------------

class _Picture extends StatelessWidget {
  const _Picture({
    required this.config,
    required this.env,
    required this.garage,
    required this.gate,
    required this.bleed,
    this.small = false,
  });
  final CardConfig config;
  final PanelEnv env;
  final CardConfig? garage, gate;
  final double bleed;

  /// Both next to their words, to leave the height to the buttons.
  final bool small;

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    final garageId = garage?.str('entity') ?? '';
    final gateId = gate?.str('entity') ?? '';
    final carId = garage?.str('car') ?? '';
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -bleed,
          right: -bleed,
          top: -bleed,
          bottom: 0,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(bleed > 0 ? 0 : Ns.radius),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF0B1226), Color(0xFF263456)],
                ),
              ),
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  for (final id in [garageId, gateId, carId])
                    env.states.listen(id),
                ]),
                builder: (_, _) {
                  final a = _garageStand(env.states.get(garageId), tr);
                  final b = _gateStand(
                    gate ?? const {},
                    env.states.get(gateId),
                    tr,
                  );
                  final car = env.states.get(carId)?.isOn ?? false;
                  if (small) {
                    return Padding(
                      padding: EdgeInsets.fromLTRB(bleed, bleed + 36, 6, 5),
                      child: Row(
                        children: [
                          for (final (config, id, stand, left) in [
                            (garage, garageId, a, true),
                            (gate, gateId, b, false),
                          ])
                            Expanded(
                              child: config == null
                                  ? const SizedBox()
                                  : _beside(
                                      config.titleOr(
                                        friendlyName(env.states.get(id), id),
                                      ),
                                      stand,
                                      _half(
                                        left,
                                        EntranceScene(
                                          garage: a.open,
                                          gate: b.open,
                                          gateLeft: _slidesLeft(
                                            gate ?? const {},
                                          ),
                                          car: car,
                                        ),
                                      ),
                                    ),
                            ),
                        ],
                      ),
                    );
                  }
                  return Column(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FittedBox(
                            fit: BoxFit.fitWidth,
                            alignment: Alignment.bottomCenter,
                            child: EntranceScene(
                              garage: a.open,
                              gate: b.open,
                              gateLeft: _slidesLeft(gate ?? const {}),
                              car: car,
                            ),
                          ),
                        ),
                      ),
                      Container(
                        height: 32,
                        color: const Color(0xFF141A22),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: garage == null
                                  ? const SizedBox()
                                  : _label(
                                      garage!.titleOr(
                                        friendlyName(
                                          env.states.get(garageId),
                                          garageId,
                                        ),
                                      ),
                                      a,
                                    ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: gate == null
                                  ? const SizedBox()
                                  : _label(
                                      gate!.titleOr(
                                        friendlyName(
                                          env.states.get(gateId),
                                          gateId,
                                        ),
                                      ),
                                      b,
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        if (garage != null)
          Positioned.fill(
            top: 38,
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: .5,
              child: GestureDetector(
                key: const ValueKey('garage'),
                behavior: HitTestBehavior.opaque,
                onTap: () => _openGarage(context, garage!, env),
                onLongPress: () => _openGarage(context, garage!, env),
              ),
            ),
          ),
        SizedBox(
          height: 34,
          child: RoomHeader(
            config: config,
            env: env,
            trailing: config.str('battery') == null
                ? null
                : _Battery(entity: config.str('battery')!, env: env),
          ),
        ),
      ],
    );
  }

  /// The garage, or the gate, cut out of the picture of both.
  static Widget _half(bool left, Widget scene) => SizedBox(
    width: 108,
    child: FittedBox(
      alignment: Alignment.bottomCenter,
      child: ClipRect(
        child: Align(
          alignment: left ? Alignment.bottomLeft : Alignment.bottomRight,
          widthFactor: left ? 222 / 480 : 232 / 480,
          heightFactor: left ? 1 : 82 / 122,
          child: scene,
        ),
      ),
    ),
  );

  static Widget _beside(String name, _Stand s, Widget picture) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      picture,
      const SizedBox(width: 8),
      Expanded(
        child: Align(
          alignment: Alignment.centerLeft,
          child: _label(name, s, lines: true),
        ),
      ),
    ],
  );

  static Widget _label(String name, _Stand s, {bool lines = false}) =>
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(
            text: lines ? '$name\n' : '$name ',
            children: [
              TextSpan(
                text: s.text,
                style: TextStyle(
                  color: s.open == null
                      ? Ns.danger
                      : s.calm
                      ? Ns.mint
                      : entranceWarn,
                ),
              ),
            ],
          ),
          maxLines: lines ? 2 : 1,
          style: const TextStyle(
            color: Ns.text,
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            fontFeatures: Ns.tabular,
          ),
        ),
      );
}

/// The car's battery.
class _Battery extends StatelessWidget {
  const _Battery({required this.entity, required this.env});
  final String entity;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<HaState?>(
    valueListenable: env.states.listen(entity),
    builder: (_, s, _) {
      final v = s?.numeric?.toDouble().clamp(0.0, 100.0);
      final color = v == null
          ? Ns.muted
          : v < 15
          ? Ns.danger
          : v < 30
          ? entranceWarn
          : Ns.mint;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 12),
          Icon(MdiIcons.carElectric, size: 25, color: color),
          const SizedBox(width: 7),
          Container(
            width: 44,
            height: 17,
            padding: const EdgeInsets.all(2),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: const Color(0xFF5B6472), width: 2),
            ),
            child: FractionallySizedBox(
              widthFactor: (v ?? 0) / 100,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            v == null ? '—' : '${v.round()}%',
            style: const TextStyle(
              color: Ns.text,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              fontFeatures: Ns.tabular,
            ),
          ),
        ],
      );
    },
  );
}

// ---- buttons ---------------------------------------------------------------

/// A button that sends one command. What became of it stands in the button for
/// a moment.
class _Press extends StatefulWidget {
  const _Press({
    super.key,
    required this.icon,
    required this.label,
    required this.run,
    this.showLabel = true,
    this.enabled = true,
    this.selected = false,
    this.sayDone = true,
    this.color = Ns.surface2,
    this.iconColor,
    this.note,
    this.iconSize = 28,
    this.labelSize = 15.5,
    this.selectedColor = entranceWarn,
  });
  final IconData icon;
  final String label;

  /// Whether Home Assistant took it.
  final Future<bool> Function() run;
  final bool showLabel, enabled, selected, sayDone;
  final Color color;
  final Color? iconColor;
  final String? note;
  final double iconSize, labelSize;
  final Color selectedColor;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  String? _says;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _say(String text) {
    if (!mounted) return;
    _timer?.cancel();
    setState(() => _says = text);
    _timer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _says = null);
    });
  }

  Future<void> _run() async {
    HapticFeedback.mediumImpact();
    final tr = L.of(context);
    final ok = await widget.run();
    if (!ok) {
      _say(tr.scriptFailed);
    } else if (widget.sayDone) {
      _say(tr.scriptDone);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.selected ? Ns.ground : Ns.text;
    final says = _says, word = says ?? (widget.showLabel ? widget.label : null);
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? _run : null,
        child: Opacity(
          opacity: widget.enabled ? 1 : .45,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
            decoration: BoxDecoration(
              color: widget.selected ? widget.selectedColor : widget.color,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.icon,
                      size: widget.iconSize,
                      color: widget.selected ? fg : widget.iconColor ?? fg,
                    ),
                    if (word != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        word,
                        style: TextStyle(
                          color: fg,
                          fontSize: widget.labelSize,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    if (widget.note != null && says == null)
                      Text(
                        widget.note!,
                        style: TextStyle(
                          color: widget.selected ? fg : Ns.muted,
                          fontSize: 13.5,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Starts what an entity is for: a script runs, a button is pressed, anything
/// else goes on or off.
Future<bool> _start(PanelEnv env, String entity) {
  final dot = entity.indexOf('.');
  if (dot < 1) return Future.value(false);
  return switch (entity.substring(0, dot)) {
    // by its own name, so the answer comes once it has run
    'script' => env.conn.callService('script', entity.substring(dot + 1)),
    final d && ('button' || 'input_button') => env.conn.callService(
      d,
      'press',
      {'entity_id': entity},
    ),
    _ => env.conn.callService('homeassistant', 'toggle', {'entity_id': entity}),
  };
}

/// One command to the garage door; orange while the door goes that way.
class _DoorButton extends StatelessWidget {
  const _DoorButton.open({
    required this.config,
    required this.env,
    this.showLabel = true,
    this.big = false,
    this.all = false,
  }) : service = 'open_cover',
       moving = 'opening';
  const _DoorButton.stop({
    required this.config,
    required this.env,
    this.showLabel = true,
  }) : service = 'stop_cover',
       moving = null,
       all = false,
       big = false;
  const _DoorButton.close({
    required this.config,
    required this.env,
    this.showLabel = true,
  }) : service = 'close_cover',
       moving = 'closing',
       all = false,
       big = false;
  final String service;
  final String? moving;
  final CardConfig config;
  final PanelEnv env;
  final bool showLabel;

  /// Large, and named after the door.
  final bool big;

  /// All the way, whatever `open_to` says.
  final bool all;

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context), id = config.str('entity') ?? '';
    final to = service == 'open_cover' && !all && config['open_to'] is num
        ? config.numOr('open_to', 100).round()
        : null;
    // asked for its height, a door that is open further would come down
    bool enough(HaState s) =>
        to != null &&
        s.state != 'closing' &&
        (s.numAttr('current_position') ?? 0) >= to;
    return ValueListenableBuilder<HaState?>(
      valueListenable: env.states.listen(id),
      builder: (_, s, _) => _Press(
        key: ValueKey(service),
        icon: switch (service) {
          'open_cover' => MdiIcons.arrowUp,
          'close_cover' => MdiIcons.arrowDown,
          _ => MdiIcons.stop,
        },
        label: big
            ? config.titleOr(friendlyName(s, id))
            : switch (service) {
                'open_cover' => tr.coverOpen,
                'close_cover' => tr.coverClose,
                _ => tr.coverStop,
              },
        showLabel: showLabel,
        enabled: s != null && !s.isBroken && !enough(s),
        selected: moving != null && s?.state == moving,
        sayDone: false,
        iconSize: big ? _bigIcon : 30,
        labelSize: big ? _bigLabel : 15.5,
        run: () => to == null
            ? env.conn.callService('cover', service, {'entity_id': id})
            : env.conn.callService('cover', 'set_cover_position', {
                'entity_id': id,
                'position': to,
              }),
      ),
    );
  }
}

const _bigIcon = 46.0, _bigLabel = 19.0;

class _GarageButtons extends StatelessWidget {
  const _GarageButtons({
    required this.config,
    required this.env,
    this.page = false,
  });
  final CardConfig config;
  final PanelEnv env;

  /// On the garage's own page: under each other, with words.
  final bool page;

  @override
  Widget build(BuildContext context) {
    final gap = SizedBox.square(dimension: page ? 9 : 7);
    return Flex(
      direction: page ? Axis.vertical : Axis.horizontal,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _DoorButton.open(
            config: config,
            env: env,
            showLabel: page,
            all: page,
          ),
        ),
        gap,
        Expanded(
          child: _DoorButton.stop(config: config, env: env, showLabel: page),
        ),
        gap,
        Expanded(
          child: _DoorButton.close(config: config, env: env, showLabel: page),
        ),
      ],
    );
  }
}

/// A light a motion sensor runs, or a person: three positions, one press. By
/// hand the automation is off, so nobody works in the dark after two minutes.
class _LightMode extends StatelessWidget {
  const _LightMode({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    final light = config.str('entity') ?? '';
    final automation = config.str('automation') ?? '';
    final script = config.str('auto');
    Future<bool> automatic() => script == null
        ? env.conn.callService('automation', 'turn_on', {
            'entity_id': automation,
          })
        // turn_on does not wait: the script may run for minutes
        : env.conn.callService('script', 'turn_on', {'entity_id': script});
    // the automation first, or it could still switch the light off
    Future<bool> byHand(String service) async =>
        await env.conn.callService('automation', 'turn_off', {
          'entity_id': automation,
        }) &&
        await env.conn.callService('light', service, {'entity_id': light});
    return ListenableBuilder(
      listenable: Listenable.merge([
        env.states.listen(light),
        env.states.listen(automation),
      ]),
      builder: (_, _) {
        final l = env.states.get(light), a = env.states.get(automation);
        final there = a != null && !a.isBroken;
        final lit = l != null && !l.isBroken;
        Widget part(
          IconData icon,
          String label,
          bool selected,
          Color color,
          Future<bool> Function() run, {
          bool enabled = true,
        }) => _Press(
          icon: icon,
          label: label,
          enabled: there && enabled,
          selected: there && selected,
          selectedColor: color,
          sayDone: false,
          run: run,
        );
        // one switch in one frame, as only one of them can be
        return Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Ns.surface,
            borderRadius: BorderRadius.circular(22),
          ),
          child: EntranceCard._row([
            part(
              MdiIcons.motionSensor,
              tr.lightAuto,
              there && a.isOn,
              Ns.mint,
              automatic,
            ),
            part(
              MdiIcons.lightbulbOn,
              tr.lightOn,
              there && !a.isOn && lit && l.isOn,
              entranceWarn,
              () => byHand('turn_on'),
              enabled: lit,
            ),
            part(
              MdiIcons.lightbulbOff,
              tr.lightOff,
              there && !a.isOn && lit && !l.isOn,
              const Color(0xFFC9D1DA),
              () => byHand('turn_off'),
              enabled: lit,
            ),
          ]),
        );
      },
    );
  }
}

/// Any entity that is started, dimmed while Home Assistant cannot.
class _Starter extends StatelessWidget {
  const _Starter({
    required this.config,
    required this.env,
    required this.icon,
    this.color = Ns.surface2,
    this.iconColor,
    this.big = false,
  });
  final CardConfig config;
  final PanelEnv env;
  final bool big;
  final IconData icon;
  final Color color;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final id = config.str('entity') ?? '';
    final momentary = const {
      'script',
      'button',
      'input_button',
      'scene',
    }.contains(id.split('.').first);
    return ValueListenableBuilder<HaState?>(
      valueListenable: env.states.listen(id),
      builder: (_, s, _) => _Press(
        icon: mdi(config.str('icon'), icon),
        label: config.titleOr(friendlyName(s, id)),
        // a button never pressed is `unknown`, and works
        enabled: s != null && s.state != 'unavailable',
        selected: !momentary && s?.state == 'on',
        sayDone: momentary,
        color: color,
        iconColor: iconColor,
        iconSize: big ? _bigIcon : 28,
        labelSize: big ? _bigLabel : 15.5,
        run: () => _start(env, id),
      ),
    );
  }
}

class _GateButton extends StatelessWidget {
  const _GateButton({
    required this.config,
    required this.env,
    required this.left,
    this.big = false,
  });
  final CardConfig config;
  final PanelEnv env;
  final bool left, big;

  @override
  Widget build(BuildContext context) => _Starter(
    config: config,
    env: env,
    icon: left ? MdiIcons.gateArrowLeft : MdiIcons.gateArrowRight,
    big: big,
  );
}

/// Garage and gate in one press, for driving out.
class _BothButton extends StatelessWidget {
  const _BothButton({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) => _Starter(
    config: config,
    env: env,
    icon: MdiIcons.carArrowRight,
    color: const Color(0xFF1E4A6B),
    big: true,
  );
}

class _LeaveTile extends StatelessWidget {
  const _LeaveTile({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) => _Starter(
    config: config,
    env: env,
    icon: MdiIcons.exitRun,
    color: Ns.surface,
    iconColor: Ns.sky,
  );
}

/// On is loud: a mode that lets people in is not to be overlooked.
class _ModeTile extends StatelessWidget {
  const _ModeTile({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context), id = config.str('entity') ?? '';
    return ValueListenableBuilder<HaState?>(
      valueListenable: env.states.listen(id),
      builder: (_, s, _) {
        final there = s != null && !s.isBroken, on = there && s.isOn;
        return _Press(
          icon: on
              ? mdi(config.str('icon'), MdiIcons.doorOpen)
              : mdi(config.str('icon_off'), MdiIcons.doorClosedLock),
          label: config.titleOr(friendlyName(s, id)),
          note: !there
              ? tr.noConnection
              : on
              ? tr.on.toUpperCase()
              : tr.off,
          enabled: there,
          selected: on,
          sayDone: false,
          color: Ns.surface,
          iconColor: Ns.muted,
          iconSize: 26,
          // by name, not toggle: what is asked is what the finger saw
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

// ---- windows and doors -----------------------------------------------------

class _Openings extends StatelessWidget {
  const _Openings({required this.items, required this.env});
  final List<CardConfig> items;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    HaState? of(CardConfig c) => env.states.get(c.str('entity') ?? '');
    return ListenableBuilder(
      listenable: Listenable.merge([
        for (final c in items) env.states.listen(c.str('entity') ?? ''),
      ]),
      builder: (_, _) {
        final lost = items.where((c) => of(c)?.isBroken ?? true).length;
        final open = [
          for (final c in items)
            if (of(c) case final s? when s.isOn || s.state == 'open') c,
        ];
        final text = switch (open) {
          [final one] => one.titleOr(
            friendlyName(of(one), one.str('entity') ?? ''),
          ),
          [_, ...] => tr.openCount(open.length),
          _ when lost > 0 => tr.noSignal(lost),
          _ => tr.allClosed,
        };
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: Ns.surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final c in items)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: _sign(
                          c,
                          open: open.contains(c),
                          lost: of(c)?.isBroken ?? true,
                        ),
                      ),
                  ],
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  text,
                  maxLines: 1,
                  style: TextStyle(
                    color: open.isNotEmpty ? entranceWarn : Ns.muted,
                    fontSize: 15,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sign(CardConfig c, {required bool open, required bool lost}) {
    final window = c.str('kind') == 'window';
    final icon = window
        ? (open ? MdiIcons.windowOpenVariant : MdiIcons.windowClosedVariant)
        : (open ? MdiIcons.doorOpen : MdiIcons.doorClosed);
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: open ? entranceWarn : null,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        icon,
        size: 22,
        color: open
            ? Ns.ground
            : lost
            ? Ns.muted.withValues(alpha: .5)
            : Ns.mint,
      ),
    );
  }
}

// ---- the garage's page -----------------------------------------------------

void _openGarage(BuildContext context, CardConfig garage, PanelEnv env) {
  HapticFeedback.lightImpact();
  showControlSheetBuilder(context, (_) => _GaragePage(garage, env));
}

class _GaragePage extends StatelessWidget {
  const _GaragePage(this.config, this.env);
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context), id = config.str('entity') ?? '';
    final car = config.str('car') ?? '';
    final more = config.maps('buttons').take(3).toList();
    return ListenableBuilder(
      listenable: Listenable.merge([
        env.states.listen(id),
        env.states.listen(car),
      ]),
      builder: (_, _) {
        final s = env.states.get(id), stand = _garageStand(s, tr);
        return ControlSheet(
          title: config.titleOr(friendlyName(s, id)),
          state: stand.text,
          value: 0,
          showLevel: false,
          accent: stand.calm ? Ns.mint : entranceWarn,
          fromTop: false,
          step: 1,
          actions: const [],
          detail: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Opacity(
                          opacity: stand.open == null ? .35 : 1,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: GarageDoor(
                              open: stand.open ?? 0,
                              car: env.states.get(car)?.isOn ?? false,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _GarageButtons(
                          config: config,
                          env: env,
                          page: true,
                        ),
                      ),
                    ],
                  ),
                ),
                if (more.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 80,
                    child: EntranceCard._row([
                      for (final b in more)
                        _Starter(
                          config: b,
                          env: env,
                          icon: MdiIcons.gestureTapButton,
                        ),
                    ]),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
