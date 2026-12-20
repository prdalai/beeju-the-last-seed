import 'dart:math' as math;
import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';

enum DhuaanAttack { none, tornado, garbageRain, smokeWave }

double _c01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

double _ss(double a, double b, double x) {
  final t = _c01((x - a) / (b - a));
  return t * t * (3 - 2 * t);
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

double _hash(int i) {
  final v = math.sin(i * 12.9898 + 78.233) * 43758.5453;
  return v - v.floorToDouble();
}

// ---------------------------------------------------------------------------
// smoke palette
// ---------------------------------------------------------------------------

const _smokeDark = Color(0xFF261C2E);
const _smokeBody = Color(0xFF4A3B5A);
const _smokeMid = Color(0xFF6B5A7C);
const _smokePale = Color(0xFFC9C3CE);
const _ember = Color(0xFFFF8A2A);
const _emberHot = Color(0xFFFFD27A);

Gradient _puffShader(Color light, Color mid, Color dark) => Gradient.radial(
  const Offset(-0.32, -0.42),
  1.45,
  [light, mid, dark],
  const [0.0, 0.5, 1.0],
);

final Paint _fill = Paint()..isAntiAlias = true;
final Paint _line = Paint()
  ..isAntiAlias = true
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// Unit-circle smoke puff drawn at [c] with radius [r].
void _puff(
  Canvas canvas,
  Offset c,
  double r,
  Shader shader, {
  double alpha = 1,
  ColorFilter? filter,
}) {
  if (r <= 0.3 || alpha <= 0.004) return;
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.scale(r);
  _fill
    ..shader = shader
    ..colorFilter = filter
    ..color = Color.fromRGBO(0, 0, 0, _c01(alpha));
  canvas.drawCircle(Offset.zero, 1, _fill);
  _fill
    ..shader = null
    ..colorFilter = null;
  canvas.restore();
}

final Gradient _staticDark = _puffShader(_smokeMid, _smokeBody, _smokeDark);
final Gradient _glowShader = Gradient.radial(
  Offset.zero,
  1,
  const [Color(0xAAFF9A3A), Color(0x44FF7A1A), Color(0x00FF6A10)],
  const [0.0, 0.45, 1.0],
);

// ---------------------------------------------------------------------------
// debris (shared by the monster, tornado, garbage drop and smoke wave)
// ---------------------------------------------------------------------------

enum _Junk { bottle, bag, paper, can, metal, packet }

void _paintJunk(
  Canvas canvas,
  _Junk kind,
  double size,
  double rot, {
  double alpha = 1,
  double t = 0,
}) {
  if (size <= 0.5 || alpha <= 0.01) return;
  canvas.save();
  canvas.rotate(rot);
  canvas.scale(size / 30);
  Color a(Color c) => c.withValues(alpha: c.a * alpha);
  _fill.shader = null;
  _line.shader = null;
  switch (kind) {
    case _Junk.bottle:
      final body = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-7, -12, 14, 24),
        const Radius.circular(5),
      );
      _fill.color = a(const Color(0xFF5E9AB0));
      canvas.drawRRect(body.shift(const Offset(1, 1.2)), _fill);
      _fill.color = a(const Color(0xDDB4E4F0));
      canvas.drawRRect(body, _fill);
      _fill.color = a(const Color(0xFFB4E4F0));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-3.5, -17, 7, 6),
          const Radius.circular(2),
        ),
        _fill,
      );
      _fill.color = a(const Color(0xFF2F7FD0));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-4, -20, 8, 4),
          const Radius.circular(1.5),
        ),
        _fill,
      );
      _fill.color = a(BeejuPalette.dangerCoral);
      canvas.drawRect(const Rect.fromLTWH(-7, -3, 14, 7), _fill);
      _fill.color = a(const Color(0xCCFFFFFF));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-5, -10, 2.5, 18),
          const Radius.circular(1),
        ),
        _fill,
      );
    case _Junk.bag:
      final flap = math.sin(t * 9 + rot) * 2;
      final p = Path()
        ..moveTo(-12, -6)
        ..lineTo(-10, -15)
        ..lineTo(-6, -8)
        ..lineTo(5, -9)
        ..lineTo(9 + flap, -16)
        ..lineTo(12, -6)
        ..cubicTo(15, 4, 10, 12, 1, 12)
        ..cubicTo(-9, 13, -15, 5, -12, -6)
        ..close();
      _fill.color = a(const Color(0xFF9FB0BB));
      canvas.save();
      canvas.translate(1, 1.2);
      canvas.drawPath(p, _fill);
      canvas.restore();
      _fill.color = a(const Color(0xF0F1F5F7));
      canvas.drawPath(p, _fill);
      _fill.color = a(const Color(0xFFE85A9A));
      canvas.drawOval(const Rect.fromLTWH(-5, -1, 10, 6), _fill);
      _line
        ..strokeWidth = 1
        ..color = a(const Color(0xFFA9B7C0));
      canvas.drawLine(const Offset(-6, -4), const Offset(-2, 9), _line);
      canvas.drawLine(const Offset(5, -5), const Offset(7, 7), _line);
    case _Junk.paper:
      final p = Path()
        ..moveTo(-11, -9)
        ..lineTo(-2, -12)
        ..lineTo(1, -9)
        ..lineTo(11, -11)
        ..lineTo(9, 2)
        ..lineTo(12, 9)
        ..lineTo(-3, 11)
        ..lineTo(-6, 8)
        ..lineTo(-12, 9)
        ..close();
      _fill.color = a(const Color(0xFFA89E86));
      canvas.save();
      canvas.translate(1, 1);
      canvas.drawPath(p, _fill);
      canvas.restore();
      _fill.color = a(const Color(0xFFEDE4CC));
      canvas.drawPath(p, _fill);
      _line
        ..strokeWidth = 1.4
        ..color = a(const Color(0xFF8E8572));
      for (var i = 0; i < 4; i++) {
        final y = -6.0 + i * 4;
        canvas.drawLine(
          Offset(-8, y),
          Offset(i.isEven ? 6 : 2, y - 0.5),
          _line,
        );
      }
    case _Junk.can:
      final body = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-6.5, -10, 13, 20),
        const Radius.circular(3),
      );
      _fill.color = a(const Color(0xFF7D8590));
      canvas.drawRRect(body.shift(const Offset(1, 1)), _fill);
      _fill.color = a(const Color(0xFFCCD3DA));
      canvas.drawRRect(body, _fill);
      _fill.color = a(const Color(0xFFD8383C));
      canvas.drawRect(const Rect.fromLTWH(-6.5, -5, 13, 9), _fill);
      _fill.color = a(const Color(0xFFFFFFFF));
      canvas.drawRect(const Rect.fromLTWH(-4.5, -9, 2, 17), _fill);
      // dent
      _fill.color = a(const Color(0xFF9A1E24));
      canvas.drawOval(const Rect.fromLTWH(1, -3, 5, 4), _fill);
    case _Junk.metal:
      // a rusty bolt + nut
      _fill.color = a(const Color(0xFF6E6A66));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-3, -12, 6, 22),
          const Radius.circular(1.5),
        ),
        _fill,
      );
      _line
        ..strokeWidth = 1
        ..color = a(const Color(0xFF4A4642));
      for (var i = 0; i < 5; i++) {
        canvas.drawLine(
          Offset(-3, -9.0 + i * 3.6),
          Offset(3, -7.5 + i * 3.6),
          _line,
        );
      }
      final hex = Path();
      for (var i = 0; i < 6; i++) {
        final an = i * math.pi / 3;
        final pt = Offset(math.cos(an) * 8, math.sin(an) * 8 - 12);
        i == 0 ? hex.moveTo(pt.dx, pt.dy) : hex.lineTo(pt.dx, pt.dy);
      }
      hex.close();
      _fill.color = a(const Color(0xFF9A948C));
      canvas.drawPath(hex, _fill);
      _fill.color = a(const Color(0xFFB0602E));
      canvas.drawCircle(const Offset(3, -10), 2.4, _fill);
      canvas.drawCircle(const Offset(-1, 4), 1.6, _fill);
      _fill.color = a(const Color(0xFF3A3634));
      canvas.drawCircle(const Offset(0, -12), 3, _fill);
    case _Junk.packet:
      final p = Path()
        ..moveTo(-12, -8)
        ..lineTo(-9, -10)
        ..lineTo(-6, -8)
        ..lineTo(-3, -10)
        ..lineTo(0, -8)
        ..lineTo(3, -10)
        ..lineTo(6, -8)
        ..lineTo(9, -10)
        ..lineTo(12, -8)
        ..lineTo(11, 8)
        ..lineTo(8, 10)
        ..lineTo(4, 8)
        ..lineTo(0, 10)
        ..lineTo(-4, 8)
        ..lineTo(-8, 10)
        ..lineTo(-11, 8)
        ..close();
      _fill.color = a(const Color(0xFFB0661A));
      canvas.save();
      canvas.translate(1, 1);
      canvas.drawPath(p, _fill);
      canvas.restore();
      _fill.color = a(const Color(0xFFFFA62B));
      canvas.drawPath(p, _fill);
      _fill.color = a(const Color(0xFFFFE066));
      canvas.drawCircle(const Offset(-2, 0), 5, _fill);
      _fill.color = a(const Color(0xFFD8383C));
      canvas.drawRect(const Rect.fromLTWH(-10, 5, 20, 2.5), _fill);
  }
  canvas.restore();
}

void _sparkle(Canvas canvas, Offset p, double r, Color c) {
  if (r <= 0.2) return;
  _fill
    ..shader = null
    ..color = c.withValues(alpha: c.a * 0.35);
  canvas.drawCircle(p, r * 0.9, _fill);
  _fill.color = c;
  final s = Path()
    ..moveTo(p.dx, p.dy - r)
    ..lineTo(p.dx + r * 0.22, p.dy - r * 0.22)
    ..lineTo(p.dx + r, p.dy)
    ..lineTo(p.dx + r * 0.22, p.dy + r * 0.22)
    ..lineTo(p.dx, p.dy + r)
    ..lineTo(p.dx - r * 0.22, p.dy + r * 0.22)
    ..lineTo(p.dx - r, p.dy)
    ..lineTo(p.dx - r * 0.22, p.dy - r * 0.22)
    ..close();
  canvas.drawPath(s, _fill);
}

// ---------------------------------------------------------------------------
// the monster
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// cohesive smoke masses (union of circles + gradient + billow creases)
// ---------------------------------------------------------------------------

class _Mass {
  final List<Offset> c = [];
  final List<double> r = [];
  final List<int> flags = []; // 1 = highlight lobe, 2 = billow crease

  void clear() {
    c.clear();
    r.clear();
    flags.clear();
  }

  void add(Offset p, double rr, [int f = 0]) {
    if (rr <= 0.5) return;
    c.add(p);
    r.add(rr);
    flags.add(f);
  }
}

final Path _massInk = Path();
final Path _massBody = Path();

void _drawMass(
  Canvas canvas,
  _Mass m,
  Shader shader, {
  required Color ink,
  double inkW = 5,
  double alpha = 1,
  Color? hi,
  Color? crease,
  double flash = 0,
}) {
  if (alpha <= 0.004 || m.c.isEmpty) return;
  _massInk.reset();
  _massBody.reset();
  for (var i = 0; i < m.c.length; i++) {
    _massInk.addOval(Rect.fromCircle(center: m.c[i], radius: m.r[i] + inkW));
    _massBody.addOval(Rect.fromCircle(center: m.c[i], radius: m.r[i]));
  }
  _fill
    ..shader = null
    ..color = ink.withValues(alpha: ink.a * alpha);
  canvas.drawPath(_massInk, _fill);
  _fill
    ..shader = shader
    ..color = Color.fromRGBO(0, 0, 0, _c01(alpha));
  canvas.drawPath(_massBody, _fill);
  _fill.shader = null;
  if (crease != null) {
    _line
      ..shader = null
      ..color = crease.withValues(alpha: crease.a * alpha);
    for (var i = 0; i < m.c.length; i++) {
      if (m.flags[i] & 2 == 0) continue;
      final r = m.r[i];
      _line.strokeWidth = math.max(1.6, r * 0.055);
      canvas.drawArc(
        Rect.fromCircle(center: m.c[i], radius: r * 0.9),
        math.pi * 0.18,
        math.pi * 0.58,
        false,
        _line,
      );
    }
  }
  if (hi != null) {
    for (var i = 0; i < m.c.length; i++) {
      if (m.flags[i] & 1 == 0) continue;
      final r = m.r[i];
      final c = m.c[i];
      _fill.color = hi.withValues(alpha: hi.a * alpha);
      canvas.drawCircle(c + Offset(-r * 0.22, -r * 0.28), r * 0.55, _fill);
    }
  }
  if (flash > 0.01) {
    _fill.color = const Color(
      0xFFFFF4EA,
    ).withValues(alpha: _c01(flash) * alpha);
    canvas.drawPath(_massBody, _fill);
  }
}

final Gradient _wispShader = Gradient.radial(
  Offset.zero,
  1,
  const [Color(0x88A99BB8), Color(0x44A99BB8), Color(0x00A99BB8)],
  const [0.0, 0.55, 1.0],
);

final Gradient _wispDark = Gradient.radial(
  Offset.zero,
  1,
  const [Color(0xAA4A3B5A), Color(0x554A3B5A), Color(0x004A3B5A)],
  const [0.0, 0.55, 1.0],
);

final Gradient _wispPale = Gradient.radial(
  Offset.zero,
  1,
  const [Color(0x88E4DEEA), Color(0x40D8D0E0), Color(0x00D8D0E0)],
  const [0.0, 0.55, 1.0],
);

/// A soft, edge-less smoke wisp (for dissipating smoke).
void _wisp(
  Canvas canvas,
  Offset c,
  double r,
  double alpha, {
  bool dark = false,
}) {
  _puff(canvas, c, r, dark ? _wispDark : _wispShader, alpha: alpha);
}

// ---------------------------------------------------------------------------
// the monster
// ---------------------------------------------------------------------------

class _Puff {
  _Puff(this.base, this.r, this.phase, this.layer, this.drift, this.flags);
  final Offset base;
  final double r, phase;
  final int layer; // 0 back, 1 belly, 2 body, 3 caps
  final Offset drift;
  final int flags;
}

class _Debris {
  _Debris(this.kind, this.a0, this.yOff, this.speed, this.size, this.spin);
  final _Junk kind;
  final double a0, yOff, speed, size, spin;
}

/// Dhuaan, the pollution monster. Origin = centre of the cloud body.
/// At hp 1 the body is ~520 units wide.
class DhuaanRig {
  DhuaanRig() {
    _build();
  }

  /// 0..1 health; lower = smaller, paler, more broken up.
  double hp = 1;

  /// 0..1 emergence from behind the skyline (0 hidden, 1 fully risen).
  double rise = 0;

  /// The attack being wound up / performed, and its 0..1 progress.
  DhuaanAttack attack = DhuaanAttack.none;
  double attackProgress = 0;

  /// 0..1 final defeat: breaks apart into falling debris and clearing smoke.
  double defeat = 0;

  /// Point (relative to origin) the eyes look at (usually Beeju).
  Offset lookAt = Offset.zero;

  /// Seconds of animation time (advanced by [update]).
  double time = 0;

  /// Mouth centre relative to the origin at the current pose (useful for
  /// spawning attack effects). Updated by [render].
  Offset mouth = const Offset(0, 60);

  double _hit = 0;
  Offset _lookSm = Offset.zero;

  final List<_Puff> _puffs = [];
  final List<_Debris> _debris = [];
  final List<Offset> _embers = [];
  final _Mass _back = _Mass();
  final _Mass _front = _Mass();

  double _shKey = -1;
  late Gradient _shBack, _shFront;
  late Color _hiCol, _creaseCol, _inkCol;

  /// Recoil + flash when damaged.
  void hit() {
    _hit = 1;
  }

  void update(double dt) {
    time += dt;
    _hit = math.max(0, _hit - dt * 2.4);
    final target = lookAt.distance < 1 ? Offset.zero : lookAt / lookAt.distance;
    _lookSm = Offset.lerp(_lookSm, target, _c01(dt * 6))!;
  }

  void _build() {
    final rnd = math.Random(4242);
    double r(double a, double b) => a + rnd.nextDouble() * (b - a);
    Offset drift(Offset p) {
      final d = p.distance < 1 ? const Offset(0, -1) : p / p.distance;
      return Offset(d.dx * r(0.7, 1.2), d.dy * 0.6 - r(0.3, 0.8));
    }

    // back silhouette ring (darker lobes peeking out behind)
    for (var i = 0; i < 12; i++) {
      final a = -math.pi + i * 2 * math.pi / 12 + r(-0.12, 0.12);
      final p = Offset(math.cos(a) * 182, math.sin(a) * 92 - 10);
      _puffs.add(_Puff(p, r(62, 84), r(0, 6.28), 0, drift(p), 0));
    }
    // belly
    for (var i = 0; i < 6; i++) {
      final p = Offset(-150 + i * 60 + r(-10, 10), 72 + r(-8, 10));
      _puffs.add(_Puff(p, r(42, 54), r(0, 6.28), 1, drift(p), 2));
    }
    // main body mass
    _puffs.add(_Puff(const Offset(0, 4), 126, 0, 2, const Offset(0, -0.4), 0));
    for (var i = 0; i < 7; i++) {
      final a = -math.pi + i * 2 * math.pi / 7 + r(-0.2, 0.2);
      final p = Offset(math.cos(a) * 128, math.sin(a) * 50 + 10);
      _puffs.add(
        _Puff(p, r(66, 84), r(0, 6.28), 2, drift(p), p.dy > 30 ? 2 : 0),
      );
    }
    // cumulus caps on top
    for (var i = 0; i < 7; i++) {
      final x = -170 + i * 57 + r(-10, 10);
      final y = -70 - 40 * math.cos(x / 220 * math.pi / 2) + r(-10, 10);
      final p = Offset(x, y);
      _puffs.add(
        _Puff(p, r(38, 66), r(0, 6.28), 3, drift(p), i.isEven ? 3 : 1),
      );
    }

    const kinds = _Junk.values;
    for (var i = 0; i < 10; i++) {
      _debris.add(
        _Debris(
          kinds[i % kinds.length],
          i * 2 * math.pi / 10 + r(-0.2, 0.2),
          r(-30, 40),
          r(0.35, 0.6),
          r(36, 46),
          r(-1.5, 1.5),
        ),
      );
    }
    for (var i = 0; i < 13; i++) {
      final a = r(0, 6.28);
      final d = math.sqrt(r(0.1, 1));
      _embers.add(Offset(math.cos(a) * 180 * d, math.sin(a) * 70 * d + 20));
    }
  }

  void _shaders() {
    final pale = _c01((1 - hp) * 0.5 + defeat * 0.6);
    final key = (pale * 40).roundToDouble();
    if (key == _shKey) return;
    _shKey = key;
    final k = key / 40;
    Color p(Color c) => Color.lerp(c, _smokePale, k)!;
    _shBack = Gradient.linear(
      const Offset(0, -200),
      const Offset(0, 160),
      [
        p(const Color(0xFF5E4C74)),
        p(const Color(0xFF34283F)),
        p(const Color(0xFF1C1424)),
      ],
      const [0.0, 0.5, 1.0],
    );
    _shFront = Gradient.linear(
      const Offset(0, -190),
      const Offset(0, 150),
      [
        p(const Color(0xFFAE9DC0)),
        p(const Color(0xFF7A6492)),
        p(const Color(0xFF55406C)),
        p(const Color(0xFF2E2238)),
      ],
      const [0.0, 0.3, 0.62, 1.0],
    );
    _hiCol = p(const Color(0xFFC4B4D4)).withValues(alpha: 0.32);
    _creaseCol = p(const Color(0xFF2A1E34)).withValues(alpha: 0.4);
    _inkCol = p(const Color(0xFF1A1220));
  }

  void render(Canvas canvas) {
    _shaders();
    final t = time;
    final p = _c01(attackProgress);
    final atk = attack;
    final inhale = atk == DhuaanAttack.none
        ? 0.0
        : _ss(0, 0.6, p) * (1 - _ss(0.62, 0.72, p));
    final release = atk == DhuaanAttack.none
        ? 0.0
        : _ss(0.6, 0.7, p) * (1 - _ss(0.92, 1.0, p));
    final d = _c01(defeat);
    final h = _hit;

    final size = _lerp(0.62, 1, _c01(hp));
    var sx = size * (1 + 0.1 * inhale + 0.08 * h);
    var sy = size * (1 + 0.1 * inhale - 0.1 * h);
    var tilt = math.sin(t * 0.7) * 0.025;
    var dy = math.sin(t * 1.1) * 9 + (1 - _c01(rise)) * 430;
    var dx = math.sin(t * 0.53) * 10;
    double twist = 0;
    double orbitBoost = 1;
    double orbitLift = 0;
    switch (atk) {
      case DhuaanAttack.tornado:
        twist = inhale * 0.22 + release * 0.3 * math.sin(t * 9);
        sx *= 1 - 0.08 * release;
        tilt += math.sin(t * 9) * 0.04 * release;
      case DhuaanAttack.garbageRain:
        tilt += -0.12 * inhale + 0.1 * release;
        dy -= 34 * inhale;
        orbitBoost = 1 + 0.3 * inhale + 0.2 * release;
        orbitLift = -60 * inhale;
      case DhuaanAttack.smokeWave:
        sx *= 1 + 0.16 * release + 0.04 * inhale;
        sy *= 1 - 0.14 * release;
        dy += 34 * release;
      case DhuaanAttack.none:
        break;
    }
    dy -= 26 * h;
    dx += math.sin(t * 55) * 7 * h;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.rotate(tilt);

    final massA = 1 - _ss(0.0, 0.32, d);
    final wispA = _ss(0.0, 0.16, d) * (1 - _ss(0.45, 1.0, d));

    Offset puffPos(_Puff pf) {
      var b = pf.base * (1 + (1 - hp) * 0.16);
      if (twist != 0) {
        final ang = twist * (b.dx / 260) * (b.dy < 0 ? -1 : 1);
        b = Offset(b.dx, b.dy + ang * 60);
      }
      final wob = Offset(
        math.sin(t * 0.9 + pf.phase) * 7 + math.sin(t * 2.3 + pf.phase * 2) * 2,
        math.cos(t * 1.1 + pf.phase * 1.3) * 6,
      );
      final drift = pf.drift * (math.pow(d, 0.8) * 300);
      return Offset((b.dx + wob.dx) * sx, (b.dy + wob.dy) * sy) + drift;
    }

    double puffR(_Puff pf) =>
        pf.r *
        size *
        (1 + 0.06 * math.sin(t * 1.6 + pf.phase)) *
        _lerp(0.82, 1, hp) *
        (1 + 0.06 * inhale);

    _back.clear();
    _front.clear();
    for (final pf in _puffs) {
      final pos = puffPos(pf);
      final r = puffR(pf);
      (pf.layer == 0 ? _back : _front).add(pos, r, pf.flags);
    }

    // orbiting debris (behind)
    _paintDebrisRing(
      canvas,
      t,
      false,
      sx,
      sy,
      orbitBoost,
      orbitLift,
      release,
      d,
      atk,
    );

    _drawMass(
      canvas,
      _back,
      _shBack,
      ink: _inkCol,
      inkW: 4,
      alpha: massA,
      flash: 0.45 * h,
    );
    _paintTendrils(canvas, t, sx, sy, d, twist + release, massA);
    _drawMass(
      canvas,
      _front,
      _shFront,
      ink: _inkCol,
      inkW: 3,
      alpha: massA,
      hi: _hiCol,
      crease: _creaseCol,
      flash: 0.6 * h,
    );

    if (wispA > 0.01) {
      for (var i = 0; i < _front.c.length; i++) {
        _puff(
          canvas,
          _front.c[i],
          _front.r[i] * (1 + 0.7 * d),
          _wispPale,
          alpha: wispA,
        );
      }
      for (var i = 0; i < _back.c.length; i += 2) {
        _wisp(canvas, _back.c[i], _back.r[i] * (1 + 0.9 * d), wispA * 0.6);
      }
    }

    _paintEmbers(canvas, t, sx, sy, d, inhale + release);
    if (d < 0.6) {
      _paintFace(canvas, t, sx, sy, inhale, release, h, d, atk);
    }
    if (atk == DhuaanAttack.tornado && (inhale + release) > 0.05) {
      _paintSwirlLines(canvas, t, sx, sy, inhale + release);
    }
    if (atk == DhuaanAttack.smokeWave && release > 0.02) {
      _paintExhale(canvas, t, release);
    }
    _paintDebrisRing(
      canvas,
      t,
      true,
      sx,
      sy,
      orbitBoost,
      orbitLift,
      release,
      d,
      atk,
    );
    canvas.restore();
  }

  final Path _ribbon = Path();

  void _paintTendrils(
    Canvas canvas,
    double t,
    double sx,
    double sy,
    double d,
    double spin,
    double alpha,
  ) {
    if (alpha <= 0.01) return;
    const xs = [-158.0, -84.0, -4.0, 78.0, 152.0];
    const lens = [120.0, 150.0, 110.0, 160.0, 125.0];
    for (var i = 0; i < xs.length; i++) {
      const n = 12;
      final left = <Offset>[];
      final right = <Offset>[];
      var pos = Offset(xs[i] * sx, 70 * sy);
      var ang = math.pi / 2 + (xs[i] / 400);
      final seg = lens[i] * sy / n;
      for (var k = 0; k <= n; k++) {
        final u = k / n;
        final w = (30 * math.pow(1 - u, 0.9) + 1.5) * sx.clamp(0.6, 1.2);
        final nrm = Offset(-math.sin(ang), math.cos(ang));
        left.add(pos + nrm * w);
        right.add(pos - nrm * w);
        ang +=
            math.sin(t * 1.5 + i * 1.9 + k * 0.5) * 0.16 * (0.5 + u) +
            spin * 0.12 * (i.isEven ? 1 : -1);
        pos += Offset(math.cos(ang), math.sin(ang)) * seg;
      }
      _ribbon
        ..reset()
        ..addPolygon([...left, ...right.reversed], true);
      final top = 70 * sy;
      _fill
        ..shader = Gradient.linear(
          Offset(0, top),
          Offset(0, top + lens[i] * sy),
          [
            _inkCol.withValues(alpha: alpha),
            const Color(0xFF3A2C48).withValues(alpha: 0.85 * alpha),
            const Color(0xFF6B5A7C).withValues(alpha: 0),
          ],
          const [0.0, 0.5, 1.0],
        )
        ..color = const Color(0xFFFFFFFF);
      canvas.drawPath(_ribbon, _fill);
      _fill.shader = null;
    }
  }

  void _paintEmbers(
    Canvas canvas,
    double t,
    double sx,
    double sy,
    double d,
    double heat,
  ) {
    for (var i = 0; i < _embers.length; i++) {
      final u = (t * 0.22 + i / _embers.length) % 1.0;
      final b = _embers[i];
      final pos = Offset(
        (b.dx + math.sin(t * 1.3 + i) * 8) * sx,
        (b.dy + 30 - u * 80) * sy,
      );
      final a = math.sin(u * math.pi) * (0.55 + 0.45 * math.sin(t * 6 + i * 2));
      final r = (1.8 + _hash(i) * 2.2) * (1 + heat * 0.6);
      if (d > 0.25) {
        _sparkle(
          canvas,
          pos + Offset(0, -d * 120 * _hash(i + 3)),
          r * 2.2 * (1 - d),
          BeejuPalette.warmCream.withValues(alpha: _c01(a)),
        );
        continue;
      }
      _fill
        ..shader = null
        ..color = _ember.withValues(alpha: 0.25 * _c01(a));
      canvas.drawCircle(pos, r * 2.6, _fill);
      _fill.color = _emberHot.withValues(alpha: _c01(a));
      canvas.drawCircle(pos, r, _fill);
    }
  }

  final Path _browPath = Path();

  void _paintBrow(
    Canvas canvas,
    Offset c,
    double side,
    double anger,
    double raise,
    double t,
    double alpha,
  ) {
    // outer end (away from the face centre) and inner end
    final outer = c + Offset(side * 34, -anger * 6 - raise * 0.6);
    final inner = c + Offset(-side * 30, anger * 24 - raise);
    final dir = inner - outer;
    final len = dir.distance;
    final tg = dir / len;
    var n = Offset(tg.dy, -tg.dx);
    if (n.dy > 0) n = -n;
    const k = 12;
    final top = <Offset>[];
    final bot = <Offset>[];
    for (var i = 0; i <= k; i++) {
      final u = i / k;
      final th = _lerp(13, 9, u);
      final bump = 1 + 0.28 * math.pow(math.sin(u * math.pi * 3), 2).toDouble();
      final pt = outer + dir * u + n * (math.sin(u * math.pi) * 4);
      top.add(pt + n * (th * bump) + Offset(0, math.sin(t * 2 + i) * 0.5));
      bot.add(pt - n * th * 0.8);
    }
    _browPath
      ..reset()
      ..addPolygon([...top, ...bot.reversed], true)
      ..addOval(Rect.fromCircle(center: outer, radius: 11))
      ..addOval(Rect.fromCircle(center: inner, radius: 8));
    _fill
      ..shader = null
      ..color = const Color(0xFF1C1424).withValues(alpha: alpha);
    canvas.drawPath(_browPath, _fill);
    _line
      ..shader = null
      ..strokeWidth = 3
      ..color = const Color(0xFF6A5A7E).withValues(alpha: 0.7 * alpha);
    final hl = Path()..moveTo(top[1].dx - n.dx * 3, top[1].dy - n.dy * 3 + 3);
    for (var i = 2; i < k - 1; i++) {
      hl.lineTo(top[i].dx - n.dx * 3, top[i].dy - n.dy * 3 + 3);
    }
    canvas.drawPath(hl, _line);
  }

  void _paintFace(
    Canvas canvas,
    double t,
    double sx,
    double sy,
    double inhale,
    double release,
    double h,
    double d,
    DhuaanAttack atk,
  ) {
    final faceA = 1 - _ss(0.04, 0.32, d);
    canvas.save();
    canvas.translate(0, -8 * sy);
    canvas.scale(sx, sy);

    // mood
    var anger = 0.5 + 0.4 * inhale + 0.25 * release;
    var raise = 0.0;
    var lid = 0.3 - 0.16 * inhale + 0.06 * release;
    if (h > 0) {
      anger = _lerp(anger, -0.5, h);
      raise = 16 * h;
      lid = _lerp(lid, 0.92, h);
    }
    if (d > 0) {
      anger = _lerp(anger, -0.6, _ss(0, 0.3, d));
      lid = _lerp(lid, 0.7, _ss(0, 0.4, d));
    }
    final flare = 1 + 0.7 * inhale + 0.4 * release;
    final look = _lookSm * 9;
    final blink = math.pow(math.sin(t * 0.37 + 0.6).abs(), 60).toDouble();
    lid = _lerp(lid, 1, blink * (1 - h));

    // menacing purple underglow around the face
    canvas.save();
    canvas.translate(0, 10);
    canvas.scale(170, 110);
    _fill
      ..shader = _faceGlow
      ..color = Color.fromRGBO(0, 0, 0, faceA * (0.8 + 0.2 * inhale));
    canvas.drawCircle(Offset.zero, 1, _fill);
    _fill.shader = null;
    canvas.restore();

    for (final side in const [-1.0, 1.0]) {
      final c = Offset(side * 68, -16);
      // halo
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(62 * flare, 52 * flare);
      _fill
        ..shader = _glowShader
        ..color = Color.fromRGBO(
          0,
          0,
          0,
          faceA * (0.7 + 0.3 * math.sin(t * 3)) * (1 - 0.6 * h),
        );
      canvas.drawCircle(Offset.zero, 1, _fill);
      _fill.shader = null;
      canvas.restore();

      final eye = Rect.fromCenter(
        center: c,
        width: 58,
        height: 46 * (1 + 0.12 * inhale),
      );
      _fill.color = const Color(0xFF160E1C).withValues(alpha: faceA);
      canvas.drawOval(eye.inflate(5), _fill);
      _fill
        ..shader = Gradient.radial(
          c + const Offset(-6, -4),
          36,
          const [_emberHot, Color(0xFFFF9A30), Color(0xFFD9431C)],
          const [0.0, 0.55, 1.0],
        )
        ..color = Color.fromRGBO(0, 0, 0, faceA);
      canvas.drawOval(eye, _fill);
      _fill.shader = null;
      // pupil (slit, wider when flaring)
      final pc = c + look + Offset(-side * 2, 3);
      _fill.color = const Color(0xFF2A0C10).withValues(alpha: faceA);
      canvas.drawOval(
        Rect.fromCenter(center: pc, width: 11 + 7 * inhale, height: 24),
        _fill,
      );
      _fill.color = const Color(0xFFFFF4D8).withValues(alpha: faceA);
      canvas.drawCircle(pc + const Offset(-3.5, -6), 2.8, _fill);
      // smoky lid, angled: inner side lower when angry
      canvas.save();
      canvas.clipPath(Path()..addOval(eye.inflate(1)));
      final top = eye.top - 2;
      final lidY = eye.top + eye.height * lid;
      final slope = anger * 22;
      // left edge / right edge y; inner edge is towards the face centre
      final leftY = lidY + slope * (side > 0 ? 1 : -1);
      final rightY = lidY - slope * (side > 0 ? 1 : -1);
      _fill.color = const Color(0xFF3A2C48).withValues(alpha: faceA);
      final lidPath = Path()
        ..moveTo(eye.left - 4, top - 10)
        ..lineTo(eye.right + 4, top - 10)
        ..lineTo(eye.right + 4, rightY)
        ..quadraticBezierTo(c.dx, (leftY + rightY) / 2 + 5, eye.left - 4, leftY)
        ..close();
      canvas.drawPath(lidPath, _fill);
      _line
        ..shader = null
        ..strokeWidth = 3
        ..color = const Color(0xFF1C1424).withValues(alpha: faceA);
      canvas.drawPath(
        Path()
          ..moveTo(eye.right + 4, rightY)
          ..quadraticBezierTo(
            c.dx,
            (leftY + rightY) / 2 + 5,
            eye.left - 4,
            leftY,
          ),
        _line,
      );
      canvas.restore();

      _paintBrow(
        canvas,
        c + Offset(0, -38 - 6 * inhale),
        side,
        anger,
        raise,
        t,
        faceA,
      );
    }

    // mouth
    var open = 0.22 + 0.08 * math.sin(t * 1.3);
    var mw = 112.0;
    var smirk = 8.0;
    switch (atk) {
      case DhuaanAttack.tornado:
        open = _lerp(open, 0.05, inhale);
        open = _lerp(open, 0.85, release);
        mw = _lerp(mw, 52, release);
        smirk *= 1 - release;
      case DhuaanAttack.garbageRain:
        open = _lerp(open, 0.12, inhale);
        open = _lerp(open, 1.0, release);
        mw = _lerp(mw, 132, release);
      case DhuaanAttack.smokeWave:
        open = _lerp(open, 0.02, inhale);
        open = _lerp(open, 1.0, release);
        mw = _lerp(mw, 96, release);
        smirk *= 1 - release;
      case DhuaanAttack.none:
        break;
    }
    if (h > 0) {
      open = _lerp(open, 0.5, h);
      mw = _lerp(mw, 62, h);
      smirk = _lerp(smirk, -6, h);
    }
    if (d > 0) {
      open = _lerp(open, 0.45, _ss(0, 0.3, d));
      mw = _lerp(mw, 48, _ss(0, 0.3, d));
      smirk = _lerp(smirk, -4, _ss(0, 0.3, d));
    }
    const my = 48.0;
    mouth = Offset(0, (my + 12 + open * 26 - 8) * sy);
    final l = Offset(-mw / 2, my + smirk * 0.4);
    final r = Offset(mw / 2, my - smirk);
    final bottom = my + 10 + open * 52;
    final m = Path()
      ..moveTo(l.dx, l.dy)
      ..quadraticBezierTo(0, my - 6 - open * 6, r.dx, r.dy)
      ..quadraticBezierTo(mw * 0.42, bottom, 0, bottom)
      ..quadraticBezierTo(-mw * 0.46, bottom, l.dx, l.dy)
      ..close();
    _fill
      ..shader = null
      ..color = const Color(0xFF1C1424).withValues(alpha: faceA);
    canvas.save();
    canvas.translate(0, 3);
    canvas.drawPath(m, _fill);
    canvas.restore();
    _fill
      ..shader = Gradient.radial(
        Offset(0, bottom + 6),
        (bottom - my) + 30,
        [_ember, const Color(0xFF8A2A1A), const Color(0xFF1A0C16)],
        const [0.0, 0.45, 1.0],
      )
      ..color = Color.fromRGBO(0, 0, 0, faceA);
    canvas.drawPath(m, _fill);
    _fill.shader = null;
    // two crooked smoky teeth
    _fill.color = const Color(0xFFE2DAE6).withValues(alpha: faceA);
    if (mw > 70) {
      for (final tx in [-mw * 0.2, mw * 0.16]) {
        final ty =
            my - 4 - open * 4 + (tx < 0 ? smirk * 0.2 : -smirk * 0.3) + 1;
        canvas.drawPath(
          Path()
            ..moveTo(tx - 6, ty)
            ..lineTo(tx + 6, ty - 1)
            ..lineTo(tx + 1, ty + 10 + open * 3)
            ..close(),
          _fill,
        );
      }
    }
    canvas.restore();
  }

  static final Gradient _faceGlow = Gradient.radial(
    Offset.zero,
    1,
    [
      BeejuPalette.pollutionPurple.withValues(alpha: 0.55),
      BeejuPalette.pollutionPurple.withValues(alpha: 0.2),
      BeejuPalette.pollutionPurple.withValues(alpha: 0),
    ],
    const [0.0, 0.6, 1.0],
  );

  void _paintSwirlLines(
    Canvas canvas,
    double t,
    double sx,
    double sy,
    double k,
  ) {
    _line
      ..shader = null
      ..strokeWidth = 4;
    for (var i = 0; i < 5; i++) {
      final rr = 160.0 + i * 30;
      final rect = Rect.fromCenter(
        center: Offset(0, 10 * sy),
        width: rr * 2 * sx,
        height: rr * 0.7 * sy,
      );
      _line.color = _smokePale.withValues(alpha: 0.5 * _c01(k));
      canvas.drawArc(rect, t * (5 + i) + i * 1.3, 1.0, false, _line);
    }
  }

  void _paintExhale(Canvas canvas, double t, double k) {
    for (var i = 0; i < 9; i++) {
      final u = (t * 1.4 + i / 9) % 1.0;
      final pos = mouth + Offset(math.sin(i * 2.1) * 60 * u, 20 + u * 220);
      _wisp(canvas, pos, 20 + u * 60, k * (1 - u) * 1.2, dark: i.isEven);
    }
  }

  void _paintDebrisRing(
    Canvas canvas,
    double t,
    bool front,
    double sx,
    double sy,
    double boost,
    double lift,
    double release,
    double d,
    DhuaanAttack atk,
  ) {
    final rush = atk == DhuaanAttack.garbageRain ? 1 + release * 3 : 1.0;
    for (var i = 0; i < _debris.length; i++) {
      final db = _debris[i];
      final a = db.a0 + t * db.speed * rush;
      final z = math.sin(a);
      if ((z >= 0) != front) continue;
      var pos = Offset(
        math.cos(a) * 280 * sx * boost,
        (math.sin(a) * 66 + db.yOff) * sy * boost + lift,
      );
      final scale = 0.8 + 0.2 * z;
      var size = db.size * scale * _lerp(0.75, 1, hp);
      var rot = t * db.spin + i;
      if (d > 0) {
        pos += Offset(0, d * d * 520);
        rot += d * 6;
        final shrink = 1 - _ss(0.35, 0.7, d);
        final sp = _ss(0.3, 0.55, d) * (1 - _ss(0.8, 1.0, d));
        if (sp > 0) {
          final tw = 0.6 + 0.4 * math.sin(t * 9 + i * 1.7);
          _sparkle(
            canvas,
            pos + const Offset(0, -10),
            11 * sp * tw,
            (i.isEven ? BeejuPalette.goldenLife : BeejuPalette.warmCream)
                .withValues(alpha: _c01(sp)),
          );
          _sparkle(
            canvas,
            pos + const Offset(14, 6),
            6 * sp * (1.4 - tw),
            BeejuPalette.mint.withValues(alpha: _c01(sp)),
          );
        }
        size *= shrink;
      }
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      _paintJunk(canvas, db.kind, size, rot, t: t, alpha: front ? 1 : 0.85);
      canvas.restore();
    }
  }
}

/// Attack projectiles and telegraphs. All centred at origin on the ground.
class DhuaanArt {
  DhuaanArt._();

  static final _Mass _m = _Mass();
  static final _Mass _m2 = _Mass();
  static final Gradient _waveBack = Gradient.linear(
    const Offset(0, -160),
    const Offset(0, 0),
    const [Color(0xFF5A4870), Color(0xFF34283F), Color(0xFF241A2C)],
    const [0.0, 0.5, 1.0],
  );
  static final Gradient _waveFront = Gradient.linear(
    const Offset(0, -110),
    const Offset(0, 10),
    const [Color(0xFFB0A0C2), Color(0xFF7A6492), Color(0xFF3E2E4E)],
    const [0.0, 0.45, 1.0],
  );
  static final Gradient _lipShader = Gradient.linear(
    const Offset(0, -230),
    const Offset(0, -170),
    const [Color(0xFFB0A0C2), Color(0xFF6B5A7C)],
  );

  /// Spinning plastic tornado, ~110 wide x 200 tall, base at origin.
  static void paintTornado(Canvas canvas, double t, {double strength = 1}) {
    final s = _c01(strength);
    if (s <= 0.01) return;
    canvas.save();
    canvas.scale(_lerp(0.55, 1, s));
    const h = 200.0;
    const n = 16;
    double half(double u) => _lerp(9, 56, math.pow(u, 1.25).toDouble());
    double cx(double u) =>
        math.sin(t * 3.1 + u * 4) * 11 * u + math.sin(t * 1.7) * 4 * u;

    // ground shadow + swirling dust
    _fill
      ..shader = null
      ..color = const Color(0xFF2A1E30).withValues(alpha: 0.3 * s);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 112, height: 28),
      _fill,
    );
    for (var i = 0; i < 7; i++) {
      final a = t * 4 + i * 0.9;
      _wisp(
        canvas,
        Offset(math.cos(a) * 42, math.sin(a) * 9 - 6),
        16 + 4 * math.sin(t * 5 + i),
        0.9 * s,
      );
    }

    _tornadoItems(canvas, t, h, half, cx, false, s);

    final left = <Offset>[];
    final right = <Offset>[];
    for (var i = 0; i <= n; i++) {
      final u = i / n;
      final y = -h * u;
      final w = half(u) + math.sin(t * 7 + u * 9) * 2.5;
      left.add(Offset(cx(u) - w, y));
      right.add(Offset(cx(u) + w, y));
    }
    final funnel = Path()..addPolygon([...left, ...right.reversed], true);
    _fill
      ..shader = null
      ..color = const Color(0xFF1C1424).withValues(alpha: 0.9 * s);
    canvas.save();
    canvas.translate(2.5, 0);
    canvas.drawPath(funnel, _fill);
    canvas.restore();
    _fill
      ..shader = Gradient.linear(
        const Offset(0, 0),
        const Offset(0, -h),
        [
          const Color(0xFF2E2238).withValues(alpha: 0.95 * s),
          _smokeBody.withValues(alpha: 0.92 * s),
          _smokeMid.withValues(alpha: 0.9 * s),
        ],
        const [0.0, 0.5, 1.0],
      )
      ..color = const Color(0xFFFFFFFF);
    canvas.drawPath(funnel, _fill);
    _fill.shader = Gradient.linear(
      const Offset(-60, 0),
      const Offset(60, 0),
      const [Color(0x44FFFFFF), Color(0x00FFFFFF), Color(0x66180E20)],
      const [0.0, 0.45, 1.0],
    );
    canvas.drawPath(funnel, _fill);
    _fill.shader = null;

    // spinning wind streaks
    for (var k = 0; k < 9; k++) {
      final u = ((k / 9) + t * 0.35) % 1.0;
      final w = half(u);
      final rect = Rect.fromCenter(
        center: Offset(cx(u), -h * u),
        width: w * 2 * 0.9,
        height: w * 0.5,
      );
      _line
        ..shader = null
        ..strokeWidth = 1.4 + 1.4 * u
        ..color = _smokePale.withValues(alpha: 0.5 * s * math.sin(u * math.pi));
      canvas.drawArc(rect, 0.4 + math.sin(t * 6 + k) * 0.3, 1.5, false, _line);
    }

    // billowing cloud lip on top
    _m.clear();
    for (var i = 0; i < 7; i++) {
      final a = i / 6 * math.pi;
      _m.add(
        Offset(
          cx(1) + math.cos(a) * 52 + math.sin(t * 2 + i) * 3,
          -h - math.sin(a) * 10 + 6,
        ),
        18 + 5 * math.sin(i * 1.7 + t * 2),
        i.isEven ? 3 : 2,
      );
    }
    _drawMass(
      canvas,
      _m,
      _lipShader,
      ink: const Color(0xFF1C1424),
      inkW: 2.5,
      alpha: s,
      hi: const Color(0x66D2C4DE),
      crease: const Color(0x662A1E34),
    );
    _tornadoItems(canvas, t, h, half, cx, true, s);
    canvas.restore();
  }

  static void _tornadoItems(
    Canvas canvas,
    double t,
    double h,
    double Function(double) half,
    double Function(double) cx,
    bool front,
    double s,
  ) {
    const kinds = [
      _Junk.bag,
      _Junk.bottle,
      _Junk.paper,
      _Junk.can,
      _Junk.bag,
      _Junk.packet,
      _Junk.bottle,
    ];
    for (var i = 0; i < kinds.length; i++) {
      final u = (0.1 + i * 0.13 + t * 0.08) % 0.92 + 0.05;
      final a = t * (4.5 + (i % 3) * 0.8) + i * 0.9;
      final z = math.sin(a);
      if ((z >= 0) != front) continue;
      final w = half(u) * 1.08;
      final pos = Offset(cx(u) + math.cos(a) * w, -h * u + z * w * 0.25);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      _paintJunk(
        canvas,
        kinds[i],
        (20 + u * 12) * (0.85 + 0.15 * z),
        a * 1.3,
        alpha: (front ? 1 : 0.7) * s,
        t: t,
      );
      canvas.restore();
    }
  }

  /// Falling garbage clump [fall] 0 (high in the air) .. 1 (impact).
  /// The ground telegraph circle is drawn separately.
  static void paintGarbageDrop(Canvas canvas, double t, {double fall = 0}) {
    final f = _c01(fall);
    final height = 460 * (1 - f * f);
    // ground shadow grows as it approaches
    final sw = _lerp(16, 62, f);
    _fill
      ..shader = null
      ..color = Color.fromRGBO(20, 10, 24, _lerp(0.1, 0.35, f));
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: sw, height: sw * 0.32),
      _fill,
    );
    canvas.save();
    canvas.translate(0, -height - 26);
    // speed streaks + smoke trail
    final trail = _lerp(30, 90, f);
    _line
      ..shader = null
      ..strokeWidth = 2;
    for (var k = 0; k < 3; k++) {
      final x = (k - 1) * 13.0;
      _line.color = _smokePale.withValues(alpha: 0.55);
      canvas.drawLine(
        Offset(x, -22),
        Offset(x * 1.2, -22 - trail * (k == 1 ? 1 : 0.7)),
        _line,
      );
    }
    for (var k = 0; k < 4; k++) {
      _wisp(
        canvas,
        Offset(math.sin(t * 5 + k) * 5, -18 - k * trail * 0.3),
        16 - k * 2.0,
        0.9 - k * 0.18,
        dark: true,
      );
    }
    canvas.rotate(math.sin(t * 2.2) * 0.4);
    _m2.clear();
    _m2.add(const Offset(0, 2), 19, 1);
    _m2.add(const Offset(-10, 6), 12);
    _m2.add(const Offset(11, 8), 11);
    _drawMass(canvas, _m2, _staticDark, ink: const Color(0xFF1C1424), inkW: 2);
    const items = [
      (_Junk.bottle, Offset(-17, 3), 30.0, -1.0),
      (_Junk.can, Offset(17, 7), 26.0, 0.6),
      (_Junk.paper, Offset(11, -14), 26.0, 0.2),
      (_Junk.bag, Offset(-5, -11), 34.0, 0.3),
      (_Junk.packet, Offset(0, 14), 26.0, -0.3),
    ];
    for (final (k, o, sz, r) in items) {
      canvas.save();
      canvas.translate(o.dx, o.dy);
      _paintJunk(canvas, k, sz, r + math.sin(t * 3 + o.dx) * 0.15, t: t);
      canvas.restore();
    }
    canvas.restore();
  }

  /// Ground warning circle of [radius], [progress] 0..1 until impact.
  static void paintTelegraph(
    Canvas canvas,
    double radius,
    double progress,
    double t,
  ) {
    final p = _c01(progress);
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: radius * 2,
      height: radius * 0.9,
    );
    final pulse = 0.5 + 0.5 * math.sin(t * _lerp(5, 16, p) * math.pi / 2);
    _fill
      ..shader = null
      ..color = BeejuPalette.dangerCoral.withValues(alpha: 0.12 + 0.06 * p);
    canvas.drawOval(rect, _fill);
    // filling disc
    final inner = Rect.fromCenter(
      center: Offset.zero,
      width: rect.width * p,
      height: rect.height * p,
    );
    _fill.color = const Color(0xFFFF8A7A).withValues(alpha: 0.22 + 0.2 * p);
    canvas.drawOval(inner, _fill);
    _line
      ..shader = null
      ..strokeWidth = 1.8
      ..color = BeejuPalette.warmCream.withValues(alpha: 0.7 * p);
    canvas.drawOval(inner, _line);
    // outer ring
    _line
      ..strokeWidth = 5.5
      ..color = BeejuPalette.ink(
        BeejuPalette.dangerCoral,
        0.35,
      ).withValues(alpha: 0.3 + 0.2 * p);
    canvas.drawOval(rect, _line);
    _line
      ..strokeWidth = 2.8
      ..color = BeejuPalette.dangerCoral.withValues(
        alpha: 0.65 + 0.35 * pulse * p,
      );
    canvas.drawOval(rect, _line);
    // four inward chevrons
    _line.strokeWidth = 2.4;
    for (var i = 0; i < 4; i++) {
      final a = math.pi / 4 + i * math.pi / 2;
      Offset at(double k, double side) {
        final aa = a + side * 0.09;
        return Offset(
          math.cos(aa) * radius * k,
          math.sin(aa) * radius * 0.45 * k,
        );
      }

      canvas.drawLine(at(0.94, -1), at(0.82, 0), _line);
      canvas.drawLine(at(0.94, 1), at(0.82, 0), _line);
    }
  }

  /// A rolling wall of smoke, [width] wide, drawn with its base at origin.
  static void paintSmokeWave(Canvas canvas, double width, double t) {
    final hw = width / 2;
    final n = math.max(3, (width / 50).ceil());
    double taper(double x) =>
        math.sqrt(_c01(1 - math.pow(x / (hw + 24), 4).toDouble()));
    _fill
      ..shader = null
      ..color = const Color(0x3A140A18);
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(0, 4),
        width: width + 50,
        height: 36,
      ),
      _fill,
    );
    // back tall row
    _m.clear();
    for (var i = 0; i <= n; i++) {
      final x = -hw + i * width / n + math.sin(t * 1.3 + i) * 6;
      final tp = taper(x);
      _m.add(
        Offset(x, -96 * tp + math.sin(t * 2 + i * 1.7) * 7),
        (52 + 8 * math.sin(i * 2.3)) * tp,
      );
    }
    _drawMass(canvas, _m, _waveBack, ink: const Color(0xFF1A1220), inkW: 3);
    // embedded junk
    for (var i = 0; i < 4; i++) {
      final x = -hw * 0.7 + i * hw * 0.47;
      canvas.save();
      canvas.translate(
        x + math.sin(t * 2 + i) * 6,
        -80 + math.cos(t * 3 + i) * 8,
      );
      _paintJunk(canvas, _Junk.values[(i * 2 + 1) % 6], 28, t * 2.5 + i, t: t);
      canvas.restore();
    }
    // rolling front: mid row + base row as one mass
    _m2.clear();
    for (var i = 0; i <= n; i++) {
      final x = -hw + (i + 0.5) * width / n - width / n * 0.5;
      final tp = taper(x);
      _m2.add(
        Offset(x + width / n * 0.5, -50 * tp + math.sin(i * 2.7) * 8),
        (38 + 12 * math.sin(i * 1.3 + 0.5)) * tp,
        i.isEven ? 3 : 2,
      );
    }
    for (var i = 0; i <= n + 1; i++) {
      final x = -hw + i * width / (n + 1) + math.sin(t * 3 + i) * 4;
      final tp = taper(x);
      _m2.add(
        Offset(x, -18 + math.sin(t * 4 + i * 2) * 3),
        (26 + 7 * math.sin(i * 1.9 + t * 2)) * tp,
        0,
      );
    }
    _drawMass(
      canvas,
      _m2,
      _waveFront,
      ink: const Color(0xFF1A1220),
      inkW: 3,
      hi: const Color(0x55D2C4DE),
      crease: const Color(0x662A1E34),
    );
    // rolling curls
    _line
      ..shader = null
      ..strokeWidth = 3
      ..color = _smokePale.withValues(alpha: 0.55);
    for (var i = 0; i <= n; i++) {
      final c = _m2.c[i];
      final r = _m2.r[i];
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * 0.55),
        -t * 4 + i,
        2.0,
        false,
        _line,
      );
    }
    // dust skirt
    for (var i = 0; i < 6; i++) {
      final u = (t * 0.6 + i / 6) % 1.0;
      _wisp(
        canvas,
        Offset(-hw + width * (i + 0.5) / 6, 6 + u * 10),
        18 + u * 14,
        (1 - u) * 0.7,
      );
    }
  }

  /// Beeju's root shield dome, [radius], [strength] 0..1.
  static void paintRootShield(
    Canvas canvas,
    double radius,
    double strength,
    double t,
  ) {
    final s = _c01(strength);
    if (s <= 0.01) return;
    final r = radius;
    final ry = r * 0.42;
    final h = r * 1.55;
    final pulse = 0.85 + 0.15 * math.sin(t * 4);

    // ground glow
    _fill
      ..shader = null
      ..color = BeejuPalette.goldenLife.withValues(alpha: 0.22 * s * pulse);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: r * 2.6, height: ry * 2.6),
      _fill,
    );

    // translucent dome
    final grow = _ss(0, 0.8, s);
    final hh = h * _lerp(0.3, 1, grow);
    final dome = Path()
      ..moveTo(-r, 0)
      ..cubicTo(-r, -hh * 0.72, -r * 0.55, -hh, 0, -hh)
      ..cubicTo(r * 0.55, -hh, r, -hh * 0.72, r, 0)
      ..arcTo(
        Rect.fromCenter(center: Offset.zero, width: r * 2, height: ry * 2),
        0,
        math.pi,
        false,
      )
      ..close();
    _fill.shader = Gradient.radial(
      Offset(-r * 0.3, -hh * 0.65),
      r * 1.6,
      [
        BeejuPalette.warmCream.withValues(alpha: 0.4 * s),
        BeejuPalette.mint.withValues(alpha: 0.2 * s),
        BeejuPalette.leafGreen.withValues(alpha: 0.36 * s),
      ],
      const [0.0, 0.55, 1.0],
    );
    canvas.drawPath(dome, _fill);
    _fill.shader = null;
    _line
      ..shader = null
      ..strokeWidth = 5
      ..color = BeejuPalette.goldenLife.withValues(alpha: 0.18 * s * pulse);
    canvas.drawPath(dome, _line);
    _line
      ..strokeWidth = 1.6
      ..color = BeejuPalette.warmCream.withValues(alpha: 0.6 * s * pulse);
    canvas.drawPath(dome, _line);

    // woven root arches
    const n = 5;
    for (var i = 0; i < n; i++) {
      final a = i * math.pi / n + 0.3;
      final p0 = Offset(math.cos(a) * r, math.sin(a) * ry);
      final p1 = Offset(-p0.dx, -p0.dy);
      final weave = (i.isEven ? 1 : -1) * r * 0.3;
      final path = Path()
        ..moveTo(p0.dx, p0.dy)
        ..cubicTo(
          p0.dx * 0.95 + weave,
          p0.dy - hh * 1.3,
          p1.dx * 0.95 + weave,
          p1.dy - hh * 1.3,
          p1.dx,
          p1.dy,
        );
      final reveal = _ss(i * 0.08, i * 0.08 + 0.55, s);
      if (reveal <= 0) continue;
      final m = path.computeMetrics().first;
      final part = m.extractPath(0, m.length * reveal);
      _line
        ..strokeWidth = 8
        ..color = const Color(0xFF4A3220).withValues(alpha: 0.9 * s);
      canvas.drawPath(part, _line);
      _line
        ..strokeWidth = 5.5
        ..color = const Color(0xFF8A5E38).withValues(alpha: s);
      canvas.drawPath(part, _line);
      _line
        ..strokeWidth = 2
        ..color = const Color(0xFFFFE08A).withValues(alpha: 0.95 * s * pulse);
      canvas.drawPath(part, _line);
      // leaves sprouting along the root
      for (var k = 1; k < 6; k++) {
        final u = k / 6;
        if (u > reveal) break;
        final tan = m.getTangentForOffset(m.length * u);
        if (tan == null) continue;
        final side = k.isEven ? 1.0 : -1.0;
        final ang = math.atan2(tan.vector.dy, tan.vector.dx) + side * 0.9;
        _leaf(
          canvas,
          tan.position,
          ang,
          13 * _ss(u, u + 0.2, reveal),
          Color.lerp(
            BeejuPalette.leafGreen,
            const Color(0xFF6FBF3A),
            k / 6,
          )!.withValues(alpha: s),
        );
      }
      // a spark running along
      final su = (t * 0.8 + i / n) % 1.0;
      if (su < reveal) {
        final tan = m.getTangentForOffset(m.length * su);
        if (tan != null) {
          _sparkle(
            canvas,
            tan.position,
            5,
            BeejuPalette.warmCream.withValues(alpha: s),
          );
        }
      }
    }
    // thick ring of roots on the ground
    final ring = Rect.fromCenter(
      center: Offset.zero,
      width: r * 2,
      height: ry * 2,
    );
    _line
      ..strokeWidth = 9
      ..color = const Color(0xFF4A3220).withValues(alpha: s);
    canvas.drawOval(ring, _line);
    _line
      ..strokeWidth = 6
      ..color = const Color(0xFF8A5E38).withValues(alpha: s);
    canvas.drawOval(ring, _line);
    _line
      ..strokeWidth = 2.4
      ..color = BeejuPalette.goldenLife.withValues(alpha: 0.95 * s * pulse);
    canvas.drawOval(ring, _line);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + 0.2;
      final pos = Offset(math.cos(a) * r, math.sin(a) * ry);
      _leaf(
        canvas,
        pos,
        a - math.pi / 2 - 0.6,
        12 * s,
        BeejuPalette.leafGreen.withValues(alpha: s),
      );
    }
  }

  static void _leaf(Canvas canvas, Offset at, double ang, double len, Color c) {
    if (len <= 0.3) return;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(ang);
    final p = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(len * 0.5, -len * 0.48, len, 0)
      ..quadraticBezierTo(len * 0.5, len * 0.48, 0, 0)
      ..close();
    _fill
      ..shader = null
      ..color = BeejuPalette.ink(c, 0.35).withValues(alpha: c.a);
    canvas.save();
    canvas.translate(0.7, 0.9);
    canvas.drawPath(p, _fill);
    canvas.restore();
    _fill.color = c;
    canvas.drawPath(p, _fill);
    _fill.color = BeejuPalette.light(c, 0.4).withValues(alpha: c.a * 0.8);
    canvas.drawPath(
      Path()
        ..moveTo(len * 0.1, -len * 0.05)
        ..quadraticBezierTo(len * 0.45, -len * 0.4, len * 0.85, -len * 0.05)
        ..close(),
      _fill,
    );
    canvas.restore();
  }
}
