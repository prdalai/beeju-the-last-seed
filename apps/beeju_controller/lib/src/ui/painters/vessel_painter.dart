import 'dart:math' as math;
import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/widgets.dart' show CustomPainter, Curves;

import '../../input/tilt_math.dart';
import '../clock.dart';
import 'shapes.dart';

/// Inputs the vessel reads every frame. Owned by the field screen; plain
/// fields (no notifications) — the painter repaints with the frame clock.
class VesselInputs {
  /// Host-authoritative water 0..1.
  double water = 0;

  /// Host says water is being consumed into a plant.
  bool hostPouring = false;

  /// Local pour intent 0..1 (tilt or hold).
  double localPour = 0;

  /// Whether the vessel should be shown at all.
  bool visible = false;

  /// Pour mode active (shows the empty-vessel state when dry).
  bool pourMode = false;

  /// Gravity in device coordinates and whether it is real sensor data.
  double gx = 0, gy = TiltMath.g, gz = 0;
  bool hasMotion = false;

  bool calm = false;
}

/// The phone as Beeju's coconut water vessel: layered, level-seeking water
/// with spring slosh, bubbles, caustic light, glass edges and a pour stream
/// that runs out through the top edge.
class VesselPainter extends CustomPainter {
  VesselPainter(this.clock, this.input) : super(repaint: clock);

  final FrameClock clock;
  final VesselInputs input;

  // ---- simulation state ----
  double _lastT = -1;
  double _vis = 0;
  double _level = 0;
  double _angle = 0, _angVel = 0, _targetAngle = 0;
  double _slosh = 0;
  double _flow = 0;
  double _spawnAcc = 0;

  static const _maxDrops = 48;
  final _dx = List<double>.filled(_maxDrops, 0);
  final _dy = List<double>.filled(_maxDrops, 0);
  final _dvx = List<double>.filled(_maxDrops, 0);
  final _dvy = List<double>.filled(_maxDrops, 0);
  final _dlife = List<double>.filled(_maxDrops, 0);
  final _rng = math.Random(7);

  // ---- reusable paints ----
  final _p = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _back = Path();
  final _front = Path();
  final _surface = Path();

  void _step(double dt) {
    final i = input;
    _vis += ((i.visible ? 1 : 0) - _vis) * (dt * 3).clamp(0.0, 1.0);
    _level += (i.water - _level) * (dt * 2.5).clamp(0.0, 1.0);

    // Level-seeking surface: follow in-screen-plane gravity.
    if (i.hasMotion) {
      final strength = TiltMath.inPlaneStrength(i.gx, i.gy);
      if (strength > 0.22) {
        _targetAngle = TiltMath.screenGravityAngle(i.gx, i.gy);
      }
    } else {
      // No sensors: a gentle idle sway; tip visually when hold-pouring.
      _targetAngle = 0.05 * math.sin(clock.t * 0.7) - i.localPour * 0.5;
    }
    const k = 48.0, c = 5.5;
    final err = TiltMath.angleDelta(_angle, _targetAngle);
    _angVel += (err * k - _angVel * c) * dt;
    _angle += _angVel * dt;
    if (_angle > math.pi) _angle -= 2 * math.pi;
    if (_angle < -math.pi) _angle += 2 * math.pi;
    _slosh = (_slosh + _angVel.abs() * dt * 1.6) * math.exp(-dt * 1.4);
    _slosh = _slosh.clamp(0.0, 1.0);

    final wantFlow = _level > 0.01
        ? math.max(i.localPour, i.hostPouring ? 0.55 : 0.0)
        : 0.0;
    _flow += (wantFlow - _flow) * (dt * 6).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.t;
    final dt = _lastT < 0 ? 1 / 60 : (t - _lastT).clamp(0.0, 0.05);
    _lastT = t;
    _step(dt);
    if (_vis < 0.01) return;

    final w = size.width, h = size.height;
    final vessel = RRect.fromRectAndRadius(
      Rect.fromLTWH(8, 8, w - 16, h - 16),
      const Radius.circular(44),
    );
    final vis = _vis;

    // Glass body tint.
    _p.shader = Gradient.linear(Offset.zero, Offset(w, h), [
      BeejuPalette.waterBlue.withValues(alpha: 0.07 * vis),
      BeejuPalette.deepWater.withValues(alpha: 0.05 * vis),
    ]);
    canvas.drawRRect(vessel, _p);
    _p.shader = null;

    canvas.save();
    canvas.clipRRect(vessel);
    if (_level > 0.004) _paintWater(canvas, size, t, vis);
    _updateAndPaintDrops(canvas, size, dt, vis);
    canvas.restore();

    if (_flow > 0.02) _paintStream(canvas, size, t, vis);
    _paintGlass(canvas, size, vessel, t, vis);
    if (input.pourMode && _level <= 0.02) _paintEmpty(canvas, size, t, vis);
  }

  void _paintWater(Canvas canvas, Size size, double t, double vis) {
    final w = size.width, h = size.height;
    final a = _angle;
    final sa = math.sin(a).abs(), ca = math.cos(a).abs();
    // Extent of the screen along the rotated down axis / across it.
    final halfDown = w / 2 * sa + h / 2 * ca;
    final halfAcross = w / 2 * ca + h / 2 * sa + 40;
    final level = _level.clamp(0.0, 1.0);
    final y0 = halfDown - 2 * halfDown * level;

    final calm = input.calm;
    final amp = (calm ? 4.0 : 7.0) + _slosh * 26 + _flow * 6;
    final waveLen = halfAcross * 0.9;

    canvas.save();
    canvas.translate(w / 2, h / 2);
    canvas.rotate(a);

    double surf(double x, double phase, double k1, double k2) {
      final sloshWave =
          _slosh *
          22 *
          math.sin(x / halfAcross * math.pi / 2) *
          math.sin(t * 5.2 + phase);
      return y0 +
          amp *
              0.55 *
              math.sin(x / waveLen * math.pi * 2 * k1 + t * 1.6 + phase) +
          amp *
              0.3 *
              math.sin(x / waveLen * math.pi * 2 * k2 - t * 2.3 + phase * 2) +
          sloshWave;
    }

    void build(Path path, double phase, double k1, double k2, double lift) {
      path.reset();
      path.moveTo(-halfAcross, halfDown + 60);
      const steps = 28;
      for (var s = 0; s <= steps; s++) {
        final x = -halfAcross + 2 * halfAcross * s / steps;
        path.lineTo(x, surf(x, phase, k1, k2) - lift);
      }
      path.lineTo(halfAcross, halfDown + 60);
      path.close();
    }

    final bottom = Offset(0, halfDown);
    final top = Offset(0, y0 - amp);

    // Back layer: deeper, slightly higher, out of phase.
    build(_back, 1.9, 1.3, 2.1, 9);
    _p.shader = Gradient.linear(top, bottom, [
      BeejuPalette.waterBlue.withValues(alpha: 0.5 * vis),
      BeejuPalette.deepWater.withValues(alpha: 0.65 * vis),
    ]);
    canvas.drawPath(_back, _p);

    // Front layer.
    build(_front, 0, 1, 1.7, 0);
    _p.shader = Gradient.linear(
      top,
      bottom,
      [
        BeejuPalette.light(
          BeejuPalette.waterBlue,
          0.25,
        ).withValues(alpha: 0.82 * vis),
        BeejuPalette.waterBlue.withValues(alpha: 0.72 * vis),
        BeejuPalette.deepWater.withValues(alpha: 0.9 * vis),
      ],
      [0, 0.3, 1],
    );
    canvas.drawPath(_front, _p);
    _p.shader = null;

    // Caustic light bands + bubbles, clipped to the water body.
    canvas.save();
    canvas.clipPath(_front);
    final bands = calm ? 2 : 4;
    for (var b = 0; b < bands; b++) {
      final x = ((t * 18 + b * 173) % (2 * halfAcross)) - halfAcross;
      final band = Path()
        ..moveTo(x, y0 - 20)
        ..lineTo(x + 38 + b * 6, y0 - 20)
        ..lineTo(x - 60 + b * 4, halfDown)
        ..lineTo(x - 98, halfDown)
        ..close();
      _p.color = const Color(0xFFFFFFFF).withValues(alpha: 0.05 * vis);
      canvas.drawPath(band, _p);
    }
    final bubbles = calm ? 8 : 22;
    for (var b = 0; b < bubbles; b++) {
      final seed = b * 1.618;
      final bx =
          (((math.sin(seed * 91.7) * 4375.85) % 1.0).abs() * 2 - 1) *
          halfAcross *
          0.9;
      final speed = 30 + ((b * 37) % 50);
      final span = halfDown - y0 + 30;
      final prog = ((t * speed + b * 61) % span);
      final by = halfDown - prog;
      final wob = math.sin(t * 3 + seed) * 4;
      final r = 2.0 + (b % 4) * 1.6;
      if (by < surf(bx, 0, 1, 1.7) + r) continue;
      _stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.45 * vis);
      canvas.drawCircle(Offset(bx + wob, by), r, _stroke);
      _p.color = const Color(0xFFFFFFFF).withValues(alpha: 0.5 * vis);
      canvas.drawCircle(
        Offset(bx + wob - r * 0.35, by - r * 0.35),
        r * 0.3,
        _p,
      );
    }
    canvas.restore();

    // Bright meniscus line.
    _surface.reset();
    const steps = 28;
    for (var s = 0; s <= steps; s++) {
      final x = -halfAcross + 2 * halfAcross * s / steps;
      final y = surf(x, 0, 1, 1.7);
      if (s == 0) {
        _surface.moveTo(x, y);
      } else {
        _surface.lineTo(x, y);
      }
    }
    _stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.5 * vis);
    canvas.drawPath(_surface, _stroke);
    _stroke
      ..strokeWidth = 10
      ..color = BeejuPalette.waterBlue.withValues(alpha: 0.18 * vis);
    canvas.drawPath(_surface, _stroke);
    canvas.restore();
  }

  void _paintStream(Canvas canvas, Size size, double t, double vis) {
    // Water runs up to the spout (top edge) and leaves the screen.
    final w = size.width, h = size.height;
    final f = _flow.clamp(0.0, 1.0);
    final cx = w / 2 + math.sin(t * 2.1) * 6;
    final bottomY = h * (0.55 - 0.15 * f);
    final halfW = 10 + 26 * f;
    final path = Path()..moveTo(cx - halfW * 0.6, bottomY);
    const n = 16;
    for (var i = 0; i <= n; i++) {
      final y = bottomY - (bottomY + 20) * i / n;
      final wid = halfW * (0.6 + 0.4 * i / n);
      path.lineTo(cx - wid + math.sin(t * 9 + i * 0.9) * 3, y);
    }
    for (var i = n; i >= 0; i--) {
      final y = bottomY - (bottomY + 20) * i / n;
      final wid = halfW * (0.6 + 0.4 * i / n);
      path.lineTo(cx + wid + math.sin(t * 8 + i * 1.1) * 3, y);
    }
    path.close();
    final rect = Rect.fromLTWH(cx - halfW, -20, halfW * 2, bottomY + 20);
    _p.shader = Gradient.linear(
      rect.bottomCenter,
      rect.topCenter,
      [
        BeejuPalette.waterBlue.withValues(alpha: 0.0),
        BeejuPalette.waterBlue.withValues(alpha: 0.55 * f * vis),
        BeejuPalette.light(
          BeejuPalette.waterBlue,
          0.4,
        ).withValues(alpha: 0.8 * f * vis),
      ],
      [0, 0.35, 1],
    );
    canvas.drawPath(path, _p);
    _p.shader = null;
    // Moving streaks up the stream.
    _stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.55 * f * vis);
    for (var i = 0; i < 6; i++) {
      final y = bottomY - ((t * 420 + i * 97) % (bottomY + 40));
      final x = cx + math.sin(i * 2.3) * halfW * 0.5;
      canvas.drawLine(Offset(x, y), Offset(x, y - 18 - 10 * f), _stroke);
    }
    // Spout glow at the top edge.
    paintGlow(
      canvas,
      Offset(cx, 0),
      70 + 60 * f,
      BeejuPalette.waterBlue,
      strength: 0.7 * f * vis,
    );
  }

  void _updateAndPaintDrops(Canvas canvas, Size size, double dt, double vis) {
    final w = size.width;
    // Spawn droplets at the spout proportional to flow.
    if (_flow > 0.05 && !input.calm) {
      _spawnAcc += dt * 60 * _flow;
    } else if (_flow > 0.05) {
      _spawnAcc += dt * 22 * _flow;
    }
    while (_spawnAcc >= 1) {
      _spawnAcc -= 1;
      for (var i = 0; i < _maxDrops; i++) {
        if (_dlife[i] <= 0) {
          _dx[i] = w / 2 + (_rng.nextDouble() - 0.5) * 60 * (0.5 + _flow);
          _dy[i] = size.height * (0.25 + _rng.nextDouble() * 0.2);
          _dvx[i] = (_rng.nextDouble() - 0.5) * 220;
          _dvy[i] = -(500 + _rng.nextDouble() * 500) * (0.6 + _flow * 0.6);
          _dlife[i] = 1;
          break;
        }
      }
    }
    for (var i = 0; i < _maxDrops; i++) {
      if (_dlife[i] <= 0) continue;
      _dvy[i] += 300 * dt; // drag back slightly: arcs as they exit
      _dx[i] += _dvx[i] * dt;
      _dy[i] += _dvy[i] * dt;
      _dlife[i] -= dt * 1.2;
      if (_dy[i] < -30) _dlife[i] = 0;
      if (_dlife[i] <= 0) continue;
      final r = 3 + 4 * _dlife[i];
      final o = Offset(_dx[i], _dy[i]);
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.rotate(math.pi);
      _p.color = BeejuPalette.light(
        BeejuPalette.waterBlue,
        0.3,
      ).withValues(alpha: 0.85 * vis * _dlife[i].clamp(0.0, 1.0));
      canvas.drawPath(dropPath(Offset.zero, r * 1.4), _p);
      canvas.restore();
    }
  }

  void _paintGlass(
    Canvas canvas,
    Size size,
    RRect vessel,
    double t,
    double vis,
  ) {
    final w = size.width, h = size.height;
    // Glass rim.
    _stroke
      ..strokeWidth = 3
      ..color = BeejuPalette.mint.withValues(alpha: 0.35 * vis);
    canvas.drawRRect(vessel, _stroke);
    _stroke
      ..strokeWidth = 10
      ..color = BeejuPalette.waterBlue.withValues(alpha: 0.06 * vis);
    canvas.drawRRect(vessel.deflate(6), _stroke);
    // Long vertical reflections, drifting slightly.
    final shift = math.sin(t * 0.35) * 10;
    _p.shader = Gradient.linear(
      Offset(0, h * 0.1),
      Offset(0, h * 0.8),
      [
        const Color(0x00FFFFFF),
        Color.fromRGBO(255, 255, 255, 0.16 * vis),
        const Color(0x00FFFFFF),
      ],
      const [0, 0.5, 1],
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(26 + shift, h * 0.1, 10, h * 0.7),
        const Radius.circular(6),
      ),
      _p,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(44 + shift, h * 0.18, 4, h * 0.45),
        const Radius.circular(3),
      ),
      _p,
    );
    _p.shader = null;
    // Corner glint.
    final glint = 0.5 + 0.5 * math.sin(t * 1.3);
    _p.color = Color.fromRGBO(255, 255, 255, (0.25 + 0.35 * glint) * vis);
    canvas.save();
    canvas.translate(w - 46, 52);
    canvas.drawPath(sparklePath(7 + 3 * glint), _p);
    canvas.restore();
    // A few droplets clinging to the glass.
    if (_level > 0.05) {
      for (var i = 0; i < 5; i++) {
        final x = (i.isEven ? 22.0 : w - 26.0) + (i * 7 % 11);
        final y = h * (0.2 + i * 0.13) + math.sin(t * 0.4 + i) * 2;
        _p.color = BeejuPalette.light(
          BeejuPalette.waterBlue,
          0.5,
        ).withValues(alpha: 0.35 * vis);
        canvas.drawPath(dropPath(Offset(x, y), 5 + (i % 3) * 1.5), _p);
        _p.color = Color.fromRGBO(255, 255, 255, 0.6 * vis);
        canvas.drawCircle(Offset(x - 1.5, y - 1), 1.3, _p);
      }
    }
  }

  void _paintEmpty(Canvas canvas, Size size, double t, double vis) {
    final w = size.width, h = size.height;
    // Dry tide marks where the water used to be.
    for (var i = 0; i < 3; i++) {
      final y = h * (0.78 + i * 0.05);
      final path = Path()..moveTo(30, y);
      for (var x = 30.0; x <= w - 30; x += 20) {
        path.lineTo(x, y + math.sin(x * 0.05 + i) * 3);
      }
      _stroke
        ..strokeWidth = 2
        ..color = BeejuPalette.mint.withValues(alpha: 0.12 * vis);
      canvas.drawPath(path, _stroke);
    }
    // A last drop trembling at the bottom.
    final wob = Curves.easeInOut.transform((math.sin(t * 2) + 1) / 2);
    _p.color = BeejuPalette.waterBlue.withValues(alpha: 0.5 * vis);
    canvas.drawPath(dropPath(Offset(w / 2, h * 0.86 + wob * 3), 9), _p);
  }

  @override
  bool shouldRepaint(VesselPainter old) => old.input != input;
}
