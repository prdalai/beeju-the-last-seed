import 'dart:async';

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../game/beeju_game.dart';
import '../theme/beeju_theme.dart';

/// Developer overlays: F1 character preview, F2 network, F3 performance.
class DevPanel extends StatelessWidget {
  const DevPanel({super.key, required this.game, required this.panel});
  final BeejuGame game;
  final String panel;

  @override
  Widget build(BuildContext context) {
    return switch (panel) {
      'character' => CharacterPreview(),
      'network' => _LivePanel(game: game, builder: _network),
      _ => _LivePanel(game: game, builder: _perf),
    };
  }

  static List<String> _network(BeejuGame g) {
    final p = g.server.pairing;
    return [
      'NETWORK  (F2)',
      'Host ${p.host}:${p.port}   session ${p.session}   code ${p.code}',
      if (g.server.error != null) 'ERROR ${g.server.error}',
      'Connections: ${g.server.conns.length}   joined: ${g.server.joined.length}',
      for (final c in g.server.conns)
        '• slot ${c.slot} ${c.name} ${c.address} ${c.caps.platform} '
            'tilt:${c.caps.tilt} haptics:${c.caps.haptics.name}  in ${c.received} / drop ${c.dropped} / out ${c.sent}  seq ${c.lastSeq}',
      'Controller mode: ${g.sentMode?.name ?? '-'}',
      'Narrator: ${g.narrator.online ? 'Claude online' : 'local lines'} (${g.narrator.language.label})',
    ];
  }

  static List<String> _perf(BeejuGame g) => [
    'PERFORMANCE  (F3)',
    'FPS ${g.fps.toStringAsFixed(1)}   worst frame ${g.worstFrameMs.toStringAsFixed(1)} ms (last 120)',
    'Particles ${g.particles.count}   plants ${g.session.plants.length}   waste ${g.session.waste.length}',
    'Screen ${g.size.x.toStringAsFixed(0)}×${g.size.y.toStringAsFixed(0)}   zoom ${g.cam.zoom.toStringAsFixed(2)}',
    'Restoration ${g.session.restoration.toStringAsFixed(1)}   health ${g.session.health.toStringAsFixed(2)}',
  ];
}

class _LivePanel extends StatefulWidget {
  const _LivePanel({required this.game, required this.builder});
  final BeejuGame game;
  final List<String> Function(BeejuGame) builder;

  @override
  State<_LivePanel> createState() => _LivePanelState();
}

class _LivePanelState extends State<_LivePanel> {
  late final Timer _timer = Timer.periodic(
    const Duration(milliseconds: 250),
    (_) => setState(() {}),
  );

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomLeft,
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xDD0A1A15),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final l in widget.builder(widget.game))
              Text(
                l,
                style: const TextStyle(
                  fontFamily: 'Menlo',
                  fontSize: 12,
                  color: BeejuPalette.mint,
                  height: 1.5,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// F1: every Beeju animation state, health level and input, live.
class CharacterPreview extends StatefulWidget {
  const CharacterPreview({super.key});
  @override
  State<CharacterPreview> createState() => _CharacterPreviewState();
}

class _CharacterPreviewState extends State<CharacterPreview>
    with SingleTickerProviderStateMixin {
  final rig = BeejuRig();
  late final Ticker _ticker;
  final _frame = ValueNotifier(0);
  Duration _last = Duration.zero;
  double _walk = 0;
  BeejuState _sel = BeejuState.idle;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) {
      final dt = ((e - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
      _last = e;
      rig.velocity = Offset(_walk, 0);
      rig.update(dt);
      _frame.value++;
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  Widget _chip(String label, bool on, VoidCallback tap) => GestureDetector(
    onTap: () => setState(tap),
    child: Container(
      margin: const EdgeInsets.all(3),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: on ? BeejuPalette.goldenLife : const Color(0x33FFF5DA),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: BeejuType.label(
          12,
          color: on ? BeejuPalette.nightForest : BeejuPalette.warmCream,
        ).copyWith(shadows: []),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xEE102C24),
      padding: const EdgeInsets.all(24),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: CustomPaint(painter: _PreviewPainter(rig, _frame)),
          ),
          Expanded(
            flex: 2,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Character preview (F1)', style: BeejuType.title(24)),
                  const SizedBox(height: 12),
                  Wrap(
                    children: [
                      for (final s in BeejuState.values)
                        _chip(s.name, _sel == s, () {
                          _sel = s;
                          rig.play(s);
                        }),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Health', style: BeejuType.label(14)),
                  Wrap(
                    children: [
                      for (final h in [1.0, 0.6, 0.25, 0.05])
                        _chip(
                          '${(h * 100).round()}%',
                          rig.health == h,
                          () => rig.health = h,
                        ),
                    ],
                  ),
                  Text('Movement', style: BeejuType.label(14)),
                  Wrap(
                    children: [
                      for (final v in [0.0, 140.0, 320.0, -320.0])
                        _chip(
                          v == 0 ? 'still' : '${v.round()} u/s',
                          _walk == v,
                          () => _walk = v,
                        ),
                    ],
                  ),
                  Text('Inputs', style: BeejuType.label(14)),
                  Wrap(
                    children: [
                      _chip(
                        'carry',
                        rig.carrying,
                        () => rig.carrying = !rig.carrying,
                      ),
                      _chip(
                        'pour',
                        rig.pour > 0,
                        () => rig.pour = rig.pour > 0 ? 0 : 1,
                      ),
                      _chip(
                        'charge',
                        rig.charge > 0,
                        () => rig.charge = rig.charge > 0 ? 0 : 0.8,
                      ),
                      _chip(
                        'water',
                        rig.backpackWater > 0,
                        () => rig.backpackWater = rig.backpackWater > 0 ? 0 : 1,
                      ),
                      _chip(
                        'awaken 0.5',
                        rig.awaken < 1,
                        () => rig.awaken = rig.awaken < 1 ? 1 : 0.5,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewPainter extends CustomPainter {
  _PreviewPainter(this.rig, Listenable l) : super(repaint: l);
  final BeejuRig rig;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height * 0.8);
    rig.render(canvas, scale: size.height * 0.6 / BeejuRig.height);
  }

  @override
  bool shouldRepaint(_PreviewPainter old) => true;
}
