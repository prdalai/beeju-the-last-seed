import 'dart:math' as math;
import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';

/// Organic blob outline around [c] with radii [rx]/[ry]; gently breathing
/// with time [t]. [seed] makes each blob unique; [wobble] 0..~0.08.
Path blobPath(
  Offset c,
  double rx,
  double ry, {
  double t = 0,
  double seed = 0,
  double wobble = 0.05,
  int segments = 48,
}) {
  final path = Path();
  for (var i = 0; i <= segments; i++) {
    final a = i / segments * math.pi * 2;
    final k =
        1 +
        wobble * math.sin(3 * a + seed + t * 0.9) +
        wobble * 0.6 * math.sin(5 * a - seed * 1.7 - t * 1.3) +
        wobble * 0.3 * math.sin(2 * a + seed * 2.3 + t * 0.5);
    final p = Offset(c.dx + math.cos(a) * rx * k, c.dy + math.sin(a) * ry * k);
    if (i == 0) {
      path.moveTo(p.dx, p.dy);
    } else {
      path.lineTo(p.dx, p.dy);
    }
  }
  path.close();
  return path;
}

/// Pill-ish rounded rect with slightly unequal, breathing corners.
RRect organicRRect(Rect r, {double t = 0, double seed = 0}) {
  final base = r.shortestSide * 0.48;
  double k(double s) => base * (0.82 + 0.16 * math.sin(t * 0.8 + seed + s));
  return RRect.fromRectAndCorners(
    r,
    topLeft: Radius.circular(k(0)),
    topRight: Radius.circular(k(1.7) * 0.9),
    bottomRight: Radius.circular(k(3.1)),
    bottomLeft: Radius.circular(k(4.4) * 0.92),
  );
}

/// Soft radial glow (no blur mask: a radial gradient is cheaper).
void paintGlow(
  Canvas canvas,
  Offset c,
  double radius,
  Color color, {
  double strength = 1,
}) {
  if (radius <= 0 || strength <= 0) return;
  final paint = Paint()
    ..shader = Gradient.radial(
      c,
      radius,
      [
        color.withValues(alpha: (0.55 * strength).clamp(0.0, 1.0)),
        color.withValues(alpha: (0.18 * strength).clamp(0.0, 1.0)),
        color.withValues(alpha: 0),
      ],
      const [0, 0.45, 1],
    );
  canvas.drawCircle(c, radius, paint);
}

/// Draws the action glyph for [kind] centred on the origin, fitting [size].
void paintActionGlyph(
  Canvas canvas,
  ActionKind kind,
  double size,
  Color color,
) {
  final s = size / 2;
  final stroke = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = size * 0.085
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final fill = Paint()..color = color;
  switch (kind) {
    case ActionKind.none:
      return;
    case ActionKind.pickUp:
      // Cupped hand lifting: a bowl with an up arrow.
      final bowl = Path()
        ..moveTo(-s * 0.75, s * 0.05)
        ..quadraticBezierTo(-s * 0.7, s * 0.8, 0, s * 0.8)
        ..quadraticBezierTo(s * 0.7, s * 0.8, s * 0.75, s * 0.05);
      canvas.drawPath(bowl, stroke);
      canvas.drawLine(Offset(0, s * 0.35), Offset(0, -s * 0.8), stroke);
      canvas.drawPath(
        Path()
          ..moveTo(-s * 0.38, -s * 0.42)
          ..lineTo(0, -s * 0.82)
          ..lineTo(s * 0.38, -s * 0.42),
        stroke,
      );
    case ActionKind.fillWater:
      canvas.drawPath(_drop(Offset(0, s * 0.1), s * 0.8), fill);
      canvas.drawPath(
        Path()
          ..moveTo(-s * 0.2, s * 0.25)
          ..quadraticBezierTo(-s * 0.18, s * 0.5, s * 0.08, s * 0.55),
        Paint()
          ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size * 0.06
          ..strokeCap = StrokeCap.round,
      );
    case ActionKind.takeSeed:
      canvas.save();
      canvas.rotate(-0.35);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(0, s * 0.2),
          width: s * 0.95,
          height: s * 1.3,
        ),
        fill,
      );
      canvas.restore();
      canvas.drawPath(
        Path()
          ..moveTo(0, -s * 0.35)
          ..quadraticBezierTo(s * 0.1, -s * 0.75, s * 0.55, -s * 0.85),
        stroke,
      );
    case ActionKind.repair:
      // Bandage across a trunk.
      canvas.save();
      canvas.rotate(-0.6);
      final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: s * 1.9, height: s * 0.8),
        Radius.circular(s * 0.4),
      );
      canvas.drawRRect(r, stroke);
      for (final dx in [-0.15, 0.15]) {
        for (final dy in [-0.15, 0.15]) {
          canvas.drawCircle(Offset(s * dx, s * dy), size * 0.04, fill);
        }
      }
      canvas.restore();
    case ActionKind.clear:
      // Three tangled roots with a cut.
      for (var i = -1; i <= 1; i++) {
        canvas.drawPath(
          Path()
            ..moveTo(i * s * 0.45, -s * 0.85)
            ..cubicTo(
              i * s * 0.45 + s * 0.3,
              -s * 0.3,
              i * s * 0.45 - s * 0.3,
              s * 0.2,
              i * s * 0.45,
              s * 0.85,
            ),
          stroke,
        );
      }
      canvas.drawLine(
        Offset(-s * 0.9, s * 0.15),
        Offset(s * 0.9, -s * 0.15),
        stroke..strokeWidth = size * 0.11,
      );
    case ActionKind.protect:
      canvas.drawPath(_shield(s * 0.9), stroke);
      canvas.drawPath(
        Path()
          ..moveTo(0, -s * 0.4)
          ..quadraticBezierTo(s * 0.35, -s * 0.05, 0, s * 0.45)
          ..quadraticBezierTo(-s * 0.35, -s * 0.05, 0, -s * 0.4),
        fill,
      );
    case ActionKind.burst:
      for (var i = 0; i < 8; i++) {
        final a = i / 8 * math.pi * 2;
        canvas.drawLine(
          Offset(math.cos(a), math.sin(a)) * s * 0.55,
          Offset(math.cos(a), math.sin(a)) * s * 0.92,
          stroke,
        );
      }
      canvas.drawPath(_drop(const Offset(0, 0.05), s * 0.42), fill);
    case ActionKind.release:
      canvas.drawPath(_star(s * 0.95, s * 0.28), fill);
  }
}

Path _drop(Offset c, double r) {
  return Path()
    ..moveTo(c.dx, c.dy - r)
    ..cubicTo(
      c.dx + r * 0.25,
      c.dy - r * 0.5,
      c.dx + r * 0.7,
      c.dy - r * 0.05,
      c.dx + r * 0.7,
      c.dy + r * 0.3,
    )
    ..arcToPoint(
      Offset(c.dx - r * 0.7, c.dy + r * 0.3),
      radius: Radius.circular(r * 0.7),
      clockwise: true,
    )
    ..cubicTo(
      c.dx - r * 0.7,
      c.dy - r * 0.05,
      c.dx - r * 0.25,
      c.dy - r * 0.5,
      c.dx,
      c.dy - r,
    )
    ..close();
}

Path _shield(double r) => Path()
  ..moveTo(0, -r)
  ..quadraticBezierTo(r * 0.55, -r * 0.75, r * 0.85, -r * 0.75)
  ..quadraticBezierTo(r * 0.9, r * 0.35, 0, r)
  ..quadraticBezierTo(-r * 0.9, r * 0.35, -r * 0.85, -r * 0.75)
  ..quadraticBezierTo(-r * 0.55, -r * 0.75, 0, -r)
  ..close();

Path _star(double outer, double inner) {
  final p = Path();
  for (var i = 0; i < 8; i++) {
    final a = -math.pi / 2 + i * math.pi / 4;
    final r = i.isEven ? outer : inner;
    final o = Offset(math.cos(a) * r, math.sin(a) * r);
    if (i == 0) {
      p.moveTo(o.dx, o.dy);
    } else {
      p.lineTo(o.dx, o.dy);
    }
  }
  return p..close();
}

/// Public drop path for other painters.
Path dropPath(Offset c, double r) => _drop(c, r);

/// Small four-point sparkle.
Path sparklePath(double r) => _star(r, r * 0.3);
