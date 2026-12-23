import 'dart:ui';

/// A light's own colour, made safe to put white text on.
///
/// The fill is a tint over a dark card with the card's text on top. Raw bulb
/// colours break that at both ends: a white light washes the fill out until
/// the label disappears into it, and a saturated blue is so dark it vanishes
/// against the card. So the colour is pulled into a luminance band - scaled
/// down above 170, mixed toward white below 70. Hue survives, which is the
/// part that matters: a blue lamp still reads blue.
///
/// Same maths as readableTint() in the web bundle.
Color readableTint(List<num> rgb) {
  double r = rgb[0].toDouble().clamp(0, 255);
  double g = rgb[1].toDouble().clamp(0, 255);
  double b = rgb[2].toDouble().clamp(0, 255);
  final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
  if (lum > 170) {
    final k = 170 / lum;
    r *= k;
    g *= k;
    b *= k;
  } else if (lum < 70) {
    // Scaling up cannot help a channel already at 255, so lift toward white.
    final k = (70 - lum) / (255 - lum);
    r += (255 - r) * k;
    g += (255 - g) * k;
    b += (255 - b) * k;
  }
  return Color.fromARGB(255, r.round(), g.round(), b.round());
}

/// One accent in, the two translucent stops of the fill gradient out.
({Color strong, Color weak}) tintStops(Color accent) =>
    (strong: accent.withValues(alpha: .62), weak: accent.withValues(alpha: .34));

Color? parseHex(String? hex) {
  if (hex == null) return null;
  var h = hex.trim().replaceFirst('#', '');
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  if (h.length != 6) return null;
  final v = int.tryParse(h, radix: 16);
  return v == null ? null : Color(0xFF000000 | v);
}

/// A Mushroom colour: one of its names (`red`, `deep-purple`) or a hex value.
Color? mushroomColor(String? v) => _mushroom[v?.trim()] ?? parseHex(v);

const _mushroom = {
  'primary': Color(0xFF03A9F4),
  'accent': Color(0xFFFF9800),
  'red': Color(0xFFF44336),
  'pink': Color(0xFFE91E63),
  'purple': Color(0xFF926BC7),
  'deep-purple': Color(0xFF6E41AB),
  'indigo': Color(0xFF3F51B5),
  'blue': Color(0xFF2196F3),
  'light-blue': Color(0xFF03A9F4),
  'cyan': Color(0xFF00BCD4),
  'teal': Color(0xFF009688),
  'green': Color(0xFF4CAF50),
  'light-green': Color(0xFF8BC34A),
  'lime': Color(0xFFCDDC39),
  'yellow': Color(0xFFFFEB3B),
  'amber': Color(0xFFFFC107),
  'orange': Color(0xFFFF9800),
  'deep-orange': Color(0xFFFF6F22),
  'brown': Color(0xFF795548),
  'light-grey': Color(0xFFBDBDBD),
  'grey': Color(0xFF9E9E9E),
  'dark-grey': Color(0xFF606060),
  'blue-grey': Color(0xFF607D8B),
  'black': Color(0xFF000000),
  'white': Color(0xFFFFFFFF),
  'disabled': Color(0xFF6F6F6F),
};
