import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/widgets.dart';

import '../../app_services.dart';
import '../clock.dart';
import '../painters/shapes.dart';
import '../theme.dart';
import 'common.dart';
import 'hud.dart';

/// The contextual ACTION button: one large organic blob whose glyph and
/// label morph with [StateMsg.action]; collapses when there is nothing to do.
///
/// Every press sends `ActionMsg(primary)`. For [ActionKind.repair] the press
/// is additionally bracketed by `HoldMsg(repair)` start/end (long-press
/// repair).
class ActionButton extends StatelessWidget {
  const ActionButton({super.key, this.size = 132});
  final double size;

  @override
  Widget build(BuildContext context) {
    final session = AppServices.of(context).session;
    return ValueListenableBuilder<ActionKind>(
      valueListenable: session.action,
      builder: (context, kind, _) {
        final visible = kind != ActionKind.none;
        return IgnorePointer(
          ignoring: !visible,
          child: AnimatedScale(
            scale: visible ? 1 : 0.2,
            duration: Duration(milliseconds: visible ? 520 : 200),
            curve: visible ? Curves.elasticOut : Curves.easeIn,
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: const Duration(milliseconds: 160),
              child: Tactile(
                pressedScale: 0.86,
                onPressStart: () {
                  session.sendAction(ControllerAction.primary);
                  if (kind == ActionKind.repair) {
                    session.hold(HoldTarget.repair, down: true);
                  }
                },
                onPressEnd: () => session.hold(HoldTarget.repair, down: false),
                child: SizedBox.square(
                  dimension: size,
                  child: CustomPaint(
                    painter: _BlobPainter(
                      ClockScope.of(context),
                      _colorFor(kind),
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      transitionBuilder: (child, a) => ScaleTransition(
                        scale: CurvedAnimation(
                          parent: a,
                          curve: Curves.easeOutBack,
                        ),
                        child: FadeTransition(opacity: a, child: child),
                      ),
                      child: Column(
                        key: ValueKey(kind),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GlyphIcon(kind, size: size * 0.34),
                          const SizedBox(height: 4),
                          Text(
                            kind.label.toUpperCase(),
                            textAlign: TextAlign.center,
                            style: BeejuText.label.copyWith(
                              color: BeejuPalette.nightForest,
                              fontSize: size * 0.105,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  static Color _colorFor(ActionKind k) => switch (k) {
    ActionKind.fillWater || ActionKind.burst => BeejuPalette.waterBlue,
    ActionKind.takeSeed || ActionKind.release => BeejuPalette.goldenLife,
    ActionKind.clear || ActionKind.repair => BeejuPalette.leafGreen,
    ActionKind.protect => BeejuPalette.mint,
    _ => BeejuPalette.goldenLife,
  };
}

/// Smaller round "Shield" power button for the boss phase.
class PowerButton extends StatelessWidget {
  const PowerButton({super.key, this.size = 84});
  final double size;
  @override
  Widget build(BuildContext context) {
    final session = AppServices.of(context).session;
    return Tactile(
      onPressStart: () => session.sendAction(ControllerAction.power),
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _BlobPainter(
            ClockScope.of(context),
            BeejuPalette.mint,
            seed: 2.2,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GlyphIcon(ActionKind.protect, size: size * 0.36),
              Text(
                'SHIELD',
                style: BeejuText.small.copyWith(
                  color: BeejuPalette.nightForest,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BlobPainter extends CustomPainter {
  _BlobPainter(this.clock, this.color, {this.seed = 0.7})
    : super(repaint: clock);
  final FrameClock clock;
  final Color color;
  final double seed;
  final _p = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 6;
    final t = clock.t;
    paintGlow(canvas, c, r * 1.5, color, strength: 0.45);
    final blob = blobPath(c, r, r * 0.96, t: t, seed: seed, wobble: 0.045);
    canvas.drawPath(
      blob.shift(const Offset(0, 6)),
      _p..color = const Color(0x44000000),
    );
    _p.shader = RadialGradient(
      center: const Alignment(-0.35, -0.45),
      colors: [
        BeejuPalette.light(color, 0.45),
        color,
        BeejuPalette.ink(color, 0.22),
      ],
      stops: const [0, 0.55, 1],
    ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawPath(blob, _p);
    _p.shader = null;
    canvas.drawOval(
      Rect.fromCenter(
        center: c + Offset(-r * 0.32, -r * 0.48),
        width: r * 0.6,
        height: r * 0.24,
      ),
      _p..color = const Color(0x55FFFFFF),
    );
    canvas.drawPath(
      blob,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = BeejuPalette.ink(color, 0.35).withValues(alpha: 0.6),
    );
  }

  @override
  bool shouldRepaint(_BlobPainter old) => old.color != color;
}
