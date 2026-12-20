import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'city_util.dart';

/// The ground plane: road, footpaths and the park (cracked dry soil that is
/// overgrown by lush grass patch by patch as restoration rises).
///
/// Everything static lives in cached Pictures (bases, tiled details, paths,
/// road). Per frame we only build one clip Path from the visible grass
/// blobs (radii grow continuously with restoration), draw a damp-soil halo,
/// replay the lush tiles inside the clip and add drifting cloud shadows.
class GroundLayer {
  GroundLayer._();

  static const double gx0 = -500;
  static const double gx1 = 2900;
  static const double parkTop = 186;
  static const double gy1 = 1520;
  static const double tileW = 425;
  static const double tileH = 334;

  static Picture? _dryBase;
  static Picture? _lushBase;
  static List<CachedChunk>? _dryTiles;
  static List<CachedChunk>? _lushTiles;
  static List<CachedChunk>? _road;
  static Picture? _paths;
  static List<_Blob>? _blobs;

  // ------------------------------------------------------------- colours
  static const Color _dry0 = Color(0xFFC6A47C);
  static const Color _dry1 = Color(0xFFAF8C66);
  static const Color _lush0 = Color(0xFF86CC55);
  static const Color _lush1 = Color(0xFF63AE45);

  // -------------------------------------------------------------- builders
  static const Rect _park = Rect.fromLTRB(gx0, parkTop, gx1, gy1);

  static Picture _buildBase({required bool lush}) => recordPicture((c) {
    final rng = Rng(lush ? 11 : 12);
    c.drawRect(
      _park,
      vGrad(_park, lush ? _lush0 : _dry0, lush ? _lush1 : _dry1),
    );
    // Large soft mottling (radial gradients, no blur).
    for (var i = 0; i < 110; i++) {
      final ctr = Offset(rng.range(gx0, gx1), rng.range(parkTop, gy1));
      final rad = rng.range(60, 170);
      final Color col;
      if (lush) {
        col = rng.chance(0.5)
            ? const Color(0xFF4E9A3C)
            : const Color(0xFFA6DE6A);
      } else {
        col = rng.chance(0.55)
            ? const Color(0xFFDCC4A0)
            : const Color(0xFF9A7656);
      }
      c.drawOval(
        Rect.fromCenter(center: ctr, width: rad * 2, height: rad * 1.3),
        Paint()
          ..shader = Gradient.radial(ctr, rad, [
            withA(col, 0.35),
            withA(col, 0),
          ]),
      );
    }
  });

  static List<CachedChunk> _buildTiles({required bool lush}) {
    final out = <CachedChunk>[];
    var seed = lush ? 500 : 900;
    for (var ty = parkTop; ty < gy1; ty += tileH) {
      for (var tx = gx0; tx < gx1; tx += tileW) {
        final tile = Rect.fromLTWH(tx, ty, tileW, tileH);
        final rng = Rng(seed++);
        final pic = recordPicture(
          (c) => lush ? _lushDetail(c, tile, rng) : _dryDetail(c, tile, rng),
        );
        out.add(CachedChunk(pic, tile.inflate(40)));
      }
    }
    return out;
  }

  static void _dryDetail(Canvas c, Rect tile, Rng rng) {
    // Bleached dry patches.
    final bleach = Path();
    for (var i = 0; i < 3; i++) {
      final ctr = Offset(
        rng.range(tile.left, tile.right),
        rng.range(tile.top, tile.bottom),
      );
      final n = 3 + rng.nextInt(4);
      for (var k = 0; k < n; k++) {
        final o = ctr + Offset(rng.range(-50, 50), rng.range(-22, 22));
        bleach.addOval(
          Rect.fromCenter(
            center: o,
            width: rng.range(24, 80),
            height: rng.range(14, 34),
          ),
        );
      }
    }
    c.drawPath(bleach, solid(const Color(0x2CF2E2C2)));
    // Litter / oil stains.
    final stains = Path();
    for (var i = 0; i < 3; i++) {
      final ctr = Offset(
        rng.range(tile.left, tile.right),
        rng.range(tile.top, tile.bottom),
      );
      final w = rng.range(20, 50);
      stains.addOval(
        Rect.fromCenter(center: ctr, width: w, height: w * rng.range(0.4, 0.6)),
      );
      stains.addOval(
        Rect.fromCenter(
          center: ctr.translate(w * 0.4, 4),
          width: w * 0.5,
          height: w * 0.3,
        ),
      );
    }
    c.drawPath(stains, solid(const Color(0x2E4A3848)));
    // Crack networks: dark line with a light lower lip (clay feel).
    final cracks = Path();
    for (var i = 0; i < 4; i++) {
      var p = Offset(
        rng.range(tile.left + 20, tile.right - 20),
        rng.range(tile.top + 20, tile.bottom - 20),
      );
      var ang = rng.range(0, math.pi * 2);
      cracks.moveTo(p.dx, p.dy);
      final segs = 5 + rng.nextInt(6);
      for (var s = 0; s < segs; s++) {
        ang += rng.range(-0.9, 0.9);
        final len = rng.range(10, 26);
        p = p + Offset(math.cos(ang) * len, math.sin(ang) * len * 0.7);
        cracks.lineTo(p.dx, p.dy);
        if (rng.chance(0.35)) {
          final ba = ang + (rng.chance(0.5) ? 1 : -1) * rng.range(0.7, 1.3);
          final bl = rng.range(8, 20);
          cracks.lineTo(
            p.dx + math.cos(ba) * bl,
            p.dy + math.sin(ba) * bl * 0.7,
          );
          cracks.moveTo(p.dx, p.dy);
        }
      }
    }
    c.drawPath(
      cracks.shift(const Offset(0, 1.6)),
      stroke(const Color(0x55F3E2C4), 2.2),
    );
    c.drawPath(cracks, stroke(const Color(0xAA6E4E36), 2));
    // Dead grass stubble.
    final stub = Path();
    for (var i = 0; i < 16; i++) {
      final ctr = Offset(
        rng.range(tile.left, tile.right),
        rng.range(tile.top, tile.bottom),
      );
      for (var k = 0; k < 4; k++) {
        final bx = ctr.dx + rng.range(-6, 6);
        stub
          ..moveTo(bx, ctr.dy)
          ..lineTo(bx + rng.range(-5, 5), ctr.dy - rng.range(5, 10));
      }
    }
    c.drawPath(stub, stroke(const Color(0xFF9A8455), 1.6));
    // Pebbles and grit.
    final pts = <Offset>[
      for (var i = 0; i < 40; i++)
        Offset(
          rng.range(tile.left, tile.right),
          rng.range(tile.top, tile.bottom),
        ),
    ];
    c.drawPoints(PointMode.points, pts, stroke(const Color(0x99887A6E), 4));
    c.drawPoints(PointMode.points, [
      for (final p in pts) p.translate(-0.8, -0.9),
    ], stroke(const Color(0x66E8DCCB), 1.6));
    // Wrapper scraps pressed into the dirt (stains of litter, not pickups).
    for (var i = 0; i < 2; i++) {
      final ctr = Offset(
        rng.range(tile.left, tile.right),
        rng.range(tile.top, tile.bottom),
      );
      c.save();
      c.translate(ctr.dx, ctr.dy);
      c.rotate(rng.range(-1, 1));
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-7, -3, 14, 6),
          const Radius.circular(1.5),
        ),
        solid(
          withA(
            rng.pick(const [
              Color(0xFFB0707A),
              Color(0xFF7A8AA8),
              Color(0xFFC9B97A),
            ]),
            0.55,
          ),
        ),
      );
      c.restore();
    }
  }

  static void _lushDetail(Canvas c, Rect tile, Rng rng) {
    // Grass tufts batched into two paths: dark blades and light tips.
    final dark = Path();
    final light = Path();
    for (var i = 0; i < 150; i++) {
      final x = rng.range(tile.left, tile.right);
      final y = rng.range(tile.top, tile.bottom);
      final s = rng.range(0.7, 1.25);
      for (var k = -1; k <= 1; k++) {
        final bx = x + k * 3 * s;
        final tipX = bx + k * 3.5 * s + rng.range(-1, 1);
        final tipY = y - (k == 0 ? 11 : 8) * s;
        dark
          ..moveTo(bx - 1.8 * s, y)
          ..quadraticBezierTo(bx, y - 4 * s, tipX, tipY)
          ..quadraticBezierTo(bx + 0.6 * s, y - 4 * s, bx + 1.8 * s, y)
          ..close();
        if (k == 0) {
          light
            ..moveTo(bx - 0.9 * s, y - 4 * s)
            ..quadraticBezierTo(bx, y - 7 * s, tipX, tipY)
            ..quadraticBezierTo(
              bx + 0.3 * s,
              y - 6 * s,
              bx + 0.9 * s,
              y - 4 * s,
            )
            ..close();
        }
      }
    }
    c.drawPath(dark, solid(const Color(0xFF3F8C3A)));
    c.drawPath(light, solid(const Color(0xFFB8EA70)));
    // Clover clusters (three round leaves) via point batches.
    final clover = <Offset>[];
    for (var i = 0; i < 12; i++) {
      final ctr = Offset(
        rng.range(tile.left, tile.right),
        rng.range(tile.top, tile.bottom),
      );
      for (var k = 0; k < 5; k++) {
        final cc = ctr + Offset(rng.range(-14, 14), rng.range(-8, 8));
        clover
          ..add(cc.translate(-2.6, 0))
          ..add(cc.translate(2.6, 0))
          ..add(cc.translate(0, -3));
      }
    }
    c.drawPoints(
      PointMode.points,
      clover,
      stroke(const Color(0xFF4FA347), 4.6),
    );
    c.drawPoints(PointMode.points, [
      for (final p in clover) p.translate(-0.6, -0.8),
    ], stroke(const Color(0xFF8FD468), 2));
    // Tiny wildflowers.
    final white = <Offset>[];
    final yellow = <Offset>[];
    final pink = <Offset>[];
    for (var i = 0; i < 26; i++) {
      final p = Offset(
        rng.range(tile.left, tile.right),
        rng.range(tile.top, tile.bottom),
      );
      final r = rng.next();
      (r < 0.45 ? white : (r < 0.8 ? yellow : pink)).add(p);
    }
    c.drawPoints(PointMode.points, white, stroke(const Color(0xFFFFFDF2), 4.4));
    c.drawPoints(
      PointMode.points,
      yellow,
      stroke(const Color(0xFFFFD447), 4.4),
    );
    c.drawPoints(PointMode.points, pink, stroke(const Color(0xFFFF8FB1), 4.4));
    c.drawPoints(PointMode.points, [
      ...white,
      ...pink,
    ], stroke(const Color(0xFFFFC845), 1.6));
  }

  // Packed-earth paths and the plaza around the collection station.
  static const List<List<Offset>> pathLines = [
    [
      Offset(1050, 180),
      Offset(1030, 300),
      Offset(960, 470),
      Offset(890, 640),
      Offset(872, 780),
    ],
    [
      Offset(960, 460),
      Offset(1200, 470),
      Offset(1450, 468),
      Offset(1690, 440),
      Offset(1960, 420),
      Offset(2250, 468),
      Offset(2460, 520),
    ],
    [
      Offset(1300, 470),
      Offset(1360, 640),
      Offset(1430, 820),
      Offset(1540, 980),
      Offset(1780, 1110),
      Offset(2060, 1130),
      Offset(2340, 1080),
    ],
    [
      Offset(872, 800),
      Offset(850, 980),
      Offset(880, 1130),
      Offset(720, 1300),
      Offset(440, 1330),
      Offset(160, 1290),
    ],
  ];

  static Path smoothPath(List<Offset> pts) {
    final p = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1];
      final b = pts[i];
      if (i == pts.length - 1) {
        p.quadraticBezierTo(a.dx, a.dy, b.dx, b.dy);
      } else {
        final m = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
        p.quadraticBezierTo(a.dx, a.dy, m.dx, m.dy);
      }
    }
    return p;
  }

  static Picture _buildPaths() => recordPicture((c) {
    final rng = Rng(42);
    final all = Path();
    for (final l in pathLines) {
      all.addPath(smoothPath(l), Offset.zero);
    }
    c.drawPath(all, stroke(const Color(0x668A6440), 62));
    c.drawPath(all, stroke(const Color(0xFFC9A274), 50));
    c.drawPath(all, stroke(const Color(0x40FFF1D2), 22));
    // Scattered stones and grit on the packed earth.
    final stones = Path();
    final stoneShade = Path();
    for (final l in pathLines) {
      for (final metric in smoothPath(l).computeMetrics()) {
        for (
          var d = rng.range(0, 40);
          d < metric.length;
          d += rng.range(30, 90)
        ) {
          final tan = metric.getTangentForOffset(d);
          if (tan == null) continue;
          final n = Offset(-tan.vector.dy, tan.vector.dx);
          final p = tan.position + n * rng.range(-21, 21);
          final w = rng.range(4, 9);
          stoneShade.addOval(
            Rect.fromCenter(
              center: p.translate(0.8, 1.6),
              width: w,
              height: w * 0.7,
            ),
          );
          stones.addOval(Rect.fromCenter(center: p, width: w, height: w * 0.7));
        }
      }
    }
    c.drawPath(stoneShade, solid(const Color(0x55705038)));
    c.drawPath(stones, solid(const Color(0xFFE6D6BA)));
    // Station plaza: rounded stone-paved pad.
    final plaza = RRect.fromRectAndRadius(
      const Rect.fromLTRB(990, 232, 1580, 410),
      const Radius.circular(60),
    );
    c.drawRRect(
      plaza.shift(const Offset(0, 6)),
      solid(const Color(0x33402818)),
    );
    c.drawRRect(
      plaza,
      vGrad(plaza.outerRect, const Color(0xFFD9CDBB), const Color(0xFFC4B49E)),
    );
    c.save();
    c.clipRRect(plaza);
    final joint = stroke(const Color(0x40705A44), 1.6);
    for (var y = 240.0; y < 410; y += 22) {
      c.drawLine(Offset(990, y), Offset(1580, y), joint);
      final off = ((y / 22).floor().isEven) ? 0.0 : 18.0;
      for (var x = 990.0 + off; x < 1580; x += 36) {
        c.drawLine(Offset(x, y), Offset(x, y + 22), joint);
      }
    }
    c.restore();
    c.drawRRect(plaza, stroke(const Color(0xFFA8977F), 4));
    c.drawRRect(plaza.deflate(3), stroke(const Color(0x55FFFFFF), 1.6));
  });

  static List<CachedChunk> _buildRoad() {
    final out = <CachedChunk>[];
    const w = 850.0;
    var seed = 70;
    for (var x0 = gx0; x0 < gx1; x0 += w) {
      final rng = Rng(seed++);
      final r = Rect.fromLTRB(x0, 0, x0 + w, parkTop + 12);
      out.add(
        CachedChunk(recordPicture((c) => _roadChunk(c, x0, x0 + w, rng)), r),
      );
    }
    return out;
  }

  static void _roadChunk(Canvas c, double a, double b, Rng rng) {
    // Far pavement (in front of the shops).
    c.drawRect(Rect.fromLTRB(a, -6, b, 18), solid(const Color(0xFFBDB3A8)));
    final pj = stroke(const Color(0x40706050), 1.2);
    for (var x = (a / 14).floor() * 14.0; x < b; x += 14) {
      c.drawLine(Offset(x, -6), Offset(x, 16), pj);
    }
    // Far kerb: top + painted front face (visible to the camera).
    c.drawRect(Rect.fromLTRB(a, 12, b, 17), solid(const Color(0xFFDAD3C9)));
    _kerbStripes(c, Rect.fromLTRB(a, 17, b, 26), a);
    // Asphalt.
    final road = Rect.fromLTRB(a, 26, b, 136);
    c.drawRect(
      road,
      vGrad(road, const Color(0xFF5D5A63), const Color(0xFF4D4A53)),
    );
    final grit = <Offset>[
      for (var i = 0; i < 260; i++) Offset(rng.range(a, b), rng.range(28, 134)),
    ];
    c.drawPoints(PointMode.points, grit, stroke(const Color(0x22FFFFFF), 1.6));
    c.drawPoints(PointMode.points, [
      for (final g in grit.take(120)) g.translate(3, 2),
    ], stroke(const Color(0x22000000), 1.8));
    // Shadow under far kerb.
    c.drawRect(Rect.fromLTRB(a, 26, b, 31), solid(const Color(0x30000000)));
    // Edge lines + dashed centre line.
    final edge = stroke(const Color(0xCCEFE4C8), 2.4, cap: StrokeCap.butt);
    c.drawLine(Offset(a, 36), Offset(b, 36), edge);
    c.drawLine(Offset(a, 126), Offset(b, 126), edge);
    final dash = solid(const Color(0xE6F4EEDC));
    for (var x = (a / 90).floor() * 90.0; x < b; x += 90) {
      if (x > 960 && x < 1150) continue;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 79, 46, 5),
          const Radius.circular(2),
        ),
        dash,
      );
    }
    // Zebra crossing at the park gate.
    if (a <= 1000 && b >= 1110) {
      for (var y = 40.0; y < 124; y += 14) {
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(992, y, 116, 8),
            const Radius.circular(2),
          ),
          solid(const Color(0xF2F4F0E6)),
        );
      }
    }
    // Patches, oil stains, a manhole, potholes.
    for (var i = 0; i < 3; i++) {
      final ctr = Offset(rng.range(a, b), rng.range(45, 120));
      if (ctr.dx > 970 && ctr.dx < 1130) continue;
      c.drawOval(
        Rect.fromCenter(
          center: ctr,
          width: rng.range(30, 70),
          height: rng.range(10, 20),
        ),
        solid(const Color(0x33201A28)),
      );
    }
    final mh = Offset(rng.range(a + 60, b - 60), 104);
    if (mh.dx < 960 || mh.dx > 1150) {
      c.drawOval(
        Rect.fromCenter(center: mh, width: 34, height: 15),
        solid(const Color(0xFF3F3C44)),
      );
      c.drawOval(
        Rect.fromCenter(center: mh, width: 28, height: 11),
        stroke(const Color(0x40FFFFFF), 1.2),
      );
    }
    final ph = Offset(rng.range(a + 40, b - 40), rng.range(50, 70));
    if (ph.dx < 960 || ph.dx > 1150) {
      c.drawOval(
        Rect.fromCenter(center: ph, width: 40, height: 14),
        solid(const Color(0xFF3A353C)),
      );
      c.drawOval(
        Rect.fromCenter(center: ph.translate(0, 1.5), width: 30, height: 8),
        solid(const Color(0xFF6E7C8C)),
      );
      c.drawOval(
        Rect.fromCenter(center: ph.translate(-5, 0), width: 10, height: 3),
        solid(const Color(0x66FFFFFF)),
      );
    }
    // Near kerb: painted top face, then footpath pavers.
    c.drawRect(Rect.fromLTRB(a, 132, b, 136), solid(const Color(0x40000000)));
    _kerbStripes(c, Rect.fromLTRB(a, 134, b, 143), a);
    c.drawRect(Rect.fromLTRB(a, 134, b, 136), solid(const Color(0x40FFFFFF)));
    final fp = Rect.fromLTRB(a, 143, b, parkTop);
    c.drawRect(fp, solid(const Color(0xFFB9AFA6)));
    // Interlocking "I"-shaped pavers in two tones.
    const ph2 = 11.0;
    for (var row = 0; row < 4; row++) {
      final y = 144 + row * ph2;
      final off = row.isEven ? 0.0 : 12.0;
      for (var x = (a / 24).floor() * 24.0 - 24 + off; x < b; x += 24) {
        final tone = ((x / 24).floor() + row) % 5 == 0;
        final r = RRect.fromRectAndRadius(
          Rect.fromLTWH(x + 1, y + 1, 22, ph2 - 2),
          const Radius.circular(2.5),
        );
        c.drawRRect(
          r,
          solid(tone ? const Color(0xFFB27666) : const Color(0xFFC9C0B6)),
        );
        c.drawRect(
          Rect.fromLTWH(x + 3, y + 1.5, 18, 1.6),
          solid(const Color(0x44FFFFFF)),
        );
      }
    }
    // Park edge: low stone kerb with a shadow onto the park.
    c.drawRect(
      Rect.fromLTRB(a, parkTop - 3, b, parkTop + 4),
      solid(const Color(0xFFD8D0C4)),
    );
    c.drawRect(
      Rect.fromLTRB(a, parkTop + 4, b, parkTop + 10),
      solid(const Color(0x33302010)),
    );
  }

  static void _kerbStripes(Canvas c, Rect r, double a) {
    c.drawRect(r, solid(const Color(0xFFF2C230)));
    final black = solid(const Color(0xFF2D2B30));
    for (var x = (a / 36).floor() * 36.0; x < r.right; x += 36) {
      c.drawRect(Rect.fromLTRB(x, r.top, x + 18, r.bottom), black);
    }
    c.drawRect(
      Rect.fromLTRB(r.left, r.top, r.right, r.top + 1.5),
      solid(const Color(0x55FFFFFF)),
    );
  }

  // ---------------------------------------------------------------- blobs
  static const List<Offset> _lifeSources = [
    Offset(860, 820),
    Offset(560, 560),
    Offset(1060, 700),
    Offset(960, 1220),
    Offset(2210, 1220),
    Offset(1200, 360),
    Offset(440, 1030),
  ];

  static List<_Blob> _buildBlobs() {
    final rng = Rng(808);
    const s = 150.0;
    const rowH = s * 0.866;
    final out = <_Blob>[];
    var row = 0;
    for (var y = parkTop + 20; y < gy1 + rowH; y += rowH, row++) {
      for (var x = gx0 + (row.isOdd ? s / 2 : 0); x < gx1 + s; x += s) {
        final ctr = Offset(x + rng.range(-25, 25), y + rng.range(-20, 20));
        var d = double.infinity;
        for (final src in _lifeSources) {
          d = math.min(d, (src - ctr).distance);
        }
        final th = (0.04 + 0.55 * clamp01(d / 1100) + rng.range(0, 0.18)).clamp(
          0.03,
          0.74,
        );
        final shape = Float32List(28);
        for (var k = 0; k < 14; k++) {
          final a = k / 14 * math.pi * 2;
          final rr = rng.range(0.82, 1.12);
          shape[k * 2] = math.cos(a) * rr;
          shape[k * 2 + 1] = math.sin(a) * rr * 0.78;
        }
        out.add(_Blob(ctr, th, shape));
      }
    }
    return out;
  }

  static final List<(_Blob, double)> _vis = [];
  static final Paint _halo = Paint()..color = const Color(0x1E5A3A22);
  static final Paint _shadowP = Paint();

  // ------------------------------------------------------------- painting
  static void paint(Canvas canvas, Rect view, double r, double t) {
    warmUp();
    final blobs = _blobs!;

    final cull = view.inflate(60);
    // Road + footpaths.
    drawChunks(canvas, _road!, cull);

    final parkVisible = cull.bottom > parkTop;
    if (parkVisible) {
      _frame++;
      _made = 0;
      final level = _levelFor(pixelsPerUnit);
      if (r < 0.995) {
        _drawTiles(canvas, cull, false, level);
        // Moisture darkens the soil a little as the city heals.
        if (r > 0.01) {
          canvas.drawRect(
            Rect.fromLTRB(
              cull.left,
              math.max(cull.top, parkTop),
              cull.right,
              cull.bottom,
            ),
            Paint()
              ..color = withA(
                const Color(0xFF6E5236),
                0.1 * smoothstep(0, 0.6, r),
              ),
          );
        }
      }
      if (r > 0.005) {
        if (r >= 0.995) {
          _drawTiles(canvas, cull, true, level);
        } else {
          const maxR = 150 * 0.8;
          final clip = Path();
          final halo = Path();
          _vis.clear();
          var any = false;
          for (final b in blobs) {
            final g = smoothstep(b.th, b.th + 0.24, r);
            if (g <= 0) continue;
            final rad = maxR * g;
            final hr = rad * 1.07 + 7;
            if (b.c.dx + hr < cull.left ||
                b.c.dx - hr > cull.right ||
                b.c.dy + hr < cull.top ||
                b.c.dy - hr > cull.bottom) {
              continue;
            }
            any = true;
            _addBlob(clip, b, rad);
            _addBlob(halo, b, hr);
            _vis.add((b, rad));
          }
          if (any) {
            canvas.drawPath(halo, _halo);
            // Lush grass revealed inside the blobs: fill the blob path with
            // the cached lush tile images (image shader, no clipPath).
            final bounds = clip.getBounds();
            for (var i = 0; i < _tileCount; i++) {
              final tr = _tileRect(i);
              if (!tr.overlaps(cull) || !tr.overlaps(bounds)) continue;
              final e = _tile(true, i, level);
              if (e == null) {
                _vectorTile(canvas, true, tr, clip);
                continue;
              }
              // Only the blobs touching this tile (a full blob path per
              // tile made the GPU tessellate every blob many times).
              final local = Path();
              var hit = false;
              for (final (b, rad) in _vis) {
                if (b.c.dx + rad * 1.13 < tr.left ||
                    b.c.dx - rad * 1.13 > tr.right ||
                    b.c.dy + rad < tr.top ||
                    b.c.dy - rad > tr.bottom) {
                  continue;
                }
                hit = true;
                _addBlob(local, b, rad);
              }
              if (!hit) continue;
              canvas.save();
              canvas.clipRect(tr, doAntiAlias: false);
              _fill.shader = e.shader;
              canvas.drawPath(local, _fill);
              canvas.restore();
            }
            _fill.shader = null;
          }
        }
      }
      _evict();
    }

    // Dust haze over the road when polluted.
    final p = 1 - r;
    if (p > 0.01 && cull.top < parkTop) {
      canvas.drawRect(
        Rect.fromLTRB(
          cull.left,
          math.max(cull.top, -6),
          cull.right,
          parkTop + 10,
        ),
        Paint()..color = withA(const Color(0xFFB8A08A), 0.22 * p),
      );
    }

    // Drifting cloud shadows (stronger in clear sunlight).
    final a = 0.05 + 0.08 * r;
    for (var i = 0; i < 5; i++) {
      final span = gx1 - gx0 + 900;
      final x = gx0 - 450 + ((t * (12 + i * 2) + i * 731) % span);
      final y = 260 + ((i * 337) % 1150).toDouble();
      final rad = 190.0 + (i % 3) * 60;
      if (x + rad * 1.6 < cull.left ||
          x - rad * 1.6 > cull.right ||
          y + rad < cull.top ||
          y - rad > cull.bottom) {
        continue;
      }
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(1.6, 0.8);
      _shadowP
        ..shader = _shaderFor(rad)
        ..color = withA(const Color(0xFF000000), a);
      canvas.drawCircle(Offset.zero, rad, _shadowP);
      canvas.restore();
    }
    // Overall smog tint over the ground.
    if (p > 0.01) {
      canvas.drawRect(
        cull,
        Paint()..color = withA(const Color(0xFF6E5E7A), 0.1 * p),
      );
    }
  }

  // ------------------------------------------------------ raster cache
  // The park ground (base mottling + tiled details + paths) is static per
  // layer, so each tile is rasterised once into an Image at the current
  // device density and reused every frame. Replaying the vector Pictures
  // (and clipping the lush layer with the grass-blob path) every frame cost
  // ~30 ms of raster time on a retina MacBook.

  /// Device pixels per world unit (camera scale x devicePixelRatio). Set by
  /// the renderer every frame; picks the resolution of the cached tiles.
  static double pixelsPerUnit = 2;

  static const double _pad = 4;
  static const int _cols = 8; // (gx1 - gx0) / tileW
  static const int _rows = 4; // ceil((gy1 - parkTop) / tileH)
  static const int _tileCount = _cols * _rows;
  static const int _maxNewPerFrame = 3;
  static const int _pixelBudget = 24 * 1000 * 1000;

  static final Map<int, _TileImage> _images = {};
  static int _frame = 0;
  static int _made = 0;
  static final Paint _fill = Paint();
  static final Paint _imgPaint = Paint()
    ..isAntiAlias = false
    ..filterQuality = FilterQuality.low;

  static int _levelFor(double ppu) => ppu <= 2.25 ? 2 : 3;

  static Rect _tileRect(int i) => Rect.fromLTWH(
    gx0 + (i % _cols) * tileW,
    parkTop + (i ~/ _cols) * tileH,
    tileW,
    tileH,
  );

  static void _drawTiles(Canvas canvas, Rect cull, bool lush, int level) {
    for (var i = 0; i < _tileCount; i++) {
      final tr = _tileRect(i);
      if (!tr.overlaps(cull)) continue;
      final e = _tile(lush, i, level);
      if (e == null) {
        _vectorTile(canvas, lush, tr, null);
        continue;
      }
      final l = e.level.toDouble();
      canvas.drawImageRect(
        e.image,
        Rect.fromLTWH(_pad * l, _pad * l, tileW * l, tileH * l),
        tr,
        _imgPaint,
      );
    }
  }

  /// The cached image for tile [i] at [level], or another resolution of
  /// it while that one is being rendered (null: nothing cached yet). Images
  /// are rendered asynchronously (Picture.toImage, a few per frame); a
  /// toImageSync image used in an ImageShader crashes the Skia backend.
  static _TileImage? _tile(bool lush, int i, int level) {
    final key = (i << 4) | (level << 1) | (lush ? 1 : 0);
    var e = _images[key];
    if (e == null) {
      if (!_pending.contains(key) && _made < _maxNewPerFrame) {
        _made++;
        _pending.add(key);
        unawaited(
          _render(lush, i, level).then((t) {
            _pending.remove(key);
            _images[key] = t..used = _frame;
          }),
        );
      }
      for (final l in const [2, 3]) {
        e = _images[(i << 4) | (l << 1) | (lush ? 1 : 0)];
        if (e != null) break;
      }
    }
    e?.used = _frame;
    return e;
  }

  static final Set<int> _pending = {};

  /// Direct vector drawing of one tile (until its image is ready).
  static void _vectorTile(Canvas canvas, bool lush, Rect tr, Path? clip) {
    canvas.save();
    canvas.clipRect(tr, doAntiAlias: false);
    if (clip != null) canvas.clipPath(clip);
    canvas.drawPicture(lush ? _lushBase! : _dryBase!);
    drawChunks(canvas, lush ? _lushTiles! : _dryTiles!, tr);
    canvas.drawPicture(_paths!);
    canvas.restore();
  }

  static Future<_TileImage> _render(bool lush, int i, int level) async {
    final rect = _tileRect(i).inflate(_pad);
    final l = level.toDouble();
    final pic = recordPicture((c) {
      c.scale(l);
      c.translate(-rect.left, -rect.top);
      c.clipRect(rect);
      c.drawPicture(lush ? _lushBase! : _dryBase!);
      drawChunks(c, lush ? _lushTiles! : _dryTiles!, rect);
      c.drawPicture(_paths!);
    });
    final img = await pic.toImage(
      (rect.width * l).ceil(),
      (rect.height * l).ceil(),
    );
    pic.dispose();
    final m = Float64List(16)
      ..[0] = 1 / l
      ..[5] = 1 / l
      ..[10] = 1
      ..[12] = rect.left
      ..[13] = rect.top
      ..[15] = 1;
    final shader = ImageShader(
      img,
      TileMode.clamp,
      TileMode.clamp,
      m,
      filterQuality: FilterQuality.low,
    );
    return _TileImage(img, shader, level);
  }

  /// Total pixels held by the tile cache (for the perf log).
  static int get cachedPixels {
    var px = 0;
    for (final e in _images.values) {
      px += e.image.width * e.image.height;
    }
    return px;
  }

  static void _evict() {
    var px = cachedPixels;
    if (px <= _pixelBudget) return;
    final keys = _images.keys.toList()
      ..sort((a, b) => _images[a]!.used.compareTo(_images[b]!.used));
    for (final k in keys) {
      if (px <= _pixelBudget) break;
      final e = _images[k]!;
      if (e.used == _frame) break;
      px -= e.image.width * e.image.height;
      e.image.dispose();
      _images.remove(k);
    }
  }

  /// Builds the vector caches (no images) so the first frame doesn't hitch.
  static void warmUp() {
    _dryBase ??= _buildBase(lush: false);
    _lushBase ??= _buildBase(lush: true);
    _dryTiles ??= _buildTiles(lush: false);
    _lushTiles ??= _buildTiles(lush: true);
    _road ??= _buildRoad();
    _paths ??= _buildPaths();
    _blobs ??= _buildBlobs();
  }

  static final Map<double, Shader> _shaders = {};
  static Shader _shaderFor(double rad) => _shaders.putIfAbsent(
    rad,
    () => Gradient.radial(
      Offset.zero,
      rad,
      [
        const Color(0xFF1E2A3A),
        const Color(0xAA1E2A3A),
        const Color(0x001E2A3A),
      ],
      const [0, 0.5, 1],
    ),
  );

  static void _addBlob(Path path, _Blob b, double rad) {
    // Smooth closed curve through the midpoints of the wobbly polygon.
    final s = b.shape;
    final cx = b.c.dx;
    final cy = b.c.dy;
    double px(int k) => cx + s[(k % 14) * 2] * rad;
    double py(int k) => cy + s[(k % 14) * 2 + 1] * rad;
    path.moveTo((px(0) + px(1)) / 2, (py(0) + py(1)) / 2);
    for (var k = 1; k <= 14; k++) {
      path.quadraticBezierTo(
        px(k),
        py(k),
        (px(k) + px(k + 1)) / 2,
        (py(k) + py(k + 1)) / 2,
      );
    }
    path.close();
  }
}

class _TileImage {
  _TileImage(this.image, this.shader, this.level);
  final Image image;
  final Shader shader;
  final int level;
  int used = 0;
}

class _Blob {
  _Blob(this.c, this.th, this.shape);
  final Offset c;
  final double th;
  final Float32List shape;
}
