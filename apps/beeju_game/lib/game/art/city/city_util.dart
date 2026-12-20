import 'dart:math' as math;
import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';

/// Small shared helpers for the procedural city art.

double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

double smoothstep(double e0, double e1, double x) {
  final t = clamp01((x - e0) / (e1 - e0));
  return t * t * (3 - 2 * t);
}

double lerpD(double a, double b, double t) => a + (b - a) * t;

Color lerpC(Color a, Color b, double t) => Color.lerp(a, b, t)!;

Color withA(Color c, double a) => c.withValues(alpha: clamp01(a));

/// Deterministic, cheap pseudo random generator (stable across runs so the
/// cached art never changes between frames or launches).
class Rng {
  Rng(int seed) : _s = (seed * 2654435761 + 1013904223) & 0x7fffffff;
  int _s;

  double next() {
    _s = (_s * 1103515245 + 12345) & 0x7fffffff;
    return _s / 0x7fffffff;
  }

  double range(double a, double b) => a + (b - a) * next();
  int nextInt(int n) => (next() * n).floor().clamp(0, n - 1);
  bool chance(double p) => next() < p;
  T pick<T>(List<T> xs) => xs[nextInt(xs.length)];
}

/// Records [draw] into a Picture.
Picture recordPicture(void Function(Canvas c) draw) {
  final rec = PictureRecorder();
  final c = Canvas(rec);
  draw(c);
  return rec.endRecording();
}

/// A cached Picture plus the world-space bounds it covers (for culling).
class CachedChunk {
  CachedChunk(this.picture, this.bounds);
  final Picture picture;
  final Rect bounds;
}

/// Draws the chunks that overlap [view].
void drawChunks(Canvas canvas, List<CachedChunk> chunks, Rect view) {
  for (final ch in chunks) {
    if (ch.bounds.overlaps(view)) canvas.drawPicture(ch.picture);
  }
}

final Paint _shadowPaint = Paint();

/// Soft contact shadow (two stacked ellipses fake a soft edge, no blur).
void contactShadow(
  Canvas c,
  Offset centre,
  double w, [
  double alpha = 0.2,
  double? h,
]) {
  final hh = h ?? w * 0.3;
  _shadowPaint.color = Color.fromRGBO(20, 14, 30, alpha * 0.55);
  c.drawOval(
    Rect.fromCenter(center: centre, width: w * 1.12, height: hh * 1.15),
    _shadowPaint,
  );
  _shadowPaint.color = Color.fromRGBO(20, 14, 30, alpha * 0.75);
  c.drawOval(
    Rect.fromCenter(center: centre, width: w * 0.86, height: hh * 0.82),
    _shadowPaint,
  );
}

/// A rounded "clay" volume: vertical gradient (lit top-left), soft ink
/// outline and a small specular sheen. Only use for cached or small dynamic
/// shapes (allocates a shader).
void clayRRect(
  Canvas c,
  RRect r,
  Color base, {
  double outline = 2,
  bool sheen = true,
  double light = 0.22,
  double dark = 0.16,
}) {
  final p = Paint()
    ..shader = Gradient.linear(
      Offset(r.left, r.top),
      Offset(r.left + r.width * 0.25, r.bottom),
      [BeejuPalette.light(base, light), BeejuPalette.ink(base, dark)],
    );
  c.drawRRect(r, p);
  if (outline > 0) {
    c.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = outline
        ..color = BeejuPalette.ink(base, 0.38),
    );
  }
  if (sheen && r.width > 8 && r.height > 8) {
    final s = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        r.left + r.width * 0.12,
        r.top + r.height * 0.1,
        r.width * 0.3,
        math.min(6, r.height * 0.16),
      ),
      const Radius.circular(4),
    );
    c.drawRRect(s, Paint()..color = const Color(0x55FFFFFF));
  }
}

/// Same as [clayRRect] for an arbitrary path with known bounds.
void clayPath(
  Canvas c,
  Path path,
  Color base, {
  double outline = 2,
  double light = 0.22,
  double dark = 0.16,
}) {
  final b = path.getBounds();
  c.drawPath(
    path,
    Paint()
      ..shader = Gradient.linear(
        b.topLeft,
        Offset(b.left + b.width * 0.25, b.bottom),
        [BeejuPalette.light(base, light), BeejuPalette.ink(base, dark)],
      ),
  );
  if (outline > 0) {
    c.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = outline
        ..strokeJoin = StrokeJoin.round
        ..color = BeejuPalette.ink(base, 0.38),
    );
  }
}

Paint solid(Color c) => Paint()..color = c;

Paint stroke(Color c, double w, {StrokeCap cap = StrokeCap.round}) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = cap
  ..strokeJoin = StrokeJoin.round
  ..color = c;

/// Vertical gradient paint for a rect.
Paint vGrad(Rect r, Color top, Color bottom) =>
    Paint()
      ..shader = Gradient.linear(r.topCenter, r.bottomCenter, [top, bottom]);

/// Abstract "signboard lettering": rounded squiggles that read as script
/// without being real words or brands.
void squiggleText(Canvas c, Rect area, Color color, Rng rng, {int words = 2}) {
  final p = stroke(color, math.max(1.6, area.height * 0.16));
  final gap = area.width * 0.08;
  final wordW = (area.width - gap * (words - 1)) / words;
  for (var w = 0; w < words; w++) {
    final x0 = area.left + w * (wordW + gap);
    final path = Path();
    final midY = area.center.dy;
    final amp = area.height * 0.28;
    path.moveTo(x0, midY);
    final n = 3 + rng.nextInt(3);
    final step = wordW / n;
    for (var i = 0; i < n; i++) {
      final up = rng.chance(0.5) ? -1.0 : 1.0;
      path.quadraticBezierTo(
        x0 + step * (i + 0.5),
        midY + amp * up * rng.range(0.8, 1.6),
        x0 + step * (i + 1),
        midY + rng.range(-amp * 0.3, amp * 0.3),
      );
    }
    c.drawPath(path, p);
    // A "shirorekha"-like headline over the squiggles hints at Devanagari.
    if (rng.chance(0.6)) {
      c.drawLine(
        Offset(x0, midY - amp * 1.25),
        Offset(x0 + wordW, midY - amp * 1.25),
        p,
      );
    }
  }
}
