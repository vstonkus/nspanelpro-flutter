import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/cards/camera_card.dart';
import 'package:nspanel_app/cards/env.dart';
import 'package:nspanel_app/config/settings.dart';
import 'package:nspanel_app/ha/connection.dart';
import 'package:nspanel_app/ha/states.dart';
import 'package:nspanel_app/ui/doorbell_overlay.dart';
import 'package:nspanel_app/util/doorbell.dart';

const _bell = 'binary_sensor.door';

void main() {
  late HaStates states;
  late Doorbell bell;
  var rings = 0;

  void state(String s) => states.update(
    _bell,
    HaState(entityId: _bell, state: s, attributes: const {}),
  );

  setUp(() {
    rings = 0;
    states = HaStates();
    bell = Doorbell(
      states: states,
      entity: _bell,
      show: const Duration(seconds: 30),
      onRing: () => rings++,
    );
  });

  testWidgets('only off to on is a visitor', (t) async {
    state('on');
    expect(bell.ringing.value, isFalse, reason: 'first state after a start');
    state('unavailable');
    state('on');
    expect(bell.ringing.value, isFalse, reason: 'the sensor came back');
    state('off');
    state('on');
    expect(bell.ringing.value, isTrue);
    expect(rings, 1);
    bell.dispose();
  });

  testWidgets('pressed again while showing, the time starts over', (t) async {
    state('off');
    state('on');
    await t.pump(const Duration(seconds: 20));
    state('off');
    state('on');
    await t.pump(const Duration(seconds: 20));
    expect(bell.ringing.value, isTrue);
    await t.pump(const Duration(seconds: 10));
    expect(bell.ringing.value, isFalse);
    bell.dispose();
  });

  testWidgets('the camera is there only while ringing; a tap closes it', (
    t,
  ) async {
    final conn = HaConnection(
      transportFactory: () async => throw StateError('no HA here'),
      token: 't',
      states: states,
    );
    final asked = <String>[];
    // as in the app: above the navigator, without a Material of its own
    await t.pumpWidget(
      MaterialApp(
        home: const Text('dashboard'),
        builder: (context, child) => Stack(
          children: [
            child!,
            DoorbellOverlay(
              doorbell: bell,
              camera: 'camera.door',
              env: PanelEnv(
                states: states,
                conn: conn,
                settings: Settings(url: 'http://ha:8123', token: 't'),
              ),
              fetch: (entity, w, h) async {
                asked.add(entity);
                return null;
              },
            ),
          ],
        ),
      ),
    );
    expect(find.byType(CameraCard), findsNothing);
    expect(asked, isEmpty);

    state('off');
    state('on');
    await t.pump();
    expect(asked, ['camera.door']);
    expect(
      t.getSize(find.byType(CameraCard)),
      t.getSize(find.byType(MaterialApp)),
    );

    await t.tap(find.byType(CameraCard));
    await t.pump();
    expect(find.byType(CameraCard), findsNothing);
    await t.pumpWidget(const SizedBox());
    bell.dispose();
  });

  test('the doorbell block in setup.json: read, kept, and removed', () {
    final current = Settings(url: 'http://ha:8123', token: 't');
    expect(current.hasDoorbell, isFalse);
    final s = Settings.fromSetup({
      'doorbell': {'entity': _bell, 'camera': 'camera.door'},
    }, current)!;
    expect(s.hasDoorbell, isTrue);
    expect(s.doorbellSeconds, 30);
    expect(Settings.fromSetup({'name': 'x'}, s)!.doorbellEntity, _bell);
    expect(Settings.fromSetup({'doorbell': null}, s)!.hasDoorbell, isFalse);
  });
}
