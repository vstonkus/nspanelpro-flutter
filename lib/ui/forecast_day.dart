import 'dart:math';

import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../util/fmt.dart';
import '../util/icons.dart';
import '../util/weather.dart';
import 'theme.dart';

/// One day: its bar runs from the low to the high, on the scale all the days
/// share, so a cold day sits to the left of a warm one. [large] is a row of a page: a
/// date beside the weekday, and the rain when there is any to speak of.
class ForecastDay extends StatelessWidget {
  const ForecastDay({
    super.key,
    required this.day,
    required this.lo,
    required this.span,
    this.large = false,
  });
  final Map<dynamic, dynamic> day;
  final double lo, span;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = DateTime.tryParse('${day['datetime']}')?.toLocal();
    final high = (day['temperature'] as num?)?.toDouble();
    final low = (day['templow'] as num?)?.toDouble() ?? high;
    final now = DateTime.now();
    final today =
        t != null &&
        t.year == now.year &&
        t.month == now.month &&
        t.day == now.day;
    final tr = L.of(context);
    final rain = large ? rainOf(day) : null;
    Widget degrees(double? v, Color color, FontWeight weight, TextAlign at) =>
        SizedBox(
          width: large ? 46 : 40,
          child: Text(
            v == null ? '' : '${fmt(v, 0)}°'.replaceFirst('-0°', '0°'),
            textAlign: at,
            style: TextStyle(
              color: color,
              fontSize: large ? 21 : 16.5,
              fontWeight: weight,
              fontFeatures: Ns.tabular,
            ),
          ),
        );
    return Row(
      children: [
        const SizedBox(width: 6),
        Container(
          width: large ? 92 : 60,
          padding: EdgeInsets.only(right: large ? 10 : 0),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              t == null
                  ? ''
                  : !large
                  ? tr.dayShort(t)
                  : today
                  ? tr.calToday
                  : '${tr.dayShort(t)} ${t.day}',
              maxLines: 1,
              style: TextStyle(
                color: Ns.text,
                fontSize: large ? 20 : 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        Icon(
          mdi(weatherIcons[day['condition']] ?? 'mdi:weather-cloudy'),
          size: large ? 34 : 26,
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
        if (large)
          SizedBox(
            width: 58,
            child: rain == null || !rain.wet
                ? null
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final part in rain.text.split(' · '))
                        Text(
                          part,
                          maxLines: 1,
                          style: const TextStyle(
                            color: Ns.sky,
                            fontSize: 15,
                            height: 1.2,
                            fontWeight: FontWeight.w600,
                            fontFeatures: Ns.tabular,
                          ),
                        ),
                    ],
                  ),
          ),
      ],
    );
  }
}
