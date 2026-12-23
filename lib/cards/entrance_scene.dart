import 'package:flutter/material.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../ui/theme.dart';

/// Something is open, or on that is better off.
const entranceWarn = Color(0xFFFFA63D);

/// The garage and the sliding gate as they stand. Only the two leaves move,
/// each one picture slid behind a clip; everything else is painted once.
class EntranceScene extends StatelessWidget {
  const EntranceScene({
    super.key,
    required this.garage,
    required this.gate,
    required this.gateLeft,
    required this.car,
  });

  /// How far open, 0 to 1; null while it is not known.
  final double? garage, gate;

  /// Which way the gate goes to open.
  final bool gateLeft;
  final bool car;

  static const size = Size(480, 122);
  static const _door = Rect.fromLTWH(42, 38, 146, 84);
  static const _gate = Rect.fromLTWH(268, 60, 188, 62);

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: size,
    child: Stack(
      children: [
        const Positioned.fill(
          child: RepaintBoundary(child: CustomPaint(painter: _Buildings())),
        ),
        Positioned.fromRect(
          rect: _door,
          child: Opacity(
            opacity: garage == null ? .35 : 1,
            child: GarageDoor(open: garage ?? 0, car: car),
          ),
        ),
        Positioned.fromRect(
          rect: _gate,
          child: Opacity(
            opacity: gate == null ? .35 : 1,
            child: ClipRect(
              child: _Slide(
                // a sliding gate keeps its end in sight
                to: Offset((gate ?? 0) * (gateLeft ? -.88 : .88), 0),
                child: const RepaintBoundary(
                  child: CustomPaint(painter: _Bars(), size: Size.infinite),
                ),
              ),
            ),
          ),
        ),
        const Positioned.fill(
          child: RepaintBoundary(child: CustomPaint(painter: _Posts())),
        ),
      ],
    ),
  );
}

/// A sectional door over a lit garage, [open] from 0 to 1.
class GarageDoor extends StatelessWidget {
  const GarageDoor({super.key, required this.open, this.car = false});
  final double open;
  final bool car;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: LayoutBuilder(
      builder: (_, box) => Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFFFFDF9E)),
          if (car)
            Align(
              alignment: Alignment.bottomCenter,
              child: Transform.translate(
                offset: Offset(0, box.maxHeight * .1),
                child: Icon(
                  MdiIcons.carBack,
                  size: box.biggest.shortestSide * .95,
                  color: const Color(0xFFC7362F),
                ),
              ),
            ),
          _Slide(
            to: Offset(0, -open),
            child: RepaintBoundary(
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: open <= 0
                      ? null
                      : const Border(
                          bottom: BorderSide(color: entranceWarn, width: 4),
                        ),
                ),
                child: const CustomPaint(
                  painter: _Slats(),
                  size: Size.infinite,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Slide extends StatelessWidget {
  const _Slide({required this.to, required this.child});
  final Offset to;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Offset>(
    tween: Tween(end: to),
    duration: const Duration(milliseconds: 700),
    curve: Curves.easeInOut,
    builder: (_, v, child) =>
        FractionalTranslation(translation: v, child: child),
    child: child,
  );
}

abstract class _Still extends CustomPainter {
  const _Still();
  @override
  bool shouldRepaint(covariant CustomPainter old) => false;

  static void box(
    Canvas c,
    double l,
    double t,
    double w,
    double h,
    Color color,
  ) => c.drawRect(Rect.fromLTWH(l, t, w, h), Paint()..color = color);
}

class _Buildings extends _Still {
  const _Buildings();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(14, 26)
        ..lineTo(115, 0)
        ..lineTo(216, 26)
        ..close(),
      Paint()..color = const Color(0xFF2A3242),
    );
    _Still.box(canvas, 22, 24, 186, 98, const Color(0xFF39435A));
  }
}

class _Posts extends _Still {
  const _Posts();

  @override
  void paint(Canvas canvas, Size size) {
    for (final x in [256.0, 456.0]) {
      _Still.box(canvas, x, 52, 12, 70, const Color(0xFF6B7588));
      canvas.drawCircle(Offset(x + 6, 47), 5, Paint()..color = Ns.amber);
    }
  }
}

class _Bars extends _Still {
  const _Bars();

  @override
  void paint(Canvas canvas, Size size) {
    for (var x = 6.0; x < size.width; x += 13) {
      _Still.box(canvas, x, 8, 5, size.height - 8, const Color(0xFF8793A6));
    }
    const rail = Color(0xFFA3AEC0);
    _Still.box(canvas, 0, 4, size.width, 5, rail);
    _Still.box(canvas, 0, size.height - 8, size.width, 5, rail);
  }
}

class _Slats extends _Still {
  const _Slats();

  @override
  void paint(Canvas canvas, Size size) {
    _Still.box(canvas, 0, 0, size.width, size.height, const Color(0xFF434C5A));
    final n = (size.height / 10.5).round().clamp(4, 12), h = size.height / n;
    for (var i = 0; i < n; i++) {
      _Still.box(
        canvas,
        0,
        i * h,
        size.width,
        h - 1.5,
        const Color(0xFF5F6A7B),
      );
    }
  }
}
