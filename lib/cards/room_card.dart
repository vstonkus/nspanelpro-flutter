import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../ui/hold.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../util/color.dart';
import '../util/fmt.dart';
import '../util/icons.dart';
import 'climate_control.dart';
import 'climate_page.dart';
import 'echo.dart';
import 'env.dart';
import 'forecast_page.dart';
import 'light_capabilities.dart';
import 'light_controls.dart';
import 'light_sheet.dart';
import 'light_tap.dart';

/// `custom:nspanel-room-card`: one room on one screen. A line with the clock
/// and the climate, rows of lights, and a button for each air conditioner or
/// ventilation unit. The rows share the height, so the same config fits the
/// square panel and the tall one.
class RoomCard extends StatelessWidget {
  const RoomCard({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  static const _gap = 8.0, _header = 38.0;

  @override
  Widget build(BuildContext context) {
    final rows = config.maps('rows');
    final climate = config.maps('climate').take(3).toList();
    final slim = config['climate_height'] as num?;
    final air = _row([
      for (final c in climate)
        _RoomClimate(
          key: ValueKey(c['entity']),
          config: c,
          env: env,
          slim: slim != null && slim < 76,
          says: c.boolOr('show_state', config.boolOr('show_state', true)),
          textSize: (config['climate_text_size'] as num?)?.toDouble() ?? 16.5,
        ),
    ]);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _header + _gap,
          child: RoomHeader(config: config, env: env, below: _gap),
        ),
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) const SizedBox(height: _gap),
          Expanded(
            flex: 102,
            child: _row([
              for (final l in row.maps('lights'))
                RoomLight(
                  key: ValueKey(l['entity']),
                  config: l,
                  env: env,
                  dims: l.boolOr('dim', row.boolOr('dim', true)),
                  icon: l.boolOr('show_icon', row.boolOr('show_icon', true)),
                  low: (l.str('name_at') ?? row.str('name_at')) == 'bottom',
                  says: l.boolOr(
                    'show_state',
                    row.boolOr('show_state', config.boolOr('show_state', true)),
                  ),
                  textSize: ((l['text_size'] ?? row['text_size']) as num?)
                      ?.toDouble(),
                ),
            ]),
          ),
        ],
        if (climate.isNotEmpty) ...[
          if (rows.isNotEmpty) const SizedBox(height: _gap),
          if (slim != null)
            SizedBox(height: slim.toDouble().clamp(48, 200), child: air)
          else
            Expanded(flex: 78, child: air),
        ],
      ],
    );
    // the tiles are measured for one screen; text that grows without end
    // would only be cut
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

  static Widget _row(List<Widget> tiles) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, t) in tiles.indexed) ...[
        if (i > 0) const SizedBox(width: _gap),
        Expanded(child: t),
      ],
    ],
  );
}

// ---- the line on top -------------------------------------------------------

/// That line alone, for a page of other cards.
class HeaderCard extends StatelessWidget {
  const HeaderCard({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    minScaleFactor: .8,
    maxScaleFactor: 1.15,
    child: SizedBox(
      height: RoomCard._header,
      child: RoomHeader(config: config, env: env),
    ),
  );
}

/// With `weather`, a press anywhere on the line opens the coming days.
class RoomHeader extends StatefulWidget {
  const RoomHeader({
    super.key,
    required this.config,
    required this.env,
    this.trailing,
    this.below = 0,
  });
  final CardConfig config;
  final PanelEnv env;

  /// The gap under the line, which takes a press as well.
  final double below;

  /// Behind the readings, at the right edge.
  final Widget? trailing;

  @override
  State<RoomHeader> createState() => _RoomHeaderState();
}

class _RoomHeaderState extends State<RoomHeader> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _arm() {
    _now = DateTime.now();
    final wait = 60000 - (_now.millisecondsSinceEpoch % 60000) + 20;
    _timer = Timer(Duration(milliseconds: wait), () {
      if (mounted) setState(_arm);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.config, states = widget.env.states;
    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');
    final ids = [
      for (final k in ['temperature', 'humidity', 'weather']) ?c.str(k),
    ];
    final line = Row(
      children: [
        const SizedBox(width: 6),
        Text(
          '$hh:$mm',
          style: const TextStyle(
            color: Ns.text,
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -.5,
            fontFeatures: Ns.tabular,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                L.of(context).shortDate(_now),
                style: const TextStyle(
                  color: Ns.muted,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        ListenableBuilder(
          listenable: Listenable.merge([for (final i in ids) states.listen(i)]),
          builder: (_, _) {
            num? value(String k) =>
                num.tryParse(states.get(c.str(k) ?? '')?.state ?? '');
            final weather = states.get(c.str('weather') ?? '');
            final outside = weather?.numAttr('temperature');
            final temp = value('temperature'), wet = value('humidity');
            // the clock keeps its size, whatever a sensor has to say
            return ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 270),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (temp != null)
                      _reading(
                        MdiIcons.homeThermometerOutline,
                        Ns.muted,
                        '${fmt(temp, 1)}°',
                      ),
                    if (wet != null)
                      _reading(
                        MdiIcons.waterPercent,
                        Ns.muted,
                        '${fmt(wet, 0)}%',
                      ),
                    if (outside != null)
                      _reading(
                        mdi(
                          weatherIcons[weather!.state] ?? 'mdi:weather-cloudy',
                        ),
                        Ns.sky,
                        '${fmt(outside, 0)}°',
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        ?widget.trailing,
        const SizedBox(width: 6),
      ],
    );
    final padded = Padding(
      padding: EdgeInsets.only(bottom: widget.below),
      child: line,
    );
    final weather = c.str('weather');
    if (weather == null) return padded;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (states.get(weather) == null) return;
          HapticFeedback.selectionClick();
          openForecastPage(context, widget.env, weather);
        },
        child: padded,
      ),
    );
  }

  Widget _reading(IconData icon, Color color, String text) => Padding(
    padding: const EdgeInsets.only(left: 12),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 22, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(
            color: Ns.text,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            fontFeatures: Ns.tabular,
          ),
        ),
      ],
    ),
  );
}

// ---- a light ---------------------------------------------------------------

/// A tap switches, a hold opens the lamp's page, a finger up or down anywhere
/// on it dims. With `dim: false` that last one is left to the page.
class RoomLight extends StatefulWidget {
  const RoomLight({
    super.key,
    required this.config,
    required this.env,
    required this.dims,
    this.narrow = false,
    this.large = false,
    this.icon = true,
    this.low = false,
    this.says = true,
    this.textSize,
  });
  final CardConfig config;
  final PanelEnv env;
  final bool dims, icon;

  /// The name and the level at the bottom left, not in the middle.
  final bool low;

  /// With [low]: the words on and off. Without them the level goes above the
  /// name, which then has the bottom of the tile to itself.
  final bool says;

  /// The name's size, on one line, with the level in proportion. Null: the
  /// usual small text.
  final double? textSize;

  /// Four in a row: the name on one line, as large as fits.
  final bool narrow;

  /// A tall tile, with larger words.
  final bool large;

  @override
  State<RoomLight> createState() => _RoomLightState();
}

class _RoomLightState extends State<RoomLight> with EchoMixin, LightTap {
  @override
  LightControls get controls => LightControls(widget.config, widget.env);

  bool _cancelled = false;
  double _start = 0, _dy = 0, _last = 0;

  void _details() {
    if (!controls.capabilities.available) return;
    HapticFeedback.mediumImpact();
    final config = controls.sheetConfig(L.of(context));
    showControlSheetBuilder(
      context,
      (_) => LightSheet(
        config: config,
        env: widget.env,
        resolveValue: display,
        onLevelChanged: (v) {
          if (mounted) holdLocal(v, echoMs);
        },
      ),
    );
  }

  void _dragStart(double level) {
    dragging = true;
    _start = _last = level;
    _dy = 0;
    HapticFeedback.selectionClick();
    setLocal(level);
  }

  void _dragUpdate(DragUpdateDetails d) {
    if (!dragging) return;
    _dy += d.delta.dy;
    // a little further than the tile is high: one percent is over a pixel
    final travel = max(150.0, context.size?.height ?? 0);
    _last = (_start - _dy / travel).clamp(0.0, 1.0);
    setLocal(_last);
  }

  void _dragEnd() {
    if (!dragging) return;
    dragging = false;
    // Flutter ends an accepted drag even when Android takes the touch away;
    // only a lifted finger may set the lamp.
    if (_cancelled) {
      forgetLocal();
      return;
    }
    HapticFeedback.lightImpact();
    holdLocal(_last, echoMs);
    controls.commit(_last);
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    return ValueListenableBuilder<HaState?>(
      valueListenable: widget.env.states.listen(controls.entity),
      builder: (_, s, _) {
        final caps = LightCapabilities(s);
        final broken = !caps.available;
        final (:on, :level) = shownLight(s);
        final lit = !broken && (dragging ? level > 0 : on);
        final accent = controls.accent(s);
        final name = widget.config.titleOr(friendlyName(s, controls.entity));
        final icon = mdi(
          widget.config.str('icon') ?? s?.attr<String>('icon'),
          MdiIcons.lightbulb,
        );
        final canDrag = !broken && widget.dims && caps.brightness;
        return Listener(
          onPointerDown: (_) => _cancelled = false,
          onPointerCancel: (_) => _cancelled = true,
          child: Hold(
            onHold: broken ? null : _details,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: broken
                  ? null
                  : () {
                      HapticFeedback.lightImpact();
                      toggleLight();
                    },
              onVerticalDragStart: canDrag
                  ? (_) => _dragStart(on ? level : 0)
                  : null,
              onVerticalDragUpdate: canDrag ? _dragUpdate : null,
              onVerticalDragEnd: canDrag ? (_) => _dragEnd() : null,
              child: Opacity(
                opacity: broken ? .45 : 1,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Ns.surface,
                    borderRadius: BorderRadius.circular(Ns.radius),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _Fill(
                        color: accent,
                        level: !lit
                            ? 0
                            : caps.brightness
                            ? level
                            : 1,
                        moving: dragging,
                      ),
                      _face(
                        icon,
                        name,
                        lit,
                        broken
                            ? tr.unavailable
                            : lit && caps.brightness
                            ? '${(level * 100).round()}%'
                            : widget.low && widget.says
                            ? (lit ? tr.on : tr.off)
                            : '',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  bool get _single => widget.narrow || widget.textSize != null;

  Widget _oneLine(Widget text) =>
      _single ? FittedBox(fit: BoxFit.scaleDown, child: text) : text;

  /// The name in the middle; the level under it only while there is one, in
  /// room that is always kept, so the name stays where it is.
  Widget _face(IconData icon, String name, bool lit, String note) {
    final size = widget.textSize ?? (widget.low ? 26.0 : null);
    final large = widget.large;
    final sign = Icon(
      icon,
      size: large ? 38 : 26,
      color: lit ? Ns.text : Ns.muted,
      shadows: lit ? Ns.shadow : null,
    );
    Widget level(String text) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: lit ? Ns.text : Ns.muted,
        fontSize: widget.low
            ? max(16, size! * .62)
            : size != null
            ? size * .75
            : large
            ? 17
            : 13.5,
        height: 1.2,
        fontWeight: FontWeight.w600,
        fontFeatures: Ns.tabular,
        shadows: lit ? Ns.shadow : null,
      ),
    );
    final title = Text(
      name,
      maxLines: _single ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      textAlign: widget.low ? TextAlign.left : TextAlign.center,
      style: TextStyle(
        color: lit ? Ns.text : Ns.text.withValues(alpha: .86),
        fontSize:
            size ??
            (widget.narrow
                ? 15.5
                : large
                ? 19
                : 17),
        height: 1.12,
        fontWeight: FontWeight.w700,
        shadows: lit ? Ns.shadow : null,
      ),
    );
    if (widget.low) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.icon) sign,
            if (widget.says) ...[
              Expanded(
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: _oneLine(title),
                ),
              ),
              const SizedBox(height: 3),
              level(note),
            ] else ...[
              const Spacer(),
              if (note.isNotEmpty) level(note),
              _oneLine(title),
            ],
          ],
        ),
      );
    }
    return Padding(
      padding: widget.narrow
          ? const EdgeInsets.fromLTRB(6, 9, 6, 5)
          : large
          ? const EdgeInsets.fromLTRB(8, 18, 8, 14)
          : const EdgeInsets.fromLTRB(8, 9, 8, 5),
      child: Column(
        children: [
          if (widget.icon)
            sign
          else
            // as high as the level, so the name is in the middle of the tile
            level(''),
          Expanded(child: Center(child: _oneLine(title))),
          level(note),
        ],
      ),
    );
  }
}

/// A block the size of the tile, slid down until its edge is at the level:
/// following a finger is one transform.
class _Fill extends StatelessWidget {
  const _Fill({required this.color, required this.level, required this.moving});
  final Color color;
  final double level;
  final bool moving;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: level),
    duration: moving ? Duration.zero : const Duration(milliseconds: 180),
    curve: Curves.easeOutCubic,
    builder: (_, v, child) => v <= 0
        ? const SizedBox.shrink()
        : FractionalTranslation(translation: Offset(0, 1 - v), child: child),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: tintStops(color).strong,
        border: Border(top: BorderSide(color: color, width: 3)),
      ),
      child: const SizedBox.expand(),
    ),
  );
}

// ---- air conditioner, ventilation ------------------------------------------

class _RoomClimate extends StatefulWidget {
  const _RoomClimate({
    super.key,
    required this.config,
    required this.env,
    required this.slim,
    required this.says,
    required this.textSize,
  });
  final CardConfig config;
  final PanelEnv env;
  final bool slim;

  /// Whether one that is off says so; its grey icon does either way.
  final bool says;
  final double textSize;

  @override
  State<_RoomClimate> createState() => _RoomClimateState();
}

class _RoomClimateState extends State<_RoomClimate> {
  late ClimateControl _climate = ClimateControl(widget.config, widget.env);

  @override
  void didUpdateWidget(_RoomClimate old) {
    super.didUpdateWidget(old);
    if (!identical(old.config, widget.config) ||
        !identical(old.env, widget.env)) {
      _climate = ClimateControl(widget.config, widget.env);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context), c = widget.config;
    final states = widget.env.states.listen(_climate.entity);
    return ListenableBuilder(
      listenable: Listenable.merge([states, _climate]),
      builder: (_, _) {
        final s = states.value;
        final broken = s == null || s.isBroken;
        final mode = _climate.modeOf(s), target = _climate.targetOf(s);
        final color = broken ? null : climatePageColor(c, mode);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: broken
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  openClimatePage(context, _climate);
                },
          child: Opacity(
            opacity: broken ? .45 : 1,
            child: Container(
              padding: widget.slim
                  ? const EdgeInsets.fromLTRB(10, 2, 6, 2)
                  : const EdgeInsets.fromLTRB(12, 6, 8, 6),
              decoration: BoxDecoration(
                color: Ns.surface,
                borderRadius: BorderRadius.circular(Ns.radius),
              ),
              child: Row(
                children: [
                  Container(
                    width: widget.slim ? 34 : 44,
                    height: widget.slim ? 34 : 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (color ?? Ns.muted).withValues(alpha: .2),
                    ),
                    child: Icon(
                      mdi(c.str('icon'), MdiIcons.thermostat),
                      size: widget.slim ? 21 : 26,
                      color: color ?? Ns.muted,
                    ),
                  ),
                  SizedBox(width: widget.slim ? 9 : 11),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.titleOr(friendlyName(s, _climate.entity)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Ns.text,
                            fontSize: widget.textSize,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (widget.says || broken || color != null) ...[
                          const SizedBox(height: 1),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              [
                                climateDoing(_climate, s, tr),
                                if (color != null && target != null)
                                  '${fmt(target, 1)}°',
                              ].join(' · '),
                              maxLines: 1,
                              style: TextStyle(
                                color: Ns.muted,
                                fontSize: widget.textSize - 2,
                                height: 1.2,
                                fontWeight: FontWeight.w600,
                                fontFeatures: Ns.tabular,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Ns.muted,
                    size: 26,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
