import 'dart:math' as math;
import 'dart:ui';

import 'city_util.dart';

/// Sky, sun, clouds, birds and kites plus the far hills and the hazy tower
/// skyline. Geometry is cached as Paths; colours are lerped per frame (a
/// couple of shaders at most), so the whole layer is a few dozen draws.
class SkyLayer {
  SkyLayer._();

  // Layer extents in layer space (wide enough for any camera).
  static const double x0 = -1600;
  static const double x1 = 4000;

  // --------------------------------------------------------------- colours
  static Color skyTop(double r) =>
      lerpC(const Color(0xFF6A6280), const Color(0xFF3F9EE3), r);
  static Color skyMid(double r) =>
      lerpC(const Color(0xFF948899), const Color(0xFF94D6F3), r);
  static Color horizon(double r) =>
      lerpC(const Color(0xFFBBA48E), const Color(0xFFFFE9B8), r);

  // ------------------------------------------------------------------- sky
  static final Paint _skyPaint = Paint();
  static double _skyKey = -1;

  static void paintSky(Canvas c, Rect view, double r, Offset shift) {
    final key = (r * 200).roundToDouble() + shift.dy.roundToDouble() * 1000;
    if (key != _skyKey) {
      _skyKey = key;
      _skyPaint.shader = Gradient.linear(
        Offset(0, -1250 + shift.dy),
        Offset(0, -80 + shift.dy),
        [skyTop(r), skyMid(r), horizon(r)],
        const [0, 0.55, 1],
      );
    }
    c.drawRect(
      Rect.fromLTRB(
        view.left - 10,
        view.top - 10,
        view.right + 10,
        math.min(view.bottom, 40),
      ),
      _skyPaint,
    );
  }

  // ------------------------------------------------------------------- sun
  static const Offset sunPos = Offset(1720, -760);

  static Path? _rays;

  static Path _buildRays() {
    final path = Path();
    for (var i = 0; i < 12; i++) {
      final a = (i + 1) * math.pi * 2 / 12;
      final len = i.isEven ? 330.0 : 230.0;
      Offset rot(double x, double y) => Offset(
        x * math.cos(a) - y * math.sin(a),
        x * math.sin(a) + y * math.cos(a),
      );
      final p0 = rot(60, -9);
      final p1 = rot(len, -26);
      final p2 = rot(len, 26);
      final p3 = rot(60, 9);
      path
        ..moveTo(p0.dx, p0.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(p3.dx, p3.dy)
        ..close();
    }
    return path;
  }

  static void paintSun(Canvas c, double r, double t) {
    final p = 1 - r;
    // Big haze glow (always), golden when clean, dull brown in smog.
    final glowC = lerpC(const Color(0xFFD8B48C), const Color(0xFFFFD873), r);
    c.drawCircle(
      sunPos,
      420,
      Paint()
        ..shader = Gradient.radial(
          sunPos,
          420,
          [
            withA(glowC, 0.42 + 0.18 * r),
            withA(glowC, 0.12 + 0.08 * r),
            withA(glowC, 0),
          ],
          const [0, 0.35, 1],
        ),
    );
    // Soft slowly turning rays when clear.
    if (r > 0.35) {
      final a = smoothstep(0.35, 0.9, r) * 0.13;
      final rayPaint = Paint()..color = withA(const Color(0xFFFFF3C4), a);
      c.save();
      c.translate(sunPos.dx, sunPos.dy);
      c.rotate(t * 0.03);
      c.drawPath(_rays ??= _buildRays(), rayPaint);
      c.restore();
    }
    // Disc: pale smudge in smog, bright cream when clean.
    final disc = lerpC(const Color(0xFFE2C29E), const Color(0xFFFFF6D6), r);
    c.drawCircle(sunPos, 58, Paint()..color = withA(disc, 0.35 + 0.25 * r));
    c.drawCircle(sunPos, 46, Paint()..color = withA(disc, 0.62 + 0.38 * r));
    // Smog bands drifting across the disc.
    if (p > 0.05) {
      final band = Paint()..color = withA(const Color(0xFF8E8090), 0.45 * p);
      for (var i = 0; i < 3; i++) {
        final y = sunPos.dy - 26 + i * 22 + math.sin(t * 0.3 + i) * 4;
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(sunPos.dx - 120 + i * 30, y, 220, 9),
            const Radius.circular(5),
          ),
          band,
        );
      }
    }
  }

  // ---------------------------------------------------------------- clouds
  static List<_Cloud>? _clouds;

  static List<_Cloud> _buildClouds() {
    final rng = Rng(77);
    final list = <_Cloud>[];
    for (var i = 0; i < 11; i++) {
      final w = rng.range(160, 320);
      final h = w * rng.range(0.32, 0.42);
      final path = Path();
      // Flat-bottomed clay puffs.
      final n = 4 + rng.nextInt(3);
      for (var k = 0; k < n; k++) {
        final fx = (k + 0.5) / n;
        final rad =
            h * (0.42 + 0.5 * math.sin(fx * math.pi)) * rng.range(0.8, 1.05);
        path.addOval(
          Rect.fromCircle(
            center: Offset(-w / 2 + fx * w, -rad * 0.6),
            radius: rad,
          ),
        );
      }
      path.addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(-w / 2 - 6, -h * 0.42, w + 12, h * 0.42),
          Radius.circular(h * 0.21),
        ),
      );
      list.add(
        _Cloud(
          path: path,
          x: x0 + i * (x1 - x0) / 11 + rng.range(-120, 120),
          y: rng.range(-1080, -620),
          speed: rng.range(5, 12),
          h: h,
        ),
      );
    }
    return list;
  }

  static final Paint _cloudShade = Paint();
  static final Paint _cloudBody = Paint();

  static void paintClouds(Canvas c, Rect layerView, double r, double t) {
    final clouds = _clouds ??= _buildClouds();
    const span = x1 - x0;
    final body = lerpC(const Color(0xFFA79BA5), const Color(0xFFFFFFFF), r);
    final shade = lerpC(const Color(0xFF7C6F7C), const Color(0xFFCFE4F5), r);
    _cloudShade.color = withA(shade, 0.85);
    _cloudBody.color = withA(body, 0.92);
    final hi = Paint()..color = withA(const Color(0xFFFFFFFF), 0.25 + 0.4 * r);
    for (final cl in clouds) {
      var x = (cl.x + t * cl.speed - x0) % span + x0;
      if (x > layerView.right + 200) x -= span;
      if (x < layerView.left - 200 || x > layerView.right + 200) continue;
      if (cl.y > layerView.bottom + 50 || cl.y < layerView.top - 150) continue;
      c.save();
      c.translate(x, cl.y);
      c.save();
      c.translate(0, cl.h * 0.12);
      c.drawPath(cl.path, _cloudShade);
      c.restore();
      c.drawPath(cl.path, _cloudBody);
      // Sheen on the top-left puff.
      c.drawOval(
        Rect.fromCenter(
          center: Offset(-cl.h * 0.6, -cl.h * 0.62),
          width: cl.h * 0.7,
          height: cl.h * 0.22,
        ),
        hi,
      );
      c.restore();
    }
  }

  // ------------------------------------------------------- birds and kites
  static void paintBirds(Canvas c, Rect layerView, double r, double t) {
    final birdsA = smoothstep(0.35, 0.65, r);
    if (birdsA > 0) {
      final bp = stroke(withA(const Color(0xFF3B4A5A), 0.8 * birdsA), 2.6);
      for (var flock = 0; flock < 2; flock++) {
        final baseX = ((t * (34 + flock * 9) + flock * 1900) % 3600) - 700;
        final baseY = -880.0 + flock * 120 + math.sin(t * 0.4 + flock) * 20;
        for (var i = 0; i < 5; i++) {
          final bx = baseX - (i % 3) * 34 - i * 12;
          final by = baseY + ((i * 37) % 50) - 20;
          if (bx < layerView.left - 40 || bx > layerView.right + 40) continue;
          final flap = math.sin(t * 7 + i * 1.7) * 6;
          final path = Path()
            ..moveTo(bx - 11, by - 3 - flap)
            ..quadraticBezierTo(bx - 5, by - 4 - flap * 0.4, bx, by)
            ..quadraticBezierTo(
              bx + 5,
              by - 4 - flap * 0.4,
              bx + 11,
              by - 3 - flap,
            );
          c.drawPath(path, bp);
        }
      }
    }
  }

  /// Patang kites: the city celebrates once the air clears.
  static void paintKites(Canvas c, Rect layerView, double r, double t) {
    final kiteA = smoothstep(0.55, 0.85, r);
    if (kiteA > 0) {
      const kites = [
        (Offset(560, -900), Color(0xFFFF6F61), Color(0xFFFFD23F)),
        (Offset(1180, -1010), Color(0xFF5DBB4A), Color(0xFFFFF5DA)),
        (Offset(2150, -880), Color(0xFF8E6CD8), Color(0xFFFFC845)),
        (Offset(2780, -980), Color(0xFF3E9BD6), Color(0xFFFF655B)),
      ];
      for (var i = 0; i < kites.length; i++) {
        final (pos0, col, accent) = kites[i];
        final sway = math.sin(t * 0.9 + i * 2.1);
        final pos =
            pos0 +
            Offset(sway * 24, math.cos(t * 0.7 + i) * 14 + (1 - kiteA) * 200);
        if (pos.dx < layerView.left - 80 || pos.dx > layerView.right + 80) {
          continue;
        }
        c.save();
        c.translate(pos.dx, pos.dy);
        c.rotate(sway * 0.18);
        const s = 22.0;
        final body = Path()
          ..moveTo(0, -s)
          ..lineTo(s * 0.8, 0)
          ..lineTo(0, s)
          ..lineTo(-s * 0.8, 0)
          ..close();
        c.drawPath(body, Paint()..color = withA(col, kiteA));
        final half = Path()
          ..moveTo(0, -s)
          ..lineTo(s * 0.8, 0)
          ..lineTo(0, s)
          ..close();
        c.drawPath(half, Paint()..color = withA(accent, 0.55 * kiteA));
        c.drawLine(
          const Offset(0, -s),
          const Offset(0, s),
          stroke(withA(const Color(0xFF6B4A2E), kiteA), 1.2),
        );
        // Tail and string.
        final tail = Path()..moveTo(0, s);
        for (var k = 1; k <= 4; k++) {
          tail.lineTo(math.sin(t * 3 + k + i) * 5, s + k * 9);
        }
        c.drawPath(tail, stroke(withA(accent, kiteA), 2));
        c.drawPath(
          Path()
            ..moveTo(0, 4)
            ..quadraticBezierTo(-60, 200, -40 - i * 20, 420),
          stroke(withA(const Color(0xFFFFFFFF), 0.35 * kiteA), 0.8),
        );
        c.restore();
      }
    }
  }

  // ----------------------------------------------------------------- hills
  static Path? _hillFar;
  static Path? _hillNear;
  static Path? _hillTrees;

  static Path _ridge(double baseY, double amp, int seed) {
    final rng = Rng(seed);
    final phases = List.generate(4, (_) => rng.range(0, math.pi * 2));
    final path = Path()..moveTo(x0, 400);
    for (double x = x0; x <= x1; x += 40) {
      final y =
          baseY -
          amp *
              (0.55 * math.sin(x / 520 + phases[0]) +
                  0.3 * math.sin(x / 230 + phases[1]) +
                  0.15 * math.sin(x / 97 + phases[2]) +
                  0.4);
      path.lineTo(x, y);
    }
    path
      ..lineTo(x1, 400)
      ..close();
    return path;
  }

  static void _buildHills() {
    _hillFar = _ridge(-520, 110, 3);
    _hillNear = _ridge(-430, 80, 9);
    // Tree-clump bumps along the near ridge.
    final rng = Rng(21);
    final trees = Path();
    for (double x = x0; x <= x1; x += rng.range(18, 34)) {
      final y = _ridgeY(x, -430, 80, 9) + rng.range(6, 40);
      trees.addOval(
        Rect.fromCenter(
          center: Offset(x, y),
          width: rng.range(18, 34),
          height: rng.range(14, 22),
        ),
      );
    }
    _hillTrees = trees;
  }

  static double _ridgeY(double x, double baseY, double amp, int seed) {
    final rng = Rng(seed);
    final phases = List.generate(4, (_) => rng.range(0, math.pi * 2));
    return baseY -
        amp *
            (0.55 * math.sin(x / 520 + phases[0]) +
                0.3 * math.sin(x / 230 + phases[1]) +
                0.15 * math.sin(x / 97 + phases[2]) +
                0.4);
  }

  static final Paint _p1 = Paint();

  static void paintHills(Canvas c, double r) {
    if (_hillFar == null) _buildHills();
    _p1.color = lerpC(const Color(0xFF9A8FA0), const Color(0xFF9CC9C6), r);
    c.drawPath(_hillFar!, _p1);
    _p1.color = lerpC(const Color(0xFF857A8D), const Color(0xFF6FAE8C), r);
    c.drawPath(_hillNear!, _p1);
    _p1.color = lerpC(const Color(0xFF7A6F82), const Color(0xFF4F9470), r);
    c.drawPath(_hillTrees!, _p1);
  }

  // ------------------------------------------------------------ far towers
  static Path? _towers;
  static Path? _towerLit;
  static Path? _towerWindows;
  static Path? _crane;
  static final List<Offset> chimneys = [];

  static void _buildTowers() {
    final rng = Rng(5);
    final body = Path();
    final lit = Path();
    final win = Path();
    var x = x0;
    while (x < x1) {
      final w = rng.range(70, 130);
      final top = rng.range(-720, -500);
      final rr = RRect.fromRectAndCorners(
        Rect.fromLTRB(x, top, x + w, 300),
        topLeft: const Radius.circular(10),
        topRight: const Radius.circular(10),
      );
      body.addRRect(rr);
      lit.addRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(x + 4, top + 4, x + w * 0.34, 300),
          topLeft: const Radius.circular(8),
        ),
      );
      // Crown or rooftop box.
      if (rng.chance(0.4)) {
        body.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x + w * 0.3, top - 22, w * 0.4, 24),
            const Radius.circular(5),
          ),
        );
      }
      for (var y = top + 18; y < -60; y += 20) {
        win.addRect(Rect.fromLTWH(x + 8, y, w - 16, 3));
      }
      if (rng.chance(0.18)) chimneys.add(Offset(x + w + 40, -330));
      x += w + rng.range(40, 170);
    }
    // Two factory chimneys.
    for (final cx in [420.0, 2560.0]) {
      body.addRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(cx - 14, -660, cx + 14, 300),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
      );
      chimneys.add(Offset(cx, -664));
    }
    // A construction crane: the eternal Mumbai skyline companion.
    final crane = Path();
    const cx = 1450.0;
    crane
      ..moveTo(cx, 300)
      ..lineTo(cx, -820)
      ..moveTo(cx - 70, -800)
      ..lineTo(cx + 230, -800)
      ..moveTo(cx, -850)
      ..lineTo(cx - 70, -800)
      ..moveTo(cx, -850)
      ..lineTo(cx + 230, -800)
      ..moveTo(cx + 170, -800)
      ..lineTo(cx + 170, -700);
    for (var y = -800.0; y < -150; y += 30) {
      crane
        ..moveTo(cx - 8, y)
        ..lineTo(cx + 8, y + 30);
    }
    _towers = body;
    _towerLit = lit;
    _towerWindows = win;
    _crane = crane;
  }

  static void paintTowers(Canvas c, double r) {
    if (_towers == null) {
      chimneys.clear();
      _buildTowers();
    }
    _p1.color = lerpC(const Color(0xFF8D8296), const Color(0xFF9FB9CB), r);
    c.drawPath(_towers!, _p1);
    _p1.color = lerpC(const Color(0xFF9A90A2), const Color(0xFFBCD0DD), r);
    c.drawPath(_towerLit!, _p1);
    _p1.color = lerpC(const Color(0xFF7F758A), const Color(0xFF88A6BC), r);
    c.drawPath(_towerWindows!, _p1);
    c.drawPath(
      _crane!,
      stroke(lerpC(const Color(0xFF8A7A6A), const Color(0xFFE0A040), r), 3),
    );
  }

  /// Smoke rising from factory chimneys; fades out as restoration rises.
  static void paintChimneySmoke(Canvas c, Rect layerView, double r, double t) {
    final p = 1 - r;
    if (p < 0.03) return;
    final paint = Paint();
    for (var s = 0; s < chimneys.length; s++) {
      final o = chimneys[s];
      if (o.dx < layerView.left - 300 || o.dx > layerView.right + 200) continue;
      paintSmokePlume(c, o, t + s * 1.3, p, paint, scale: 1.4);
    }
  }

  /// A generic rising smoke plume (used by chimneys and exhausts).
  static void paintSmokePlume(
    Canvas c,
    Offset o,
    double t,
    double amount,
    Paint paint, {
    double scale = 1,
  }) {
    const n = 7;
    for (var i = 0; i < n; i++) {
      final ph = (t * 0.16 + i / n) % 1.0;
      final rad = (8 + ph * 34) * scale;
      final pos =
          o +
          Offset(
            ph * 90 * scale + math.sin(t * 0.8 + i) * 6,
            -ph * 170 * scale,
          );
      final a = (1 - ph) * math.min(1, ph * 6) * 0.5 * amount;
      paint.color = withA(const Color(0xFF5E5360), a);
      c.drawCircle(pos + Offset(rad * 0.15, rad * 0.15), rad, paint);
      paint.color = withA(const Color(0xFF8D8290), a);
      c.drawCircle(pos, rad * 0.8, paint);
    }
  }

  /// Atmospheric haze over a layer band: always a little depth haze, plus
  /// thick smog when polluted.
  static void paintHaze(Canvas c, Rect band, double r, double depth) {
    final p = 1 - r;
    final hz = horizon(r);
    final smog = lerpC(const Color(0xFF8A7E8E), hz, 0.35);
    final col = lerpC(hz, smog, p);
    final a0 = depth * 0.25 + p * (0.18 + depth * 0.3);
    c.drawRect(
      band,
      Paint()
        ..shader = Gradient.linear(band.topCenter, band.bottomCenter, [
          withA(col, a0 * 0.55),
          withA(col, a0),
        ]),
    );
  }
}

class _Cloud {
  _Cloud({
    required this.path,
    required this.x,
    required this.y,
    required this.speed,
    required this.h,
  });
  final Path path;
  final double x;
  final double y;
  final double speed;
  final double h;
}
