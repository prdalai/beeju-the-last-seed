import 'dart:math' as math;
import 'dart:ui';

import 'city_util.dart';

/// Screen-space framing foliage in the bottom corners: a few dry twigs when
/// polluted, growing into soft lush leaves as the city heals. Kept small
/// and low so it never covers gameplay.
class ForegroundArt {
  ForegroundArt._();

  static final Path _leaf = Path()
    ..moveTo(0, 0)
    ..quadraticBezierTo(0.35, -0.32, 1, 0)
    ..quadraticBezierTo(0.35, 0.32, 0, 0)
    ..close();

  // (angle, length, threshold) per sprig, mirrored for the right corner.
  static const List<(double, double, double)> _sprigs = [
    (-0.25, 1.0, 0.05),
    (-0.7, 0.85, 0.2),
    (-1.1, 0.7, 0.4),
    (0.05, 0.75, 0.3),
    (-0.45, 0.6, 0.6),
    (-1.35, 0.55, 0.75),
  ];

  static final Paint _p = Paint();
  static final Paint _twig = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static void paint(Canvas c, Size screen, double restoration, double t) {
    final r = clamp01(restoration / 100);
    final unit = screen.height * 0.16;
    for (var side = 0; side < 2; side++) {
      c.save();
      if (side == 0) {
        c.translate(-unit * 0.12, screen.height + unit * 0.12);
      } else {
        c.translate(screen.width + unit * 0.12, screen.height + unit * 0.12);
        c.scale(-1, 1);
      }
      for (var i = 0; i < _sprigs.length; i++) {
        final (ang, len, th) = _sprigs[i];
        final sway = math.sin(t * 0.9 + i * 1.3 + side * 2) * 0.05;
        final a = ang + sway;
        final l = unit * len;
        // Dry twig (fades as leaves arrive).
        final dry = 1 - smoothstep(0.2, 0.7, r);
        if (dry > 0 && i < 4) {
          _twig
            ..strokeWidth = 3
            ..color = withA(const Color(0xFF6E5640), 0.75 * dry);
          final end = Offset(math.cos(a) * l * 0.8, math.sin(a) * l * 0.8);
          c.drawLine(Offset.zero, end, _twig);
          final mid = end * 0.55;
          _twig.strokeWidth = 2;
          c.drawLine(
            mid,
            mid +
                Offset(
                  math.cos(a - 0.6) * l * 0.22,
                  math.sin(a - 0.6) * l * 0.22,
                ),
            _twig,
          );
          // One curled dead leaf.
          c.save();
          c.translate(end.dx, end.dy);
          c.rotate(a + 0.9);
          c.scale(l * 0.16);
          _p.color = withA(const Color(0xFF9A7A50), 0.8 * dry);
          c.drawPath(_leaf, _p);
          c.restore();
        }
        // Lush leaf sprig.
        final g = smoothstep(th * 0.8 + 0.1, th * 0.8 + 0.35, r);
        if (g <= 0) continue;
        c.save();
        c.rotate(a);
        c.scale(l * g, l * g * (0.9 + 0.1 * math.sin(t * 1.3 + i)));
        _p.color = withA(
          i.isEven ? const Color(0xFF2F7D3E) : const Color(0xFF3F9447),
          0.88,
        );
        c.drawPath(_leaf, _p);
        // Midrib + sheen.
        _twig
          ..strokeWidth = 0.025
          ..color = withA(const Color(0xFF8FD468), 0.8);
        c.drawLine(const Offset(0.05, 0), const Offset(0.9, 0), _twig);
        _p.color = const Color(0x40FFFFFF);
        c.drawOval(const Rect.fromLTWH(0.3, -0.12, 0.35, 0.06), _p);
        c.restore();
      }
      c.restore();
    }
  }
}
