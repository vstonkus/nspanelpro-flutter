import 'package:flutter/widgets.dart';

/// The languages the panel speaks. English is the fallback for everything
/// else Home Assistant might be set to.
enum Lang { en, nl, de, lt }

/// `nl`, `nl-BE`, `de_AT`, `en-GB` -> the language; anything we do not speak
/// -> null, so the caller can fall through to the next source.
Lang? langFromCode(String? code) {
  final c = (code ?? '').trim().toLowerCase();
  if (c.isEmpty) return null;
  final base = c.split(RegExp('[-_]')).first;
  for (final l in Lang.values) {
    if (l.name == base) return l;
  }
  return null;
}

/// Every word the panel draws, in every language side by side, so a
/// missing translation is visible in review rather than at the wall.
///
/// Read it with [L.of] inside a build: that also rebuilds the widget when the
/// language changes. Without an [L] above (widget tests), it is English.
class Strings {
  const Strings(this.lang);
  final Lang lang;

  static const en = Strings(Lang.en);
  static const nl = Strings(Lang.nl);
  static const de = Strings(Lang.de);
  static const lt = Strings(Lang.lt);
  static Strings of(Lang l) => switch (l) {
    Lang.en => en,
    Lang.nl => nl,
    Lang.de => de,
    Lang.lt => lt,
  };

  String _t(String en, String nl, String de, String lt) => switch (lang) {
    Lang.en => en,
    Lang.nl => nl,
    Lang.de => de,
    Lang.lt => lt,
  };

  // ---- shared states -------------------------------------------------------

  String get unavailable =>
      _t('Unavailable', 'Niet beschikbaar', 'Nicht verfügbar', 'Nepasiekiama');
  String get unknown => _t('Unknown', 'Onbekend', 'Unbekannt', 'Nežinoma');
  String get missing => _t('Missing', 'Ontbreekt', 'Fehlt', 'Nėra');
  String get on => _t('On', 'Aan', 'An', 'Įjungta');
  String get off => _t('Off', 'Uit', 'Aus', 'Išjungta');
  String get turnOn => _t('Turn on', 'Aanzetten', 'Einschalten', 'Įjungti');
  String get turnOff => _t('Turn off', 'Uitzetten', 'Ausschalten', 'Išjungti');
  String get stateOpen => _t('Open', 'Open', 'Offen', 'Atidaryta');
  String get stateClosed => _t('Closed', 'Gesloten', 'Geschlossen', 'Uždaryta');
  String get loading => _t('Loading…', 'Laden…', 'Laden…', 'Kraunama…');
  String get connecting => _t('Connecting…', 'Verbinden…', 'Verbinde…', 'Jungiamasi…');
  String get commandFailed =>
      _t('Command failed', 'Opdracht mislukt', 'Befehl fehlgeschlagen', 'Komanda nepavyko');

  // ---- doorbell ------------------------------------------------------------

  String get intercom => _t('Intercom', 'Intercom', 'Sprechen', 'Kalbėti');
  String get hangUp => _t('Hang up', 'Ophangen', 'Auflegen', 'Baigti');
  String get intercomFailed =>
      _t('No connection', 'Geen verbinding', 'Keine Verbindung', 'Nėra ryšio');
  String get scriptDone => _t('Done', 'Gelukt', 'Erledigt', 'Atlikta');
  String get scriptFailed => _t('Failed', 'Mislukt', 'Fehlgeschlagen', 'Nepavyko');
  String alsoRinging(String name) =>
      _t('$name is ringing', '$name belt aan', '$name klingelt', 'Skambina: $name');

  /// An entity state HA sends as a raw id (`not_home`, `above_horizon`):
  /// the common ones translated, the rest as they come, made readable.
  String state(String raw) {
    final hit = switch (raw) {
      'on' => on,
      'off' => off,
      'open' => stateOpen,
      'closed' => stateClosed,
      'opening' => coverOpening,
      'closing' => coverClosing,
      'unavailable' => unavailable,
      'unknown' => unknown,
      'home' => _t('Home', 'Thuis', 'Zuhause', 'Namie'),
      'not_home' => _t('Away', 'Afwezig', 'Abwesend', 'Išvykę'),
      'locked' => _t('Locked', 'Vergrendeld', 'Verriegelt', 'Užrakinta'),
      'unlocked' => _t('Unlocked', 'Ontgrendeld', 'Entriegelt', 'Atrakinta'),
      'locking' => _t('Locking', 'Vergrendelen', 'Verriegeln', 'Rakinama'),
      'unlocking' => _t('Unlocking', 'Ontgrendelen', 'Entriegeln', 'Atrakinama'),
      'jammed' => _t('Jammed', 'Geblokkeerd', 'Blockiert', 'Užstrigo'),
      'idle' => _t('Idle', 'Inactief', 'Inaktiv', 'Laukia'),
      'playing' => mediaPlaying,
      'paused' => mediaPaused,
      'standby' => _t('Standby', 'Stand-by', 'Standby', 'Budi'),
      'buffering' => _t('Buffering', 'Bufferen', 'Puffern', 'Kraunasi'),
      'cleaning' => _t('Cleaning', 'Schoonmaken', 'Reinigt', 'Valo'),
      'docked' => _t('Docked', 'Gedockt', 'Angedockt', 'Stotelėje'),
      'returning' => _t('Returning', 'Keert terug', 'Kehrt zurück', 'Grįžta'),
      'charging' => _t('Charging', 'Opladen', 'Lädt', 'Kraunasi'),
      'above_horizon' => _t('Above horizon', 'Boven de horizon', 'Über dem Horizont', 'Virš horizonto'),
      'below_horizon' => _t('Below horizon', 'Onder de horizon', 'Unter dem Horizont', 'Už horizonto'),
      _ => null,
    };
    if (hit != null) return hit;
    return raw.isEmpty
        ? raw
        : raw[0].toUpperCase() + raw.substring(1).replaceAll('_', ' ');
  }

  // ---- dates ---------------------------------------------------------------

  /// Monday = 0, as `DateTime.weekday - 1`.
  List<String> get daysShort => switch (lang) {
    Lang.en => const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
    Lang.nl => const ['ma', 'di', 'wo', 'do', 'vr', 'za', 'zo'],
    Lang.de => const ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'],
    Lang.lt => const ['Pr', 'An', 'Tr', 'Kt', 'Pn', 'Št', 'Sk'],
  };
  List<String> get daysLong => switch (lang) {
    Lang.en => const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'],
    Lang.nl => const ['maandag', 'dinsdag', 'woensdag', 'donderdag', 'vrijdag', 'zaterdag', 'zondag'],
    Lang.de => const ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'],
    Lang.lt => const ['Pirmadienis', 'Antradienis', 'Trečiadienis', 'Ketvirtadienis', 'Penktadienis', 'Šeštadienis', 'Sekmadienis'],
  };
  /// In Lithuanian as a date wants it: `gruodžio 23 d.`, not `gruodis`.
  List<String> get months => switch (lang) {
    Lang.en => const [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ],
    Lang.nl => const [
      'januari', 'februari', 'maart', 'april', 'mei', 'juni',
      'juli', 'augustus', 'september', 'oktober', 'november', 'december',
    ],
    Lang.de => const [
      'Januar', 'Februar', 'März', 'April', 'Mai', 'Juni',
      'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember',
    ],
    Lang.lt => const [
      'sausio', 'vasario', 'kovo', 'balandžio', 'gegužės', 'birželio',
      'liepos', 'rugpjūčio', 'rugsėjo', 'spalio', 'lapkričio', 'gruodžio',
    ],
  };

  String dayShort(DateTime d) => daysShort[d.weekday - 1];

  /// The clock's date line: `Monday 13 November`, `maandag 13 november`,
  /// `Montag, 13. November`, `Pirmadienis, lapkričio 13 d.`.
  String longDate(DateTime d) {
    final day = daysLong[d.weekday - 1], month = months[d.month - 1];
    return switch (lang) {
      Lang.en || Lang.nl => '$day ${d.day} $month',
      Lang.de => '$day, ${d.day}. $month',
      Lang.lt => '$day, $month ${d.day} d.',
    };
  }

  // ---- light ---------------------------------------------------------------

  String get lightLow => _t('Low', 'Laag', 'Niedrig', 'Silpna');
  String get lightMid => _t('Mid', 'Half', 'Mittel', 'Vidutinė');
  String get lightFull => _t('Full', 'Vol', 'Voll', 'Pilna');

  String get lightWarm => _t('Warm', 'Warm', 'Warm', 'Šilta');
  String get lightNeutral => _t('Neutral', 'Neutraal', 'Neutral', 'Neutrali');
  String get lightCool => _t('Cool', 'Koel', 'Kühl', 'Šalta');

  // ---- cover ---------------------------------------------------------------

  String get coverOpening => _t('Opening', 'Gaat open', 'Öffnet', 'Atidaroma');
  String get coverClosing => _t('Closing', 'Gaat dicht', 'Schließt', 'Uždaroma');
  String coverPercentOpen(int pct) =>
      _t('$pct% open', '$pct% open', '$pct% offen', 'Atidaryta $pct%');
  String get coverOpen => _t('Open', 'Openen', 'Öffnen', 'Atidaryti');
  String get coverStop => _t('Stop', 'Stop', 'Stopp', 'Stabdyti');
  String get coverClose => _t('Close', 'Sluiten', 'Schließen', 'Uždaryti');
  String get coverPresetOpen => _t('Open', 'Open', 'Offen', 'Atidaryta');
  String get coverPresetHalf => _t('Half', 'Half', 'Halb', 'Pusiau');
  String get coverPresetShut => _t('Shut', 'Dicht', 'Zu', 'Uždaryta');

  // ---- entrance ------------------------------------------------------------

  String get noConnection =>
      _t('No connection', 'Geen verbinding', 'Keine Verbindung', 'Nėra ryšio');
  // a light run by a motion sensor, or by hand
  String get lightAuto =>
      _t('Automatic', 'Automatisch', 'Automatisch', 'Automatinė');
  String get lightOn => _t('On', 'Aan', 'An', 'Dega');
  String get lightOff => _t('Off', 'Uit', 'Aus', 'Nedega');
  String get allClosed =>
      _t('All closed', 'Alles dicht', 'Alles geschlossen', 'Viskas uždaryta');
  String openCount(int n) => _t('Open: $n', 'Open: $n', 'Offen: $n', 'Atidaryta: $n');
  String noSignal(int n) =>
      _t('No signal: $n', 'Geen signaal: $n', 'Kein Signal: $n', 'Nėra ryšio: $n');

  String get coverTilt => _t('Tilt', 'Kantelen', 'Neigung', 'Pakreipti');
  String get coverPosition => _t('Position', 'Positie', 'Position', 'Padėtis');

  // ---- bathroom ------------------------------------------------------------

  String get notConnected =>
      _t('Not connected', 'Niet aangesloten', 'Nicht angeschlossen', 'Dar neprijungta');
  String minutes(int n) => '$n min';

  // ---- vacuum --------------------------------------------------------------

  /// What a robot is doing: Home Assistant's words, and a few of the more
  /// exact ones of its maker.
  String? vacuumDoing(String s) => switch (s) {
    'cleaning' => _t('Cleaning', 'Zuigt', 'Reinigt', 'Valo'),
    'docked' => _t('Docked', 'In station', 'In der Station', 'Stotelėje'),
    'idle' => _t('Waiting', 'Wacht', 'Wartet', 'Laukia'),
    'paused' => _t('Paused', 'Gepauzeerd', 'Pausiert', 'Pristabdytas'),
    'returning' => _t('Going home', 'Gaat terug', 'Fährt zurück', 'Grįžta namo'),
    'error' => _t('Error', 'Fout', 'Fehler', 'Klaida'),
    'charging' => _t('Charging', 'Laadt op', 'Lädt', 'Įkrauna'),
    'charging_complete' => _t('Charged', 'Opgeladen', 'Geladen', 'Įkrautas'),
    'charger_disconnected' =>
      _t('Not charging', 'Laadt niet', 'Lädt nicht', 'Nesikrauna'),
    'washing_the_mop' =>
      _t('Washing the mop', 'Wast de dweil', 'Wäscht den Mopp', 'Plauna šluostes'),
    'emptying_the_bin' =>
      _t('Emptying', 'Leegt het vak', 'Leert den Behälter', 'Ištuština dulkes'),
    _ => null,
  };
  String get vacuumAll => _t('Clean all', 'Alles zuigen', 'Alles reinigen', 'Valyti viską');
  String vacuumChosen(int n) =>
      _t('Clean chosen: $n', 'Gekozen: $n', 'Auswahl: $n', 'Valyti pažymėtus: $n');
  String get vacuumRooms => _t('Rooms', 'Kamers', 'Räume', 'Kambariai');
  String get vacuumPickRooms =>
      _t('Choose rooms', 'Kamers kiezen', 'Räume wählen', 'Pasirinkti kambarius');
  String get vacuumNoRooms => _t(
    'Name the rooms in the Roborock app and they can be chosen here',
    'Geef de kamers een naam in de Roborock-app om ze hier te kiezen',
    'Räume in der Roborock-App benennen, dann sind sie hier wählbar',
    'Suteikite kambariams vardus Roborock programėlėje – tada juos galėsite rinktis čia',
  );
  String get map => _t('Map', 'Kaart', 'Karte', 'Žemėlapis');
  String get zoomIn => _t('Larger', 'Groter', 'Größer', 'Didinti');
  String get zoomOut => _t('Smaller', 'Kleiner', 'Kleiner', 'Mažinti');
  String get vacuumPause => _t('Pause', 'Pauze', 'Pause', 'Pauzė');
  String get vacuumResume => _t('Resume', 'Verder', 'Weiter', 'Tęsti');
  String get vacuumHome => _t('Home', 'Terug', 'Zurück', 'Namo');
  String vacuumMode(String mode) => switch (mode) {
    'vacuum' => _t('Vacuum', 'Zuigen', 'Saugen', 'Siurbti'),
    'mop' => _t('Mop', 'Dweilen', 'Wischen', 'Plauti'),
    _ => _t('Both', 'Beide', 'Beides', 'Abu'),
  };
  String vacuumPower(String speed) => switch (speed) {
    'quiet' => _t('Quiet', 'Stil', 'Leise', 'Tyliai'),
    'balanced' => _t('Medium', 'Middel', 'Mittel', 'Vidut.'),
    'turbo' => _t('Strong', 'Sterk', 'Stark', 'Stipriai'),
    _ => 'Max',
  };
  String get care => _t('Upkeep', 'Onderhoud', 'Wartung', 'Priežiūra');
  String careDue(int n) => switch (n) {
    0 => allClear,
    _ => _t('To do: $n', 'Te doen: $n', 'Zu tun: $n', 'Reikia atlikti: $n'),
  };
  String hoursLeft(int n) =>
      _t('$n h left', 'nog $n u', 'noch $n Std.', 'liko $n val.');
  String get careDone => _t('Done', 'Gedaan', 'Erledigt', 'Atlikta');
  String get careSure => _t('Sure?', 'Zeker?', 'Sicher?', 'Tikrai?');

  // ---- climate -------------------------------------------------------------

  String? hvacMode(String mode) => switch (mode) {
    'off' => off,
    'heat' => _t('Heat', 'Verwarmen', 'Heizen', 'Šildymas'),
    'cool' => _t('Cool', 'Koelen', 'Kühlen', 'Vėsinimas'),
    'heat_cool' || 'auto' => _t('Auto', 'Auto', 'Auto', 'Auto'),
    'dry' => _t('Dry', 'Drogen', 'Trocknen', 'Sausinimas'),
    'fan_only' => _t('Fan', 'Ventilator', 'Lüfter', 'Vėdinimas'),
    _ => null,
  };

  /// The fan's speed, on the button that steps through them.
  String climateFan(String mode) =>
      '${_t('Fan', 'Ventilator', 'Lüfter', 'Ventiliatorius')}: ${state(mode)}';

  /// What the thermostat is doing right now (`hvac_action`).
  String hvacAction(String action) => switch (action) {
    'heating' => _t('Heating', 'Verwarmt', 'Heizt', 'Šildo'),
    'cooling' => _t('Cooling', 'Koelt', 'Kühlt', 'Vėsina'),
    'drying' => _t('Drying', 'Droogt', 'Trocknet', 'Sausina'),
    'fan' => _t('Fan', 'Ventileert', 'Lüftet', 'Vėdina'),
    'idle' => _t('Idle', 'Inactief', 'Leerlauf', 'Laukia'),
    'off' => off,
    'preheating' => _t('Preheating', 'Voorverwarmen', 'Vorheizen', 'Įšyla'),
    'defrosting' => _t('Defrosting', 'Ontdooien', 'Abtauen', 'Atitirpina'),
    _ => state(action),
  };
  String climateNow(String temp) => _t('Now $temp°', 'Nu $temp°', 'Jetzt $temp°', 'Dabar $temp°');
  String get climateEco => _t('Eco', 'Eco', 'Eco', 'Eko');
  String get climateDay => _t('Day', 'Dag', 'Tag', 'Diena');
  String get climateWarm => _t('Warm', 'Warm', 'Warm', 'Šilta');

  /// A thermostat's `preset_mode`. HA has a handful of its own; ventilation
  /// units add theirs.
  String climatePreset(String mode, {bool air = false}) => switch (mode) {
    // the last of a ventilation unit's steps, not a burst of power
    'boost' when air => _t('Maximum', 'Maximaal', 'Maximum', 'Maksimalus'),
    'none' => _t('Normal', 'Normaal', 'Normal', 'Įprastas'),
    'normal' => _t('Normal', 'Normaal', 'Normal', 'Normalus'),
    'eco' => _t('Eco', 'Eco', 'Eco', 'ECO'),
    'sleep' => _t('Sleep', 'Slaap', 'Schlaf', 'Miegas'),
    'boost' => _t('Boost', 'Boost', 'Boost', 'Turbo'),
    'comfort' => _t('Comfort', 'Comfort', 'Komfort', 'Komfortas'),
    'away' => _t('Away', 'Afwezig', 'Abwesend', 'Išvykę'),
    'home' => _t('Home', 'Thuis', 'Zuhause', 'Namie'),
    'intensive' => _t('Intensive', 'Intensief', 'Intensiv', 'Intensyvus'),
    'kitchen' => _t('Kitchen', 'Keuken', 'Küche', 'Virtuvė'),
    'fireplace' => _t('Fireplace', 'Open haard', 'Kamin', 'Židinys'),
    'holiday' => _t('Holiday', 'Vakantie', 'Urlaub', 'Atostogos'),
    'standby' => _t('Standby', 'Stand-by', 'Standby', 'Budi'),
    'override' => _t('Override', 'Overbrugd', 'Vorrang', 'Laikinas'),
    'air_quality' => _t('Air quality', 'Luchtkwaliteit', 'Luftqualität', 'Oro kokybė'),
    _ => state(mode),
  };

  /// The valves in the ducts of a ventilation unit.
  String get dampers => _t('Dampers', 'Kleppen', 'Klappen', 'Sklendės');

  /// The room's own temperature, behind the mode.
  String climateRoom(String temp) =>
      _t('room $temp', 'kamer $temp', 'Raum $temp', 'kambaryje $temp');

  /// The air a ventilation unit blows into the rooms.
  String climateSupply(String temp) => _t(
    'supply air $temp',
    'toevoer $temp',
    'Zuluft $temp',
    'tiekiamas oras $temp',
  );

  /// The shout on a card whose entity is gone.
  String get offline => _t('OFFLINE', 'OFFLINE', 'OFFLINE', 'NĖRA RYŠIO');

  // ---- media ---------------------------------------------------------------

  String get mediaNothing => _t('Nothing playing', 'Er speelt niets', 'Keine Wiedergabe', 'Niekas negroja');
  String get mediaPaused => _t('Paused', 'Gepauzeerd', 'Pausiert', 'Pristabdyta');
  String get mediaPlaying => _t('Playing', 'Speelt af', 'Wiedergabe', 'Groja');
  String get mediaPrevious => _t('Previous', 'Vorige', 'Zurück', 'Ankstesnis');
  String get mediaPause => _t('Pause', 'Pauze', 'Pause', 'Pristabdyti');
  String get mediaPlay => _t('Play', 'Afspelen', 'Abspielen', 'Groti');
  String get mediaNext => _t('Next', 'Volgende', 'Weiter', 'Kitas');
  String get mediaStop => _t('Stop', 'Stop', 'Stopp', 'Stabdyti');

  // ---- status --------------------------------------------------------------

  String get detected => _t('Detected', 'Gedetecteerd', 'Erkannt', 'Aptikta');
  String get clear => _t('Clear', 'Vrij', 'Frei', 'Neaptikta');
  String get wet => _t('Wet', 'Nat', 'Nass', 'Šlapia');
  String get dry => _t('Dry', 'Droog', 'Trocken', 'Sausa');
  String get problem => _t('Problem', 'Probleem', 'Problem', 'Problema');
  String get ok => _t('OK', 'OK', 'OK', 'Gerai');
  String get allClear => _t('All clear', 'Alles in orde', 'Alles in Ordnung', 'Viskas gerai');

  // ---- calendar ------------------------------------------------------------

  String get calToday => _t('Today', 'Vandaag', 'Heute', 'Šiandien');
  String get calTomorrow => _t('Tomorrow', 'Morgen', 'Morgen', 'Rytoj');
  String get calAllDay => _t('All day', 'Hele dag', 'Ganztägig', 'Visą dieną');
  String calUntil(String time) => _t('until $time', 'tot $time', 'bis $time', 'iki $time');
  String get calNothing => _t('Nothing coming up', 'Niets gepland', 'Keine Termine', 'Įvykių nėra');

  /// A day in the calendar card's date column: `Wed 10 Dec`, `wo 10 dec`,
  /// `Mi, 10. Dez` - the same words as the web card. Lithuanian months do not
  /// cut to three letters (`rug` is two of them): `Tr, gruodžio 10 d.`.
  String shortDate(DateTime d) {
    final long = months[d.month - 1], month = long.substring(0, 3);
    return switch (lang) {
      Lang.en || Lang.nl => '${dayShort(d)} ${d.day} $month',
      Lang.de => '${dayShort(d)}, ${d.day}. $month',
      Lang.lt => '${dayShort(d)}, $long ${d.day} d.',
    };
  }

  // ---- buttons, camera -----------------------------------------------------

  String get tapAgain => _t('Tap again', 'Tik nogmaals', 'Erneut tippen', 'Bakstelėkite dar kartą');
  String get run => _t('Run', 'Uitvoeren', 'Ausführen', 'Vykdyti');
  String get cameraUnavailable =>
      _t('Camera unavailable', 'Camera niet beschikbaar', 'Kamera nicht verfügbar', 'Kamera nepasiekiama');
  String get noPicture => _t('No picture', 'Geen beeld', 'Kein Bild', 'Nėra vaizdo');

  // ---- alarm ---------------------------------------------------------------

  String alarmMode(String key) => switch (key) {
    'home' => _t('Home', 'Thuis', 'Zuhause', 'Namie'),
    'away' => _t('Away', 'Afwezig', 'Abwesend', 'Išvykus'),
    'night' => _t('Night', 'Nacht', 'Nacht', 'Naktis'),
    'custom_bypass' => _t('Bypass', 'Overbruggen', 'Überbrücken', 'Su išimtimis'),
    'vacation' => _t('Vacation', 'Vakantie', 'Urlaub', 'Atostogos'),
    _ => state(key),
  };

  /// The keypad title for arming in a mode: `Arm away`, `Afwezig
  /// inschakelen`, `Abwesend aktivieren`.
  String armIn(String key) {
    final m = alarmMode(key);
    return _t('Arm ${m.toLowerCase()}', '$m inschakelen', '$m aktivieren', 'Įjungti: ${m.toLowerCase()}');
  }

  String get disarm => _t('Disarm', 'Uitschakelen', 'Deaktivieren', 'Išjungti');
  String get disarmed => _t('Disarmed', 'Uitgeschakeld', 'Deaktiviert', 'Išjungta');
  String get armedHome => _t('Armed home', 'Ingeschakeld thuis', 'Aktiviert zuhause', 'Įjungta, namie');
  String get armedAway => _t('Armed away', 'Ingeschakeld afwezig', 'Aktiviert abwesend', 'Įjungta, išvykus');
  String get armedNight => _t('Armed night', 'Ingeschakeld nacht', 'Aktiviert Nacht', 'Įjungta, naktis');
  String get armedVacation =>
      _t('Armed vacation', 'Ingeschakeld vakantie', 'Aktiviert Urlaub', 'Įjungta, atostogos');
  String get armedBypass =>
      _t('Armed (bypass)', 'Ingeschakeld (overbrugd)', 'Aktiviert (überbrückt)', 'Įjungta su išimtimis');
  String get arming => _t('Arming…', 'Inschakelen…', 'Aktiviere…', 'Įjungiama…');
  String get disarming => _t('Disarming…', 'Uitschakelen…', 'Deaktiviere…', 'Išjungiama…');
  String get pending => _t('Pending…', 'In afwachting…', 'Ausstehend…', 'Laukiama…');
  String get triggered => _t('TRIGGERED', 'ALARM', 'ALARM', 'PAVOJUS');
  String changedBy(String who) => _t('by $who', 'door $who', 'von $who', 'įjungė $who');
  String get enterCode => _t('Enter the code', 'Voer de code in', 'Code eingeben', 'Įveskite kodą');
  String get wrongCode => _t('Wrong code', 'Verkeerde code', 'Falscher Code', 'Neteisingas kodas');

  // ---- weather -------------------------------------------------------------

  /// HA's condition ids in a sentence. Anything not listed reads fine with
  /// its dashes turned into spaces.
  String condition(String id) => switch (id) {
    'clear-night' => _t('Clear', 'Helder', 'Klar', 'Giedra'),
    'cloudy' => _t('Cloudy', 'Bewolkt', 'Bewölkt', 'Debesuota'),
    'exceptional' => _t('Severe', 'Extreem weer', 'Unwetter', 'Pavojingi orai'),
    'fog' => _t('Fog', 'Mist', 'Nebel', 'Rūkas'),
    'hail' => _t('Hail', 'Hagel', 'Hagel', 'Kruša'),
    'lightning' => _t('Lightning', 'Onweer', 'Gewitter', 'Perkūnija'),
    'lightning-rainy' => _t('Thunder, rain', 'Onweer, regen', 'Gewitter, Regen', 'Perkūnija, lietus'),
    'partlycloudy' => _t('Partly cloudy', 'Half bewolkt', 'Teilweise bewölkt', 'Nedidelis debesuotumas'),
    'pouring' => _t('Heavy rain', 'Stortregen', 'Starkregen', 'Smarkus lietus'),
    'rainy' => _t('Rainy', 'Regen', 'Regen', 'Lietus'),
    'snowy' => _t('Snowy', 'Sneeuw', 'Schnee', 'Sniegas'),
    'snowy-rainy' => _t('Sleet', 'Natte sneeuw', 'Schneeregen', 'Šlapdriba'),
    'sunny' => _t('Sunny', 'Zonnig', 'Sonnig', 'Saulėta'),
    'windy' || 'windy-variant' => _t('Windy', 'Winderig', 'Windig', 'Vėjuota'),
    _ => state(id.replaceAll('-', ' ')),
  };
  String get night => _t('Night', 'Nacht', 'Nacht', 'Naktis');

  /// The screensaver's rain line: `80% · 1.2mm rain`.
  String rainLine(String rain) => _t('$rain rain', '$rain regen', '$rain Regen', '$rain lietaus');

  // ---- dashboard messages --------------------------------------------------

  String get tokenRejected => _t(
    'That token was rejected. Paste a new one.',
    'Dat token is geweigerd. Plak een nieuw token.',
    'Dieser Token wurde abgelehnt. Füge einen neuen ein.',
    'Šis prieigos raktas atmestas. Įklijuokite naują.',
  );
  String noCards(String dashboard) => _t(
    'The dashboard "$dashboard" has no cards this app can draw. It needs custom:nspanel-* cards.',
    'Het dashboard "$dashboard" heeft geen kaarten die deze app kan tekenen. Het heeft custom:nspanel-* kaarten nodig.',
    'Das Dashboard "$dashboard" hat keine Karten, die diese App zeichnen kann. Es braucht custom:nspanel-* Karten.',
    'Skydelyje „$dashboard“ nėra kortelių, kurias programa galėtų parodyti. Reikia custom:nspanel-* kortelių.',
  );
  String get defaultDashboardShort => _t('default', 'standaard', 'Standard', 'numatytasis');
  String get theDefaultDashboard =>
      _t('the default dashboard', 'het standaarddashboard', 'das Standard-Dashboard', 'numatytasis skydelis');
  String couldNotLoad(String name, Object e) => _t(
    'Could not load $name: $e',
    'Kon $name niet laden: $e',
    '$name konnte nicht geladen werden: $e',
    'Nepavyko įkelti $name: $e',
  );
  String notTakenOver(String path) => _t(
    'Dashboard "$path" exists but has no saved config yet - it is still the '
        'auto-generated one. In Home Assistant open it, then ⋮ → Edit dashboard → '
        'Take control, add the nspanel cards and save. This panel reloads on its own.',
    'Dashboard "$path" bestaat, maar heeft nog geen opgeslagen configuratie - het is '
        'nog het automatisch gegenereerde. Open het in Home Assistant, dan ⋮ → Dashboard '
        'bewerken → Overnemen, voeg de nspanel-kaarten toe en sla op. Dit paneel laadt '
        'vanzelf opnieuw.',
    'Das Dashboard "$path" existiert, hat aber noch keine gespeicherte Konfiguration - '
        'es ist noch das automatisch erzeugte. Öffne es in Home Assistant, dann ⋮ → '
        'Dashboard bearbeiten → Kontrolle übernehmen, füge die nspanel-Karten hinzu und '
        'speichere. Dieses Panel lädt von selbst neu.',
    'Skydelis „$path“ yra, bet jo konfigūracija dar neišsaugota - jis vis dar sukurtas automatiškai. Atidarykite jį „Home Assistant“, tada ⋮ → Redaguoti skydelį → Perimti valdymą, pridėkite nspanel korteles ir išsaugokite. Šis ekranas atsinaujins pats.',
  );
  String get emptyForDefault => _t(
    '(empty) for the default dashboard',
    '(leeg) voor het standaarddashboard',
    '(leer) für das Standard-Dashboard',
    '(tuščia) numatytajam skydeliui',
  );
  String get dashboardsHere => _t(
    'Dashboards on this Home Assistant:',
    'Dashboards in deze Home Assistant:',
    'Dashboards in diesem Home Assistant:',
    'Skydeliai šiame „Home Assistant“:',
  );
  String get howToChange => _t(
    'Hold two fingers on the screen to change it.',
    'Houd twee vingers op het scherm om dit te wijzigen.',
    'Halte zwei Finger auf den Bildschirm, um das zu ändern.',
    'Norėdami pakeisti, palaikykite ekraną dviem pirštais.',
  );

  // ---- setup screen --------------------------------------------------------

  String get setupTitle =>
      _t('Connect to Home Assistant', 'Verbinden met Home Assistant', 'Mit Home Assistant verbinden', 'Prisijungti prie „Home Assistant“');
  String get setupIntro => _t(
    'Create a long-lived access token under your profile, Security, at the '
        'bottom. It is stored on this panel only.',
    'Maak onderaan je profiel, onder Beveiliging, een langlevend toegangstoken aan. '
        'Het wordt alleen op dit paneel bewaard.',
    'Erstelle unten in deinem Profil unter Sicherheit einen langlebigen '
        'Zugangstoken. Er wird nur auf diesem Panel gespeichert.',
    'Sukurkite ilgalaikį prieigos raktą savo profilyje, skiltyje „Sauga“, puslapio apačioje. Jis saugomas tik šiame ekrane.',
  );
  String get setupBothNeeded => _t(
    'Both the URL and a token are needed.',
    'Zowel de URL als een token is nodig.',
    'Sowohl die URL als auch ein Token werden benötigt.',
    'Reikia ir adreso, ir prieigos rakto.',
  );
  String get setupUrl => _t('Home Assistant URL', 'Home Assistant-URL', 'Home Assistant-URL', '„Home Assistant“ adresas');
  String get setupToken =>
      _t('Long-lived access token', 'Langlevend toegangstoken', 'Langlebiger Zugangstoken', 'Ilgalaikis prieigos raktas');
  String get setupNewToken => _t(
    'New token (leave empty to keep the current one)',
    'Nieuw token (leeg laten om het huidige te houden)',
    'Neuer Token (leer lassen, um den aktuellen zu behalten)',
    'Naujas prieigos raktas (palikite tuščią, kad liktų dabartinis)',
  );
  String get setupDashboard => _t(
    'Dashboard (url path, empty = default)',
    'Dashboard (url-pad, leeg = standaard)',
    'Dashboard (URL-Pfad, leer = Standard)',
    'Skydelis (URL kelias, tuščia = numatytasis)',
  );
  String get setupExample => _t('e.g.', 'bijv.', 'z. B.', 'pvz.');
  String get setupDeviceName => _t(
    'Device name in Home Assistant',
    'Apparaatnaam in Home Assistant',
    'Gerätename in Home Assistant',
    'Įrenginio pavadinimas „Home Assistant“',
  );
  String get setupMqtt => _t(
    'MQTT broker (host or host:port, empty = no device)',
    'MQTT-broker (host of host:poort, leeg = geen apparaat)',
    'MQTT-Broker (Host oder Host:Port, leer = kein Gerät)',
    'MQTT brokeris (adresas arba adresas:prievadas, tuščia = be įrenginio)',
  );
  String get setupMqttUser => _t('MQTT user', 'MQTT-gebruiker', 'MQTT-Benutzer', 'MQTT naudotojas');
  String get setupMqttPass => _t('MQTT password', 'MQTT-wachtwoord', 'MQTT-Passwort', 'MQTT slaptažodis');
  String get setupPassKept =>
      _t('password (kept)', 'wachtwoord (bewaard)', 'Passwort (beibehalten)', 'slaptažodis (išsaugotas)');
  String setupTextSize(int min, int max) => _t(
    'Text size in % ($min-$max)',
    'Tekstgrootte in % ($min-$max)',
    'Textgröße in % ($min-$max)',
    'Teksto dydis % ($min-$max)',
  );
  String get setupConnect => _t('Connect', 'Verbinden', 'Verbinden', 'Prisijungti');
  String get setupNoProximity => _t(
    'No proximity sensor on this device.',
    'Geen nabijheidssensor op dit apparaat.',
    'Kein Näherungssensor auf diesem Gerät.',
    'Šis įrenginys neturi artumo jutiklio.',
  );
  String setupProximityNow(String v) => _t(
    'Proximity sensor now: $v',
    'Nabijheidssensor nu: $v',
    'Näherungssensor jetzt: $v',
    'Artumo jutiklis dabar: $v',
  );
  String get setupApp => _t('App', 'App', 'App', 'Programa');
  String setupUpdateTo(String v) => _t('Update to $v', 'Bijwerken naar $v', 'Auf $v aktualisieren', 'Atnaujinti į $v');
  String get setupCheckUpdates =>
      _t('Check for updates', 'Zoeken naar updates', 'Nach Updates suchen', 'Ieškoti atnaujinimų');

  // ---- voice ---------------------------------------------------------------

  String get voiceListening => _t('Listening', 'Luisteren', 'Zuhören', 'Klausausi');
  String get voiceListeningHint =>
      _t('I am all ears…', 'Ik luister…', 'Ich höre zu…', 'Klausau jūsų…');
  String get voiceThinking => _t('Thinking', 'Denken', 'Denken', 'Galvoju');
  String get voiceThinkingHint =>
      _t('Working on it…', 'Even nadenken…', 'Einen Moment…', 'Tuoj atsakysiu…');
  String get voiceResponding => _t('Responding', 'Antwoorden', 'Antworten', 'Atsakau');
  String get voiceRespondingHint => _t('Speaking…', 'Aan het woord…', 'Spricht…', 'Kalbu…');
  String get voiceDone => _t('Done', 'Klaar', 'Fertig', 'Atlikta');
  String get voiceDoneHint =>
      _t('Tap to close', 'Tik om te sluiten', 'Zum Schließen tippen', 'Bakstelėkite, kad uždarytumėte');
  String get voiceFailed => _t(
    'That did not work',
    'Dat lukte niet',
    'Das hat nicht geklappt',
    'Nepavyko',
  );
  String get voiceFailedHint =>
      _t('Try again', 'Probeer het opnieuw', 'Versuch es noch einmal', 'Bandykite dar kartą');
  String get voiceClose => _t('Close', 'Sluiten', 'Schließen', 'Uždaryti');
}

/// The panel's language, for every widget under it. Sits above the navigator
/// and the screensaver overlay, so sheets and the saver clock follow too.
class L extends InheritedNotifier<ValueNotifier<Strings>> {
  const L({super.key, required ValueNotifier<Strings> strings, required super.child})
    : super(notifier: strings);

  /// The strings, and a rebuild of the caller when the language changes.
  static Strings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<L>()?.notifier?.value ??
      Strings.en;
}
