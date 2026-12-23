import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../config/dashboard.dart';
import 'env.dart';
import 'registry.dart';
import 'visible.dart';

/// `custom:layout-card` with a grid: columns, rows and named areas, as the
/// CSS says, except that the rows share the height of the screen. In a browser
/// the same dashboard is taller than the panel and scrolls; here everything
/// is in reach at once, and it scrolls only when there really is too much.
class GridLayoutCard extends StatelessWidget {
  const GridLayoutCard({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  static const gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final cards = config.maps('cards');
    final layout = config['layout'];
    final grid = CardGrid.parse(
      layout is Map ? layout.cast<String, dynamic>() : const {},
      [for (final c in cards) _area(c)],
    );
    return VisibleCards(
      cards: cards,
      env: env,
      builder: (_, shown) => LayoutBuilder(
        builder: (_, box) {
          final fit = grid.fit(box.maxHeight, gap);
          final all = SizedBox(
            height: fit.total,
            child: Stack(
              children: [
                for (final i in shown)
                  Positioned.fromRect(
                    key: ValueKey(i),
                    rect: grid.rect(i, box.maxWidth, fit.heights, gap),
                    child: RepaintBoundary(child: buildCard(cards[i], env)),
                  ),
              ],
            ),
          );
          return fit.total > box.maxHeight
              ? SingleChildScrollView(child: all)
              // Nothing scrolls, so a finger that goes up or down means
              // nothing. Without somebody to claim it, a slider would: the
              // last recognizer left wins, whatever the direction.
              : GestureDetector(onVerticalDragStart: (_) {}, child: all);
        },
      ),
    );
  }

  static String? _area(CardConfig c) {
    final v = c['view_layout'];
    return v is Map ? v['grid-area']?.toString() : null;
  }
}

/// Where each card of a grid goes. Cells are whole columns and rows.
class CardGrid {
  CardGrid._(this.columns, this.rows, this.cells);

  /// Each column's share of the width, and each row's height as configured.
  final List<double> columns, rows;

  /// Per card: first column, first row, columns, rows.
  final List<({int x, int y, int w, int h})> cells;

  /// What a card needs to be used with a finger: one that spans the page has
  /// its controls beside the name, a narrower one has them under it.
  static const wideMin = 76.0, wideMax = 84.0, narrowMin = 112.0;

  /// A row nobody gave a height.
  static const _row = 120.0;

  static CardGrid parse(Map<String, dynamic> layout, List<String?> cardAreas) {
    final areas = <String, ({int x, int y, int w, int h})>{};
    final names = [
      for (final m in RegExp(
        '"([^"]*)"|\'([^\']*)\'',
      ).allMatches('${layout['grid-template-areas'] ?? ''}'))
        (m[1] ?? m[2]!).trim().split(RegExp(r'\s+')),
    ];
    for (var y = 0; y < names.length; y++) {
      for (var x = 0; x < names[y].length; x++) {
        final n = names[y][x], a = areas[n];
        areas[n] = a == null
            ? (x: x, y: y, w: 1, h: 1)
            : (
                x: a.x,
                y: a.y,
                w: math.max(a.w, x - a.x + 1),
                h: math.max(a.h, y - a.y + 1),
              );
      }
    }
    final columns = _tracks(layout['grid-template-columns'], 1);
    final wanted = names.fold(1, (n, r) => math.max(n, r.length));
    while (columns.length < wanted) {
      columns.add(columns.isEmpty ? 1 : columns.last);
    }
    final rows = _tracks(layout['grid-template-rows'], _row);
    while (rows.length < names.length) {
      rows.add(_row);
    }

    // cards without an area of their own follow below, one after another
    var next = names.length * columns.length;
    final cells = [
      for (final a in cardAreas)
        areas[a] ??
            (x: next % columns.length, y: next++ ~/ columns.length, w: 1, h: 1),
    ];
    final used = cells.fold(0, (n, c) => math.max(n, c.y + c.h));
    while (rows.length < used) {
      rows.add(_row);
    }
    return CardGrid._(columns, rows.sublist(0, math.max(used, names.length)), cells);
  }

  /// `1fr 2fr`, `50% 50%`, `160px 160px`: only their proportions matter.
  /// Anything else (`auto`, `min-content`) counts as [other].
  static List<double> _tracks(dynamic v, double other) => [
    for (final t in '${v ?? ''}'.trim().split(RegExp(r'\s+')))
      if (t.isNotEmpty)
        switch (double.tryParse(t.replaceFirst(RegExp(r'(fr|%|px)$'), ''))) {
          final n? when n > 0 => n,
          _ => other,
        },
  ];

  bool _wide(int row) {
    final here = cells.where((c) => c.y <= row && row < c.y + c.h);
    return here.isNotEmpty && here.every((c) => c.w == columns.length && c.h == 1);
  }

  /// Row heights that fill [height]. Rows of page-wide cards take no more
  /// than they can use and leave the rest to the others.
  ({List<double> heights, double total}) fit(double height, double gap) {
    final gaps = gap * math.max(0, rows.length - 1);
    ({List<double> heights, double total}) done(List<double> h) =>
        (heights: h, total: h.fold(gaps, (a, b) => a + b));
    // in a list, without a height to fill: as configured
    if (!height.isFinite || rows.isEmpty) return done(rows);

    final wide = [for (var i = 0; i < rows.length; i++) _wide(i)];
    final least = [for (final w in wide) w ? wideMin : narrowMin];
    final room = height - gaps;
    if (least.fold(0.0, (a, b) => a + b) > room) return done(least);

    final sum = rows.fold(0.0, (a, b) => a + b);
    final share = [for (final r in rows) r / sum * room];
    // settle the rows that hit a limit, share what is left by configured height
    final fixed = <int, double>{
      if (wide.contains(false))
        for (var i = 0; i < rows.length; i++)
          if (wide[i]) i: share[i].clamp(wideMin, wideMax),
    };
    while (true) {
      final left = room - fixed.values.fold(0.0, (a, b) => a + b);
      final open = [
        for (var i = 0; i < rows.length; i++)
          if (!fixed.containsKey(i)) i,
      ];
      final openSum = open.fold(0.0, (a, i) => a + rows[i]);
      for (final i in open) {
        share[i] = rows[i] / openSum * left;
      }
      final short = open.where((i) => share[i] < least[i]).toList();
      if (short.isEmpty) break;
      for (final i in short) {
        fixed[i] = least[i];
      }
    }
    return done([for (var i = 0; i < rows.length; i++) fixed[i] ?? share[i]]);
  }

  Rect rect(int card, double width, List<double> heights, double gap) {
    final c = cells[card];
    final room = width - gap * (columns.length - 1);
    final sum = columns.fold(0.0, (a, b) => a + b);
    double across(int from, int n) => columns
        .skip(from)
        .take(n)
        .fold(0.0, (a, f) => a + f / sum * room);
    double down(int from, int n) =>
        heights.skip(from).take(n).fold(0.0, (a, b) => a + b);
    return Rect.fromLTWH(
      across(0, c.x) + gap * c.x,
      down(0, c.y) + gap * c.y,
      across(c.x, c.w) + gap * (c.w - 1),
      down(c.y, c.h) + gap * (c.h - 1),
    );
  }
}
