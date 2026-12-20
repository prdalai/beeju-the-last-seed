import 'dart:async';
import 'dart:math' as math;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/widgets.dart';

import '../../app_services.dart';
import '../../net/controller_session.dart';
import '../clock.dart';
import '../painters/shapes.dart';
import '../theme.dart';
import 'common.dart';

/// Minimal top strip: health leaf, timer, score. Painted; repaints with
/// [StateMsg] changes only (no widget rebuilds).
class HudStrip extends StatelessWidget {
  const HudStrip({super.key, this.onSettings});
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context).session;
    return SizedBox(
      height: 54,
      child: Row(
        children: [
          Expanded(
            child: CustomPaint(
              painter: _HudPainter(ClockScope.of(context), s.state),
              child: const SizedBox.expand(),
            ),
          ),
          if (onSettings != null) GearButton(onTap: onSettings!),
        ],
      ),
    );
  }
}

class _HudPainter extends CustomPainter {
  _HudPainter(this.clock, this.state)
    : super(repaint: Listenable.merge([state, clock]));
  final FrameClock clock;
  final ValueNotifier<StateMsg> state;

  final _p = Paint();
  double _shownHealth = 1;
  int _shownScore = 0;
  double _lastT = -1;

  @override
  void paint(Canvas canvas, Size size) {
    final st = state.value;
    final t = clock.t;
    final dt = _lastT < 0 ? 0.0 : (t - _lastT).clamp(0.0, 0.1);
    _lastT = t;
    _shownHealth += (st.health - _shownHealth) * (dt * 6).clamp(0.0, 1.0);
    if (_shownScore != st.score) {
      final d = st.score - _shownScore;
      final step = math.max(1, (d.abs() * dt * 8).round());
      _shownScore += d.sign * math.min(step, d.abs());
    }
    if (st.phase == 0) return;
    final cy = size.height / 2;

    // Health leaf: fills from the stem; colour lerps coral -> leaf green.
    final hp = _shownHealth.clamp(0.0, 1.0);
    final leafC = hp > 0.5
        ? Color.lerp(
            BeejuPalette.goldenLife,
            BeejuPalette.leafGreen,
            (hp - 0.5) * 2,
          )!
        : Color.lerp(
            BeejuPalette.dangerCoral,
            BeejuPalette.goldenLife,
            hp * 2,
          )!;
    final low = hp < 0.3;
    final throb = low ? 1 + 0.08 * math.sin(t * 9) : 1.0;
    canvas.save();
    canvas.translate(30, cy);
    canvas.scale(throb);
    canvas.rotate(-0.5);
    final leaf = Path()
      ..moveTo(-16, 0)
      ..quadraticBezierTo(0, -15, 16, 0)
      ..quadraticBezierTo(0, 15, -16, 0)
      ..close();
    _p.color = const Color(0x33FFF5DA);
    canvas.drawPath(leaf, _p);
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(-16, -16, -16 + 32 * hp, 16));
    _p.color = leafC;
    canvas.drawPath(leaf, _p);
    canvas.restore();
    canvas.drawLine(
      const Offset(-16, 0),
      const Offset(12, 0),
      _p
        ..color = BeejuPalette.ink(leafC, 0.4)
        ..strokeWidth = 1.6,
    );
    canvas.restore();
    _text(
      canvas,
      '${(hp * 100).round()}',
      Offset(52, cy),
      BeejuText.hud.copyWith(fontSize: 15, color: leafC),
      alignLeft: true,
    );

    // Timer (centre).
    final tl = st.timeLeft.clamp(0, 999).toDouble();
    final secs = tl.ceil();
    final timer = '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}';
    final hurry = tl <= 15 && tl > 0;
    _text(
      canvas,
      timer,
      Offset(size.width / 2, cy),
      BeejuText.hud.copyWith(
        fontSize: hurry ? 22 + math.sin(t * 8).abs() * 2 : 22,
        color: hurry ? BeejuPalette.dangerCoral : BeejuPalette.warmCream,
      ),
    );

    // Score (right) with a combo badge.
    _text(
      canvas,
      '$_shownScore',
      Offset(size.width - 14, cy),
      BeejuText.hud,
      alignRight: true,
    );
    if (st.combo > 1) {
      _text(
        canvas,
        'x${st.combo}',
        Offset(size.width - 14, cy + 18),
        BeejuText.small.copyWith(color: BeejuPalette.goldenLife),
        alignRight: true,
      );
    }
  }

  void _text(
    Canvas c,
    String s,
    Offset at,
    TextStyle style, {
    bool alignRight = false,
    bool alignLeft = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = alignRight
        ? at.dx - tp.width
        : (alignLeft ? at.dx : at.dx - tp.width / 2);
    tp.paint(c, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(_HudPainter old) => old.state != state;
}

/// Small painted gear for the settings sheet.
class GearButton extends StatelessWidget {
  const GearButton({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tactile(
    onTap: onTap,
    child: SizedBox.square(
      dimension: 48,
      child: CustomPaint(painter: _GearPainter()),
    ),
  );
}

class _GearPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final p = Paint()..color = const Color(0x99FFF5DA);
    final path = Path();
    const teeth = 8;
    for (var i = 0; i < teeth * 2; i++) {
      final a = i * math.pi / teeth;
      final r = i.isEven ? 13.0 : 10.0;
      final o = c + Offset(math.cos(a), math.sin(a)) * r;
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    path.close();
    canvas.drawPath(path, p);
    canvas.drawCircle(c, 4.5, Paint()..color = BeejuPalette.nightForest);
  }

  @override
  bool shouldRepaint(_GearPainter old) => false;
}

/// Tiny connection-quality corner: a dot + RTT; full stats when enabled.
class DiagnosticsCorner extends StatelessWidget {
  const DiagnosticsCorner({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = AppServices.of(context);
    return IgnorePointer(
      child: ValueListenableBuilder<bool>(
        valueListenable: svc.settings.showDiagnostics,
        builder: (context, full, _) => ListenableBuilder(
          listenable: svc.session.stats,
          builder: (context, _) {
            final st = svc.session.stats;
            final rtt = st.rttMs;
            final color = rtt < 0
                ? const Color(0x66FFF5DA)
                : rtt < 60
                ? BeejuPalette.leafGreen
                : rtt < 150
                ? BeejuPalette.goldenLife
                : BeejuPalette.dangerCoral;
            final text = rtt < 0 ? '--' : '${rtt.round()} ms';
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  full
                      ? '$text  out ${st.outPerSec}/s  in ${st.inPerSec}/s  seq ${svc.session.composer.lastSeq}'
                      : text,
                  style: BeejuText.small.copyWith(fontSize: 10),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Floating feedback text ("+50 Watered") that rises and fades.
class FeedbackToast extends StatefulWidget {
  const FeedbackToast({super.key});
  @override
  State<FeedbackToast> createState() => _FeedbackToastState();
}

class _FeedbackToastState extends State<FeedbackToast>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  String _text = '';
  Color _color = BeejuPalette.warmCream;
  StreamSubscription<FeedbackMsg>? _sub;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sub != null) return;
    final s = AppServices.of(context).session;
    _sub = s.feedback.listen((f) {
      if (!mounted || f.text.isEmpty) return;
      setState(() {
        _text = f.text;
        _color = switch (f.kind) {
          FeedbackKind.wrong ||
          FeedbackKind.hurt ||
          FeedbackKind.waterEmpty => BeejuPalette.dangerCoral,
          FeedbackKind.combo || FeedbackKind.grown => BeejuPalette.goldenLife,
          FeedbackKind.watered => BeejuPalette.waterBlue,
          _ => BeejuPalette.leafGreen,
        };
      });
      _c.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          if (_c.value == 0 || _c.value == 1) return const SizedBox.shrink();
          final v = _c.value;
          final opacity = v < 0.15
              ? v / 0.15
              : (1 - (v - 0.6).clamp(0, 0.4) / 0.4);
          return Transform.translate(
            offset: Offset(0, -30 * v),
            child: Transform.scale(
              scale:
                  0.8 + 0.2 * Curves.elasticOut.transform((v * 3).clamp(0, 1)),
              child: Opacity(
                opacity: opacity.clamp(0.0, 1.0),
                child: Text(
                  _text,
                  textAlign: TextAlign.center,
                  style: BeejuText.headline.copyWith(
                    color: _color,
                    shadows: kTextGlow,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Brief phase title banner from [PhaseMsg].
class PhaseBanner extends StatefulWidget {
  const PhaseBanner({super.key});
  @override
  State<PhaseBanner> createState() => _PhaseBannerState();
}

class _PhaseBannerState extends State<PhaseBanner>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  ControllerSession? _s;

  void _on() {
    if (_s?.phaseTitle.value != null) _c.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_s != null) return;
    _s = AppServices.of(context).session..phaseTitle.addListener(_on);
  }

  @override
  void dispose() {
    _s?.phaseTitle.removeListener(_on);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final v = _c.value;
          final p = _s?.phaseTitle.value;
          if (p == null || v == 0 || v == 1) return const SizedBox.shrink();
          final o = v < 0.15 ? v / 0.15 : (v > 0.8 ? (1 - v) / 0.2 : 1.0);
          return Opacity(
            opacity: o,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'CHAPTER ${p.index}',
                  style: BeejuText.small.copyWith(
                    color: BeejuPalette.goldenLife,
                    letterSpacing: 4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  p.title,
                  textAlign: TextAlign.center,
                  style: BeejuText.headline.copyWith(shadows: kTextGlow),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Paints a single glyph (used by the action button).
class GlyphIcon extends StatelessWidget {
  const GlyphIcon(
    this.kind, {
    super.key,
    this.size = 40,
    this.color = BeejuPalette.nightForest,
  });
  final ActionKind kind;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _Glyph(kind, color));
}

class _Glyph extends CustomPainter {
  _Glyph(this.kind, this.color);
  final ActionKind kind;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    paintActionGlyph(canvas, kind, size.shortestSide, color);
  }

  @override
  bool shouldRepaint(_Glyph old) => old.kind != kind || old.color != color;
}
