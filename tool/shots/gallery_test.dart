// Draws every component the app supports into docs/screenshots, at the panel's
// size, with the real fonts and an invented house. Not part of `flutter test`
// (it lives outside test/):
//
//   flutter test tool/shots/gallery_test.dart
//
// The repo is public: only made-up names, readings and pictures in here, never
// a screenshot or a state of somebody's home. A new component gets an entry
// here and a row in docs/screenshots/README.md; the last test holds the two
// equal.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/cards/camera_card.dart';
import 'package:nspanel_app/cards/env.dart';
import 'package:nspanel_app/cards/registry.dart';
import 'package:nspanel_app/cards/vacuum_page.dart' show vacuumPicture;
import 'package:nspanel_app/config/screensaver.dart';
import 'package:nspanel_app/config/settings.dart';
import 'package:nspanel_app/ha/connection.dart';
import 'package:nspanel_app/ha/states.dart';
import 'package:nspanel_app/l10n/strings.dart';
import 'package:nspanel_app/ui/doorbell_view.dart';
import 'package:nspanel_app/ui/saver_scene.dart';
import 'package:nspanel_app/ui/saver_weather.dart';
import 'package:nspanel_app/ui/saver_week.dart';
import 'package:nspanel_app/ui/screensaver.dart';
import 'package:nspanel_app/ui/theme.dart';
import 'package:nspanel_app/util/door_link.dart';
import 'package:nspanel_app/util/doorbell.dart';

import '../../test/connection_test.dart' show FakeHa, st;

const _out = String.fromEnvironment('SHOTS', defaultValue: 'docs/screenshots');
const _square = Size(480, 480), _tall = Size(480, 854);

typedef Card = Map<String, dynamic>;

Future<void> _fonts() async {
  var d = File(Platform.resolvedExecutable).parent;
  const fonts = 'bin/cache/artifacts/material_fonts';
  while (!Directory('${d.path}/$fonts').existsSync()) {
    d = d.parent;
  }
  final roboto = FontLoader('Roboto');
  for (final w in ['Light', 'Regular', 'Medium', 'Bold']) {
    final b = File('${d.path}/$fonts/Roboto-$w.ttf').readAsBytesSync();
    roboto.addFont(Future.value(ByteData.sublistView(b)));
  }
  await roboto.load();
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final f in manifest) {
    final loader = FontLoader(f['family'] as String);
    for (final a in f['fonts'] as List) {
      loader.addFont(rootBundle.load(a['asset'] as String));
    }
    await loader.load();
  }
}

/// The map of a flat nobody lives in.
Future<Uint8List> _floor() async {
  final r = ui.PictureRecorder();
  final c = Canvas(r);
  void room(double l, double t, double w, double h, int color) =>
      c.drawRRect(
        RRect.fromLTRBR(l, t, l + w, t + h, const Radius.circular(6)),
        Paint()..color = Color(color),
      );
  room(20, 20, 250, 190, 0xFFE8B27A);
  room(280, 20, 180, 120, 0xFF7FB2E5);
  room(280, 150, 80, 230, 0xFF9AA7B8);
  room(20, 220, 250, 160, 0xFFB58AD6);
  room(370, 150, 90, 100, 0xFFE58F86);
  room(370, 260, 90, 120, 0xFF86C9A4);
  c.drawCircle(const Offset(320, 340), 11, Paint()..color = Colors.white);
  c.drawCircle(const Offset(320, 340), 6, Paint()..color = Colors.black87);
  final img = await r.endRecording().toImage(480, 400);
  final b = await img.toByteData(format: ui.ImageByteFormat.png);
  return b!.buffer.asUint8List();
}

/// A front door at dusk, drawn: no camera of anybody's.
Future<Uint8List> _porch() async {
  final r = ui.PictureRecorder();
  final c = Canvas(r);
  void box(
    double l,
    double t,
    double w,
    double h,
    Color color, [
    double r = 0,
  ]) => c.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(r)),
    Paint()..color = color,
  );
  c.drawRect(
    const Rect.fromLTWH(0, 0, 960, 720),
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 460), const [
        Color(0xFF26345C),
        Color(0xFFE09A6B),
      ]),
  );
  c.drawCircle(
    const Offset(730, 330),
    46,
    Paint()..color = const Color(0xFFFFD9A0),
  );
  box(0, 430, 960, 290, const Color(0xFF3C4A3A));
  c.drawPath(
    Path()
      ..moveTo(400, 430)
      ..lineTo(560, 430)
      ..lineTo(820, 720)
      ..lineTo(140, 720)
      ..close(),
    Paint()..color = const Color(0xFF8B8478),
  );
  for (final (x, h) in [
    (40.0, 190.0),
    (150.0, 150.0),
    (640.0, 130.0),
    (860.0, 200.0),
  ]) {
    c.drawPath(
      Path()
        ..moveTo(x, 440)
        ..lineTo(x + 50, 440 - h)
        ..lineTo(x + 100, 440)
        ..close(),
      Paint()..color = const Color(0xFF22352B),
    );
  }
  // the visitor, with a parcel
  c.drawCircle(
    const Offset(480, 300),
    46,
    Paint()..color = const Color(0xFFE2B08C),
  );
  box(434, 250, 92, 36, const Color(0xFF2F6FB0), 16);
  box(400, 352, 160, 220, const Color(0xFF2F6FB0), 44);
  box(420, 440, 120, 90, const Color(0xFFC79A5E), 6);
  box(472, 440, 14, 90, const Color(0xFFE8D3AE));
  final img = await r.endRecording().toImage(960, 720);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

class _NoLink implements DoorLink {
  @override
  final state = ValueNotifier(LinkState.ended);
  @override
  Widget? get picture => null;
  @override
  Future<void> talk() async {}
  @override
  Future<void> quiet() async {}
  @override
  Future<void> close() async {}
}

const _white = {
  'supported_color_modes': ['brightness'],
};

Map<String, Map<String, dynamic>> _house() {
  final now = DateTime.now();
  final states = [
    st('light.dining', 'on', {
      'brightness': 168,
      'supported_color_modes': ['color_temp'],
      'color_mode': 'color_temp',
      'color_temp_kelvin': 3450,
      'min_color_temp_kelvin': 2400,
      'max_color_temp_kelvin': 5500,
      'rgb_color': [255, 196, 137],
    }),
    st('light.sofa', 'on', {..._white, 'brightness': 128}),
    st('light.tv', 'off', _white),
    st('light.ceiling', 'off', _white),
    st('light.island', 'on', {..._white, 'brightness': 255}),
    st('light.counter', 'off', _white),
    st('light.floor', 'on', {..._white, 'brightness': 90}),
    st('light.hall', 'off', _white),
    st('light.fireplace', 'on', {
      'brightness': 200,
      'supported_color_modes': ['hs'],
      'supported_features': 4,
      'effect_list': [for (final (n, _) in _colours) n, 'Fade'],
      'effect': 'Orange',
    }),
    st('climate.living', 'heat', {
      'temperature': 21.5,
      'current_temperature': 20.8,
      'min_temp': 16,
      'max_temp': 30,
      'target_temp_step': .5,
      'hvac_action': 'heating',
      'hvac_modes': ['off', 'auto', 'cool', 'heat', 'dry', 'fan_only'],
      'preset_modes': ['none', 'eco', 'boost', 'sleep'],
      'preset_mode': 'eco',
      'fan_modes': ['auto', 'low', 'high'],
      'fan_mode': 'auto',
    }),
    st('climate.air', 'heat_cool', {
      'temperature': 21.5,
      'min_temp': 10,
      'max_temp': 30,
      'hvac_modes': ['off', 'heat_cool'],
      'preset_modes': ['away', 'normal', 'intensive', 'boost', 'kitchen'],
      'preset_mode': 'normal',
    }),
    st('cover.supply', 'open', {
      'current_position': 25,
      'supported_features': 15,
    }),
    st('cover.extract', 'opening', {
      'current_position': 60,
      'supported_features': 15,
    }),
    st('cover.blinds', 'open', {
      'current_position': 60,
      'current_tilt_position': 100,
      'supported_features': 191,
    }),
    st('media_player.kitchen', 'playing', {
      'media_title': 'Morning Coffee',
      'media_artist': 'The Example Band',
      'volume_level': .48,
      'supported_features': 152463,
    }),
    st('camera.door', 'idle', {}),
    st('binary_sensor.bell', 'on', {}),
    st('switch.coffee', 'on', {}),
    st('cover.garage', 'opening', {
      'current_position': 45,
      'supported_features': 15,
    }),
    st('cover.garage_shut', 'closed', {
      'current_position': 0,
      'supported_features': 15,
    }),
    st('sensor.gate', 'ajar', {}),
    st('sensor.gate_shut', 'closed', {}),
    st('sensor.car_battery', '72', {'unit_of_measurement': '%'}),
    st('binary_sensor.car_plugged', 'on', {}),
    st('script.gate', 'off', {}),
    st('script.gate_walk', 'off', {}),
    st('script.leaving', 'off', {}),
    st('script.drive_out', 'off', {}),
    for (final (id, b) in [
      ('bath', 178),
      ('bath_strip', 77),
      ('bath_off', null),
      ('bath_strip_off', null),
    ])
      st('light.$id', b == null ? 'off' : 'on', {
        'brightness': ?b,
        'supported_color_modes': ['brightness'],
      }),
    st('select.air', 'normal', {}),
    st('select.air_high', 'intensive', {}),
    st('timer.air', 'active', {
      'finishes_at': DateTime.now()
          .add(const Duration(minutes: 23, seconds: 40))
          .toIso8601String(),
    }),
    st('switch.towels', 'on', {}),
    for (final (id, state) in [
      ('robot', 'docked'),
      ('robot_busy', 'cleaning'),
    ])
      st('vacuum.$id', state, {
        'fan_speed': 'balanced',
        'fan_speed_list': ['quiet', 'balanced', 'turbo', 'max'],
      }),
    st('sensor.robot_status', 'charging', {}),
    st('sensor.robot_battery', '72', {}),
    st('select.robot_mode', 'vac_and_mop', {}),
    st('image.robot_map', '2026-01-01T10:00:00', {'entity_picture': '/map'}),
    st('sensor.robot_sensors', '-3', {}),
    st('sensor.robot_filter', '96', {}),
    st('sensor.robot_brush', '41', {}),
    st('button.robot_sensors', 'unknown', {}),
    st('automation.motion', 'on', {}),
    st('automation.motion_off', 'off', {}),
    st('button.garage_half', 'unknown', {}),
    st('button.garage_vent', 'unknown', {}),
    st('light.garage', 'off', {
      'supported_color_modes': ['onoff'],
    }),
    st('light.porch', 'on', {
      'brightness': 153,
      'supported_color_modes': ['brightness'],
    }),
    st('light.hall', 'off', {
      'supported_color_modes': ['brightness'],
    }),
    st('light.steps', 'on', {
      'brightness': 77,
      'supported_color_modes': ['brightness'],
    }),
    st('light.yard', 'on', {
      'brightness': 255,
      'supported_color_modes': ['brightness'],
    }),
    st('input_boolean.open_house', 'on', {}),
    st('input_boolean.open_house_off', 'off', {}),
    for (final id in ['kitchen', 'office', 'bedroom', 'terrace', 'kid_1'])
      st('binary_sensor.shut_$id', 'off', {}),
    st('switch.pump', 'off', {}),
    st('fan.bath', 'off', {}),
    for (final id in ['morning', 'movie', 'dinner', 'night'])
      st('script.$id', 'off', {}),
    st('alarm_control_panel.home', 'disarmed', {'code_arm_required': false}),
    st('sensor.outside', '4.6', {
      'unit_of_measurement': '°C',
      'device_class': 'temperature',
    }),
    st('sensor.room', '22.4', {
      'unit_of_measurement': '°C',
      'device_class': 'temperature',
    }),
    st('sensor.humidity', '47', {
      'unit_of_measurement': '%',
      'device_class': 'humidity',
    }),
    st('sensor.extract', '22.9', {
      'unit_of_measurement': '°C',
      'device_class': 'temperature',
    }),
    st('sensor.filter', '45', {'unit_of_measurement': '%'}),
    st('sensor.power', '1.84', {
      'unit_of_measurement': 'kW',
      'device_class': 'power',
    }),
    st('binary_sensor.window', 'on', {'device_class': 'window'}),
    st('binary_sensor.leak', 'on', {'device_class': 'moisture'}),
    st('calendar.waste', 'off', {}),
    st('calendar.family', 'off', {}),
    st('sun.sun', 'above_horizon', {}),
    st('weather.home', 'partlycloudy', {
      'temperature': 4.6,
      'temperature_unit': '°C',
      'humidity': 78,
      'wind_speed': 14,
      'wind_speed_unit': 'km/h',
      'supported_features': 1,
      'forecast': _forecast(now),
    }),
  ];
  return {for (final s in states) s['entity_id'] as String: s};
}

List<Map<String, dynamic>> _forecast(DateTime now) => [
  for (final (i, (sky, high, low, rain)) in const [
    ('partlycloudy', 5, -1, 10),
    ('cloudy', 4, 0, 30),
    ('rainy', 6, 2, 80),
    ('sunny', 7, -2, 0),
    ('snowy', 0, -5, 60),
    ('snowy-rainy', 1, -3, 70),
    ('cloudy', 3, -1, 20),
    ('sunny', 5, -4, 0),
  ].indexed)
    {
      'datetime': DateTime(
        now.year,
        now.month,
        now.day + i,
        12,
      ).toUtc().toIso8601String(),
      'condition': sky,
      'temperature': high,
      'templow': low,
      'precipitation_probability': rain,
      'precipitation': rain / 40,
    },
];

const _colours = [
  ('Red', '#F0423C'),
  ('Orange', '#FF8A2A'),
  ('Yellow', '#FFD23C'),
  ('Green', '#3FC65A'),
  ('Cyan', '#38D3E0'),
  ('Blue', '#3D74F5'),
  ('Purple', '#9A55F0'),
  ('Pink', '#FF7EB6'),
  ('White', '#F4F1EA'),
];

Card _c(String type, Card more) => {
  'type': 'custom:nspanel-$type-card',
  ...more,
};
Card _m(String type, Card more) => {
  'type': 'custom:mushroom-$type-card',
  ...more,
};
Card _stack(List<Card> cards) => {'type': 'vertical-stack', 'cards': cards};
Card _l(String id, String name, String icon) => {
  'entity': 'light.$id',
  'name': name,
  'icon': 'mdi:$icon',
};

Card _bath({required bool busy}) => _c('bath', {
  'temperature': 'sensor.room',
  'lights': [
    {
      ..._l(busy ? 'bath' : 'bath_off', 'Ceiling', 'ceiling-light'),
      'follow_color': false,
    },
    {
      ..._l(busy ? 'bath_strip' : 'bath_strip_off', 'Glow', 'led-strip-variant'),
      'follow_color': false,
    },
  ],
  'auto': {
    'entity': 'automation.motion${busy ? '_off' : ''}',
    'name': 'Automatic light',
  },
  'air': {
    'entity': 'select.air${busy ? '_high' : ''}',
    'timer': 'timer.air',
    'start': 'script.air',
    'name': 'Ventilation',
  },
  'towels': {
    'name': 'Towel rail',
    if (busy) 'entity': 'switch.towels',
  },
  'vacuum': {
    'entity': 'vacuum.robot${busy ? '_busy' : ''}',
    'name': 'Vacuum',
    'status': 'sensor.robot_status',
    'battery': 'sensor.robot_battery',
    'mode': 'select.robot_mode',
    'map': 'image.robot_map',
    'care': [
      for (final (id, name, text) in [
        ('sensors', 'Clean the sensors', 'Wipe them with a dry cloth.'),
        ('filter', 'Air filter', ''),
        ('brush', 'Side brush', ''),
      ])
        {
          'entity': 'sensor.robot_$id',
          'name': name,
          'text': text,
          if (id == 'sensors') 'done': 'button.robot_sensors',
        },
    ],
  },
});

// the garage's own panel: large buttons for driving out, a light with a sensor
Card _driveOut({required bool auto}) => {
  ..._entrance(shut: true),
  'big': true,
  'both': {'entity': 'script.drive_out', 'name': 'Open both'},
  'light_mode': {
    'entity': 'light.porch',
    'automation': 'automation.motion${auto ? '' : '_off'}',
  },
};

Card _entrance({required bool shut}) => _c('entrance', {
  'battery': 'sensor.car_battery',
  'garage': {
    'entity': shut ? 'cover.garage_shut' : 'cover.garage',
    'name': 'Garage',
    'car': 'binary_sensor.car_plugged',
    'buttons': [
      {
        'entity': 'button.garage_half',
        'name': 'Half',
        'icon': 'mdi:arrow-collapse-vertical',
      },
      {
        'entity': 'button.garage_vent',
        'name': 'Vent',
        'icon': 'mdi:weather-windy',
      },
      _l('garage', 'Light', 'ceiling-light'),
    ],
  },
  'gate': {
    'entity': shut ? 'sensor.gate_shut' : 'sensor.gate',
    'name': 'Gate',
    'buttons': [
      {'entity': 'script.gate', 'name': 'Gate'},
      {'entity': 'script.gate_walk', 'name': 'Walk', 'icon': 'mdi:walk'},
    ],
  },
  'lights': [
    _l('porch', 'Porch', 'coat-rack'),
    _l('hall', 'Hall', 'ceiling-light'),
    _l('steps', 'Steps', 'led-strip-variant'),
    _l('yard', 'Yard', 'outdoor-lamp'),
  ],
  'mode': {
    'entity': 'input_boolean.open_house${shut ? '_off' : ''}',
    'name': 'Open house',
  },
  'leave': {'entity': 'script.leaving', 'name': 'Leaving'},
  'openings': [
    for (final (id, name) in [
      (shut ? 'shut_kitchen' : 'window', 'Kitchen window'),
      ('shut_kitchen', 'Kitchen'),
      ('shut_office', 'Office'),
      ('shut_bedroom', 'Bedroom'),
      ('shut_terrace', 'Terrace'),
      ('shut_kid_1', 'Kids'),
    ])
      {
        'entity': 'binary_sensor.$id',
        'name': name,
        if (name.endsWith('window')) 'kind': 'window',
      },
  ],
});

final _room = _c('room', {
  'temperature': 'sensor.room',
  'humidity': 'sensor.humidity',
  'weather': 'weather.home',
  'rows': [
    {
      'lights': [
        _l('tv', 'TV', 'television'),
        _l('sofa', 'Sofa', 'sofa'),
        _l('ceiling', 'Ceiling', 'ceiling-light'),
      ],
    },
    {
      'dim': false,
      'lights': [
        _l('dining', 'Dining table', 'table-furniture'),
        _l('island', 'Island', 'countertop'),
        _l('counter', 'Counter', 'countertop-outline'),
      ],
    },
    {
      'lights': [
        _l('floor', 'Floor lamp', 'floor-lamp'),
        {
          ..._l('fireplace', 'Fireplace', 'fireplace'),
          'presets': [
            for (final (n, c) in _colours) {'name': n, 'effect': n, 'color': c},
            {'name': 'Changing', 'effect': 'Fade', 'icon': 'mdi:palette'},
          ],
        },
        _l('hall', 'Hall', 'led-strip-variant'),
      ],
    },
  ],
  'climate': [
    {
      'entity': 'climate.living',
      'name': 'AC',
      'icon': 'mdi:air-conditioner',
      'humidity': 'sensor.humidity',
      'hvac_modes': ['auto', 'cool', 'heat', 'dry', 'fan_only'],
    },
    {
      'entity': 'climate.air',
      'name': 'Ventilation',
      'icon': 'mdi:hvac',
      'page': 'ventilation',
      'info': [
        {'entity': 'sensor.outside', 'name': 'Outside'},
        {'entity': 'sensor.extract', 'name': 'From rooms'},
        {'entity': 'sensor.filter', 'name': 'Filter'},
      ],
      'covers': [
        {'entity': 'cover.supply', 'name': 'Supply'},
        {'entity': 'cover.extract', 'name': 'Extract'},
      ],
    },
  ],
});

/// The lamps large, the names low, the climate a narrow row.
final _office = _c('room', {
  ..._room,
  'rows': [
    {
      'show_icon': false,
      'name_at': 'bottom',
      'lights': [
        _l('sofa', 'Left', 'track-light'),
        _l('counter', 'Right', 'track-light'),
      ],
    },
  ],
  'climate_height': 56,
});

final _withHeader = {
  'type': 'vertical-stack',
  'cards': [
    _c('header', {
      'temperature': 'sensor.room',
      'humidity': 'sensor.humidity',
      'weather': 'weather.home',
    }),
    for (final (id, name) in [('sofa', 'Sofa'), ('dining', 'Dining table')])
      _c('light', {
        'entity': 'light.$id',
        'name': name,
        'height': 197,
        'show_presets': false,
      }),
  ],
};

final Card _manyRooms = {
  ..._bath(busy: false),
  'vacuum': {
    ..._bath(busy: false)['vacuum'] as Map,
    'rooms': [
      for (final (i, name) in const [
        'Living',
        'Kitchen',
        'Hall',
        'Bedroom',
        'Bath',
        'Office',
        'Nursery',
        'Laundry',
        'Pantry',
        'Stairs',
      ].indexed)
        {'id': i + 1, 'name': name},
    ],
  },
};

Card _sensor(String id, String name) =>
    _c('sensor', {'entity': 'sensor.$id', 'name': name, 'height': 200});

/// What is drawn: a card, how to get to the page it opens, and the screen.
typedef _Shot = ({Card card, List<String> tap, String? hold, Size size});
_Shot _s(
  Card card, {
  List<String> tap = const [],
  String? hold,
  Size size = _square,
}) => (card: card, tap: tap, hold: hold, size: size);

final _shots = <String, _Shot>{
  'room': _s(_room),
  'room-tall': _s(_room, size: _tall),
  'room-two-lights': _s(_office),
  'forecast': _s(_room, tap: ['5°']),
  'header': _s(_withHeader),
  'light-temperature': _s(_room, hold: 'Dining table'),
  'light-colours': _s(_room, hold: 'Fireplace'),
  'air-conditioner': _s(_room, tap: ['AC']),
  'ventilation': _s(_room, tap: ['Ventilation']),
  'dampers': _s(_room, tap: ['Ventilation', 'Dampers']),
  'entrance': _s(_entrance(shut: false)),
  'entrance-closed': _s(_entrance(shut: true)),
  'entrance-tall': _s(_entrance(shut: false), size: _tall),
  'drive-out': _s(_driveOut(auto: true)),
  'drive-out-by-hand': _s(_driveOut(auto: false)),
  'entrance-small': _s({..._entrance(shut: false), 'picture': 'small'}),
  'entrance-buttons': _s({..._entrance(shut: false), 'picture': 'buttons'}),
  'drive-out-buttons': _s({..._driveOut(auto: true), 'picture': 'buttons'}),
  'garage': _s(_entrance(shut: false), tap: ['Garage Opening 45%']),
  'bath': _s(_bath(busy: false)),
  'bath-in-use': _s(_bath(busy: true)),
  'bath-tall': _s(_bath(busy: true), size: _tall),
  'vacuum': _s(
    _bath(busy: false),
    tap: ['Vacuum', 'Kitchen', 'Hall'],
  ),
  'vacuum-map': _s(
    _bath(busy: false),
    tap: ['Vacuum', '#map', '#zoom-in', '#zoom-in'],
  ),
  'vacuum-rooms': _s(
    _manyRooms,
    tap: ['Vacuum', '#rooms', 'Kitchen', 'Hall', 'Office'],
  ),
  'vacuum-care': _s(_bath(busy: false), tap: ['Vacuum', '#care']),
  'mushroom': _s({
    'type': 'custom:layout-card',
    'layout_type': 'custom:grid-layout',
    'layout': {
      'grid-template-columns': '1fr 1fr',
      'grid-template-rows': '150px 150px 130px',
      'grid-template-areas': '"A B"\n"E E"\n"F F"\n',
    },
    'cards': [
      for (final (id, name, area) in [('sofa', 'Sofa', 'A'), ('tv', 'TV', 'B')])
        _m('light', {
          'entity': 'light.$id',
          'name': name,
          'icon': 'mdi:lightbulb',
          'show_brightness_control': true,
          'view_layout': {'grid-area': area},
        }),
      _m('climate', {
        'entity': 'climate.living',
        'name': 'AC',
        'hvac_modes': ['heat', 'cool'],
        'show_temperature_control': true,
        'view_layout': {'grid-area': 'E'},
      }),
      _m('cover', {
        'entity': 'cover.blinds',
        'name': 'Blinds',
        'show_position_control': true,
        'show_buttons_control': true,
        'view_layout': {'grid-area': 'F'},
      }),
    ],
  }),
  'mushroom-entity-chips': _s(
    _stack([
      _m('chips', {
        'chips': [
          {
            'type': 'weather',
            'entity': 'weather.home',
            'show_temperature': true,
          },
          {
            'type': 'entity',
            'entity': 'sensor.humidity',
            'icon': 'mdi:water-percent',
          },
          {'type': 'light', 'entity': 'light.sofa'},
        ],
      }),
      {
        'type': 'grid',
        'columns': 2,
        'square': false,
        'cards': [
          for (final (id, name, icon, colour) in [
            ('switch.coffee', 'Coffee', 'coffee', 'orange'),
            ('switch.pump', 'Pump', 'pump', 'blue'),
            ('sensor.power', 'Power', 'flash', 'yellow'),
            ('fan.bath', 'Bathroom fan', 'fan', 'cyan'),
          ])
            _m('entity', {
              'entity': id,
              'name': name,
              'icon': 'mdi:$icon',
              'icon_color': colour,
              'layout': 'vertical',
            }),
        ],
      },
    ]),
  ),
  'light': _s(
    _stack([
      _c('light', {
        'entity': 'light.dining',
        'title': 'Dining table',
        'height': 260,
      }),
      _c('light', {
        'entity': 'light.tv',
        'title': 'TV lamp',
        'height': 184,
        'show_presets': false,
      }),
    ]),
  ),
  'climate': _s(
    _c('climate', {
      'entity': 'climate.living',
      'name': 'Living room',
      'height': 380,
    }),
  ),
  'cover': _s(
    _c('cover', {
      'entity': 'cover.blinds',
      'name': 'Living room blinds',
      'height': 300,
    }),
  ),
  'media': _s(
    _c('media', {
      'entity': 'media_player.kitchen',
      'name': 'Kitchen speaker',
      'height': 300,
    }),
  ),
  'switch': _s(
    _c('switch', {
      'height': 300,
      'switches': [
        {'entity': 'switch.coffee', 'name': 'Coffee', 'icon': 'mdi:coffee'},
        {'entity': 'switch.pump', 'name': 'Pump', 'icon': 'mdi:pump'},
        {'entity': 'fan.bath', 'name': 'Bathroom fan', 'icon': 'mdi:fan'},
      ],
    }),
  ),
  'button': _s(
    _c('button', {
      'height': 300,
      'columns': 2,
      'buttons': [
        for (final (id, name, icon, colour) in [
          ('morning', 'Good morning', 'weather-sunset-up', '#ffd166'),
          ('movie', 'Movie', 'movie-open', '#a78bfa'),
          ('dinner', 'Dinner', 'silverware-fork-knife', '#ff8a5b'),
          ('night', 'Good night', 'weather-night', '#60a5fa'),
        ])
          {
            'entity': 'script.$id',
            'name': name,
            'icon': 'mdi:$icon',
            'color': colour,
          },
      ],
    }),
  ),
  'alarm': _s(
    _c('alarm', {
      'entity': 'alarm_control_panel.home',
      'name': 'Home alarm',
      'height': 300,
      'modes': ['home', 'away', 'night'],
    }),
  ),
  'sensors': _s(
    _stack([
      {
        'type': 'horizontal-stack',
        'cards': [_sensor('room', 'Living room'), _sensor('power', 'Power')],
      },
      _c('sensors', {
        'height': 180,
        'entities': [
          for (final (id, name) in [
            ('outside', 'Outside'),
            ('humidity', 'Humidity'),
            ('filter', 'Filter'),
          ])
            {'entity': 'sensor.$id', 'name': name},
        ],
      }),
    ]),
  ),
  'status': _s(
    _c('status', {
      'height': 90,
      'entities': [
        {
          'entity': 'binary_sensor.window',
          'name': 'Bedroom window',
          'color': '#ffd166',
        },
        {
          'entity': 'binary_sensor.leak',
          'name': 'Washing machine',
          'color': '#ff5252',
        },
      ],
    }),
  ),
  'weather': _s(
    _c('weather', {
      'entity': 'weather.home',
      'name': 'Weather',
      'height': 320,
      'show_precipitation': true,
    }),
  ),
  'weather-page': _s(
    _c('weather', {
      'entity': 'weather.home',
      'name': 'Home',
      'style': 'pro',
      'clock': true,
      'forecast_count': 5,
    }),
  ),
  'weather-page-tall': _s(
    _c('weather', {
      'entity': 'weather.home',
      'name': 'Home',
      'style': 'pro',
      'clock': true,
      'forecast_count': 8,
    }),
    size: _tall,
  ),
  'calendar': _s(
    _c('calendar', {
      'height': 340,
      'entities': [
        'calendar.waste',
        {'entity': 'calendar.family', 'name': 'Family', 'color': '#60a5fa'},
      ],
      'colors': [
        {'match': 'bio', 'color': '#4ade80', 'background': '#12301c'},
        {'match': 'paper', 'color': '#60a5fa'},
      ],
    }),
  ),
  'clock': _s(_c('clock', {'height': 300})),
  'markdown': _s(
    _c('markdown', {
      'title': 'Today',
      'icon': 'mdi:note-text-outline',
      'height': 320,
      'content': '## Before you leave\n- Feed the **cat**\n- Water the plants\n- Bins go out *tonight*',
    }),
  ),
};

/// Drawn some other way than from a card alone.
const _others = ['camera', 'doorbell', 'screensaver', 'screensaver-christmas', 'screensaver-week'];

void main() {
  late Uint8List porch, floor;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _fonts();
    floor = await _floor();
    Directory(_out).createSync(recursive: true);
  });

  Future<(FakeHa, PanelEnv)> house() async {
    final now = DateTime.now();
    Map<String, dynamic> day(int d, String title) => {
      'summary': title,
      'start': DateTime(
        now.year,
        now.month,
        now.day + d,
      ).toIso8601String().split('T').first,
      'end': DateTime(
        now.year,
        now.month,
        now.day + d + 1,
      ).toIso8601String().split('T').first,
    };
    final fake = FakeHa(_house())
      ..forecast = _forecast(now)
      ..serviceResponses = {
        'roborock.get_maps': {
          'vacuum.robot': {
            'maps': [
              {
                'rooms': {
                  '16': 'Living',
                  '17': 'Kitchen',
                  '18': 'Hall',
                  '19': 'Bedroom',
                  '20': 'Bath',
                  '21': 'Office',
                },
              },
            ],
          },
        },
      }
      ..calendarEvents = {
        'calendar.waste': [day(1, 'Bio bin'), day(4, 'Paper bin')],
        'calendar.family': [
          day(1, 'Dentist'),
          day(2, 'Swimming'),
          day(5, 'Birthday party'),
        ],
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
    addTearDown(() => unawaited(conn.dispose()));
    return (
      fake,
      PanelEnv(
        states: states,
        conn: conn,
        settings: Settings(url: 'http://homeassistant.local:8123', token: 't'),
      ),
    );
  }

  Future<void> draw(
    WidgetTester t,
    String name,
    Widget page, {
    Size size = _square,
    List<String> tap = const [],
    String? hold,
  }) async {
    const scale = 1.5;
    t.view.physicalSize = size * scale;
    t.view.devicePixelRatio = scale;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: L(
          strings: ValueNotifier(Strings.en),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: Ns.theme(),
            home: page,
          ),
        ),
      ),
    );
    Future<void> settle() async {
      // bounded: a clock never settles; real time in between for pictures
      for (var i = 0; i < 6; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await t.pump(const Duration(milliseconds: 300));
      }
    }

    await settle();
    for (final label in tap) {
      await t.tap(
        label.startsWith('#')
            ? find.byKey(ValueKey(label.substring(1)))
            : find.text(label),
      );
      await settle();
    }
    if (hold != null) {
      await t.longPress(find.text(hold));
      await settle();
    }
    expect(t.takeException(), isNull, reason: name);
    await t.runAsync(() async {
      final b =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: scale);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$_out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
    await t.pumpWidget(const SizedBox());
  }

  Widget onPage(Card card, Widget child) => Scaffold(
    body: card['style'] == 'pro'
        ? child
        : Padding(
            padding: const EdgeInsets.all(12),
            child: fillsPage(card)
                ? child
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [child],
                  ),
          ),
  );

  for (final e in _shots.entries) {
    testWidgets(e.key, (t) async {
      final (_, env) = await house();
      final s = e.value;
      await draw(
        t,
        e.key,
        onPage(s.card, buildCard(s.card, env)),
        size: s.size,
        tap: s.tap,
        hold: s.hold,
      );
    });
  }

  setUp(() => vacuumPicture = (_) => MemoryImage(floor));

  testWidgets('camera', (t) async {
    await t.runAsync(() async => porch = await _porch());
    final (_, env) = await house();
    final card = _c('camera', {
      'entity': 'camera.door',
      'name': 'Front door',
      'height': 340,
    });
    await draw(
      t,
      'camera',
      onPage(
        card,
        CameraCard(config: card, env: env, fetch: (_, _, _) async => porch),
      ),
    );
  });

  testWidgets('doorbell', (t) async {
    await t.runAsync(() async => porch = await _porch());
    final (_, env) = await house();
    const bell = DoorbellConfig(
      entity: 'binary_sensor.bell',
      camera: 'camera.door',
      name: 'Front door',
      intercom: true,
      stream: 'camera.door',
      script: 'script.open',
      scriptName: 'Open',
      scriptIcon: 'mdi:door-open',
    );
    final bells = Doorbells(states: env.states, bells: const [bell]);
    addTearDown(bells.dispose);
    await draw(
      t,
      'doorbell',
      DoorbellView(
        bell: bell,
        bells: bells,
        env: env,
        open: (_, {required intercom}) => _NoLink(),
        fetch: (_, _, _) async => porch,
      ),
    );
  });

  testWidgets('screensaver', (t) async {
    final (_, env) = await house();
    final config = ScreensaverConfig.fromMap({
      'weather': 'weather.home',
      'clock_position': 'center',
      'clock_size': 96,
    });
    await draw(
      t,
      'screensaver',
      Material(
        child: Screensaver(
          config: config,
          onWake: () {},
          weather: SaverWeather(env: env, entity: config.weather!),
        ),
      ),
    );
  });

  testWidgets('screensaver-week', (t) async {
    final (_, env) = await house();
    final config = ScreensaverConfig.fromMap({
      'style': 'week',
      'weather': 'weather.home',
      'boxes': [
        {
          'name': 'Inside',
          'icon': 'mdi:home-thermometer-outline',
          'entities': ['sensor.room', 'sensor.humidity'],
        },
        {
          'name': 'AC',
          'icon': 'mdi:air-conditioner',
          'entity': 'climate.living',
        },
        {
          'name': 'Ventilation',
          'icon': 'mdi:hvac',
          'entity': 'climate.air',
          'page': 'ventilation',
        },
      ],
    });
    await draw(
      t,
      'screensaver-week',
      Material(
        child: Screensaver(
          config: config,
          onWake: () {},
          weather: SaverWeek(config: config, env: env),
        ),
      ),
    );
  });

  testWidgets('screensaver-christmas', (t) async {
    final (_, env) = await house();
    final config = ScreensaverConfig.fromMap({
      'style': 'week',
      'scene': 'christmas',
      'weather': 'weather.home',
    });
    await draw(
      t,
      'screensaver-christmas',
      Material(
        child: Screensaver(
          config: config,
          onWake: () {},
          weather: SaverScene(
            config: config,
            env: env,
            after: const SizedBox(),
          ),
        ),
      ),
    );
  });

  test('the page shows every picture, and no other', () {
    final page = File('$_out/README.md');
    if (!page.existsSync()) return;
    final shown = RegExp(
      r'src="([a-z-]+)\.png"',
    ).allMatches(page.readAsStringSync()).map((m) => m[1]!).toList()..sort();
    expect(shown, [..._shots.keys, ..._others]..sort());
  });
}
