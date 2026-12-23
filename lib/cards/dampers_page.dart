import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import 'env.dart';

void openDampersPage(
  BuildContext context,
  String unit,
  List<CardConfig> covers,
  PanelEnv env,
  Color accent,
) => showControlSheetBuilder(
  context,
  (_) => _DampersPage(unit: unit, covers: covers, env: env, accent: accent),
);

/// The dampers of a ventilation unit side by side, up to three.
class _DampersPage extends StatelessWidget {
  const _DampersPage({
    required this.unit,
    required this.covers,
    required this.env,
    required this.accent,
  });
  final String unit;
  final List<CardConfig> covers;
  final PanelEnv env;
  final Color accent;

  @override
  Widget build(BuildContext context) => ControlSheet(
    title: L.of(context).dampers,
    state: unit,
    value: 0,
    showLevel: false,
    accent: accent,
    fromTop: false,
    step: 1,
    actions: const [],
    detail: Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, c) in covers.take(3).indexed) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(
              child: _Damper(
                key: ValueKey(c['entity']),
                config: c,
                env: env,
                accent: accent,
                nameLines: covers.length > 2 ? 2 : 1,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class _Damper extends StatefulWidget {
  const _Damper({
    super.key,
    required this.config,
    required this.env,
    required this.accent,
    required this.nameLines,
  });
  final CardConfig config;
  final PanelEnv env;
  final Color accent;
  final int nameLines;

  @override
  State<_Damper> createState() => _DamperState();
}

class _DamperState extends State<_Damper> {
  static const _setPosition = 4;

  String get _entity => widget.config.str('entity') ?? '';
  late final ValueNotifier<HaState?> _states = widget.env.states.listen(
    _entity,
  );

  /// Where it was sent, or where the finger is. A damper takes many seconds,
  /// so this is shown until it has stopped moving.
  double? _asked;
  bool _dragging = false, _moved = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _states.addListener(_changed);
  }

  @override
  void dispose() {
    _states.removeListener(_changed);
    _timer?.cancel();
    super.dispose();
  }

  static bool _moving(HaState? s) =>
      s?.state == 'opening' || s?.state == 'closing';

  void _changed() {
    if (_dragging || _asked == null) return;
    if (_moving(_states.value)) {
      _moved = true;
      _timer?.cancel();
    } else if (_moved) {
      _forget();
    }
  }

  void _forget() {
    _timer?.cancel();
    _moved = false;
    if (mounted) setState(() => _asked = null);
  }

  void _ask(double v) {
    _timer?.cancel();
    _moved = _moving(_states.value);
    setState(() => _asked = v);
    // it never started: show what is
    if (!_moved) _timer = Timer(const Duration(seconds: 4), _forget);
  }

  void _call(String service, [Map<String, dynamic>? data]) =>
      widget.env.conn.callService('cover', service, {
        'entity_id': _entity,
        ...?data,
      });

  void _to(double v) {
    HapticFeedback.lightImpact();
    _ask(v);
    final s = _states.value;
    if (s != null && s.supports(_setPosition)) {
      _call('set_cover_position', {'position': (v * 100).round()});
    } else {
      _call(v > .5 ? 'open_cover' : 'close_cover');
    }
  }

  void _run(String service, double v) {
    _ask(v);
    _call(service);
  }

  void _stop() {
    _forget();
    _call('stop_cover');
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    return ValueListenableBuilder<HaState?>(
      valueListenable: _states,
      builder: (_, s, _) {
        final broken = s == null || s.isBroken;
        final real =
            s?.numAttr('current_position') ?? (s?.state == 'open' ? 100 : 0);
        final v = broken ? 0.0 : (_asked ?? (real / 100).clamp(0.0, 1.0));
        // the button of the way it goes stops it
        Widget button(String way, IconData icon, String label, VoidCallback run) {
          final stop = s?.state == way;
          return SizedBox(
            height: 58,
            child: SheetTile(
              icon: stop ? MdiIcons.stop : icon,
              label: stop ? tr.coverStop : label,
              selected: stop,
              color: widget.accent,
              onTap: stop ? _stop : run,
            ),
          );
        }

        return IgnorePointer(
          ignoring: broken,
          child: Opacity(
            opacity: broken ? .45 : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // as high in every column, so the buttons are in line
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: widget.nameLines > 1 ? 40 : 0,
                  ),
                  child: Center(
                    heightFactor: 1,
                    child: Text(
                      widget.config.titleOr(friendlyName(s, _entity)),
                      maxLines: widget.nameLines,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Ns.text,
                        fontSize: widget.nameLines > 1 ? 16 : 17,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                button(
                  'opening',
                  MdiIcons.arrowUp,
                  tr.coverOpen,
                  () => _run('open_cover', 1),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      LevelCapsule(
                        value: v,
                        accent: widget.accent,
                        radius: 24,
                        grip: false,
                        enabled: !broken,
                        onDragging: (d) {
                          _dragging = d;
                          if (!d) _forget();
                        },
                        onInput: (v) {
                          _timer?.cancel();
                          setState(() => _asked = v);
                        },
                        onCommit: _to,
                      ),
                      IgnorePointer(
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              broken
                                  ? tr.unavailable
                                  : '${(v * 100).round()}%',
                              style: TextStyle(
                                color: Ns.text,
                                fontSize: broken ? 17 : 38,
                                fontWeight: FontWeight.w700,
                                fontFeatures: Ns.tabular,
                                shadows: Ns.shadow,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                button(
                  'closing',
                  MdiIcons.arrowDown,
                  tr.coverClose,
                  () => _run('close_cover', 0),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
