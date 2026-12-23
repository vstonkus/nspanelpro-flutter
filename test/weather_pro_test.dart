import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/cards/env.dart';
import 'package:nspanel_app/cards/registry.dart';
import 'package:nspanel_app/cards/weather_card.dart';
import 'package:nspanel_app/cards/weather_pro_card.dart';
import 'package:nspanel_app/config/settings.dart';
import 'package:nspanel_app/ha/connection.dart';
import 'package:nspanel_app/ha/states.dart';

import 'connection_test.dart' show FakeHa, st;

void main() {
  testWidgets('style: pro draws the pro page, in English, with no artwork by default', (t) async {
    // today at noon: a day that is over is not shown
    final now = DateTime.now();
    final noon = DateTime(now.year, now.month, now.day, 12);
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final fake = FakeHa({
      'weather.home': st('weather.home', 'rainy', {
        'friendly_name': 'Home', 'temperature': 11.6, 'temperature_unit': '°C',
        'humidity': 80, 'wind_speed': 12, 'wind_speed_unit': 'km/h',
        'forecast': [
          {'datetime': noon.toUtc().toIso8601String(), 'condition': 'rainy', 'temperature': 12, 'templow': 9},
        ],
      }),
    });
    final states = HaStates();
    final conn = HaConnection(transportFactory: () async => fake, token: 'good', states: states);
    final ready = Completer<void>();
    conn.onReady = ready.complete;
    await conn.start();
    await ready.future.timeout(const Duration(seconds: 2));
    final env = PanelEnv(states: states, conn: conn, settings: Settings(url: 'http://x', token: 't'));

    await t.pumpWidget(MaterialApp(home: Scaffold(body: buildCard({
      'type': 'custom:nspanel-weather-card', 'entity': 'weather.home', 'style': 'pro', 'height': 480,
    }, env))));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byType(WeatherProCard), findsOneWidget);
    expect(find.text('Rainy'), findsOneWidget);
    expect(find.text('${days[noon.weekday - 1]} ${noon.day}'), findsOneWidget);
    expect(find.byType(Image), findsNothing, reason: 'no background_url, no picture to fetch');

    // without the key it is the ordinary card, exactly as before
    await t.pumpWidget(MaterialApp(home: Scaffold(body: buildCard({
      'type': 'custom:nspanel-weather-card', 'entity': 'weather.home', 'height': 300,
    }, env))));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byType(WeatherCard), findsOneWidget);
    expect(find.byType(WeatherProCard), findsNothing);
    await t.pumpWidget(const SizedBox());
    unawaited(conn.dispose());
  });

  testWidgets('pro on its own fills a tall page, with a clock, a night sky and eight days', (t) async {
    t.view.physicalSize = const Size(500, 889);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final now = DateTime.now();
    final fake = FakeHa({
      'sun.sun': st('sun.sun', 'below_horizon', {}),
      'weather.home': st('weather.home', 'partlycloudy', {
        'temperature': -11, 'temperature_unit': '°C', 'humidity': 80, 'wind_speed': 12,
        'forecast': [
          for (var d = 0; d < 10; d++)
            {
              'datetime': DateTime(now.year, now.month, now.day + d, 12).toUtc().toIso8601String(),
              'condition': 'snowy', 'temperature': -12, 'templow': -21,
            },
        ],
      }),
    });
    final states = HaStates();
    final conn = HaConnection(transportFactory: () async => fake, token: 'good', states: states);
    final ready = Completer<void>();
    conn.onReady = ready.complete;
    await conn.start();
    await ready.future.timeout(const Duration(seconds: 2));
    final env = PanelEnv(states: states, conn: conn, settings: Settings(url: 'http://x', token: 't'));
    final card = {
      'type': 'custom:nspanel-weather-card', 'entity': 'weather.home', 'style': 'pro',
      'clock': true, 'forecast_count': 12,
    };
    expect(fillsPage(card), isTrue);
    expect(fillsPage({...card, 'height': 300}), isFalse);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: buildCard(card, env))));
    await t.pump(const Duration(milliseconds: 50));
    expect(t.getSize(find.byType(WeatherProCard)).height, 889);
    expect(find.text('Night'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^\d\d:\d\d$')), findsOneWidget);
    expect(find.textContaining('-21', findRichText: true), findsNWidgets(8));
    await t.pumpWidget(const SizedBox());
    unawaited(conn.dispose());
  });
}
