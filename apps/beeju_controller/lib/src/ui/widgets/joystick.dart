import 'dart:math' as math;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/widgets.dart';

import '../../input/joystick_math.dart';
import '../clock.dart';
import '../painters/shapes.dart';

/// Floating, thumb-relative joystick filling its parent. The base appears
/// where the thumb lands; the knob is elastic, soft-clamped and springs
/// back on release. Reports a normalised vector via [onChanged] and a
/// zero vector on release / cancel / dispose.
class FloatingJoystick extends StatefulWidget {
  const FloatingJoystick({
    super.key,
    required this.onChanged,
    this.onActive,
    this.enabled = true,
  });

  final void Function(Offset v) onChanged;
  final ValueChanged<bool>? onActive;
  final bool enabled;

  @override
  State<FloatingJoystick> createState() => _FloatingJoystickState();
}

class _JoyModel extends ChangeNotifier {
  bool active = false;
  Offset base = Offset.zero;
  Offset thumb = Offset.zero;
  Offset knobTarget = Offset.zero;
  Offset knob = Offset.zero; // visual (spring)
  Offset knobVel = Offset.zero;
  Offset vector = Offset.zero;
  double activeAmt = 0; // 0..1 fade
  void changed() => notifyListeners();
}

class _FloatingJoystickState extends State<FloatingJoystick> {
  final m = _JoyModel();
  int? _pointer;

  @override
  void dispose() {
    if (_pointer != null) widget.onChanged(Offset.zero);
    m.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(FloatingJoystick old) {
    super.didUpdateWidget(old);
    if (!widget.enabled && _pointer != null) _end();
  }

  void _down(PointerDownEvent e) {
    if (!widget.enabled || _pointer != null) return;
    _pointer = e.pointer;
    m
      ..active = true
      ..base = e.localPosition
      ..thumb = e.localPosition
      ..knobTarget = Offset.zero
      ..knob = Offset.zero
      ..knobVel = Offset.zero
      ..vector = Offset.zero;
    widget.onActive?.call(true);
    m.changed();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    m.thumb = e.localPosition;
    m.base = JoystickMath.followBase(m.base, m.thumb);
    final delta = m.thumb - m.base;
    m.knobTarget = JoystickMath.knobOffset(delta);
    m.knob = m.knobTarget;
    m.vector = JoystickMath.vector(delta);
    widget.onChanged(m.vector);
    m.changed();
  }

  void _end() {
    _pointer = null;
    m
      ..active = false
      ..knobTarget = Offset.zero
      ..vector = Offset.zero;
    widget.onChanged(Offset.zero);
    widget.onActive?.call(false);
    m.changed();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: (e) {
        if (e.pointer == _pointer) _end();
      },
      onPointerCancel: (e) {
        if (e.pointer == _pointer) _end();
      },
      child: CustomPaint(
        painter: _JoyPainter(ClockScope.of(context), m),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _JoyPainter extends CustomPainter {
  _JoyPainter(this.clock, this.m)
    : super(repaint: Listenable.merge([clock, m]));
  final FrameClock clock;
  final _JoyModel m;
  double _lastT = -1;

  final _ringPaint = Paint()..style = PaintingStyle.stroke;
  final _fill = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.t;
    final dt = _lastT < 0 ? 1 / 60 : (t - _lastT).clamp(0.0, 0.05);
    _lastT = t;
    // Fade + spring return.
    m.activeAmt +=
        ((m.active ? 1 : 0) - m.activeAmt) *
        (dt * (m.active ? 18 : 5)).clamp(0, 1);
    if (!m.active) {
      const k = 420.0, c = 22.0;
      final acc = (m.knobTarget - m.knob) * k - m.knobVel * c;
      m.knobVel += acc * dt;
      m.knob += m.knobVel * dt;
    }

    final idleBase = Offset(size.width * 0.38, size.height * 0.55);
    final a = m.activeAmt;
    final base = Offset.lerp(idleBase, m.base, a.clamp(0.0, 1.0))!;
    const R = JoystickMath.maxRadius;

    if (a < 0.98) {
      // Idle hint: breathing ghost ring + four chevrons.
      final breathe = 0.5 + 0.5 * math.sin(t * 2);
      _ringPaint
        ..strokeWidth = 2
        ..color = BeejuPalette.warmCream.withValues(
          alpha: (0.14 + 0.1 * breathe) * (1 - a),
        );
      canvas.drawCircle(idleBase, R, _ringPaint);
      _fill.color = BeejuPalette.warmCream.withValues(alpha: 0.12 * (1 - a));
      canvas.drawCircle(idleBase, R * 0.42, _fill);
      for (var i = 0; i < 4; i++) {
        final ang = i * math.pi / 2;
        final dir = Offset(math.cos(ang), math.sin(ang));
        final p = idleBase + dir * (R * 0.72 + breathe * 4);
        final side = Offset(-dir.dy, dir.dx);
        final path = Path()
          ..moveTo((p - dir * 6 + side * 7).dx, (p - dir * 6 + side * 7).dy)
          ..lineTo(p.dx, p.dy)
          ..lineTo((p - dir * 6 - side * 7).dx, (p - dir * 6 - side * 7).dy);
        canvas.drawPath(
          path,
          _ringPaint
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round
            ..color = BeejuPalette.warmCream.withValues(alpha: 0.3 * (1 - a)),
        );
      }
    }
    if (a <= 0.01 && m.knob.distance < 0.5) return;

    final mag = m.vector.distance;
    // Base: radial glow + organic rim.
    paintGlow(
      canvas,
      base,
      R * (1.5 + 0.4 * mag),
      BeejuPalette.mint,
      strength: 0.4 * a,
    );
    final rim = blobPath(base, R, R, t: t * 1.5, seed: 1.3, wobble: 0.025);
    canvas.drawPath(
      rim,
      _fill..color = BeejuPalette.nightForest.withValues(alpha: 0.45 * a),
    );
    canvas.drawPath(
      rim,
      _ringPaint
        ..strokeWidth = 2.5
        ..color = BeejuPalette.mint.withValues(alpha: 0.55 * a),
    );
    // Dead-zone dot.
    canvas.drawCircle(
      base,
      R * JoystickMath.deadZone,
      _fill..color = BeejuPalette.warmCream.withValues(alpha: 0.18 * a),
    );

    // Direction indicator: arc on the rim, brighter with intensity.
    if (mag > 0) {
      final ang = math.atan2(m.vector.dy, m.vector.dx);
      final sweep = 0.5 + 0.7 * mag;
      canvas.drawArc(
        Rect.fromCircle(center: base, radius: R + 6),
        ang - sweep / 2,
        sweep,
        false,
        _ringPaint
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..color = BeejuPalette.goldenLife.withValues(
            alpha: (0.4 + 0.6 * mag) * a,
          ),
      );
    }

    // Knob: glossy clay seed-ball.
    final kc = base + m.knob;
    const kr = 34.0;
    paintGlow(
      canvas,
      kc,
      kr * 2.2,
      BeejuPalette.goldenLife,
      strength: 0.3 + 0.5 * mag,
    );
    canvas.drawCircle(
      kc + const Offset(0, 5),
      kr,
      _fill..color = const Color(0x40000000),
    );
    _fill.shader = RadialGradient(
      center: const Alignment(-0.35, -0.4),
      colors: [
        BeejuPalette.light(BeejuPalette.goldenLife, 0.45),
        BeejuPalette.goldenLife,
        BeejuPalette.ink(BeejuPalette.goldenLife, 0.25),
      ],
      stops: const [0, 0.55, 1],
    ).createShader(Rect.fromCircle(center: kc, radius: kr));
    canvas.drawCircle(kc, kr, _fill);
    _fill.shader = null;
    canvas.drawOval(
      Rect.fromCenter(
        center: kc + const Offset(-9, -12),
        width: 18,
        height: 10,
      ),
      _fill..color = const Color(0x77FFFFFF),
    );
  }

  @override
  bool shouldRepaint(_JoyPainter old) => old.m != m;
}
