import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/widgets.dart';

/// Typography for the host. System fonts only (offline): a heavy rounded
/// display face and a clean humanist body face, both shipped with macOS.
class BeejuType {
  BeejuType._();

  static const display = 'Arial Rounded MT Bold';
  static const body = 'Avenir Next';

  static TextStyle title(double size, {Color color = BeejuPalette.warmCream}) =>
      TextStyle(
        fontFamily: display,
        fontSize: size,
        color: color,
        height: 1.0,
        letterSpacing: size * 0.02,
        shadows: const [
          Shadow(
            color: Color(0x99000000),
            offset: Offset(0, 3),
            blurRadius: 10,
          ),
        ],
      );

  static TextStyle label(
    double size, {
    Color color = BeejuPalette.warmCream,
    FontWeight weight = FontWeight.w600,
  }) => TextStyle(
    fontFamily: body,
    fontSize: size,
    color: color,
    fontWeight: weight,
    height: 1.2,
    shadows: const [
      Shadow(color: Color(0x88000000), offset: Offset(0, 2), blurRadius: 6),
    ],
  );
}
