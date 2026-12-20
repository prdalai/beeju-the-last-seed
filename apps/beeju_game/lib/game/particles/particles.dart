import 'dart:math' as math;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

enum PKind { dot, sparkle, leaf, droplet, smoke, dust, confetti, petal }

class _P {
  double x = 0, y = 0, z = 0, vx = 0, vy = 0, vz = 0;
  double life = 0, max = 1, size = 4, rot = 0, spin = 0, gravity = 0, drag = 0;
  Color color = const Color(0xFFFFFFFF);
  PKind kind = PKind.dot;
}

/// Fixed-size particle pool (no allocation after construction).
/// Particles live in world space; `z` is height above the ground.
class ParticleSystem {
  ParticleSystem({this.capacity = 900})
    : _ps = List.generate(capacity, (_) => _P());

  final int capacity;
  final List<_P> _ps;
  int _count = 0;
  final _rng = math.Random(3);
  final Paint _paint = Paint();
  final Path _leaf = Path()
    ..moveTo(0, -1)
    ..quadraticBezierTo(0.9, 0, 0, 1)
    ..quadraticBezierTo(-0.9, 0, 0, -1)
    ..close();

  /// Global density multiplier (reduced-motion / perf).
  double density = 1;

  int get count => _count;

  double r(double a, double b) => a + _rng.nextDouble() * (b - a);

  void emit({
    required double x,
    required double y,
    double z = 0,
    double vx = 0,
    double vy = 0,
    double vz = 0,
    double life = 1,
    double size = 4,
    Color color = const Color(0xFFFFFFFF),
    PKind kind = PKind.dot,
    double gravity = 0,
    double drag = 0,
    double spin = 0,
  }) {
    if (_count >= capacity) return;
    final p = _ps[_count++];
    p
      ..x = x
      ..y = y
      ..z = z
      ..vx = vx
      ..vy = vy
      ..vz = vz
      ..life = life
      ..max = life
      ..size = size
      ..color = color
      ..kind = kind
      ..gravity = gravity
      ..drag = drag
      ..rot = _rng.nextDouble() * 6.28
      ..spin = spin;
  }

  // ---------------- presets ----------------

  void burst(
    Offset at,
    Color color, {
    int n = 16,
    double speed = 160,
    double z = 30,
    PKind kind = PKind.sparkle,
    double size = 5,
  }) {
    final m = (n * density).round();
    for (var i = 0; i < m; i++) {
      final a = r(0, math.pi * 2);
      final s = r(0.35, 1) * speed;
      emit(
        x: at.dx,
        y: at.dy,
        z: z,
        vx: math.cos(a) * s,
        vy: math.sin(a) * s * 0.5,
        vz: r(60, 220),
        life: r(0.5, 1.0),
        size: r(0.6, 1.2) * size,
        color: color,
        kind: kind,
        gravity: 420,
        drag: 1.5,
        spin: r(-6, 6),
      );
    }
  }

  void dust(Offset at, {int n = 3, Color color = const Color(0xFFC9B89A)}) {
    for (var i = 0; i < n; i++) {
      emit(
        x: at.dx + r(-10, 10),
        y: at.dy + r(-3, 3),
        z: 2,
        vx: r(-40, 40),
        vy: r(-10, 10),
        vz: r(20, 60),
        life: r(0.35, 0.6),
        size: r(4, 8),
        color: color,
        kind: PKind.dust,
        gravity: 60,
        drag: 3,
      );
    }
  }

  void leaves(Offset at, {int n = 8, double z = 60}) {
    for (var i = 0; i < (n * density).round(); i++) {
      emit(
        x: at.dx + r(-30, 30),
        y: at.dy + r(-10, 10),
        z: z + r(0, 60),
        vx: r(-90, 90),
        vy: r(-20, 20),
        vz: r(40, 160),
        life: r(1.0, 1.8),
        size: r(5, 9),
        color: Color.lerp(
          BeejuPalette.leafGreen,
          BeejuPalette.mint,
          _rng.nextDouble(),
        )!,
        kind: PKind.leaf,
        gravity: 140,
        drag: 1.2,
        spin: r(-4, 4),
      );
    }
  }

  void splash(Offset at, {int n = 10}) {
    for (var i = 0; i < n; i++) {
      final a = r(math.pi * 1.1, math.pi * 1.9);
      emit(
        x: at.dx,
        y: at.dy,
        z: 4,
        vx: math.cos(a) * r(30, 110),
        vy: r(-15, 15),
        vz: r(80, 200),
        life: r(0.35, 0.6),
        size: r(2.5, 4.5),
        color: BeejuPalette.waterBlue,
        kind: PKind.droplet,
        gravity: 700,
      );
    }
  }

  void smoke(
    Offset at, {
    double z = 40,
    int n = 1,
    Color color = const Color(0x99653E78),
    double size = 18,
  }) {
    for (var i = 0; i < n; i++) {
      emit(
        x: at.dx + r(-20, 20),
        y: at.dy + r(-5, 5),
        z: z,
        vx: r(-20, 20),
        vz: r(20, 60),
        life: r(1.2, 2.2),
        size: r(0.7, 1.3) * size,
        color: color,
        kind: PKind.smoke,
        drag: 0.6,
      );
    }
  }

  // ---------------- simulation ----------------

  void update(double dt) {
    var i = 0;
    while (i < _count) {
      final p = _ps[i];
      p.life -= dt;
      if (p.life <= 0) {
        // swap-remove
        final last = _ps[_count - 1];
        _ps[_count - 1] = p;
        _ps[i] = last;
        _count--;
        continue;
      }
      final d = 1 - math.min(1, p.drag * dt);
      p.vx *= d;
      p.vy *= d;
      p.vz = p.vz * d - p.gravity * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.z += p.vz * dt;
      if (p.z < 0 && p.gravity > 0) {
        p.z = 0;
        p.vz = -p.vz * 0.3;
        p.vx *= 0.6;
        p.vy *= 0.6;
      }
      p.rot += p.spin * dt;
      i++;
    }
  }

  void render(Canvas canvas) {
    for (var i = 0; i < _count; i++) {
      final p = _ps[i];
      final t = p.life / p.max; // 1 -> 0
      final x = p.x;
      final y = p.y - p.z;
      switch (p.kind) {
        case PKind.dot:
        case PKind.droplet:
          _paint.color = p.color.withValues(
            alpha: p.color.a * math.min(1, t * 2),
          );
          canvas.drawCircle(Offset(x, y), p.size, _paint);
        case PKind.sparkle:
          _paint.color = p.color.withValues(alpha: math.min(1, t * 2));
          final s = p.size * (0.5 + 0.5 * t);
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate(p.rot);
          canvas.drawRect(
            Rect.fromCenter(
              center: Offset.zero,
              width: s * 2.4,
              height: s * 0.55,
            ),
            _paint,
          );
          canvas.drawRect(
            Rect.fromCenter(
              center: Offset.zero,
              width: s * 0.55,
              height: s * 2.4,
            ),
            _paint,
          );
          canvas.restore();
        case PKind.leaf:
        case PKind.petal:
        case PKind.confetti:
          _paint.color = p.color.withValues(alpha: math.min(1, t * 3));
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate(p.rot);
          canvas.scale(p.size * 0.6, p.size);
          canvas.drawPath(_leaf, _paint);
          canvas.restore();
        case PKind.smoke:
          final grow = 1 + (1 - t) * 1.6;
          _paint.color = p.color.withValues(alpha: p.color.a * t * 0.8);
          canvas.drawCircle(Offset(x, y), p.size * grow, _paint);
        case PKind.dust:
          _paint.color = p.color.withValues(alpha: 0.5 * t);
          canvas.drawCircle(Offset(x, y), p.size * (1.6 - t * 0.6), _paint);
      }
    }
  }

  void clear() => _count = 0;
}

/// Floating "+100" style text in world space.
class FloatingTexts {
  final List<_FT> _items = [];

  void add(
    String text,
    Offset at,
    Color color, {
    double size = 30,
    double life = 1.3,
  }) {
    if (_items.length > 24) _items.removeAt(0);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Arial Rounded MT Bold',
          fontSize: size,
          color: color,
          fontWeight: FontWeight.w900,
          shadows: const [
            Shadow(
              color: Color(0xAA102C24),
              offset: Offset(0, 3),
              blurRadius: 6,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    _items.add(_FT(tp, at, life));
  }

  void update(double dt) {
    for (final f in _items) {
      f.t += dt;
    }
    _items.removeWhere((f) => f.t >= f.life);
  }

  void render(Canvas canvas) {
    for (final f in _items) {
      final k = f.t / f.life;
      final rise = 70 * Curves.easeOutCubic.transform(math.min(1, k * 1.3));
      final pop = k < 0.12 ? Curves.easeOutBack.transform(k / 0.12) : 1.0;
      final alpha = k > 0.7 ? (1 - (k - 0.7) / 0.3) : 1.0;
      canvas.save();
      canvas.translate(f.at.dx, f.at.dy - rise);
      canvas.scale(pop);
      final fade = alpha < 0.98;
      if (fade) {
        // Bounded layer (an unbounded one costs a full-screen pass).
        canvas.saveLayer(
          Rect.fromCenter(center: Offset.zero, width: f.tp.width + 12, height: f.tp.height + 12),
          Paint()..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0, 1)),
        );
      }
      f.tp.paint(canvas, Offset(-f.tp.width / 2, -f.tp.height / 2));
      if (fade) canvas.restore();
      canvas.restore();
    }
  }
}

class _FT {
  _FT(this.tp, this.at, this.life);
  final TextPainter tp;
  final Offset at;
  final double life;
  double t = 0;
}
