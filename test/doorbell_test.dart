import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/cards/camera_card.dart';
import 'package:nspanel_app/cards/env.dart';
import 'package:nspanel_app/config/screensaver.dart';
import 'package:nspanel_app/config/settings.dart';
import 'package:nspanel_app/ha/connection.dart';
import 'package:nspanel_app/ha/states.dart';
import 'package:nspanel_app/ui/doorbell_overlay.dart';
import 'package:nspanel_app/util/display_controller.dart';
import 'package:nspanel_app/util/doorbell.dart';

import 'display_controller_test.dart' show Driver;

const _bell = 'binary_sensor.door';
const _dark = ScreensaverConfig(
  afterSeconds: 15,
  sleep: true,
  sleepAfterSeconds: 0,
);

void main() {
  late HaStates states;
  late Driver driver;
  late DisplayController display;
  late Doorbell bell;
  var fronted = 0;

  void state(String s) => states.update(
    _bell,
    HaState(entityId: _bell, state: s, attributes: const {}),
  );
  void screen(bool on, {String kind = 'screen', bool foreground = true}) =>
      display.platform(
        kind: kind,
        screenOn: on,
        inForeground: foreground,
        pointerCount: 0,
      );

  setUp(() {
    fronted = 0;
    states = HaStates();
    driver = Driver();
    display = DisplayController(driver)..configure(_dark, active: true);
    bell = Doorbell(
      states: states,
      entity: _bell,
      show: const Duration(seconds: 30),
      display: display,
      bringToFront: () => fronted++,
    );
  });
  void done() {
    bell.dispose();
    display.dispose();
  }

  testWidgets('only off to on is a visitor', (t) async {
    state('on');
    expect(bell.ringing.value, isFalse, reason: 'first state after a start');
    state('unavailable');
    state('on');
    expect(bell.ringing.value, isFalse, reason: 'the sensor came back');
    state('off');
    state('on');
    expect(bell.ringing.value, isTrue);
    done();
  });

  testWidgets('an awake panel stays lit for the ring, then idles normally', (
    t,
  ) async {
    state('off');
    state('on');
    await t.pump(const Duration(seconds: 29));
    expect(display.saving, isFalse, reason: 'idle is 15 s, the ring 30');
    expect(bell.ringing.value, isTrue);
    await t.pump(const Duration(seconds: 1));
    expect(bell.ringing.value, isFalse);
    expect(display.saving, isFalse, reason: 'someone may be standing there');
    await t.pump(const Duration(seconds: 15));
    expect(display.saving, isTrue);
    done();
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
    done();
  });

  testWidgets('a dark panel wakes, and goes dark again untouched', (t) async {
    screen(false);
    state('off');
    state('on');
    await t.pump();
    expect(driver.ons, 1);
    screen(true);
    expect(display.saving, isFalse);
    await t.pump(const Duration(seconds: 30));
    await t.pump(const Duration(milliseconds: 1));
    expect(display.saving, isTrue);
    expect(driver.offs, 1);
    done();
  });

  testWidgets('turned off by something else, no screensaver: off again', (
    t,
  ) async {
    display.configure(null, active: true);
    screen(false);
    state('off');
    state('on');
    await t.pump();
    screen(true);
    await t.pump(const Duration(seconds: 30));
    await t.pump();
    expect(driver.offs, 1);
    done();
  });

  testWidgets('a dark panel someone touched stays on for the idle time', (
    t,
  ) async {
    screen(false);
    state('off');
    state('on');
    await t.pump();
    screen(true);
    screen(true, kind: 'touch');
    bell.dismiss();
    expect(bell.ringing.value, isFalse);
    await t.pump(const Duration(seconds: 14));
    expect(display.saving, isFalse);
    await t.pump(const Duration(seconds: 1));
    expect(display.saving, isTrue);
    done();
  });

  testWidgets('behind another app it comes to the front, then wakes', (
    t,
  ) async {
    screen(false, foreground: false);
    state('off');
    state('on');
    await t.pump();
    expect(fronted, 1);
    expect(driver.ons, 0);
    screen(false, kind: 'lifecycle');
    await t.pump();
    expect(driver.ons, 1);
    expect(display.saving, isFalse);
    done();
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
    done();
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
