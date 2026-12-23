import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/cards/env.dart';
import 'package:nspanel_app/cards/registry.dart';
import 'package:nspanel_app/config/screensaver.dart';
import 'package:nspanel_app/config/settings.dart';
import 'package:nspanel_app/ha/connection.dart';
import 'package:nspanel_app/ha/states.dart';
import 'package:nspanel_app/l10n/strings.dart';
import 'package:nspanel_app/ui/saver_week.dart';
import 'package:nspanel_app/ui/screensaver.dart';
import 'package:nspanel_app/ui/sheet.dart';

import 'connection_test.dart' show FakeHa, st;

final _states = {
  'light.sofa': st('light.sofa', 'on', {
    'brightness': 128,
    'supported_color_modes': ['brightness'],
  }),
  'light.table': st('light.table', 'off', {
    'supported_color_modes': ['brightness'],
  }),
  'light.fire': st('light.fire', 'on', {
    'brightness': 255,
    'supported_color_modes': ['rgb'],
    'supported_features': 4,
    'effect_list': ['Red', 'Fade'],
    'effect': 'Fade',
  }),
  'climate.ac': st('climate.ac', 'off', {
    'temperature': 24,
    'min_temp': 16,
    'max_temp': 30,
    'hvac_modes': ['off', 'cool', 'heat'],
    'preset_modes': ['none', 'comfort', 'eco', 'boost', 'sleep'],
    'preset_mode': 'none',
  }),
  'climate.air': st('climate.air', 'heat_cool', {
    'temperature': 21,
    'min_temp': 5,
    'max_temp': 40,
    'hvac_modes': ['off', 'heat_cool'],
    'preset_modes': ['standby', 'normal', 'intensive'],
    'preset_mode': 'normal',
  }),
  'sensor.t': st('sensor.t', '24.2', {'unit_of_measurement': '°C'}),
  'sensor.h': st('sensor.h', '53', {'unit_of_measurement': '%'}),
  'weather.w': st('weather.w', 'cloudy', {'temperature': 5}),
};

const _room = {
  'type': 'custom:nspanel-room-card',
  'temperature': 'sensor.t',
  'humidity': 'sensor.h',
  'weather': 'weather.w',
  'rows': [
    {
      'lights': [
        {'entity': 'light.sofa', 'name': 'Sofa'},
        {
          'entity': 'light.fire',
          'name': 'Fire',
          'presets': [
            {'name': 'Red', 'effect': 'Red', 'color': '#ff0000'},
            {'name': 'Changing', 'effect': 'Fade'},
          ],
        },
      ],
    },
    {
      'size': 'small',
      'lights': [
        {'entity': 'light.table', 'name': 'Table'},
      ],
    },
  ],
  'climate': [
    {'entity': 'climate.ac', 'name': 'AC'},
    {'entity': 'climate.air', 'name': 'Air', 'page': 'ventilation'},
  ],
};

Future<(FakeHa, PanelEnv)> _env([
  Map<String, Map<String, dynamic>> changed = const {},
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
  return (
    fake,
    PanelEnv(
      states: states,
      conn: conn,
      settings: Settings(url: 'http://x', token: 't'),
    ),
  );
}

Future<void> _show(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(480, 480);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    L(
      strings: ValueNotifier(Strings.en),
      child: MaterialApp(home: Material(child: child)),
    ),
  );
  await t.pump();
}

Future<FakeHa> _mount(
  WidgetTester t, [
  Map<String, Map<String, dynamic>> changed = const {},
]) async {
  final (fake, env) = await _env(changed);
  await _show(
    t,
    Padding(padding: const EdgeInsets.all(12), child: buildCard(_room, env)),
  );
  return fake;
}

/// The calls so far, as (service, data), without the entity.
List<(String, Map<String, dynamic>)> _calls(FakeHa fake) => [
  for (final c in fake.calls)
    (
      c.split(' ').first,
      (jsonDecode(c.substring(c.indexOf(' ') + 1)) as Map<String, dynamic>)
        ..remove('entity_id'),
    ),
];

void main() {
  testWidgets('a tap switches, on the full tile and the small one', (t) async {
    final fake = await _mount(t);
    await t.tap(find.text('Sofa'));
    await t.tap(find.text('Table'));
    await t.pump(const Duration(seconds: 3));
    expect(
      [for (final c in _calls(fake)) c.$1],
      ['light.turn_off', 'light.turn_on'],
    );
    expect(find.byType(ControlSheet), findsNothing);
  });

  testWidgets('a drag up dims: one command, when the finger lifts', (t) async {
    final fake = await _mount(t);
    final g = await t.startGesture(t.getCenter(find.text('Sofa')));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -8));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(fake.calls, isEmpty);
    await g.up();
    await t.pump(const Duration(seconds: 3));
    final (service, data) = _calls(fake).single;
    expect(service, 'light.turn_on');
    expect(data['brightness_pct'], greaterThan(60));
  });

  testWidgets('a drag Android takes away sends nothing', (t) async {
    final fake = await _mount(t);
    final g = await t.startGesture(t.getCenter(find.text('Sofa')));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -8));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.cancel();
    await t.pumpAndSettle();
    expect(fake.calls, isEmpty);
    expect(find.text('50%'), findsOneWidget);
  });

  testWidgets('the small tile dims on its page only', (t) async {
    final fake = await _mount(t);
    await t.drag(find.text('Table'), const Offset(0, -80));
    await t.pump(const Duration(seconds: 3));
    expect(fake.calls, isEmpty);
    await t.longPress(find.text('Table'));
    await t.pumpAndSettle();
    expect(find.byType(ControlSheet), findsOneWidget);
    expect(fake.calls, isEmpty);
  });

  testWidgets('presets with a colour are swatches, and send the effect alone', (
    t,
  ) async {
    final fake = await _mount(t);
    await t.longPress(find.text('Fire'));
    await t.pumpAndSettle();
    expect(find.text('Red'), findsNothing);
    expect(find.text('Changing'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Red'));
    await t.pump(const Duration(seconds: 3));
    final (service, data) = _calls(fake).single;
    expect(service, 'light.turn_on');
    expect(data, {'effect': 'Red'});
  });

  group('the air conditioner', () {
    testWidgets('its presets are steps from sleep to boost', (t) async {
      final on = st('climate.ac', 'cool', {
        ...(_states['climate.ac']!['attributes'] as Map)
            .cast<String, dynamic>(),
      });
      final fake = await _mount(t, {'climate.ac': on});
      await t.tap(find.text('AC'));
      await t.pumpAndSettle();
      final x = [
        for (final p in ['sleep', 'eco', 'none', 'boost'])
          t.getCenter(find.text(Strings.en.climatePreset(p))).dx,
      ];
      expect(x, [...x]..sort());
      expect(find.text(Strings.en.climatePreset('comfort')), findsNothing);
      await t.tap(find.text(Strings.en.climatePreset('boost')));
      await t.pump(const Duration(seconds: 5));
      expect(_calls(fake).single.$1, 'climate.set_preset_mode');
      expect(_calls(fake).single.$2, {'preset_mode': 'boost'});
    });

    testWidgets('they do nothing while it is off', (t) async {
      final fake = await _mount(t);
      await t.tap(find.text('AC'));
      await t.pumpAndSettle();
      await t.tap(find.text(Strings.en.climatePreset('boost')));
      await t.pump(const Duration(seconds: 5));
      expect(fake.calls, isEmpty);
    });
  });

  testWidgets('ventilation: its presets, and off', (t) async {
    final fake = await _mount(t);
    await t.tap(find.text('Air'));
    await t.pumpAndSettle();
    expect(find.text(Strings.en.climatePreset('standby')), findsNothing);
    await t.tap(find.text(Strings.en.climatePreset('intensive')));
    await t.pump(const Duration(seconds: 5));
    await t.tap(find.text(Strings.en.turnOff));
    await t.pump(const Duration(seconds: 5));
    expect(
      [for (final c in _calls(fake)) c.$2],
      [
        {'preset_mode': 'intensive'},
        {'hvac_mode': 'off'},
      ],
    );
  });

  group('style: week', () {
    final config = ScreensaverConfig.fromMap(const {
      'after': 30,
      'style': 'week',
      'weather': 'weather.w',
      'boxes': [
        {
          'name': 'Room',
          'entities': ['sensor.t', 'sensor.h'],
        },
        {'name': 'Air', 'entity': 'climate.air', 'page': 'ventilation'},
      ],
    });

    test('survives a setting changed on the panel', () {
      final c = config.withOverrides({'after': 60});
      expect(c.week, isTrue);
      expect(c.boxes, hasLength(2));
      expect(c.weather, 'weather.w');
    });

    testWidgets('five days, the house, and any touch wakes', (t) async {
      final (fake, env) = await _env();
      final now = DateTime.now();
      fake.forecast = [
        for (var i = 0; i < 7; i++)
          {
            'datetime': DateTime(
              now.year,
              now.month,
              now.day + i,
              12,
            ).toUtc().toIso8601String(),
            'condition': 'sunny',
            'temperature': 11 + i,
            // some services give no low
            if (i != 2) 'templow': i,
          },
      ];
      var woken = 0;
      await _show(
        t,
        Screensaver(
          config: config,
          onWake: () => woken++,
          weather: SaverWeek(config: config, env: env),
        ),
      );
      await t.pump();
      for (var i = 0; i < 5; i++) {
        expect(find.text('${11 + i}°'), findsAtLeastNWidgets(1));
      }
      expect(find.text('16°'), findsNothing);
      expect(find.text('24.2° · 53%'), findsOneWidget);
      expect(find.text(Strings.en.climatePreset('normal')), findsOneWidget);
      await t.tapAt(const Offset(240, 300));
      expect(woken, 1);
      await t.pumpWidget(const SizedBox());
    });
  });
}
