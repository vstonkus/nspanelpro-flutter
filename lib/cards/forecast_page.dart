import 'dart:math';

import 'package:flutter/material.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../ui/forecast_day.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../util/fmt.dart';
import '../util/icons.dart';
import 'env.dart';
import 'forecast_feed.dart';

void openForecastPage(BuildContext context, PanelEnv env, String weather) =>
    showControlSheetBuilder(
      context,
      (_) => ForecastPage(env: env, weather: weather),
    );

/// The weather now and the coming days, up to a week of them, as many as the
/// weather service gives. A press anywhere closes it: there is nothing to set.
class ForecastPage extends StatefulWidget {
  const ForecastPage({super.key, required this.env, required this.weather});
  final PanelEnv env;
  final String weather;

  @override
  State<ForecastPage> createState() => _ForecastPageState();
}

class _ForecastPageState extends State<ForecastPage>
    with ForecastFeed<ForecastPage> {
  @override
  PanelEnv get forecastEnv => widget.env;
  @override
  CardConfig get forecastConfig => {
    'entity': widget.weather,
    'forecast_type': 'daily',
    'forecast_count': forecastMost,
  };
  @override
  int get forecastMost => 7;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Ns.ground,
    body: MediaQuery.withNoTextScaling(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).maybePop(),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
            child: ValueListenableBuilder<HaState?>(
              valueListenable: widget.env.states.listen(widget.weather),
              builder: (context, s, _) => Column(
                children: [
                  SizedBox(height: 80, child: _now(context, s)),
                  const SizedBox(height: 6),
                  Expanded(child: _days(s)),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _now(BuildContext context, HaState? s) {
    final tr = L.of(context), there = s != null && !s.isBroken;
    final temp = there ? s.numAttr('temperature') : null;
    return Row(
      children: [
        if (there) ...[
          Icon(
            mdi(weatherIcons[s.state] ?? 'mdi:weather-cloudy'),
            size: 54,
            color: Ns.sky,
          ),
          const SizedBox(width: 12),
        ],
        if (temp != null) ...[
          Text(
            '${fmt(temp, 0)}°'.replaceFirst('-0°', '0°'),
            style: const TextStyle(
              color: Ns.text,
              fontSize: 46,
              height: 1.1,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Text(
            there ? tr.condition(s.state) : tr.unavailable,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Ns.muted,
              fontSize: 20,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Semantics(
          button: true,
          label: 'close',
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Ns.text.withValues(alpha: .14),
            ),
            child: const Icon(Icons.close, color: Ns.text, size: 42),
          ),
        ),
      ],
    );
  }

  Widget _days(HaState? s) {
    final days = forecastList(s).whereType<Map>().toList();
    final all = [
      for (final d in days)
        for (final k in ['temperature', 'templow'])
          if (d[k] is num) (d[k] as num).toDouble(),
    ];
    if (all.isEmpty) return const SizedBox();
    final lo = all.reduce(min), hi = all.reduce(max);
    return Column(
      children: [
        for (final d in days)
          Expanded(
            child: ForecastDay(
              day: d,
              lo: lo,
              span: max(hi - lo, 1),
              large: true,
            ),
          ),
      ],
    );
  }
}
