import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../util/color.dart';
import '../util/icons.dart';
import 'echo.dart';
import '../l10n/strings.dart';
import 'env.dart';
import 'light_capabilities.dart';
import 'light_controls.dart';
import 'light_temperature.dart';

/// The same capability-aware light dialog from either a light or switch card.
class LightSheet extends StatefulWidget {
  const LightSheet({
    super.key,
    required this.config,
    required this.env,
    this.onLevelChanged,
    this.resolveValue,
  });
  final CardConfig config;
  final PanelEnv env;
  final ValueChanged<double>? onLevelChanged;

  /// A light card retains its existing echo when opening its own dialog.
  final double Function(double)? resolveValue;

  @override
  State<LightSheet> createState() => _LightSheetState();
}

class _LightSheetState extends State<LightSheet> with EchoMixin {
  Strings get tr => L.of(context);

  LightControls get controls => LightControls(widget.config, widget.env);
  void _hold(double v) {
    // the card's first: when both run out, this page reads the card's
    widget.onLevelChanged?.call(v);
    holdLocal(v, widget.config.intOr('echo_ms', 1500));
  }

  void _preset(CardConfig p) {
    if (!controls.capabilities.allowsPreset(controls.current, p)) return;
    controls.applyPreset(p);
    final pct = p['brightness_pct'];
    if (pct is num && p['scene'] == null) _hold(pct / 100);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<HaState?>(
    valueListenable: widget.env.states.listen(controls.entity),
    builder: (_, s, _) {
      final caps = LightCapabilities(s);
      final on = s?.isOn ?? false;
      final swatches = [
        for (final p in controls.presets(tr))
          if (parseHex(p.str('color')) != null) p,
      ];
      return ControlSheet(
        title: widget.config.titleOr(friendlyName(s, controls.entity)),
        state: !caps.available ? tr.unavailable : (on ? tr.on : tr.off),
        value: (widget.resolveValue ?? display)(controls.entityValue(s)),
        accent: controls.accent(s),
        fromTop: false,
        showLevel: caps.brightness,
        active: on,
        enabled: caps.available,
        step: widget.config.numOr('step', 5),
        detail: swatches.isNotEmpty
            ? _colours(s, on, swatches)
            : caps.brightness && widget.config.boolOr('temperature_slider', false)
            ? LightTemperature(
                controls: controls,
                state: s,
                echoMs: widget.config.intOr('echo_ms', 1500),
              )
            : null,
        actions: [
          for (final p in controls.presets(tr).take(3))
            SheetAction(
              label: p.str('name') ?? '${p['brightness_pct']}%',
              icon: mdi(p.str('icon'), MdiIcons.lightbulbOnOutline),
              enabled: caps.allowsPreset(s, p),
              run: () => _preset(p),
            ),
          SheetAction(
            label: on ? tr.turnOff : tr.turnOn,
            icon: on ? MdiIcons.lightbulbOff : MdiIcons.lightbulbOn,
            primary: true,
            run: () => controls.call(on ? 'turn_off' : 'turn_on'),
          ),
        ],
        onInput: (v) {
          if (mounted) _hold(v);
        },
        onCommit: (v) {
          if (!mounted) return;
          _hold(v);
          controls.commit(v);
        },
      );
    },
  );

  /// Presets with a `color` are drawn as that colour, not as words; what is
  /// left of the presets sits under them, beside the power button.
  Widget _colours(HaState? s, bool on, List<CardConfig> swatches) {
    final effect = controls.activeEffect(s)?['effect'];
    final caps = LightCapabilities(s);
    bool running(CardConfig p) => effect != null && p['effect'] == effect;
    VoidCallback? tap(CardConfig p) =>
        caps.allowsPreset(s, p) ? () => _preset(p) : null;
    final rest = [
      for (final p in controls.presets(tr))
        if (parseHex(p.str('color')) == null) p,
    ].take(2).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: (swatches.length / 3).ceil(),
          child: SheetGrid(
            children: [
              for (final p in swatches)
                _Swatch(
                  color: parseHex(p.str('color'))!,
                  name: p.str('name') ?? '',
                  selected: running(p),
                  onTap: tap(p),
                ),
            ],
          ),
        ),
        const SizedBox(height: SheetGrid.gap),
        Expanded(
          child: SheetGrid(
            columns: rest.length + 1,
            children: [
              for (final p in rest)
                SheetTile(
                  icon: mdi(p.str('icon'), MdiIcons.lightbulbOnOutline),
                  label: p.str('name') ?? '${p['brightness_pct']}%',
                  selected: running(p),
                  onTap: tap(p),
                ),
              SheetTile(
                icon: MdiIcons.power,
                label: on ? tr.turnOff : tr.turnOn,
                onTap: () => controls.call(on ? 'turn_off' : 'turn_on'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.name,
    required this.selected,
    required this.onTap,
  });
  final Color color;

  /// Read out, not drawn.
  final String name;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: name,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              onTap!();
            },
      child: Opacity(
        opacity: onTap == null ? .35 : 1,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(20),
            border: selected ? Border.all(color: Ns.text, width: 4) : null,
          ),
          child: selected
              ? const Icon(Icons.check_rounded, size: 32, color: Ns.ground)
              : null,
        ),
      ),
    ),
  );
}
