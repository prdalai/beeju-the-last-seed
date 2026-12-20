import 'dart:math' as math;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../debug/dev_panels.dart';
import '../game/beeju_game.dart';
import '../theme/beeju_theme.dart';
import 'hud_model.dart';
import 'hud_painters.dart';
import 'report_card.dart';

/// Everything drawn above the game canvas. Rebuilds at the HUD publish rate
/// (~20 Hz), never per game frame.
class HudLayer extends StatelessWidget {
  const HudLayer({super.key, required this.game});
  final BeejuGame game;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<HudSnapshot>(
      valueListenable: game.hud,
      builder: (context, h, _) {
        final size = MediaQuery.sizeOf(context);
        final u = (size.shortestSide / 900).clamp(0.6, 2.0); // UI scale
        final pad = EdgeInsets.symmetric(horizontal: 28 * u, vertical: 22 * u);
        return Stack(
          fit: StackFit.expand,
          children: [
            if (h.stage == Stage.intro) _IntroText(h: h, u: u),
            if (h.stage == Stage.title ||
                (h.stage == Stage.intro && h.logoReveal > 0))
              _TitleScreen(h: h, u: u),
            if (h.stage == Stage.awakening) _AwakeningPrompt(h: h, u: u),
            if (h.stage == Stage.playing) ...[
              Padding(
                padding: pad,
                child: _PlayHud(h: h, u: u, game: game),
              ),
              _BannerView(game: game, u: u),
              if (h.paused || h.controllerLost) _PausePanel(h: h, u: u),
            ],
            if (h.stage == Stage.ending && h.endingAlpha > 0)
              _EndingLine(h: h, u: u),
            if (h.stage == Stage.report) ReportCardOverlay(game: game, u: u),
            if (h.stage == Stage.gameOver) _GameOverPanel(u: u),
            ValueListenableBuilder<String?>(
              valueListenable: game.devPanel,
              builder: (_, panel, _) => panel == null
                  ? const SizedBox.shrink()
                  : DevPanel(game: game, panel: panel),
            ),
          ],
        );
      },
    );
  }
}

// ----------------------------------------------------------------------

class _IntroText extends StatelessWidget {
  const _IntroText({required this.h, required this.u});
  final HudSnapshot h;
  final double u;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: const Alignment(0, -0.45),
      child: Opacity(
        opacity: h.introLineAlpha.clamp(0.0, 1.0),
        child: Text(
          h.introLine,
          textAlign: TextAlign.center,
          style: BeejuType.label(
            40 * u,
            weight: FontWeight.w500,
            color: BeejuPalette.warmCream,
          ).copyWith(fontStyle: FontStyle.italic, letterSpacing: 1.2),
        ),
      ),
    );
  }
}

class _TitleScreen extends StatelessWidget {
  const _TitleScreen({required this.h, required this.u});
  final HudSnapshot h;
  final double u;

  @override
  Widget build(BuildContext context) {
    final reveal = h.logoReveal;
    final showPairing = h.stage == Stage.title;
    return Stack(
      fit: StackFit.expand,
      children: [
        Align(
          alignment: const Alignment(0, -0.78),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 620 * u,
                height: 170 * u,
                child: CustomPaint(painter: LogoPainter(reveal, h.stageTime)),
              ),
              Opacity(
                opacity: ((reveal - 0.5) * 2).clamp(0.0, 1.0),
                child: Text(
                  'THE LAST SEED',
                  style: BeejuType.title(
                    26 * u,
                    color: BeejuPalette.mint,
                  ).copyWith(letterSpacing: 12 * u),
                ),
              ),
              SizedBox(height: 10 * u),
              Opacity(
                opacity: ((reveal - 0.7) * 3).clamp(0.0, 1.0),
                child: Text(
                  'Shake. Plant. Protect.',
                  style: BeejuType.label(
                    18 * u,
                    color: BeejuPalette.warmCream.withValues(alpha: 0.8),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (showPairing)
          Align(
            alignment: const Alignment(0.86, 0.72),
            child: _PairingCard(h: h, u: u),
          ),
        if (showPairing)
          Align(
            alignment: const Alignment(-0.86, 0.86),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _KeyHint(
                  k: 'Space',
                  text: h.connected
                      ? 'or hold Space'
                      : 'Hold Space to play with the keyboard',
                  u: u,
                ),
                SizedBox(height: 8 * u),
                _KeyHint(
                  k: 'G',
                  text: h.demo
                      ? 'Stage demo mode: ON (90 s)'
                      : 'Stage demo mode: off',
                  u: u,
                ),
                SizedBox(height: 8 * u),
                _KeyHint(
                  k: 'F',
                  text: 'Fullscreen    M  Mute    L  ${h.language}',
                  u: u,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PairingCard extends StatelessWidget {
  const _PairingCard({required this.h, required this.u});
  final HudSnapshot h;
  final double u;

  @override
  Widget build(BuildContext context) {
    final pulse = 0.5 + 0.5 * math.sin(h.stageTime * 2.4);
    return Container(
      width: 300 * u,
      padding: EdgeInsets.all(18 * u),
      decoration: BoxDecoration(
        color: BeejuPalette.nightForest.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(34 * u),
        border: Border.all(
          color: BeejuPalette.goldenLife.withValues(alpha: 0.25 + 0.3 * pulse),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: BeejuPalette.goldenLife.withValues(
              alpha: 0.12 + 0.1 * pulse,
            ),
            blurRadius: 40 * u,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            h.connected ? 'Phone connected' : 'Scan to become the guardian',
            textAlign: TextAlign.center,
            style: BeejuType.label(17 * u, weight: FontWeight.w700),
          ),
          SizedBox(height: 12 * u),
          if (h.serverError != null)
            Text(
              h.serverError!,
              style: BeejuType.label(14 * u, color: BeejuPalette.dangerCoral),
            )
          else
            Container(
              padding: EdgeInsets.all(12 * u),
              decoration: BoxDecoration(
                color: BeejuPalette.warmCream,
                borderRadius: BorderRadius.circular(22 * u),
              ),
              child: QrImageView(
                data: h.pairingUrl,
                size: 190 * u,
                padding: EdgeInsets.zero,
                backgroundColor: BeejuPalette.warmCream,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.circle,
                  color: BeejuPalette.forestGreen,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.circle,
                  color: BeejuPalette.nightForest,
                ),
              ),
            ),
          SizedBox(height: 12 * u),
          Text(
            '${h.host}:${h.port}',
            style: BeejuType.label(14 * u, color: BeejuPalette.mint),
          ),
          SizedBox(height: 2 * u),
          Text(
            'Code  ${h.code}',
            style: BeejuType.title(
              24 * u,
              color: BeejuPalette.goldenLife,
            ).copyWith(letterSpacing: 6 * u),
          ),
        ],
      ),
    );
  }
}

class _KeyHint extends StatelessWidget {
  const _KeyHint({required this.k, required this.text, required this.u});
  final String k;
  final String text;
  final double u;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: EdgeInsets.symmetric(horizontal: 10 * u, vertical: 4 * u),
          decoration: BoxDecoration(
            color: BeejuPalette.warmCream.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10 * u),
            border: Border.all(
              color: BeejuPalette.warmCream.withValues(alpha: 0.35),
            ),
          ),
          child: Text(
            k,
            style: BeejuType.label(13 * u, weight: FontWeight.w800),
          ),
        ),
        SizedBox(width: 10 * u),
        Text(
          text,
          style: BeejuType.label(
            14 * u,
            color: BeejuPalette.warmCream.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }
}

class _AwakeningPrompt extends StatelessWidget {
  const _AwakeningPrompt({required this.h, required this.u});
  final HudSnapshot h;
  final double u;

  @override
  Widget build(BuildContext context) {
    if (h.awaken >= 1) return const SizedBox.shrink();
    return Align(
      alignment: const Alignment(0, 0.78),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 64 * u,
            height: 64 * u,
            child: CustomPaint(painter: HoldRingPainter(h.awaken, h.stageTime)),
          ),
          SizedBox(height: 14 * u),
          Text(
            h.connected
                ? 'Hold the seed on your phone to give life'
                : 'Hold Space to give life',
            style: BeejuType.title(28 * u),
          ),
        ],
      ),
    );
  }
}

class _EndingLine extends StatelessWidget {
  const _EndingLine({required this.h, required this.u});
  final HudSnapshot h;
  final double u;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: const Alignment(0, -0.62),
      child: Opacity(
        opacity: h.endingAlpha,
        child: Text(
          h.endingLine,
          style: BeejuType.title(56 * u, color: BeejuPalette.warmCream),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------
// In-game HUD
// ----------------------------------------------------------------------

class _PlayHud extends StatelessWidget {
  const _PlayHud({required this.h, required this.u, required this.game});
  final HudSnapshot h;
  final double u;
  final BeejuGame game;

  @override
  Widget build(BuildContext context) {
    final phaseProgress = (1 - h.phaseTimeLeft / h.phaseDuration).clamp(
      0.0,
      1.0,
    );
    final secs = h.timeLeft.ceil();
    final mm = (secs ~/ 60).toString();
    final ss = (secs % 60).toString().padLeft(2, '0');
    return Stack(
      children: [
        // Top-left: Beeju portrait + health
        Align(
          alignment: Alignment.topLeft,
          child: _Portrait(health: h.health, u: u),
        ),
        // Top-centre: organic timer
        Align(
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 104 * u,
                height: 104 * u,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: Size.square(104 * u),
                      painter: TimerRingPainter(
                        phase: h.phase,
                        phaseProgress: phaseProgress,
                        boss: h.phase == 4,
                        urgent: h.phaseTimeLeft <= 5 && h.phase < 4,
                        t: h.stageTime,
                      ),
                    ),
                    Text('$mm:$ss', style: BeejuType.title(26 * u)),
                  ],
                ),
              ),
              SizedBox(height: 4 * u),
              Text(
                h.phaseTitle.toUpperCase(),
                style: BeejuType.label(
                  13 * u,
                  weight: FontWeight.w800,
                ).copyWith(letterSpacing: 2.5 * u),
              ),
              if (h.phase == 4) ...[
                SizedBox(height: 8 * u),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'DHUAAN',
                      style: BeejuType.label(
                        12 * u,
                        color: const Color(0xFFD9B8E6),
                        weight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(width: 10 * u),
                    SizedBox(
                      width: 260 * u,
                      height: 16 * u,
                      child: CustomPaint(
                        painter: BossBarPainter(h.bossHp, h.stageTime),
                      ),
                    ),
                  ],
                ),
              ],
              if (h.charging) ...[
                SizedBox(height: 10 * u),
                SizedBox(
                  width: 220 * u,
                  height: 12 * u,
                  child: CustomPaint(painter: _ChargePainter(h.charge)),
                ),
              ],
            ],
          ),
        ),
        // Top-right: score + combo
        Align(
          alignment: Alignment.topRight,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _AnimatedScore(score: h.score, u: u),
              if (h.combo >= 2)
                Container(
                  margin: EdgeInsets.only(top: 6 * u),
                  padding: EdgeInsets.symmetric(
                    horizontal: 12 * u,
                    vertical: 4 * u,
                  ),
                  decoration: BoxDecoration(
                    color: BeejuPalette.leafGreen.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(20 * u),
                  ),
                  child: Text(
                    'x${h.combo} streak',
                    style: BeejuType.label(
                      15 * u,
                      color: BeejuPalette.nightForest,
                      weight: FontWeight.w800,
                    ).copyWith(shadows: []),
                  ),
                ),
              if (h.demo)
                Padding(
                  padding: EdgeInsets.only(top: 6 * u),
                  child: Text(
                    'DEMO MODE',
                    style: BeejuType.label(
                      11 * u,
                      color: BeejuPalette.goldenLife,
                      weight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
        ),
        // Left: restoration vine
        Align(
          alignment: const Alignment(-1, 0.35),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${h.restoration.round()}%',
                style: BeejuType.label(14 * u, weight: FontWeight.w800),
              ),
              SizedBox(height: 6 * u),
              SizedBox(
                width: 40 * u,
                height: 260 * u,
                child: CustomPaint(
                  painter: VinePainter(h.restoration, h.stageTime),
                ),
              ),
              SizedBox(height: 6 * u),
              Text(
                'CITY',
                style: BeejuType.label(
                  11 * u,
                  weight: FontWeight.w800,
                ).copyWith(letterSpacing: 2),
              ),
            ],
          ),
        ),
        // Bottom: contextual hint
        if (h.hint.isNotEmpty)
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: 18 * u,
                vertical: 10 * u,
              ),
              decoration: BoxDecoration(
                color: BeejuPalette.nightForest.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(30 * u),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (h.hintKey.isNotEmpty) ...[
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 9 * u,
                        vertical: 3 * u,
                      ),
                      decoration: BoxDecoration(
                        color: BeejuPalette.goldenLife,
                        borderRadius: BorderRadius.circular(9 * u),
                      ),
                      child: Text(
                        h.hintKey,
                        style: BeejuType.label(
                          13 * u,
                          color: BeejuPalette.nightForest,
                          weight: FontWeight.w800,
                        ).copyWith(shadows: []),
                      ),
                    ),
                    SizedBox(width: 10 * u),
                  ],
                  Text(
                    h.hint,
                    style: BeejuType.label(18 * u, weight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
        if (!h.connected)
          Align(
            alignment: Alignment.bottomRight,
            child: Text(
              'Keyboard  ·  WASD move  ·  Space act  ·  1-4 sort  ·  Shift shield',
              style: BeejuType.label(
                12 * u,
                color: BeejuPalette.warmCream.withValues(alpha: 0.6),
              ),
            ),
          ),
      ],
    );
  }
}

class _ChargePainter extends CustomPainter {
  _ChargePainter(this.v);
  final double v;
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    canvas.drawRRect(r, Paint()..color = const Color(0x66102C24));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size.width * v, size.height),
        Radius.circular(size.height / 2),
      ),
      Paint()
        ..color = v >= 1 ? BeejuPalette.leafGreen : BeejuPalette.goldenLife,
    );
  }

  @override
  bool shouldRepaint(_ChargePainter old) => old.v != v;
}

class _AnimatedScore extends StatelessWidget {
  const _AnimatedScore({required this.score, required this.u});
  final int score;
  final double u;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: score.toDouble()),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => Text(
        v.round().toString(),
        style: BeejuType.title(44 * u, color: BeejuPalette.goldenLife),
      ),
    );
  }
}

/// Beeju's portrait with its own ticker, so the face stays alive at 60 fps
/// without rebuilding the HUD.
class _Portrait extends StatefulWidget {
  const _Portrait({required this.health, required this.u});
  final double health;
  final double u;

  @override
  State<_Portrait> createState() => _PortraitState();
}

class _PortraitState extends State<_Portrait>
    with SingleTickerProviderStateMixin {
  final BeejuRig rig = BeejuRig();
  late final Ticker _ticker;
  final ValueNotifier<int> _frame = ValueNotifier(0);
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final dt = (elapsed - _last).inMicroseconds / 1e6;
      _last = elapsed;
      rig.health = widget.health;
      rig.update(dt.clamp(0, 0.05));
      _frame.value++;
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    return SizedBox(
      width: 110 * u,
      height: 110 * u,
      child: CustomPaint(painter: _PortraitPainter(rig, widget.health, _frame)),
    );
  }
}

class _PortraitPainter extends CustomPainter {
  _PortraitPainter(this.rig, this.health, Listenable repaint)
    : super(repaint: repaint);
  final BeejuRig rig;
  final double health;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 6;
    canvas.drawCircle(
      c,
      r,
      Paint()..color = BeejuPalette.nightForest.withValues(alpha: 0.85),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r - 2)));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = Color.lerp(
          const Color(0xFF6B6270),
          BeejuPalette.mint,
          health,
        )!.withValues(alpha: 0.35),
    );
    canvas.translate(c.dx, c.dy + r * 0.95);
    rig.render(canvas, scale: r * 1.55 / BeejuRig.height);
    canvas.restore();
    // health ring
    final col = Color.lerp(
      BeejuPalette.dangerCoral,
      BeejuPalette.leafGreen,
      ((health - 0.2) / 0.6).clamp(0.0, 1.0),
    )!;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r + 1),
      math.pi / 2,
      math.pi * 2 * health,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..color = col,
    );
  }

  @override
  bool shouldRepaint(_PortraitPainter old) => true;
}

// ----------------------------------------------------------------------

class _BannerView extends StatelessWidget {
  const _BannerView({required this.game, required this.u});
  final BeejuGame game;
  final double u;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GameBanner?>(
      valueListenable: game.banner,
      builder: (_, b, _) {
        if (b == null) return const SizedBox.shrink();
        return _BannerAnim(key: ValueKey(b.id), banner: b, u: u);
      },
    );
  }
}

class _BannerAnim extends StatefulWidget {
  const _BannerAnim({super.key, required this.banner, required this.u});
  final GameBanner banner;
  final double u;

  @override
  State<_BannerAnim> createState() => _BannerAnimState();
}

class _BannerAnimState extends State<_BannerAnim>
    with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  )..forward();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    final b = widget.banner;
    final color = switch (b.tone) {
      BannerTone.info => BeejuPalette.warmCream,
      BannerTone.good => BeejuPalette.leafGreen,
      BannerTone.warn => BeejuPalette.goldenLife,
      BannerTone.boss => const Color(0xFFE2B6F2),
    };
    return AnimatedBuilder(
      animation: c,
      builder: (_, _) {
        final v = c.value;
        final inK = Curves.easeOutBack.transform((v / 0.15).clamp(0.0, 1.0));
        final outK = ((v - 0.82) / 0.18).clamp(0.0, 1.0);
        return Align(
          alignment: const Alignment(0, -0.35),
          child: Opacity(
            opacity: (1 - outK) * (v < 0.15 ? (v / 0.15) : 1),
            child: Transform.scale(
              scale: 0.85 + 0.15 * inK,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(b.title, style: BeejuType.title(50 * u, color: color)),
                  SizedBox(height: 8 * u),
                  Text(b.subtitle, style: BeejuType.label(20 * u)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PausePanel extends StatelessWidget {
  const _PausePanel({required this.h, required this.u});
  final HudSnapshot h;
  final double u;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0x88102C24),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            h.controllerLost ? 'Controller disconnected' : 'Paused',
            style: BeejuType.title(48 * u),
          ),
          SizedBox(height: 14 * u),
          Text(
            h.controllerLost
                ? 'Reconnecting automatically…  Code ${h.code} at ${h.host}\nPress Space to continue with the keyboard'
                : 'Press Esc or Space to continue  ·  R to restart',
            textAlign: TextAlign.center,
            style: BeejuType.label(18 * u),
          ),
        ],
      ),
    );
  }
}

class _GameOverPanel extends StatelessWidget {
  const _GameOverPanel({required this.u});
  final double u;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: const Alignment(0, -0.5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Beeju curled into a seed', style: BeejuType.title(48 * u)),
          SizedBox(height: 12 * u),
          Text(
            'Seeds wait. Seeds try again.  Press Space to retry',
            style: BeejuType.label(20 * u),
          ),
        ],
      ),
    );
  }
}
