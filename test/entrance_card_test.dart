import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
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

// the garage's own panel
final _garagePanel = {
  ..._card,
  'big': true,
  'both': {'entity': 'script.drive_out', 'name': 'Open both'},
  'light_mode': {
    'entity': 'light.porch',
    'automation': 'automation.motion',
    'auto': 'script.auto_light',
  },
};

// one garage button, with the picture in it
final _inButtons = {
  ..._card,
  'picture': 'buttons',
  'garage': {
    'entity': 'cover.garage',
    'name': 'Garage',
    'open_to': 66,
    'open_script': 'script.garage_70',
  },
};

Map<String, dynamic> _light(String automation, String light) => {
  'script.drive_out': st('script.drive_out', 'off', {}),
  'automation.motion': st('automation.motion', automation, {}),
  'light.porch': st('light.porch', light, {
    'supported_color_modes': ['brightness'],
  }),
};

Future<FakeHa> _mount(
  WidgetTester t, [
  Map<String, dynamic> changed = const {},
  Map<String, dynamic> card = _card,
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
            child: buildCard(card, env),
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

  testWidgets('the garage panel: one press is one command', (t) async {
    final fake = await _mount(t, _light('on', 'off'), _garagePanel);
    for (final (button, call) in [
      (_key('open_cover'), ('cover.open_cover', 'cover.garage')),
      (_key('stop_cover'), ('cover.stop_cover', 'cover.garage')),
      (_key('close_cover'), ('cover.close_cover', 'cover.garage')),
      (find.text('Open both'), ('script.drive_out', 'null')),
      (find.text('Drive'), ('script.gate', 'null')),
      (find.text('Walk'), ('script.walk', 'null')),
      (find.text('Leaving'), ('script.leaving', 'null')),
    ]) {
      final before = fake.calls.length;
      await t.tap(button);
      await t.pump(const Duration(seconds: 3));
      expect(_calls(fake).skip(before), [call]);
    }
  });

  testWidgets('open_script; a second press waits for the door, a stop does not', (
    t,
  ) async {
    final fake = await _mount(t, const {}, {
      ..._card,
      'garage': {
        'entity': 'cover.garage',
        'open_to': 66,
        'open_script': 'script.garage_70',
      },
    });
    Color? color() =>
        (t
                    .widget<Container>(
                      find.descendant(
                        of: _key('open_cover'),
                        matching: find.byType(Container),
                      ),
                    )
                    .decoration!
                as BoxDecoration)
            .color;
    Future<void> door(String state, int at) async {
      fake.states['cover.garage'] = _garage(state, at)['cover.garage']
          as Map<String, dynamic>;
      fake.push('cover.garage');
      await t.pump(const Duration(milliseconds: 50));
    }

    await t.tap(_key('open_cover'));
    await t.pump();
    expect(color(), entranceWarn, reason: 'before the door has moved');
    await t.pump(const Duration(seconds: 2));
    await t.tap(_key('open_cover'));
    await door('opening', 10);
    await t.tap(_key('open_cover'));
    await t.pump(const Duration(seconds: 6));
    const start = ('script.turn_on', 'script.garage_70');
    expect(_calls(fake), [start]);
    await t.tap(_key('stop_cover'));
    await t.tap(_key('stop_cover'));
    await door('open', 30);
    expect(color(), isNot(entranceWarn));
    expect(_calls(fake).skip(1), [
      for (var i = 0; i < 2; i++) ('cover.stop_cover', 'cover.garage'),
    ]);

    // a door that never starts can be asked again
    await t.tap(_key('close_cover'));
    await t.tap(_key('close_cover'));
    await t.pump(const Duration(seconds: 6));
    await t.tap(_key('close_cover'));
    await t.pump(const Duration(seconds: 6));
    expect(_calls(fake).skip(3), [
      for (var i = 0; i < 2; i++) ('cover.close_cover', 'cover.garage'),
    ]);
  });

  testWidgets('one garage button: shut opens, open shuts, moving stops', (
    t,
  ) async {
    final fake = await _mount(t, const {}, _inButtons);
    Future<void> door(String state, int at) async {
      fake.states['cover.garage'] = _garage(state, at)['cover.garage']
          as Map<String, dynamic>;
      fake.push('cover.garage');
      await t.pump(const Duration(milliseconds: 50));
    }

    Future<List<(String, String)>> tap([int times = 1]) async {
      final before = fake.calls.length;
      for (var i = 0; i < times; i++) {
        await t.tap(_key('garage'));
        await t.pump(const Duration(milliseconds: 100));
      }
      return _calls(fake).skip(before).toList();
    }

    const open = ('script.turn_on', 'script.garage_70');
    const stop = ('cover.stop_cover', 'cover.garage');
    const close = ('cover.close_cover', 'cover.garage');
    // the door has not started yet: more taps would stop it
    expect(await tap(3), [open]);
    expect(find.text('Opening…'), findsOneWidget);
    await door('opening', 20);
    expect(find.text('Opening · stop'), findsOneWidget);
    expect(await tap(), [stop]);
    // the second tap of a stop does not send the door down
    await door('open', 30);
    expect(await tap(), isEmpty);
    await t.pump(const Duration(seconds: 3));
    expect(await tap(2), [close]);
    await door('closing', 25);
    expect(await tap(), [stop]);
    await door('closed', 0);
    await t.pump(const Duration(seconds: 3));
    // a door that never starts can be asked again
    expect(await tap(), [open]);
    await t.pump(const Duration(seconds: 6));
    expect(await tap(), [open]);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('one garage button: held, or out of reach', (t) async {
    final fake = await _mount(t, _garage('unavailable'), _inButtons);
    await t.tap(_key('garage'));
    await t.pump(const Duration(seconds: 1));
    expect(find.text(Strings.en.noConnection), findsOneWidget);
    await t.longPress(_key('garage'));
    await t.pumpAndSettle();
    expect(find.byType(ControlSheet), findsOneWidget);
    expect(fake.calls, isEmpty);
  });

  testWidgets('picture: buttons keeps the other commands, with both and '
      'without', (t) async {
    for (final (card, both) in [
      (_inButtons, false),
      ({..._garagePanel, ..._inButtons}, true),
    ]) {
      final fake = await _mount(t, _light('on', 'off'), card);
      for (final (button, call) in [
        (_key('gate'), 'script.gate'),
        (find.text('Walk'), 'script.walk'),
        (find.text('Leaving'), 'script.leaving'),
        if (both) (find.text('Open both'), 'script.drive_out'),
      ]) {
        final before = fake.calls.length;
        await t.tap(button);
        await t.pump(const Duration(seconds: 3));
        expect([for (final c in _calls(fake).skip(before)) c.$1], [call]);
      }
      expect(find.text(Strings.en.allClosed), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets(
    'open_to: the button stops there and never lowers, the page opens all',
    (t) async {
      final card = {
        ..._garagePanel,
        'garage': {'entity': 'cover.garage', 'name': 'Garage', 'open_to': 70},
      };
      for (final (state, at, asked) in [
        ('closed', 0, true),
        ('open', 40, true),
        ('closing', 90, true),
        ('open', 70, false),
        ('open', 100, false),
      ]) {
        final fake = await _mount(t, {
          ..._light('on', 'off'),
          ..._garage(state, at),
        }, card);
        await t.tap(_key('open_cover'));
        await t.pump(const Duration(seconds: 1));
        expect(
          [for (final c in fake.calls) c.split(' ').first],
          [if (asked) 'cover.set_cover_position'],
          reason: '$state $at',
        );
        if (asked) expect(fake.calls.single, contains('"position":70'));
        await t.pumpWidget(const SizedBox());
      }

      final fake = await _mount(t, _garage('open', 70), {
        ..._card,
        'garage': card['garage'],
      });
      await t.tap(_key('open_cover'));
      await t.pump(const Duration(seconds: 1));
      expect(fake.calls, isEmpty);
      await t.tap(_key('garage'));
      await t.pumpAndSettle();
      await t.tap(find.text(Strings.en.coverOpen));
      await t.pump(const Duration(seconds: 1));
      expect(_calls(fake), [('cover.open_cover', 'cover.garage')]);
    },
  );

  testWidgets(
    'light by hand stops the sensor first, automatic asks its script',
    (t) async {
      const off = ('automation.turn_off', 'automation.motion');
      for (final (icon, calls) in [
        (MdiIcons.lightbulbOn, [off, ('light.turn_on', 'light.porch')]),
        (MdiIcons.lightbulbOff, [off, ('light.turn_off', 'light.porch')]),
        (MdiIcons.motionSensor, [('script.turn_on', 'script.auto_light')]),
      ]) {
        final fake = await _mount(t, _light('on', 'on'), _garagePanel);
        await t.tap(find.byIcon(icon));
        await t.pump(const Duration(seconds: 3));
        expect(_calls(fake), calls);
      }
    },
  );

  testWidgets('the light shows who runs it, and nothing when unknown', (
    t,
  ) async {
    Color ground(IconData icon) {
      final box = t.widget<Container>(
        find
            .ancestor(of: find.byIcon(icon), matching: find.byType(Container))
            .first,
      );
      return (box.decoration! as BoxDecoration).color!;
    }

    final icons = [
      MdiIcons.motionSensor,
      MdiIcons.lightbulbOn,
      MdiIcons.lightbulbOff,
    ];
    for (final (automation, light, shown) in [
      ('on', 'on', 0),
      ('on', 'off', 0),
      ('off', 'on', 1),
      ('off', 'off', 2),
      ('unavailable', 'on', null),
    ]) {
      final fake = await _mount(t, _light(automation, light), _garagePanel);
      await t.pumpAndSettle();
      final idle = ground(MdiIcons.stop);
      expect(
        [
          for (final (i, icon) in icons.indexed)
            if (ground(icon) != idle) i,
        ],
        [?shown],
        reason: '$automation $light',
      );
      if (shown == null) {
        await t.tap(find.byIcon(MdiIcons.lightbulbOff));
        await t.pump(const Duration(seconds: 1));
        expect(fake.calls, isEmpty);
      }
    }
  });
}
