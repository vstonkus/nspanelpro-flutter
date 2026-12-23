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
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _header,
          child: _RoomHeader(config: config, env: env),
        ),
        for (final row in rows) ...[
          const SizedBox(height: _gap),
          Expanded(
            flex: row.str('size') == 'small' ? 62 : 122,
            child: _row([
              for (final l in row.maps('lights'))
                _RoomLight(
                  key: ValueKey(l['entity']),
                  config: l,
                  env: env,
                  small: row.str('size') == 'small',
                ),
            ]),
          ),
        ],
        if (climate.isNotEmpty) ...[
          const SizedBox(height: _gap),
          Expanded(
            flex: 78,
            child: _row([
              for (final c in climate)
                _RoomClimate(key: ValueKey(c['entity']), config: c, env: env),
            ]),
          ),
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

class _RoomHeader extends StatefulWidget {
  const _RoomHeader({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  State<_RoomHeader> createState() => _RoomHeaderState();
}

class _RoomHeaderState extends State<_RoomHeader> {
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
    return Row(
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
              constraints: const BoxConstraints(maxWidth: 280),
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
        const SizedBox(width: 6),
      ],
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

/// A tap switches, a hold opens the lamp's page. The full tile also dims,
/// with a finger up or down anywhere on it; the small one leaves that to the
/// page.
class _RoomLight extends StatefulWidget {
  const _RoomLight({
    super.key,
    required this.config,
    required this.env,
    required this.small,
  });
  final CardConfig config;
  final PanelEnv env;
  final bool small;

  @override
  State<_RoomLight> createState() => _RoomLightState();
}

class _RoomLightState extends State<_RoomLight> with EchoMixin, LightTap {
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
        final canDrag = !broken && !widget.small && caps.brightness;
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
                    borderRadius: BorderRadius.circular(
                      widget.small ? 18 : Ns.radius,
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _Fill(
                        color: accent,
                        level: !lit
                            ? 0
                            : widget.small || !caps.brightness
                            ? 1
                            : level,
                        line: !widget.small,
                        moving: dragging,
                      ),
                      if (widget.small)
                        _small(icon, name, lit)
                      else
                        _tall(
                          icon,
                          name,
                          lit,
                          broken
                              ? tr.unavailable
                              : !lit
                              ? tr.off
                              : caps.brightness
                              ? '${(level * 100).round()}'
                              : tr.on,
                          percent: lit && caps.brightness,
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

  Widget _name(String name, bool lit, TextAlign align) => Text(
    name,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    textAlign: align,
    style: TextStyle(
      color: lit ? Ns.text : Ns.text.withValues(alpha: .86),
      fontSize: 15.5,
      height: 1.15,
      fontWeight: FontWeight.w700,
      shadows: lit ? Ns.shadow : null,
    ),
  );

  Widget _tall(
    IconData icon,
    String name,
    bool lit,
    String value, {
    required bool percent,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
    child: Column(
      children: [
        Icon(
          icon,
          size: 30,
          color: lit ? Ns.text : Ns.muted,
          shadows: lit ? Ns.shadow : null,
        ),
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(
                  text: value,
                  children: [
                    if (percent)
                      const TextSpan(text: '%', style: TextStyle(fontSize: 15)),
                  ],
                ),
                style: TextStyle(
                  color: lit ? Ns.text : Ns.muted,
                  fontSize: percent ? 26 : 17,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  fontFeatures: Ns.tabular,
                  shadows: lit ? Ns.shadow : null,
                ),
              ),
            ),
          ),
        ),
        // room for two lines on every tile, so the values share one height
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 38),
          child: Center(
            heightFactor: 1,
            child: _name(name, lit, TextAlign.center),
          ),
        ),
      ],
    ),
  );

  Widget _small(IconData icon, String name, bool lit) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    child: Row(
      children: [
        Icon(
          icon,
          size: 26,
          color: lit ? Ns.text : Ns.muted,
          shadows: lit ? Ns.shadow : null,
        ),
        const SizedBox(width: 8),
        Expanded(child: _name(name, lit, TextAlign.left)),
      ],
    ),
  );
}

/// A block the size of the tile, slid down until its edge is at the level:
/// following a finger is one transform.
class _Fill extends StatelessWidget {
  const _Fill({
    required this.color,
    required this.level,
    required this.line,
    required this.moving,
  });
  final Color color;
  final double level;
  final bool line, moving;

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
        border: line ? Border(top: BorderSide(color: color, width: 3)) : null,
      ),
      child: const SizedBox.expand(),
    ),
  );
}

// ---- air conditioner, ventilation ------------------------------------------

class _RoomClimate extends StatefulWidget {
  const _RoomClimate({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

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
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
              decoration: BoxDecoration(
                color: Ns.surface,
                borderRadius: BorderRadius.circular(Ns.radius),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (color ?? Ns.muted).withValues(alpha: .2),
                    ),
                    child: Icon(
                      mdi(c.str('icon'), MdiIcons.thermostat),
                      size: 26,
                      color: color ?? Ns.muted,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.titleOr(friendlyName(s, _climate.entity)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Ns.text,
                            fontSize: 16.5,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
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
                            style: const TextStyle(
                              color: Ns.muted,
                              fontSize: 14.5,
                              height: 1.2,
                              fontWeight: FontWeight.w600,
                              fontFeatures: Ns.tabular,
                            ),
                          ),
                        ),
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
