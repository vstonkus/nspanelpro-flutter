import 'dart:async';

import 'package:flutter/material.dart';

import '../cards/camera_card.dart';
import '../cards/env.dart';
import '../l10n/strings.dart';
import '../util/door_link.dart';
import '../util/doorbell.dart';
import '../util/icons.dart';
import 'theme.dart';

enum _Talk { off, connecting, on, failed }

enum _Run { idle, busy, done, failed }

/// One door: its picture, and under it a button to talk and one for its script.
class DoorbellView extends StatefulWidget {
  const DoorbellView({
    super.key,
    required this.bell,
    required this.bells,
    required this.env,
    required this.open,
    this.microphone,
    this.fetch,
  });
  final DoorbellConfig bell;
  final Doorbells bells;
  final PanelEnv env;
  final DoorLinkOpener open;

  /// Called with true before a conversation needs the microphone, and with
  /// false once it is free again.
  final Future<void> Function(bool needed)? microphone;
  final FrameFetch? fetch;

  @override
  State<DoorbellView> createState() => _DoorbellViewState();
}

class _DoorbellViewState extends State<DoorbellView>
    with WidgetsBindingObserver {
  /// The view can come up under a finger that was after something else, and
  /// one of these buttons opens a door.
  static const _deaf = Duration(milliseconds: 800);
  static const _longestTalk = Duration(minutes: 5);
  static const _videoRetry = Duration(seconds: 5);
  static const _scriptTimeout = Duration(seconds: 15);

  DoorbellConfig get bell => widget.bell;
  Doorbells get bells => widget.bells;

  bool _armed = false;
  DoorLink? _link;
  _Talk _talk = _Talk.off;
  _Run _run = _Run.idle;
  int _call = 0;
  Timer? _arm, _retry, _talkLimit, _runShown;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _arm = Timer(_deaf, () => _armed = true);
    _openLink();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final t in [_arm, _retry, _talkLimit, _runShown]) {
      t?.cancel();
    }
    _releaseVoice();
    _link?.state.removeListener(_linkChanged);
    unawaited(_link?.close());
    super.dispose();
  }

  /// The screen went off, or another app came in front: nobody can see that
  /// the microphone is open.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _hangUp();
  }

  // ---- picture ---------------------------------------------------------------

  void _openLink() {
    if (bell.stream.isEmpty) return;
    _retry?.cancel();
    _link = widget.open(bell.stream, intercom: bell.intercom)
      ..state.addListener(_linkChanged);
  }

  void _linkChanged() {
    final link = _link;
    if (link == null || !mounted) return;
    if (link.state.value == LinkState.ended) {
      _hangUp(failed: true);
      link.state.removeListener(_linkChanged);
      unawaited(link.close());
      _link = null;
      _retry = Timer(_videoRetry, _openLink);
    }
    setState(() {});
  }

  // ---- talking ---------------------------------------------------------------

  void _intercom() {
    if (!_armed) return;
    if (_talk == _Talk.connecting || _talk == _Talk.on) {
      _hangUp();
    } else {
      unawaited(_startTalk());
    }
  }

  Future<void> _startTalk() async {
    final call = ++_call;
    bells.talking = true;
    setState(() => _talk = _Talk.connecting);
    await widget.microphone?.call(true);
    if (!mounted || call != _call) return;
    _talkLimit = Timer(_longestTalk, _hangUp);
    // none when it was lost a moment ago
    if (_link == null) _openLink();
    try {
      await _link!.talk();
      if (!mounted || call != _call) return;
      setState(() => _talk = _Talk.on);
    } catch (e) {
      debugPrint('doorbell: no conversation: $e');
      if (mounted && call == _call) _hangUp(failed: true);
    }
  }

  void _hangUp({bool failed = false}) {
    if (_talk == _Talk.off || _talk == _Talk.failed) return;
    _releaseVoice();
    bells.talking = false;
    setState(() => _talk = failed ? _Talk.failed : _Talk.off);
  }

  void _releaseVoice() {
    if (_talk == _Talk.off || _talk == _Talk.failed) return;
    _call++;
    _talkLimit?.cancel();
    final microphone = widget.microphone;
    unawaited(
      (_link?.quiet() ?? Future<void>.value()).whenComplete(
        () => microphone?.call(false),
      ),
    );
  }

  // ---- script ----------------------------------------------------------------

  Future<void> _script() async {
    // not while it says "done" either: HA answers faster than a double tap
    if (!_armed || _run == _Run.busy || _run == _Run.done) return;
    _runShown?.cancel();
    setState(() => _run = _Run.busy);
    bells.touched();
    final ok = await widget.env.conn
        .callService('script', bell.script.substring('script.'.length))
        .timeout(_scriptTimeout, onTimeout: () => false);
    if (!mounted) return;
    setState(() => _run = ok ? _Run.done : _Run.failed);
    _runShown = Timer(
      const Duration(seconds: 3),
      () => setState(() => _run = _Run.idle),
    );
  }

  // ---- drawing ---------------------------------------------------------------

  String _named(String given, String entity) {
    if (given.isNotEmpty) return given;
    final s = widget.env.states.listen(entity).value;
    return s?.attributes['friendly_name']?.toString() ?? entity.split('.').last;
  }

  @override
  Widget build(BuildContext context) => Listener(
    // whoever touches the panel has noticed
    onPointerDown: (_) => bells.hush(),
    child: _screen(context),
  );

  Widget _screen(BuildContext context) => Material(
    // above the navigator there is no Material for the text
    color: Colors.black,
    child: Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                // a tap on the picture must not cut someone off mid-sentence
                onTap: () {
                  if (!bells.talking) bells.dismiss();
                },
                child: _picture(),
              ),
              Positioned(left: 12, top: 12, child: _labels()),
              Positioned(
                right: 4,
                top: 4,
                child: IconButton(
                  key: const ValueKey('doorbell-close'),
                  iconSize: 32,
                  padding: const EdgeInsets.all(12),
                  color: Ns.text,
                  icon: Icon(mdi('mdi:close'), shadows: Ns.shadow),
                  onPressed: bells.dismiss,
                ),
              ),
            ],
          ),
        ),
        if (bell.hasButtons) _buttons(L.of(context)),
      ],
    ),
  );

  Widget _picture() {
    final link = _link;
    final live = link?.state.value == LinkState.live ? link!.picture : null;
    return live ??
        LayoutBuilder(
          builder: (context, box) => IgnorePointer(
            child: CameraCard(
              env: widget.env,
              fetch: widget.fetch,
              config: {
                'entity': bell.camera,
                'fit': 'contain',
                'height': box.maxHeight,
                'interval': 0.5,
                'show_name': false,
              },
            ),
          ),
        );
  }

  Widget _labels() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      IgnorePointer(
        child: Text(
          _named(bell.name, bell.camera),
          style: const TextStyle(
            color: Ns.text,
            fontSize: 22,
            fontWeight: FontWeight.w600,
            shadows: Ns.shadow,
          ),
        ),
      ),
      ValueListenableBuilder<DoorbellConfig?>(
        valueListenable: bells.waiting,
        builder: (context, other, _) => other == null
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Ns.amber,
                    foregroundColor: Ns.ground,
                  ),
                  icon: Icon(mdi('mdi:bell-ring')),
                  label: Text(
                    L.of(context).alsoRinging(_named(other.name, other.camera)),
                  ),
                  onPressed: bells.swap,
                ),
              ),
      ),
    ],
  );

  Widget _buttons(Strings tr) => Padding(
    padding: const EdgeInsets.all(Ns.gap),
    child: SizedBox(
      height: 96,
      child: Row(
        spacing: Ns.gap,
        children: [
          if (bell.intercom) Expanded(child: _intercomButton(tr)),
          if (bell.script.isNotEmpty) Expanded(child: _scriptButton(tr)),
        ],
      ),
    ),
  );

  Widget _intercomButton(Strings tr) {
    final (icon, label, color) = switch (_talk) {
      _Talk.off => ('mdi:phone', tr.intercom, Ns.mint),
      _Talk.connecting => ('mdi:phone-hangup', tr.connecting, Ns.danger),
      _Talk.on => ('mdi:phone-hangup', tr.hangUp, Ns.danger),
      _Talk.failed => ('mdi:phone-alert', tr.intercomFailed, Ns.danger),
    };
    return _Button(
      icon: icon,
      label: label,
      color: color,
      filled: _talk == _Talk.on,
      onTap: _intercom,
    );
  }

  Widget _scriptButton(Strings tr) {
    final (icon, label, color) = switch (_run) {
      _Run.idle || _Run.busy => (
        bell.scriptIcon.isEmpty ? 'mdi:door-open' : bell.scriptIcon,
        _named(bell.scriptName, bell.script),
        Ns.amber,
      ),
      _Run.done => ('mdi:check', tr.scriptDone, Ns.mint),
      _Run.failed => ('mdi:alert', tr.scriptFailed, Ns.danger),
    };
    return _Button(
      icon: icon,
      label: label,
      color: color,
      filled: _run == _Run.done,
      busy: _run == _Run.busy,
      onTap: () => unawaited(_script()),
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.filled = false,
    this.busy = false,
  });
  final String icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool filled;
  final bool busy;

  @override
  Widget build(BuildContext context) => Material(
    color: filled ? color : Ns.surface2,
    borderRadius: BorderRadius.circular(Ns.radius),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Opacity(
        opacity: busy ? 0.5 : 1,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(mdi(icon), size: 40, color: filled ? Ns.ground : color),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: filled ? Ns.ground : Ns.text,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
