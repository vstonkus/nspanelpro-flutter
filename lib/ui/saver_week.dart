import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../cards/climate_control.dart';
import '../cards/climate_page.dart';
import '../cards/env.dart';
import '../cards/forecast_feed.dart';
import '../config/dashboard.dart';
import '../config/screensaver.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../util/fmt.dart';
import '../util/icons.dart';
import 'theme.dart';

/// The screensaver with `style: week`: a big clock with the weather now, the
/// coming five days as bars on one temperature scale, and up to three
/// readings of the house. Nothing on it moves, so it costs one frame a
/// minute; the forecast is one subscription for as long as it is up.
class SaverWeek extends StatefulWidget {
  const SaverWeek({super.key, required this.config, required this.env});
  final ScreensaverConfig config;
  final PanelEnv env;

  @override
  State<SaverWeek> createState() => _SaverWeekState();
}

class _SaverWeekState extends State<SaverWeek> with ForecastFeed<SaverWeek> {
  @override
  PanelEnv get forecastEnv => widget.env;
  @override
  CardConfig get forecastConfig => {
    'entity': widget.config.weather,
    'forecast_type': 'daily',
    'forecast_count': 5,
    'show_forecast': widget.config.weather != null,
  };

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
    final boxes = widget.config.boxes;
    return MediaQuery.withNoTextScaling(
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment(-.4, 1),
            colors: [Color(0xFF101A2B), Ns.ground],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
            child: ValueListenableBuilder<HaState?>(
              valueListenable: widget.env.states.listen(
                widget.config.weather ?? '',
              ),
              builder: (_, s, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: 138, child: _top(s)),
                  const SizedBox(height: 8),
                  Expanded(child: _days(s)),
                  if (boxes.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 68,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (i, b) in boxes.indexed) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(
                              child: _Box(config: b, env: widget.env),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _top(HaState? s) {
    final hour = widget.config.hour24 || _now.hour % 12 == 0
        ? (widget.config.hour24 ? _now.hour : 12)
        : _now.hour % 12;
    final hh = widget.config.hour24 ? '$hour'.padLeft(2, '0') : '$hour';
    final mm = '${_now.minute}'.padLeft(2, '0');
    final temp = s?.numAttr('temperature');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 104,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '$hh:$mm',
                    style: const TextStyle(
                      color: Ns.text,
                      fontSize: 104,
                      height: 1,
                      fontWeight: FontWeight.w300,
                      letterSpacing: -4,
                      fontFeatures: Ns.tabular,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 6, top: 4),
                child: Text(
                  L.of(context).longDate(_now),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Ns.muted,
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (s != null && !s.isBroken)
          SizedBox(
            width: 100,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Icon(
                  mdi(weatherIcons[s.state] ?? 'mdi:weather-cloudy'),
                  size: 62,
                  color: Ns.sky,
                ),
                const SizedBox(height: 4),
                if (temp != null)
                  Text(
                    '${fmt(temp, 0)}°',
                    style: const TextStyle(
                      color: Ns.text,
                      fontSize: 36,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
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
            child: _Day(day: d, lo: lo, span: max(hi - lo, 1)),
          ),
        // fewer days than five keep the height of a day
        for (var i = days.length; i < 5; i++) const Expanded(child: SizedBox()),
      ],
    );
  }
}

/// One day: its bar runs from the low to the high, on the scale all the days
/// share, so a cold day sits to the left of a warm one.
class _Day extends StatelessWidget {
  const _Day({required this.day, required this.lo, required this.span});
  final Map<dynamic, dynamic> day;
  final double lo, span;

  @override
  Widget build(BuildContext context) {
    final t = DateTime.tryParse('${day['datetime']}')?.toLocal();
    final high = (day['temperature'] as num?)?.toDouble();
    final low = (day['templow'] as num?)?.toDouble() ?? high;
    Widget degrees(double? v, Color color, FontWeight weight, TextAlign at) =>
        SizedBox(
          width: 40,
          child: Text(
            v == null ? '' : '${fmt(v, 0)}°'.replaceFirst('-0°', '0°'),
            textAlign: at,
            style: TextStyle(
              color: color,
              fontSize: 16.5,
              fontWeight: weight,
              fontFeatures: Ns.tabular,
            ),
          ),
        );
    return Row(
      children: [
        const SizedBox(width: 6),
        SizedBox(
          width: 60,
          child: Text(
            t == null ? '' : L.of(context).dayShort(t),
            style: const TextStyle(
              color: Ns.text,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Icon(
          mdi(weatherIcons[day['condition']] ?? 'mdi:weather-cloudy'),
          size: 26,
          color: const Color(0xFFC9D1DD),
        ),
        const SizedBox(width: 8),
        degrees(low, Ns.muted, FontWeight.w500, TextAlign.right),
        const SizedBox(width: 12),
        Expanded(
          child: LayoutBuilder(
            builder: (_, box) {
              final w = box.maxWidth;
              final from = low == null ? 0.0 : (low - lo) / span * w;
              final to = high == null ? 0.0 : (high - lo) / span * w;
              // a day of one temperature is still a dot
              final width = max(to - from, 8.0);
              return Container(
                height: 8,
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: const Color(0xFF262B34),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Container(
                  width: width,
                  margin: EdgeInsets.only(left: min(from, w - width)),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Ns.sky, Ns.amber]),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(width: 12),
        degrees(high, Ns.text, FontWeight.w700, TextAlign.left),
      ],
    );
  }
}

/// A reading of the house: sensors with their unit, side by side, or what an
/// air conditioner or ventilation unit is doing.
class _Box extends StatelessWidget {
  const _Box({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  String _value(String id, Strings tr) {
    final s = env.states.get(id);
    if (id.startsWith('climate.')) {
      return climateDoing(
        ClimateControl({...config, 'entity': id}, env),
        s,
        tr,
      );
    }
    if (s == null || s.isBroken) return '—';
    final v = num.tryParse(s.state);
    if (v == null) return tr.state(s.state);
    final unit = s.attr<String>('unit_of_measurement') ?? '';
    return unit.startsWith('°') ? '${fmt(v, 1)}°' : '${fmt(v, 0)}$unit';
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    final ids = [
      ?config.str('entity'),
      for (final e in config.listOr('entities')) '$e',
    ];
    return ListenableBuilder(
      listenable: Listenable.merge([for (final i in ids) env.states.listen(i)]),
      builder: (_, _) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Ns.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            if (config.str('icon') != null) ...[
              Icon(mdi(config.str('icon')), size: 25, color: Ns.muted),
              const SizedBox(width: 9),
            ],
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fit(
                    config.titleOr(
                      ids.isEmpty
                          ? ''
                          : friendlyName(env.states.get(ids.first), ids.first),
                    ),
                    const TextStyle(
                      color: Ns.muted,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  _fit(
                    [for (final i in ids) _value(i, tr)].join(' · '),
                    const TextStyle(
                      color: Ns.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      fontFeatures: Ns.tabular,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _fit(String text, TextStyle style) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, maxLines: 1, style: style),
  );
}
