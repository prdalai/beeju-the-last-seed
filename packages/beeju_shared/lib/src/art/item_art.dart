import 'dart:ui';

import '../constants/palette.dart';
import '../models/waste.dart';

/// Procedural illustrations for collectibles, shared by game and controller
/// so the magnified item on the phone matches the one in the world.
///
/// All painters draw centred on the origin and fit inside a square of side
/// [size]. [t] is a time in seconds for subtle idle motion (glints, wobble).
class ItemArt {
  ItemArt._();

  /// A waste item.
  static void paintWaste(Canvas canvas, WasteKind kind, double size, {double t = 0}) {
    canvas.drawCircle(
      Offset.zero,
      size * 0.4,
      Paint()..color = BeejuPalette.smogGrey,
    );
  }

  /// The icon for a disposal destination (shape + glyph, readable without
  /// colour). Wet = rounded leaf drop, Dry = rounded square with recycle
  /// arrows, Special = triangle with bolt, Sanitary = diamond with wrap.
  static void paintBinIcon(Canvas canvas, WasteBin bin, double size) {
    canvas.drawCircle(Offset.zero, size * 0.4, Paint()..color = binColor(bin));
  }

  /// Accent colour for a destination (always paired with icon + label).
  static Color binColor(WasteBin bin) => switch (bin) {
        WasteBin.wet => const Color(0xFF5DBB4A),
        WasteBin.dry => const Color(0xFF3E9BD6),
        WasteBin.special => BeejuPalette.dangerCoral,
        WasteBin.sanitary => const Color(0xFF9A7BC4),
      };

  /// A glowing golden seed. [glow] 0..1, [crack] 0..1 (sprouting).
  static void paintSeed(Canvas canvas, double size, {double glow = 1, double crack = 0, double t = 0}) {
    canvas.drawCircle(Offset.zero, size * 0.3, Paint()..color = BeejuPalette.goldenLife);
  }

  /// Beeju's golden seed-shaped heart, [pulse] 0..1.
  static void paintHeart(Canvas canvas, double size, {double pulse = 0, double t = 0}) {
    canvas.drawCircle(Offset.zero, size * 0.3, Paint()..color = BeejuPalette.goldenLife);
  }

  /// A compost bag pickup (phase 2).
  static void paintCompost(Canvas canvas, double size, {double t = 0}) {
    canvas.drawCircle(Offset.zero, size * 0.35, Paint()..color = BeejuPalette.seedBrown);
  }
}
