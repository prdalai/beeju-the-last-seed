import 'dart:math' as math;
import 'dart:ui';

import '../constants/palette.dart';

/// Beeju's animation states. Looping states are chosen automatically from
/// the rig inputs; one-shot states are triggered with [BeejuRig.play].
enum BeejuState {
  // automatic / looping
  seed, // sleeping seed (awaken < 1 drives germination)
  idle, // breathing, blinking, looking around
  walk,
  run,
  carry, // walking/idle while holding something overhead
  pour, // tilting the coconut backpack, water stream origin
  exhausted, // low health idle
  charge, // holding the energy orb overhead
  // one-shots (return to automatic state afterwards)
  wake, // eyes open, stretch, little hop
  wave,
  lookAround,
  jump,
  land,
  collect, // crouch + grab
  throwItem,
  plant, // kneel + push seed into soil
  sneeze,
  hurt,
  celebrate,
  victoryDance, // loops until another state is played
  curl, // curls back into a seed (game over), holds
  offerSeed, // reaches into backpack, holds a seed out towards camera, holds
}

/// Beeju — procedural, part-based clay character rig.
///
/// Usage (game or controller):
/// ```dart
/// final rig = BeejuRig();
/// // every frame
/// rig.velocity = Offset(vx, vy);   // world units / s
/// rig.health = 0.8;
/// rig.lookAt = itemPos - beejuPos; // optional
/// rig.update(dt);
/// canvas.save(); canvas.translate(x, y); rig.render(canvas); canvas.restore();
/// ```
///
/// Coordinate contract: the origin is the centre of Beeju's feet on the
/// ground. At scale 1 Beeju is ~[height] units tall (top of leaves). The rig
/// draws its own soft contact shadow.
class BeejuRig {
  BeejuRig({this.scarfColor = const Color(0xFFFFD23F)});

  /// Total character height at scale 1 (feet to leaf tips).
  static const double height = 96;

  /// Signature scarf colour (P1 yellow; other players use other colours).
  Color scarfColor;

  /// Movement velocity in world units / second. Drives walk/run, lean,
  /// facing and leaf/scarf follow-through. ~>220 u/s reads as running.
  Offset velocity = Offset.zero;

  /// 0..1. High: bright leaves, glowing heart. Mid: droop. Low: yellow
  /// leaves, tired eyes, heavy breathing.
  double health = 1;

  /// Point (relative to feet origin, world units) the eyes should track.
  Offset? lookAt;

  /// Holding something overhead (waste item / seed). The holder draws the
  /// item itself at [handAnchor].
  bool carrying = false;

  /// 0..1 pour strength; > 0 switches to the pour pose.
  double pour = 0;

  /// 0..1 final-attack energy; > 0 switches to the charge pose.
  double charge = 0;

  /// Opening only: 0 = seed buried in soil, 1 = fully awake.
  /// While < 1 the rig renders the germinating seed.
  double awaken = 1;

  /// 0..1 amount of water in the coconut backpack (visual only).
  double backpackWater = 0;

  bool facingLeft = false;

  BeejuState? _shot; // active one-shot / holding state
  double _st = 0; // time in the one-shot
  double _t = 0; // global time
  double _walkPhase = 0;
  double _lean = 0; // smoothed lean
  double _speed = 0; // smoothed speed
  double _blinkAt = 2.2;
  double _blink = 0; // 0 open .. 1 closed
  double _leafLag = 0; // follow-through
  double _look = 0; // idle glance

  static const _durations = <BeejuState, double>{
    BeejuState.wake: 1.6,
    BeejuState.wave: 1.5,
    BeejuState.lookAround: 2.2,
    BeejuState.jump: 0.6,
    BeejuState.land: 0.3,
    BeejuState.collect: 0.45,
    BeejuState.throwItem: 0.45,
    BeejuState.plant: 0.95,
    BeejuState.sneeze: 1.1,
    BeejuState.hurt: 0.6,
    BeejuState.celebrate: 1.4,
  };

  /// The state currently being shown.
  BeejuState get state => _shot ?? _auto;

  BeejuState get _auto {
    if (awaken < 1) return BeejuState.seed;
    if (charge > 0) return BeejuState.charge;
    if (pour > 0) return BeejuState.pour;
    if (carrying) return BeejuState.carry;
    if (_speed > 220) return BeejuState.run;
    if (_speed > 14) return BeejuState.walk;
    if (health < 0.3) return BeejuState.exhausted;
    return BeejuState.idle;
  }

  /// Trigger a one-shot (or holding) state. Automatic states clear any
  /// active one-shot.
  void play(BeejuState s) {
    if (s.index <= BeejuState.charge.index) {
      _shot = null;
      return;
    }
    _shot = s;
    _st = 0;
  }

  void update(double dt) {
    _t += dt;
    final v = velocity.distance;
    _speed += (v - _speed) * math.min(1, dt * 10);
    if (velocity.dx.abs() > 4) facingLeft = velocity.dx < 0;
    _walkPhase +=
        dt * (_speed > 220 ? 15.0 : 10.0) * math.min(1, _speed / 120 + 0.001);
    final targetLean = (velocity.dx.abs() / 320).clamp(0.0, 0.22);
    _lean += (targetLean - _lean) * math.min(1, dt * 8);
    _leafLag +=
        ((-velocity.dx / 400).clamp(-0.5, 0.5) - _leafLag) *
        math.min(1, dt * 5);
    if (_shot != null) {
      _st += dt;
      final d = _durations[_shot];
      if (d != null && _st >= d) _shot = null;
    }
    // Blinking.
    _blinkAt -= dt;
    if (_blinkAt <= 0) {
      _blink = 1;
      _blinkAt = 2.0 + (math.sin(_t * 7.3) + 1) * 1.6;
    }
    _blink = math.max(0, _blink - dt * 7);
    _look = math.sin(_t * 0.6) * math.sin(_t * 0.23);
  }

  /// Where a carried item should be drawn, relative to the feet origin.
  Offset get handAnchor => const Offset(0, -height - 14);

  /// Where the pour stream leaves the backpack, relative to the feet origin.
  Offset get pourSpout => Offset(facingLeft ? -26 : 26, -60);

  /// Where the golden heart is, relative to the feet origin.
  Offset get heartAnchor => const Offset(0, -40);

  // ------------------------------------------------------------------ paint
  static final Paint _fill = Paint()..isAntiAlias = true;
  static final Paint _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;
  static const _bodyMid = BeejuPalette.seedBrown;
  static final _bodyLight = BeejuPalette.light(BeejuPalette.seedBrown, 0.32);
  static final _bodyDark = BeejuPalette.ink(BeejuPalette.seedBrown, 0.3);
  static final _bodyInk = BeejuPalette.ink(BeejuPalette.seedBrown, 0.45);

  void render(Canvas canvas, {double scale = 1}) {
    canvas.save();
    canvas.scale(scale);
    final st = state;
    if (st == BeejuState.seed) {
      _renderSeed(canvas);
      canvas.restore();
      return;
    }
    final p = _pose(st);

    // Contact shadow (does not lift with jumps, only shrinks).
    final sh = 1 - (p.lift / 80).clamp(0.0, 0.6);
    _fill
      ..shader = null
      ..color = const Color(0x33000000);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 58 * sh, height: 16 * sh),
      _fill,
    );

    canvas.save();
    if (facingLeft) canvas.scale(-1, 1);
    canvas.translate(0, -p.lift);
    // Lean from the feet.
    canvas.rotate(p.lean);

    // Legs.
    _leg(canvas, -9, p.legA, p.squash);
    _leg(canvas, 9, p.legB, p.squash);

    final bodyC = Offset(0, -40 + p.bob);
    final bw = 50 * (1 + p.squash * 0.5);
    final bh = 60 * (1 - p.squash);

    // Coconut backpack behind the body (opposite the facing side).
    _backpack(canvas, bodyC + Offset(-bw * 0.42, -2), p.packTilt);

    // Far arm.
    _arm(canvas, bodyC + Offset(-bw * 0.36, 6), p.armBack, far: true);

    // Body: an upright seed / egg with clay shading.
    final body = Path()
      ..moveTo(bodyC.dx, bodyC.dy - bh * 0.55)
      ..cubicTo(
        bodyC.dx + bw * 0.62,
        bodyC.dy - bh * 0.5,
        bodyC.dx + bw * 0.58,
        bodyC.dy + bh * 0.48,
        bodyC.dx,
        bodyC.dy + bh * 0.47,
      )
      ..cubicTo(
        bodyC.dx - bw * 0.6,
        bodyC.dy + bh * 0.48,
        bodyC.dx - bw * 0.6,
        bodyC.dy - bh * 0.5,
        bodyC.dx,
        bodyC.dy - bh * 0.55,
      )
      ..close();
    _fill.shader = Gradient.radial(
      bodyC + Offset(-bw * 0.22, -bh * 0.28),
      bh * 0.95,
      [_bodyLight, _bodyMid, _bodyDark],
      const [0, 0.5, 1],
    );
    canvas.drawPath(body, _fill);
    _fill.shader = null;
    _line
      ..color = _bodyInk
      ..strokeWidth = 2.4;
    canvas.drawPath(body, _line);
    // Seed seam and sheen.
    _line
      ..color = _bodyDark.withValues(alpha: 0.55)
      ..strokeWidth = 1.6;
    canvas.drawArc(
      Rect.fromCenter(
        center: bodyC + Offset(-bw * 0.1, 2),
        width: bw * 0.9,
        height: bh * 0.95,
      ),
      1.9,
      1.0,
      false,
      _line,
    );
    _fill.color = const Color(0x40FFFFFF);
    canvas.drawOval(
      Rect.fromCenter(
        center: bodyC + Offset(-bw * 0.2, -bh * 0.3),
        width: bw * 0.28,
        height: bh * 0.16,
      ),
      _fill,
    );

    // Golden heart glowing through the chest.
    final hp = 0.5 + 0.5 * math.sin(_t * (health < 0.35 ? 7 : 3.2));
    final glow = (0.35 + 0.65 * health) * (0.75 + 0.25 * hp) + charge * 0.6;
    final hc = bodyC + Offset(bw * 0.08, bh * 0.16);
    _fill.shader = Gradient.radial(hc, 16 + charge * 14, [
      BeejuPalette.goldenLife.withValues(alpha: (0.55 * glow).clamp(0.0, 1.0)),
      BeejuPalette.goldenLife.withValues(alpha: 0),
    ]);
    canvas.drawCircle(hc, 16 + charge * 14, _fill);
    _fill.shader = null;
    _heartShape(canvas, hc, 5.5 + hp * 0.8, glow);

    // Scarf.
    _scarf(canvas, bodyC, bw, bh, p);

    // Face.
    _face(canvas, bodyC + Offset(bw * 0.12, -bh * 0.16), p);

    // Sprout leaves on top.
    _leaves(canvas, bodyC + Offset(0, -bh * 0.53), p);

    // Near arm (in front).
    _arm(canvas, bodyC + Offset(bw * 0.34, 6), p.armFront, far: false);

    canvas.restore();
    canvas.restore();
  }

  // ------------------------------------------------------------------ pose
  _Pose _pose(BeejuState st) {
    final p = _Pose();
    final breathe = math.sin(_t * (health < 0.3 ? 5.0 : 2.4));
    p.bob = breathe * (health < 0.3 ? 1.6 : 1.0);
    p.eyeOpen = 1 - _blink;
    p.lookX = _look * 2.5;
    p.leafDroop = (1 - health) * 0.9;
    p.armFront = 0.35;
    p.armBack = 0.25;
    final walkS = math.sin(_walkPhase);
    switch (st) {
      case BeejuState.walk:
      case BeejuState.run:
      case BeejuState.carry:
        final run = st == BeejuState.run;
        final amp = math.min(1.0, _speed / 140) * (run ? 1.3 : 1.0);
        p.legA = walkS * 0.55 * amp;
        p.legB = -walkS * 0.55 * amp;
        p.bob = -(walkS.abs()) * (run ? 5 : 3) * amp;
        p.lean = _lean * (run ? 1.4 : 1);
        p.armFront = 0.3 - walkS * 0.6 * amp;
        p.armBack = 0.3 + walkS * 0.6 * amp;
        p.lookX = 3;
        if (st == BeejuState.carry) {
          p.armFront = 2.9;
          p.armBack = 2.9;
          p.lookY = -2;
          p.lean *= 0.4;
        }
        if (run) p.mouth = _Mouth.open;
      case BeejuState.idle:
        p.armFront = 0.3 + breathe * 0.05;
        p.armBack = 0.25 - breathe * 0.05;
      case BeejuState.exhausted:
        p.squash = 0.06;
        p.eyeOpen = math.min(p.eyeOpen, 0.45);
        p.mouth = _Mouth.flat;
        p.armFront = 0.1;
        p.armBack = 0.1;
        p.leafDroop = 1;
        p.sweat = true;
      case BeejuState.pour:
        p.lean = 0.12 + pour * 0.1;
        p.packTilt = 0.4 + pour * 0.9;
        p.armFront = 1.2;
        p.armBack = 2.2;
        p.lookX = 3;
        p.lookY = 2;
        p.mouth = _Mouth.o;
      case BeejuState.charge:
        p.armFront = 3.0;
        p.armBack = 3.0;
        p.squash = -0.04 * math.sin(_t * 12) * charge;
        p.lookY = -3;
        p.mouth = charge > 0.95 ? _Mouth.open : _Mouth.flat;
        p.eyeOpen = 1;
        p.determined = true;
        p.legA = -0.25;
        p.legB = 0.25;
      case BeejuState.wake:
        final k = _st / 1.6;
        p.eyeOpen = (k * 3).clamp(0.0, 1.0);
        if (k > 0.3 && k < 0.7) {
          final s = (k - 0.3) / 0.4;
          p.armFront = 0.3 + math.sin(s * math.pi) * 2.6;
          p.armBack = 0.3 + math.sin(s * math.pi) * 2.6;
          p.squash = -0.08 * math.sin(s * math.pi);
          p.mouth = _Mouth.o;
        }
        if (k > 0.72) p.lift = math.sin((k - 0.72) / 0.28 * math.pi) * 14;
        if (k > 0.72) p.mouth = _Mouth.open;
      case BeejuState.wave:
        p.armFront = 2.7 + math.sin(_st * 14) * 0.35;
        p.mouth = _Mouth.open;
        p.lookX = 1;
        p.lookY = 1;
      case BeejuState.lookAround:
        p.lookX = math.sin(_st * 3) * 4;
        p.lookY = -1;
      case BeejuState.jump:
        final k = _st / 0.6;
        p.lift = math.sin(k * math.pi) * 34;
        p.squash = k < 0.15 ? 0.12 : -0.08;
        p.armFront = 2.4;
        p.armBack = 2.4;
        p.legA = -0.4;
        p.legB = 0.4;
        p.mouth = _Mouth.open;
      case BeejuState.land:
        p.squash = 0.16 * (1 - _st / 0.3);
      case BeejuState.collect:
        final k = math.sin(_st / 0.45 * math.pi);
        p.squash = 0.14 * k;
        p.lean = 0.18 * k;
        p.armFront = 0.9 + 0.5 * k;
        p.lookY = 3;
      case BeejuState.throwItem:
        final k = _st / 0.45;
        p.armFront = k < 0.4 ? 3.0 : 3.0 - (k - 0.4) * 4;
        p.lean = k < 0.4 ? -0.08 : 0.14;
        p.mouth = _Mouth.open;
      case BeejuState.plant:
        final k = _st / 0.95;
        final push = math.sin(k * math.pi * 2).abs();
        p.squash = 0.18;
        p.lean = 0.2;
        p.armFront = 0.9 + push * 0.4;
        p.armBack = 0.9 + push * 0.4;
        p.lookY = 4;
        p.mouth = k > 0.7 ? _Mouth.smile : _Mouth.flat;
      case BeejuState.sneeze:
        final k = _st / 1.1;
        if (k < 0.55) {
          p.lean = -0.12 * (k / 0.55);
          p.eyeOpen = 1 - k / 0.55;
          p.mouth = _Mouth.o;
        } else {
          final s = ((k - 0.55) / 0.2).clamp(0.0, 1.0);
          p.lean = -0.12 + 0.3 * s;
          p.squash = 0.1 * math.sin(s * math.pi);
          p.eyeOpen = 0;
          p.mouth = _Mouth.open;
        }
      case BeejuState.hurt:
        final k = _st / 0.6;
        p.lean = -0.2 * math.sin(k * math.pi);
        p.squash = 0.1 * math.sin(k * math.pi * 2);
        p.eyeOpen = 0.15;
        p.mouth = _Mouth.o;
        p.flash = 1 - k;
        p.armFront = 1.6;
        p.armBack = 1.6;
      case BeejuState.celebrate:
        final k = _st / 1.4;
        p.lift = math.sin(k * math.pi * 3).abs() * 22;
        p.armFront = 2.8 + math.sin(_st * 18) * 0.3;
        p.armBack = 2.8 - math.sin(_st * 18) * 0.3;
        p.mouth = _Mouth.open;
        p.happyEyes = true;
      case BeejuState.victoryDance:
        p.lift = math.sin(_st * 8).abs() * 10;
        p.lean = math.sin(_st * 4) * 0.16;
        p.armFront = 2.2 + math.sin(_st * 8) * 0.8;
        p.armBack = 2.2 - math.sin(_st * 8) * 0.8;
        p.legA = math.sin(_st * 8) * 0.4;
        p.legB = -math.sin(_st * 8) * 0.4;
        p.mouth = _Mouth.open;
        p.happyEyes = true;
      case BeejuState.curl:
        final k = (_st / 1.2).clamp(0.0, 1.0);
        p.squash = 0.3 * k;
        p.eyeOpen = 1 - k;
        p.armFront = 1.4 * k;
        p.armBack = 1.4 * k;
        p.leafDroop = 1;
        p.mouth = _Mouth.flat;
        p.lean = 0;
      case BeejuState.offerSeed:
        final k = (_st / 0.8).clamp(0.0, 1.0);
        p.armFront = 0.3 + 1.25 * k;
        p.armBack = 0.3 + 1.25 * k;
        p.reachIn = k;
        p.lookY = 1;
        p.mouth = _Mouth.smile;
        p.happyEyes = _st > 1.0;
      case BeejuState.seed:
        break;
    }
    if (lookAt != null && st != BeejuState.lookAround) {
      final d = lookAt!;
      final l = d.distance;
      if (l > 1) {
        p.lookX = (facingLeft ? -d.dx : d.dx) / l * 3.5;
        p.lookY = d.dy / l * 2.5;
      }
    }
    return p;
  }

  // ------------------------------------------------------------------ parts
  void _leg(Canvas canvas, double x, double swing, double squash) {
    final hip = Offset(x, -14);
    final len = 13.0 * (1 - squash * 0.6);
    final foot = hip + Offset(math.sin(swing) * len, math.cos(swing) * len);
    _line
      ..color = _bodyInk
      ..strokeWidth = 7.5;
    canvas.drawLine(hip, foot, _line);
    _line
      ..color = _bodyDark
      ..strokeWidth = 5;
    canvas.drawLine(hip, foot, _line);
    _fill
      ..shader = null
      ..color = _bodyDark;
    canvas.drawOval(
      Rect.fromCenter(
        center: foot + const Offset(2.5, -1),
        width: 15,
        height: 8,
      ),
      _fill,
    );
    _fill.color = const Color(0x30FFFFFF);
    canvas.drawOval(
      Rect.fromCenter(
        center: foot + const Offset(1, -2.5),
        width: 7,
        height: 3,
      ),
      _fill,
    );
  }

  void _arm(Canvas canvas, Offset shoulder, double raise, {required bool far}) {
    // raise: 0 = hanging down, pi = straight up; arms swing forward (+x).
    final len = 18.0;
    final a = raise;
    final elbow =
        shoulder + Offset(math.sin(a) * len * 0.55, math.cos(a) * len * 0.55);
    final hand =
        shoulder +
        Offset(
          math.sin(a + (far ? -0.2 : 0.25)) * len,
          math.cos(a + (far ? -0.2 : 0.25)) * len,
        );
    final col = far ? _bodyDark : _bodyMid;
    _line
      ..color = _bodyInk
      ..strokeWidth = 7.5;
    final path = Path()
      ..moveTo(shoulder.dx, shoulder.dy)
      ..quadraticBezierTo(elbow.dx, elbow.dy, hand.dx, hand.dy);
    canvas.drawPath(path, _line);
    _line
      ..color = col
      ..strokeWidth = 5;
    canvas.drawPath(path, _line);
    _fill
      ..shader = null
      ..color = col;
    canvas.drawCircle(hand, 4.6, _fill);
    _line
      ..color = _bodyInk
      ..strokeWidth = 1.4;
    canvas.drawCircle(hand, 4.6, _line);
  }

  void _backpack(Canvas canvas, Offset c, double tilt) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-tilt * 0.6);
    const shell = Color(0xFF7A5230);
    final r = Rect.fromCenter(center: Offset.zero, width: 26, height: 28);
    _fill.shader = Gradient.radial(
      const Offset(-5, -7),
      20,
      [BeejuPalette.light(shell, 0.25), shell, BeejuPalette.ink(shell, 0.25)],
      const [0, 0.55, 1],
    );
    canvas.drawOval(r, _fill);
    _fill.shader = null;
    // Coconut fibre stripes.
    _line
      ..color = BeejuPalette.ink(shell, 0.35).withValues(alpha: 0.6)
      ..strokeWidth = 1.2;
    for (var i = -1; i <= 1; i++) {
      canvas.drawArc(
        r.deflate(3).shift(Offset(i * 4.0, 0)),
        1.2,
        0.9,
        false,
        _line,
      );
    }
    // Water window.
    if (backpackWater > 0.01) {
      final w = Rect.fromLTWH(
        -6,
        8 - 14 * backpackWater,
        12,
        14 * backpackWater,
      );
      _fill.color = BeejuPalette.waterBlue.withValues(alpha: 0.9);
      canvas.drawRRect(
        RRect.fromRectAndRadius(w, const Radius.circular(3)),
        _fill,
      );
      _fill.color = const Color(0x70FFFFFF);
      canvas.drawRect(
        Rect.fromLTWH(-5, w.top + 1, 3, w.height - 2 > 0 ? w.height - 2 : 0),
        _fill,
      );
    }
    // Cap / spout.
    _fill.color = BeejuPalette.warmWood;
    canvas.drawCircle(const Offset(6, -12), 4, _fill);
    _line
      ..color = BeejuPalette.ink(shell, 0.4)
      ..strokeWidth = 1.6;
    canvas.drawOval(r, _line);
    canvas.restore();
  }

  void _heartShape(Canvas canvas, Offset c, double s, double glow) {
    final path = Path()
      ..moveTo(c.dx, c.dy + s)
      ..cubicTo(
        c.dx - s * 1.4,
        c.dy - s * 0.1,
        c.dx - s * 0.7,
        c.dy - s * 1.3,
        c.dx,
        c.dy - s * 0.5,
      )
      ..cubicTo(
        c.dx + s * 0.7,
        c.dy - s * 1.3,
        c.dx + s * 1.4,
        c.dy - s * 0.1,
        c.dx,
        c.dy + s,
      )
      ..close();
    _fill.color = Color.lerp(
      const Color(0xFFB98A2A),
      BeejuPalette.goldenLife,
      glow.clamp(0.0, 1.0),
    )!;
    canvas.drawPath(path, _fill);
    _fill.color = const Color(0x90FFFFFF);
    canvas.drawCircle(c + Offset(-s * 0.4, -s * 0.45), s * 0.25, _fill);
  }

  void _scarf(Canvas canvas, Offset bodyC, double bw, double bh, _Pose p) {
    final y = bodyC.dy + bh * 0.02;
    final band = Path()
      ..moveTo(-bw * 0.5, y - 3)
      ..quadraticBezierTo(0, y + 7, bw * 0.5, y - 3)
      ..lineTo(bw * 0.48, y + 5)
      ..quadraticBezierTo(0, y + 15, -bw * 0.48, y + 5)
      ..close();
    _fill.shader = Gradient.linear(Offset(0, y - 3), Offset(0, y + 15), [
      BeejuPalette.light(scarfColor, 0.2),
      BeejuPalette.ink(scarfColor, 0.12),
    ]);
    canvas.drawPath(band, _fill);
    _fill.shader = null;
    _line
      ..color = BeejuPalette.ink(scarfColor, 0.4)
      ..strokeWidth = 1.6;
    canvas.drawPath(band, _line);
    // Tail flutters behind, more when moving.
    final sp = math.min(_speed, 150.0);
    final flap = math.sin(_t * 9) * (2 + sp / 50);
    final tx = -bw * 0.38;
    final tail = Path()
      ..moveTo(tx, y + 4)
      ..quadraticBezierTo(
        tx - 12 - sp / 25,
        y + 6 + flap,
        tx - 18 - sp / 15,
        y + 14 + flap,
      )
      ..lineTo(tx - 10 - sp / 20, y + 18 + flap * 0.6)
      ..quadraticBezierTo(tx - 6, y + 12, tx + 4, y + 9)
      ..close();
    _fill.color = scarfColor;
    canvas.drawPath(tail, _fill);
    canvas.drawPath(tail, _line);
  }

  void _face(Canvas canvas, Offset c, _Pose p) {
    final lx = p.lookX.clamp(-4.0, 4.0);
    final ly = p.lookY.clamp(-3.0, 3.0);
    if (p.flash > 0) {
      _fill.color = BeejuPalette.dangerCoral.withValues(alpha: 0.25 * p.flash);
      canvas.drawCircle(c + const Offset(0, 8), 22, _fill);
    }
    for (final side in const [-1.0, 1.0]) {
      final e = c + Offset(side * 9.5, 0);
      if (p.happyEyes) {
        _line
          ..color = const Color(0xFF2A1A10)
          ..strokeWidth = 2.6;
        canvas.drawArc(
          Rect.fromCenter(center: e + const Offset(0, 2), width: 11, height: 9),
          math.pi * 1.1,
          math.pi * 0.8,
          false,
          _line,
        );
        continue;
      }
      final open = p.eyeOpen.clamp(0.0, 1.0);
      if (open < 0.12) {
        _line
          ..color = const Color(0xFF2A1A10)
          ..strokeWidth = 2.4;
        canvas.drawLine(e + const Offset(-5, 1), e + const Offset(5, 1), _line);
        continue;
      }
      final r = Rect.fromCenter(center: e, width: 13, height: 15 * open);
      _fill.color = BeejuPalette.warmCream;
      canvas.drawOval(r, _fill);
      _line
        ..color = _bodyInk
        ..strokeWidth = 1.3;
      canvas.drawOval(r, _line);
      canvas.save();
      canvas.clipRect(r);
      final pc = e + Offset(lx, ly * open);
      _fill.color = const Color(0xFF1E3B2C);
      canvas.drawCircle(pc, 5.2, _fill);
      _fill.color = const Color(0xFF0E1C15);
      canvas.drawCircle(pc, 3, _fill);
      _fill.color = const Color(0xFFFFFFFF);
      canvas.drawCircle(pc + const Offset(-1.8, -2), 1.7, _fill);
      canvas.restore();
      if (p.determined) {
        _line
          ..color = _bodyInk
          ..strokeWidth = 2.4;
        canvas.drawLine(
          e + Offset(-6 * side, -10),
          e + Offset(5 * side, -7),
          _line,
        );
      }
    }
    // Cheeks.
    _fill.color = const Color(0x55FF8F7A);
    canvas.drawOval(
      Rect.fromCenter(center: c + const Offset(-15, 10), width: 8, height: 5),
      _fill,
    );
    canvas.drawOval(
      Rect.fromCenter(center: c + const Offset(15, 10), width: 8, height: 5),
      _fill,
    );
    // Mouth.
    final m = c + const Offset(0, 11);
    _line
      ..color = const Color(0xFF4A2412)
      ..strokeWidth = 2.2;
    switch (p.mouth) {
      case _Mouth.smile:
        canvas.drawArc(
          Rect.fromCenter(
            center: m + const Offset(0, -2),
            width: 10,
            height: 7,
          ),
          0.2,
          math.pi - 0.4,
          false,
          _line,
        );
      case _Mouth.flat:
        canvas.drawLine(
          m + const Offset(-3.5, 1),
          m + const Offset(3.5, 0),
          _line,
        );
      case _Mouth.o:
        _fill.color = const Color(0xFF4A2412);
        canvas.drawOval(
          Rect.fromCenter(center: m + const Offset(0, 1), width: 5, height: 6),
          _fill,
        );
      case _Mouth.open:
        final path = Path()
          ..moveTo(m.dx - 5.5, m.dy - 1.5)
          ..quadraticBezierTo(m.dx, m.dy + 9, m.dx + 5.5, m.dy - 1.5)
          ..close();
        _fill.color = const Color(0xFF4A2412);
        canvas.drawPath(path, _fill);
        _fill.color = BeejuPalette.dangerCoral;
        canvas.drawCircle(m + const Offset(0, 3.6), 2, _fill);
    }
    if (p.sweat) {
      final d = c + Offset(18, -8 + (_t * 18) % 10);
      _fill.color = BeejuPalette.waterBlue.withValues(alpha: 0.8);
      canvas.drawCircle(d, 2.4, _fill);
    }
  }

  void _leaves(Canvas canvas, Offset top, _Pose p) {
    final healthy = BeejuPalette.leafGreen;
    const sick = Color(0xFFC7B048);
    final col = Color.lerp(sick, healthy, health.clamp(0.0, 1.0))!;
    final dark = Color.lerp(
      const Color(0xFF8C7A2A),
      const Color(0xFF4F9A2E),
      health.clamp(0.0, 1.0),
    )!;
    final sway = math.sin(_t * 2.1) * 0.08 + _leafLag;
    final droop = p.leafDroop;
    // Stem.
    final stemTip = top + Offset(sway * 10, -12 + droop * 3);
    _line
      ..color = dark
      ..strokeWidth = 3;
    canvas.drawLine(top + const Offset(0, 2), stemTip, _line);
    for (final side in const [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(stemTip.dx, stemTip.dy);
      canvas.rotate(side * (0.95 + droop * 0.75) + sway);
      final leaf = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(-9, -12, 0, -26)
        ..quadraticBezierTo(9, -12, 0, 0)
        ..close();
      _fill.shader = Gradient.linear(
        const Offset(-6, -20),
        const Offset(6, 0),
        [BeejuPalette.light(col, 0.25), col, dark],
        const [0, 0.5, 1],
      );
      canvas.drawPath(leaf, _fill);
      _fill.shader = null;
      _line
        ..color = BeejuPalette.ink(dark, 0.3)
        ..strokeWidth = 1.3;
      canvas.drawPath(leaf, _line);
      _line
        ..color = dark.withValues(alpha: 0.6)
        ..strokeWidth = 1;
      canvas.drawLine(const Offset(0, -2), const Offset(0, -22), _line);
      canvas.restore();
    }
  }

  void _renderSeed(Canvas canvas) {
    final a = awaken.clamp(0.0, 1.0);
    final wob = math.sin(_t * (3 + a * 12)) * a * 0.08;
    _fill
      ..shader = null
      ..color = const Color(0x33000000);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 50, height: 13),
      _fill,
    );
    canvas.save();
    canvas.translate(0, -16);
    canvas.rotate(wob);
    final r = Rect.fromCenter(center: Offset.zero, width: 38, height: 32);
    _fill.shader = Gradient.radial(
      const Offset(-8, -8),
      30,
      [_bodyLight, _bodyMid, _bodyDark],
      const [0, 0.5, 1],
    );
    canvas.drawOval(r, _fill);
    _fill.shader = null;
    _line
      ..color = _bodyInk
      ..strokeWidth = 2.2;
    canvas.drawOval(r, _line);
    // Golden light leaking from the crack.
    if (a > 0.05) {
      final crack = Path()
        ..moveTo(-12, -4)
        ..lineTo(-6, 0)
        ..lineTo(-2, -5)
        ..lineTo(3, 1)
        ..lineTo(8, -3)
        ..lineTo(12 * a + 2, 0);
      _line
        ..color = BeejuPalette.goldenLife.withValues(alpha: 0.4 + 0.6 * a)
        ..strokeWidth = 1.5 + a * 2.5;
      canvas.drawPath(crack, _line);
    }
    _fill.color = const Color(0x40FFFFFF);
    canvas.drawOval(const Rect.fromLTWH(-12, -13, 10, 6), _fill);
    // Sleepy face appears late.
    if (a > 0.55) {
      final k = ((a - 0.55) / 0.45).clamp(0.0, 1.0);
      _line
        ..color = const Color(0xFF2A1A10).withValues(alpha: k)
        ..strokeWidth = 2;
      canvas.drawArc(const Rect.fromLTWH(-11, 2, 7, 5), 0.2, 2.7, false, _line);
      canvas.drawArc(const Rect.fromLTWH(4, 2, 7, 5), 0.2, 2.7, false, _line);
    }
    // Sprout grows from the top.
    if (a > 0.25) {
      final k = ((a - 0.25) / 0.75).clamp(0.0, 1.0);
      final tip = Offset(math.sin(_t * 2) * 2, -16 - 16 * k);
      _line
        ..color = const Color(0xFF4F9A2E)
        ..strokeWidth = 2.6;
      canvas.drawLine(const Offset(0, -15), tip, _line);
      for (final side in const [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(tip.dx, tip.dy);
        canvas.rotate(side * 1.0);
        canvas.scale(k);
        final leaf = Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(-7, -9, 0, -20)
          ..quadraticBezierTo(7, -9, 0, 0)
          ..close();
        _fill.color = BeejuPalette.leafGreen;
        canvas.drawPath(leaf, _fill);
        canvas.restore();
      }
    }
    canvas.restore();
  }
}

enum _Mouth { smile, flat, o, open }

class _Pose {
  double bob = 0;
  double lift = 0;
  double lean = 0;
  double squash = 0; // + flattens, - stretches
  double legA = 0;
  double legB = 0;
  double armFront = 0.3;
  double armBack = 0.3;
  double packTilt = 0;
  double eyeOpen = 1;
  double lookX = 0;
  double lookY = 0;
  double leafDroop = 0;
  double flash = 0;
  double reachIn = 0;
  bool happyEyes = false;
  bool determined = false;
  bool sweat = false;
  _Mouth mouth = _Mouth.smile;
}
