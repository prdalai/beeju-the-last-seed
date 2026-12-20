import 'dart:math' as math;
import 'dart:ui';

import 'city_util.dart';

/// The park lake: stone + soft-mud banks (cached per rect), animated water
/// whose colour runs from murky purple-brown with trash and foam to clear
/// sparkling blue with lily pads, lotus flowers and fish.
class LakeArt {
  LakeArt._();

  static Rect? _cachedRect;
  static Picture? _bank;
  static Path? _water;
  static Path? _innerWall;
  static List<_Float>? _trash;
  static List<_Float>? _lilies;
  static List<_Float>? _reeds;
  static List<(Offset, double, double)>? _foam;

  static void _build(Rect rect) {
    _cachedRect = rect;
    final rng = Rng(61);
    final water = Path()..addOval(rect);
    _water = water;
    // Far inner wall of the basin (the bank's vertical face seen from above).
    _innerWall = Path.combine(
      PathOperation.difference,
      water,
      Path()..addOval(rect.shift(Offset(0, rect.height * 0.06)).deflate(2)),
    );
    _bank = recordPicture((c) {
      final outer = rect.inflate(30);
      // Soft mud ring.
      c.drawOval(
        outer.shift(const Offset(0, 8)),
        solid(const Color(0x33302010)),
      );
      c.drawOval(
        outer,
        Paint()
          ..shader = Gradient.radial(
            rect.center,
            outer.width / 2,
            [
              const Color(0xFF8C6A4C),
              const Color(0xFFA9845E),
              const Color(0xFF9C7754),
            ],
            const [0, 0.8, 1],
          ),
      );
      // Ring of rounded clay stones.
      final n = 46;
      final stones = <(Offset, double, Color)>[];
      for (var i = 0; i < n; i++) {
        final a = i / n * math.pi * 2 + rng.range(-0.03, 0.03);
        final rx = rect.width / 2 + 16 + rng.range(-5, 5);
        final ry = rect.height / 2 + 14 + rng.range(-4, 4);
        final p = rect.center + Offset(math.cos(a) * rx, math.sin(a) * ry);
        final s = rng.range(13, 22);
        final col = rng.pick(const [
          Color(0xFFB8AFA4),
          Color(0xFFA49A90),
          Color(0xFFC7BEB2),
          Color(0xFF9C948C),
        ]);
        stones.add((p, s, col));
      }
      // Draw far stones first so the near ones overlap (y-sort).
      stones.sort((a, b) => a.$1.dy.compareTo(b.$1.dy));
      for (final (p, s, col) in stones) {
        final r = RRect.fromRectAndRadius(
          Rect.fromCenter(center: p, width: s * 1.5, height: s),
          Radius.circular(s * 0.45),
        );
        c.drawRRect(
          r.shift(const Offset(1.5, 3)),
          solid(const Color(0x33201810)),
        );
        clayRRect(c, r, col, outline: 1.5, light: 0.25);
      }
    });
    // Floating trash: bottles, bags, cans, foam (each fades at its own level).
    final trash = <_Float>[];
    for (var i = 0; i < 16; i++) {
      final a = rng.range(0, math.pi * 2);
      final d = math.sqrt(rng.next()) * 0.82;
      trash.add(
        _Float(
          Offset(
            rect.center.dx + math.cos(a) * d * rect.width / 2,
            rect.center.dy + math.sin(a) * d * rect.height / 2,
          ),
          rng.range(0.1, 0.85),
          rng.nextInt(4),
          rng.range(0, 6.28),
        ),
      );
    }
    _trash = trash;
    final lilies = <_Float>[];
    for (var i = 0; i < 14; i++) {
      final a = rng.range(0, math.pi * 2);
      final d = rng.range(0.45, 0.86);
      lilies.add(
        _Float(
          Offset(
            rect.center.dx + math.cos(a) * d * rect.width / 2,
            rect.center.dy + math.sin(a) * d * rect.height / 2,
          ),
          rng.range(0.15, 0.75),
          rng.nextInt(3),
          rng.range(0, 6.28),
        ),
      );
    }
    _lilies = lilies;
    final reeds = <_Float>[];
    for (var i = 0; i < 9; i++) {
      final a =
          math.pi * (0.95 + rng.range(-0.3, 1.0)) +
          (i.isEven ? math.pi * 0.9 : 0);
      reeds.add(
        _Float(
          rect.center +
              Offset(
                math.cos(a) * (rect.width / 2 + 6),
                math.sin(a) * (rect.height / 2 + 4),
              ),
          rng.range(0.1, 0.7),
          rng.nextInt(3),
          rng.range(0, 6.28),
        ),
      );
    }
    _reeds = reeds;
    // Irregular foam clumps hugging parts of the shore.
    final foam = <(Offset, double, double)>[];
    for (var k = 0; k < 9; k++) {
      final a = rng.range(0, math.pi * 2);
      final n = 2 + rng.nextInt(4);
      for (var j = 0; j < n; j++) {
        final aa = a + j * rng.range(0.03, 0.07);
        final inset = rng.range(10, 22);
        foam.add((
          rect.center +
              Offset(
                math.cos(aa) * (rect.width / 2 - inset),
                math.sin(aa) * (rect.height / 2 - inset * 0.7),
              ),
          rng.range(3, 7.5),
          rng.range(0, 6.28),
        ));
      }
    }
    _foam = foam;
  }

  static final Paint _p = Paint();

  static void paint(
    Canvas c,
    Rect rect,
    double pollution,
    double t,
    List<(Offset, double)> ripples,
  ) {
    if (rect != _cachedRect) _build(rect);
    final p = clamp01(pollution);
    final clean = 1 - p;
    c.drawPicture(_bank!);

    // Water body.
    final deep = lerpC(const Color(0xFF1A7FB0), const Color(0xFF4A3550), p);
    final shallow = lerpC(const Color(0xFF6FD8EE), const Color(0xFF7A6448), p);
    c.drawOval(
      rect,
      Paint()
        ..shader = Gradient.radial(
          rect.center.translate(0, rect.height * 0.08),
          rect.width * 0.55,
          [deep, lerpC(deep, shallow, 0.55), shallow],
          const [0, 0.6, 1],
        ),
    );
    c.save();
    c.clipPath(_water!);
    // Inner wall shadow at the far edge.
    _p.color = withA(
      lerpC(const Color(0xFF0E4F70), const Color(0xFF3A2A2E), p),
      0.55,
    );
    c.drawPath(_innerWall!, _p);
    // Sky reflection band near the far side.
    _p.color = withA(
      lerpC(const Color(0xFFBFEFFF), const Color(0xFF9A8A90), p),
      0.25 + 0.15 * clean,
    );
    c.drawOval(
      Rect.fromLTWH(
        rect.left + rect.width * 0.18,
        rect.top + rect.height * 0.12,
        rect.width * 0.5,
        rect.height * 0.12,
      ),
      _p,
    );

    // Oily sheen swirls when polluted.
    if (p > 0.05) {
      for (var i = 0; i < 5; i++) {
        final ctr =
            rect.center +
            Offset(
              math.cos(i * 1.7 + t * 0.05) * rect.width * 0.25,
              math.sin(i * 2.3) * rect.height * 0.25,
            );
        _p.color = withA(
          i.isEven ? const Color(0xFF8C6BB0) : const Color(0xFF6BA08A),
          0.22 * p,
        );
        _p.style = PaintingStyle.stroke;
        _p.strokeWidth = 3;
        c.drawArc(
          Rect.fromCenter(center: ctr, width: 70 + i * 8, height: 26 + i * 3),
          t * 0.2 + i,
          3.6,
          false,
          _p,
        );
        _p.style = PaintingStyle.fill;
      }
    }
    // Gentle wave highlights drifting across.
    _p
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.4;
    for (var i = 0; i < 12; i++) {
      final fx = ((i * 0.37 + t * 0.012 * (1 + (i % 3) * 0.3)) % 1.0);
      final fy = (i * 0.61) % 1.0;
      final x = rect.left + fx * rect.width;
      final y = rect.top + rect.height * (0.18 + fy * 0.7);
      final w = 14 + (i % 4) * 7.0;
      _p.color = withA(
        const Color(0xFFFFFFFF),
        (0.1 + 0.35 * clean) * math.sin(fx * math.pi),
      );
      c.drawArc(
        Rect.fromCenter(center: Offset(x, y), width: w, height: 6),
        math.pi * 1.1,
        math.pi * 0.8,
        false,
        _p,
      );
    }
    _p.style = PaintingStyle.fill;

    // Fish shadows gliding under clear water.
    final fishA = smoothstep(0.65, 0.95, clean);
    if (fishA > 0) {
      for (var i = 0; i < 3; i++) {
        final a = t * (0.25 + i * 0.07) + i * 2.1;
        final pos =
            rect.center +
            Offset(
              math.cos(a) * rect.width * (0.22 + i * 0.06),
              math.sin(a) * rect.height * (0.2 + i * 0.05),
            );
        c.save();
        c.translate(pos.dx, pos.dy);
        c.rotate(a + math.pi / 2);
        _p.color = withA(
          i == 1 ? const Color(0xFFFF9A3C) : const Color(0xFF0F5A80),
          0.45 * fishA,
        );
        c.drawOval(const Rect.fromLTWH(-11, -4, 22, 8), _p);
        c.drawPath(
          Path()
            ..moveTo(-10, 0)
            ..lineTo(-17, -5)
            ..lineTo(-17, 5)
            ..close(),
          _p,
        );
        c.restore();
      }
    }

    // Foam crusts near the banks.
    if (p > 0.05) {
      final fa = smoothstep(0.15, 0.8, p);
      for (final (pos, rad, ph) in _foam!) {
        final wob = math.sin(t * 0.8 + ph) * 1.5;
        _p.color = withA(const Color(0xFFB9AE9C), 0.6 * fa);
        c.drawCircle(pos.translate(wob + 1, 1.5), rad, _p);
        _p.color = withA(const Color(0xFFEDE6DA), 0.8 * fa);
        c.drawCircle(pos.translate(wob, 0), rad, _p);
      }
    }
    // Floating trash.
    for (final f in _trash!) {
      final s = smoothstep(f.th - 0.12, f.th + 0.05, p);
      if (s <= 0) continue;
      final bob = math.sin(t * 1.4 + f.phase) * 2;
      c.save();
      c.translate(f.pos.dx + math.sin(t * 0.3 + f.phase) * 6, f.pos.dy + bob);
      c.rotate(math.sin(t * 0.5 + f.phase) * 0.3 + f.phase);
      c.scale(s * 1.5);
      _trashItem(c, f.kind);
      c.restore();
    }
    // Lily pads + lotus.
    for (final l in _lilies!) {
      final s = smoothstep(l.th, l.th + 0.2, clean);
      if (s <= 0) continue;
      c.save();
      c.translate(l.pos.dx + math.sin(t * 0.4 + l.phase) * 2, l.pos.dy);
      c.scale(s);
      final pad = Path()
        ..moveTo(0, 0)
        ..arcTo(
          const Rect.fromLTWH(-16, -9, 32, 18),
          l.phase + 0.35,
          math.pi * 2 - 0.7,
          false,
        )
        ..close();
      _p.color = const Color(0x33003040);
      c.drawPath(pad.shift(const Offset(1, 2)), _p);
      _p.color = const Color(0xFF4FA347);
      c.drawPath(pad, _p);
      _p.color = const Color(0xFF8FD468);
      c.drawOval(const Rect.fromLTWH(-9, -6, 10, 4), _p);
      if (l.kind == 0 && clean > 0.6) {
        final b = smoothstep(0.6, 0.9, clean);
        _p.color = const Color(0xFFFF9FC0);
        for (var k = 0; k < 5; k++) {
          final ang = -math.pi / 2 + (k - 2) * 0.5;
          c.drawOval(
            Rect.fromCenter(
              center: Offset(math.cos(ang) * 5 * b, -6 + math.sin(ang) * 5 * b),
              width: 6 * b,
              height: 10 * b,
            ),
            _p,
          );
        }
        _p.color = const Color(0xFFFFD447);
        c.drawCircle(Offset(0, -5 * b), 2.4 * b, _p);
      }
      c.restore();
    }
    // Sparkles on clean water.
    if (clean > 0.4) {
      final a = smoothstep(0.4, 0.9, clean);
      _p.color = const Color(0xFFFFFFFF);
      for (var i = 0; i < 9; i++) {
        final tw = math.sin(t * 2.6 + i * 1.9);
        if (tw < 0.4) continue;
        final pos = Offset(
          rect.left + rect.width * ((i * 0.29 + 0.13) % 0.8 + 0.1),
          rect.top + rect.height * ((i * 0.47 + 0.2) % 0.6 + 0.2),
        );
        final s = (tw - 0.4) * 9 * a;
        _p.color = withA(const Color(0xFFFFFFFF), a);
        c.drawPath(
          Path()
            ..moveTo(pos.dx, pos.dy - s)
            ..lineTo(pos.dx + s * 0.22, pos.dy)
            ..lineTo(pos.dx, pos.dy + s)
            ..lineTo(pos.dx - s * 0.22, pos.dy)
            ..close()
            ..moveTo(pos.dx - s * 0.7, pos.dy)
            ..lineTo(pos.dx, pos.dy + s * 0.15)
            ..lineTo(pos.dx + s * 0.7, pos.dy)
            ..lineTo(pos.dx, pos.dy - s * 0.15)
            ..close(),
          _p,
        );
      }
    }
    // Ripples (expanding flattened rings).
    _p
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final (ctr, age) in ripples) {
      final a = clamp01(age);
      for (var k = 0; k < 2; k++) {
        final ag = a - k * 0.18;
        if (ag <= 0) continue;
        final rad = 8 + ag * 70;
        _p
          ..strokeWidth = 3.2 * (1 - ag) + 0.8
          ..color = withA(
            lerpC(const Color(0xFFFFFFFF), const Color(0xFFD8C8B8), p),
            (1 - ag) * 0.85,
          );
        c.drawOval(
          Rect.fromCenter(center: ctr, width: rad * 2, height: rad * 1.1),
          _p,
        );
      }
    }
    _p.style = PaintingStyle.fill;
    c.restore();

    // Soft rim where water meets the bank.
    c.drawOval(
      rect,
      stroke(
        withA(lerpC(const Color(0xFFDFF7FF), const Color(0xFF6A5444), p), 0.6),
        2.5,
      ),
    );
    // Reeds / cattails around the edge (dry stubs when polluted).
    for (final r in _reeds!) {
      final g = smoothstep(r.th, r.th + 0.25, clean);
      final h = 10 + 26 * g;
      final col = lerpC(const Color(0xFF8C7A5A), const Color(0xFF3F8C3A), g);
      final sw = math.sin(t * 1.2 + r.phase) * 2.5 * g;
      final rs = stroke(col, 2.2);
      for (var k = -1; k <= 1; k++) {
        final base = r.pos.translate(k * 5.0, 0);
        c.drawLine(
          base,
          base.translate(sw + k * 3, -h * (k == 0 ? 1 : 0.8)),
          rs,
        );
      }
      if (g > 0.5) {
        _p.color = const Color(0xFF8A5A3A);
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: r.pos.translate(sw, -h + 4),
              width: 4.5,
              height: 11,
            ),
            const Radius.circular(2.5),
          ),
          _p,
        );
      }
    }
  }

  static void _trashItem(Canvas c, int kind) {
    switch (kind) {
      case 0: // plastic bottle
        _p.color = const Color(0xCCBFE3EE);
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-10, -4, 18, 8),
            const Radius.circular(4),
          ),
          _p,
        );
        _p.color = const Color(0xFF3E9BD6);
        c.drawRect(const Rect.fromLTWH(8, -2, 4, 4), _p);
        _p.color = const Color(0x88FFFFFF);
        c.drawRect(const Rect.fromLTWH(-7, -3, 10, 2), _p);
      case 1: // plastic bag
        _p.color = const Color(0xBBEDEAE4);
        c.drawPath(
          Path()
            ..moveTo(-9, 4)
            ..quadraticBezierTo(-11, -6, -3, -7)
            ..lineTo(3, -7)
            ..quadraticBezierTo(11, -6, 9, 4)
            ..close(),
          _p,
        );
        _p.color = const Color(0x55A0A0A0);
        c.drawLine(
          const Offset(-3, -6),
          const Offset(-1, 3),
          _p..strokeWidth = 1.2,
        );
      case 2: // can
        _p.color = const Color(0xFFD9434E);
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-7, -4, 14, 8),
            const Radius.circular(2),
          ),
          _p,
        );
        _p.color = const Color(0xFFC9C9C9);
        c.drawRect(const Rect.fromLTWH(-7, -4, 3, 8), _p);
      default: // foam clump
        _p.color = const Color(0xE6EDE6DA);
        c.drawCircle(const Offset(-4, 0), 5, _p);
        c.drawCircle(const Offset(3, -1), 6, _p);
        c.drawCircle(const Offset(8, 2), 3.5, _p);
    }
  }
}

class _Float {
  _Float(this.pos, this.th, this.kind, this.phase);
  final Offset pos;
  final double th;
  final int kind;
  final double phase;
}
