import 'dart:math' as math;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/widgets.dart';

import '../../app_services.dart';
import '../clock.dart';
import '../painters/shapes.dart';
import '../theme.dart';

// =====================================================================
// Background: deep night forest with drifting pollen motes.
// =====================================================================

class ForestBackground extends StatelessWidget {
  const ForestBackground({super.key, this.tint, this.child});

  /// Optional colour wash (e.g. coral when hurt, gold when charging).
  final Color? tint;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context).settings;
    return ValueListenableBuilder<bool>(
      valueListenable: s.reducedStimulation,
      builder: (context, calm, _) => CustomPaint(
        painter: _ForestPainter(ClockScope.of(context), calm ? 12 : 34, tint),
        child: child ?? const SizedBox.expand(),
      ),
    );
  }
}

class _ForestPainter extends CustomPainter {
  _ForestPainter(this.clock, this.motes, this.tint) : super(repaint: clock);
  final FrameClock clock;
  final int motes;
  final Color? tint;

  final _mote = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            BeejuPalette.nightForest,
            Color.lerp(
              BeejuPalette.nightForest,
              BeejuPalette.forestGreen,
              0.55,
            )!,
            BeejuPalette.forestGreen,
          ],
          stops: const [0, 0.55, 1],
        ).createShader(rect),
    );
    // Canopy light pools.
    final t = clock.t;
    paintGlow(
      canvas,
      Offset(
        size.width * (0.25 + 0.05 * math.sin(t * 0.13)),
        size.height * 0.18,
      ),
      size.width * 0.75,
      BeejuPalette.mint,
      strength: 0.16,
    );
    paintGlow(
      canvas,
      Offset(
        size.width * 0.85,
        size.height * (0.72 + 0.03 * math.sin(t * 0.21)),
      ),
      size.width * 0.6,
      BeejuPalette.leafGreen,
      strength: 0.08,
    );
    if (tint != null) {
      canvas.drawRect(rect, Paint()..color = tint!);
    }
    // Pollen motes: deterministic drift from per-mote seeds (no allocation).
    for (var i = 0; i < motes; i++) {
      final seed = i * 12.9898;
      final fx = (math.sin(seed) * 43758.5453) % 1.0;
      final speed =
          0.012 + ((math.sin(seed * 1.7) * 9173.1) % 1.0).abs() * 0.02;
      final phase = (math.sin(seed * 2.3) * 1234.5) % 1.0;
      final y = 1.08 - ((t * speed + phase.abs()) % 1.16);
      final x = fx.abs() + 0.04 * math.sin(t * (0.3 + speed * 8) + seed);
      final r = 1.2 + 2.2 * ((math.sin(seed * 3.1) * 777.7) % 1.0).abs();
      final twinkle = 0.35 + 0.35 * math.sin(t * 1.7 + seed);
      final c = Offset(x * size.width, y * size.height);
      _mote.color = BeejuPalette.goldenLife.withValues(alpha: 0.12 * twinkle);
      canvas.drawCircle(c, r * 3.2, _mote);
      _mote.color = BeejuPalette.warmCream.withValues(alpha: 0.55 * twinkle);
      canvas.drawCircle(c, r, _mote);
    }
    // Vignette.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          radius: 1.0,
          colors: const [Color(0x00000000), Color(0x66000000)],
          stops: const [0.6, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_ForestPainter old) =>
      old.motes != motes || old.tint != tint;
}

// =====================================================================
// Tactile: squash-and-stretch press + local light haptic.
// =====================================================================

class Tactile extends StatefulWidget {
  const Tactile({
    super.key,
    required this.child,
    this.onTap,
    this.onPressStart,
    this.onPressEnd,
    this.haptic = true,
    this.pressedScale = 0.9,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onPressStart;

  /// Called on release *and* cancel.
  final VoidCallback? onPressEnd;
  final bool haptic;
  final double pressedScale;
  final bool enabled;

  @override
  State<Tactile> createState() => _TactileState();
}

class _TactileState extends State<Tactile> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 90),
    reverseDuration: const Duration(milliseconds: 380),
  );
  late final _curve = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOut,
    reverseCurve: Curves.elasticIn,
  );
  int? _pointer;

  @override
  void dispose() {
    _curve.dispose();
    if (_pointer != null) widget.onPressEnd?.call();
    _c.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    if (!widget.enabled || _pointer != null) return;
    _pointer = e.pointer;
    _c.forward();
    if (widget.haptic) AppServices.of(context).haptics.tap();
    widget.onPressStart?.call();
  }

  void _up(PointerEvent e, {required bool cancelled}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _c.reverse();
    widget.onPressEnd?.call();
    if (!cancelled) {
      final box = context.findRenderObject() as RenderBox?;
      final inside =
          box != null &&
          (Offset.zero & box.size).contains(box.globalToLocal(e.position));
      if (inside) widget.onTap?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerUp: (e) => _up(e, cancelled: false),
      onPointerCancel: (e) => _up(e, cancelled: true),
      child: AnimatedBuilder(
        animation: _curve,
        builder: (context, child) {
          // Squash on press, elastic overshoot on release.
          final v = _curve.value;
          final sx = 1 - (1 - widget.pressedScale) * v;
          final sy = 1 - (1 - widget.pressedScale) * v * 1.25;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(sx, sy, 1),
            child: child,
          );
        },
        child: Opacity(opacity: widget.enabled ? 1 : 0.45, child: widget.child),
      ),
    );
  }
}

// =====================================================================
// Organic pill button.
// =====================================================================

class OrganicButton extends StatelessWidget {
  const OrganicButton({
    super.key,
    required this.label,
    this.onTap,
    this.onPressStart,
    this.onPressEnd,
    this.color = BeejuPalette.goldenLife,
    this.textColor = BeejuPalette.nightForest,
    this.width = 260,
    this.height = 68,
    this.seed = 0,
    this.glyph,
    this.enabled = true,
  });

  final String label;
  final VoidCallback? onTap;
  final VoidCallback? onPressStart;
  final VoidCallback? onPressEnd;
  final Color color;
  final Color textColor;
  final double width;
  final double height;
  final double seed;
  final ActionKind? glyph;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Tactile(
      onTap: onTap,
      onPressStart: onPressStart,
      onPressEnd: onPressEnd,
      enabled: enabled,
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: _PillPainter(ClockScope.of(context), color, seed),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (glyph != null) ...[
                    CustomPaint(
                      size: Size.square(height * 0.42),
                      painter: _GlyphPainter(glyph!, textColor),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Text(
                    label,
                    style: BeejuText.label.copyWith(
                      color: textColor,
                      fontSize: height * 0.27,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PillPainter extends CustomPainter {
  _PillPainter(this.clock, this.color, this.seed) : super(repaint: clock);
  final FrameClock clock;
  final Color color;
  final double seed;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(4);
    final rr = organicRRect(r, t: clock.t, seed: seed);
    // Soft drop shadow.
    canvas.drawRRect(
      rr.shift(const Offset(0, 5)),
      Paint()..color = const Color(0x40000000),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            BeejuPalette.light(color, 0.28),
            color,
            BeejuPalette.ink(color, 0.18),
          ],
        ).createShader(r),
    );
    // Clay sheen.
    final sheen = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        r.left + r.width * 0.12,
        r.top + 5,
        r.width * 0.5,
        r.height * 0.22,
      ),
      Radius.circular(r.height * 0.2),
    );
    canvas.drawRRect(sheen, Paint()..color = const Color(0x44FFFFFF));
    canvas.drawRRect(
      rr,
      Paint()
        ..color = BeejuPalette.ink(color, 0.3).withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
  }

  @override
  bool shouldRepaint(_PillPainter old) => old.color != color;
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.kind, this.color);
  final ActionKind kind;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    paintActionGlyph(canvas, kind, size.shortestSide, color);
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.kind != kind || old.color != color;
}

/// A quieter text-only button for secondary choices.
class GhostButton extends StatelessWidget {
  const GhostButton({super.key, required this.label, this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tactile(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: const Color(0x66FFF5DA), width: 2),
          color: const Color(0x14FFF5DA),
        ),
        child: Text(label, style: BeejuText.label),
      ),
    );
  }
}

// =====================================================================
// Beeju character view (shared rig).
// =====================================================================

class BeejuView extends StatefulWidget {
  const BeejuView({
    super.key,
    this.state,
    this.scale = 1.6,
    this.health = 1,
    this.awaken = 1,
    this.repeatSeconds,
  });

  /// Re-trigger [state] every this many seconds (e.g. a recurring wave).
  final double? repeatSeconds;

  /// One-shot / holding state to play (null = automatic idle).
  final BeejuState? state;
  final double scale;
  final double health;
  final double awaken;

  @override
  State<BeejuView> createState() => _BeejuViewState();
}

class _BeejuViewState extends State<BeejuView> {
  final rig = BeejuRig();

  @override
  void initState() {
    super.initState();
    _apply();
  }

  @override
  void didUpdateWidget(BeejuView old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) _apply();
  }

  void _apply() {
    rig.health = widget.health;
    rig.awaken = widget.awaken;
    final s = widget.state;
    if (s != null) rig.play(s);
  }

  @override
  Widget build(BuildContext context) {
    final h = BeejuRig.height * widget.scale;
    return SizedBox(
      width: h * 1.2,
      height: h * 1.25,
      child: CustomPaint(
        painter: _RigPainter(
          ClockScope.of(context),
          rig,
          widget.scale,
          widget.state,
          widget.repeatSeconds,
        ),
      ),
    );
  }
}

class _RigPainter extends CustomPainter {
  _RigPainter(this.clock, this.rig, this.scale, this.state, this.repeat)
    : super(repaint: clock);
  final FrameClock clock;
  final BeejuRig rig;
  final double scale;
  final BeejuState? state;
  final double? repeat;
  double _lastT = -1;
  double _sinceReplay = 0;

  @override
  void paint(Canvas canvas, Size size) {
    final dt = _lastT < 0 ? 1 / 60 : (clock.t - _lastT).clamp(0.0, 0.1);
    _lastT = clock.t;
    final r = repeat;
    if (r != null && state != null) {
      _sinceReplay += dt;
      if (_sinceReplay >= r) {
        _sinceReplay = 0;
        rig.play(state!);
      }
    }
    rig.update(dt);
    canvas.save();
    canvas.translate(size.width / 2, size.height * 0.92);
    rig.render(canvas, scale: scale);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RigPainter old) => old.rig != rig || old.scale != scale;
}

// =====================================================================
// Seed orb: glowing seed with heartbeat rings.
// =====================================================================

/// Drives a [SeedOrb]. All fields may be changed per frame by the owner.
class SeedOrbState extends ChangeNotifier {
  double glow = 0.6; // 0..1
  double bpm = 54;
  double crack = 0;
  double burst = 0; // 0..1 one-shot burst progress (0 = none)
  bool calm = false;
  void changed() => notifyListeners();
}

class SeedOrb extends StatelessWidget {
  const SeedOrb({
    super.key,
    required this.orb,
    this.size = 220,
    this.heart = false,
  });
  final SeedOrbState orb;
  final double size;

  /// Paint Beeju's heart instead of the seed.
  final bool heart;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size * 1.8,
    child: CustomPaint(
      painter: _SeedOrbPainter(
        Listenable.merge([ClockScope.of(context), orb]),
        ClockScope.of(context),
        orb,
        size,
        heart,
      ),
    ),
  );
}

class _SeedOrbPainter extends CustomPainter {
  _SeedOrbPainter(
    Listenable repaint,
    this.clock,
    this.orb,
    this.size,
    this.heart,
  ) : super(repaint: repaint);
  final FrameClock clock;
  final SeedOrbState orb;
  final double size;
  final bool heart;

  // Heartbeat phase accumulates so bpm changes don't jump.
  double _phase = 0;
  double _lastT = -1;
  final _ring = Paint()..style = PaintingStyle.stroke;

  @override
  void paint(Canvas canvas, Size sz) {
    final t = clock.t;
    final dt = _lastT < 0 ? 0.0 : (t - _lastT).clamp(0.0, 0.1);
    _lastT = t;
    _phase += dt * orb.bpm / 60;
    final p = _phase % 1.0;
    // Lub-dub envelope.
    double beat(double x, double at, double w) =>
        math.exp(-math.pow((x - at) / w, 2).toDouble());
    final pulse = beat(p, 0.08, 0.05) + 0.6 * beat(p, 0.26, 0.05);

    final c = sz.center(Offset.zero);
    final g = orb.glow.clamp(0.0, 1.0);
    paintGlow(
      canvas,
      c,
      size * (0.7 + 0.5 * g + 0.12 * pulse),
      BeejuPalette.goldenLife,
      strength: 0.35 + 0.65 * g,
    );
    // Expanding heartbeat rings.
    final rings = orb.calm ? 2 : 3;
    for (var i = 0; i < rings; i++) {
      final rp = ((_phase + i / rings) % 1.0);
      final r = size * (0.32 + rp * (0.45 + 0.35 * g));
      _ring
        ..strokeWidth = 3 * (1 - rp) + 0.5
        ..color = BeejuPalette.goldenLife.withValues(
          alpha: (1 - rp) * (0.2 + 0.5 * g),
        );
      canvas.drawCircle(c, r, _ring);
    }
    canvas.save();
    canvas.translate(c.dx, c.dy + math.sin(t * 1.4) * 4);
    final sc = 1 + 0.06 * pulse * (0.4 + g);
    canvas.scale(sc);
    if (heart) {
      ItemArt.paintHeart(canvas, size, pulse: pulse.clamp(0.0, 1.0), t: t);
    } else {
      ItemArt.paintSeed(canvas, size, glow: g, crack: orb.crack, t: t);
    }
    canvas.restore();

    // Burst: golden particles flying out.
    final b = orb.burst;
    if (b > 0 && b < 1) {
      final n = orb.calm ? 14 : 30;
      final paint = Paint();
      for (var i = 0; i < n; i++) {
        final a = i / n * math.pi * 2 + i * 0.37;
        final sp = 0.6 + ((i * 7) % 5) / 5;
        final d = Curves.easeOutCubic.transform(b) * size * 1.1 * sp;
        final o = c + Offset(math.cos(a), math.sin(a)) * d;
        paint.color =
            (i.isEven ? BeejuPalette.goldenLife : BeejuPalette.leafGreen)
                .withValues(alpha: 1 - b);
        canvas.drawCircle(o, 5 * (1 - b) + 1.5, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_SeedOrbPainter old) =>
      old.orb != orb || old.size != size || old.heart != heart;
}

/// Centred column of prompt text with a soft glow.
class PromptText extends StatelessWidget {
  const PromptText(this.text, {super.key, this.style = BeejuText.prompt});
  final String text;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: style.copyWith(shadows: kTextGlow),
  );
}
