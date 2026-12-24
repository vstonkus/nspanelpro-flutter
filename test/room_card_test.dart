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
import 'package:nspanel_app/ui/pager.dart';
import 'package:nspanel_app/ui/saver_scene.dart';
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
  'light.white': st('light.white', 'on', {
    'brightness': 77,
    'supported_color_modes': ['color_temp'],
    'color_mode': 'color_temp',
    'color_temp_kelvin': 4000,
    'min_color_temp_kelvin': 2400,
    'max_color_temp_kelvin': 5500,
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
    'preset_modes': ['standby', 'boost', 'fireplace', 'normal', 'intensive'],
    'preset_mode': 'normal',
  }),
  'cover.in': st('cover.in', 'open', {
    'current_position': 25,
    'supported_features': 15,
  }),
  'cover.out': st('cover.out', 'unavailable', {'supported_features': 15}),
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
      'dim': false,
      'lights': [
        {'entity': 'light.table', 'name': 'Table'},
      ],
    },
  ],
  'climate': [
    {'entity': 'climate.ac', 'name': 'AC'},
    {
      'entity': 'climate.air',
      'name': 'Air',
      'page': 'ventilation',
      'covers': [
        {'entity': 'cover.in', 'name': 'Supply'},
        {'entity': 'cover.out', 'name': 'Extract'},
      ],
    },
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
  testWidgets('a tap switches, also where a drag does not dim', (t) async {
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

  testWidgets('a row can leave the icons out and draw large names', (t) async {
    final (_, env) = await _env();
    const card = {
      'type': 'custom:nspanel-room-card',
      'rows': [
        {
          'show_icon': false,
          'text_size': 40,
          'lights': [
            {'entity': 'light.sofa', 'name': 'Sofa'},
            {'entity': 'light.table', 'name': 'Background', 'show_icon': true},
          ],
        },
      ],
    };
    await _show(t, buildCard(card, env));
    expect(find.byType(Icon), findsOneWidget);
    expect(t.widget<Text>(find.text('Sofa')).style!.fontSize, 40);
    expect(t.widget<Text>(find.text('50%')).style!.fontSize, 30);
    expect(find.text('Off'), findsNothing);
    expect(t.takeException(), isNull);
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

  testWidgets('dim: false leaves dimming to the page', (t) async {
    final fake = await _mount(t);
    await t.drag(find.text('Table'), const Offset(0, -80));
    await t.pump(const Duration(seconds: 3));
    expect(fake.calls, isEmpty);
    await t.longPress(find.text('Table'));
    await t.pumpAndSettle();
    expect(find.byType(ControlSheet), findsOneWidget);
    expect(fake.calls, isEmpty);
  });

  testWidgets('the level is there only while a light is on', (t) async {
    await _mount(t);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.textContaining('%'), findsNWidgets(3)); // and the humidity
    // both climate units still say what they do
    expect(find.text(Strings.en.off), findsOneWidget);
    // every row is as high as the next
    double top(String s) => t.getCenter(find.text(s)).dy;
    expect(top('Table') - top('Sofa'), greaterThan(110));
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

  group('how warm a white lamp is', () {
    Finder slider() => find.byKey(const ValueKey('temperature'));
    Future<FakeHa> open(
      WidgetTester t, [
      Map<String, Map<String, dynamic>> changed = const {},
    ]) async {
      final (fake, env) = await _env(changed);
      const lights = [
        {'entity': 'light.white', 'name': 'White'},
      ];
      await _show(
        t,
        buildCard({
          ..._room,
          'rows': [
            {'lights': lights},
          ],
        }, env),
      );
      await t.longPress(find.text('White'));
      await t.pumpAndSettle();
      return fake;
    }

    List<int> sent(FakeHa fake) => [
      for (final (_, data) in _calls(fake)) data['color_temp_kelvin'] as int,
    ];

    testWidgets('− and + go by 50 K, press after press', (t) async {
      final fake = await open(t);
      expect(find.text('4000 K'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('cooler'));
      await t.pump();
      await t.tap(find.bySemanticsLabel('cooler'));
      await t.pump();
      expect(find.text('4100 K'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('warmer'));
      await t.pump(const Duration(seconds: 3));
      expect(sent(fake), [4050, 4100, 4050]);
    });

    testWidgets('the lamp follows a drag, paced, and ends under the finger', (
      t,
    ) async {
      final fake = await open(t);
      final g = await t.startGesture(t.getCenter(slider()));
      for (var i = 0; i < 40; i++) {
        await g.moveBy(const Offset(-2, 0));
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(sent(fake).length, inInclusiveRange(2, 4));
      await g.up();
      await t.pump(const Duration(seconds: 3));
      final all = sent(fake);
      expect(all.every((k) => k % 50 == 0), isTrue);
      expect(all, [...all]..sort((a, b) => b - a));
      expect(all.last, inInclusiveRange(2800, 3300));
    });

    testWidgets('its ends are the ends of the lamp', (t) async {
      final fake = await open(t);
      final r = t.getRect(slider());
      await t.tapAt(r.centerLeft + const Offset(3, 0));
      await t.pump(const Duration(seconds: 3));
      await t.tapAt(r.centerRight - const Offset(3, 0));
      await t.pump(const Duration(seconds: 3));
      expect(sent(fake), [2400, 5500]);
    });

    testWidgets('unknown while it is off; a touch turns it on there', (t) async {
      final fake = await open(t, {
        'light.white': st('light.white', 'off', {
          'supported_color_modes': ['color_temp'],
          'min_color_temp_kelvin': 2400,
          'max_color_temp_kelvin': 5500,
        }),
      });
      expect(find.text('—'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('cooler'));
      await t.pump(const Duration(seconds: 1));
      expect(fake.calls, isEmpty);
      await t.tapAt(t.getCenter(slider()));
      await t.pump(const Duration(seconds: 3));
      expect(sent(fake), [3950]);
    });

    testWidgets('a place to jump to moves the slider with it', (t) async {
      final fake = await open(t);
      await t.tap(find.bySemanticsLabel('cooler'));
      await t.pump();
      await t.tap(find.text('Warm'));
      await t.pump();
      expect(find.text('2700 K'), findsOneWidget);
      await t.pump(const Duration(seconds: 3));
      expect(sent(fake), [4050, 2700]);
      expect(find.byType(ControlSheet), findsOneWidget);
    });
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

  testWidgets('ventilation: off and its presets, weak to strong', (t) async {
    final fake = await _mount(t);
    await t.tap(find.text('Air'));
    await t.pumpAndSettle();
    expect(find.text(Strings.en.climatePreset('standby')), findsNothing);
    expect(find.text(Strings.en.climatePreset('fireplace')), findsNothing);
    final x = [
      for (final p in [Strings.en.off, 'Normal', 'Intensive'])
        t.getCenter(find.text(p).last).dx,
    ];
    expect(x, [...x]..sort());
    expect(find.text('Maximum'), findsOneWidget);
    await t.tap(find.text(Strings.en.climatePreset('intensive')));
    await t.pump(const Duration(seconds: 5));
    await t.tap(find.text(Strings.en.off));
    await t.pump(const Duration(seconds: 5));
    expect(
      [for (final c in _calls(fake)) c.$2],
      [
        {'preset_mode': 'intensive'},
        {'hvac_mode': 'off'},
      ],
    );
  });

  testWidgets('a preset starts ventilation that is off', (t) async {
    final off = st('climate.air', 'off', {
      ...(_states['climate.air']!['attributes'] as Map).cast<String, dynamic>(),
    });
    final fake = await _mount(t, {'climate.air': off});
    await t.tap(find.text('Air'));
    await t.pumpAndSettle();
    await t.tap(find.text('Intensive'));
    await t.pump(const Duration(seconds: 5));
    expect(
      [for (final c in _calls(fake)) c.$2],
      [
        {'hvac_mode': 'heat_cool'},
        {'preset_mode': 'intensive'},
      ],
    );
  });

  group('the dampers', () {
    Future<FakeHa> open(WidgetTester t) async {
      final fake = await _mount(t);
      await t.tap(find.text('Air'));
      await t.pumpAndSettle();
      await t.tap(find.text(Strings.en.dampers));
      await t.pumpAndSettle();
      expect(fake.calls, isEmpty);
      return fake;
    }

    void now(FakeHa fake, String state, int position) {
      final s = fake.states['cover.in']!;
      s['state'] = state;
      (s['attributes'] as Map)['current_position'] = position;
      fake.push('cover.in');
    }

    testWidgets('shows where it goes until it is there, and stops', (t) async {
      final fake = await open(t);
      expect(find.text('25%'), findsOneWidget);
      await t.tap(find.text(Strings.en.coverOpen).first);
      await t.pump();
      now(fake, 'opening', 30);
      await t.pump(const Duration(seconds: 6));
      expect(find.text('100%'), findsOneWidget);
      await t.tap(find.text(Strings.en.coverStop));
      now(fake, 'open', 60);
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      expect(find.text('60%'), findsOneWidget);
      expect(find.text(Strings.en.coverStop), findsNothing);
      expect(
        [for (final c in _calls(fake)) c.$1],
        ['cover.open_cover', 'cover.stop_cover'],
      );
    });

    testWidgets('a drag sends one position, a taken one none', (t) async {
      final fake = await open(t);
      Future<TestGesture> drag() async {
        final g = await t.startGesture(t.getCenter(find.text('25%')));
        for (var i = 0; i < 8; i++) {
          await g.moveBy(const Offset(0, -6));
          await t.pump(const Duration(milliseconds: 16));
        }
        return g;
      }

      await (await drag()).cancel();
      await t.pump(const Duration(seconds: 5));
      expect(fake.calls, isEmpty);
      expect(find.text('25%'), findsOneWidget);
      await (await drag()).up();
      await t.pump(const Duration(seconds: 1));
      final (service, data) = _calls(fake).single;
      expect(service, 'cover.set_cover_position');
      expect(data['position'], greaterThan(55));
      // it never moved: back to what is
      await t.pump(const Duration(seconds: 5));
      expect(find.text('25%'), findsOneWidget);
    });

    testWidgets('one that is away takes nothing', (t) async {
      final fake = await open(t);
      expect(find.text(Strings.en.unavailable), findsOneWidget);
      await t.tap(
        find.text(Strings.en.coverOpen).last,
        warnIfMissed: false,
      );
      await t.pump(const Duration(seconds: 1));
      expect(fake.calls, isEmpty);
    });
  });

  testWidgets('show_state: false leaves only names of what is off', (t) async {
    final (_, env) = await _env({
      'light.gone': st('light.gone', 'unavailable'),
    });
    await _show(
      t,
      Padding(
        padding: const EdgeInsets.all(12),
        child: buildCard({
          ..._room,
          'show_state': false,
          'climate_height': 72,
          'climate_text_size': 19,
          'rows': [
            {
              'show_icon': false,
              'name_at': 'bottom',
              'text_size': 32,
              'lights': [
                {'entity': 'light.sofa', 'name': 'Sofa'},
                {'entity': 'light.table', 'name': 'Table'},
                {'entity': 'light.gone', 'name': 'Gone'},
              ],
            },
          ],
        }, env),
      ),
    );
    expect(t.takeException(), isNull);
    expect(find.text('Off'), findsNothing);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text(Strings.en.unavailable), findsOneWidget);
    expect(find.textContaining('21'), findsOneWidget);
    // a lit light's name stays level with the others
    expect(
      t.getRect(find.text('Sofa')).bottom,
      t.getRect(find.text('Table')).bottom,
    );
    expect(t.widget<Text>(find.text('AC')).style!.fontSize, 19);
  });

  testWidgets('names at the bottom left, and a low row of climate', (t) async {
    final (_, env) = await _env();
    await _show(
      t,
      Padding(
        padding: const EdgeInsets.all(12),
        child: buildCard({
          ..._room,
          'climate_height': 56,
          'rows': [
            {
              'show_icon': false,
              'name_at': 'bottom',
              'lights': [
                {'entity': 'light.sofa', 'name': 'Sofa', 'icon': 'mdi:sofa'},
                {'entity': 'light.table', 'name': 'Table'},
              ],
            },
          ],
        }, env),
      ),
    );
    expect(t.takeException(), isNull);
    Finder of(String id) => find.byKey(ValueKey<dynamic>(id));
    Rect tile(String id) => t.getRect(of(id));
    for (final (id, name) in [('light.sofa', 'Sofa'), ('light.table', 'Table')]) {
      final at = t.getRect(find.text(name)), all = tile(id);
      expect(at.left - all.left, lessThan(24));
      expect(all.bottom - at.bottom, lessThan(48));
      expect(
        find.descendant(
          of: of(id),
          matching: find.byType(Icon),
        ),
        findsNothing,
      );
    }
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('Off'), findsWidgets);
    expect(tile('climate.ac').height, 56);
    expect(tile('light.sofa').height, greaterThan(300));
  });

  testWidgets('a press on the temperature opens the coming days', (t) async {
    final (fake, env) = await _env();
    final now = DateTime.now();
    fake.forecast = [
      for (var i = 0; i < 6; i++)
        {
          'datetime': DateTime(
            now.year,
            now.month,
            now.day + i,
            12,
          ).toUtc().toIso8601String(),
          'condition': 'rainy',
          'temperature': 11 + i,
          'templow': -i,
          'precipitation_probability': i == 0 ? 43 : 0,
          'precipitation': 0,
        },
    ];
    await _show(
      t,
      PanelPager(
        pages: [
          buildCard({
            'type': 'custom:nspanel-room-card',
            'weather': 'weather.w',
            'rows': _room['rows'],
          }, env),
        ],
      ),
    );
    Future<void> press(Offset at) async {
      await t.tapAt(at);
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      await t.pump();
    }

    // the edge of the glass, the clock, and the gap above the lights
    for (final at in const [Offset(400, 1), Offset(40, 30), Offset(240, 56)]) {
      await press(at);
      expect(find.byIcon(Icons.close), findsOneWidget, reason: '$at');
      await t.tap(find.byIcon(Icons.close));
      await t.pumpAndSettle();
    }
    await press(t.getCenter(find.text('5°')));
    expect(find.text(Strings.en.calToday), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      expect(find.text('${11 + i}°'), findsOneWidget);
    }
    expect(find.text('43%'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.byIcon(Icons.close));
    await t.pumpAndSettle();
    expect(find.text(Strings.en.calToday), findsNothing);
    expect(fake.calls, isEmpty);
    await t.pumpWidget(const SizedBox());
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

    test('scene: up to and including its last day', () {
      ScreensaverConfig of(Map<String, Object?> m) =>
          ScreensaverConfig.fromMap({'style': 'week', ...m})
              .withOverrides({'after': 60});
      final c = of({'scene': 'christmas', 'scene_until': '2027-01-06'});
      expect(c.sceneOn(DateTime(2027, 1, 6, 23, 59)), isTrue);
      expect(c.sceneOn(DateTime(2027, 1, 7)), isFalse);
      expect(of({'scene': 'christmas'}).sceneOn(DateTime(2030)), isTrue);
      expect(of({'scene': 'beach'}).sceneOn(DateTime(2026)), isFalse);
    });

    testWidgets('scene: the clock in the snow, afterwards the usual screen', (
      t,
    ) async {
      final (_, env) = await _env();
      Future<void> show(String until) => t.pumpWidget(
        MaterialApp(
          home: Material(
            child: SaverScene(
              key: ValueKey(until),
              config: ScreensaverConfig.fromMap({
                'style': 'week',
                'scene': 'christmas',
                'scene_until': until,
              }),
              env: env,
              after: const Text('usual'),
            ),
          ),
        ),
      );
      await show('2999-01-06');
      await t.pump(const Duration(seconds: 1));
      expect(find.textContaining(':'), findsOneWidget);
      expect(find.text('usual'), findsNothing);

      await show('2020-01-06');
      expect(find.text('usual'), findsOneWidget);
      expect(find.textContaining(':'), findsNothing);
      await t.pumpWidget(const SizedBox());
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
