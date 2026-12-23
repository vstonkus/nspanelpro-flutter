import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/cards/env.dart';
import 'package:nspanel_app/cards/registry.dart';
import 'package:nspanel_app/cards/vacuum_page.dart';
import 'package:nspanel_app/config/settings.dart';
import 'package:nspanel_app/ha/connection.dart';
import 'package:nspanel_app/ha/states.dart';
import 'package:nspanel_app/l10n/strings.dart';

import 'connection_test.dart' show FakeHa, st;

const _dims = {
  'supported_color_modes': ['brightness'],
};

final Map<String, dynamic> _states = {
  'light.top': st('light.top', 'off', _dims),
  'automation.motion': st('automation.motion', 'on', {}),
  'select.air': st('select.air', 'normal', {}),
  'timer.air': st('timer.air', 'idle', {}),
  'vacuum.robot': st('vacuum.robot', 'docked', {
    'fan_speed': 'balanced',
    'fan_speed_list': ['quiet', 'balanced', 'turbo', 'max'],
  }),
  'select.mode': st('select.mode', 'vac_and_mop', {}),
  'sensor.filter': st('sensor.filter', '12', {}),
  'sensor.dock': st('sensor.dock', 'ok', {}),
  'button.filter': st('button.filter', 'unknown', {}),
};

const _card = {
  'type': 'custom:nspanel-bath-card',
  'lights': [
    {'entity': 'light.top', 'name': 'Ceiling'},
  ],
  'auto': {
    'entity': 'automation.motion',
    'name': 'Sensor',
    'start': 'script.auto',
  },
  'air': {
    'entity': 'select.air',
    'timer': 'timer.air',
    'start': 'script.air',
    'name': 'Air',
  },
  'towels': {'name': 'Towels'},
  'vacuum': {
    'entity': 'vacuum.robot',
    'map': 'image.map',
    'name': 'Robot',
    'mode': 'select.mode',
    'care': [
      {
        'entity': 'sensor.filter',
        'name': 'Filter',
        'text': 'Wash it',
        'done': 'button.filter',
      },
      {
        'entity': 'sensor.dock',
        'name': 'Dock',
        'words': {'water_empty': 'Fill the tank'},
      },
    ],
  },
};

Future<FakeHa> _mount(
  WidgetTester t, {
  List<Map<String, dynamic>> changed = const [],
  Map<String, String> rooms = const {},
}) async {
  vacuumPicture = (_) => MemoryImage(base64Decode('R0lGODlhAQABAAAAACw='));
  final all = {..._states, for (final s in changed) s['entity_id']: s};
  final fake =
      FakeHa({
          for (final e in all.entries)
            '${e.key}': (jsonDecode(jsonEncode(e.value)) as Map)
                .cast<String, dynamic>(),
        })
        ..serviceResponses = {
          'roborock.get_maps': {
            'vacuum.robot': {
              'maps': [
                {'rooms': rooms},
              ],
            },
          },
        };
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
            child: buildCard(
              _card,
              PanelEnv(
                states: states,
                conn: conn,
                settings: Settings(url: 'http://x', token: 't'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pump();
  return fake;
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f);
  await t.pumpAndSettle();
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// The timers of a press and of the page run out.
Future<void> _done(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 5));
}

void main() {
  group('lights', () {
    testWidgets('a hand on a light turns its sensor off first', (t) async {
      final fake = await _mount(t);
      await _tap(t, find.text('Ceiling'));
      expect(fake.calls, [
        'automation.turn_off {"entity_id":"automation.motion"}',
        'light.turn_on {"entity_id":"light.top"}',
      ]);
      await _done(t);
    });

    testWidgets('with the sensor off already, only the light', (t) async {
      final fake = await _mount(
        t,
        changed: [st('automation.motion', 'off', {})],
      );
      await _tap(t, find.text('Ceiling'));
      expect(fake.calls, ['light.turn_on {"entity_id":"light.top"}']);
      fake.calls.clear();
      await _tap(t, find.text('Sensor'));
      expect(fake.calls, ['script.turn_on {"entity_id":"script.auto"}']);
      await _done(t);
    });
  });

  group('ventilation', () {
    Map<String, dynamic> running() => st('timer.air', 'active', {
      'finishes_at': DateTime.now()
          .add(const Duration(minutes: 23, seconds: 30))
          .toIso8601String(),
    });

    testWidgets('starts from the usual mode', (t) async {
      final fake = await _mount(t);
      await _tap(t, find.text('Air'));
      expect(fake.calls, ['script.turn_on {"entity_id":"script.air"}']);
      await _done(t);
    });

    testWidgets('says what is left, and a press ends it', (t) async {
      final fake = await _mount(
        t,
        changed: [st('select.air', 'intensive', {}), running()],
      );
      expect(find.text('Intensive · 24 min'), findsOneWidget);
      await _tap(t, find.text('Air'));
      expect(fake.calls, [
        'select.select_option {"entity_id":"select.air","option":"normal"}',
      ]);
      await _done(t);
    });

    for (final (what, mode, timer) in [
      ('another mode', 'boost', null),
      ('another mode, with a timer that still runs', 'away', running),
      ('the same mode, chosen by somebody else', 'intensive', null),
      ('no connection', 'unavailable', running),
    ]) {
      testWidgets('leaves alone: $what', (t) async {
        final fake = await _mount(
          t,
          changed: [st('select.air', mode, {}), ?timer?.call()],
        );
        await _tap(t, find.text('Air'));
        expect(fake.calls, isEmpty);
        await _done(t);
      });
    }
  });

  testWidgets('a towel rail to come cannot be pressed', (t) async {
    final fake = await _mount(t);
    expect(find.text('Not connected'), findsOneWidget);
    await _tap(t, find.text('Towels'));
    expect(fake.calls, isEmpty);
    await _done(t);
  });

  group('vacuum', () {
    testWidgets('without rooms it cleans everything', (t) async {
      final fake = await _mount(t);
      await _tap(t, find.text('Robot'));
      fake.calls.clear();
      await _tap(t, _key('start'));
      expect(fake.calls, ['vacuum.start {"entity_id":"vacuum.robot"}']);
      await _done(t);
    });

    testWidgets('cleans the chosen rooms, by number', (t) async {
      final fake = await _mount(
        t,
        rooms: {'18': 'Hall', '16': 'Kitchen', '17': 'Bath'},
      );
      await _tap(t, find.text('Robot'));
      fake.calls.clear();
      await _tap(t, find.text('Hall'));
      await _tap(t, find.text('Bath'));
      await _tap(t, find.text('Kitchen'));
      await _tap(t, find.text('Bath'));
      expect(find.text('Clean chosen: 2'), findsOneWidget);
      await _tap(t, _key('start'));
      expect(fake.calls, [
        'vacuum.send_command {"entity_id":"vacuum.robot",'
            '"command":"app_segment_clean",'
            '"params":[{"segments":[16,18],"repeat":1}]}',
      ]);
      await _done(t);
    });

    testWidgets('rooms without names: a line says where to give them', (
      t,
    ) async {
      await _mount(t);
      await _tap(t, find.text('Robot'));
      expect(find.textContaining('Roborock app'), findsOneWidget);
      expect(t.takeException(), isNull);
      await _done(t);
    });

    testWidgets('many rooms have a page with large buttons', (t) async {
      final fake = await _mount(
        t,
        rooms: {for (var i = 1; i <= 11; i++) '$i': 'Room $i'},
      );
      await _tap(t, find.text('Robot'));
      expect(find.text('Room 3'), findsNothing);
      await _tap(t, _key('rooms'));
      final size = t.getSize(
        find.ancestor(
          of: find.text('Room 3'),
          matching: find.byType(GestureDetector),
        ).first,
      );
      expect(size.width, greaterThan(120));
      expect(size.height, greaterThan(50));
      fake.calls.clear();
      await _tap(t, _key('start-rooms'));
      expect(fake.calls, isEmpty);
      await _tap(t, find.text('Room 3'));
      await _tap(t, find.text('Room 10'));
      await _tap(t, _key('start-rooms'));
      expect(fake.calls, [
        'vacuum.send_command {"entity_id":"vacuum.robot",'
            '"command":"app_segment_clean",'
            '"params":[{"segments":[3,10],"repeat":1}]}',
      ]);
      await _done(t);
    });

    testWidgets('the map fills the screen and is enlarged', (t) async {
      await _mount(
        t,
        changed: [
          st('image.map', '2026-12-24T00:00:00', {'entity_picture': '/map'}),
        ],
      );
      await _tap(t, find.text('Robot'));
      await _tap(t, _key('map'));
      final view = t
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!;
      double scale() => view.value.getMaxScaleOnAxis();
      Future<void> pinch(double by) async {
        const middle = Offset(240, 200);
        final a = await t.startGesture(middle - const Offset(40, 0));
        final b = await t.startGesture(middle + const Offset(40, 0));
        for (var i = 0; i < 5; i++) {
          await a.moveBy(Offset(-by / 5, 0));
          await b.moveBy(Offset(by / 5, 0));
          await t.pump();
        }
        await a.up();
        await b.up();
        await t.pumpAndSettle();
      }

      await pinch(60);
      expect(scale(), greaterThan(1.6));
      await _tap(t, _key('zoom-out'));
      await _tap(t, _key('zoom-out'));
      await _tap(t, _key('zoom-out'));
      expect(scale(), 1);
      expect(view.value.getTranslation().x, 0);

      // two taps in a corner: that corner stays under the finger
      const corner = Offset(60, 420);
      final spot = view.toScene(corner);
      await t.tapAt(corner);
      await t.pump(const Duration(milliseconds: 60));
      await t.tapAt(corner);
      await t.pumpAndSettle();
      expect(scale(), closeTo(3, .01));
      expect((view.toScene(corner) - spot).distance, lessThan(1));

      for (var i = 0; i < 9; i++) {
        await _tap(t, _key('zoom-in'));
      }
      expect(scale(), closeTo(8, .01));
      await _tap(t, _key('map-close'));
      expect(find.byType(InteractiveViewer), findsNothing);
      await _done(t);
    });

    testWidgets('while it cleans, the button pauses', (t) async {
      final fake = await _mount(
        t,
        rooms: {'16': 'Kitchen'},
        changed: [st('vacuum.robot', 'cleaning', {})],
      );
      await _tap(t, find.text('Robot'));
      fake.calls.clear();
      await _tap(t, find.text('Kitchen'));
      await _tap(t, _key('start'));
      expect(fake.calls, ['vacuum.pause {"entity_id":"vacuum.robot"}']);
      await _done(t);
    });

    testWidgets('no sign while nothing is due', (t) async {
      await _mount(t);
      await _tap(t, find.text('Robot'));
      expect(_key('care'), findsNothing);
      await _done(t);
    });

    testWidgets('the sign on the tile opens the text at once', (t) async {
      await _mount(t, changed: [st('sensor.filter', '-1', {})]);
      await _tap(t, _key('badge'));
      expect(find.text('Wash it'), findsOneWidget);
      expect(_key('start'), findsNothing);
      await _done(t);
    });

    testWidgets('the sign opens the text; done asks once', (t) async {
      final fake = await _mount(
        t,
        changed: [
          st('sensor.filter', '-2.5', {}),
          st('sensor.dock', 'water_empty', {}),
        ],
      );
      await _tap(t, find.text('Robot'));
      expect(find.text('Wash it'), findsNothing);
      await _tap(t, _key('care'));
      expect(find.text('Wash it'), findsOneWidget);
      expect(find.text('Fill the tank'), findsOneWidget);
      fake.calls.clear();
      await _tap(t, find.text('Done'));
      expect(fake.calls, isEmpty);
      await _tap(t, find.text('Sure?'));
      expect(fake.calls, ['button.press {"entity_id":"button.filter"}']);
      await _done(t);
    });
  });
}
