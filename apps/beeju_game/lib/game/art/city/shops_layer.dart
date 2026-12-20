import 'dart:math' as math;
import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';

import 'apartments_layer.dart';
import 'city_util.dart';
import 'sky_layer.dart';

enum _ShopKind {
  kirana,
  chai,
  fruit,
  flowers,
  chemist,
  electric,
  closed,
  tailor,
}

/// The row of small roadside shops facing the road (world space, no
/// parallax). Bases sit on y = 0. Each shop is one cached Picture; utility
/// poles and their sagging wires are a second cached pass on top. Live
/// overlays: chai steam, generator exhaust, festive bunting at high
/// restoration.
class ShopsLayer {
  ShopsLayer._();

  static const double x0 = -800;
  static const double x1 = 3200;

  static List<CachedChunk>? _shops;
  static List<CachedChunk>? _poles;
  static final List<Offset> _steam = [];
  static final List<Offset> _exhaust = [];
  static final List<Offset> _poleTops = [];

  static const List<Color> _walls = [
    Color(0xFFF3D9A4),
    Color(0xFFC9E2D2),
    Color(0xFFF2C6B4),
    Color(0xFFD3DCEB),
    Color(0xFFEFE6D2),
    Color(0xFFE7CBE0),
  ];
  static const List<(Color, Color)> _awnings = [
    (Color(0xFF2F86C8), Color(0xFFF5F1E6)),
    (Color(0xFF3AA35B), Color(0xFFF5F1E6)),
    (Color(0xFFF07A2E), Color(0xFFFFF1C9)),
    (Color(0xFFD9434E), Color(0xFFF5F1E6)),
    (Color(0xFF7B5CC4), Color(0xFFF5F1E6)),
  ];

  static void _build() {
    final rng = Rng(303);
    final shops = <CachedChunk>[];
    final order = [
      _ShopKind.flowers,
      _ShopKind.kirana,
      _ShopKind.closed,
      _ShopKind.chai,
      _ShopKind.fruit,
      _ShopKind.chemist,
      _ShopKind.tailor,
      _ShopKind.kirana,
      _ShopKind.electric,
      _ShopKind.chai,
      _ShopKind.fruit,
      _ShopKind.closed,
      _ShopKind.flowers,
      _ShopKind.kirana,
      _ShopKind.chemist,
      _ShopKind.fruit,
      _ShopKind.tailor,
      _ShopKind.chai,
      _ShopKind.electric,
      _ShopKind.kirana,
    ];
    var x = x0;
    var i = 0;
    while (x < x1) {
      final kind = order[i % order.length];
      final w = kind == _ShopKind.chai
          ? rng.range(120, 140)
          : rng.range(160, 220);
      final twoStorey = kind != _ShopKind.chai && rng.chance(0.55);
      final sx = x;
      final idx = i;
      final pic = recordPicture(
        (c) => _paintShop(c, kind, sx, w, twoStorey, idx, rng),
      );
      shops.add(
        CachedChunk(pic, Rect.fromLTRB(sx - 40, -260, sx + w + 40, 10)),
      );
      x += w + (rng.chance(0.3) ? rng.range(6, 24) : 0);
      i++;
    }
    _shops = shops;
    // Poles and wires.
    final poles = <CachedChunk>[];
    _poleTops.clear();
    for (var px = x0 + 90; px < x1; px += rng.range(340, 460)) {
      _poleTops.add(Offset(px, -232));
    }
    for (var k = 0; k < _poleTops.length; k++) {
      final p = _poleTops[k];
      final next = k + 1 < _poleTops.length ? _poleTops[k + 1] : null;
      final pic = recordPicture((c) => _paintPole(c, p, next, rng));
      poles.add(
        CachedChunk(
          pic,
          Rect.fromLTRB(p.dx - 30, -260, (next?.dx ?? p.dx) + 30, 10),
        ),
      );
    }
    _poles = poles;
  }

  static void _paintShop(
    Canvas c,
    _ShopKind kind,
    double x,
    double w,
    bool twoStorey,
    int idx,
    Rng rng,
  ) {
    const gH = 118.0; // ground floor height
    final h = twoStorey ? gH + 62 : gH + 10;
    final wall = _walls[idx % _walls.length];
    final body = Rect.fromLTWH(x, -h, w, h);
    if (kind == _ShopKind.chai) {
      _paintChai(c, x, w, rng);
      return;
    }
    c.drawRect(
      body,
      vGrad(body, BeejuPalette.light(wall, 0.12), BeejuPalette.ink(wall, 0.12)),
    );
    c.drawRect(Rect.fromLTWH(x, -h, 4, h), solid(const Color(0x30FFFFFF)));
    c.drawRect(
      Rect.fromLTWH(x + w - 3, -h, 3, h),
      solid(const Color(0x22201828)),
    );
    // Upper floor: a window with grille, pots, a tank on the roof.
    if (twoStorey) {
      final win = Rect.fromLTWH(x + w * 0.22, -h + 12, w * 0.56, 36);
      c.drawRect(win.inflate(3), solid(BeejuPalette.light(wall, 0.4)));
      c.drawRect(win, solid(const Color(0xFF5B6A80)));
      for (var gx = win.left + 4; gx < win.right; gx += 7) {
        c.drawLine(
          Offset(gx, win.top),
          Offset(gx, win.bottom),
          stroke(const Color(0xFF3E7A6A), 1.4, cap: StrokeCap.butt),
        );
      }
      c.drawRect(
        Rect.fromLTRB(win.left - 6, win.top - 6, win.right + 6, win.top - 1),
        solid(BeejuPalette.light(wall, 0.3)),
      );
      ApartmentsLayer.waterTank(
        c,
        Offset(x + w * rng.range(0.25, 0.75), -h),
        26,
      );
      c.drawRect(
        Rect.fromLTRB(x - 2, -h - 4, x + w + 2, -h + 2),
        solid(BeejuPalette.light(wall, 0.35)),
      );
    } else {
      c.drawRect(
        Rect.fromLTRB(x - 2, -h - 4, x + w + 2, -h + 2),
        solid(BeejuPalette.light(wall, 0.35)),
      );
    }
    // Signboard with squiggle "lettering".
    final (aw, aw2) = _awnings[(idx * 2 + 1) % _awnings.length];
    final board = Rect.fromLTWH(x + 8, -gH, w - 16, 26);
    final boardC = kind == _ShopKind.chemist
        ? const Color(0xFF2F9A5E)
        : BeejuPalette.ink(aw, 0.05);
    clayRRect(
      c,
      RRect.fromRectAndRadius(board, const Radius.circular(4)),
      boardC,
      outline: 1.5,
      sheen: false,
    );
    if (kind == _ShopKind.chemist) {
      final cc = board.centerLeft.translate(16, 0);
      c.drawRect(
        Rect.fromCenter(center: cc, width: 14, height: 5),
        solid(const Color(0xFFFFFFFF)),
      );
      c.drawRect(
        Rect.fromCenter(center: cc, width: 5, height: 14),
        solid(const Color(0xFFFFFFFF)),
      );
      squiggleText(
        c,
        Rect.fromLTRB(
          board.left + 32,
          board.top + 7,
          board.right - 10,
          board.bottom - 7,
        ),
        const Color(0xFFFFFFFF),
        rng,
      );
    } else {
      c.drawCircle(board.centerLeft.translate(14, 0), 8, solid(aw2));
      squiggleText(
        c,
        Rect.fromLTRB(
          board.left + 28,
          board.top + 7,
          board.right - 10,
          board.bottom - 7,
        ),
        const Color(0xFFFFF5DA),
        rng,
      );
    }
    // Shop opening.
    final open = Rect.fromLTRB(x + 10, -86, x + w - 10, 0);
    if (kind == _ShopKind.closed) {
      _shutter(c, open, full: true);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: open.bottomCenter.translate(0, -10),
            width: 10,
            height: 9,
          ),
          const Radius.circular(2),
        ),
        solid(const Color(0xFFC9A23C)),
      );
      // Faded posters on the shutter.
      c.drawRect(
        Rect.fromLTWH(open.left + 14, open.top + 26, 26, 30),
        solid(const Color(0x66E94F64)),
      );
      c.drawRect(
        Rect.fromLTWH(open.right - 50, open.top + 34, 30, 22),
        solid(const Color(0x664FB3E8)),
      );
      _awning(c, x, w, aw, aw2, faded: true);
      return;
    }
    c.drawRect(
      open,
      vGrad(open, const Color(0xFF3B3140), const Color(0xFF5A4A50)),
    );
    // Shelves with goods.
    for (var sy = open.top + 22; sy < open.bottom - 34; sy += 16) {
      c.drawRect(
        Rect.fromLTRB(open.left + 4, sy + 10, open.right - 4, sy + 12),
        solid(const Color(0xFF8A6A50)),
      );
      for (
        var gx = open.left + 8;
        gx < open.right - 10;
        gx += rng.range(7, 11)
      ) {
        final col = _goodsColor(kind, rng);
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(gx, sy + rng.range(0, 3), 6, 9),
            const Radius.circular(1.5),
          ),
          solid(col),
        );
      }
    }
    _shutter(c, open, full: false);
    // Counter.
    final counter = Rect.fromLTRB(open.left + 6, -30, open.right - 6, 0);
    clayRRect(
      c,
      RRect.fromRectAndRadius(counter, const Radius.circular(3)),
      const Color(0xFFB98A5E),
      outline: 1.5,
      sheen: false,
    );
    switch (kind) {
      case _ShopKind.kirana:
        // Glass jars on the counter and grain sacks in front.
        for (var jx = counter.left + 10; jx < counter.right - 12; jx += 18) {
          final jar = RRect.fromRectAndRadius(
            Rect.fromLTWH(jx, counter.top - 16, 13, 16),
            const Radius.circular(4),
          );
          c.drawRRect(jar, solid(const Color(0x99D8EEF5)));
          c.drawRect(
            Rect.fromLTWH(jx + 2, counter.top - 10, 9, 9),
            solid(
              rng.pick(const [
                Color(0xFFFF8A3C),
                Color(0xFFFFD23F),
                Color(0xFFE94F64),
                Color(0xFF5DBB4A),
              ]),
            ),
          );
          c.drawRect(
            Rect.fromLTWH(jx + 1, counter.top - 19, 11, 4),
            solid(const Color(0xFFD9434E)),
          );
        }
        for (var k = 0; k < 3; k++) {
          _sack(c, Offset(x + 22 + k * 22.0, 0), rng);
        }
      case _ShopKind.fruit:
        for (var k = 0; k < 3; k++) {
          final crate = Rect.fromLTWH(
            counter.left + 6 + k * (counter.width - 12) / 3,
            counter.top - 10,
            (counter.width - 24) / 3,
            14,
          );
          c.drawRect(crate, solid(const Color(0xFFC79A62)));
          final fc = [
            const Color(0xFFFF9A2E),
            const Color(0xFFF7D13A),
            const Color(0xFFE5484D),
          ][k];
          for (var fx = crate.left + 5; fx < crate.right - 3; fx += 8) {
            c.drawCircle(Offset(fx, crate.top - 1), 4.4, solid(fc));
            c.drawCircle(
              Offset(fx - 1.4, crate.top - 2.4),
              1.4,
              solid(const Color(0x88FFFFFF)),
            );
          }
        }
        // Hanging banana bunches.
        for (final bx in [open.left + 18, open.right - 22]) {
          for (var b = 0; b < 4; b++) {
            c.drawArc(
              Rect.fromLTWH(bx - 6 + b * 3, -78 + b * 5, 12, 16),
              0.3,
              2.2,
              false,
              stroke(const Color(0xFFF2CC3A), 3.4),
            );
          }
        }
      case _ShopKind.flowers:
        // Marigold garlands: bead strands in orange and yellow.
        for (var gx = open.left + 8; gx < open.right - 6; gx += 9) {
          final len = rng.range(30, 52);
          for (var by = -82.0; by < -82 + len; by += 5) {
            c.drawCircle(
              Offset(gx, by),
              3.2,
              solid(
                (by ~/ 5).isEven
                    ? const Color(0xFFFF9F1C)
                    : const Color(0xFFFFCB2E),
              ),
            );
          }
        }
        for (var k = 0; k < 4; k++) {
          final bc = Offset(
            counter.left + 14 + k * (counter.width - 28) / 3,
            counter.top - 4,
          );
          c.drawOval(
            Rect.fromCenter(center: bc, width: 22, height: 10),
            solid(const Color(0xFFA07040)),
          );
          c.drawCircle(
            bc.translate(-4, -4),
            5,
            solid(k.isEven ? const Color(0xFFFF9F1C) : const Color(0xFFF2F2F2)),
          );
          c.drawCircle(
            bc.translate(4, -5),
            5,
            solid(k.isEven ? const Color(0xFFFFCB2E) : const Color(0xFFE94F64)),
          );
        }
      case _ShopKind.electric:
        for (var k = 0; k < 5; k++) {
          final bx = open.left + 16 + k * (open.width - 32) / 4;
          c.drawLine(
            Offset(bx, -86),
            Offset(bx, -64 + (k % 2) * 6),
            stroke(const Color(0xFF2A2A2A), 1),
          );
          c.drawCircle(
            Offset(bx, -60 + (k % 2) * 6),
            4.5,
            solid(const Color(0xFFFFF1B0)),
          );
        }
        for (var k = 0; k < 2; k++) {
          c.drawOval(
            Rect.fromLTWH(counter.left + 10 + k * 26, counter.top - 12, 20, 12),
            stroke(const Color(0xFFE5484D), 3),
          );
        }
        _exhaust.add(Offset(x + w - 14, -36));
        // Generator box beside the shop.
        clayRRect(
          c,
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x + w - 32, -28, 30, 28),
            const Radius.circular(3),
          ),
          const Color(0xFFD9B23C),
          outline: 1.5,
        );
        c.drawRect(
          Rect.fromLTWH(x + w - 14, -36, 4, 9),
          solid(const Color(0xFF4A4448)),
        );
      case _ShopKind.chemist:
        for (var k = 0; k < 4; k++) {
          c.drawRect(
            Rect.fromLTWH(counter.left + 10 + k * 16, counter.top - 12, 11, 12),
            solid(const Color(0xFFF7F7F2)),
          );
          c.drawRect(
            Rect.fromLTWH(counter.left + 10 + k * 16, counter.top - 8, 11, 3),
            solid(const Color(0xFF3AA35B)),
          );
        }
      case _ShopKind.tailor:
        // A sewing machine and bolts of cloth.
        final m = Offset(counter.left + 26, counter.top);
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(m.dx - 14, m.dy - 16, 28, 16),
            const Radius.circular(5),
          ),
          solid(const Color(0xFF2F2F3A)),
        );
        c.drawCircle(m.translate(10, -10), 4, solid(const Color(0xFFC9A23C)));
        for (var k = 0; k < 3; k++) {
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                counter.right - 60 + k * 18,
                counter.top - 22,
                14,
                22,
              ),
              const Radius.circular(3),
            ),
            solid(
              [
                const Color(0xFFE94F64),
                const Color(0xFF4FB3E8),
                const Color(0xFFFFC845),
              ][k],
            ),
          );
        }
      default:
        break;
    }
    _awning(c, x, w, aw, aw2);
    // Hanging sachet strips (kirana signature).
    if (kind == _ShopKind.kirana) {
      for (final sx in [
        open.left + 6,
        open.left + 16,
        open.right - 16,
        open.right - 6,
      ]) {
        for (var k = 0; k < 6; k++) {
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(sx - 4, -70 + k * 8.5, 8, 7.5),
              const Radius.circular(1.5),
            ),
            solid(
              rng.pick(const [
                Color(0xFFE94F64),
                Color(0xFFFFC845),
                Color(0xFF4FB3E8),
                Color(0xFF5DBB4A),
                Color(0xFFFF8A3C),
              ]),
            ),
          );
        }
      }
    }
    // Marigold toran across the shop top.
    if (idx % 3 == 0) {
      for (var tx = x + 12; tx < x + w - 10; tx += 5) {
        final ty = -88 + math.sin((tx - x) / (w - 20) * math.pi) * 6;
        c.drawCircle(
          Offset(tx, ty),
          2.8,
          solid(
            (tx ~/ 5).isEven
                ? const Color(0xFFFF9F1C)
                : const Color(0xFFFFCB2E),
          ),
        );
      }
    }
    // Plinth step.
    c.drawRect(Rect.fromLTRB(x, -5, x + w, 4), solid(const Color(0xFFA8A29C)));
    c.drawRect(Rect.fromLTRB(x, -5, x + w, -3), solid(const Color(0xFFC9C3BC)));
  }

  static Color _goodsColor(_ShopKind kind, Rng rng) => switch (kind) {
    _ShopKind.chemist => rng.pick(const [
      Color(0xFFF7F7F2),
      Color(0xFFBFE3F0),
      Color(0xFFDCEFD6),
    ]),
    _ShopKind.tailor => rng.pick(const [
      Color(0xFFE94F64),
      Color(0xFF8E6CD8),
      Color(0xFFFFC845),
      Color(0xFF4FB3E8),
    ]),
    _ => rng.pick(const [
      Color(0xFFE94F64),
      Color(0xFFFFC845),
      Color(0xFF4FB3E8),
      Color(0xFF5DBB4A),
      Color(0xFFFF8A3C),
      Color(0xFFF7F2E8),
    ]),
  };

  static void _shutter(Canvas c, Rect open, {required bool full}) {
    final r = full
        ? open
        : Rect.fromLTRB(open.left, open.top, open.right, open.top + 12);
    c.drawRect(r, vGrad(r, const Color(0xFFB6B4B4), const Color(0xFF8F8C8E)));
    final line = stroke(const Color(0x55404048), 1, cap: StrokeCap.butt);
    for (var y = r.top + 3; y < r.bottom; y += 4) {
      c.drawLine(Offset(r.left, y), Offset(r.right, y), line);
    }
  }

  static void _awning(
    Canvas c,
    double x,
    double w,
    Color a,
    Color b, {
    bool faded = false,
  }) {
    const top = -92.0;
    const bottom = -70.0;
    final path = Path()
      ..moveTo(x + 4, top)
      ..lineTo(x + w - 4, top)
      ..lineTo(x + w + 8, bottom);
    // Scalloped hem.
    const sc = 14.0;
    final n = ((w + 12) / sc).floor();
    final step = (w + 16) / n;
    for (var k = 0; k < n; k++) {
      final ex = x + w + 8 - (k + 1) * step;
      path.quadraticBezierTo(ex + step / 2, bottom + 9, ex, bottom);
    }
    path.close();
    final ca = faded ? Color.lerp(a, const Color(0xFF9A9A9A), 0.5)! : a;
    c.drawPath(path.shift(const Offset(2, 5)), solid(const Color(0x33201828)));
    c.drawPath(path, solid(b));
    c.save();
    c.clipPath(path);
    final stripe = solid(ca);
    for (var sx = x - 8.0; sx < x + w + 12; sx += 22) {
      final sp = Path()
        ..moveTo(sx, top)
        ..lineTo(sx + 11, top)
        ..lineTo(sx + 11 + (sx - x - w / 2) * 0.12, bottom + 10)
        ..lineTo(sx + (sx - x - w / 2) * 0.12, bottom + 10)
        ..close();
      c.drawPath(sp, stripe);
    }
    c.drawRect(
      Rect.fromLTRB(x, top, x + w, top + 5),
      solid(const Color(0x30FFFFFF)),
    );
    c.restore();
    c.drawPath(path, stroke(BeejuPalette.ink(ca, 0.3), 1.5));
  }

  static void _sack(Canvas c, Offset base, Rng rng) {
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(base.dx - 10, base.dy - 24, 20, 24),
      const Radius.circular(7),
    );
    clayRRect(c, body, const Color(0xFFE2CFA6), outline: 1.2);
    c.drawOval(
      Rect.fromLTWH(base.dx - 8, base.dy - 28, 16, 8),
      solid(const Color(0xFFD7C08F)),
    );
    c.drawOval(
      Rect.fromLTWH(base.dx - 6, base.dy - 27, 12, 5),
      solid(
        rng.pick(const [
          Color(0xFFF2E6C8),
          Color(0xFFE9C46A),
          Color(0xFF9C6B3A),
        ]),
      ),
    );
  }

  static void _paintChai(Canvas c, double x, double w, Rng rng) {
    // A tapri: wooden kiosk with a tin roof, kettle on a stove, a bench.
    final hut = Rect.fromLTWH(x + 8, -104, w - 16, 104);
    c.drawRect(
      hut,
      vGrad(hut, const Color(0xFFB97442), const Color(0xFF8A5530)),
    );
    for (var px = hut.left + 10; px < hut.right; px += 12) {
      c.drawLine(
        Offset(px, hut.top),
        Offset(px, hut.bottom),
        stroke(const Color(0x33402010), 1.4),
      );
    }
    final open = Rect.fromLTRB(hut.left + 8, -84, hut.right - 8, -30);
    c.drawRect(open, solid(const Color(0xFF3B2E2A)));
    // Glasses on a shelf.
    for (var gx = open.left + 6; gx < open.right - 6; gx += 9) {
      c.drawRect(
        Rect.fromLTWH(gx, open.top + 10, 6, 9),
        solid(const Color(0xAAE8F2F5)),
      );
      c.drawRect(
        Rect.fromLTWH(gx + 1, open.top + 14, 4, 5),
        solid(const Color(0xFFC98B4A)),
      );
    }
    // Counter with stove + kettle.
    final counter = Rect.fromLTRB(hut.left - 4, -34, hut.right + 4, -20);
    clayRRect(
      c,
      RRect.fromRectAndRadius(counter, const Radius.circular(3)),
      const Color(0xFFCF9A62),
      outline: 1.5,
      sheen: false,
    );
    final k = Offset(hut.center.dx + 10, counter.top);
    c.drawRect(
      Rect.fromLTWH(k.dx - 12, k.dy - 6, 24, 6),
      solid(const Color(0xFF3A3A3E)),
    );
    c.drawCircle(k.translate(-5, -7), 2.2, solid(const Color(0xFF59A8FF)));
    final kettle = RRect.fromRectAndRadius(
      Rect.fromLTWH(k.dx - 11, k.dy - 26, 22, 20),
      const Radius.circular(8),
    );
    clayRRect(c, kettle, const Color(0xFFC4C7CC), outline: 1.4);
    c.drawLine(
      k.translate(10, -20),
      k.translate(18, -26),
      stroke(const Color(0xFFA9ACB2), 3),
    );
    c.drawArc(
      Rect.fromLTWH(k.dx - 8, k.dy - 34, 16, 14),
      math.pi,
      math.pi,
      false,
      stroke(const Color(0xFF6E6A66), 2),
    );
    _steam.add(k.translate(18, -28));
    // Cup tray.
    for (var cx = counter.left + 8; cx < counter.left + 34; cx += 8) {
      c.drawRect(
        Rect.fromLTWH(cx, counter.top - 8, 5, 8),
        solid(const Color(0xFFF2F2F2)),
      );
    }
    // Tin roof (slanted, corrugated).
    final roof = Path()
      ..moveTo(x - 2, -100)
      ..lineTo(x + 10, -122)
      ..lineTo(x + w - 10, -122)
      ..lineTo(x + w + 2, -100)
      ..close();
    clayPath(c, roof, const Color(0xFF8FA0AE), outline: 1.5);
    for (var rx = x + 4; rx < x + w; rx += 6) {
      c.drawLine(
        Offset(rx + 6 * ((rx - x) / w - 0.5), -121),
        Offset(rx, -101),
        stroke(const Color(0x33303840), 1.2),
      );
    }
    // Small sign.
    final sign = Rect.fromLTWH(x + w * 0.2, -142, w * 0.6, 20);
    clayRRect(
      c,
      RRect.fromRectAndRadius(sign, const Radius.circular(4)),
      const Color(0xFFFF8A3C),
      outline: 1.2,
      sheen: false,
    );
    squiggleText(c, sign.deflate(6), const Color(0xFFFFF5DA), rng, words: 1);
    // Bench.
    final bench = Rect.fromLTWH(x - 6, -14, 46, 7);
    c.drawRect(bench, solid(const Color(0xFF8A5A3A)));
    c.drawRect(
      Rect.fromLTWH(bench.left + 4, bench.bottom, 4, 7),
      solid(const Color(0xFF6A4026)),
    );
    c.drawRect(
      Rect.fromLTWH(bench.right - 8, bench.bottom, 4, 7),
      solid(const Color(0xFF6A4026)),
    );
    c.drawRect(Rect.fromLTRB(x, -5, x + w, 4), solid(const Color(0xFFA8A29C)));
  }

  static void _paintPole(Canvas c, Offset top, Offset? next, Rng rng) {
    // Concrete pole with crossbars, a few insulators and a junction box.
    final pole = Rect.fromLTRB(top.dx - 5, top.dy, top.dx + 5, 6);
    c.drawRect(
      pole,
      Paint()
        ..shader = Gradient.linear(pole.topLeft, pole.topRight, [
          const Color(0xFFBDB6AE),
          const Color(0xFF8E877F),
        ]),
    );
    for (final dy in [8.0, 26.0]) {
      c.drawRect(
        Rect.fromLTWH(top.dx - 26, top.dy + dy, 52, 5),
        solid(const Color(0xFF7D7A78)),
      );
      for (final ix in [-22.0, 0.0, 20.0]) {
        c.drawCircle(
          Offset(top.dx + ix, top.dy + dy - 2),
          2.6,
          solid(const Color(0xFFE8E1D6)),
        );
      }
    }
    if (rng.chance(0.5)) {
      clayRRect(
        c,
        RRect.fromRectAndRadius(
          Rect.fromLTWH(top.dx - 11, top.dy + 90, 22, 28),
          const Radius.circular(3),
        ),
        const Color(0xFF9AA59C),
        outline: 1.2,
        sheen: false,
      );
    }
    // A coil of spare cable (very Mumbai).
    c.drawOval(
      Rect.fromLTWH(top.dx - 12, top.dy + 48, 24, 14),
      stroke(const Color(0xFF2E2E34), 2),
    );
    c.drawOval(
      Rect.fromLTWH(top.dx - 10, top.dy + 50, 20, 11),
      stroke(const Color(0xFF2E2E34), 1.6),
    );
    if (next == null) return;
    final wire = stroke(const Color(0xCC2E2E34), 1.3);
    for (var k = 0; k < 5; k++) {
      final y0 = top.dy + (k < 3 ? 6.0 : 24.0);
      final ax = top.dx + [-22.0, 0.0, 20.0, -22.0, 20.0][k];
      final bx = next.dx + [-22.0, 0.0, 20.0, -22.0, 20.0][k];
      final sag = 26.0 + k * 7 + rng.range(-4, 6);
      c.drawPath(
        Path()
          ..moveTo(ax, y0)
          ..quadraticBezierTo((ax + bx) / 2, y0 + sag * 2, bx, y0),
        wire,
      );
    }
  }

  // ------------------------------------------------------------- painting
  static void paintShops(Canvas c, Rect view) {
    if (_shops == null) _build();
    drawChunks(c, _shops!, view);
  }

  static final Paint _smoke = Paint();
  static final Paint _steamP = Paint();
  static final Paint _flag = Paint();

  static void paintPolesAndLife(Canvas c, Rect view, double r, double t) {
    if (_shops == null) _build();
    drawChunks(c, _poles!, view);
    // Chai steam: soft rising curls.
    for (var s = 0; s < _steam.length; s++) {
      final o = _steam[s];
      if (o.dx < view.left - 60 || o.dx > view.right + 60) continue;
      for (var i = 0; i < 4; i++) {
        final ph = (t * 0.5 + i / 4 + s * 0.3) % 1.0;
        final pos =
            o + Offset(math.sin(t * 2 + i * 1.6) * 4 + ph * 6, -ph * 40);
        _steamP.color = withA(const Color(0xFFFFFFFF), (1 - ph) * 0.5);
        c.drawCircle(pos, 3 + ph * 6, _steamP);
      }
    }
    // Diesel generator exhaust (pollution only).
    final p = 1 - r;
    if (p > 0.03) {
      for (var s = 0; s < _exhaust.length; s++) {
        final o = _exhaust[s];
        if (o.dx < view.left - 200 || o.dx > view.right + 100) continue;
        SkyLayer.paintSmokePlume(c, o, t + s, p * 0.8, _smoke, scale: 0.6);
      }
    }
    // Festive bunting strung between poles when the city recovers.
    final b = smoothstep(0.55, 0.9, r);
    if (b > 0) {
      for (var k = 0; k + 1 < _poleTops.length; k++) {
        final a = _poleTops[k];
        final z = _poleTops[k + 1];
        if (z.dx < view.left - 20 || a.dx > view.right + 20) continue;
        final n = ((z.dx - a.dx) / 22).floor();
        final shown = (n * b).ceil();
        for (var i = 1; i < shown; i++) {
          final f = i / n;
          final x = lerpD(a.dx, z.dx, f);
          final y = a.dy + 40 + math.sin(f * math.pi) * 34;
          final sway = math.sin(t * 2.2 + i * 0.9) * 2;
          _flag.color = _flagColors[(i + k) % _flagColors.length];
          c.drawPath(
            Path()
              ..moveTo(x - 7, y)
              ..lineTo(x + 7, y)
              ..lineTo(x + sway, y + 16)
              ..close(),
            _flag,
          );
        }
        c.drawPath(
          Path()
            ..moveTo(a.dx, a.dy + 40)
            ..quadraticBezierTo(
              (a.dx + z.dx) / 2,
              a.dy + 40 + 68,
              z.dx,
              a.dy + 40,
            ),
          stroke(withA(const Color(0xFFFFF5DA), 0.8 * b), 1),
        );
      }
    }
  }

  static const List<Color> _flagColors = [
    Color(0xFFFF9F1C),
    Color(0xFFF7F2E8),
    Color(0xFF3AA35B),
    Color(0xFFFFCB2E),
    Color(0xFFE94F64),
    Color(0xFF4FB3E8),
  ];
}
