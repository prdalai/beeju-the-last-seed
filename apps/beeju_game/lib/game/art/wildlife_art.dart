import 'dart:math' as math;
import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';

double _c01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Small living details that return as the ecosystem recovers.
/// All centred at origin; [flap]/[sway] are phases in radians.
class WildlifeArt {
  WildlifeArt._();

  static final Paint _p = Paint()..isAntiAlias = true;
  static final Paint _s = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final Path _path = Path();

  static void _fill(Canvas canvas, Path path, Color c) {
    _p
      ..shader = null
      ..color = c;
    canvas.drawPath(path, _p);
  }

  /// Bird in flight, ~28 wide. Seen from slightly above, flying towards +x
  /// (mirror with `canvas.scale(-1, 1)` to fly left).
  static void paintBird(
    Canvas canvas,
    double flap, {
    Color color = const Color(0xFF3B3A4A),
  }) {
    final c = math.cos(flap);
    final span = 12.5 * (0.45 + 0.55 * (0.5 + 0.5 * c));
    final sweep = -3 - 2 * (0.5 - 0.5 * c);
    final dark = BeejuPalette.ink(color, 0.3);
    final light = BeejuPalette.light(color, 0.35);

    void wing(double side, Color col) {
      final tip = Offset(sweep - 2, side * span);
      _path
        ..reset()
        ..moveTo(3, side * 1.5)
        ..quadraticBezierTo(2, side * span * 0.6, tip.dx + 1.5, tip.dy)
        ..lineTo(tip.dx - 1.2, tip.dy - side * 0.8)
        ..lineTo(sweep - 3.5, side * span * 0.72)
        ..lineTo(sweep - 2.4, side * span * 0.6)
        ..lineTo(sweep - 4, side * span * 0.42)
        ..lineTo(sweep - 2.6, side * span * 0.3)
        ..quadraticBezierTo(-4, side * 2, -3, side * 1.2)
        ..close();
      _fill(canvas, _path, col);
      _p.color = const Color(0xFFF4F1EA).withValues(alpha: 0.9);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(sweep * 0.5, side * span * 0.68),
          width: 3.2,
          height: 2.4,
        ),
        _p,
      );
    }

    _p
      ..shader = null
      ..color = const Color(0x22000000);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(-1, 9), width: 16, height: 4),
      _p,
    );

    wing(-1, c > 0 ? color : dark);
    _path
      ..reset()
      ..moveTo(-6, -1.4)
      ..lineTo(-12.5, -3.2)
      ..lineTo(-13, 0)
      ..lineTo(-12.5, 3.2)
      ..lineTo(-6, 1.4)
      ..close();
    _fill(canvas, _path, dark);
    _p.color = dark;
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(-0.5, 0.6), width: 15, height: 7),
      _p,
    );
    _p.color = color;
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(-0.5, 0), width: 14, height: 6.4),
      _p,
    );
    _p.color = light.withValues(alpha: 0.8);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(-1.5, -1.2), width: 8, height: 2.4),
      _p,
    );
    _p.color = BeejuPalette.ink(color, 0.45);
    canvas.drawCircle(const Offset(7, 0), 3.6, _p);
    _p.color = const Color(0xFFF2C230);
    canvas.drawCircle(const Offset(8, -1.4), 1.2, _p);
    _path
      ..reset()
      ..moveTo(9.8, -1.3)
      ..lineTo(13.4, 0)
      ..lineTo(9.8, 1.3)
      ..close();
    _fill(canvas, _path, const Color(0xFFF2C230));
    _p.color = const Color(0xFF14121A);
    canvas.drawCircle(const Offset(8.2, -1.4), 0.55, _p);
    wing(1, c > 0 ? light : color);
  }

  /// Butterfly, ~18 wide.
  static void paintButterfly(Canvas canvas, double flap, Color color) {
    final open = 0.2 + 0.8 * (0.5 + 0.5 * math.cos(flap));
    final edge = BeejuPalette.ink(color, 0.45);
    final hind = Color.lerp(color, BeejuPalette.warmCream, 0.25)!;
    _p
      ..shader = null
      ..color = const Color(0x1F000000);
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(0, 10),
        width: 14 * open + 3,
        height: 3,
      ),
      _p,
    );
    for (final side in const [-1.0, 1.0]) {
      canvas.save();
      canvas.scale(side * open, 1);
      _path
        ..reset()
        ..moveTo(0.6, -0.8)
        ..cubicTo(3, -7.5, 8.5, -8.2, 9.2, -5)
        ..cubicTo(9.6, -2.4, 6, -0.4, 0.8, 0.4)
        ..close();
      _fill(canvas, _path, edge);
      canvas.save();
      canvas.translate(-0.4, 0.4);
      canvas.scale(0.86);
      _fill(canvas, _path, color);
      canvas.restore();
      _path
        ..reset()
        ..moveTo(0.6, 0.6)
        ..cubicTo(6.5, 0.6, 7.8, 4.2, 6, 6.4)
        ..cubicTo(4, 8, 1.4, 5, 0.6, 2)
        ..close();
      _fill(canvas, _path, edge);
      canvas.save();
      canvas.translate(0.1, 0.3);
      canvas.scale(0.85);
      _fill(canvas, _path, hind);
      canvas.restore();
      _p.color = const Color(0xFFFFFFFF).withValues(alpha: 0.9);
      canvas.drawCircle(const Offset(7.4, -5), 0.9, _p);
      canvas.drawCircle(const Offset(5.6, -5.8), 0.6, _p);
      _p.color = edge;
      canvas.drawCircle(const Offset(4.2, 3.6), 0.9, _p);
      canvas.restore();
    }
    _p.color = const Color(0xFF2A2430);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 0.6), width: 1.8, height: 8),
      _p,
    );
    _s
      ..shader = null
      ..strokeWidth = 0.6
      ..color = const Color(0xFF2A2430);
    canvas.drawLine(const Offset(0, -3), const Offset(-2, -6.5), _s);
    canvas.drawLine(const Offset(0, -3), const Offset(2, -6.5), _s);
    canvas.drawCircle(const Offset(-2, -6.5), 0.6, _p);
    canvas.drawCircle(const Offset(2, -6.5), 0.6, _p);
  }

  /// Flower on the ground, [open] 0 (bud) .. 1 (open). [variant] picks
  /// marigold / hibiscus / small white jasmine-like flowers.
  static void paintFlower(
    Canvas canvas,
    int variant,
    double open,
    double sway,
  ) {
    final o = _c01(open);
    final v = variant.abs() % 3;
    _p
      ..shader = null
      ..color = const Color(0x2A000000);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(1, 1), width: 18, height: 5.4),
      _p,
    );
    canvas.save();
    canvas.rotate(math.sin(sway) * 0.12);
    switch (v) {
      case 0:
        _marigold(canvas, o, sway);
      case 1:
        _hibiscus(canvas, o, sway);
      default:
        _jasmine(canvas, o, sway);
    }
    canvas.restore();
  }

  static const _stem = Color(0xFF4E8A34);
  static const _leaf = Color(0xFF5E9E3A);
  static const _leafLight = Color(0xFF8CC85A);

  static void _leafShape(
    Canvas canvas,
    Offset at,
    double ang,
    double len, {
    Color color = _leaf,
  }) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(ang);
    _path
      ..reset()
      ..moveTo(0, 0)
      ..quadraticBezierTo(len * 0.45, -len * 0.42, len, 0)
      ..quadraticBezierTo(len * 0.45, len * 0.42, 0, 0)
      ..close();
    _fill(canvas, _path, BeejuPalette.ink(color, 0.3));
    canvas.translate(-0.3, -0.4);
    _fill(canvas, _path, color);
    _path
      ..reset()
      ..moveTo(len * 0.1, -len * 0.04)
      ..quadraticBezierTo(len * 0.45, -len * 0.36, len * 0.9, -len * 0.04)
      ..close();
    _fill(canvas, _path, _leafLight.withValues(alpha: 0.7));
    canvas.restore();
  }

  static void _stemTo(Canvas canvas, Offset top, double w) {
    _s
      ..shader = null
      ..strokeWidth = w + 1
      ..color = BeejuPalette.ink(_stem, 0.3);
    canvas.drawLine(Offset.zero, top, _s);
    _s
      ..strokeWidth = w
      ..color = _stem;
    canvas.drawLine(Offset.zero, top, _s);
  }

  static void _marigold(Canvas canvas, double o, double sway) {
    final head = Offset(math.sin(sway * 1.3) * 0.8, -20);
    _stemTo(canvas, head, 1.6);
    _leafShape(canvas, const Offset(0, -6), -2.4, 9);
    _leafShape(canvas, const Offset(0, -9), -0.7, 8);
    final r = _lerp(3, 8, o);
    canvas.save();
    canvas.translate(head.dx, head.dy);
    _p
      ..shader = null
      ..color = const Color(0xFF3E7A2C);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 2.4), width: 6.5, height: 5),
      _p,
    );
    if (o < 0.15) {
      _p.color = const Color(0xFFFF9A1F);
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(0, -1), width: 4, height: 4.6),
        _p,
      );
      canvas.restore();
      return;
    }
    const rings = [
      (Color(0xFFC8540E), 1.0, 12),
      (Color(0xFFF07A18), 0.78, 11),
      (Color(0xFFFF9E22), 0.56, 9),
      (Color(0xFFFFC23A), 0.34, 7),
    ];
    var k = 0;
    for (final (col, f, n) in rings) {
      final rr = r * f;
      for (var i = 0; i < n; i++) {
        final a = i * 2 * math.pi / n + k * 0.3;
        final pos = Offset(
          math.cos(a) * rr * 0.7,
          math.sin(a) * rr * 0.62 - k * 0.5,
        );
        _p.color = i.isEven ? col : BeejuPalette.light(col, 0.08);
        canvas.drawCircle(pos, rr * 0.42 + 0.6, _p);
      }
      k++;
    }
    _p.color = const Color(0xFFFFD866);
    canvas.drawCircle(Offset(-r * 0.12, -r * 0.3), r * 0.18, _p);
    canvas.restore();
  }

  static void _hibiscus(Canvas canvas, double o, double sway) {
    final head = Offset(2 + math.sin(sway * 1.2) * 0.6, -18);
    _stemTo(canvas, head, 1.5);
    _leafShape(
      canvas,
      const Offset(0, -5),
      -2.6,
      10,
      color: const Color(0xFF3F8436),
    );
    _leafShape(
      canvas,
      const Offset(1, -10),
      -0.5,
      9,
      color: const Color(0xFF3F8436),
    );
    canvas.save();
    canvas.translate(head.dx, head.dy);
    const red = Color(0xFFE2333F);
    const deep = Color(0xFF8C1424);
    if (o < 0.2) {
      _path
        ..reset()
        ..moveTo(-2.2, 1)
        ..quadraticBezierTo(-2.5, -6, 0.5, -9)
        ..quadraticBezierTo(2.6, -5, 2.2, 1)
        ..close();
      _fill(canvas, _path, red);
      _p.color = const Color(0xFF3E7A2C);
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(0, 1.2), width: 5.6, height: 3.6),
        _p,
      );
      canvas.restore();
      return;
    }
    final r = _lerp(5, 10, o);
    for (var i = 0; i < 5; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / 5 + 0.2;
      canvas.save();
      canvas.rotate(a);
      canvas.scale(1, 0.85);
      _path
        ..reset()
        ..moveTo(0, 0)
        ..cubicTo(r * 0.3, -r * 0.55, r * 1.1, -r * 0.55, r * 1.05, 0)
        ..cubicTo(r * 1.1, r * 0.55, r * 0.3, r * 0.55, 0, 0)
        ..close();
      _fill(canvas, _path, BeejuPalette.ink(red, 0.25));
      canvas.translate(-0.3, -0.3);
      _fill(canvas, _path, red);
      _path
        ..reset()
        ..moveTo(r * 0.2, -r * 0.1)
        ..quadraticBezierTo(r * 0.6, -r * 0.42, r * 0.95, -r * 0.1)
        ..close();
      _fill(canvas, _path, const Color(0xFFFF6F78).withValues(alpha: 0.7));
      canvas.restore();
    }
    _p
      ..shader = null
      ..color = deep;
    canvas.drawCircle(Offset.zero, r * 0.32, _p);
    final tip = Offset(r * 0.5, -r * 0.85);
    _s
      ..strokeWidth = 1.2
      ..color = const Color(0xFFF4E0A0);
    canvas.drawLine(Offset.zero, tip, _s);
    _p.color = const Color(0xFFFFC23A);
    canvas.drawCircle(tip, 1.3, _p);
    canvas.restore();
  }

  static void _jasmine(Canvas canvas, double o, double sway) {
    const dark = Color(0xFF2F6E34);
    const mid = Color(0xFF468A3E);
    const blobs = [
      (Offset(-5, -6), 6.0, dark),
      (Offset(5, -6), 6.0, dark),
      (Offset(0, -10), 7.0, mid),
      (Offset(-4, -3), 5.0, mid),
      (Offset(4, -3), 5.0, mid),
    ];
    for (final (c, r, col) in blobs) {
      _p
        ..shader = null
        ..color = BeejuPalette.ink(col, 0.3);
      canvas.drawCircle(c + const Offset(0.5, 0.7), r, _p);
    }
    for (final (c, r, col) in blobs) {
      _p.color = col;
      canvas.drawCircle(c, r, _p);
      _p.color = _leafLight.withValues(alpha: 0.35);
      canvas.drawCircle(c + Offset(-r * 0.3, -r * 0.35), r * 0.45, _p);
    }
    const spots = [
      Offset(-5, -10),
      Offset(3, -13),
      Offset(6, -6),
      Offset(-2, -5),
      Offset(0, -16),
    ];
    for (var i = 0; i < spots.length; i++) {
      final s = spots[i] + Offset(math.sin(sway + i) * 0.5, 0);
      final local = _c01(o * 1.4 - i * 0.1);
      if (local < 0.25) {
        _p.color = const Color(0xFFFFF6F0);
        canvas.drawOval(
          Rect.fromCenter(center: s, width: 1.8, height: 3.6),
          _p,
        );
        _p.color = const Color(0xFFF0B8C4);
        canvas.drawCircle(s + const Offset(0, -1.4), 0.8, _p);
        continue;
      }
      final r = _lerp(1.8, 3.6, local);
      for (var k = 0; k < 5; k++) {
        final a = -math.pi / 2 + k * 2 * math.pi / 5 + i;
        canvas.save();
        canvas.translate(s.dx, s.dy);
        canvas.rotate(a);
        _p.color = const Color(0xFFD8D4CC);
        canvas.drawOval(Rect.fromLTWH(0.2, -r * 0.28 + 0.3, r, r * 0.56), _p);
        _p.color = const Color(0xFFFFFDF8);
        canvas.drawOval(Rect.fromLTWH(0, -r * 0.28, r, r * 0.56), _p);
        canvas.restore();
      }
      _p.color = const Color(0xFFF2D36B);
      canvas.drawCircle(s, r * 0.22, _p);
    }
  }

  /// Grass tuft ~30 wide; [lush] 0 (dry straw) .. 1 (fresh green).
  static void paintGrassTuft(Canvas canvas, double lush, double sway) {
    final l = _c01(lush);
    _p
      ..shader = null
      ..color = const Color(0x22000000);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(1, 1), width: 26, height: 6),
      _p,
    );
    final base = Color.lerp(
      const Color(0xFFB79A5C),
      const Color(0xFF4E9A34),
      l,
    )!;
    final tip = Color.lerp(
      const Color(0xFFE2CF92),
      const Color(0xFFA8E640),
      l,
    )!;
    const n = 10;
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i < n; i++) {
        if ((i.isEven ? 0 : 1) != pass) continue;
        final u = i / (n - 1) - 0.5;
        final h0 = 14.0 + 10 * math.sin(i * 2.7).abs();
        final broken = l < 0.5 && i % 3 == 1;
        final h = h0 * _lerp(0.65, 1.15, l) * (broken ? 0.55 : 1);
        final lean =
            u * _lerp(1.4, 0.9, l) +
            math.sin(sway + i * 0.5) * _lerp(0.05, 0.16, l) +
            (broken ? u.sign * 0.9 : 0);
        final bx = u * 20;
        final w = _lerp(2.2, 3, l);
        final tipP = Offset(bx + math.sin(lean) * h, -math.cos(lean) * h);
        final ctrl = Offset(bx + math.sin(lean * 0.4) * h * 0.55, -h * 0.6);
        _path
          ..reset()
          ..moveTo(bx - w, 0)
          ..quadraticBezierTo(ctrl.dx - w * 0.5, ctrl.dy, tipP.dx, tipP.dy)
          ..quadraticBezierTo(ctrl.dx + w * 0.5, ctrl.dy, bx + w, 0)
          ..close();
        final col = pass == 0 ? BeejuPalette.ink(base, 0.18) : base;
        final tc = pass == 0 ? Color.lerp(tip, base, 0.4)! : tip;
        _p
          ..color = col
          ..shader = null;
        canvas.drawPath(_path, _p);
        // lighter tip half
        _path
          ..reset()
          ..moveTo(
            Offset.lerp(Offset(bx, 0), tipP, 0.45)!.dx - w * 0.4,
            Offset.lerp(Offset(bx, 0), tipP, 0.45)!.dy,
          )
          ..lineTo(tipP.dx, tipP.dy)
          ..lineTo(
            Offset.lerp(Offset(bx, 0), tipP, 0.45)!.dx + w * 0.4,
            Offset.lerp(Offset(bx, 0), tipP, 0.45)!.dy,
          )
          ..close();
        _p.color = tc.withValues(alpha: 0.85);
        canvas.drawPath(_path, _p);
      }
    }
  }

  /// Fallen dry leaf on the ground.
  static void paintDryLeaf(Canvas canvas, double rot) {
    canvas.save();
    canvas.rotate(rot);
    _path
      ..reset()
      ..moveTo(-6.5, 0)
      ..cubicTo(-3, -4.4, 3, -4.2, 6.5, -0.4)
      ..cubicTo(3.4, 2.6, -2, 3.6, -6.5, 0)
      ..close();
    _p
      ..shader = null
      ..color = const Color(0x2A000000);
    canvas.save();
    canvas.translate(1, 1.4);
    canvas.drawPath(_path, _p);
    canvas.restore();
    _fill(canvas, _path, const Color(0xFF8A5A2E));
    _path
      ..reset()
      ..moveTo(-5.5, -0.4)
      ..cubicTo(-2.5, -3.6, 2.5, -3.4, 5.8, -0.6)
      ..cubicTo(2, -0.9, -2, -0.6, -5.5, -0.4)
      ..close();
    _fill(canvas, _path, const Color(0xFFC08A4A));
    _s
      ..shader = null
      ..strokeWidth = 0.7
      ..color = const Color(0xFF5E3A1C);
    canvas.drawLine(const Offset(-8.5, 0.6), const Offset(5.5, -0.4), _s);
    for (var i = 0; i < 3; i++) {
      final x = -3.0 + i * 3;
      canvas.drawLine(Offset(x, 0), Offset(x + 1.6, -2), _s);
      canvas.drawLine(Offset(x, 0), Offset(x + 1.4, 1.8), _s);
    }
    canvas.restore();
  }
}
