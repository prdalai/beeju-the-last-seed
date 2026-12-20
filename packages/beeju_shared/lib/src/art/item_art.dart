import 'dart:math' as math;
import 'dart:ui';

import '../constants/palette.dart';
import '../models/waste.dart';

/// Procedural illustrations for collectibles, shared by game and controller
/// so the magnified item on the phone matches the one in the world.
///
/// All painters draw centred on the origin and fit inside a square of side
/// [size]. [t] is a time in seconds for subtle idle motion (glints, wobble).
/// Internally each item is designed in a 40×40 box and scaled.
class ItemArt {
  ItemArt._();

  static final Paint _f = Paint()..isAntiAlias = true;
  static final Paint _s = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  static void _fill(
    Canvas c,
    Path p,
    Color col, {
    Offset light = const Offset(-6, -8),
    double r = 26,
  }) {
    _f.shader = Gradient.radial(
      light,
      r,
      [BeejuPalette.light(col, 0.28), col, BeejuPalette.ink(col, 0.2)],
      const [0, 0.55, 1],
    );
    c.drawPath(p, _f);
    _f.shader = null;
    _s
      ..color = BeejuPalette.ink(col, 0.4)
      ..strokeWidth = 1.6;
    c.drawPath(p, _s);
  }

  static void _shadow(Canvas c, double w) {
    _f
      ..shader = null
      ..color = const Color(0x2A000000);
    c.drawOval(
      Rect.fromCenter(center: const Offset(0, 15), width: w, height: 7),
      _f,
    );
  }

  static void _sheen(Canvas c, Rect r) {
    _f
      ..shader = null
      ..color = const Color(0x55FFFFFF);
    c.drawOval(r, _f);
  }

  static Path _rr(double l, double t, double w, double h, double r) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(r)),
    );

  /// A waste item.
  static void paintWaste(
    Canvas canvas,
    WasteKind kind,
    double size, {
    double t = 0,
  }) {
    canvas.save();
    canvas.scale(size / 40);
    canvas.rotate(math.sin(t * 1.7 + kind.index) * 0.05);
    switch (kind) {
      case WasteKind.bananaPeel:
        _shadow(canvas, 28);
        for (final a in const [-0.9, 0.0, 0.9]) {
          canvas.save();
          canvas.rotate(a);
          final p = Path()
            ..moveTo(-3, 4)
            ..quadraticBezierTo(-6, -8, 0, -15)
            ..quadraticBezierTo(5, -8, 3, 4)
            ..close();
          _fill(
            canvas,
            p,
            const Color(0xFFF2D04A),
            light: const Offset(-2, -10),
            r: 16,
          );
          canvas.restore();
        }
        _f.color = const Color(0xFF6B4A1E);
        canvas.drawCircle(const Offset(0, 5), 3, _f);
        _f.color = const Color(0x664A3010);
        canvas.drawCircle(const Offset(5, -6), 1.4, _f);
        canvas.drawCircle(const Offset(-6, -4), 1.2, _f);
      case WasteKind.appleCore:
        _shadow(canvas, 18);
        final p = Path()
          ..moveTo(-7, -12)
          ..quadraticBezierTo(0, -9, 7, -12)
          ..quadraticBezierTo(3, -4, 4, 0)
          ..quadraticBezierTo(3, 6, 7, 12)
          ..quadraticBezierTo(0, 9, -7, 12)
          ..quadraticBezierTo(-3, 6, -4, 0)
          ..quadraticBezierTo(-3, -4, -7, -12)
          ..close();
        _fill(canvas, p, const Color(0xFFF3E3B0));
        _f.color = const Color(0xFFD9463B);
        canvas.drawOval(const Rect.fromLTWH(-8, -15, 16, 5), _f);
        canvas.drawOval(const Rect.fromLTWH(-8, 10, 16, 5), _f);
        _f.color = const Color(0xFF3A2210);
        canvas.drawOval(const Rect.fromLTWH(-1.5, -3, 3, 4), _f);
        _s
          ..color = const Color(0xFF5A3A1A)
          ..strokeWidth = 1.8;
        canvas.drawLine(const Offset(0, -15), const Offset(2, -19), _s);
      case WasteKind.vegScraps:
        _shadow(canvas, 30);
        _fill(
          canvas,
          Path()..addOval(const Rect.fromLTWH(-14, -4, 14, 12)),
          const Color(0xFF7FB94A),
        );
        _fill(
          canvas,
          Path()..addOval(const Rect.fromLTWH(-2, -8, 15, 11)),
          const Color(0xFFE9853A),
        );
        final leaf = Path()
          ..moveTo(-4, 8)
          ..quadraticBezierTo(4, -2, 12, 6)
          ..quadraticBezierTo(4, 12, -4, 8)
          ..close();
        _fill(canvas, leaf, const Color(0xFF4E9A3A));
        _fill(
          canvas,
          Path()..addOval(const Rect.fromLTWH(-8, -12, 8, 8)),
          const Color(0xFFB0476A),
        );
      case WasteKind.teaLeaves:
        _shadow(canvas, 24);
        final bag = _rr(-9, -9, 18, 18, 4);
        _fill(canvas, bag, const Color(0xFFE7D7B0));
        _f.color = const Color(0xFF6B4524);
        for (final o in const [
          Offset(-4, -2),
          Offset(2, 2),
          Offset(4, -4),
          Offset(-2, 4),
          Offset(0, -1),
        ]) {
          canvas.drawCircle(o, 1.6, _f);
        }
        _s
          ..color = const Color(0xFFBFA77A)
          ..strokeWidth = 1;
        canvas.drawLine(const Offset(0, -9), const Offset(6, -16), _s);
        _fill(canvas, _rr(4, -19, 7, 5, 1), const Color(0xFFD9463B));
      case WasteKind.leftoverFood:
        _shadow(canvas, 32);
        final leafPlate = Path()
          ..moveTo(-16, 2)
          ..quadraticBezierTo(0, -12, 16, 2)
          ..quadraticBezierTo(0, 12, -16, 2)
          ..close();
        _fill(canvas, leafPlate, const Color(0xFF3E8E45));
        _fill(
          canvas,
          Path()..addOval(const Rect.fromLTWH(-9, -5, 11, 8)),
          const Color(0xFFF5EBD0),
        );
        _fill(
          canvas,
          Path()..addOval(const Rect.fromLTWH(0, -4, 9, 7)),
          const Color(0xFFE0A33A),
        );
      case WasteKind.plasticBottle:
        _shadow(canvas, 18);
        final b = Path()
          ..moveTo(-3, -16)
          ..lineTo(3, -16)
          ..lineTo(3, -12)
          ..quadraticBezierTo(8, -9, 8, -3)
          ..lineTo(8, 13)
          ..quadraticBezierTo(8, 16, 4, 16)
          ..lineTo(-4, 16)
          ..quadraticBezierTo(-8, 16, -8, 13)
          ..lineTo(-8, -3)
          ..quadraticBezierTo(-8, -9, -3, -12)
          ..close();
        _fill(canvas, b, const Color(0xFF9FD8E6));
        _fill(canvas, _rr(-3.5, -19, 7, 4, 1.2), const Color(0xFF2E7FC0));
        _fill(canvas, _rr(-8, 0, 16, 7, 0), const Color(0xFF5DBB4A));
        _sheen(canvas, const Rect.fromLTWH(-6, -6, 3, 16));
      case WasteKind.cardboard:
        _shadow(canvas, 32);
        final top = Path()
          ..moveTo(-14, -4)
          ..lineTo(0, -11)
          ..lineTo(14, -4)
          ..lineTo(0, 3)
          ..close();
        final left = Path()
          ..moveTo(-14, -4)
          ..lineTo(0, 3)
          ..lineTo(0, 15)
          ..lineTo(-14, 8)
          ..close();
        final right = Path()
          ..moveTo(14, -4)
          ..lineTo(0, 3)
          ..lineTo(0, 15)
          ..lineTo(14, 8)
          ..close();
        _fill(canvas, left, const Color(0xFFB98552));
        _fill(canvas, right, const Color(0xFF9C6C3E));
        _fill(canvas, top, const Color(0xFFD4A26A));
        _s
          ..color = const Color(0xFFE8D2A8)
          ..strokeWidth = 2;
        canvas.drawLine(const Offset(-7, -7.5), const Offset(7, -0.5), _s);
      case WasteKind.newspaper:
        _shadow(canvas, 30);
        canvas.rotate(-0.2);
        _fill(canvas, _rr(-14, -10, 28, 20, 2), const Color(0xFFEDE7D6));
        _f.color = const Color(0xFF8A8478);
        canvas.drawRect(const Rect.fromLTWH(-11, -7, 22, 3), _f);
        for (var i = 0; i < 4; i++) {
          canvas.drawRect(Rect.fromLTWH(-11, -1.5 + i * 3.2, 10, 1.2), _f);
          canvas.drawRect(Rect.fromLTWH(1, -1.5 + i * 3.2, 10, 1.2), _f);
        }
      case WasteKind.metalCan:
        _shadow(canvas, 20);
        final body = _rr(-8, -12, 16, 25, 3);
        _f.shader = Gradient.linear(
          const Offset(-8, 0),
          const Offset(8, 0),
          [
            const Color(0xFF8E979E),
            const Color(0xFFE6ECEF),
            const Color(0xFF9AA3AA),
            const Color(0xFF6E777E),
          ],
          const [0, 0.3, 0.7, 1],
        );
        canvas.drawPath(body, _f);
        _f.shader = null;
        _s
          ..color = const Color(0xFF4E565C)
          ..strokeWidth = 1.5;
        canvas.drawPath(body, _s);
        _f.color = const Color(0xFFD9463B);
        canvas.drawRect(const Rect.fromLTWH(-8, -4, 16, 9), _f);
        _f.color = const Color(0xFFC9D1D6);
        canvas.drawOval(const Rect.fromLTWH(-8, -15, 16, 6), _f);
        canvas.drawOval(const Rect.fromLTWH(-8, -15, 16, 6), _s);
      case WasteKind.packaging:
        _shadow(canvas, 30);
        final p = Path()
          ..moveTo(-13, -10)
          ..lineTo(-9, -13)
          ..lineTo(-5, -10)
          ..lineTo(0, -13)
          ..lineTo(5, -10)
          ..lineTo(9, -13)
          ..lineTo(13, -10)
          ..lineTo(12, 12)
          ..lineTo(-12, 12)
          ..close();
        _fill(canvas, p, const Color(0xFFE9B23C));
        _fill(
          canvas,
          Path()..addOval(const Rect.fromLTWH(-6, -5, 12, 10)),
          const Color(0xFFD9463B),
        );
        _sheen(canvas, const Rect.fromLTWH(-10, -8, 4, 14));
      case WasteKind.battery:
        _shadow(canvas, 18);
        canvas.rotate(0.35);
        _fill(canvas, _rr(-6, -13, 12, 26, 3), const Color(0xFF2C2C34));
        _fill(canvas, _rr(-6, -13, 12, 9, 3), const Color(0xFFE88B2E));
        _fill(canvas, _rr(-2.5, -16, 5, 3, 1), const Color(0xFFB8BEC4));
        _bolt(canvas, const Offset(0, 4), 5, const Color(0xFFFFC845));
      case WasteKind.brokenPhone:
        _shadow(canvas, 22);
        canvas.rotate(-0.15);
        _fill(canvas, _rr(-8, -14, 16, 28, 3), const Color(0xFF3A3F4A));
        _f.color = const Color(0xFF6A8CA8);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-6, -11, 12, 21),
            const Radius.circular(1.5),
          ),
          _f,
        );
        _s
          ..color = const Color(0xE0FFFFFF)
          ..strokeWidth = 1;
        canvas.drawLine(const Offset(-5, -9), const Offset(1, -2), _s);
        canvas.drawLine(const Offset(1, -2), const Offset(-2, 5), _s);
        canvas.drawLine(const Offset(1, -2), const Offset(5, 2), _s);
      case WasteKind.bulb:
        _shadow(canvas, 16);
        final glass = Path()..addOval(const Rect.fromLTWH(-9, -15, 18, 18));
        _f.color = const Color(0xFFE8EEF0);
        canvas.drawPath(glass, _f);
        _s
          ..color = const Color(0xFF8A969C)
          ..strokeWidth = 1.5;
        canvas.drawPath(glass, _s);
        _s
          ..color = const Color(0xFF6A5A4A)
          ..strokeWidth = 1.1;
        canvas.drawLine(const Offset(-3, 2), const Offset(-2, -7), _s);
        canvas.drawLine(const Offset(3, 2), const Offset(2, -7), _s);
        canvas.drawLine(const Offset(-2, -7), const Offset(2, -7), _s);
        _fill(canvas, _rr(-5, 2, 10, 10, 1.5), const Color(0xFFA9B0B6));
        _sheen(canvas, const Rect.fromLTWH(-6, -12, 4, 6));
      case WasteKind.sanitaryPad:
      case WasteKind.diaper:
        _shadow(canvas, 28);
        final isPad = kind == WasteKind.sanitaryPad;
        final col = isPad ? const Color(0xFFF2C6D6) : const Color(0xFFDCD6F2);
        final p = Path()
          ..moveTo(-13, -7)
          ..quadraticBezierTo(0, -12, 13, -7)
          ..lineTo(12, 8)
          ..quadraticBezierTo(0, 13, -12, 8)
          ..close();
        _fill(canvas, p, col);
        // Wrap tape across — always wrapped, never shown open.
        _f.color = const Color(0xFF9A7BC4);
        canvas.drawRect(const Rect.fromLTWH(-3, -10, 6, 21), _f);
        _s
          ..color = BeejuPalette.ink(col, 0.3)
          ..strokeWidth = 1;
        canvas.drawLine(const Offset(-10, -3), const Offset(-6, 5), _s);
        canvas.drawLine(const Offset(10, -3), const Offset(6, 5), _s);
    }
    canvas.restore();
  }

  static void _bolt(Canvas c, Offset o, double s, Color col) {
    final p = Path()
      ..moveTo(o.dx + s * 0.2, o.dy - s)
      ..lineTo(o.dx - s * 0.5, o.dy + s * 0.1)
      ..lineTo(o.dx, o.dy + s * 0.1)
      ..lineTo(o.dx - s * 0.2, o.dy + s)
      ..lineTo(o.dx + s * 0.5, o.dy - s * 0.1)
      ..lineTo(o.dx, o.dy - s * 0.1)
      ..close();
    _f
      ..shader = null
      ..color = col;
    c.drawPath(p, _f);
  }

  /// The icon for a disposal destination (shape + glyph, readable without
  /// colour). Wet = rounded leaf drop, Dry = rounded square with recycle
  /// arrows, Special = triangle with bolt, Sanitary = diamond with wrap.
  static void paintBinIcon(Canvas canvas, WasteBin bin, double size) {
    canvas.save();
    canvas.scale(size / 40);
    final col = binColor(bin);
    switch (bin) {
      case WasteBin.wet:
        final p = Path()
          ..moveTo(0, -16)
          ..quadraticBezierTo(15, 0, 10, 10)
          ..quadraticBezierTo(0, 19, -10, 10)
          ..quadraticBezierTo(-15, 0, 0, -16)
          ..close();
        _fill(canvas, p, col);
        _s
          ..color = const Color(0xE0FFFFFF)
          ..strokeWidth = 2;
        canvas.drawLine(const Offset(0, 12), const Offset(0, -6), _s);
        canvas.drawLine(const Offset(0, 4), const Offset(5, -1), _s);
        canvas.drawLine(const Offset(0, 0), const Offset(-5, -5), _s);
      case WasteBin.dry:
        _fill(canvas, _rr(-15, -15, 30, 30, 8), col);
        _s
          ..color = const Color(0xF0FFFFFF)
          ..strokeWidth = 2.4;
        for (var i = 0; i < 3; i++) {
          canvas.save();
          canvas.rotate(i * math.pi * 2 / 3);
          canvas.drawArc(
            Rect.fromCircle(center: Offset.zero, radius: 8.5),
            -1.3,
            1.5,
            false,
            _s,
          );
          final tip = Offset(math.cos(0.2) * 8.5, math.sin(0.2) * 8.5);
          canvas.drawLine(tip, tip + const Offset(-4, -1), _s);
          canvas.drawLine(tip, tip + const Offset(0, -4), _s);
          canvas.restore();
        }
      case WasteBin.special:
        final p = Path()
          ..moveTo(0, -16)
          ..lineTo(16, 13)
          ..lineTo(-16, 13)
          ..close();
        _fill(canvas, p, col);
        _bolt(canvas, const Offset(0, 4), 7.5, const Color(0xFFFFF5DA));
      case WasteBin.sanitary:
        final p = Path()
          ..moveTo(0, -17)
          ..lineTo(16, 0)
          ..lineTo(0, 17)
          ..lineTo(-16, 0)
          ..close();
        _fill(canvas, p, col);
        _f.color = const Color(0xF0FFFFFF);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-7, -5, 14, 10),
            const Radius.circular(3),
          ),
          _f,
        );
        _f.color = col;
        canvas.drawRect(const Rect.fromLTWH(-1.6, -5, 3.2, 10), _f);
    }
    canvas.restore();
  }

  /// Accent colour for a destination (always paired with icon + label).
  static Color binColor(WasteBin bin) => switch (bin) {
    WasteBin.wet => const Color(0xFF5DBB4A),
    WasteBin.dry => const Color(0xFF3E9BD6),
    WasteBin.special => BeejuPalette.dangerCoral,
    WasteBin.sanitary => const Color(0xFF9A7BC4),
  };

  static Path _seedPath() => Path()
    ..moveTo(0, -13)
    ..cubicTo(9, -12, 10, 8, 0, 12)
    ..cubicTo(-10, 8, -9, -12, 0, -13)
    ..close();

  /// A glowing golden seed. [glow] 0..1, [crack] 0..1 (sprouting).
  static void paintSeed(
    Canvas canvas,
    double size, {
    double glow = 1,
    double crack = 0,
    double t = 0,
  }) {
    canvas.save();
    canvas.scale(size / 40);
    final pulse = 0.5 + 0.5 * math.sin(t * 4);
    if (glow > 0) {
      final r = 20 + pulse * 3;
      _f.shader = Gradient.radial(Offset.zero, r, [
        BeejuPalette.goldenLife.withValues(alpha: 0.55 * glow),
        BeejuPalette.goldenLife.withValues(alpha: 0),
      ]);
      canvas.drawCircle(Offset.zero, r, _f);
      _f.shader = null;
    }
    canvas.rotate(0.35);
    final p = _seedPath();
    _f.shader = Gradient.radial(
      const Offset(-4, -6),
      18,
      [
        const Color(0xFFFFE7A0),
        Color.lerp(
          BeejuPalette.seedBrown,
          BeejuPalette.goldenLife,
          0.5 + 0.5 * glow,
        )!,
        BeejuPalette.seedBrown,
      ],
      const [0, 0.5, 1],
    );
    canvas.drawPath(p, _f);
    _f.shader = null;
    _s
      ..color = BeejuPalette.ink(BeejuPalette.seedBrown, 0.35)
      ..strokeWidth = 1.5;
    canvas.drawPath(p, _s);
    _s
      ..color = BeejuPalette.ink(
        BeejuPalette.seedBrown,
        0.1,
      ).withValues(alpha: 0.6)
      ..strokeWidth = 1.1;
    canvas.drawArc(const Rect.fromLTWH(-6, -12, 12, 24), 1.8, 2.4, false, _s);
    _sheen(canvas, const Rect.fromLTWH(-5, -9, 4, 6));
    if (crack > 0) {
      _s
        ..color = BeejuPalette.goldenLife
        ..strokeWidth = 2;
      final c = Path()
        ..moveTo(-6, -2)
        ..lineTo(-2, 1)
        ..lineTo(1, -3)
        ..lineTo(5 * crack, 0);
      canvas.drawPath(c, _s);
      _s
        ..color = const Color(0xFF4F9A2E)
        ..strokeWidth = 2;
      canvas.drawLine(const Offset(0, -12), Offset(0, -12 - 9 * crack), _s);
      _f.color = BeejuPalette.leafGreen;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(-3, -12 - 9 * crack),
          width: 6 * crack,
          height: 3.5 * crack,
        ),
        _f,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(3, -12 - 9 * crack),
          width: 6 * crack,
          height: 3.5 * crack,
        ),
        _f,
      );
    }
    canvas.restore();
  }

  /// Beeju's golden seed-shaped heart, [pulse] 0..1.
  static void paintHeart(
    Canvas canvas,
    double size, {
    double pulse = 0,
    double t = 0,
  }) {
    canvas.save();
    canvas.scale(size / 40 * (1 + pulse * 0.12));
    final r = 19 + pulse * 4;
    _f.shader = Gradient.radial(Offset.zero, r, [
      BeejuPalette.goldenLife.withValues(alpha: 0.5 + 0.3 * pulse),
      BeejuPalette.goldenLife.withValues(alpha: 0),
    ]);
    canvas.drawCircle(Offset.zero, r, _f);
    _f.shader = null;
    final p = Path()
      ..moveTo(0, 12)
      ..cubicTo(-16, 1, -9, -15, 0, -6)
      ..cubicTo(9, -15, 16, 1, 0, 12)
      ..close();
    _fill(
      canvas,
      p,
      BeejuPalette.goldenLife,
      light: const Offset(-5, -7),
      r: 18,
    );
    _s
      ..color = const Color(0xFF4F9A2E)
      ..strokeWidth = 1.8;
    canvas.drawLine(const Offset(0, -6), const Offset(1, -12), _s);
    _f.color = BeejuPalette.leafGreen;
    canvas.drawOval(const Rect.fromLTWH(1, -15, 7, 4), _f);
    _sheen(canvas, const Rect.fromLTWH(-8, -6, 5, 4));
    canvas.restore();
  }

  /// A compost bag pickup (phase 2).
  static void paintCompost(Canvas canvas, double size, {double t = 0}) {
    canvas.save();
    canvas.scale(size / 40);
    _shadow(canvas, 30);
    final p = Path()
      ..moveTo(-12, -10)
      ..quadraticBezierTo(0, -14, 12, -10)
      ..quadraticBezierTo(15, 4, 12, 13)
      ..quadraticBezierTo(0, 16, -12, 13)
      ..quadraticBezierTo(-15, 4, -12, -10)
      ..close();
    _fill(canvas, p, const Color(0xFFC9A46A));
    _f.color = const Color(0xFF4A2F1A);
    canvas.drawOval(const Rect.fromLTWH(-9, -14, 18, 6), _f);
    final leaf = Path()
      ..moveTo(0, 6)
      ..quadraticBezierTo(-7, 0, 0, -5)
      ..quadraticBezierTo(7, 0, 0, 6)
      ..close();
    _f.color = const Color(0xFF4E9A3A);
    canvas.drawPath(leaf, _f);
    canvas.restore();
  }
}
