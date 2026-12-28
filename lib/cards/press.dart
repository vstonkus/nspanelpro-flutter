import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import '../ui/theme.dart';
import 'entrance_scene.dart';

/// A button that sends one command. What became of it stands in the button for
/// a moment.
class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.icon,
    required this.label,
    required this.run,
    this.showLabel = true,
    this.enabled = true,
    this.selected = false,
    this.sayDone = true,
    this.color = Ns.surface2,
    this.iconColor,
    this.note,
    this.iconSize = 28,
    this.labelSize = 15.5,
    this.selectedColor = entranceWarn,
    this.wide = false,
    this.noteColor = Ns.muted,
    this.badge,
    this.onBadge,
    this.picture,
    this.onLongPress,
    this.border,
  });
  final IconData icon;
  final String label;

  /// Whether Home Assistant took it.
  final Future<bool> Function() run;
  final bool showLabel, enabled, selected, sayDone;
  final Color color;
  final Color? iconColor;
  final String? note;
  final double iconSize, labelSize;
  final Color selectedColor, noteColor;

  /// The icon beside the words, from the left edge.
  final bool wide;

  /// A small sign in the corner, and what a tap on it does; the corner around
  /// it counts too.
  final IconData? badge;
  final VoidCallback? onBadge;

  /// In place of the icon.
  final Widget? picture;

  /// Works on a disabled button too: it only opens a page.
  final VoidCallback? onLongPress;
  final Color? border;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  String? _says;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _say(String text) {
    if (!mounted) return;
    _timer?.cancel();
    setState(() => _says = text);
    _timer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _says = null);
    });
  }

  Future<void> _run() async {
    HapticFeedback.mediumImpact();
    final tr = L.of(context);
    final ok = await widget.run();
    if (!ok) {
      _say(tr.scriptFailed);
    } else if (widget.sayDone) {
      _say(tr.scriptDone);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.selected ? Ns.ground : Ns.text;
    final says = _says, word = says ?? (widget.showLabel ? widget.label : null);
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? _run : null,
        onLongPress: widget.onLongPress,
        child: Opacity(
          opacity: widget.enabled ? 1 : .45,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
            decoration: BoxDecoration(
              color: widget.selected ? widget.selectedColor : widget.color,
              borderRadius: BorderRadius.circular(18),
            ),
            foregroundDecoration: widget.border == null
                ? null
                : BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: widget.border!, width: 2.5),
                  ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Align(
                  alignment: widget.wide
                      ? Alignment.centerLeft
                      : Alignment.center,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Flex(
                      direction: widget.wide ? Axis.horizontal : Axis.vertical,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.wide) const SizedBox(width: 9),
                        widget.picture ??
                            Icon(
                              widget.icon,
                              size: widget.iconSize,
                              color: widget.selected
                                  ? fg
                                  : widget.iconColor ?? fg,
                            ),
                        if (word != null || widget.note != null)
                          SizedBox(width: widget.wide ? 12 : 0, height: 3),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: widget.wide
                              ? CrossAxisAlignment.start
                              : CrossAxisAlignment.center,
                          children: [
                            if (word != null)
                              Text(
                                word,
                                style: TextStyle(
                                  color: fg,
                                  fontSize: widget.labelSize,
                                  height: 1.15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            if (widget.note != null && says == null)
                              Text(
                                widget.note!,
                                style: TextStyle(
                                  color: widget.selected
                                      ? fg
                                      : widget.noteColor,
                                  fontSize: widget.wide
                                      ? 15
                                      : widget.picture != null
                                      ? 14
                                      : 13.5,
                                  height: widget.wide ? 1.3 : 1.15,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: Ns.tabular,
                                ),
                              ),
                          ],
                        ),
                        if (widget.wide) const SizedBox(width: 6),
                      ],
                    ),
                  ),
                ),
                if (widget.badge != null)
                  Align(
                    alignment: Alignment.topRight,
                    child: GestureDetector(
                      key: const ValueKey('badge'),
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onBadge,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(30, 5, 5, 30),
                        child: Icon(
                          widget.badge,
                          size: 26,
                          color: entranceWarn,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
