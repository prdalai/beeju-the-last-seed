import 'dart:math' as math;
import 'dart:ui';

import 'city_util.dart';

/// The distant elevated railway viaduct with a Mumbai-style local train
/// passing every [period] seconds. The viaduct is a cached Picture; the train
/// is one cached coach Picture drawn N times.
class RailwayLayer {
  RailwayLayer._();

  static const double deckTop = -470;
  static const double x0 = -1600;
  static const double x1 = 4000;
  static const double period = 20;
  static const double coachW = 118;
  static const double coachH = 46;
  static const int coaches = 9;

  static List<CachedChunk>? _chunks;
  static Picture? _coach;
  static Picture? _engineFront;

  static List<CachedChunk> _buildViaduct() {
    final chunks = <CachedChunk>[];
    const chunkW = 800.0;
    for (var cx = x0; cx < x1; cx += chunkW) {
      final pic = recordPicture((c) {
        const concrete = Color(0xFFC9BFB4);
        // Pillars (behind the deck).
        for (var px = (cx / 160).ceil() * 160.0; px < cx + chunkW; px += 160) {
          final r = Rect.fromLTRB(px - 13, deckTop + 26, px + 13, 300);
          c.drawRect(
            r,
            vGrad(r, const Color(0xFFB8AEA3), const Color(0xFF9D9389)),
          );
          c.drawRect(
            Rect.fromLTRB(px - 13, deckTop + 26, px - 5, 300),
            solid(const Color(0x33FFFFFF)),
          );
          // Pier cap.
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(px - 24, deckTop + 24, px + 24, deckTop + 40),
              const Radius.circular(4),
            ),
            solid(const Color(0xFFB3A99E)),
          );
        }
        // Deck: top face + front beam.
        final top = Rect.fromLTRB(
          cx - 1,
          deckTop - 8,
          cx + chunkW + 1,
          deckTop + 2,
        );
        c.drawRect(top, solid(const Color(0xFFDDD4C8)));
        final beam = Rect.fromLTRB(
          cx - 1,
          deckTop + 2,
          cx + chunkW + 1,
          deckTop + 26,
        );
        c.drawRect(beam, vGrad(beam, concrete, const Color(0xFFA79D92)));
        c.drawLine(
          Offset(cx, deckTop + 3),
          Offset(cx + chunkW, deckTop + 3),
          stroke(const Color(0x66FFFFFF), 2),
        );
        // Parapet panels.
        for (var x = cx; x < cx + chunkW; x += 40) {
          c.drawLine(
            Offset(x, deckTop + 6),
            Offset(x, deckTop + 24),
            stroke(const Color(0x22000000), 1.5),
          );
        }
        // Catenary masts + wires (thin, above the train).
        final mast = stroke(const Color(0xFF7D7A78), 3);
        for (var mx = (cx / 240).ceil() * 240.0; mx < cx + chunkW; mx += 240) {
          c.drawLine(Offset(mx, deckTop - 6), Offset(mx, deckTop - 96), mast);
          c.drawLine(
            Offset(mx, deckTop - 88),
            Offset(mx + 26, deckTop - 88),
            mast,
          );
        }
        final wire = Path()..moveTo(cx, deckTop - 84);
        for (var x = cx; x < cx + chunkW; x += 240) {
          wire.quadraticBezierTo(x + 120, deckTop - 76, x + 240, deckTop - 84);
        }
        c.drawPath(wire, stroke(const Color(0x995D5A58), 1.4));
      });
      chunks.add(
        CachedChunk(
          pic,
          Rect.fromLTRB(cx - 30, deckTop - 110, cx + chunkW + 30, 300),
        ),
      );
    }
    return chunks;
  }

  static void _paintCoachBody(Canvas c, {required bool front}) {
    // Cream body with a maroon stripe (an original take on suburban locals).
    const w = coachW - 6;
    const h = coachH;
    final body = RRect.fromRectAndCorners(
      const Rect.fromLTWH(0, -h, w, h),
      topLeft: Radius.circular(front ? 22 : 8),
      topRight: const Radius.circular(8),
      bottomLeft: const Radius.circular(4),
      bottomRight: const Radius.circular(4),
    );
    clayRRect(c, body, const Color(0xFFF2E6CF), outline: 1.5, sheen: false);
    // Roof (top face, seen from above).
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(front ? 10 : 2, -h - 6, w - (front ? 12 : 4), 8),
        const Radius.circular(4),
      ),
      solid(const Color(0xFFB9B2A8)),
    );
    // Stripe.
    c.drawRect(
      const Rect.fromLTWH(0, -h * 0.36, w, 7),
      solid(const Color(0xFF8E2E45)),
    );
    c.drawRect(
      const Rect.fromLTWH(0, -h * 0.36 + 7, w, 3),
      solid(const Color(0xFFE8A13A)),
    );
    // Open doors (dark) and windows.
    final dark = solid(const Color(0xFF3A3340));
    for (final dx in [18.0, w - 30]) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(dx, -h + 8, 13, h - 12),
          const Radius.circular(2),
        ),
        dark,
      );
    }
    final win = solid(const Color(0xFF5C6E82));
    for (var x = 38.0; x < w - 34; x += 14) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, -h + 9, 9, 11),
          const Radius.circular(2),
        ),
        win,
      );
    }
    if (front) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(2, -h + 8, 12, 14),
          const Radius.circular(4),
        ),
        solid(const Color(0xFF6D8297)),
      );
      c.drawCircle(const Offset(6, -8), 3, solid(const Color(0xFFFFF1B0)));
    }
    // Bogies.
    final bogie = solid(const Color(0xFF4A4448));
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(8, -2, 26, 7),
        const Radius.circular(3),
      ),
      bogie,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(w - 34, -2, 26, 7),
        const Radius.circular(3),
      ),
      bogie,
    );
    // Pantograph on some coaches.
    if (!front) {
      c.drawPath(
        Path()
          ..moveTo(w * 0.4, -h - 6)
          ..lineTo(w * 0.5, -h - 20)
          ..lineTo(w * 0.6, -h - 6),
        stroke(const Color(0xFF6A6460), 1.6),
      );
    }
  }

  static void paintViaduct(Canvas c, Rect layerView) {
    drawChunks(c, _chunks ??= _buildViaduct(), layerView);
  }

  /// The passing train. Runs right-to-left once every [period] seconds.
  static void paintTrain(Canvas c, Rect layerView, double t) {
    _coach ??= recordPicture((c) => _paintCoachBody(c, front: false));
    _engineFront ??= recordPicture((c) => _paintCoachBody(c, front: true));
    const travel = 8.5; // seconds on screen-ish
    final ph = t % period;
    if (ph > travel) return;
    const total = coachW * coaches;
    const startX = 3300.0;
    const endX = -900.0 - total;
    final headX = lerpD(startX, endX, ph / travel);
    // Gentle bob.
    for (var i = 0; i < coaches; i++) {
      final x = headX + i * coachW;
      if (x > layerView.right + 10 || x + coachW < layerView.left - 10) {
        continue;
      }
      c.save();
      c.translate(x, deckTop - 6 + math.sin(t * 9 + i * 0.7) * 0.6);
      c.drawPicture(i == 0 ? _engineFront! : _coach!);
      c.restore();
    }
  }
}
