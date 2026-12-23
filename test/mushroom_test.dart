import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/cards/env.dart';
import 'package:nspanel_app/cards/grid_layout.dart';
import 'package:nspanel_app/cards/registry.dart';
import 'package:nspanel_app/config/dashboard.dart';
import 'package:nspanel_app/config/settings.dart';
import 'package:nspanel_app/ha/connection.dart';
import 'package:nspanel_app/ha/states.dart';
import 'package:nspanel_app/ui/mushroom.dart';
import 'package:nspanel_app/ui/sheet.dart';
import 'package:nspanel_app/ui/theme.dart';
import 'package:nspanel_app/util/text_scale.dart';

import 'connection_test.dart' show FakeHa, st;

/// A room as it is on the wall: four lights, an air conditioner, blinds.
Map<String, dynamic> light(String e, String area, {bool collapse = true}) => {
  'type': 'custom:mushroom-light-card',
  'entity': 'light.$e',
  'name': e,
  'show_brightness_control': true,
  'collapsible_controls': collapse,
  'icon': 'mdi:lightbulb',
  'icon_color': '#61564F',
  'view_layout': {'grid-area': area},
};

final room = {
  'type': 'custom:layout-card',
  'layout_type': 'custom:grid-layout',
  'layout': {
    'grid-template-columns': '1fr 1fr',
    'grid-template-rows': '160px 160px 130px 120px',
    'grid-template-areas': '"A B"\n"C D"\n"E E"\n"F F"\n',
  },
  'cards': [
    light('one', 'A'),
    light('two', 'B'),
    light('three', 'C'),
    light('four', 'D'),
    {
      'type': 'custom:mushroom-climate-card',
      'entity': 'climate.ac',
      'name': 'AC',
      'hvac_modes': ['cool'],
      'show_temperature_control': true,
      'view_layout': {'grid-area': 'E'},
    },
    {
      'type': 'custom:mushroom-cover-card',
      'entity': 'cover.blinds',
      'name': 'Blinds',
      'show_position_control': true,
      'show_tilt_position_control': true,
      'show_buttons_control': true,
      'tap_action': {'action': 'more-info'},
      'view_layout': {'grid-area': 'F'},
    },
  ],
};

Map<String, Map<String, dynamic>> house() => {
  'light.one': st('light.one', 'on', {
    'supported_color_modes': ['brightness'],
    'brightness': 128,
  }),
  'light.two': st('light.two', 'off', {
    'supported_color_modes': ['brightness'],
  }),
  'light.three': st('light.three', 'on', {
    'supported_color_modes': ['color_temp'],
    'min_color_temp_kelvin': 3000,
    'max_color_temp_kelvin': 6500,
    'brightness': 255,
  }),
  'light.four': st('light.four', 'unavailable', {}),
  'climate.ac': st('climate.ac', 'off', {
    'hvac_modes': ['off', 'heat_cool', 'cool', 'heat', 'fan_only', 'dry'],
    'temperature': 23.0,
    'current_temperature': 24.5,
    'min_temp': 18.0,
    'max_temp': 30.0,
    'target_temp_step': 0.5,
    'fan_modes': ['auto', 'low'],
    'fan_mode': 'auto',
  }),
  'cover.blinds': st('cover.blinds', 'open', {
    'current_position': 50,
    'current_tilt_position': 100,
    'supported_features': 191,
  }),
};

Future<FakeHa> mount(
  WidgetTester tester, {
  Map<String, dynamic>? card,
  double text = 1,
  Map<String, Map<String, dynamic>> change = const {},
}) async {
  tester.view.physicalSize = const Size(480, 480);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final fake = FakeHa({...house(), ...change});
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
  addTearDown(() => unawaited(conn.dispose()));
  await tester.pumpWidget(
    MaterialApp(
      theme: Ns.theme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: PanelTextScaler(text)),
        child: child!,
      ),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(12),
          child: buildCard(
            card ?? room,
            PanelEnv(
              states: states,
              conn: conn,
              settings: Settings(url: 'http://fake', token: 'test'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

Finder cardOf(String name) =>
    find.ancestor(of: find.text(name), matching: find.byType(MushroomCard));
Finder inCard(String name, Finder f) =>
    find.descendant(of: cardOf(name), matching: f);
Finder button(String name, String label) => inCard(
  name,
  find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label),
);

void main() {
  testWidgets('the whole room fits on the screen, nothing cut', (tester) async {
    await mount(tester);
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(tester.getRect(cardOf('one')).topLeft, const Offset(12, 12));
    final last = tester.getRect(cardOf('Blinds'));
    expect(last.bottom, moreOrLessEquals(468));
    expect(last.left, 12);
    expect(last.right, 468);
    expect(tester.getSize(cardOf('one')), tester.getSize(cardOf('four')));
    // something to hit with a finger
    expect(tester.getSize(inCard('one', find.byType(MushroomSlider))).height, greaterThan(42));
    expect(tester.getSize(button('Blinds', 'Stop')).height, greaterThan(42));
  });

  testWidgets('states read as in Home Assistant', (tester) async {
    await mount(tester);
    expect(inCard('one', find.text('50%')), findsOneWidget);
    expect(inCard('two', find.text('Off')), findsOneWidget);
    expect(inCard('four', find.text('Unavailable')), findsOneWidget);
    expect(inCard('AC', find.text('Off - 24.5 °C')), findsOneWidget);
    expect(inCard('AC', find.text('23.0')), findsOneWidget);
    expect(inCard('Blinds', find.text('Open - 50%')), findsOneWidget);
    // the slider is there while the light is on
    expect(inCard('one', find.byType(MushroomSlider)), findsOneWidget);
    expect(inCard('two', find.byType(MushroomSlider)), findsNothing);
  });

  testWidgets('a tap on the card toggles, on the slider sets', (tester) async {
    final fake = await mount(tester);
    await tester.tap(find.text('two'));
    await tester.pumpAndSettle();
    expect(fake.calls, ['light.turn_on {"entity_id":"light.two"}']);
    expect(inCard('two', find.byType(MushroomSlider)), findsOneWidget);
    fake.calls.clear();

    final slider = tester.getRect(inCard('one', find.byType(MushroomSlider)));
    await tester.tapAt(Offset(slider.left + slider.width * .75, slider.center.dy));
    await tester.pumpAndSettle();
    expect(fake.calls, ['light.turn_on {"entity_id":"light.one","brightness_pct":75}']);
    expect(inCard('one', find.text('75%')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('dragging the slider sends one command, and never off', (tester) async {
    final fake = await mount(tester);
    final slider = tester.getRect(inCard('one', find.byType(MushroomSlider)));
    final g = await tester.startGesture(slider.center);
    // resting on it first is not a hold on the card
    await tester.pump(const Duration(milliseconds: 600));
    await g.moveBy(const Offset(-30, 0));
    await tester.pump();
    await g.moveTo(Offset(slider.left - 60, slider.center.dy));
    await tester.pump();
    expect(fake.calls, isEmpty);
    expect(inCard('one', find.text('1%')), findsOneWidget);
    await g.up();
    await tester.pumpAndSettle();
    expect(fake.calls, ['light.turn_on {"entity_id":"light.one","brightness_pct":1}']);
    expect(find.byType(ControlSheet), findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a touch Android takes away sets nothing', (tester) async {
    final fake = await mount(tester);
    final slider = inCard('one', find.byType(MushroomSlider));
    final g = await tester.startGesture(tester.getCenter(slider));
    await g.moveBy(const Offset(40, 0));
    await tester.pump();
    await g.cancel();
    await tester.pumpAndSettle();
    expect(fake.calls, isEmpty);
    expect(inCard('one', find.text('50%')), findsOneWidget);
  });

  testWidgets('a finger going up or down over a slider sets nothing', (tester) async {
    final fake = await mount(tester);
    final slider = inCard('one', find.byType(MushroomSlider));
    await tester.drag(slider, const Offset(4, 80));
    await tester.pumpAndSettle();
    expect(fake.calls, isEmpty);
    expect(inCard('one', find.text('50%')), findsOneWidget);
  });

  testWidgets('a level the lamp never took goes back by itself', (tester) async {
    final fake = await mount(tester);
    fake.states.remove('light.one');
    final r = tester.getRect(inCard('one', find.byType(MushroomSlider)));
    await tester.tapAt(Offset(r.left + r.width * .9, r.center.dy));
    await tester.pump();
    expect(inCard('one', find.text('90%')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump();
    expect(inCard('one', find.text('50%')), findsOneWidget);
  });

  testWidgets('two quick taps: the last one counts', (tester) async {
    final fake = await mount(tester);
    fake.states.remove('light.two'); // slow to answer
    await tester.tap(find.text('two'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('two'));
    await tester.pump();
    expect(fake.calls, [
      'light.turn_on {"entity_id":"light.two"}',
      'light.turn_off {"entity_id":"light.two"}',
    ]);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('off right after plus: no setpoint follows', (tester) async {
    final fake = await mount(tester);
    await tester.tap(button('AC', 'Turn on'));
    await tester.pump();
    await tester.tap(button('AC', 'increase'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(button('AC', 'Turn off'));
    await tester.pump(const Duration(seconds: 5));
    expect([for (final c in fake.calls) c.split(' ').first], [
      'climate.set_hvac_mode',
      'climate.set_hvac_mode',
    ]);
    expect(fake.calls.last, contains('"off"'));
  });

  testWidgets('stopped half way, the page goes on from there', (tester) async {
    final fake = await mount(tester);
    await tester.tap(find.text('Blinds'));
    await tester.pumpAndSettle();
    fake.states.remove('cover.blinds'); // still where it was
    await tester.tapAt(const Offset(94, 110)); // the top of the slider: open
    await tester.pump();
    expect(find.text('50%'), findsNothing);
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(find.text('50%'), findsOneWidget);
    fake.calls.clear();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(fake.calls.single, contains('"position":55'));
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('blinds that have not said where they are still move', (tester) async {
    final fake = await mount(
      tester,
      change: {
        'cover.blinds': st('cover.blinds', 'unknown', {'supported_features': 191}),
      },
    );
    expect(inCard('Blinds', find.text('Unknown')), findsOneWidget);
    await tester.tap(button('Blinds', 'Open'));
    await tester.pump();
    expect(fake.calls, ['cover.open_cover {"entity_id":"cover.blinds"}']);
  });

  testWidgets('at the largest text size nothing is cut or overflows', (tester) async {
    await mount(tester, text: 1.4);
    expect(tester.takeException(), isNull);
    final state = tester.renderObject<RenderBox>(inCard('AC', find.text('Off - 24.5 °C')));
    expect(state.size.height, greaterThan(13 * 1.4 * 1.29));
    final name = tester.getSize(inCard('AC', find.text('AC')));
    expect(name.height, greaterThan(16 * 1.4));
    expect(tester.getSize(inCard('one', find.byType(MushroomSlider))).height, greaterThan(36));
  });

  testWidgets('a very long name is cut, not shrunk away', (tester) async {
    const long = 'A lamp with a name nobody would ever give to a lamp';
    await mount(tester, card: {...light('one', ''), 'name': long});
    final box = tester.renderObject<RenderBox>(find.text(long));
    final drawn = tester.getRect(find.text(long));
    expect(drawn.height / box.size.height, greaterThan(.79));
  });

  testWidgets('a hold opens the page, warm and cool where the lamp can', (tester) async {
    final fake = await mount(tester);
    await tester.longPress(find.text('three'));
    await tester.pumpAndSettle();
    expect(find.byType(ControlSheet), findsOneWidget);
    await tester.tap(find.text('Warm'));
    await tester.pumpAndSettle();
    // inside what this lamp can do
    expect(fake.calls, ['light.turn_on {"entity_id":"light.three","color_temp_kelvin":3000}']);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    await tester.longPress(find.text('one'));
    await tester.pumpAndSettle();
    expect(find.text('Warm'), findsNothing);
    expect(find.text('Mid'), findsOneWidget);
  });

  testWidgets('the air conditioner starts in the mode the card names', (tester) async {
    final fake = await mount(tester);
    await tester.tap(button('AC', 'Turn on'));
    await tester.pump();
    expect(fake.calls, ['climate.set_hvac_mode {"entity_id":"climate.ac","hvac_mode":"cool"}']);
    expect(inCard('AC', find.text('Cool - 24.5 °C')), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('two modes: a button for each, and a tap does not guess', (tester) async {
    final card = {
      'type': 'custom:layout-card',
      'cards': [
        {
          'type': 'custom:mushroom-climate-card',
          'entity': 'climate.ac',
          'name': 'KONDICIONIERIUS',
          'hvac_modes': ['heat', 'cool'],
          'show_temperature_control': true,
        },
      ],
    };
    final fake = await mount(tester, card: card);
    // a tap while it is off asks which one instead of starting to heat
    await tester.tap(find.text('KONDICIONIERIUS'));
    await tester.pumpAndSettle();
    expect(fake.calls, isEmpty);
    expect(find.byType(ControlSheet), findsOneWidget);
    await tester.tapAt(const Offset(430, 50));
    await tester.pumpAndSettle();
    await tester.tap(button('KONDICIONIERIUS', 'Cool'));
    await tester.pumpAndSettle();
    await tester.tap(button('KONDICIONIERIUS', 'Heat'));
    await tester.pumpAndSettle();
    await tester.tap(button('KONDICIONIERIUS', 'Heat'));
    await tester.pumpAndSettle();
    await tester.tap(button('KONDICIONIERIUS', 'Cool'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('KONDICIONIERIUS'));
    await tester.pumpAndSettle();
    expect([for (final c in fake.calls) RegExp('"hvac_mode":"(.*?)"').firstMatch(c)?[1]], [
      'cool', 'heat', 'off', 'cool', 'off',
    ]);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a mode the device never took goes back', (tester) async {
    final fake = await mount(tester);
    fake.states.remove('climate.ac');
    await tester.tap(find.text('AC'));
    await tester.pump();
    expect(inCard('AC', find.text('Cool - 24.5 °C')), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(inCard('AC', find.text('Off - 24.5 °C')), findsOneWidget);
  });

  testWidgets('taps on plus are one command', (tester) async {
    final fake = await mount(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(button('AC', 'increase'));
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(inCard('AC', find.text('24.5')), findsOneWidget);
    expect(fake.calls, isEmpty);
    await tester.pump(const Duration(milliseconds: 700));
    expect(fake.calls, ['climate.set_temperature {"entity_id":"climate.ac","temperature":24.5}']);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('blinds: down, stop, up, then the two sliders', (tester) async {
    final fake = await mount(tester);
    for (final b in ['Close', 'Stop', 'Open']) {
      await tester.tap(button('Blinds', b));
      await tester.pump();
    }
    expect([for (final c in fake.calls) c.split(' ').first], [
      'cover.close_cover',
      'cover.stop_cover',
      'cover.open_cover',
    ]);
    fake.calls.clear();
    await tester.tap(button('Blinds', 'Position'));
    await tester.pumpAndSettle();
    final r = tester.getRect(inCard('Blinds', find.byType(MushroomSlider)));
    await tester.tapAt(Offset(r.left + r.width * .25, r.center.dy));
    await tester.pump();
    expect(fake.calls.single, 'cover.set_cover_position {"entity_id":"cover.blinds","position":25}');
    fake.calls.clear();
    await tester.tap(button('Blinds', 'Tilt'));
    await tester.pumpAndSettle();
    expect(inCard('Blinds', find.text('Tilt - 100%')), findsOneWidget);
    await tester.tapAt(r.center);
    await tester.pump();
    expect(fake.calls.single, 'cover.set_cover_tilt_position {"entity_id":"cover.blinds","tilt_position":50}');
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('the gap between two buttons does nothing', (tester) async {
    final fake = await mount(tester);
    final a = tester.getRect(button('Blinds', 'Close'));
    final b = tester.getRect(button('Blinds', 'Stop'));
    await tester.tapAt(Offset((a.right + b.left) / 2, a.center.dy));
    await tester.pumpAndSettle();
    expect(fake.calls, isEmpty);
    expect(find.byType(ControlSheet), findsNothing);
  });

  testWidgets('a tap on the blinds opens their page, tilt included', (tester) async {
    final fake = await mount(tester);
    await tester.tap(find.text('Blinds'));
    await tester.pumpAndSettle();
    expect(find.byType(ControlSheet), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    await tester.tap(find.text('Tilt'));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    expect(fake.calls, isEmpty);
  });

  testWidgets('the page of the air conditioner: modes and fan', (tester) async {
    final fake = await mount(tester);
    await tester.longPress(find.text('AC'));
    await tester.pumpAndSettle();
    expect(find.text('23.0°'), findsOneWidget);
    await tester.tap(find.text('Fan: Auto'));
    await tester.pumpAndSettle();
    expect(find.text('Fan: Low'), findsOneWidget);
    await tester.tap(find.text('Cool'));
    await tester.pump();
    expect([for (final c in fake.calls) c.split(' ').first], [
      'climate.set_fan_mode',
      'climate.set_hvac_mode',
    ]);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('in a plain list a card is as tall as it needs', (tester) async {
    await mount(
      tester,
      card: {
        'type': 'vertical-stack',
        'cards': [light('one', ''), light('two', '')],
      },
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(cardOf('one')).height, greaterThan(tester.getSize(cardOf('two')).height));
  });

  group('grid', () {
    CardGrid grid(String cols, String rows, String areas, List<String?> cards) =>
        CardGrid.parse({
          'grid-template-columns': cols,
          'grid-template-rows': rows,
          'grid-template-areas': areas,
        }, cards);

    test('page-wide rows give the height they do not need to the others', () {
      final g = grid('1fr 1fr', '160px 160px 130px 120px', '"a b"\n"c d"\n"e e"\n"f f"', ['a', 'b', 'c', 'd', 'e', 'f']);
      final f = g.fit(456, 10);
      expect(f.total, 456);
      expect(f.heights[2], 84);
      expect(f.heights[0], f.heights[1]);
      expect(f.heights[0], greaterThan(128));
      expect(g.rect(3, 456, f.heights, 10).left, 233);
    });

    test('too much for the screen: every row usable, and it scrolls', () {
      final g = grid('1fr 1fr', '', '"a b"\n"c d"\n"e f"\n"g h"\n"i j"', ['a', 'c', 'e', 'g', 'i']);
      final f = g.fit(456, 10);
      expect(f.heights.toSet(), {CardGrid.narrowMin});
      expect(f.total, greaterThan(456));
    });

    test('a card without an area follows below', () {
      final g = grid('1fr 1fr', '100px', '"a a"', ['a', null, null]);
      expect(g.cells[1], (x: 0, y: 1, w: 1, h: 1));
      expect(g.cells[2], (x: 1, y: 1, w: 1, h: 1));
      expect(g.fit(400, 10).total, moreOrLessEquals(400));
    });

    test('one column, no template at all', () {
      final g = CardGrid.parse(const {}, [null, null]);
      expect(g.fit(300, 10).total, moreOrLessEquals(300));
    });
  });

  group('one view of a dashboard', () {
    final house = {
      'views': [
        {'path': 'kitchen', 'cards': [light('one', '')]},
        {'path': 'office', 'cards': [room]},
      ],
    };
    test('only the room that is named', () {
      final pages = pagesFromLovelace(onlyView(house, 'office'));
      expect(pages.single.cards.single['type'], 'custom:layout-card');
    });
    test('all of it without a name, or with one that is gone', () {
      expect(onlyView(house, ''), same(house));
      expect(onlyView(house, 'garage'), same(house));
    });
    test('from the address', () {
      String view(String d) => Settings(url: 'x', token: 't', dashboard: d).dashboardView;
      expect(view('lovelace/office'), 'office');
      expect(view('http://ha:8123/lovelace/office?edit=1'), 'office');
      expect(view('/house/0'), '');
      expect(view('house'), '');
    });
  });
}
