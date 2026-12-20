import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/widgets.dart';

/// Typography + colours for the controller. System font, heavy weights,
/// warm cream on deep forest.
class BeejuText {
  BeejuText._();

  static const cream = BeejuPalette.warmCream;
  static const gold = BeejuPalette.goldenLife;

  static const title = TextStyle(
    fontSize: 44,
    fontWeight: FontWeight.w900,
    color: cream,
    letterSpacing: 6,
    height: 1.0,
  );
  static const headline = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w900,
    color: cream,
    height: 1.15,
    letterSpacing: 0.4,
  );
  static const prompt = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w800,
    color: cream,
    height: 1.2,
  );
  static const body = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w600,
    color: Color(0xCCFFF5DA),
    height: 1.35,
  );
  static const label = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w800,
    color: cream,
    letterSpacing: 1.2,
  );
  static const small = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: Color(0x99FFF5DA),
    letterSpacing: 0.6,
  );
  static const hud = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w900,
    color: cream,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

/// Lightweight shadow behind text drawn over busy backgrounds.
const kTextGlow = [
  Shadow(color: Color(0x99000000), blurRadius: 12, offset: Offset(0, 2)),
];
