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
import 'press.dart';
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
    final inButtons = config.str('picture') == 'buttons';
    // both at once takes the place the other gate buttons have beside the gate
    final others = [
      for (final b in gateButtons.skip(1))
        (1, gateButton(b, big: both == null)),
    ];
    final List<(int, List<(int, Widget)>)> rows = inButtons
        ? [
            (
              both == null ? 172 : 162,
              [
                if (garage != null) (1, _GarageTile(config: garage, env: env)),
                if (both != null) (1, _BothButton(config: both, env: env)),
                if (gate != null) (1, _GateTile(config: gate, env: env)),
                if (both == null) ...others,
              ],
            ),
            if (both == null) ...[
              (128, lightRow),
              (102, lastRow),
            ] else ...[
              (
                84,
                [
                  ...others,
                  if (leaveTile != null) (1, leaveTile),
                  if (modeTile != null) (1, modeTile),
                ],
              ),
              (86, lightRow),
              (
                60,
                [
                  if (openings.isNotEmpty)
                    (1, _Openings(items: openings, env: env, line: true)),
                ],
              ),
            ],
          ]
        : big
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
        if (inButtons)
          _header(config, env)
        else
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
        for (final (i, (height, tiles)) in rows.indexed)
          if (tiles.isNotEmpty) ...[
            SizedBox(height: inButtons && i == 0 ? 2 : _gap),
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

  static Widget _header(CardConfig config, PanelEnv env) => SizedBox(
    height: 38,
    child: RoomHeader(
      config: config,
      env: env,
      below: 4,
      trailing: config.str('battery') == null
          ? null
          : _Battery(entity: config.str('battery')!, env: env),
    ),
  );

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
        EntranceCard._header(config, env),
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
                  color: _standColor(s),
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

/// How far "open" goes, when not all the way.
int? _openTo(CardConfig garage) => garage['open_to'] is num
    ? garage.numOr('open_to', 100).round()
    : null;

/// Opens the garage as its config says, or [all] the way.
Future<bool> _openDoor(PanelEnv env, CardConfig garage, {bool all = false}) {
  final id = garage.str('entity') ?? '';
  final script = all ? null : garage.str('open_script');
  final to = all ? null : _openTo(garage);
  return script != null
      // turn_on does not wait for the script to end
      ? env.conn.callService('script', 'turn_on', {'entity_id': script})
      : to == null
      ? env.conn.callService('cover', 'open_cover', {'entity_id': id})
      : env.conn.callService('cover', 'set_cover_position', {
          'entity_id': id,
          'position': to,
        });
}

/// One command to the garage door; orange while the door goes that way, and
/// from the press on: the door takes a few seconds to start. A second command
/// would stop it, so until then, and while it goes that way, a press is spare.
class _DoorButton extends StatefulWidget {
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
  State<_DoorButton> createState() => _DoorButtonState();
}

class _DoorButtonState extends State<_DoorButton> {
  static const _startsWithin = Duration(seconds: 5);
  Timer? _asked;

  @override
  void dispose() {
    _asked?.cancel();
    super.dispose();
  }

  void _forget() {
    _asked?.cancel();
    _asked = null;
  }

  Future<bool> _ask(String? state, Future<bool> Function() send) async {
    if (widget.moving == null) return send();
    if (_asked != null || state == widget.moving) return true;
    setState(
      () => _asked = Timer(_startsWithin, () => setState(() => _asked = null)),
    );
    final ok = await send();
    if (!ok && mounted) setState(_forget);
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final _DoorButton(
      :config,
      :env,
      :service,
      :moving,
      :big,
      :all,
      :showLabel,
    ) = widget;
    final tr = L.of(context), id = config.str('entity') ?? '';
    final to = service == 'open_cover' && !all ? _openTo(config) : null;
    // asked for its height, a door that is open further would come down
    bool enough(HaState s) =>
        to != null &&
        s.state != 'closing' &&
        (s.numAttr('current_position') ?? 0) >= to;
    return ValueListenableBuilder<HaState?>(
      valueListenable: env.states.listen(id),
      builder: (_, s, _) {
        // it goes: from here on its state says so
        if (s != null && (s.state == 'opening' || s.state == 'closing')) {
          _forget();
        }
        return Press(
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
          selected: _asked != null || moving != null && s?.state == moving,
          sayDone: false,
          iconSize: big ? _bigIcon : 30,
          labelSize: big ? _bigLabel : 15.5,
          run: () => _ask(
            s?.state,
            () => service == 'open_cover'
                ? _openDoor(env, config, all: all)
                : env.conn.callService('cover', service, {'entity_id': id}),
          ),
        );
      },
    );
  }
}

const _bigIcon = 46.0, _bigLabel = 19.0;

/// The garage, or the gate, as it stands: the picture of a button.
Widget _tilePicture({required bool left, required EntranceScene scene}) =>
    SizedBox(
      height: 66,
      child: Align(
        alignment: Alignment.bottomCenter,
        widthFactor: 1,
        child: _Picture._half(left, scene),
      ),
    );

Color _standColor(_Stand s) => s.open == null
    ? Ns.danger
    : s.calm
    ? Ns.mint
    : entranceWarn;

/// The whole garage door in one button: shut opens, open shuts, moving stops.
/// Held, it opens the page with every command.
class _GarageTile extends StatefulWidget {
  const _GarageTile({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  State<_GarageTile> createState() => _GarageTileState();
}

class _GarageTileState extends State<_GarageTile> {
  /// `opening` or `closing`, from the press until the door goes. A command to
  /// a door about to start would stop it, so till then a press is spare.
  String? _asked;
  Timer? _startsWithin;

  /// After a stop: the second tap of a nervous finger is not "now shut it".
  Timer? _rest;

  @override
  void dispose() {
    _startsWithin?.cancel();
    _rest?.cancel();
    super.dispose();
  }

  void _forget() {
    _startsWithin?.cancel();
    _asked = null;
  }

  static bool _moves(HaState? s) =>
      s != null && (s.state == 'opening' || s.state == 'closing');

  Future<bool> _press(String id, HaState s) async {
    final _GarageTile(:config, :env) = widget;
    Future<bool> cover(String service) =>
        env.conn.callService('cover', service, {'entity_id': id});
    if (_moves(s)) {
      _rest?.cancel();
      _rest = Timer(const Duration(seconds: 2), () {});
      return cover('stop_cover');
    }
    if (_asked != null || (_rest?.isActive ?? false)) return true;
    final shut = s.state == 'closed';
    setState(() => _asked = shut ? 'opening' : 'closing');
    _startsWithin = Timer(
      const Duration(seconds: 5),
      () => setState(() => _asked = null),
    );
    final ok = await (shut ? _openDoor(env, config) : cover('close_cover'));
    if (!ok && mounted) setState(_forget);
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final _GarageTile(:config, :env) = widget;
    final tr = L.of(context), id = config.str('entity') ?? '';
    final car = config.str('car') ?? '';
    return ListenableBuilder(
      listenable: Listenable.merge([
        env.states.listen(id),
        env.states.listen(car),
      ]),
      builder: (_, _) {
        final s = env.states.get(id), stand = _garageStand(s, tr);
        final moves = _moves(s), there = s != null && !s.isBroken;
        // it goes: from here on its state says so
        if (moves) _forget();
        final busy = there && (moves || _asked != null);
        return Press(
          key: const ValueKey('garage'),
          icon: MdiIcons.garageVariant,
          picture: _tilePicture(
            left: true,
            scene: EntranceScene(
              garage: stand.open,
              gate: 0,
              gateLeft: true,
              car: env.states.get(car)?.isOn ?? false,
            ),
          ),
          label: config.titleOr(friendlyName(s, id)),
          note: !there
              ? stand.text
              : moves
              ? '${tr.state(s.state)} · ${tr.coverStop.toLowerCase()}'
              : _asked != null
              ? '${tr.state(_asked!)}…'
              : stand.text,
          noteColor: busy ? entranceWarn : _standColor(stand),
          border: busy ? entranceWarn : null,
          labelSize: _bigLabel,
          enabled: there,
          sayDone: false,
          run: () => _press(id, s!),
          onLongPress: () => _openGarage(context, config, env),
        );
      },
    );
  }
}

/// The gate with its first button in it.
class _GateTile extends StatelessWidget {
  const _GateTile({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context), id = config.str('entity') ?? '';
    final buttons = config.maps('buttons');
    final does = buttons.isEmpty ? '' : buttons.first.str('entity') ?? '';
    return ListenableBuilder(
      listenable: Listenable.merge([
        env.states.listen(id),
        env.states.listen(does),
      ]),
      builder: (_, _) {
        final s = env.states.get(id), stand = _gateStand(config, s, tr);
        final script = env.states.get(does);
        return Press(
          key: const ValueKey('gate'),
          icon: MdiIcons.gate,
          picture: _tilePicture(
            left: false,
            scene: EntranceScene(
              garage: 0,
              gate: stand.open,
              gateLeft: _slidesLeft(config),
              car: false,
            ),
          ),
          label: config.titleOr(friendlyName(s, id)),
          note: stand.text,
          noteColor: _standColor(stand),
          labelSize: _bigLabel,
          enabled: script != null && script.state != 'unavailable',
          run: () => _start(env, does),
        );
      },
    );
  }
}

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
        }) => Press(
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
      builder: (_, s, _) => Press(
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
        return Press(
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
  const _Openings({required this.items, required this.env, this.line = false});
  final List<CardConfig> items;
  final PanelEnv env;

  /// Words and signs beside each other, over the whole width.
  final bool line;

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
        final signs = FittedBox(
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
        );
        final words = FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            text,
            maxLines: 1,
            style: TextStyle(
              color: open.isNotEmpty ? entranceWarn : Ns.muted,
              fontSize: line ? 16.5 : 15,
              height: 1.15,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: Ns.surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: line
              ? Row(
                  children: [
                    const SizedBox(width: 6),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: words,
                      ),
                    ),
                    const SizedBox(width: 10),
                    signs,
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [signs, words],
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
