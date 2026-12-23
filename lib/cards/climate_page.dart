import 'package:flutter/material.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../util/fmt.dart';
import '../util/icons.dart';
import 'climate_control.dart';
import 'dampers_page.dart';

/// `page: ventilation`: a unit that is run by its presets, not its modes.
bool isVentilation(CardConfig c) => c.str('page') == 'ventilation';

const _presetIcons = {
  'away': 'mdi:walk',
  'normal': 'mdi:home-outline',
  'intensive': 'mdi:fan-chevron-up',
  'boost': 'mdi:rocket-launch-outline',
  'kitchen': 'mdi:pot-steam-outline',
  'fireplace': 'mdi:fireplace',
  'eco': 'mdi:leaf',
  'sleep': 'mdi:weather-night',
  'holiday': 'mdi:bag-suitcase-outline',
  'air_quality': 'mdi:air-filter',
};

/// The colour of what it does now; null while it is off.
Color? climatePageColor(CardConfig c, String mode) => mode == 'off'
    ? null
    : isVentilation(c)
    ? Ns.mint
    : switch (mode) {
        'heat' => Ns.ember,
        'cool' => Ns.sky,
        'dry' => Ns.gold,
        'fan_only' => Ns.violet,
        _ => Ns.mint,
      };

/// `Heat`, or for ventilation the preset it runs: `Intensive`.
String climateDoing(ClimateControl climate, HaState? s, Strings tr) {
  if (s == null || s.isBroken) return tr.unavailable;
  final mode = climate.modeOf(s);
  final preset = climate.presetOf(s);
  return mode != 'off' && isVentilation(climate.c) && preset != null
      ? tr.climatePreset(preset, air: true)
      : tr.hvacMode(mode) ?? tr.state(mode);
}

void openClimatePage(BuildContext context, ClimateControl climate) =>
    showControlSheetBuilder(context, (_) => ClimatePage(climate));

/// Everything for one air conditioner or ventilation unit on one page: the
/// setpoint, a tile per mode, and under them what the first has as steps of
/// power and the second as readings.
class ClimatePage extends StatelessWidget {
  const ClimatePage(this.climate, {super.key});
  final ClimateControl climate;

  static const _powers = ['sleep', 'eco', 'none', 'boost'];
  static const _air = [
    'away',
    'normal',
    'intensive',
    'boost',
    'kitchen',
  ];

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context), c = climate.c, env = climate.env;
    final own = env.states.listen(climate.entity);
    final info = isVentilation(c)
        ? c.maps('info').take(3).toList()
        : const <CardConfig>[];
    final humidity = c.str('humidity');
    // asked for now, so the dampers' page opens with where they are
    for (final d in c.maps('covers')) {
      env.states.get(d.str('entity') ?? '');
    }
    return ListenableBuilder(
      listenable: Listenable.merge([
        own,
        climate,
        for (final i in info) env.states.listen(i.str('entity') ?? ''),
        if (humidity != null) env.states.listen(humidity),
      ]),
      builder: (_, _) {
        final s = own.value;
        final mode = climate.modeOf(s);
        final r = climate.range(s), t = climate.targetOf(s);
        final by = climate.step(s);
        double degrees(double v) => r.min + v * (r.max - r.min);
        final accent = climatePageColor(c, mode) ?? Ns.muted;
        return ControlSheet(
          title: c.titleOr(friendlyName(s, climate.entity)),
          state: _stateLine(s, tr),
          value: t == null
              ? 0
              : ((t - r.min) / (r.max - r.min)).clamp(0.0, 1.0),
          accent: accent,
          fromTop: false,
          enabled: s != null && !s.isBroken,
          step: by / (r.max - r.min) * 100,
          format: (v) => t == null
              ? '—'
              : '${((degrees(v) / by).round() * by).toStringAsFixed(1)}°',
          actions: const [],
          detail: isVentilation(c)
              ? _ventilation(context, s, tr, accent, info)
              : _conditioner(s, tr, accent),
          onInput: t == null ? null : (v) => climate.previewTarget(degrees(v)),
          onCommit: t == null
              ? null
              : (v) => climate.setTarget(degrees(v), now: true),
        );
      },
    );
  }

  String _stateLine(HaState? s, Strings tr) {
    final now = s?.numAttr('current_temperature');
    final wet = num.tryParse(
      climate.env.states.get(climate.c.str('humidity') ?? '')?.state ?? '',
    );
    return [
      climateDoing(climate, s, tr),
      if (now != null)
        isVentilation(climate.c)
            ? tr.climateSupply('${fmt(now, 1)}°')
            : tr.climateRoom('${fmt(now, 1)}°'),
      if (wet != null) '${fmt(wet, 0)}%',
    ].join(' · ');
  }

  Widget _mode(String m, String now, Strings tr, Color accent) => SheetTile(
    icon: mdi(climateModeIcons[m]),
    label: tr.hvacMode(m) ?? tr.state(m),
    selected: m == now,
    color: m == 'off' ? Ns.muted : accent,
    onTap: () => climate.setMode(m),
  );

  Widget _conditioner(HaState? s, Strings tr, Color accent) {
    final now = climate.modeOf(s);
    final modes = [...climate.modes(s).take(5), 'off'];
    final powers = climate.presets(
      s,
      climate.c['presets'] is List
          ? [for (final p in climate.c.listOr('presets')) '$p']
          : _powers,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 2,
          child: SheetGrid(
            children: [for (final m in modes) _mode(m, now, tr, accent)],
          ),
        ),
        if (powers.isNotEmpty) ...[
          const SizedBox(height: SheetGrid.gap),
          Expanded(
            child: _PowerSteps(
              labels: [for (final p in powers) tr.climatePreset(p)],
              at: powers.indexOf(climate.presetOf(s) ?? ''),
              color: accent,
              onTap: now == 'off' ? null : (i) => climate.setPreset(powers[i]),
            ),
          ),
        ],
      ],
    );
  }

  /// Off is the first step, then the presets from little air to much.
  Widget _ventilation(
    BuildContext context,
    HaState? s,
    Strings tr,
    Color accent,
    List<CardConfig> info,
  ) {
    final off = climate.modeOf(s) == 'off', now = climate.presetOf(s);
    final presets = climate.presets(
      s,
      climate.c['presets'] is List
          ? [for (final p in climate.c.listOr('presets')) '$p']
          : _air,
    );
    final on = climate.modes(s).firstOrNull;
    final covers = climate.c.maps('covers');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 2,
          child: SheetGrid(
            children: [
              _mode('off', off ? 'off' : '', tr, accent),
              for (final p in presets.take(5))
                SheetTile(
                  icon: mdi(_presetIcons[p], MdiIcons.fan),
                  label: tr.climatePreset(p, air: true),
                  selected: !off && p == now,
                  color: accent,
                  onTap: off && on == null
                      ? null
                      : () => climate.setPreset(p, on: off ? on : null),
                ),
            ],
          ),
        ),
        if (info.isNotEmpty || covers.isNotEmpty) ...[
          const SizedBox(height: SheetGrid.gap),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (info.isNotEmpty)
                  Expanded(
                    flex: 2,
                    child: _Readings(info: info, states: climate.env.states),
                  ),
                if (info.isNotEmpty && covers.isNotEmpty)
                  const SizedBox(width: SheetGrid.gap),
                if (covers.isNotEmpty)
                  Expanded(
                    child: SheetTile(
                      icon: mdi('mdi:valve'),
                      label: tr.dampers,
                      onTap: () => openDampersPage(
                        context,
                        climate.c.titleOr(friendlyName(s, climate.entity)),
                        covers,
                        climate.env,
                        accent,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Presets that are more and more of the same thing, as steps: each has a
/// longer row of bars, and all up to the chosen one are lit.
class _PowerSteps extends StatelessWidget {
  const _PowerSteps({
    required this.labels,
    required this.at,
    required this.color,
    required this.onTap,
  });
  final List<String> labels;
  final int at;
  final Color color;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? .4 : 1,
    child: Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Ns.surface2,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, label) in labels.indexed)
            Expanded(child: _step(i, label)),
        ],
      ),
    ),
  );

  Widget _step(int i, String label) {
    final chosen = i == at, lit = i <= at;
    final fg = chosen ? Ns.ground : Ns.text;
    return Semantics(
      button: true,
      selected: chosen,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap == null ? null : () => onTap!(i),
        child: ColoredBox(
          color: chosen
              ? color
              : lit
              ? color.withValues(alpha: .26)
              : Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var b = 0; b < labels.length; b++)
                          Container(
                            width: 6,
                            height: 9.0 + b * 6,
                            margin: const EdgeInsets.symmetric(horizontal: 1.5),
                            decoration: BoxDecoration(
                              color: fg.withValues(alpha: b <= i ? 1 : .22),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      label,
                      style: TextStyle(
                        color: fg,
                        fontSize: 14.5,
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

/// Up to three readings under each other, nothing to press.
class _Readings extends StatelessWidget {
  const _Readings({required this.info, required this.states});
  final List<CardConfig> info;
  final HaStates states;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(
      color: Ns.surface,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [for (final i in info) Flexible(child: _row(i))],
    ),
  );

  Widget _row(CardConfig i) {
    final s = states.get(i.str('entity') ?? '');
    final v = num.tryParse(s?.state ?? '');
    final unit = s?.attr<String>('unit_of_measurement') ?? '';
    return Row(
      children: [
        Expanded(
          child: Text(
            i.titleOr(friendlyName(s, i.str('entity') ?? '')),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Ns.muted, fontSize: 14.5),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          v == null
              ? '—'
              : unit.startsWith('°')
              ? '${fmt(v, 1)}°'
              : '${fmt(v, 0)}$unit',
          maxLines: 1,
          style: const TextStyle(
            color: Ns.text,
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            fontFeatures: Ns.tabular,
          ),
        ),
      ],
    );
  }
}
