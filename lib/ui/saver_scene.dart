import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../cards/env.dart';
import '../config/screensaver.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../util/fmt.dart';
import '../util/icons.dart';
import 'theme.dart';

/// The screensaver for a holiday, `scene: christmas`: a snowy evening with a
/// lit tree, the time, the date and the temperature outside. After
/// `scene_until` it steps aside for [after], the usual screen.
///
/// The landscape is painted once into a picture the size of the screen; only
/// the snow and the lights on the tree are drawn per step.
class SaverScene extends StatefulWidget {
  const SaverScene({
    super.key,
    required this.config,
    required this.env,
    required this.after,
  });
  final ScreensaverConfig config;
  final PanelEnv env;
  final Widget after;

  @override
  State<SaverScene> createState() => _SaverSceneState();
}

class _SaverSceneState extends State<SaverScene> {
  static const _step = Duration(milliseconds: 50);
  final _seconds = ValueNotifier<double>(0);
  Timer? _minute, _snow;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _arm();
    if (widget.config.sceneOn(_now)) {
      _snow = Timer.periodic(
        _step,
        (_) => _seconds.value += _step.inMilliseconds / 1000,
      );
    }
  }

  @override
  void dispose() {
    _minute?.cancel();
    _snow?.cancel();
    _seconds.dispose();
    super.dispose();
  }

  void _arm() {
    _now = DateTime.now();
    if (!widget.config.sceneOn(_now)) {
      _snow?.cancel();
      return;
    }
    final wait = 60000 - (_now.millisecondsSinceEpoch % 60000) + 20;
    _minute = Timer(Duration(milliseconds: wait), () {
      if (mounted) setState(_arm);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.config.sceneOn(_now)) return widget.after;
    return MediaQuery.withNoTextScaling(
      child: Stack(
        fit: StackFit.expand,
        children: [
          _Landscape(seconds: _seconds),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 22, 28, 0),
              child: Align(alignment: Alignment.topLeft, child: _words()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _words() {
    final h = widget.config.hour24
        ? '${_now.hour}'.padLeft(2, '0')
        : '${_now.hour % 12 == 0 ? 12 : _now.hour % 12}';
    final id = widget.config.weather;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$h:${'${_now.minute}'.padLeft(2, '0')}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 112,
            height: 1,
            fontWeight: FontWeight.w300,
            letterSpacing: -4,
            fontFeatures: Ns.tabular,
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  L.of(context).longDate(_now),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _small,
                ),
              ),
              if (id != null)
                ValueListenableBuilder<HaState?>(
                  valueListenable: widget.env.states.listen(id),
                  builder: (_, s, _) {
                    final temp = s?.numAttr('temperature');
                    if (s == null || s.isBroken || temp == null) {
                      return const SizedBox();
                    }
                    return Row(
                      children: [
                        const SizedBox(width: 18),
                        Icon(
                          mdi(weatherIcons[s.state] ?? 'mdi:weather-cloudy'),
                          size: 24,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 7),
                        Text('${fmt(temp, 0)}°', style: _small),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  static const _small = TextStyle(
    color: Color(0xE6FFFFFF),
    fontSize: 20,
    fontWeight: FontWeight.w500,
  );
}

class _Landscape extends StatefulWidget {
  const _Landscape({required this.seconds});
  final ValueNotifier<double> seconds;

  @override
  State<_Landscape> createState() => _LandscapeState();
}

class _LandscapeState extends State<_Landscape> {
  ui.Image? _still;
  Size? _size;

  @override
  void dispose() {
    _still?.dispose();
    super.dispose();
  }

  void _draw(Size size, double ratio) {
    if (_size == size || size.isEmpty) return;
    _size = size;
    _still?.dispose();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(ratio);
    _Evening(size).paint(canvas);
    final picture = recorder.endRecording();
    _still = picture.toImageSync(
      (size.width * ratio).round(),
      (size.height * ratio).round(),
    );
    picture.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _draw(box.biggest, MediaQuery.devicePixelRatioOf(context));
      return RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _SnowPainter(_still, widget.seconds),
        ),
      );
    },
  );
}

/// Where the decorated tree stands, for the still and for its lights.
({Offset top, double height}) _tree(Size s) =>
    (top: Offset(s.width * .76, s.height * .42), height: s.height * .44);

/// Half the tree's width at [t] of its height, without the branches' steps.
double _half(double height, double t) => height * .33 * t;

/// What does not move.
class _Evening {
  _Evening(this.size);
  final Size size;
  double get w => size.width;
  double get h => size.height;

  void paint(Canvas c) {
    final all = Offset.zero & size;
    c.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h * .8),
          const [Color(0xFF0A1530), Color(0xFF1B3157), Color(0xFF4C6690)],
          const [0, .55, 1],
        ),
    );
    final r = Random(24);
    for (var i = 0; i < 46; i++) {
      c.drawCircle(
        Offset(r.nextDouble() * w, r.nextDouble() * h * .55),
        .5 + r.nextDouble() * .8,
        Paint()
          ..color = Colors.white.withValues(alpha: .2 + r.nextDouble() * .5),
      );
    }
    _hill(c, .66, .035, 1.2, const Color(0xFF6C86AE), const Color(0xFF4B6590));
    for (var i = 0; i < 17; i++) {
      final x = w * (i + r.nextDouble() * .8) / 16.5;
      _spruce(
        c,
        Offset(x, h * (.735 + r.nextDouble() * .02)),
        h * (.09 + r.nextDouble() * .075),
        const Color(0xFF243B60),
        const Color(0xFF7690B8),
      );
    }
    _hill(c, .725, .02, 3.6, const Color(0xFFA9BEDC), const Color(0xFF7F99C2));
    _house(c, Offset(w * .2, h * .80), h * .115);
    for (final (x, y, s) in const [
      (.03, .83, .2),
      (.40, .81, .15),
      (.47, .825, .19),
    ]) {
      _spruce(
        c,
        Offset(w * x, h * y),
        h * s,
        const Color(0xFF1D3A4A),
        const Color(0xFFC9D8EC),
      );
    }
    _hill(c, .83, .022, 5.1, const Color(0xFFEAF1FA), const Color(0xFFB4C6E0));
    _christmasTree(c);
  }

  void _hill(Canvas c, double y, double wave, double phase, Color a, Color b) {
    final p = Path()..moveTo(0, h);
    for (var x = 0.0; x <= w + 8; x += 8) {
      p.lineTo(x, h * (y + wave * sin(x / w * 4.4 + phase)));
    }
    p
      ..lineTo(w, h)
      ..close();
    c.drawPath(
      p,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, h * (y - wave)),
          Offset(0, h * min(y + .22, 1)),
          [a, b],
        ),
    );
  }

  /// [foot] is the middle of the trunk's end.
  void _spruce(Canvas c, Offset foot, double height, Color green, Color snow) {
    final top = foot.translate(0, -height);
    c.drawRect(
      Rect.fromCenter(
        center: foot.translate(0, -height * .05),
        width: height * .07,
        height: height * .12,
      ),
      Paint()..color = const Color(0xFF2B2A38),
    );
    for (var i = 3; i >= 0; i--) {
      final from = top.dy + height * .18 * i, to = from + height * .36;
      final half = height * (.12 + .065 * i);
      c.drawPath(_tier(foot.dx, from, to, half), Paint()..color = green);
      c.drawPath(
        _tier(foot.dx, from, from + (to - from) * .45, half * .47),
        Paint()..color = snow.withValues(alpha: .85),
      );
    }
  }

  static Path _tier(double x, double from, double to, double half) => Path()
    ..moveTo(x, from)
    ..quadraticBezierTo(x + half * .35, from + (to - from) * .7, x + half, to)
    ..quadraticBezierTo(x, to + (to - from) * .16, x - half, to)
    ..quadraticBezierTo(x - half * .35, from + (to - from) * .7, x, from)
    ..close();

  void _house(Canvas c, Offset foot, double s) {
    final wall = Rect.fromLTRB(
      foot.dx - s * .8,
      foot.dy - s * .7,
      foot.dx + s * .8,
      foot.dy + s * .15,
    );
    c.drawRect(wall, Paint()..color = const Color(0xFF3A2F3F));
    c.drawRect(
      Rect.fromLTWH(foot.dx + s * .3, wall.top - s * .72, s * .2, s * .5),
      Paint()..color = const Color(0xFF332A39),
    );
    c.drawPath(
      Path()
        ..moveTo(foot.dx, wall.top - s * .68)
        ..lineTo(wall.right + s * .2, wall.top + s * .06)
        ..lineTo(wall.left - s * .2, wall.top + s * .06)
        ..close(),
      Paint()..color = const Color(0xFFE6EEF9),
    );
    for (final x in [-.5, .12]) {
      final window = Rect.fromLTWH(
        foot.dx + s * x,
        wall.top + s * .22,
        s * .36,
        s * .34,
      );
      _glow(c, window.center, s * .75, const Color(0xFFFFB85C), .45);
      c.drawRRect(
        RRect.fromRectAndRadius(window, const Radius.circular(2)),
        Paint()..color = const Color(0xFFFFD58A),
      );
      final bar = Paint()
        ..color = const Color(0xFF5A4038)
        ..strokeWidth = 1.2;
      c.drawLine(window.topCenter, window.bottomCenter, bar);
      c.drawLine(window.centerLeft, window.centerRight, bar);
    }
  }

  void _christmasTree(Canvas c) {
    final (:top, :height) = _tree(size);
    final foot = top.translate(0, height);
    _glow(
      c,
      top.translate(0, height * .55),
      height * .75,
      const Color(0xFFFFC46B),
      .30,
    );
    c.drawOval(
      Rect.fromCenter(
        center: foot.translate(0, 5),
        width: height * .72,
        height: height * .09,
      ),
      Paint()..color = const Color(0x553F5880),
    );
    c.drawRect(
      Rect.fromCenter(
        center: foot.translate(0, -height * .02),
        width: height * .07,
        height: height * .12,
      ),
      Paint()..color = const Color(0xFF4A3530),
    );
    const tiers = 5;
    for (var i = tiers - 1; i >= 0; i--) {
      final from = top.dy + height * .165 * i, to = from + height * .27;
      final half = _half(height, (to - top.dy) / height) * 1.05;
      c.drawPath(
        _tier(top.dx, from, to, half),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(top.dx - half, to),
            Offset(top.dx + half, from),
            const [Color(0xFF0F3B33), Color(0xFF23695A)],
          ),
      );
      // snow lying on the ends of the branches
      final snow = Paint()
        ..color = const Color(0xD9EDF4FC)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = height * .014;
      for (final side in [-1.0, 1.0]) {
        c.drawPath(
          Path()
            ..moveTo(top.dx + side * half * .97, to - 1)
            ..quadraticBezierTo(
              top.dx + side * half * .62,
              to - (to - from) * .17,
              top.dx + side * half * .5,
              to - (to - from) * .33,
            ),
          snow,
        );
      }
    }
    _glow(c, top, height * .2, const Color(0xFFFFE3A0), .8);
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final a = -pi / 2 + i * pi / 5, r = height * (i.isEven ? .062 : .027);
      final p = top + Offset(cos(a), sin(a)) * r;
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    c.drawPath(star..close(), Paint()..color = const Color(0xFFFFE9B0));
  }

  static void _glow(Canvas c, Offset at, double r, Color color, double alpha) =>
      c.drawCircle(
        at,
        r,
        Paint()
          ..shader = ui.Gradient.radial(at, r, [
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0),
          ]),
      );
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.still, this.seconds) : super(repaint: seconds);
  final ui.Image? still;
  final ValueNotifier<double> seconds;

  static final _random = Random(7);
  static final _flakes = [
    for (var i = 0; i < 60; i++)
      (
        x: _random.nextDouble(),
        y: _random.nextDouble(),
        // nearer flakes are larger and fall faster
        near: _random.nextDouble(),
        phase: _random.nextDouble() * 2 * pi,
      ),
  ];

  static const _colors = [
    Color(0xFFFFD27A),
    Color(0xFFFF7A6B),
    Color(0xFFFFF1CF),
    Color(0xFF8FD3FF),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final still = this.still, t = seconds.value;
    if (still != null) {
      canvas.drawImageRect(
        still,
        Offset.zero & Size(still.width.toDouble(), still.height.toDouble()),
        Offset.zero & size,
        Paint(),
      );
    }
    final (:top, :height) = _tree(size);
    final p = Paint();
    for (var row = 1; row <= 5; row++) {
      final down = .07 + row * .165, half = _half(height, down) * .84;
      for (var i = 0; i <= row; i++) {
        final u = i / row * 2 - 1, n = row * 7 + i;
        final at = top.translate(
          half * u,
          height * (down + .035 * (1 - u * u)),
        );
        final lit = .62 + .38 * sin(t * (.7 + n % 3 * .25) + n * 1.9);
        final color = _colors[n % _colors.length];
        canvas.drawCircle(
          at,
          height * .032,
          p..color = color.withValues(alpha: .28 * lit),
        );
        canvas.drawCircle(
          at,
          height * .0125,
          p..color = color.withValues(alpha: .45 + .55 * lit),
        );
      }
    }
    for (final f in _flakes) {
      final y = (f.y + t * (.018 + .035 * f.near)) % 1.0;
      final x = (f.x + .018 * sin(t * .5 + f.phase)) % 1.0;
      canvas.drawCircle(
        Offset(x * size.width, y * (size.height + 8) - 4),
        (.9 + 1.9 * f.near) * size.height / 480,
        p..color = Colors.white.withValues(alpha: .35 + .5 * f.near),
      );
    }
  }

  @override
  bool shouldRepaint(_SnowPainter old) => old.still != still;
}
