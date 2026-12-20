import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/widgets.dart';

/// Organic circular timer: four phase petals around a seed-like centre.
class TimerRingPainter extends CustomPainter {
  TimerRingPainter({
    required this.phase,
    required this.phaseProgress,
    required this.boss,
    required this.urgent,
    required this.t,
  });

  final int phase;
  final double phaseProgress;
  final bool boss;
  final bool urgent;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 6;
    final p = Paint()..isAntiAlias = true;
    // soft backing disc
    p.shader = ui.Gradient.radial(c, r + 6, [
      BeejuPalette.nightForest.withValues(alpha: 0.85),
      BeejuPalette.nightForest.withValues(alpha: 0.55),
    ]);
    canvas.drawCircle(c, r + 4, p);
    p.shader = null;
    const gap = 0.10;
    for (var i = 0; i < 4; i++) {
      final start = -math.pi / 2 + i * math.pi / 2 + gap / 2;
      const sweep = math.pi / 2 - gap;
      final track = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x33FFF5DA);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r - 4),
        start,
        sweep,
        false,
        track,
      );
      double fill;
      if (i + 1 < phase) {
        fill = 1;
      } else if (i + 1 == phase) {
        fill = phaseProgress;
      } else {
        fill = 0;
      }
      if (fill > 0) {
        final col = i == 3
            ? BeejuPalette.dangerCoral
            : Color.lerp(
                BeejuPalette.goldenLife,
                BeejuPalette.leafGreen,
                i / 2,
              )!;
        track
          ..color = col
          ..strokeWidth = 9;
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: r - 4),
          start,
          sweep * fill,
          false,
          track,
        );
      }
    }
    if (urgent) {
      final pulse = 0.5 + 0.5 * math.sin(t * 10);
      canvas.drawCircle(
        c,
        r + 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = BeejuPalette.dangerCoral.withValues(
            alpha: 0.35 + pulse * 0.4,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(TimerRingPainter old) =>
      old.phase != phase ||
      old.phaseProgress != phaseProgress ||
      old.urgent != urgent ||
      old.t != t;
}

/// The restoration meter, drawn as a vine that grows leaves and flowers.
class VinePainter extends CustomPainter {
  VinePainter(this.value, this.t);
  final double value; // 0..100
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final k = (value / 100).clamp(0.0, 1.0);
    final h = size.height;
    final x0 = size.width / 2;
    Offset at(double s) => Offset(x0 + math.sin(s * 9 + 0.5) * 7, h - s * h);
    // track
    final track = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i <= 60; i++) {
      final o = at(i / 60);
      track.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
      track,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x33FFF5DA),
    );
    if (k <= 0) return;
    final vine = Path()..moveTo(at(0).dx, at(0).dy);
    final n = (60 * k).ceil();
    for (var i = 1; i <= n; i++) {
      final o = at(math.min(k, i / 60));
      vine.lineTo(o.dx, o.dy);
    }
    final col = Color.lerp(const Color(0xFF9C8A5A), BeejuPalette.leafGreen, k)!;
    canvas.drawPath(
      vine,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = col,
    );
    final leaf = Paint()
      ..color = Color.lerp(BeejuPalette.mint, BeejuPalette.leafGreen, k)!;
    for (var i = 1; i < 12; i++) {
      final s = i / 12;
      if (s > k) break;
      final o = at(s);
      final side = i.isEven ? 1.0 : -1.0;
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.rotate(side * 0.9 + math.sin(t * 2 + i) * 0.12);
      final grow = ((k - s) * 12).clamp(0.0, 1.0);
      canvas.scale(grow);
      final path = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(side * 9, -6, side * 16, 0)
        ..quadraticBezierTo(side * 9, 6, 0, 0);
      canvas.drawPath(path, leaf);
      canvas.restore();
    }
    // flower bud at the tip
    final tip = at(k);
    final bloom = ((k - 0.6) / 0.4).clamp(0.0, 1.0);
    final petals = Paint()
      ..color = Color.lerp(
        BeejuPalette.leafGreen,
        BeejuPalette.goldenLife,
        bloom,
      )!;
    for (var i = 0; i < 5; i++) {
      final a = i / 5 * math.pi * 2 + t * 0.4;
      canvas.drawCircle(
        tip + Offset(math.cos(a), math.sin(a)) * (3 + bloom * 5),
        3 + bloom * 3,
        petals,
      );
    }
    canvas.drawCircle(tip, 3.5, Paint()..color = BeejuPalette.warmCream);
  }

  @override
  bool shouldRepaint(VinePainter old) => old.value != value || old.t != t;
}

/// Smoky boss health bar for Dhuaan.
class BossBarPainter extends CustomPainter {
  BossBarPainter(this.hp, this.t);
  final double hp;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    canvas.drawRRect(r, Paint()..color = const Color(0x99102C24));
    final w = size.width * hp.clamp(0.0, 1.0);
    if (w > 2) {
      final fill = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, w, size.height),
        Radius.circular(size.height / 2),
      );
      canvas.drawRRect(
        fill,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(size.width, 0),
            [
              BeejuPalette.pollutionPurple,
              const Color(0xFF8F5A9E),
              const Color(0xFFFF8A3D),
            ],
            [0, 0.7, 1],
          ),
      );
      // drifting smoke puffs on the bar
      final puff = Paint()..color = const Color(0x40FFFFFF);
      for (var i = 0; i < 6; i++) {
        final x = (i * 53 + t * 30) % math.max(1, w);
        canvas.drawCircle(
          Offset(x, size.height / 2 + math.sin(t * 2 + i) * 2),
          size.height * 0.28,
          puff,
        );
      }
    }
    canvas.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x66FFF5DA),
    );
  }

  @override
  bool shouldRepaint(BossBarPainter old) => old.hp != hp || old.t != t;
}

/// The BEEJU logo: rounded letters with leaves growing through them.
class LogoPainter extends CustomPainter {
  LogoPainter(this.reveal, this.t);
  final double reveal;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (reveal <= 0) return;
    final tp = TextPainter(
      text: TextSpan(
        text: 'BEEJU',
        style: TextStyle(
          fontFamily: 'Arial Rounded MT Bold',
          fontSize: size.height * 0.78,
          letterSpacing: size.height * 0.04,
          foreground: Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, 0),
              Offset(0, size.height),
              [
                const Color(0xFFFFE7A0),
                BeejuPalette.goldenLife,
                BeejuPalette.warmWood,
              ],
              [0, 0.55, 1],
            ),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final o = Offset(
      (size.width - tp.width) / 2,
      (size.height - tp.height) / 2,
    );
    final k = Curves.easeOutCubic.transform(reveal.clamp(0.0, 1.0));
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(0.92 + 0.08 * k);
    canvas.translate(-size.width / 2, -size.height / 2);
    // shadow
    final shadow = TextPainter(
      text: TextSpan(
        text: 'BEEJU',
        style: TextStyle(
          fontFamily: 'Arial Rounded MT Bold',
          fontSize: size.height * 0.78,
          letterSpacing: size.height * 0.04,
          color: const Color(0xFF3A2212).withValues(alpha: 0.85 * k),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    shadow.paint(canvas, o + Offset(0, size.height * 0.05));
    canvas.saveLayer(
      Offset.zero & size,
      Paint()..color = Color.fromRGBO(0, 0, 0, k),
    );
    tp.paint(canvas, o);
    canvas.restore();

    // Leaves growing up through the letters.
    final leafGrow = ((reveal - 0.25) / 0.75).clamp(0.0, 1.0);
    final stems = [0.13, 0.33, 0.5, 0.68, 0.87];
    for (var i = 0; i < stems.length; i++) {
      final x = o.dx + tp.width * stems[i];
      final baseY = o.dy + tp.height * 0.18;
      final g = Curves.easeOutBack.transform(
        ((leafGrow - i * 0.08) * 1.6).clamp(0.0, 1.0),
      );
      if (g <= 0) continue;
      final stem = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.height * 0.025
        ..strokeCap = StrokeCap.round
        ..color = BeejuPalette.forestGreen;
      final top = Offset(
        x + math.sin(t * 1.5 + i) * 3,
        baseY - size.height * 0.22 * g,
      );
      canvas.drawLine(Offset(x, baseY + size.height * 0.1), top, stem);
      for (final side in [-1.0, 1.0]) {
        final big = (i + (side > 0 ? 1 : 0)).isEven ? 1.0 : 0.78;
        canvas.save();
        canvas.translate(top.dx, top.dy);
        canvas.rotate(side * (0.7 + math.sin(t * 2 + i) * 0.08));
        canvas.scale(g * big * size.height / 120);
        final leaf = Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(side * 14, -14, side * 30, -2)
          ..quadraticBezierTo(side * 14, 10, 0, 0);
        canvas.drawPath(
          leaf,
          Paint()
            ..shader = ui.Gradient.linear(Offset.zero, Offset(side * 30, 0), [
              BeejuPalette.leafGreen,
              BeejuPalette.mint,
            ]),
        );
        canvas.drawLine(
          Offset.zero,
          Offset(side * 24, -2),
          Paint()
            ..strokeWidth = 1.2
            ..color = BeejuPalette.forestGreen.withValues(alpha: 0.5),
        );
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(LogoPainter old) => old.reveal != reveal || old.t != t;
}

/// Circular progress for "hold to give life".
class HoldRingPainter extends CustomPainter {
  HoldRingPainter(this.progress, this.t);
  final double progress;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 4;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(0x33FFF5DA),
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = BeejuPalette.goldenLife,
    );
  }

  @override
  bool shouldRepaint(HoldRingPainter old) =>
      old.progress != progress || old.t != t;
}
