import 'dart:math' as math;
import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/painting.dart'
    show FontWeight, TextPainter, TextSpan, TextStyle;

import 'city_util.dart';

/// The community collection point: a small timber shelter with a tiled
/// roof on a stone pad and four bins in WasteBin order (wet, dry, special,
/// sanitary). Each bin has its own silhouette, the shared icon and a label.
class StationArt {
  StationArt._();

  static const double spacing = 86;
  static const double binW = 66;

  static double binX(WasteBin b) => (b.index - 1.5) * spacing;

  static double binH(WasteBin b) => switch (b) {
    WasteBin.wet => 70,
    WasteBin.dry => 66,
    WasteBin.special => 62,
    WasteBin.sanitary => 72,
  };

  /// Where a thrown item lands (just above the lid), relative to the origin.
  static Offset opening(WasteBin b) => Offset(binX(b), -binH(b) - 10);

  static Picture? _shelter;
  static final Map<WasteBin, Picture> _bodies = {};
  static final Map<WasteBin, TextPainter> _labels = {};

  static Picture _buildShelter() => recordPicture((c) {
    contactShadow(c, const Offset(0, 0), 430, 0.2, 50);
    // Stone pad: front face + top.
    final pad = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-200, -40, 200, 6),
      const Radius.circular(14),
    );
    clayRRect(c, pad, const Color(0xFFCFC6B8), outline: 1.8, light: 0.12);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-200, -6, 200, 8),
        const Radius.circular(8),
      ),
      solid(const Color(0xFFA9A094)),
    );
    // Back wall: timber planks.
    const wood = Color(0xFFB97442);
    final wall = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-186, -150, 186, -30),
      const Radius.circular(6),
    );
    clayRRect(
      c,
      wall,
      BeejuPalette.light(wood, 0.12),
      outline: 2,
      sheen: false,
    );
    for (var x = -170.0; x < 186; x += 24) {
      c.drawLine(
        Offset(x, -146),
        Offset(x, -34),
        stroke(const Color(0x33502A10), 1.6),
      );
    }
    // A painted mural on the back wall: green hills and a sun (no text).
    final mural = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-150, -138, 150, -96),
      const Radius.circular(10),
    );
    c.drawRRect(mural, solid(const Color(0xFFFFF5DA)));
    c.save();
    c.clipRRect(mural);
    c.drawCircle(const Offset(90, -116), 13, solid(const Color(0xFFFFC845)));
    final hills = Path()
      ..moveTo(-150, -96)
      ..quadraticBezierTo(-90, -136, -20, -104)
      ..quadraticBezierTo(40, -128, 150, -100)
      ..lineTo(150, -96)
      ..close();
    c.drawPath(hills, solid(const Color(0xFF8BD06A)));
    final hills2 = Path()
      ..moveTo(-150, -96)
      ..quadraticBezierTo(-40, -118, 60, -98)
      ..quadraticBezierTo(110, -110, 150, -96)
      ..close();
    c.drawPath(hills2, solid(const Color(0xFF4FA347)));
    // Four little hand-painted dots in bin colours: "sort with us".
    for (final b in WasteBin.values) {
      c.drawCircle(
        Offset(-120 + b.index * 18.0, -124),
        5,
        solid(ItemArt.binColor(b)),
      );
    }
    c.restore();
    c.drawRRect(mural, stroke(const Color(0xFF9C6B3A), 2));
    // Posts.
    for (final x in [-192.0, 180.0]) {
      clayRRect(
        c,
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x, -176, x + 12, -26),
          const Radius.circular(4),
        ),
        BeejuPalette.ink(wood, 0.12),
        outline: 1.6,
        sheen: false,
      );
    }
    // Mangalore-tile roof (top face visible, sloping toward the viewer).
    final roof = Path()
      ..moveTo(-214, -160)
      ..lineTo(-196, -196)
      ..lineTo(196, -196)
      ..lineTo(214, -160)
      ..quadraticBezierTo(0, -152, -214, -160)
      ..close();
    clayPath(c, roof, const Color(0xFFC0603F), outline: 2.2, light: 0.18);
    final tile = stroke(const Color(0x55702A18), 1.6);
    for (var k = 1; k < 3; k++) {
      final y = -196 + k * 12.0;
      c.drawLine(Offset(-196 - k * 6.0, y), Offset(196 + k * 6.0, y), tile);
    }
    for (var x = -190.0; x < 196; x += 14) {
      c.drawLine(
        Offset(x, -194),
        Offset(x * 1.08, -160),
        stroke(const Color(0x30702A18), 1.2),
      );
    }
    c.drawLine(
      const Offset(-190, -193),
      const Offset(190, -193),
      stroke(const Color(0x55FFFFFF), 2),
    );
    // Ridge sign: a leaf-and-seed medallion.
    c.drawCircle(const Offset(0, -204), 15, solid(const Color(0xFFFFF5DA)));
    c.drawCircle(const Offset(0, -204), 15, stroke(const Color(0xFF9C6B3A), 2));
    final leaf = Path()
      ..moveTo(-7, -198)
      ..quadraticBezierTo(-8, -213, 7, -212)
      ..quadraticBezierTo(8, -198, -7, -198)
      ..close();
    c.drawPath(leaf, solid(const Color(0xFF4FA347)));
    c.drawLine(
      const Offset(-6, -199),
      const Offset(4, -209),
      stroke(const Color(0xFF2F7D3E), 1.4),
    );
    // Potted plants at the ends of the pad.
    for (final x in [-184.0, 184.0]) {
      final pot = RRect.fromRectAndRadius(
        Rect.fromLTRB(x - 11, -30, x + 11, -8),
        const Radius.circular(5),
      );
      clayRRect(c, pot, const Color(0xFFC4673E), outline: 1.4);
      for (var k = 0; k < 5; k++) {
        final a = -math.pi / 2 + (k - 2) * 0.45;
        c.drawOval(
          Rect.fromCenter(
            center: Offset(x + math.cos(a) * 10, -34 + math.sin(a) * 12),
            width: 10,
            height: 16,
          ),
          solid(k.isEven ? const Color(0xFF4FA347) : const Color(0xFF7CC94A)),
        );
      }
    }
  });

  static Picture _buildBody(WasteBin b) => recordPicture((c) {
    final col = ItemArt.binColor(b);
    final h = binH(b);
    const w = binW;
    contactShadow(c, const Offset(0, 0), w * 1.1, 0.22, 14);
    switch (b) {
      case WasteBin.wet:
        // Rounded barrel.
        final body = RRect.fromRectAndCorners(
          Rect.fromLTRB(-w / 2, -h, w / 2, 0),
          topLeft: const Radius.circular(12),
          topRight: const Radius.circular(12),
          bottomLeft: const Radius.circular(18),
          bottomRight: const Radius.circular(18),
        );
        clayRRect(c, body, col, outline: 2.4);
        for (final y in [-h * 0.18, -h * 0.82]) {
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(-w / 2 + 1, y - 2, w / 2 - 1, y + 2),
              const Radius.circular(2),
            ),
            solid(BeejuPalette.ink(col, 0.2)),
          );
        }
      case WasteBin.dry:
        // Boxy crate-like bin with side handles.
        final body = RRect.fromRectAndRadius(
          Rect.fromLTRB(-w / 2, -h, w / 2, 0),
          const Radius.circular(7),
        );
        clayRRect(c, body, col, outline: 2.4);
        for (final x in [-w / 2 - 3, w / 2 - 3]) {
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, -h * 0.7, 6, 14),
              const Radius.circular(3),
            ),
            solid(BeejuPalette.ink(col, 0.25)),
          );
        }
      case WasteBin.special:
        // Sturdy tapered hazard box, wider at the base.
        final body = Path()
          ..moveTo(-w / 2 + 7, -h)
          ..lineTo(w / 2 - 7, -h)
          ..lineTo(w / 2 + 1, -6)
          ..quadraticBezierTo(w / 2 + 1, 0, w / 2 - 5, 0)
          ..lineTo(-w / 2 + 5, 0)
          ..quadraticBezierTo(-w / 2 - 1, 0, -w / 2 - 1, -6)
          ..close();
        clayPath(c, body, col, outline: 2.4);
        // Hazard stripes band.
        c.save();
        c.clipPath(body);
        c.drawRect(
          Rect.fromLTRB(-w, -12, w, -3),
          solid(const Color(0xFF2D2B30)),
        );
        for (var x = -w; x < w; x += 12) {
          c.drawPath(
            Path()
              ..moveTo(x, -3)
              ..lineTo(x + 6, -3)
              ..lineTo(x + 12, -12)
              ..lineTo(x + 6, -12)
              ..close(),
            solid(const Color(0xFFFFC845)),
          );
        }
        c.restore();
      case WasteBin.sanitary:
        // Tall pedal bin with a diamond band.
        final body = RRect.fromRectAndRadius(
          Rect.fromLTRB(-w / 2 + 4, -h, w / 2 - 4, 0),
          const Radius.circular(14),
        );
        clayRRect(c, body, col, outline: 2.4);
        for (var x = -w / 2 + 12; x < w / 2 - 8; x += 12) {
          final d = Path()
            ..moveTo(x, -h * 0.86)
            ..lineTo(x + 4, -h * 0.9)
            ..lineTo(x + 8, -h * 0.86)
            ..lineTo(x + 4, -h * 0.82)
            ..close();
          c.drawPath(d, solid(BeejuPalette.light(col, 0.45)));
        }
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(-10, -4, 10, 3),
            const Radius.circular(2),
          ),
          solid(BeejuPalette.ink(col, 0.35)),
        );
    }
    // Front icon badge.
    final iconC = Offset(0, -h * 0.58);
    c.drawCircle(iconC, 19, solid(const Color(0xFFFFF5DA)));
    c.drawCircle(iconC, 19, stroke(BeejuPalette.ink(col, 0.25), 1.6));
    c.save();
    c.translate(iconC.dx, iconC.dy);
    ItemArt.paintBinIcon(c, b, 30);
    c.restore();
    // Label plate.
    final plate = RRect.fromRectAndRadius(
      Rect.fromLTRB(-w / 2 + 2, -h * 0.28 - 8, w / 2 - 2, -h * 0.28 + 8),
      const Radius.circular(4),
    );
    c.drawRRect(plate, solid(const Color(0xFFFFF5DA)));
    final tp = _labels[b] ??= _makeLabel(b);
    final scale = tp.width > w - 8 ? (w - 8) / tp.width : 1.0;
    c.save();
    c.translate(0, plate.center.dy);
    c.scale(scale);
    tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
    c.restore();
  });

  static TextPainter _makeLabel(WasteBin b) => TextPainter(
    text: TextSpan(
      text: b.label,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        color: BeejuPalette.ink(ItemArt.binColor(b), 0.5),
        height: 1.0,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  static void _lid(Canvas c, WasteBin b) {
    final col = ItemArt.binColor(b);
    const w = binW;
    switch (b) {
      case WasteBin.wet:
        final lid = RRect.fromRectAndRadius(
          const Rect.fromLTRB(-w / 2 - 3, -14, w / 2 + 3, 0),
          const Radius.circular(10),
        );
        clayRRect(c, lid, BeejuPalette.ink(col, 0.08), outline: 2);
        // Leaf-shaped knob.
        final leaf = Path()
          ..moveTo(-8, -13)
          ..quadraticBezierTo(-6, -25, 8, -22)
          ..quadraticBezierTo(6, -11, -8, -13)
          ..close();
        clayPath(c, leaf, const Color(0xFF7CC94A), outline: 1.4);
      case WasteBin.dry:
        final lid = RRect.fromRectAndRadius(
          const Rect.fromLTRB(-w / 2 - 3, -11, w / 2 + 3, 0),
          const Radius.circular(4),
        );
        clayRRect(c, lid, BeejuPalette.ink(col, 0.08), outline: 2);
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(-18, -8, 18, -4),
            const Radius.circular(2),
          ),
          solid(BeejuPalette.ink(col, 0.5)),
        );
      case WasteBin.special:
        final lid = Path()
          ..moveTo(-w / 2 + 4, 0)
          ..lineTo(-w / 2 + 10, -12)
          ..lineTo(w / 2 - 10, -12)
          ..lineTo(w / 2 - 4, 0)
          ..close();
        clayPath(c, lid, BeejuPalette.ink(col, 0.08), outline: 2);
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(-10, -18, 10, -12),
            const Radius.circular(2),
          ),
          solid(const Color(0xFF2D2B30)),
        );
      case WasteBin.sanitary:
        final lid = RRect.fromRectAndRadius(
          const Rect.fromLTRB(-w / 2 + 1, -12, w / 2 - 1, 0),
          const Radius.circular(10),
        );
        clayRRect(c, lid, BeejuPalette.ink(col, 0.08), outline: 2);
        c.drawCircle(
          const Offset(0, -13),
          4,
          solid(BeejuPalette.light(col, 0.3)),
        );
    }
  }

  static final Map<WasteBin, Picture> _lids = {};
  static final Paint _glow = Paint();

  static void paint(
    Canvas c,
    List<double> bounce,
    WasteBin? highlight,
    double t,
  ) {
    _shelter ??= _buildShelter();
    c.drawPicture(_shelter!);
    for (final b in WasteBin.values) {
      final x = binX(b);
      final h = binH(b);
      final bo = b.index < bounce.length ? clamp01(bounce[b.index]) : 0.0;
      // Highlight glow (wrong-answer hint): soft pulsing halo + ground ring.
      if (highlight == b) {
        final pulse = 0.65 + 0.35 * math.sin(t * 6);
        final ctr = Offset(x, -h * 0.5);
        _glow.shader = Gradient.radial(
          ctr,
          78,
          [
            withA(ItemArt.binColor(b), 0.0),
            withA(BeejuPalette.light(ItemArt.binColor(b), 0.5), 0.75 * pulse),
            withA(ItemArt.binColor(b), 0),
          ],
          const [0.0, 0.55, 1],
        );
        c.drawCircle(ctr, 78, _glow);
        _glow.shader = null;
        c.drawOval(
          Rect.fromCenter(
            center: Offset(x, -2),
            width: binW * 1.5 + pulse * 8,
            height: 22 + pulse * 3,
          ),
          stroke(
            withA(BeejuPalette.light(ItemArt.binColor(b), 0.5), 0.8 * pulse),
            3,
          ),
        );
      }
      // Body squash + lid pop.
      final squash = math.sin(bo * math.pi) * 0.07;
      c.save();
      c.translate(x, 0);
      c.scale(1 + squash, 1 - squash);
      c.drawPicture(_bodies[b] ??= _buildBody(b));
      c.restore();
      final lift = bo * 18 + math.sin(bo * math.pi * 3) * 3 * bo;
      final tilt = -bo * 0.55;
      c.save();
      c.translate(x - binW / 2, -h * (1 - squash) - lift);
      c.rotate(tilt);
      c.translate(binW / 2, 0);
      c.drawPicture(_lids[b] ??= recordPicture((cc) => _lid(cc, b)));
      c.restore();
      if (highlight == b) {
        // Rim sparkle on top of the lid.
        final s = 3 + 2 * math.sin(t * 6);
        final p = Offset(x + binW * 0.3, -h - 10);
        c.drawPath(
          Path()
            ..moveTo(p.dx, p.dy - s * 2)
            ..lineTo(p.dx + s * 0.4, p.dy)
            ..lineTo(p.dx, p.dy + s * 2)
            ..lineTo(p.dx - s * 0.4, p.dy)
            ..close(),
          solid(const Color(0xFFFFFFFF)),
        );
      }
    }
  }
}
