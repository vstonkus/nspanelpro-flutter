import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../util/icons.dart';
import 'echo.dart';
import 'light_capabilities.dart';
import 'light_controls.dart';

/// How warm a white lamp is, on its page: the kelvins with − and +, a slider
/// from the warmest to the coolest the lamp can do, and the presets as places
/// to jump to. The lamp follows the finger, so it can be set by eye.
class LightTemperature extends StatefulWidget {
  const LightTemperature({
    super.key,
    required this.controls,
    required this.state,
    required this.echoMs,
  });
  final LightControls controls;
  final HaState? state;
  final int echoMs;

  @override
  State<LightTemperature> createState() => _LightTemperatureState();
}

class _LightTemperatureState extends State<LightTemperature> with EchoMixin {
  /// Often enough to follow, not so often that the lamp falls behind.
  static const _every = Duration(milliseconds: 250);
  static const _pad = 8.0, _step = LightControls.kelvinStep;

  LightControls get controls => widget.controls;
  Timer? _pace;
  int? _sent;
  double _last = 0;
  bool _cancelled = false;

  @override
  void dispose() {
    _pace?.cancel();
    super.dispose();
  }

  void _send(double kelvin) {
    final k = controls.kelvin(kelvin);
    if (k == _sent) return;
    _sent = k;
    controls.call('turn_on', {'color_temp_kelvin': k});
  }

  void _start(double k) {
    dragging = true;
    _sent = null;
    HapticFeedback.selectionClick();
    _move(k);
  }

  void _move(double k) {
    if (!dragging) return;
    setLocal(_last = k);
    if (_pace == null) _next();
  }

  void _next() {
    _pace = null;
    if (!mounted || !dragging || controls.kelvin(_last) == _sent) return;
    _send(_last);
    _pace = Timer(_every, _next);
  }

  void _end() {
    if (!dragging) return;
    dragging = false;
    _pace?.cancel();
    _pace = null;
    if (!_cancelled) _send(_last);
    holdLocal((_sent ?? _last).toDouble(), widget.echoMs);
  }

  void _set(double k) {
    _sent = null;
    _send(k);
    holdLocal(_sent!.toDouble(), widget.echoMs);
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    final s = widget.state;
    final on = s?.isOn ?? false;
    final (:lo, :hi) = controls.kelvinRange;
    final now = display(
      (on ? s!.numAttr('color_temp_kelvin')?.toDouble() : null) ?? double.nan,
    );
    final known = !now.isNaN;
    // lamps answer in their own steps: 4049 is the 4050 that was asked for
    final rounded = known ? (now / _step).round() * _step : 0;
    VoidCallback? by(int d) => known && LightCapabilities(s).available
        ? () {
            HapticFeedback.lightImpact();
            _set((rounded + d).toDouble());
          }
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 58,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: SheetNumber(known ? '$rounded K' : '—')),
              const SizedBox(width: 8),
              SizedBox(
                width: 160,
                child: SheetStepper(
                  less: 'warmer',
                  more: 'cooler',
                  onLess: by(-_step),
                  onMore: by(_step),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 72,
          child: _slider(lo, hi, known ? (now - lo) / (hi - lo) : null),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: SheetGrid(
            columns: 4,
            children: [
              for (final p in controls.c.maps('presets').take(3))
                if (p['color_temp_kelvin'] case final num k)
                  SheetTile(
                    icon: mdi(p.str('icon'), MdiIcons.thermometer),
                    label: p.str('name') ?? '',
                    color: controls.accent(s),
                    selected: known && rounded == controls.kelvin(k.toDouble()),
                    onTap: () => _set(k.toDouble()),
                  ),
              SheetTile(
                icon: MdiIcons.power,
                label: on ? tr.turnOff : tr.turnOn,
                onTap: () {
                  forgetLocal();
                  controls.call(on ? 'turn_off' : 'turn_on');
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _slider(double lo, double hi, double? value) => LayoutBuilder(
    builder: (_, box) {
      final thumb = box.maxHeight - 2 * _pad;
      final travel = box.maxWidth - 2 * _pad - thumb;
      double at(Offset p) =>
          lo +
          ((p.dx - _pad - thumb / 2) / travel).clamp(0.0, 1.0) * (hi - lo);
      return Listener(
        onPointerDown: (_) => _cancelled = false,
        onPointerCancel: (_) => _cancelled = true,
        child: GestureDetector(
          key: const ValueKey('temperature'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            HapticFeedback.lightImpact();
            _set(at(d.localPosition));
          },
          onHorizontalDragStart: (d) => _start(at(d.localPosition)),
          onHorizontalDragUpdate: (d) => _move(at(d.localPosition)),
          onHorizontalDragEnd: (_) => _end(),
          onHorizontalDragCancel: _end,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(36),
              gradient: const LinearGradient(
                colors: [
                  Color(0xFFFF9A3D),
                  Color(0xFFFFE9CF),
                  Color(0xFF9CC4FF),
                ],
              ),
            ),
            child: Stack(
              children: [
                if (value != null)
                  Positioned(
                    left: _pad + value.clamp(0.0, 1.0) * travel,
                    top: _pad,
                    width: thumb,
                    height: thumb,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(color: Ns.ground, width: 5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
