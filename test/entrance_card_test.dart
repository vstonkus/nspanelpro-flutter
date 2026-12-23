import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/cards/entrance_scene.dart';
import 'package:nspanel_app/cards/env.dart';
import 'package:nspanel_app/cards/registry.dart';
import 'package:nspanel_app/config/settings.dart';
import 'package:nspanel_app/ha/connection.dart';
import 'package:nspanel_app/ha/states.dart';
import 'package:nspanel_app/l10n/strings.dart';
import 'package:nspanel_app/ui/sheet.dart';

import 'connection_test.dart' show FakeHa, st;

Map<String, dynamic> _garage(String state, [int at = 0]) => {
  'cover.garage': st('cover.garage', state, {
    'current_position': at,
    'supported_features': 15,
  }),
};

final Map<String, dynamic> _states = {
  ..._garage('closed'),
  'sensor.gate': st('sensor.gate', 'Uždaryta', {}),
  'script.gate': st('script.gate', 'off', {}),
  'script.walk': st('script.walk', 'off', {}),
  'script.leaving': st('script.leaving', 'off', {}),
  'button.half': st('button.half', 'unknown', {}),
  'light.porch': st('light.porch', 'off', {
    'supported_color_modes': ['brightness'],
  }),
  'input_boolean.open_house': st('input_boolean.open_house', 'off', {}),
  'binary_sensor.window': st('binary_sensor.window', 'off', {}),
  'binary_sensor.door': st('binary_sensor.door', 'off', {}),
};

const _card = {
  'type': 'custom:nspanel-entrance-card',
  'garage': {
    'entity': 'cover.garage',
    'name': 'Garage',
    'buttons': [
      {'entity': 'button.half', 'name': 'Half'},
    ],
  },
  'gate': {
    'entity': 'sensor.gate',
    'name': 'Gate',
    'closed': 'Uždaryta',
    'open': 'Atidaryta',
    'buttons': [
      {'entity': 'script.gate', 'name': 'Drive'},
      {'entity': 'script.walk', 'name': 'Walk'},
    ],
  },
  'lights': [
    {'entity': 'light.porch', 'name': 'Porch'},
  ],
  'mode': {'entity': 'input_boolean.open_house', 'name': 'Open house'},
  'leave': {'entity': 'script.leaving', 'name': 'Leaving'},
  'openings': [
    {'entity': 'binary_sensor.window', 'name': 'Kitchen', 'kind': 'window'},
    {'entity': 'binary_sensor.door', 'name': 'Terrace'},
  ],
};

Future<FakeHa> _mount(
  WidgetTester t, [
  Map<String, dynamic> changed = const {},
]) async {
  // a copy: the fake writes what it is told into its states
  final fake = FakeHa({
    for (final e in {..._states, ...changed}.entries)
      e.key: (jsonDecode(jsonEncode(e.value)) as Map).cast<String, dynamic>(),
  });
  final states = HaStates();
  final conn = HaConnection(
    transportFactory: () async => fake,
    token: 'good',
    states: states,
  );
  final ready = Completer<void>();
  conn.onReady = ready.complete;
  await conn.start();
  await ready.future;
  addTearDown(conn.dispose);
  final env = PanelEnv(
    states: states,
    conn: conn,
    settings: Settings(url: 'http://x', token: 't'),
  );
  t.view.physicalSize = const Size(480, 480);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    L(
      strings: ValueNotifier(Strings.en),
      child: MaterialApp(
        home: Material(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: buildCard(_card, env),
          ),
        ),
      ),
    ),
  );
  await t.pump();
  return fake;
}

List<(String, String)> _calls(FakeHa fake) => [
  for (final c in fake.calls)
    (
      c.split(' ').first,
      '${(jsonDecode(c.substring(c.indexOf(' ') + 1)) as Map)['entity_id']}',
    ),
];

Finder _key(String k) => find.byKey(ValueKey(k));
Finder _rich(String text) => find.textContaining(text, findRichText: true);

void main() {
  testWidgets('one press is one command, for each button', (t) async {
    final fake = await _mount(t);
    for (final (button, call) in [
      (_key('open_cover'), 'cover.open_cover'),
      (_key('stop_cover'), 'cover.stop_cover'),
      (_key('close_cover'), 'cover.close_cover'),
      (find.text('Drive'), 'script.gate'),
      (find.text('Walk'), 'script.walk'),
      (find.text('Leaving'), 'script.leaving'),
    ]) {
      final before = fake.calls.length;
      await t.tap(button);
      await t.pump(const Duration(seconds: 3));
      expect([for (final c in _calls(fake).skip(before)) c.$1], [call]);
    }
  });

  testWidgets('the mode is asked by name, the opposite of what it shows', (
    t,
  ) async {
    final fake = await _mount(t);
    await t.tap(find.text('Open house'));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Open house'));
    await t.pump(const Duration(seconds: 1));
    expect(_calls(fake), [
      ('homeassistant.turn_on', 'input_boolean.open_house'),
      ('homeassistant.turn_off', 'input_boolean.open_house'),
    ]);
  });

  testWidgets('the picture follows the gate and the garage', (t) async {
    await _mount(t);
    EntranceScene scene() => t.widget(find.byType(EntranceScene));
    expect((scene().garage, scene().gate), (0, 0));
    expect(scene().gateLeft, isTrue);

    await _mount(t, {
      ..._garage('opening', 45),
      'sensor.gate': st('sensor.gate', 'Dalinai atidaryta', {}),
    });
    expect(scene().garage, .45);
    expect(scene().gate, inExclusiveRange(0, 1));
    expect(_rich('45%'), findsOneWidget);
    expect(_rich('Dalinai atidaryta'), findsOneWidget);

    await _mount(t, {'sensor.gate': st('sensor.gate', 'Atidaryta', {})});
    expect(scene().gate, 1);
  });

  testWidgets('a garage out of reach is not called closed, nor asked', (
    t,
  ) async {
    final fake = await _mount(t, _garage('unavailable'));
    expect(_rich(Strings.en.noConnection), findsOneWidget);
    await t.tap(_key('open_cover'));
    await t.pump(const Duration(seconds: 1));
    expect(fake.calls, isEmpty);
  });

  testWidgets('openings: shut, one by name, several counted, silent told', (
    t,
  ) async {
    Map<String, dynamic> two(String window, String door) => {
      'binary_sensor.window': st('binary_sensor.window', window, {}),
      'binary_sensor.door': st('binary_sensor.door', door, {}),
    };
    for (final (states, text) in [
      (two('off', 'off'), Strings.en.allClosed),
      (two('off', 'on'), 'Terrace'),
      (two('on', 'on'), Strings.en.openCount(2)),
      (two('off', 'unavailable'), Strings.en.noSignal(1)),
    ]) {
      await _mount(t, states);
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('a tap on the garage opens its page, with its own buttons', (
    t,
  ) async {
    final fake = await _mount(t);
    await t.tap(_key('garage'));
    await t.pumpAndSettle();
    expect(find.byType(ControlSheet), findsOneWidget);
    expect(fake.calls, isEmpty);
    await t.tap(find.text('Half'));
    await t.pump(const Duration(seconds: 3));
    expect(_calls(fake), [('button.press', 'button.half')]);
  });
}
