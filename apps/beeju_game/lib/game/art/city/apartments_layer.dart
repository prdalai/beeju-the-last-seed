import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';

import 'city_util.dart';

/// Two rows of Mumbai/Thane-style housing society blocks and old chawls:
/// balconies, grilles, clothes lines, AC units, rain stains and black rooftop
/// water tanks. Each building is one cached Picture (culled by bounds).
/// Balcony greenery grows dynamically with restoration (cheap point draws).
class ApartmentsLayer {
  ApartmentsLayer._();

  static const double x0 = -1600;
  static const double x1 = 4000;
  static const double storeyH = 50;

  static List<CachedChunk>? _front;
  static List<CachedChunk>? _back;
  static final List<_Plant> _plants = [];

  static const List<Color> _facades = [
    Color(0xFFEBC6B6), // dusty pink
    Color(0xFFF1DE9E), // pale yellow
    Color(0xFFB4D8C5), // sea green
    Color(0xFFBBD0E6), // powder blue
    Color(0xFFEEE3CD), // cream
    Color(0xFFD8C0DD), // lilac
    Color(0xFFF2C394), // peach
  ];

  static List<CachedChunk> _buildRow({required bool front}) {
    final rng = Rng(front ? 101 : 202);
    final out = <CachedChunk>[];
    var x = x0 + rng.range(0, 80);
    var i = 0;
    while (x < x1) {
      final chawl = !front && rng.chance(0.35);
      final w = chawl ? rng.range(360, 480) : rng.range(210, 320);
      final floors = chawl
          ? 2 + rng.nextInt(2)
          : (front ? 4 + rng.nextInt(3) : 5 + rng.nextInt(3));
      final baseY = front ? 0.0 : -40.0;
      final top = baseY - floors * storeyH - (chawl ? 0 : 6);
      final color = _facades[(i * 3 + (front ? 1 : 4)) % _facades.length];
      final bx = x;
      final pic = recordPicture((c) {
        if (chawl) {
          _paintChawl(c, bx, top, w, baseY, floors, color, rng);
        } else {
          _paintBlock(
            c,
            bx,
            top,
            w,
            baseY,
            floors,
            color,
            rng,
            front ? _plants : null,
          );
        }
      });
      out.add(
        CachedChunk(pic, Rect.fromLTRB(bx - 30, top - 90, bx + w + 30, 300)),
      );
      x += w + (front ? rng.range(50, 150) : rng.range(20, 90));
      i++;
    }
    return out;
  }

  // ------------------------------------------------------------ apartments
  static void _paintBlock(
    Canvas c,
    double x,
    double top,
    double w,
    double baseY,
    int floors,
    Color color,
    Rng rng,
    List<_Plant>? plants,
  ) {
    final facade = Rect.fromLTRB(x, top, x + w, 300);
    // Drop shadow on whatever is behind (soft, to the right).
    c.drawRRect(
      RRect.fromRectAndRadius(
        facade.shift(const Offset(10, 6)),
        const Radius.circular(8),
      ),
      solid(const Color(0x22201828)),
    );
    final fp = Paint()
      ..shader = Gradient.linear(
        facade.topLeft,
        Offset(facade.right, facade.top + 260),
        [BeejuPalette.light(color, 0.18), BeejuPalette.ink(color, 0.12)],
      );
    c.drawRRect(
      RRect.fromRectAndCorners(
        facade,
        topLeft: const Radius.circular(8),
        topRight: const Radius.circular(8),
      ),
      fp,
    );
    // Lit left edge (clay bevel).
    c.drawRect(
      Rect.fromLTRB(x + 2, top + 4, x + 7, 300),
      solid(const Color(0x30FFFFFF)),
    );
    // Floor bands (slab edges).
    final slab = solid(BeejuPalette.light(color, 0.3));
    final slabShade = solid(withA(BeejuPalette.ink(color, 0.4), 0.35));
    for (var f = 0; f <= floors; f++) {
      final y = baseY - f * storeyH;
      c.drawRect(Rect.fromLTWH(x, y - 4, w, 4), slab);
      c.drawRect(Rect.fromLTWH(x, y, w, 2), slabShade);
    }
    // Column types (consistent vertically, like real elevations).
    final cols = math.max(3, (w / 62).floor());
    final mw = w / cols;
    final types = List<int>.generate(
      cols,
      (k) => rng.nextInt(4),
    ); // 0 balcony 1 grille 2 window 3 window
    final stairCol = rng.chance(0.6) ? rng.nextInt(cols) : -1;
    final grilleColor = rng.pick(const [
      Color(0xFF3E7A6A),
      Color(0xFFEDEDED),
      Color(0xFF5A6D8C),
      Color(0xFF8A5A44),
    ]);
    for (var f = 0; f < floors; f++) {
      final y0 = baseY - (f + 1) * storeyH; // top of storey
      for (var k = 0; k < cols; k++) {
        final mx = x + k * mw;
        final cell = Rect.fromLTWH(mx + 6, y0 + 6, mw - 12, storeyH - 10);
        if (k == stairCol) {
          _jaali(c, cell, color);
          continue;
        }
        switch (types[k]) {
          case 0:
            _balcony(c, cell, color, rng, plants);
          case 1:
            _grilleBalcony(c, cell, grilleColor, rng);
          default:
            _window(c, cell, color, rng);
        }
      }
    }
    // Rain stains: soft streaks from the roof and below some windows.
    final stain = Paint();
    for (var s = 0; s < (w / 40).floor(); s++) {
      final sx = x + rng.range(8, w - 12);
      final sy = top + rng.range(0, 30);
      final len = rng.range(40, 140);
      stain.shader = Gradient.linear(Offset(sx, sy), Offset(sx, sy + len), [
        const Color(0x26302A35),
        const Color(0x00302A35),
      ]);
      c.drawRect(Rect.fromLTWH(sx, sy, rng.range(4, 12), len), stain);
    }
    // Roof: top face + parapet.
    final roof = Rect.fromLTRB(x + 3, top - 14, x + w - 3, top + 2);
    c.drawRRect(
      RRect.fromRectAndRadius(roof, const Radius.circular(5)),
      solid(BeejuPalette.light(color, 0.35)),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(x + 10, top - 11, x + w - 10, top - 2),
        const Radius.circular(3),
      ),
      solid(BeejuPalette.ink(color, 0.12)),
    );
    // Lift machine room.
    if (rng.chance(0.6)) {
      final mrx = x + rng.range(20, w - 90);
      final mr = RRect.fromRectAndRadius(
        Rect.fromLTWH(mrx, top - 46, 64, 38),
        const Radius.circular(5),
      );
      clayRRect(c, mr, BeejuPalette.light(color, 0.1), outline: 1.5);
    }
    // Black water tanks.
    final nTanks = 1 + rng.nextInt(3);
    for (var tk = 0; tk < nTanks; tk++) {
      final tx = x + 18 + (w - 60) * ((tk + 0.5) / nTanks) + rng.range(-10, 10);
      waterTank(c, Offset(tx, top - 4), rng.range(26, 34));
    }
    // TV antenna / dish.
    if (rng.chance(0.5)) {
      final ax = x + rng.range(20, w - 20);
      c.drawLine(
        Offset(ax, top - 8),
        Offset(ax, top - 50),
        stroke(const Color(0xFF6E6A70), 1.6),
      );
      for (var a = 0; a < 3; a++) {
        c.drawLine(
          Offset(ax - 10 + a * 2, top - 46 + a * 6),
          Offset(ax + 10 - a * 2, top - 46 + a * 6),
          stroke(const Color(0xFF6E6A70), 1.4),
        );
      }
    } else {
      final dx = x + rng.range(20, w - 20);
      c.drawOval(
        Rect.fromCenter(center: Offset(dx, top - 20), width: 18, height: 22),
        solid(const Color(0xFFE6E2DC)),
      );
      c.drawLine(
        Offset(dx, top - 20),
        Offset(dx + 8, top - 26),
        stroke(const Color(0xFF8A8580), 1.4),
      );
    }
  }

  /// Black ribbed plastic water tank, origin = bottom centre.
  static void waterTank(Canvas c, Offset base, double s) {
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(base.dx - s / 2, base.dy - s * 1.05, s, s * 1.05),
      Radius.circular(s * 0.22),
    );
    c.drawRRect(
      body,
      Paint()
        ..shader = Gradient.linear(
          body.outerRect.topLeft,
          body.outerRect.topRight,
          [const Color(0xFF4A4C52), const Color(0xFF24252A)],
        ),
    );
    final rib = stroke(const Color(0x40FFFFFF), 1.2);
    for (var k = 1; k <= 3; k++) {
      final y = base.dy - s * 1.05 * k / 4;
      c.drawLine(
        Offset(base.dx - s / 2 + 2, y),
        Offset(base.dx + s / 2 - 2, y),
        rib,
      );
    }
    c.drawOval(
      Rect.fromCenter(
        center: Offset(base.dx, base.dy - s * 1.05),
        width: s * 0.9,
        height: s * 0.28,
      ),
      solid(const Color(0xFF5A5C62)),
    );
    c.drawOval(
      Rect.fromCenter(
        center: Offset(base.dx, base.dy - s * 1.1),
        width: s * 0.36,
        height: s * 0.14,
      ),
      solid(const Color(0xFF34363B)),
    );
    c.drawRect(
      Rect.fromLTWH(base.dx - s / 2 + 3, base.dy - s * 0.95, 3, s * 0.8),
      solid(const Color(0x30FFFFFF)),
    );
  }

  static void _jaali(Canvas c, Rect cell, Color color) {
    c.drawRect(cell, solid(BeejuPalette.ink(color, 0.08)));
    final hole = solid(withA(BeejuPalette.ink(color, 0.55), 0.8));
    for (var y = cell.top + 4; y < cell.bottom - 5; y += 9) {
      for (var x = cell.left + 4; x < cell.right - 5; x += 9) {
        c.drawRect(Rect.fromLTWH(x, y, 5, 5), hole);
      }
    }
  }

  static void _balcony(
    Canvas c,
    Rect cell,
    Color color,
    Rng rng,
    List<_Plant>? plants,
  ) {
    // Recessed dark doorway + window.
    final inner = Rect.fromLTRB(
      cell.left + 4,
      cell.top + 2,
      cell.right - 4,
      cell.bottom,
    );
    c.drawRect(inner, solid(BeejuPalette.ink(color, 0.45)));
    final door = Rect.fromLTWH(
      inner.left + 6,
      inner.top + 6,
      inner.width * 0.36,
      inner.height - 6,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(door, const Radius.circular(2)),
      solid(
        rng.pick(const [
          Color(0xFF8A5A3C),
          Color(0xFF6C7FA0),
          Color(0xFF5E8A6A),
        ]),
      ),
    );
    c.drawRect(
      Rect.fromLTWH(
        door.right + 6,
        inner.top + 8,
        inner.width * 0.36,
        inner.height * 0.4,
      ),
      solid(const Color(0xFF9DB5C8)),
    );
    // Clothes line.
    if (rng.chance(0.55)) {
      final ly = inner.top + 8;
      c.drawLine(
        Offset(inner.left + 2, ly),
        Offset(inner.right - 2, ly + 2),
        stroke(const Color(0xAAFFFFFF), 1),
      );
      var cx = inner.left + 5;
      while (cx < inner.right - 10) {
        final cw = rng.range(6, 12);
        final ch = rng.range(10, 20);
        final col = rng.pick(const [
          Color(0xFFE94F64),
          Color(0xFFFFC845),
          Color(0xFF4FB3E8),
          Color(0xFFFFFFFF),
          Color(0xFF8E6CD8),
          Color(0xFF5DBB4A),
          Color(0xFFFF8A3C),
        ]);
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx, ly, cw, ch),
            const Radius.circular(1.5),
          ),
          solid(col),
        );
        cx += cw + rng.range(2, 6);
      }
    }
    // Projecting slab + railing.
    final rail = Rect.fromLTRB(
      cell.left - 3,
      cell.bottom - 16,
      cell.right + 3,
      cell.bottom,
    );
    c.drawRect(
      Rect.fromLTRB(rail.left, rail.bottom - 3, rail.right, rail.bottom + 3),
      solid(BeejuPalette.light(color, 0.25)),
    );
    final rp = stroke(const Color(0xFF5E6470), 1.4, cap: StrokeCap.butt);
    c.drawLine(rail.topLeft, rail.topRight, stroke(const Color(0xFF5E6470), 2));
    for (var bx = rail.left + 3; bx < rail.right; bx += 5) {
      c.drawLine(Offset(bx, rail.top), Offset(bx, rail.bottom), rp);
    }
    // Pots on the ledge (dead stubs when polluted; greenery added live).
    final nPots = rng.nextInt(3);
    for (var p = 0; p < nPots; p++) {
      final px =
          rail.left +
          8 +
          (rail.width - 16) * (p + rng.range(0.2, 0.8)) / math.max(1, nPots);
      final pot = Rect.fromLTWH(px - 4.5, rail.top - 8, 9, 8);
      c.drawRRect(
        RRect.fromRectAndRadius(pot, const Radius.circular(2)),
        solid(const Color(0xFFB4643C)),
      );
      c.drawLine(
        Offset(px, pot.top),
        Offset(px + 2, pot.top - 6),
        stroke(const Color(0xFF7A6250), 1.2),
      );
      plants?.add(
        _Plant(
          Offset(px, pot.top),
          rng.range(0.08, 0.85),
          0,
          rng.range(0.8, 1.3),
        ),
      );
    }
    // Creeper anchor hanging down from the railing.
    if (plants != null && rng.chance(0.35)) {
      plants.add(
        _Plant(
          Offset(rail.left + rng.range(4, rail.width - 4), rail.bottom),
          rng.range(0.15, 0.95),
          1,
          rng.range(0.7, 1.4),
        ),
      );
    }
  }

  static void _grilleBalcony(Canvas c, Rect cell, Color grille, Rng rng) {
    final box = Rect.fromLTRB(
      cell.left - 2,
      cell.top + 1,
      cell.right + 2,
      cell.bottom + 2,
    );
    c.drawRect(box, solid(const Color(0xFF4A4655)));
    // Something inside: a cupboard, a cycle, more clothes.
    if (rng.chance(0.5)) {
      c.drawRect(
        Rect.fromLTWH(
          box.left + 6,
          box.top + 10,
          box.width * 0.35,
          box.height - 12,
        ),
        solid(const Color(0xFF7A6A88)),
      );
    }
    final gp = stroke(grille, 1.6, cap: StrokeCap.butt);
    for (var x = box.left + 2; x <= box.right; x += 7) {
      c.drawLine(Offset(x, box.top), Offset(x, box.bottom), gp);
    }
    for (var y = box.top + 2; y <= box.bottom; y += 12) {
      c.drawLine(Offset(box.left, y), Offset(box.right, y), gp);
    }
    // Decorative arcs common on Indian grilles.
    final arc = Path();
    for (var x = box.left + 4; x < box.right - 8; x += 14) {
      arc.addArc(Rect.fromLTWH(x, box.top + 4, 12, 12), math.pi, math.pi);
    }
    c.drawPath(arc, stroke(grille, 1.4));
    c.drawRect(box, stroke(BeejuPalette.ink(grille, 0.2), 2));
  }

  static void _window(Canvas c, Rect cell, Color color, Rng rng) {
    final win = Rect.fromLTRB(
      cell.left + 6,
      cell.top + 8,
      cell.right - 6,
      cell.bottom - 6,
    );
    // Frame + glass with a reflection.
    c.drawRect(win.inflate(2), solid(BeejuPalette.light(color, 0.4)));
    c.drawRect(
      win,
      vGrad(win, const Color(0xFF7D90A8), const Color(0xFF4F5D74)),
    );
    c.drawLine(
      Offset(win.left + 4, win.bottom - 4),
      Offset(win.left + win.width * 0.5, win.top + 3),
      stroke(const Color(0x40FFFFFF), 3),
    );
    // Window grill bars.
    final gp = stroke(const Color(0xAA3A3E48), 1.1, cap: StrokeCap.butt);
    for (var x = win.left + 4; x < win.right; x += 6) {
      c.drawLine(Offset(x, win.top), Offset(x, win.bottom), gp);
    }
    // Chhajja sunshade.
    final sh = Rect.fromLTRB(
      cell.left - 1,
      cell.top + 1,
      cell.right + 1,
      cell.top + 7,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(sh, const Radius.circular(2)),
      solid(BeejuPalette.light(color, 0.28)),
    );
    c.drawRect(
      Rect.fromLTRB(sh.left, sh.bottom, sh.right, sh.bottom + 3),
      solid(const Color(0x33201828)),
    );
    // AC unit outdoor box.
    if (rng.chance(0.35)) {
      final ac = Rect.fromLTWH(win.right - 22, win.bottom - 6, 26, 16);
      clayRRect(
        c,
        RRect.fromRectAndRadius(ac, const Radius.circular(3)),
        const Color(0xFFE6E4DE),
        outline: 1,
        sheen: false,
      );
      c.drawCircle(
        ac.center.translate(-3, 0),
        5,
        solid(const Color(0xFF8D8C88)),
      );
      c.drawCircle(
        ac.center.translate(-3, 0),
        1.6,
        solid(const Color(0xFF5E5D5A)),
      );
    }
  }

  // ----------------------------------------------------------------- chawl
  static void _paintChawl(
    Canvas c,
    double x,
    double top,
    double w,
    double baseY,
    int floors,
    Color color,
    Rng rng,
  ) {
    final facade = Rect.fromLTRB(x, top, x + w, 300);
    c.drawRect(
      facade.shift(const Offset(10, 6)),
      solid(const Color(0x22201828)),
    );
    c.drawRect(
      facade,
      vGrad(
        facade,
        BeejuPalette.light(color, 0.1),
        BeejuPalette.ink(color, 0.15),
      ),
    );
    for (var f = 0; f < floors; f++) {
      final y0 = baseY - (f + 1) * storeyH;
      // Corridor (verandah) in shade.
      final corr = Rect.fromLTRB(x + 6, y0 + 6, x + w - 6, y0 + storeyH - 4);
      c.drawRect(corr, solid(BeejuPalette.ink(color, 0.4)));
      // Row of doors.
      for (var dx = corr.left + 12; dx < corr.right - 20; dx += 42) {
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(dx, corr.top + 6, 16, corr.height - 6),
            const Radius.circular(2),
          ),
          solid(
            rng.pick(const [
              Color(0xFF6F9A8A),
              Color(0xFF9A6A4E),
              Color(0xFF6E7FA6),
            ]),
          ),
        );
        c.drawRect(
          Rect.fromLTWH(dx + 22, corr.top + 8, 12, 12),
          solid(const Color(0xFF8FA5B8)),
        );
      }
      // Long clothes lines.
      final ly = corr.top + 5;
      c.drawLine(
        Offset(corr.left, ly),
        Offset(corr.right, ly),
        stroke(const Color(0x99FFFFFF), 1),
      );
      for (
        var cx = corr.left + 6;
        cx < corr.right - 14;
        cx += rng.range(14, 40)
      ) {
        c.drawRect(
          Rect.fromLTWH(cx, ly, rng.range(6, 18), rng.range(8, 22)),
          solid(
            rng.pick(const [
              Color(0xFFE94F64),
              Color(0xFFFFC845),
              Color(0xFF4FB3E8),
              Color(0xFFF7F2E8),
              Color(0xFFFF8A3C),
            ]),
          ),
        );
      }
      // Wooden railing.
      final rail = Rect.fromLTRB(
        x + 2,
        y0 + storeyH - 16,
        x + w - 2,
        y0 + storeyH - 2,
      );
      c.drawRect(
        Rect.fromLTRB(rail.left, rail.top, rail.right, rail.top + 3),
        solid(const Color(0xFF8A5A3A)),
      );
      for (var bx = rail.left + 4; bx < rail.right; bx += 8) {
        c.drawLine(
          Offset(bx, rail.top),
          Offset(bx, rail.bottom),
          stroke(const Color(0xFF7A4E32), 2, cap: StrokeCap.butt),
        );
      }
      c.drawRect(
        Rect.fromLTRB(x, y0 + storeyH - 3, x + w, y0 + storeyH + 1),
        solid(BeejuPalette.light(color, 0.25)),
      );
    }
    // Sloped Mangalore-tile roof.
    final roof = Path()
      ..moveTo(x - 12, top + 4)
      ..lineTo(x + 26, top - 40)
      ..lineTo(x + w - 26, top - 40)
      ..lineTo(x + w + 12, top + 4)
      ..close();
    clayPath(c, roof, const Color(0xFFB4553A), outline: 2);
    final tile = stroke(const Color(0x55601F14), 1.4);
    for (var k = 1; k < 4; k++) {
      final y = top - 40 + k * 11;
      final inset = 26 - k * 9.5;
      c.drawLine(Offset(x + inset, y), Offset(x + w - inset, y), tile);
    }
    for (var tx = x + 30; tx < x + w - 30; tx += 12) {
      c.drawLine(
        Offset(tx, top - 38),
        Offset(tx + (tx - x - w / 2) * 0.06, top + 2),
        stroke(const Color(0x33601F14), 1),
      );
    }
    if (rng.chance(0.7)) {
      waterTank(c, Offset(x + w * rng.range(0.25, 0.75), top - 30), 28);
    }
  }

  // ------------------------------------------------------------- painting
  static void paintBackRow(Canvas c, Rect layerView) {
    drawChunks(c, _back ??= _buildRow(front: false), layerView);
  }

  static void paintFrontRow(Canvas c, Rect layerView) {
    drawChunks(c, _front ??= _buildRow(front: true), layerView);
  }

  static final Paint _leafDark = Paint()
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  static final Paint _leafLight = Paint()
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  static final Paint _flower = Paint()
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  static final Paint _vine = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  /// Balcony plants and creepers on the front row (call inside the front
  /// row's parallax transform, after [paintFrontRow]).
  static void paintGreenery(Canvas c, Rect layerView, double r, double t) {
    if (r < 0.05) return;
    if (_front == null) paintFrontRow(c, Rect.zero);
    _leafDark.color = const Color(0xFF2F7D3E);
    _leafLight.color = const Color(0xFF7CC94A);
    _flower.color = const Color(0xFFFF8FB1);
    _vine.color = const Color(0xFF3E7D3A);
    for (final p in _plants) {
      if (p.base.dx < layerView.left - 40 || p.base.dx > layerView.right + 40) {
        continue;
      }
      if (p.base.dy < layerView.top - 80 ||
          p.base.dy > layerView.bottom + 120) {
        continue;
      }
      final g = smoothstep(p.th, p.th + 0.18, r);
      if (g <= 0) continue;
      final sway = math.sin(t * 1.3 + p.base.dx * 0.05) * 1.2 * g;
      if (p.kind == 0) {
        c.save();
        c.translate(p.base.dx + sway, p.base.dy);
        c.scale(g * p.size);
        _leafDark.strokeWidth = 7;
        c.drawRawPoints(PointMode.points, _bushPts, _leafDark);
        _leafLight.strokeWidth = 4.2;
        c.drawRawPoints(PointMode.points, _bushHi, _leafLight);
        if (r > 0.7 && p.th < 0.5) {
          _flower.strokeWidth = 2.6;
          c.drawRawPoints(PointMode.points, _bushFlowers, _flower);
        }
        c.restore();
      } else {
        final len = 46 * p.size * g;
        c.save();
        c.translate(p.base.dx, p.base.dy);
        _vine.strokeWidth = 1.6;
        c.drawLine(Offset.zero, Offset(sway * 2, len), _vine);
        c.drawLine(
          const Offset(4, 0),
          Offset(4 + sway * 1.5, len * 0.7),
          _vine,
        );
        final n = (len / 5).floor();
        for (var k = 0; k < n; k++) {
          final y = k * 5.0 + 3;
          final s = (k.isEven ? -3.0 : 3.0) + sway * y / len * 2;
          c.drawCircle(
            Offset(s + (k % 3 == 0 ? 4 : 0), y),
            k.isEven ? 3.0 : 2.4,
            k % 3 == 0 ? _leafSolidLight : _leafSolid,
          );
        }
        c.restore();
      }
    }
  }

  static final Paint _leafSolid = Paint()..color = const Color(0xFF3F8F45);
  static final Paint _leafSolidLight = Paint()..color = const Color(0xFF8AD150);

  static final Float32List _bushPts = Float32List.fromList([
    0, -6, -5, -9, 5, -10, -2, -14, 3, -16, -7, -4, 7, -5, 0, -19, //
  ]);
  static final Float32List _bushHi = Float32List.fromList([
    -3,
    -11,
    3,
    -13,
    0,
    -17,
    -6,
    -7,
    5,
    -8,
  ]);
  static final Float32List _bushFlowers = Float32List.fromList([
    -4,
    -15,
    4,
    -12,
    1,
    -20,
  ]);
}

class _Plant {
  _Plant(this.base, this.th, this.kind, this.size);
  final Offset base;
  final double th;
  final int kind;
  final double size;
}
