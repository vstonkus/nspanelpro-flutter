import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/ui/mushroom.dart';
import 'package:nspanel_app/ui/sheet.dart';

import 'connection_test.dart' show st;
import 'mushroom_test.dart' show mount;

void main() {
  final stove = st('climate.stove', 'off', {
    'friendly_name': 'Stove',
    'hvac_modes': ['heat', 'off'],
    'current_temperature': 24.0,
    'temperature': 90.0,
  });

  testWidgets('a climate card without hvac_modes has no power button', (tester) async {
    final fake = await mount(
      tester,
      change: {'climate.stove': stove},
      card: {
        'type': 'custom:mushroom-climate-card',
        'entity': 'climate.stove',
        'layout': 'vertical',
        'tap_action': {'action': 'more-info'},
        'hold_action': {'action': 'none'},
      },
    );
    expect(find.byType(MushroomButton), findsNothing);
    await tester.longPress(find.text('Stove'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ControlSheet), findsNothing);
    await tester.tap(find.text('Stove'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ControlSheet), findsOneWidget);
    expect(fake.calls, isEmpty, reason: 'looking at a stove does not light it');
  });

  testWidgets('layout: vertical puts the icon above a centred name', (tester) async {
    await mount(
      tester,
      card: {
        'type': 'grid',
        'columns': 3,
        'square': false,
        'cards': [
          for (final e in ['one', 'two', 'three'])
            {
              'type': 'custom:mushroom-light-card',
              'entity': 'light.$e',
              'name': e,
              'layout': 'vertical',
            },
        ],
      },
    );
    final card = tester.getRect(find.byType(MushroomCard).at(1));
    final icon = tester.getCenter(find.byType(Icon).at(1));
    final name = tester.getCenter(find.text('two'));
    expect(icon.dx, closeTo(card.center.dx, 1));
    expect(name.dx, closeTo(card.center.dx, 1));
    expect(name.dy, greaterThan(icon.dy + 20));
  });

  testWidgets('entity card: toggles at once, shows a reading, and only does what it was told', (
    tester,
  ) async {
    final fake = await mount(
      tester,
      change: {
        'input_boolean.tub': st('input_boolean.tub', 'off', {}),
        'sensor.water': st('sensor.water', '39.1000022888184', {
          'unit_of_measurement': '°C',
        }),
      },
      card: {
        'type': 'vertical-stack',
        'cards': [
          {
            'type': 'custom:mushroom-entity-card',
            'entity': 'input_boolean.tub',
            'name': 'Tub',
            'icon_color': 'red',
            'tap_action': {'action': 'toggle'},
          },
          {'type': 'custom:mushroom-entity-card', 'entity': 'sensor.water', 'name': 'Water'},
        ],
      },
    );
    expect(find.text('39.1 °C'), findsOneWidget);
    await tester.tap(find.text('Water'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ControlSheet), findsNothing);
    expect(fake.calls, isEmpty);

    expect(find.text('Off'), findsOneWidget);
    await tester.tap(find.text('Tub'), warnIfMissed: false);
    await tester.pump();
    expect(find.text('On'), findsOneWidget, reason: 'before HA answered');
    expect(tester.widget<Icon>(find.byType(Icon).first).color, const Color(0xFFF44336));
    expect(fake.calls, ['homeassistant.toggle {"entity_id":"input_boolean.tub"}']);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('chips: readings and a conditional one; browser chips are left out', (tester) async {
    final fake = await mount(
      tester,
      change: {
        'sensor.humidity': st('sensor.humidity', '61.25', {'unit_of_measurement': '%'}),
      },
      card: {
        'type': 'custom:mushroom-chips-card',
        'chips': [
          {'type': 'entity', 'entity': 'sensor.humidity'},
          {'type': 'menu'},
          {'type': 'light', 'entity': 'light.two', 'content_info': 'name', 'name': 'Two'},
          {
            'type': 'conditional',
            'conditions': [
              {'entity': 'light.one', 'state': 'off'},
            ],
            'chip': {'type': 'entity', 'entity': 'light.one', 'content_info': 'name', 'name': 'One'},
          },
        ],
      },
    );
    expect(find.text('61.3%'), findsOneWidget);
    expect(find.text('One'), findsNothing);
    expect(find.byType(Icon), findsNWidgets(2));
    await tester.tap(find.text('Two'));
    await tester.pump();
    expect(fake.calls.single, contains('light.two'));
    await tester.pump(const Duration(seconds: 4));
  });
}
