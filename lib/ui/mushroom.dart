import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'hold.dart';
import 'theme.dart';

/// Mushroom's look: a bordered dark card, a round tinted icon with the name
/// and the state beside it, and grey rounded controls. Its measures, a little
/// larger where a finger or an eye across the room needs it.
abstract final class Mush {
  static const border = Color(0x1FE1E1E1);
  static const control = Color(0x0DE1E1E1);
  static const disabled = Color(0xFF6F6F6F);
  static const blue = Color(0xFF2196F3);
  static const green = Color(0xFF4CAF50);
  static const orange = Color(0xFFFF9800);
  static const deepOrange = Color(0xFFFF5722);
  static const teal = Color(0xFF009688);

  static const radius = 12.0;
  static const _pad = 12.0, _icon = 44.0, _gap = 10.0, _controlMax = 52.0;

  /// From this width on, in a row too low for two lines, the controls go
  /// beside the name.
  static const _beside = 300.0, _low = 112.0;
  static const _controlsWidth = 212.0;

  /// How much larger things are drawn. On the tall panel (NSPanel Pro 120,
  /// 500x889) a pixel is a fifth smaller than on the square one, and there is
  /// height to spare.
  static double scaleOf(BuildContext context) {
    final s = MediaQuery.sizeOf(context);
    return s.height > s.width * 1.4 ? 1.2 : 1;
  }
}

class MushroomCard extends StatelessWidget {
  const MushroomCard({
    super.key,
    required this.icon,
    required this.color,
    required this.name,
    required this.state,
    this.broken = false,
    this.vertical = false,
    this.controls,
    this.onTap,
    this.onHold,
  });

  final IconData icon;

  /// The icon's colour, and its circle's; null is off.
  final Color? color;
  final String name, state;
  final bool broken;

  /// Mushroom's `layout: vertical`: the icon above the name, both centred.
  final bool vertical;

  /// The row of controls; null while there is nothing to set, and the name
  /// then sits in the middle.
  final Widget? controls;
  final VoidCallback? onTap, onHold;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: broken ? .5 : 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Ns.surface,
        borderRadius: BorderRadius.circular(Mush.radius),
        border: Border.all(color: Mush.border),
      ),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          // Behind the controls, not around them: what starts on a slider or
          // a button is never also a tap or a hold on the card.
          Positioned.fill(
            child: Hold(
              onHold: broken || onHold == null
                  ? null
                  : () {
                      HapticFeedback.mediumImpact();
                      onHold!();
                    },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: broken || onTap == null
                    ? null
                    : () {
                        HapticFeedback.lightImpact();
                        onTap!();
                      },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(Mush._pad),
            child: LayoutBuilder(builder: _content),
          ),
        ],
      ),
    ),
  );

  Widget _content(BuildContext context, BoxConstraints box) {
    // both lines, in the panel's text size
    final scaler = MediaQuery.textScalerOf(context);
    final k = Mush.scaleOf(context);
    final lines =
        (scaler.scale(_nameStyle.fontSize! * k) * _nameStyle.height! +
                scaler.scale(_stateStyle.fontSize! * k) * _stateStyle.height!)
            .ceilToDouble();
    final row = broken ? null : controls;
    final below = row == null ? 0.0 : Mush._gap + Mush._controlMax * k;
    final stackedHeight = Mush._icon * k + _iconGap + lines;
    // in a row too low for it, the icon goes beside the name after all
    final stacked = vertical && box.maxHeight >= stackedHeight + below;
    final headerHeight = stacked
        ? stackedHeight
        : lines.clamp(Mush._icon * k, 64.0 * k);
    final header = IgnorePointer(
      child: SizedBox(
        height: headerHeight,
        child: stacked ? _stacked(k) : _header(k),
      ),
    );
    if (row == null) {
      return box.maxHeight.isFinite
          ? Align(
              alignment: stacked ? Alignment.center : Alignment.centerLeft,
              child: header,
            )
          : header;
    }
    Widget sized(double h) => SizedBox(
      height: h.clamp(0.0, Mush._controlMax * k),
      // the gaps between the buttons belong to them, not to the card
      child: Listener(behavior: HitTestBehavior.opaque, child: row),
    );
    if (box.maxWidth >= Mush._beside && box.maxHeight < Mush._low - 2 * Mush._pad) {
      return Row(
        children: [
          Expanded(child: header),
          const SizedBox(width: Mush._gap),
          SizedBox(width: Mush._controlsWidth, child: sized(box.maxHeight)),
        ],
      );
    }
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: box.maxHeight.isFinite ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: Mush._gap),
        sized(box.maxHeight - headerHeight - Mush._gap),
      ],
    );
  }

  static const _iconGap = 8.0;

  Widget _header(double k) => Row(
    children: [
      _circle(k),
      const SizedBox(width: Mush._pad),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _lines(k, Alignment.centerLeft),
        ),
      ),
    ],
  );

  Widget _stacked(double k) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(child: _circle(k)),
      const SizedBox(height: _iconGap),
      Expanded(child: Column(children: _lines(k, Alignment.center))),
    ],
  );

  Widget _circle(double k) => Container(
    width: Mush._icon * k,
    height: Mush._icon * k,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: (color ?? Mush.disabled).withValues(alpha: .2),
    ),
    child: Icon(icon, size: 24 * k, color: color ?? Mush.disabled),
  );

  List<Widget> _lines(double k, Alignment at) => [
    // a long name gets a little smaller before it is cut
    Flexible(
      child: LayoutBuilder(
        builder: (_, box) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: at,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth / .8),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _nameStyle.copyWith(fontSize: _nameStyle.fontSize! * k),
            ),
          ),
        ),
      ),
    ),
    Text(
      state,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _stateStyle.copyWith(fontSize: _stateStyle.fontSize! * k),
    ),
  ];

  static const _nameStyle = TextStyle(
    color: Ns.text,
    fontSize: 16,
    height: 1.3,
    fontWeight: FontWeight.w700,
  );
  static const _stateStyle = TextStyle(
    color: Ns.muted,
    fontSize: 13,
    height: 1.3,
    fontWeight: FontWeight.w700,
    fontFeatures: Ns.tabular,
  );
}

/// The horizontal slider: a bar that fills to the value, set by dragging
/// anywhere on it or by a tap. [onInput] while the finger moves, [onCommit]
/// once when it lifts, [onCancel] when Android takes the touch away.
class MushroomSlider extends StatefulWidget {
  const MushroomSlider({
    super.key,
    required this.value,
    required this.color,
    this.min = 0,
    required this.onInput,
    required this.onCommit,
    required this.onCancel,
  });
  final double value, min;
  final Color color;
  final ValueChanged<double> onInput, onCommit;
  final VoidCallback onCancel;

  @override
  State<MushroomSlider> createState() => _MushroomSliderState();
}

class _MushroomSliderState extends State<MushroomSlider> {
  bool _dragging = false, _cancelled = false;
  double _last = 0;

  double _at(double x) =>
      (x / (context.size?.width ?? 1)).clamp(widget.min, 1.0);

  void _input(double x) {
    _last = _at(x);
    widget.onInput(_last);
  }

  void _end() {
    if (!_dragging) return;
    _dragging = false;
    // Flutter ends an accepted drag even for a PointerCancelEvent; only a
    // lifted finger may set anything.
    if (_cancelled) {
      widget.onCancel();
    } else {
      HapticFeedback.lightImpact();
      widget.onCommit(_last);
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _cancelled = false,
    onPointerCancel: (_) => _cancelled = true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) {
        HapticFeedback.lightImpact();
        widget.onCommit(_at(d.localPosition.dx));
      },
      onHorizontalDragStart: (d) {
        _dragging = true;
        _input(d.localPosition.dx);
      },
      onHorizontalDragUpdate: (d) => _input(d.localPosition.dx),
      onHorizontalDragEnd: (_) => _end(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Mush.radius),
        child: ColoredBox(
          color: widget.color.withValues(alpha: .2),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: widget.value),
            duration: _dragging
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            builder: (_, v, child) => FractionalTranslation(
              translation: Offset(v - 1, 0),
              child: child,
            ),
            child: ColoredBox(color: widget.color, child: const SizedBox.expand()),
          ),
        ),
      ),
    ),
  );
}

class MushroomButton extends StatelessWidget {
  const MushroomButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.width,
  });
  final IconData icon;

  /// Read out, not drawn.
  final String label;
  final VoidCallback? onTap;

  /// Lit up in this colour; null is plain grey.
  final Color? color;
  final double? width;

  @override
  Widget build(BuildContext context) => MushroomPress(
    label: label,
    onTap: onTap,
    child: Container(
      width: width,
      height: double.infinity,
      decoration: BoxDecoration(
        color: color?.withValues(alpha: .2) ?? Mush.control,
        borderRadius: BorderRadius.circular(Mush.radius),
      ),
      child: Icon(icon, size: 24, color: color ?? Ns.text),
    ),
  );
}

class MushroomPress extends StatelessWidget {
  const MushroomPress({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
  });
  final String label;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              onTap!();
            },
      child: Opacity(opacity: onTap == null ? .4 : 1, child: child),
    ),
  );
}
