import 'dart:math' as math;
import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';

import 'city_util.dart';

/// Street props: taxi, hand pump, compost bin, street lamp, bench.
/// Static parts are cached Pictures; only moving bits are drawn live.
class PropsArt {
  PropsArt._();

  // ------------------------------------------------------------------ taxi
  static Picture? _taxiBody;

  static Picture _buildTaxi() => recordPicture((c) {
    contactShadow(c, const Offset(0, -2), 170, 0.22, 26);
    const black = Color(0xFF2A2A33);
    const yellow = Color(0xFFFFC82E);
    // Lower body: rounded retro sedan silhouette.
    final body = Path()
      ..moveTo(-74, -14)
      ..quadraticBezierTo(-78, -40, -60, -44)
      ..lineTo(-40, -46)
      ..lineTo(36, -46)
      ..quadraticBezierTo(70, -44, 76, -30)
      ..quadraticBezierTo(79, -14, 70, -10)
      ..lineTo(-68, -10)
      ..close();
    clayPath(c, body, black, outline: 2.4, light: 0.28, dark: 0.1);
    // Top faces of boot and bonnet (seen from above) in black with sheen.
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-70, -52, -40, -44),
        const Radius.circular(5),
      ),
      solid(const Color(0xFF3A3A45)),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(36, -52, 72, -42),
        const Radius.circular(6),
      ),
      solid(const Color(0xFF3A3A45)),
    );
    c.drawLine(
      const Offset(42, -49),
      const Offset(66, -48),
      stroke(const Color(0x55FFFFFF), 2),
    );
    // Cabin: yellow upper body with windows.
    final cabin = Path()
      ..moveTo(-42, -46)
      ..quadraticBezierTo(-40, -70, -26, -74)
      ..lineTo(18, -74)
      ..quadraticBezierTo(34, -70, 38, -46)
      ..close();
    clayPath(c, cabin, yellow, outline: 2, light: 0.2, dark: 0.12);
    // Roof top face.
    final roof = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-30, -86, 22, -72),
      const Radius.circular(8),
    );
    clayRRect(c, roof, yellow, outline: 2, light: 0.3);
    // Windows.
    final glass = Paint()
      ..shader = Gradient.linear(const Offset(0, -70), const Offset(0, -48), [
        const Color(0xFFBFE6F2),
        const Color(0xFF6FA6C2),
      ]);
    final w1 = Path()
      ..moveTo(-36, -49)
      ..quadraticBezierTo(-34, -66, -24, -69)
      ..lineTo(-6, -69)
      ..lineTo(-6, -49)
      ..close();
    final w2 = Path()
      ..moveTo(-1, -49)
      ..lineTo(-1, -69)
      ..lineTo(16, -69)
      ..quadraticBezierTo(28, -66, 32, -49)
      ..close();
    c.drawPath(w1, glass);
    c.drawPath(w2, glass);
    final refl = stroke(const Color(0x88FFFFFF), 3);
    c.drawLine(const Offset(-28, -52), const Offset(-18, -66), refl);
    c.drawLine(const Offset(6, -52), const Offset(14, -66), refl);
    // Roof sign box.
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-14, -96, 8, -85),
        const Radius.circular(3),
      ),
      solid(const Color(0xFFFFF5DA)),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-14, -96, 8, -85),
        const Radius.circular(3),
      ),
      stroke(const Color(0xFFB08A30), 1.4),
    );
    c.drawLine(
      const Offset(-10, -90.5),
      const Offset(4, -90.5),
      stroke(const Color(0xFF2A2A33), 2),
    );
    // Door seams and handles.
    final seam = stroke(const Color(0xFF15151A), 1.4);
    c.drawLine(const Offset(-4, -46), const Offset(-4, -12), seam);
    c.drawLine(const Offset(34, -44), const Offset(34, -14), seam);
    c.drawLine(const Offset(-40, -44), const Offset(-40, -14), seam);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-16, -38, 8, 3),
        const Radius.circular(1.5),
      ),
      solid(const Color(0xFFCFD3D8)),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(22, -38, 8, 3),
        const Radius.circular(1.5),
      ),
      solid(const Color(0xFFCFD3D8)),
    );
    // Yellow-black body line + body sheen.
    c.drawLine(
      const Offset(-70, -30),
      const Offset(72, -30),
      stroke(const Color(0x66FFC82E), 2),
    );
    c.drawLine(
      const Offset(-58, -41),
      const Offset(30, -41),
      stroke(const Color(0x44FFFFFF), 2.4),
    );
    // Chrome bumpers, lights.
    final chrome = solid(const Color(0xFFD9DDE2));
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(64, -20, 82, -12),
        const Radius.circular(4),
      ),
      chrome,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-82, -20, -66, -12),
        const Radius.circular(4),
      ),
      chrome,
    );
    c.drawCircle(const Offset(72, -32), 5.5, solid(const Color(0xFFFFF4C2)));
    c.drawCircle(
      const Offset(72, -32),
      5.5,
      stroke(const Color(0xFFD9DDE2), 1.6),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-78, -36, -72, -26),
        const Radius.circular(2),
      ),
      solid(const Color(0xFFE5484D)),
    );
    // Wheel arches.
    final arch = solid(const Color(0xFF131318));
    c.drawCircle(const Offset(-46, -13), 17, arch);
    c.drawCircle(const Offset(46, -13), 17, arch);
  });

  static final Paint _tire = Paint()..color = const Color(0xFF1E1E24);
  static final Paint _hub = Paint()..color = const Color(0xFFD9DDE2);
  static final Paint _spoke = Paint()
    ..color = const Color(0xFF7A7E86)
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round;

  static void paintTaxi(
    Canvas c,
    double wheelPhase, {
    bool facingLeft = false,
  }) {
    _taxiBody ??= _buildTaxi();
    c.save();
    if (facingLeft) c.scale(-1, 1);
    // Tiny suspension bob from wheel rotation.
    final bob = math.sin(wheelPhase * 2) * 0.6;
    c.translate(0, bob);
    c.drawPicture(_taxiBody!);
    c.translate(0, -bob);
    for (final wx in const [-46.0, 46.0]) {
      final ctr = Offset(wx, -13);
      c.drawCircle(ctr, 13, _tire);
      c.drawCircle(ctr, 7, _hub);
      for (var k = 0; k < 3; k++) {
        final a = wheelPhase + k * math.pi / 3;
        final d = Offset(math.cos(a) * 6, math.sin(a) * 6);
        c.drawLine(ctr - d, ctr + d, _spoke);
      }
      c.drawCircle(
        ctr.translate(-3, -4),
        2,
        Paint()..color = const Color(0x88FFFFFF),
      );
    }
    c.restore();
  }

  // ------------------------------------------------------------- hand pump
  static Picture? _pumpBase;
  static Picture? _pumpLever;
  static const Color pumpGreen = Color(0xFF2E9A62);

  static Picture _buildPumpBase() => recordPicture((c) {
    contactShadow(c, const Offset(0, -2), 112, 0.2, 30);
    // Concrete platform: front face + top face + drain lip.
    final front = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-52, -16, 52, 0),
      const Radius.circular(6),
    );
    clayRRect(c, front, const Color(0xFFADA69C), outline: 1.6, sheen: false);
    final top = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-52, -38, 52, -12),
      const Radius.circular(10),
    );
    clayRRect(c, top, const Color(0xFFCFC8BC), outline: 1.6, light: 0.15);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-44, -33, 44, -17),
        const Radius.circular(7),
      ),
      solid(const Color(0x22000000)),
    );
    // Drain spout channel.
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(30, -20, 58, -10),
        const Radius.circular(3),
      ),
      solid(const Color(0xFFB7AFA4)),
    );
    // Pump pedestal (cylinder).
    final ped = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-9, -84, 9, -26),
      const Radius.circular(6),
    );
    c.drawOval(
      const Rect.fromLTRB(-16, -32, 16, -22),
      solid(const Color(0xFF237A4C)),
    );
    clayRRect(c, ped, pumpGreen, outline: 2);
    // Flange ring.
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-12, -58, 12, -52),
        const Radius.circular(3),
      ),
      solid(const Color(0xFF268453)),
    );
    // Spout: from the body towards the viewer-right.
    final spout = Path()
      ..moveTo(6, -74)
      ..lineTo(26, -70)
      ..quadraticBezierTo(32, -68, 31, -60)
      ..lineTo(25, -60)
      ..quadraticBezierTo(25, -64, 22, -64)
      ..lineTo(6, -64)
      ..close();
    clayPath(c, spout, pumpGreen, outline: 1.8);
    // Head housing.
    final head = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-14, -102, 14, -80),
      const Radius.circular(7),
    );
    clayRRect(c, head, pumpGreen, outline: 2);
    c.drawOval(
      const Rect.fromLTRB(-12, -108, 12, -98),
      solid(BeejuPalette.light(pumpGreen, 0.25)),
    );
    // Steel bucket under the spout.
    final bucket = Path()
      ..moveTo(18, -46)
      ..lineTo(44, -46)
      ..lineTo(41, -20)
      ..lineTo(21, -20)
      ..close();
    clayPath(c, bucket, const Color(0xFFB9C2CC), outline: 1.6, light: 0.35);
    c.drawOval(
      const Rect.fromLTRB(17, -50, 45, -42),
      solid(const Color(0xFF8C969F)),
    );
    c.drawOval(
      const Rect.fromLTRB(20, -48.5, 42, -43.5),
      solid(const Color(0xFF5E87A0)),
    );
    c.drawArc(
      const Rect.fromLTRB(16, -60, 46, -36),
      math.pi,
      math.pi,
      false,
      stroke(const Color(0xFF8C969F), 1.4),
    );
  });

  static final Paint _water = Paint();

  static void paintHandPump(Canvas c, double pump, double flow, double t) {
    _pumpBase ??= _buildPumpBase();
    c.drawPicture(_pumpBase!);
    final pu = clamp01(pump);
    final fl = clamp01(flow);
    // Handle: pivots at the head; raised up-left at pump 0, down at 1.
    const pivot = Offset(-10, -96);
    final ang = lerpD(-0.5, 0.42, pu);
    c.save();
    c.translate(pivot.dx, pivot.dy);
    c.rotate(ang);
    c.drawPicture(
      _pumpLever ??= recordPicture((c) {
        final lever = RRect.fromRectAndRadius(
          const Rect.fromLTRB(-60, -4, 14, 4),
          const Radius.circular(4),
        );
        clayRRect(
          c,
          lever,
          BeejuPalette.ink(pumpGreen, 0.05),
          outline: 1.6,
          sheen: false,
        );
        final grip = RRect.fromRectAndRadius(
          const Rect.fromLTRB(-70, -6, -50, 6),
          const Radius.circular(6),
        );
        clayRRect(c, grip, const Color(0xFF2B5E43), outline: 1.4, sheen: false);
      }),
    );
    c.restore();
    c.drawCircle(pivot, 4.5, solid(const Color(0xFFCFD3D8)));
    c.drawCircle(pivot, 2, solid(const Color(0xFF5A5E66)));
    // Water.
    if (fl > 0.01) {
      const mouth = Offset(28, -60);
      const land = Offset(31, -45);
      final w = 2.5 + 5 * fl;
      final wob = math.sin(t * 30) * 0.8 * fl;
      _water.shader = null;
      _water.color = withA(const Color(0xFF8FE3F5), 0.9);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            mouth.dx - w / 2 + wob,
            mouth.dy,
            mouth.dx + w / 2 + wob + 1,
            land.dy,
          ),
          Radius.circular(w / 2),
        ),
        _water,
      );
      _water.color = withA(const Color(0xFFFFFFFF), 0.7);
      c.drawLine(
        Offset(mouth.dx - w * 0.15 + wob, mouth.dy + 2),
        Offset(mouth.dx - w * 0.15 + wob, land.dy - 2),
        _water..strokeWidth = 1.2,
      );
      // Splash droplets.
      _water.color = withA(const Color(0xFFBFF1FA), 0.95);
      for (var i = 0; i < 6; i++) {
        final ph = (t * 2.4 + i / 6) % 1.0;
        final dir = (i - 2.5) / 2.5;
        final pos = land + Offset(dir * 16 * ph, -18 * ph * (1 - ph) * 4 * fl);
        c.drawCircle(pos, (1.8 + fl) * (1 - ph * 0.5), _water);
      }
      // Overflow puddle on the platform.
      _water.color = withA(const Color(0xFF65D6ED), 0.35 * fl);
      c.drawOval(
        Rect.fromCenter(
          center: const Offset(14, -22),
          width: 70 * fl + 10,
          height: 12 * fl + 3,
        ),
        _water,
      );
    }
  }

  // --------------------------------------------------------------- compost
  static Picture? _compostBack;
  static Picture? _compostFront;

  static void _buildCompost() {
    _compostBack = recordPicture((c) {
      contactShadow(c, const Offset(0, -2), 110, 0.2, 30);
      // Inside back wall.
      final back = RRect.fromRectAndRadius(
        const Rect.fromLTRB(-46, -74, 46, -30),
        const Radius.circular(4),
      );
      c.drawRRect(back, solid(const Color(0xFF7A4E2E)));
      for (var y = -70.0; y < -32; y += 12) {
        c.drawRect(
          Rect.fromLTRB(-44, y, 44, y + 9),
          solid(const Color(0xFF8E5D38)),
        );
      }
      // Soil floor inside.
      c.drawRect(
        const Rect.fromLTRB(-44, -40, 44, -26),
        solid(const Color(0xFF4A3424)),
      );
    });
    _compostFront = recordPicture((c) {
      const wood = Color(0xFFB97442);
      // Side posts.
      for (final x in [-50.0, 44.0]) {
        clayRRect(
          c,
          RRect.fromRectAndRadius(
            Rect.fromLTRB(x, -78, x + 7, 0),
            const Radius.circular(3),
          ),
          BeejuPalette.ink(wood, 0.1),
          outline: 1.4,
          sheen: false,
        );
      }
      // Front slats with gaps.
      for (var k = 0; k < 3; k++) {
        final y = -44.0 + k * 14;
        clayRRect(
          c,
          RRect.fromRectAndRadius(
            Rect.fromLTRB(-48, y, 48, y + 11),
            const Radius.circular(3),
          ),
          wood,
          outline: 1.4,
          sheen: k == 0,
        );
      }
      // A little leaf emblem plaque.
      c.drawCircle(const Offset(0, -24), 7, solid(const Color(0xFFFFF5DA)));
      final leaf = Path()
        ..moveTo(-4, -21)
        ..quadraticBezierTo(-4, -29, 4, -28)
        ..quadraticBezierTo(4, -20, -4, -21)
        ..close();
      c.drawPath(leaf, solid(const Color(0xFF4FA347)));
    });
  }

  static final Paint _heap = Paint();

  static void paintCompost(Canvas c, double fill, double glow, double t) {
    if (_compostBack == null) _buildCompost();
    final f = clamp01(fill);
    final g = clamp01(glow);
    if (g > 0) {
      final pulse = 0.75 + 0.25 * math.sin(t * 3);
      c.drawCircle(
        const Offset(0, -50),
        90,
        Paint()
          ..shader = Gradient.radial(const Offset(0, -50), 90, [
            withA(BeejuPalette.goldenLife, 0.45 * g * pulse),
            withA(BeejuPalette.goldenLife, 0),
          ]),
      );
    }
    c.drawPicture(_compostBack!);
    // Heap: mound rising above the rim as it fills.
    final top = lerpD(-38, -86, f);
    final heap = Path()
      ..moveTo(-44, -30)
      ..quadraticBezierTo(-40, top + 6, -12, top)
      ..quadraticBezierTo(6, top - 4, 22, top + 4)
      ..quadraticBezierTo(42, top + 10, 44, -30)
      ..close();
    _heap.shader = Gradient.linear(Offset(-20, top), const Offset(20, -30), [
      const Color(0xFF6E4A30),
      const Color(0xFF3B281C),
    ]);
    c.drawPath(heap, _heap);
    _heap.shader = null;
    if (f > 0.05) {
      // Peels and leaves on top.
      const bits = [
        (Offset(-20, 6), Color(0xFFF2C230)),
        (Offset(-4, 2), Color(0xFF5DBB4A)),
        (Offset(12, 7), Color(0xFFFF8A3C)),
        (Offset(24, 12), Color(0xFF8BC34A)),
        (Offset(-30, 14), Color(0xFFE5484D)),
      ];
      for (final (o, col) in bits) {
        _heap.color = col;
        c.drawOval(
          Rect.fromCenter(
            center: Offset(o.dx, top + o.dy),
            width: 9 * f + 3,
            height: 4 * f + 2,
          ),
          _heap,
        );
      }
      _heap.color = const Color(0x33FFFFFF);
      c.drawOval(
        Rect.fromCenter(center: Offset(-14, top + 4), width: 22, height: 5),
        _heap,
      );
    }
    // Warm steam wisps (healthy compost breathes).
    if (f > 0.3) {
      _heap.color = withA(const Color(0xFFFFFFFF), 0.25 * f);
      for (var i = 0; i < 3; i++) {
        final ph = (t * 0.4 + i / 3) % 1.0;
        c.drawCircle(
          Offset(-10 + i * 12 + math.sin(t + i) * 3, top - 6 - ph * 30),
          3 + ph * 5,
          _heap..color = withA(const Color(0xFFFFFFFF), 0.25 * f * (1 - ph)),
        );
      }
    }
    c.drawPicture(_compostFront!);
    // Seeds ready: golden glints peeking out of the heap.
    if (g > 0) {
      for (var i = 0; i < 3; i++) {
        final pos = Offset(-16 + i * 16.0, top + 6 + (i == 1 ? -4 : 0));
        c.save();
        c.translate(pos.dx, pos.dy - math.sin(t * 2.5 + i) * 1.5 * g);
        c.scale(g);
        ItemArt.paintSeed(c, 16, glow: g, t: t + i);
        c.restore();
      }
      _heap.color = withA(const Color(0xFFFFF6D0), g);
      for (var i = 0; i < 4; i++) {
        final tw = math.sin(t * 4 + i * 1.7);
        if (tw < 0.3) continue;
        final p = Offset(-30 + i * 20.0, top - 12 - (i % 2) * 10);
        final s = (tw - 0.3) * 8;
        c.drawPath(
          Path()
            ..moveTo(p.dx, p.dy - s)
            ..lineTo(p.dx + s * 0.25, p.dy)
            ..lineTo(p.dx, p.dy + s)
            ..lineTo(p.dx - s * 0.25, p.dy)
            ..close()
            ..moveTo(p.dx - s, p.dy)
            ..lineTo(p.dx, p.dy + s * 0.25)
            ..lineTo(p.dx + s, p.dy)
            ..lineTo(p.dx, p.dy - s * 0.25)
            ..close(),
          _heap,
        );
      }
    }
  }

  // ----------------------------------------------------------- street lamp
  static Picture? _lamp;

  static Picture _buildLamp() => recordPicture((c) {
    contactShadow(c, const Offset(0, -2), 40, 0.2, 12);
    const pole = Color(0xFF4F6E68);
    clayRRect(
      c,
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-11, -26, 11, 0),
        const Radius.circular(4),
      ),
      const Color(0xFF6B807A),
      outline: 1.6,
    );
    clayRRect(
      c,
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-4.5, -200, 4.5, -24),
        const Radius.circular(4),
      ),
      pole,
      outline: 1.6,
      sheen: false,
    );
    c.drawRect(
      const Rect.fromLTRB(-3, -196, -1, -30),
      solid(const Color(0x40FFFFFF)),
    );
    // Curved arm.
    final arm = Path()
      ..moveTo(0, -196)
      ..quadraticBezierTo(2, -222, 30, -220)
      ..lineTo(46, -218);
    c.drawPath(arm, stroke(BeejuPalette.ink(pole, 0.3), 7));
    c.drawPath(arm, stroke(pole, 5));
    // Lamp hood.
    final hood = Path()
      ..moveTo(30, -214)
      ..quadraticBezierTo(46, -230, 62, -214)
      ..close();
    clayPath(c, hood, pole, outline: 1.6);
  });

  static void paintStreetLamp(Canvas c, double restoration, double t) {
    _lamp ??= _buildLamp();
    final r = clamp01(restoration / 100);
    final on = smoothstep(0.45, 0.85, r);
    const bulb = Offset(46, -211);
    if (on > 0) {
      final flicker = 0.92 + 0.08 * math.sin(t * 7.3) * math.sin(t * 3.1);
      // Warm pool of light on the ground.
      c.save();
      c.translate(40, -4);
      c.scale(1, 0.4);
      c.drawCircle(
        Offset.zero,
        110,
        Paint()
          ..shader = Gradient.radial(Offset.zero, 110, [
            withA(const Color(0xFFFFD98A), 0.28 * on * flicker),
            withA(const Color(0xFFFFD98A), 0),
          ]),
      );
      c.restore();
    }
    c.drawPicture(_lamp!);
    c.drawOval(
      Rect.fromCenter(center: bulb, width: 16, height: 9),
      solid(lerpC(const Color(0xFF9C9A94), const Color(0xFFFFF3C4), on)),
    );
    if (on > 0) {
      c.drawCircle(
        bulb,
        60,
        Paint()
          ..shader = Gradient.radial(
            bulb,
            60,
            [
              withA(const Color(0xFFFFE6A0), 0.55 * on),
              withA(const Color(0xFFFFC845), 0.15 * on),
              withA(const Color(0xFFFFC845), 0),
            ],
            const [0, 0.3, 1],
          ),
      );
    }
  }

  // ----------------------------------------------------------------- bench
  static Picture? _bench;

  static Picture _buildBench() => recordPicture((c) {
    contactShadow(c, const Offset(0, -2), 110, 0.2, 22);
    const stone = Color(0xFFBDB4A8);
    const wood = Color(0xFFB97442);
    // Legs.
    for (final x in [-40.0, 30.0]) {
      clayRRect(
        c,
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x, -26, x + 10, 0),
          const Radius.circular(3),
        ),
        stone,
        outline: 1.5,
        sheen: false,
      );
    }
    // Backrest (behind the seat, seen slightly from above).
    for (var k = 0; k < 2; k++) {
      clayRRect(
        c,
        RRect.fromRectAndRadius(
          Rect.fromLTRB(-50, -60 + k * 11.0, 50, -52 + k * 11.0),
          const Radius.circular(4),
        ),
        BeejuPalette.ink(wood, 0.08),
        outline: 1.4,
        sheen: false,
      );
    }
    for (final x in [-38.0, 32.0]) {
      c.drawRect(
        Rect.fromLTRB(x, -54, x + 6, -30),
        solid(BeejuPalette.ink(stone, 0.15)),
      );
    }
    // Seat top face (slats).
    for (var k = 0; k < 3; k++) {
      clayRRect(
        c,
        RRect.fromRectAndRadius(
          Rect.fromLTRB(-52, -34 + k * 6.0, 52, -29 + k * 6.0),
          const Radius.circular(3),
        ),
        BeejuPalette.light(wood, 0.05 * k),
        outline: 1.2,
        sheen: k == 0,
      );
    }
  });

  static void paintBench(Canvas c) => c.drawPicture(_bench ??= _buildBench());
}
