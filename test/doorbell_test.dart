import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/cards/camera_card.dart';
import 'package:nspanel_app/cards/env.dart';
import 'package:nspanel_app/config/settings.dart';
import 'package:nspanel_app/ha/connection.dart';
import 'package:nspanel_app/ha/states.dart';
import 'package:nspanel_app/ui/doorbell_overlay.dart';
import 'package:nspanel_app/util/door_link.dart';
import 'package:nspanel_app/util/doorbell.dart';

import 'connection_test.dart' show FakeHa, st;

const _gate = DoorbellConfig(
  entity: 'binary_sensor.gate',
  camera: 'camera.gate',
  stream: 'camera.gate_live',
  name: 'Gate',
  intercom: true,
  script: 'script.open_gate',
  scriptName: 'Open gate',
);
const _door = DoorbellConfig(
  entity: 'binary_sensor.door',
  camera: 'camera.door',
  stream: 'camera.door_live',
  name: 'Door',
  intercom: true,
  script: 'script.open_door',
  scriptName: 'Open door',
);
const _plain = DoorbellConfig(
  entity: 'binary_sensor.plain',
  camera: 'camera.plain',
);

class _FakeLink implements DoorLink {
  _FakeLink(this.camera, this.intercom);
  final String camera;
  final bool intercom;
  bool closed = false;

  /// The microphone, from the tap on; [connect] is the door answering.
  bool open = false;
  Completer<void>? _talk;
  void connect() => _talk!.complete();
  @override
  final state = ValueNotifier(LinkState.connecting);
  @override
  Widget? get picture => Text('live $camera');
  @override
  Future<void> talk() {
    open = true;
    return (_talk = Completer()).future;
  }

  @override
  Future<void> quiet() async => open = false;
  @override
  Future<void> close() async {
    open = false;
    closed = true;
  }
}

void main() {
  late HaStates states;
  late Doorbells bells;
  late List<_FakeLink> links;
  late List<bool> microphone;
  late List<String> sounds;
  late Completer<void> playing;
  var rings = 0;

  void state(DoorbellConfig bell, String s) => states.update(
    bell.entity,
    HaState(entityId: bell.entity, state: s, attributes: const {}),
  );
  void ring(DoorbellConfig bell) {
    state(bell, 'off');
    state(bell, 'on');
  }

  setUp(() {
    rings = 0;
    links = [];
    microphone = [];
    sounds = [];
    playing = Completer();
    states = HaStates();
    bells = Doorbells(
      states: states,
      bells: const [_gate, _door, _plain],
      onRing: () => rings++,
      play: (sound) {
        sounds.add(sound);
        return (playing = Completer()).future;
      },
      stopPlaying: () async => playing.complete(),
    );
  });

  // as in the app: above the navigator, without a Material of its own
  Future<void> show(WidgetTester t, {HaConnection? conn}) => t.pumpWidget(
    MaterialApp(
      home: const Text('dashboard'),
      builder: (context, child) => Stack(
        children: [
          child!,
          DoorbellOverlay(
            bells: bells,
            env: PanelEnv(
              states: states,
              conn:
                  conn ??
                  HaConnection(
                    transportFactory: () async => throw StateError('no HA'),
                    token: 't',
                    states: states,
                  ),
              settings: Settings(url: 'http://ha:8123', token: 't'),
            ),
            open: (camera, {required intercom}) {
              final link = _FakeLink(camera, intercom);
              links.add(link);
              return link;
            },
            microphone: (needed) async => microphone.add(needed),
            fetch: (entity, w, h) async => null,
          ),
        ],
      ),
    ),
  );

  Future<void> armed(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
  }

  Future<void> finish(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    bells.dispose();
  }

  testWidgets('only off to on is a visitor', (t) async {
    state(_door, 'on');
    expect(bells.showing.value, isNull, reason: 'first state after a start');
    state(_door, 'unavailable');
    state(_door, 'on');
    expect(bells.showing.value, isNull, reason: 'the sensor came back');
    ring(_door);
    expect(bells.showing.value, _door);
    expect(rings, 1);
    bells.dispose();
  });

  testWidgets('pressed again while showing, the time starts over', (t) async {
    ring(_door);
    await t.pump(const Duration(seconds: 20));
    ring(_door);
    await t.pump(const Duration(seconds: 20));
    expect(bells.showing.value, _door);
    await t.pump(const Duration(seconds: 10));
    expect(bells.showing.value, isNull);
    bells.dispose();
  });

  testWidgets('stills until the stream is there, and again when it is lost', (
    t,
  ) async {
    await show(t);
    expect(links, isEmpty);
    ring(_gate);
    await t.pump();
    expect(links.single.camera, 'camera.gate_live');
    expect(links.single.intercom, isTrue);
    expect(links.single.open, isFalse, reason: 'a ring opens no microphone');
    expect(find.byType(CameraCard), findsOneWidget);

    links.single.state.value = LinkState.live;
    await t.pump();
    expect(find.text('live camera.gate_live'), findsOneWidget);
    expect(find.byType(CameraCard), findsNothing);

    links.single.state.value = LinkState.ended;
    await t.pump();
    expect(links.single.closed, isTrue);
    expect(find.byType(CameraCard), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    expect(links.length, 2, reason: 'tried again');

    await t.tap(find.byType(CameraCard), warnIfMissed: false);
    await t.pump();
    expect(find.byType(CameraCard), findsNothing);
    expect(links.last.closed, isTrue);
    await finish(t);
  });

  testWidgets('without intercom and script the picture has the screen', (
    t,
  ) async {
    await show(t);
    ring(_plain);
    await t.pump();
    expect(links, isEmpty);
    expect(
      t.getSize(find.byType(CameraCard)),
      t.getSize(find.byType(MaterialApp)),
    );
    expect(find.text('Intercom'), findsNothing);
    await finish(t);
  });

  testWidgets('a conversation keeps the view open and ends with the button', (
    t,
  ) async {
    await show(t);
    ring(_gate);
    await armed(t);
    await t.tap(find.text('Intercom'));
    await t.pump();
    expect(find.text('Connecting…'), findsOneWidget);
    expect(links.single.open, isTrue, reason: 'over the link that is there');
    expect(microphone, [true]);
    links.single.connect();
    await t.pump(const Duration(minutes: 2));
    expect(find.text('Hang up'), findsOneWidget);
    // the picture does not close the view now
    await t.tapAt(const Offset(200, 200));
    await t.pump();
    expect(links.single.open, isTrue);

    await t.tap(find.text('Hang up'));
    await t.pump();
    expect(links.single.open, isFalse);
    expect(links.single.closed, isFalse, reason: 'the picture stays');
    expect(microphone, [true, false]);
    expect(find.text('Intercom'), findsOneWidget);
    await t.pump(const Duration(seconds: 31));
    expect(bells.showing.value, isNull, reason: 'the time runs again');
    await finish(t);
  });

  testWidgets('the microphone closes with the view, the screen, and in time', (
    t,
  ) async {
    await show(t);
    Future<_FakeLink> call() async {
      ring(_gate);
      await armed(t);
      await t.tap(find.text('Intercom'));
      await t.pump();
      expect(links.last.open, isTrue);
      return links.last..connect();
    }

    var link = await call();
    await t.tap(find.byKey(const ValueKey('doorbell-close')));
    await t.pump();
    expect(link.closed, isTrue);
    expect(bells.showing.value, isNull);

    link = await call();
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    expect(link.open, isFalse);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    bells.dismiss();
    await t.pump();

    link = await call();
    await t.pump(const Duration(minutes: 5, seconds: 1));
    expect(link.open, isFalse);
    await finish(t);
  });

  testWidgets('no line to the door: said on the button, which tries again', (
    t,
  ) async {
    await show(t);
    ring(_gate);
    await armed(t);
    await t.tap(find.text('Intercom'));
    await t.pump();
    links.single.state.value = LinkState.ended;
    await t.pump();
    expect(find.text('No connection'), findsOneWidget);
    expect(links.single.closed, isTrue);
    expect(microphone, [true, false]);
    // at once, not when the picture is due to be tried again
    await t.tap(find.text('No connection'));
    await t.pump();
    expect(links.length, 2);
    expect(links.last.open, isTrue);
    await t.pump(const Duration(seconds: 6));
    expect(links.length, 2, reason: 'one link, not one more for the retry');
    await finish(t);
  });

  testWidgets('a second door waits for a conversation, else takes over', (
    t,
  ) async {
    await show(t);
    ring(_gate);
    await t.pump();
    ring(_door);
    await armed(t);
    expect(bells.showing.value, _door);
    expect(find.text('Gate is ringing'), findsOneWidget);

    await t.tap(find.text('Intercom'));
    await t.pump();
    final call = links.last..connect();
    sounds.clear();
    ring(_gate);
    expect(sounds, isEmpty, reason: 'not over a conversation');
    await t.pump();
    expect(bells.showing.value, _door);
    expect(call.closed, isFalse);

    await t.tap(find.text('Gate is ringing'));
    await t.pump();
    expect(bells.showing.value, _gate);
    expect(call.closed, isTrue);
    expect(bells.talking, isFalse);
    await finish(t);
  });

  testWidgets('chimes three times, or until someone reacts', (t) async {
    await show(t);
    ring(_gate);
    await t.pump();
    for (var i = 0; i < 5; i++) {
      if (!playing.isCompleted) playing.complete();
      await t.pump(const Duration(seconds: 2));
    }
    expect(sounds, List.filled(3, 'sound:doorbell'));

    sounds.clear();
    ring(_gate);
    await t.pump();
    expect(playing.isCompleted, isFalse);
    await t.tap(find.text('Gate'), warnIfMissed: false);
    expect(playing.isCompleted, isTrue, reason: 'stopped halfway');
    await t.pump(const Duration(seconds: 5));
    expect(sounds.length, 1);
    await finish(t);
  });

  testWidgets('quiet: no chime while that entity is on, camera as ever', (
    t,
  ) async {
    final bell = DoorbellConfig.parse({
      'entity': 'binary_sensor.quiet_ring',
      'camera': 'camera.door',
      'name': 'Door',
      'quiet': 'input_boolean.open_door',
    })!;
    for (final (mode, chimes) in [
      ('on', false),
      ('off', true),
      ('unavailable', true),
    ]) {
      sounds.clear();
      final bells = Doorbells(
        states: states,
        bells: [bell],
        play: (sound) async => sounds.add(sound),
        stopPlaying: () async {},
      );
      states.update(
        bell.quiet,
        HaState(entityId: bell.quiet, state: mode, attributes: const {}),
      );
      ring(bell);
      await t.pump();
      expect(sounds, chimes ? isNotEmpty : isEmpty, reason: mode);
      expect(bells.showing.value, bell);
      bells.dispose();
    }
  });

  test('sound: a name, a reference, or none', () {
    String? sound(Object? v) => DoorbellConfig.parse({
      'entity': 'binary_sensor.door',
      'camera': 'camera.door',
      'sound': v,
    })?.sound;
    expect(sound(null), 'sound:doorbell');
    expect(sound('ring'), 'sound:ring');
    expect(sound('/local/ding.mp3'), '/local/ding.mp3');
    expect(sound(false), '');
  });

  testWidgets('the script button runs only its own script, once', (t) async {
    final fake = FakeHa({'light.a': st('light.a', 'on', {})});
    final conn = HaConnection(
      transportFactory: () async => fake,
      token: 'good',
      states: states,
    );
    final ready = Completer<void>();
    conn.onReady = ready.complete;
    await conn.start();
    await ready.future.timeout(const Duration(seconds: 2));
    List<Object?> scripts() => [
      for (final m in fake.sent)
        if (m['type'] == 'call_service') '${m['domain']}.${m['service']}',
    ];

    await show(t, conn: conn);
    ring(_gate);
    await t.pump();
    // a finger that was already on its way
    await t.tap(find.text('Open gate'));
    await t.pump();
    expect(scripts(), isEmpty);

    await armed(t);
    await t.tap(find.text('Open gate'));
    await t.tap(find.text('Open gate'));
    await t.pump(const Duration(milliseconds: 100));
    expect(scripts(), ['script.open_gate']);
    expect(find.text('Done'), findsOneWidget);
    expect(bells.showing.value, _gate, reason: 'a button keeps the view');
    await t.pump(const Duration(seconds: 4));
    expect(find.text('Open gate'), findsOneWidget);
    await finish(t);
  });

  testWidgets('a script that did not run says so', (t) async {
    await show(t);
    ring(_gate);
    await armed(t);
    await t.tap(find.text('Open gate'));
    await t.pump();
    expect(find.text('Failed'), findsOneWidget);
    await finish(t);
  });

  test('setup.json: one doorbell or a list, kept, and removed', () {
    final current = Settings(url: 'http://ha:8123', token: 't');
    expect(current.doorbells, isEmpty);
    final one = Settings.fromSetup({
      'doorbell': {'entity': 'binary_sensor.door', 'camera': 'camera.door'},
    }, current)!;
    expect(one.doorbells.single.show, const Duration(seconds: 30));
    expect(one.doorbells.single.hasButtons, isFalse);
    expect(Settings.fromSetup({'name': 'x'}, one)!.doorbells.length, 1);
    expect(Settings.fromSetup({'doorbell': null}, one)!.doorbells, isEmpty);

    final list = Settings.fromSetup({
      'doorbell': [
        {
          'entity': 'binary_sensor.door',
          'stream': 'camera.door_live',
          'intercom': true,
          'script': 'script.open_door',
          'seconds': 60,
        },
        {'entity': 'binary_sensor.gate'},
        {
          'entity': 'binary_sensor.shed',
          'camera': 'camera.shed',
          'intercom': true,
          'script': 'switch.shed',
        },
      ],
    }, one)!.doorbells;
    expect(list.length, 2, reason: 'one has no camera');
    expect(list.first.camera, 'camera.door_live');
    expect(list.first.intercom, isTrue);
    expect(list.first.show, const Duration(seconds: 60));
    expect(list.last.intercom, isFalse, reason: 'nothing to talk through');
    expect(list.last.script, isEmpty, reason: 'only scripts');
  });
}
