import 'dart:io';
import 'dart:ui' as ui;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../game/beeju_game.dart';
import '../theme/beeju_theme.dart';
import 'hud_model.dart';

/// The Guardian Report: a shareable achievement card.
class ReportCardOverlay extends StatefulWidget {
  const ReportCardOverlay({super.key, required this.game, required this.u});
  final BeejuGame game;
  final double u;

  @override
  State<ReportCardOverlay> createState() => _ReportCardOverlayState();
}

class _ReportCardOverlayState extends State<ReportCardOverlay>
    with SingleTickerProviderStateMixin {
  final GlobalKey _cardKey = GlobalKey();
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();
  String? _saved;

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      final home = Platform.environment['HOME'] ?? Directory.systemTemp.path;
      final dir = Directory('$home/Downloads');
      final path =
          '${dir.existsSync() ? dir.path : Directory.systemTemp.path}/beeju_guardian_${DateTime.now().millisecondsSinceEpoch}.png';
      await File(path).writeAsBytes(bytes.buffer.asUint8List());
      setState(() => _saved = path);
    } catch (e) {
      setState(() => _saved = 'Could not save: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    return ValueListenableBuilder<ReportData?>(
      valueListenable: widget.game.report,
      builder: (_, r, _) {
        if (r == null) return const SizedBox.shrink();
        return AnimatedBuilder(
          animation: _in,
          builder: (_, child) {
            final k = Curves.easeOutBack.transform(_in.value);
            return Container(
              color: Color.fromRGBO(16, 44, 36, 0.55 * _in.value),
              alignment: Alignment.center,
              child: Transform.translate(
                offset: Offset(0, (1 - k) * 80 * u),
                child: Opacity(opacity: _in.value, child: child),
              ),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                key: _cardKey,
                child: _Card(r: r, u: u),
              ),
              SizedBox(height: 22 * u),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _PillButton(
                    label: 'PLAY AGAIN',
                    hint: 'Enter',
                    u: u,
                    primary: true,
                    onTap: widget.game.restart,
                  ),
                  SizedBox(width: 16 * u),
                  _PillButton(
                    label: 'NEW PLAYER',
                    hint: 'N',
                    u: u,
                    onTap: widget.game.newPlayer,
                  ),
                  SizedBox(width: 16 * u),
                  _PillButton(label: 'SAVE CARD', hint: '', u: u, onTap: _save),
                ],
              ),
              if (_saved != null) ...[
                SizedBox(height: 10 * u),
                Text(
                  _saved!,
                  style: BeejuType.label(12 * u, color: BeejuPalette.mint),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.r, required this.u});
  final ReportData r;
  final double u;

  @override
  Widget build(BuildContext context) {
    final stats = <(String, String)>[
      ('Score', '${r.score}'),
      ('Sorting accuracy', '${(r.accuracy * 100).round()}%'),
      ('Trees planted', '${r.planted}'),
      ('Trees surviving', '${r.surviving}'),
      ('Old trees rescued', '${r.rescued}'),
      ('City restored', '${r.restoration.round()}%'),
    ];
    return Container(
      width: 720 * u,
      padding: EdgeInsets.all(30 * u),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF1E5A40),
            BeejuPalette.forestGreen,
            BeejuPalette.nightForest,
          ],
        ),
        borderRadius: BorderRadius.circular(40 * u),
        border: Border.all(
          color: BeejuPalette.goldenLife.withValues(alpha: 0.55),
          width: 2.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0x88000000),
            blurRadius: 50 * u,
            offset: Offset(0, 20 * u),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              SizedBox(
                width: 190 * u,
                height: 220 * u,
                child: _CelebratingBeeju(u: u),
              ),
              SizedBox(height: 6 * u),
              Text(
                'GUARDIAN REPORT',
                style: BeejuType.label(
                  12 * u,
                  color: BeejuPalette.mint,
                  weight: FontWeight.w800,
                ).copyWith(letterSpacing: 3),
              ),
              SizedBox(height: 4 * u),
              Text(r.playerName, style: BeejuType.title(22 * u)),
            ],
          ),
          SizedBox(width: 26 * u),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.rank,
                  style: BeejuType.title(
                    40 * u,
                    color: BeejuPalette.goldenLife,
                  ),
                ),
                SizedBox(height: 6 * u),
                _RankBar(p: r.performance, u: u),
                SizedBox(height: 16 * u),
                Wrap(
                  spacing: 14 * u,
                  runSpacing: 12 * u,
                  children: [
                    for (final (k, v) in stats)
                      SizedBox(
                        width: 140 * u,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(v, style: BeejuType.title(26 * u)),
                            Text(
                              k,
                              style: BeejuType.label(
                                12 * u,
                                color: BeejuPalette.mint,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                SizedBox(height: 18 * u),
                Container(
                  padding: EdgeInsets.all(14 * u),
                  decoration: BoxDecoration(
                    color: BeejuPalette.warmCream.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20 * u),
                  ),
                  child: Text(
                    '“${r.message}”',
                    style: BeejuType.label(
                      16 * u,
                      weight: FontWeight.w500,
                    ).copyWith(fontStyle: FontStyle.italic),
                  ),
                ),
                SizedBox(height: 10 * u),
                Text(
                  'BEEJU · The Last Seed${r.demo ? '  ·  demo round' : ''}   —   A game score. Real change starts in your neighbourhood.',
                  style: BeejuType.label(
                    10 * u,
                    color: BeejuPalette.warmCream.withValues(alpha: 0.55),
                    weight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RankBar extends StatelessWidget {
  const _RankBar({required this.p, required this.u});
  final double p;
  final double u;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: p),
      duration: const Duration(milliseconds: 1400),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => Container(
        height: 10 * u,
        decoration: BoxDecoration(
          color: const Color(0x33FFF5DA),
          borderRadius: BorderRadius.circular(6 * u),
        ),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: v.clamp(0.02, 1.0),
          child: Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [BeejuPalette.leafGreen, BeejuPalette.goldenLife],
              ),
              borderRadius: BorderRadius.circular(6 * u),
            ),
          ),
        ),
      ),
    );
  }
}

class _CelebratingBeeju extends StatefulWidget {
  const _CelebratingBeeju({required this.u});
  final double u;
  @override
  State<_CelebratingBeeju> createState() => _CelebratingBeejuState();
}

class _CelebratingBeejuState extends State<_CelebratingBeeju>
    with SingleTickerProviderStateMixin {
  final rig = BeejuRig();
  late final Ticker _t;
  final _frame = ValueNotifier(0);
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    rig.play(BeejuState.victoryDance);
    _t = createTicker((e) {
      rig.update(((e - _last).inMicroseconds / 1e6).clamp(0, 0.05));
      _last = e;
      _frame.value++;
    })..start();
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _RigPainter(rig, _frame));
}

class _RigPainter extends CustomPainter {
  _RigPainter(this.rig, Listenable l) : super(repaint: l);
  final BeejuRig rig;
  @override
  void paint(Canvas canvas, Size size) {
    final glow = Paint()
      ..shader =
          ui.Gradient.radial(size.center(Offset.zero), size.width * 0.55, [
            BeejuPalette.goldenLife.withValues(alpha: 0.35),
            BeejuPalette.goldenLife.withValues(alpha: 0),
          ]);
    canvas.drawCircle(size.center(Offset.zero), size.width * 0.55, glow);
    canvas.translate(size.width / 2, size.height * 0.92);
    rig.render(canvas, scale: size.height * 0.8 / BeejuRig.height);
  }

  @override
  bool shouldRepaint(_RigPainter old) => true;
}

class _PillButton extends StatefulWidget {
  const _PillButton({
    required this.label,
    required this.hint,
    required this.u,
    required this.onTap,
    this.primary = false,
  });
  final String label;
  final String hint;
  final double u;
  final VoidCallback onTap;
  final bool primary;

  @override
  State<_PillButton> createState() => _PillButtonState();
}

class _PillButtonState extends State<_PillButton> {
  bool _down = false;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    final bg = widget.primary
        ? BeejuPalette.goldenLife
        : BeejuPalette.warmCream.withValues(alpha: _hover ? 0.22 : 0.12);
    final fg = widget.primary
        ? BeejuPalette.nightForest
        : BeejuPalette.warmCream;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) {
          setState(() => _down = false);
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _down ? 0.93 : (_hover ? 1.04 : 1),
          duration: const Duration(milliseconds: 120),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 26 * u, vertical: 14 * u),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(40 * u),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.label,
                  style: BeejuType.title(
                    18 * u,
                    color: fg,
                  ).copyWith(shadows: []),
                ),
                if (widget.hint.isNotEmpty) ...[
                  SizedBox(width: 10 * u),
                  Text(
                    widget.hint,
                    style: BeejuType.label(
                      12 * u,
                      color: fg.withValues(alpha: 0.7),
                    ).copyWith(shadows: []),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
