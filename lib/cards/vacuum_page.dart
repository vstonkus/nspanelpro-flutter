import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import 'entrance_scene.dart';
import 'env.dart';
import 'press.dart';

/// Where the map's picture comes from; for tests, which have no network.
ImageProvider Function(String url) vacuumPicture = NetworkImage.new;

// ---- what it is doing ------------------------------------------------------

typedef _Doing = ({String text, Color color, String state});

_Doing _doing(CardConfig c, PanelEnv env, Strings tr) {
  final s = env.states.get(c.str('entity') ?? '');
  if (s == null || s.isBroken) {
    return (text: tr.noConnection, color: Ns.muted, state: '');
  }
  // the maker's own word says more, but only while the robot stands
  final own = env.states.get(c.str('status') ?? '')?.state;
  final exact = switch (s.state) {
    'docked' || 'idle' =>
      own == null || own == 'idle' || own == 'cleaning'
          ? null
          : tr.vacuumDoing(own),
    'cleaning' when own == 'washing_the_mop' || own == 'emptying_the_bin' =>
      tr.vacuumDoing(own!),
    _ => null,
  };
  final battery = num.tryParse(
    env.states.get(c.str('battery') ?? '')?.state ?? '',
  );
  return (
    text: [
      exact ?? tr.vacuumDoing(s.state) ?? tr.state(s.state),
      if (battery != null) '${battery.round()}%',
    ].join(' · '),
    color: switch (s.state) {
      'error' => Ns.danger,
      'docked' => Ns.mint,
      'idle' => own == 'charger_disconnected' ? entranceWarn : Ns.muted,
      _ => entranceWarn,
    },
    state: s.state,
  );
}

Listenable _listen(CardConfig c, PanelEnv env) => Listenable.merge([
  for (final k in ['entity', 'status', 'battery', 'mode', 'map'])
    if (c.str(k) case final id?) env.states.listen(id),
  for (final i in c.maps('care')) env.states.listen(i.str('entity') ?? ''),
]);

// ---- what it needs ---------------------------------------------------------

/// Hours left of a part, or a sensor that names a problem.
typedef _Care = ({CardConfig config, bool due, num? hours, String state});

List<_Care> _care(CardConfig c, PanelEnv env) => [
  for (final i in c.maps('care'))
    if (env.states.get(i.str('entity') ?? '') case final s? when !s.isBroken)
      if (num.tryParse(s.state) case final hours?)
        (config: i, due: hours <= 0, hours: hours, state: s.state)
      else
        (
          config: i,
          due: !const {'off', 'ok', 'none', ''}.contains(s.state),
          hours: null,
          state: s.state,
        ),
];

// ---- on the card -----------------------------------------------------------

class VacuumTile extends StatelessWidget {
  const VacuumTile({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    return ListenableBuilder(
      listenable: _listen(config, env),
      builder: (_, _) {
        final now = _doing(config, env, tr);
        return Press(
          wide: true,
          icon: MdiIcons.robotVacuum,
          iconSize: 38,
          iconColor: now.color,
          label: config.titleOr(friendlyName(null, config.str('entity') ?? '')),
          labelSize: 18,
          note: now.text,
          noteColor: now.color,
          badge: _care(config, env).any((i) => i.due) ? MdiIcons.wrench : null,
          onBadge: () => showControlSheetBuilder(
            context,
            (_) => _CarePage(config: config, env: env),
          ),
          sayDone: false,
          color: Ns.surface,
          run: () async {
            unawaited(
              showControlSheetBuilder(
                context,
                (_) => _VacuumPage(config: config, env: env),
              ),
            );
            return true;
          },
        );
      },
    );
  }
}

// ---- its page --------------------------------------------------------------

class _VacuumPage extends StatefulWidget {
  const _VacuumPage({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  State<_VacuumPage> createState() => _VacuumPageState();
}

class _VacuumPageState extends State<_VacuumPage> {
  /// Segment number and name, in the order of the names.
  List<(int, String)> _rooms = const [];
  final _chosen = <int>{};

  /// Home Assistant answered, and the robot has no names for its rooms.
  bool _unnamed = false;

  /// More than these get a page of their own, with room for a finger.
  static const _beside = 6;

  CardConfig get c => widget.config;
  PanelEnv get env => widget.env;
  String get _id => c.str('entity') ?? '';

  @override
  void initState() {
    super.initState();
    _rooms = [
      for (final r in c.maps('rooms'))
        if (r['id'] is num) (r.intOr('id', 0), r.titleOr('${r['id']}')),
    ];
    if (_rooms.isEmpty) _askRooms();
  }

  /// The names are given in the Roborock app. Without them there are no
  /// buttons, only a line that says so.
  Future<void> _askRooms() async {
    try {
      final r = await env.conn.send({
        'type': 'call_service',
        'domain': 'roborock',
        'service': 'get_maps',
        'service_data': const {},
        'target': {'entity_id': _id},
        'return_response': true,
      });
      final maps = ((r as Map?)?['response'] as Map?)?[_id]?['maps'];
      final found = <(int, String)>[
        if (maps is List)
          for (final m in maps.take(1))
            if (m is Map && m['rooms'] is Map)
              for (final e in (m['rooms'] as Map).entries)
                if (int.tryParse('${e.key}') case final id?) (id, '${e.value}'),
      ]..sort((a, b) => a.$2.compareTo(b.$2));
      if (!mounted) return;
      setState(() {
        _rooms = found;
        _unnamed = maps is List && found.isEmpty;
      });
    } catch (e) {
      debugPrint('vacuum rooms: $e');
    }
  }

  Future<bool> _call(String service, [Map<String, dynamic>? data]) =>
      env.conn.callService('vacuum', service, {'entity_id': _id, ...?data});

  Future<bool> _start(bool resume) async {
    if (resume || _chosen.isEmpty) return _call('start');
    final ok = await _call('send_command', {
      'command': 'app_segment_clean',
      'params': [
        {'segments': _chosen.toList()..sort(), 'repeat': 1},
      ],
    });
    if (ok && mounted) setState(_chosen.clear);
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    return ListenableBuilder(
      listenable: _listen(c, env),
      builder: (_, _) {
        final now = _doing(c, env, tr);
        final due = _care(c, env).where((i) => i.due).length;
        final busy = now.state == 'cleaning' || now.state == 'returning';
        return ControlSheet(
          title: c.titleOr(friendlyName(null, _id)),
          state: now.text,
          value: 0,
          showLevel: false,
          accent: now.color == Ns.muted ? Ns.sky : now.color,
          fromTop: false,
          step: 1,
          actions: const [],
          trailing: due == 0 ? null : _careButton(tr),
          detail: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 23, child: _map()),
                      if (_rooms.isNotEmpty && _rooms.length <= _beside) ...[
                        const SizedBox(width: 8),
                        Expanded(flex: 20, child: _roomButtons(!busy)),
                      ],
                    ],
                  ),
                ),
                if (_rooms.length > _beside) ...[
                  const SizedBox(height: 8),
                  SizedBox(height: 54, child: _pick(tr)),
                ] else if (_unnamed) ...[
                  const SizedBox(height: 8),
                  _hint(tr),
                ],
                const SizedBox(height: 8),
                SizedBox(
                  height: 54,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 3, child: _modes(tr)),
                      const SizedBox(width: 8),
                      Expanded(flex: 4, child: _powers(tr)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(height: 64, child: _buttons(tr, now.state, busy)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _careButton(Strings tr) => Semantics(
    button: true,
    label: tr.care,
    child: GestureDetector(
      key: const ValueKey('care'),
      behavior: HitTestBehavior.opaque,
      onTap: () => showControlSheetBuilder(
        context,
        (_) => _CarePage(config: c, env: env),
      ),
      child: Container(
        width: 64,
        height: 64,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: entranceWarn.withValues(alpha: .2),
        ),
        child: Icon(MdiIcons.wrench, size: 32, color: entranceWarn),
      ),
    ),
  );

  Widget _map() {
    final can = _picture(c, env, 640) != null;
    return Semantics(
      button: can,
      label: L.of(context).map,
      child: GestureDetector(
        key: const ValueKey('map'),
        behavior: HitTestBehavior.opaque,
        onTap: !can
            ? null
            : () {
                HapticFeedback.selectionClick();
                showControlSheetBuilder(
                  context,
                  (_) => _MapPage(config: c, env: env),
                );
              },
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Ns.surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _MapPicture(config: c, env: env, width: 640),
              if (can)
                Align(
                  alignment: Alignment.bottomRight,
                  child: _round(MdiIcons.magnifyPlusOutline, 38, 22),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hint(Strings tr) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    decoration: BoxDecoration(
      color: Ns.surface,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        Icon(MdiIcons.floorPlan, size: 24, color: Ns.muted),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            tr.vacuumNoRooms,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Ns.muted,
              fontSize: 14.5,
              height: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  /// To the page with the rooms; after it, the names of the chosen ones.
  Widget _pick(Strings tr) {
    final names = [
      for (final (id, name) in _rooms)
        if (_chosen.contains(id)) name,
    ];
    return Press(
      key: const ValueKey('rooms'),
      wide: true,
      icon: MdiIcons.floorPlan,
      iconSize: 28,
      label: names.isEmpty ? tr.vacuumPickRooms : names.join(', '),
      labelSize: 17,
      selected: names.isNotEmpty,
      selectedColor: Ns.sky,
      sayDone: false,
      run: () async {
        unawaited(
          showControlSheetBuilder(
            context,
            (_) => _RoomsPage(
              config: c,
              env: env,
              rooms: _rooms,
              chosen: _chosen,
              onChanged: () {
                if (mounted) setState(() {});
              },
              start: () => _start(false),
            ),
          ),
        );
        return true;
      },
    );
  }

  Widget _roomButtons(bool enabled) {
    Widget room((int, String) r) {
      final on = _chosen.contains(r.$1);
      return Expanded(
        child: _Choice(
          label: r.$2,
          selected: on,
          color: Ns.sky,
          onTap: enabled
              ? () => setState(
                  () => on ? _chosen.remove(r.$1) : _chosen.add(r.$1),
                )
              : null,
        ),
      );
    }

    return Column(
      children: [
        for (var i = 0; i < _rooms.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 7),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                room(_rooms[i]),
                if (i + 1 < _rooms.length) ...[
                  const SizedBox(width: 7),
                  room(_rooms[i + 1]),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _modes(Strings tr) {
    final id = c.str('mode') ?? '', s = env.states.get(id);
    return _frame([
      for (final (mode, icon) in [
        ('vacuum', MdiIcons.broom),
        ('vac_and_mop', MdiIcons.waterPlus),
        ('mop', MdiIcons.water),
      ])
        _Choice(
          icon: icon,
          label: tr.vacuumMode(mode),
          selected: s?.state == mode,
          onTap: s == null || s.isBroken
              ? null
              : () => env.conn.callService('select', 'select_option', {
                  'entity_id': id,
                  'option': mode,
                }),
        ),
    ]);
  }

  Widget _powers(Strings tr) {
    final s = env.states.get(_id);
    final can = s?.attributes['fan_speed_list'];
    final now = s?.attributes['fan_speed'];
    // mopping alone, there is nothing to suck
    final mops = env.states.get(c.str('mode') ?? '')?.state == 'mop';
    return _frame([
      for (final (speed, icon) in [
        ('quiet', MdiIcons.fanSpeed1),
        ('balanced', MdiIcons.fanSpeed2),
        ('turbo', MdiIcons.fanSpeed3),
        ('max', MdiIcons.fanPlus),
      ])
        if (can is! List || can.contains(speed))
          _Choice(
            icon: icon,
            label: tr.vacuumPower(speed),
            selected: !mops && now == speed,
            onTap: s == null || s.isBroken || mops
                ? null
                : () => _call('set_fan_speed', {'fan_speed': speed}),
          ),
    ]);
  }

  Widget _frame(List<Widget> parts) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Ns.surface,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, p) in parts.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(child: p),
        ],
      ],
    ),
  );

  Widget _buttons(Strings tr, String state, bool busy) {
    final paused = state == 'paused';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 2,
          child: Press(
            key: const ValueKey('start'),
            wide: true,
            icon: busy ? MdiIcons.pause : MdiIcons.play,
            iconSize: 32,
            label: busy
                ? tr.vacuumPause
                : paused
                ? tr.vacuumResume
                : _chosen.isEmpty
                ? tr.vacuumAll
                : tr.vacuumChosen(_chosen.length),
            labelSize: 18,
            enabled: state.isNotEmpty,
            selected: state.isNotEmpty,
            selectedColor: busy ? entranceWarn : Ns.mint,
            run: () => busy ? _call('pause') : _start(paused),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Press(
            wide: true,
            icon: MdiIcons.homeImportOutline,
            iconSize: 30,
            label: tr.vacuumHome,
            labelSize: 17,
            enabled:
                state.isNotEmpty && state != 'docked' && state != 'returning',
            run: () => _call('return_to_base'),
          ),
        ),
      ],
    );
  }
}

// ---- its map ---------------------------------------------------------------

/// Null while there is none.
ImageProvider? _picture(CardConfig c, PanelEnv env, int width) {
  final s = env.states.get(c.str('map') ?? '');
  final path = s?.attr<String>('entity_picture');
  if (path == null) return null;
  // its state is the time of the picture: a new one, a new address
  return ResizeImage(
    vacuumPicture(
      '${env.settings.resolve(path)}'
      '${path.contains('?') ? '&' : '?'}at=${Uri.encodeQueryComponent(s!.state)}',
    ),
    width: width,
    policy: ResizeImagePolicy.fit,
  );
}

class _MapPicture extends StatelessWidget {
  const _MapPicture({
    required this.config,
    required this.env,
    required this.width,
  });
  final CardConfig config;
  final PanelEnv env;

  /// Pixels to decode: more when it will be enlarged.
  final int width;

  @override
  Widget build(BuildContext context) {
    final empty = Icon(MdiIcons.floorPlan, size: 72, color: Ns.surface2);
    final picture = _picture(config, env, width);
    if (picture == null) return empty;
    return Image(
      image: picture,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => empty,
    );
  }
}

Widget _round(IconData icon, double size, double iconSize) => Container(
  width: size,
  height: size,
  alignment: Alignment.center,
  decoration: const BoxDecoration(
    shape: BoxShape.circle,
    color: Color(0xE0262B34),
  ),
  child: Icon(icon, size: iconSize, color: Ns.text),
);

/// The map over the whole screen. Two fingers or the buttons enlarge it, one
/// finger moves it, two taps go to that spot and back.
class _MapPage extends StatefulWidget {
  const _MapPage({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  State<_MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<_MapPage> {
  static const _most = 8.0;
  final _view = TransformationController();
  Offset _tapped = Offset.zero;

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  /// [at], a point of the screen, stays where it is.
  void _zoom(double times, Offset at, Size size) {
    HapticFeedback.selectionClick();
    final scale = (_view.value.getMaxScaleOnAxis() * times).clamp(1.0, _most);
    final spot = _view.toScene(at);
    // never past the edges of the picture
    double shift(double at, double spot, double side) =>
        (at - spot * scale).clamp(side - side * scale, 0.0);
    _view.value = Matrix4.identity()
      ..translateByDouble(
        shift(at.dx, spot.dx, size.width),
        shift(at.dy, spot.dy, size.height),
        0,
        1,
      )
      ..scaleByDouble(scale, scale, 1, 1);
  }

  Widget _button(String key, IconData icon, String label, VoidCallback run) =>
      Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          key: ValueKey(key),
          behavior: HitTestBehavior.opaque,
          onTap: run,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: _round(icon, 60, 32),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    return Scaffold(
      backgroundColor: Ns.ground,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, box) {
            final size = box.biggest, middle = size.center(Offset.zero);
            return Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  onDoubleTapDown: (d) => _tapped = d.localPosition,
                  onDoubleTap: () => _zoom(
                    _view.value.getMaxScaleOnAxis() > 1.05 ? 1 / _most : 3,
                    _tapped,
                    size,
                  ),
                  child: InteractiveViewer(
                    transformationController: _view,
                    minScale: 1,
                    maxScale: _most,
                    child: ListenableBuilder(
                      listenable: _listen(widget.config, widget.env),
                      builder: (_, _) => SizedBox.fromSize(
                        size: size,
                        child: _MapPicture(
                          config: widget.config,
                          env: widget.env,
                          width: 1600,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 4,
                  right: 4,
                  child: _button(
                    'map-close',
                    Icons.close_rounded,
                    MaterialLocalizations.of(context).closeButtonLabel,
                    () => Navigator.of(context).maybePop(),
                  ),
                ),
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: Row(
                    children: [
                      _button(
                        'zoom-out',
                        Icons.remove_rounded,
                        tr.zoomOut,
                        () => _zoom(1 / 1.6, middle, size),
                      ),
                      _button(
                        'zoom-in',
                        Icons.add_rounded,
                        tr.zoomIn,
                        () => _zoom(1.6, middle, size),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ---- its rooms -------------------------------------------------------------

class _RoomsPage extends StatefulWidget {
  const _RoomsPage({
    required this.config,
    required this.env,
    required this.rooms,
    required this.chosen,
    required this.onChanged,
    required this.start,
  });
  final CardConfig config;
  final PanelEnv env;
  final List<(int, String)> rooms;

  /// Shared with the page it came from.
  final Set<int> chosen;
  final VoidCallback onChanged;
  final Future<bool> Function() start;

  @override
  State<_RoomsPage> createState() => _RoomsPageState();
}

class _RoomsPageState extends State<_RoomsPage> {
  void _toggle(int id) {
    setState(() {
      if (!widget.chosen.remove(id)) widget.chosen.add(id);
    });
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context), rooms = widget.rooms, n = widget.chosen.length;
    final across = rooms.length > 8 ? 3 : 2;
    return ListenableBuilder(
      listenable: _listen(widget.config, widget.env),
      builder: (_, _) {
        final now = _doing(widget.config, widget.env, tr);
        // a paused robot goes on with what it had
        final free = const {'docked', 'idle', 'error'}.contains(now.state);
        return ControlSheet(
          title: tr.vacuumRooms,
          state: now.text,
          value: 0,
          showLevel: false,
          accent: now.color == Ns.muted ? Ns.sky : now.color,
          fromTop: false,
          step: 1,
          actions: const [],
          detail: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rooms.length; i += across) ...[
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var k = i; k < i + across; k++) ...[
                          if (k > i) const SizedBox(width: 8),
                          Expanded(
                            child: k >= rooms.length
                                ? const SizedBox()
                                : _Choice(
                                    label: rooms[k].$2,
                                    size: 18,
                                    selected: widget.chosen.contains(
                                      rooms[k].$1,
                                    ),
                                    color: Ns.sky,
                                    onTap: free
                                        ? () => _toggle(rooms[k].$1)
                                        : null,
                                  ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                SizedBox(
                  height: 64,
                  child: Press(
                    key: const ValueKey('start-rooms'),
                    wide: true,
                    icon: MdiIcons.play,
                    iconSize: 32,
                    label: tr.vacuumChosen(n),
                    labelSize: 18,
                    enabled: free && n > 0,
                    selected: free && n > 0,
                    selectedColor: Ns.mint,
                    run: () async {
                      final ok = await widget.start();
                      if (ok && context.mounted) {
                        unawaited(Navigator.of(context).maybePop());
                      }
                      return ok;
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.size = 15,
    this.color = const Color(0xFFC9D1DA),
  });
  final IconData? icon;

  /// Of the words, without an icon.
  final double size;
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Ns.ground : Ns.text;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .45 : 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: selected ? color : Ns.surface2,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) Icon(icon, size: 22, color: fg),
                    Text(
                      label,
                      style: TextStyle(
                        color: fg,
                        fontSize: icon == null ? size : 12.5,
                        height: 1.2,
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

// ---- upkeep ----------------------------------------------------------------

class _CarePage extends StatelessWidget {
  const _CarePage({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    return ListenableBuilder(
      listenable: _listen(config, env),
      builder: (_, _) {
        final all = _care(config, env);
        final due = all.where((i) => i.due).toList();
        final rest = [
          for (final i in all)
            if (!i.due && i.hours != null) i,
        ];
        return ControlSheet(
          title: tr.care,
          state: tr.careDue(due.length),
          value: 0,
          showLevel: false,
          accent: due.isEmpty ? Ns.mint : entranceWarn,
          fromTop: false,
          step: 1,
          actions: const [],
          detail: ListView(
            padding: const EdgeInsets.only(right: 8),
            children: [
              for (final i in due) _due(i, tr),
              for (final i in rest) _fine(i, tr),
            ],
          ),
        );
      },
    );
  }

  Widget _due(_Care i, Strings tr) {
    final words = i.config['words'];
    final text =
        (words is Map ? words[i.state]?.toString() : null) ??
        i.config.str('text') ??
        (i.hours == null && i.state != 'on' ? tr.state(i.state) : null);
    final done = i.config.str('done');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(
        color: Ns.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i.config.titleOr(i.config.str('entity') ?? ''),
                  style: const TextStyle(
                    color: entranceWarn,
                    fontSize: 18,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (text != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    text,
                    style: const TextStyle(
                      color: Ns.text,
                      fontSize: 16,
                      height: 1.25,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (done != null) ...[
            const SizedBox(width: 10),
            _Done(entity: done, env: env),
          ],
        ],
      ),
    );
  }

  Widget _fine(_Care i, Strings tr) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 7, 12, 7),
    child: Row(
      children: [
        Expanded(
          child: Text(
            i.config.titleOr(i.config.str('entity') ?? ''),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Ns.muted,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Text(
          tr.hoursLeft(i.hours!.ceil()),
          style: const TextStyle(
            color: Ns.muted,
            fontSize: 16,
            fontWeight: FontWeight.w600,
            fontFeatures: Ns.tabular,
          ),
        ),
      ],
    ),
  );
}

/// Starts the count of a part again. There is no way back, so it asks once.
class _Done extends StatefulWidget {
  const _Done({required this.entity, required this.env});
  final String entity;
  final PanelEnv env;

  @override
  State<_Done> createState() => _DoneState();
}

class _DoneState extends State<_Done> {
  bool _sure = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<bool> _run() async {
    _timer?.cancel();
    if (_sure) {
      setState(() => _sure = false);
      return widget.env.conn.callService('button', 'press', {
        'entity_id': widget.entity,
      });
    }
    setState(() => _sure = true);
    _timer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _sure = false);
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    return ValueListenableBuilder<HaState?>(
      valueListenable: widget.env.states.listen(widget.entity),
      builder: (_, s, _) => SizedBox(
        width: 96,
        height: 58,
        child: Press(
          icon: _sure ? MdiIcons.helpCircleOutline : MdiIcons.check,
          iconSize: 24,
          label: _sure ? tr.careSure : tr.careDone,
          // a button never pressed is `unknown`, and works
          enabled: s != null && s.state != 'unavailable',
          selected: _sure,
          sayDone: false,
          run: _run,
        ),
      ),
    );
  }
}
