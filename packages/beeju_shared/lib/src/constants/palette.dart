import 'dart:ui';

/// The BEEJU colour palette. Use these everywhere; derive tints by lerping.
class BeejuPalette {
  BeejuPalette._();

  static const forestGreen = Color(0xFF174B35);
  static const leafGreen = Color(0xFFA8E640);
  static const mint = Color(0xFFBCE8AA);
  static const seedBrown = Color(0xFF985A32);
  static const warmWood = Color(0xFFB97442);
  static const goldenLife = Color(0xFFFFC845);
  static const waterBlue = Color(0xFF65D6ED);
  static const deepWater = Color(0xFF167EAD);
  static const pollutionPurple = Color(0xFF653E78);
  static const dangerCoral = Color(0xFFFF655B);
  static const warmCream = Color(0xFFFFF5DA);
  static const nightForest = Color(0xFF102C24);

  /// Smog grey used for the polluted end of environmental lerps.
  static const smogGrey = Color(0xFF7C7684);

  /// Player scarf colours (P1..P4).
  static const playerColors = <Color>[
    Color(0xFFFFD23F), // P1 signature yellow scarf
    Color(0xFF4FB3E8),
    Color(0xFFA8E640),
    Color(0xFFB57BDB),
  ];

  /// Darken a colour for soft "ink" outlines (same hue, lower lightness).
  static Color ink(Color c, [double amount = 0.35]) {
    return Color.from(
      alpha: c.a,
      red: c.r * (1 - amount),
      green: c.g * (1 - amount),
      blue: c.b * (1 - amount),
    );
  }

  /// Lighten a colour towards white.
  static Color light(Color c, [double amount = 0.3]) =>
      Color.lerp(c, const Color(0xFFFFFFFF), amount)!;
}
