import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

import '../../audio/audio_director.dart';
import '../../overlays/hud_model.dart';
import '../particles/particles.dart';
import '../art/city/ground_layer.dart';
import '../art/city_art.dart';
import '../art/dhuaan_art.dart';
import '../art/tree_art.dart';
import '../art/wildlife_art.dart';
import '../beeju_game.dart';
import '../systems/session.dart';
import 'decal_sprites.dart';
import 'layout.dart';

class _Bird {
  _Bird(this.pos, this.vel, this.phase);
  Offset pos;
  Offset vel;
  double phase;
}

class _Butterfly {
  _Butterfly(this.home, this.phase, this.color);
  final Offset home;
  final double phase;
  final Color color;
}

class _Taxi {
  _Taxi(this.x, this.y, this.speed);
  double x;
  final double y;
  final double speed;
  double wheel = 0;
}

enum _K {
  tree,
  waste,
  beeju,
  station,
  compost,
  pump,
  lamp,
  bench,
  tornado,
  taxi,
  garbage,
}

/// Draws Upwan Valley: backdrop, ground, y-sorted entities, effects and the
/// screen-space grade. Holds purely visual ambient state (birds, taxis...).
class WorldRenderer {
  WorldRenderer(this.g) {
    final rng = math.Random(5);
    while (_tufts.length < 170) {
      final p = Offset(
        rng.nextDouble() * WorldLayout.width,
        210 + rng.nextDouble() * (WorldLayout.height - 230),
      );
      if (!_freeSpot(p, 30)) continue;
      _tufts.add((p, rng.nextDouble() * 70, rng.nextDouble() * 6.28));
    }
    while (_flowers.length < 70) {
      final p = Offset(
        rng.nextDouble() * WorldLayout.width,
        220 + rng.nextDouble() * (WorldLayout.height - 240),
      );
      if (!_freeSpot(p, 40)) continue;
      _flowers.add((
        p,
        30 + rng.nextDouble() * 60,
        rng.nextInt(3),
        rng.nextDouble() * 6.28,
      ));
    }
    for (var i = 0; i < 10; i++) {
      final home = Offset(
        300 + rng.nextDouble() * 1900,
        350 + rng.nextDouble() * 900,
      );
      _butterflies.add(
        _Butterfly(
          home,
          rng.nextDouble() * 6.28,
          [
            BeejuPalette.goldenLife,
            BeejuPalette.waterBlue,
            const Color(0xFFFF9EC4),
            BeejuPalette.warmCream,
          ][i % 4],
        ),
      );
    }
  }

  final BeejuGame g;
  final DecalSprites _sprites = DecalSprites();
  final List<(Offset, double, double)> _tufts = [];
  final List<(Offset, double, int, double)> _flowers = [];
  final List<_Bird> _birds = [];
  final List<_Butterfly> _butterflies = [];
  final List<_Taxi> _taxis = [
    _Taxi(200, 64, 150),
    _Taxi(1700, 112, -120),
    _Taxi(2600, 64, 150),
  ];
  final List<(double, _K, Object?)> _draw = [];
  final _rng = math.Random(9);
  final Paint _p = Paint();
  final Paint _stroke = Paint()..style = PaintingStyle.stroke;
  double _pollutionVis = 1;
  TextPainter? _speechTp;
  String _speechText = '';
  Shader? _vignette;
  Size _vignetteSize = Size.zero;

  static bool _freeSpot(Offset p, double m) {
    final l = WorldLayout.lake.inflate(m);
    final dx = (p.dx - l.center.dx) / (l.width / 2),
        dy = (p.dy - l.center.dy) / (l.height / 2);
    if (dx * dx + dy * dy < 1) return false;
    if ((p - WorldLayout.station).distance < 200 + m) return false;
    if ((p - WorldLayout.handPump).distance < 80 + m) return false;
    for (final s in WorldLayout.soilPatches) {
      if ((p - s).distance < 60 + m) return false;
    }
    for (final (t, _) in WorldLayout.existingTrees) {
      if ((p - t).distance < 60 + m) return false;
    }
    return true;
  }

  Offset binOpening(WasteBin b) => CityArt.binOpening(b);

  GameSession get s => g.session;
  double get r => s.restoration;

  // ======================================================================
  // Ambient update
  // ======================================================================

  void update(double dt) {
    final target = (1 - ((r - 10) / 70)).clamp(0.0, 1.0);
    _pollutionVis += (target - _pollutionVis) * math.min(1, dt * 0.8);
    for (final t in _taxis) {
      t.x += t.speed * dt;
      t.wheel += t.speed.abs() * dt / 14;
      if (t.speed > 0 && t.x > WorldLayout.width + 600) t.x = -600;
      if (t.speed < 0 && t.x < -600) t.x = WorldLayout.width + 600;
    }
    // Birds return as the ecosystem improves.
    final want = (((r - 55) / 45) * 9).clamp(0, 9).floor();
    if (_birds.length < want && _rng.nextDouble() < dt * 0.8) {
      final fromLeft = _rng.nextBool();
      _birds.add(
        _Bird(
          Offset(
            fromLeft ? -300 : WorldLayout.width + 300,
            -200 + _rng.nextDouble() * 700,
          ),
          Offset(
            (fromLeft ? 1 : -1) * (120 + _rng.nextDouble() * 80),
            -10 + _rng.nextDouble() * 20,
          ),
          _rng.nextDouble() * 6,
        ),
      );
      if (_rng.nextDouble() < 0.5) g.audio.play(Sfx.birdChirp, volume: 0.25);
    }
    for (final b in List.of(_birds)) {
      b.phase += dt * 11;
      b.pos += b.vel * dt + Offset(0, math.sin(b.phase * 0.2) * 12 * dt);
      if (b.pos.dx < -500 || b.pos.dx > WorldLayout.width + 500) {
        _birds.remove(b);
      }
    }
  }

  // ======================================================================
  // Render
  // ======================================================================

  void render(Canvas canvas) {
    final t = g.time;
    final cam = g.cam;
    final view = cam.visibleWorld;
    canvas.save();
    cam.apply(canvas);

    _sw
      ..reset()
      ..start();
    if (!skip.contains('backdrop')) {
      CityArt.paintBackdrop(canvas, view, cam.pos, r, t);
    }
    _lap(0);

    if (g.dhuaan.rise > 0.01) {
      canvas.save();
      final bob = math.sin(t * 0.9) * 14;
      canvas.translate(
        WorldLayout.bossHome.dx + math.sin(t * 0.37) * 60,
        WorldLayout.bossHome.dy + bob + (1 - g.dhuaan.rise) * 380,
      );
      g.dhuaan.render(canvas);
      canvas.restore();
    }

    _lap(1);
    GroundLayer.pixelsPerUnit =
        cam.scale *
        (ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 2);
    if (!skip.contains('ground')) CityArt.paintGround(canvas, view, r, t);
    _lap(2);
    if (!skip.contains('lake')) {
      CityArt.paintLake(canvas, WorldLayout.lake, _pollutionVis, t, g.ripples);
    }
    _lap(3);

    if (!skip.contains('decals')) _renderDecals(canvas, view, t);
    _lap(4);
    if (!skip.contains('sorted')) _renderSorted(canvas, view, t);
    _lap(5);
    _renderEffects(canvas, t);
    if (!skip.contains('particles')) g.particles.render(canvas);
    _lap(6);
    _renderFlying(canvas, t);
    _renderBadges(canvas, t);
    g.texts.render(canvas);
    _renderSpeech(canvas);
    for (final b in _birds) {
      canvas.save();
      canvas.translate(b.pos.dx, b.pos.dy);
      if (b.vel.dx < 0) canvas.scale(-1, 1);
      WildlifeArt.paintBird(canvas, b.phase);
      canvas.restore();
    }
    canvas.restore();
    _lap(7);

    if (!skip.contains('screen')) _renderScreen(canvas, t);
    _lap(8);
    perfFrames++;
  }

  /// Dev bisecting aid: BEEJU_SKIP=ground,decals,... (env var) skips sections.
  static final Set<String> skip = (Platform.environment['BEEJU_SKIP'] ?? '')
      .split(',')
      .toSet();

  final Stopwatch _sw = Stopwatch();
  int _last = 0;
  final List<int> perfUs = List.filled(9, 0);
  int perfFrames = 0;
  static const perfNames = [
    'backdrop',
    'dhuaan',
    'ground',
    'lake',
    'decals',
    'sorted',
    'fx',
    'misc',
    'screen',
  ];
  void _lap(int i) {
    final now = _sw.elapsedMicroseconds;
    if (i == 0) _last = 0;
    perfUs[i] += now - _last;
    _last = now;
  }

  String perfReport() {
    if (perfFrames == 0) return '';
    final b = StringBuffer();
    for (var i = 0; i < 9; i++) {
      b.write(
        '${perfNames[i]}=${(perfUs[i] / perfFrames / 1000).toStringAsFixed(2)} ',
      );
      perfUs[i] = 0;
    }
    perfFrames = 0;
    b.write(
      'ppu=${GroundLayer.pixelsPerUnit.toStringAsFixed(2)} groundCache=${(GroundLayer.cachedPixels / 1e6).toStringAsFixed(1)}Mpx',
    );
    return b.toString();
  }

  void _renderDecals(Canvas canvas, Rect view, double t) {
    final cull = view.inflate(80);
    final lush = r;
    final tuftImg = _sprites.tufts;
    final flowerImg = _sprites.flowers;
    if (tuftImg == null || flowerImg == null) _sprites.build();
    if (tuftImg != null && flowerImg != null) {
      _sprites.beginTufts();
      for (final (p, thr, ph) in _tufts) {
        if (!cull.contains(p)) continue;
        _sprites.addTuft(
          p,
          ((lush - thr) / 30).clamp(0.0, 1.0),
          math.sin(t * 1.6 + ph),
        );
      }
      _sprites.flush(canvas, tuftImg);
      for (final (p, thr, variant, ph) in _flowers) {
        if (!cull.contains(p)) continue;
        final open = ((lush - thr) / 18).clamp(0.0, 1.0);
        if (open <= 0) continue;
        _sprites.addFlower(p, variant, open, math.sin(t * 1.3 + ph));
      }
      _sprites.flush(canvas, flowerImg);
    } else {
      for (final (p, thr, ph) in _tufts) {
        if (!cull.contains(p)) continue;
        canvas.save();
        canvas.translate(p.dx, p.dy);
        WildlifeArt.paintGrassTuft(
          canvas,
          ((lush - thr) / 30).clamp(0.0, 1.0),
          math.sin(t * 1.6 + ph) * 0.15,
        );
        canvas.restore();
      }
      for (final (p, thr, variant, ph) in _flowers) {
        if (!cull.contains(p)) continue;
        final open = ((lush - thr) / 18).clamp(0.0, 1.0);
        if (open <= 0) continue;
        canvas.save();
        canvas.translate(p.dx, p.dy);
        WildlifeArt.paintFlower(
          canvas,
          variant,
          open,
          math.sin(t * 1.3 + ph) * 0.2,
        );
        canvas.restore();
      }
    }
    // Soil patches (empty ones).
    final plantable = s.plantablePatch;
    for (var i = 0; i < WorldLayout.soilPatches.length; i++) {
      if (!s.isPatchFree(i)) continue;
      final p = WorldLayout.soilPatches[i];
      canvas.save();
      canvas.translate(p.dx, p.dy);
      final invite = s.carry == Carry.seed
          ? (i == plantable ? 1.0 : 0.45)
          : 0.0;
      SoilPatchArt.paint(
        canvas,
        moisture: 0,
        highlight: invite,
        restoration: r,
        t: t,
      );
      canvas.restore();
    }
    // Interaction ring under the current target.
    final target = _interactionTarget();
    if (target != null && g.stage == Stage.playing) {
      final pulse = 0.5 + 0.5 * math.sin(t * 6);
      _stroke
        ..strokeWidth = 3
        ..color = BeejuPalette.goldenLife.withValues(
          alpha: 0.45 + 0.35 * pulse,
        );
      canvas.drawOval(
        Rect.fromCenter(
          center: target,
          width: 110 + pulse * 12,
          height: 40 + pulse * 5,
        ),
        _stroke,
      );
    }
    // Boss telegraphs on the ground.
    for (final d in s.rain) {
      if (d.delay > 0) continue;
      canvas.save();
      canvas.translate(d.pos.dx, d.pos.dy);
      DhuaanArt.paintTelegraph(canvas, RainDrop.radius, d.t, t);
      canvas.restore();
    }
    for (final w in s.waves) {
      if (w.telegraph < 1) {
        final a = 0.25 + 0.25 * math.sin(t * 14);
        _p.color = BeejuPalette.pollutionPurple.withValues(
          alpha: a * w.telegraph.clamp(0.2, 1),
        );
        canvas.drawRect(
          Rect.fromLTWH(-400, w.y - 18, WorldLayout.width + 800, 36),
          _p,
        );
      }
    }
    if (g.finalWave >= 0) {
      final rad = g.finalWave;
      _stroke
        ..strokeWidth = 70
        ..shader = null
        ..color = BeejuPalette.leafGreen.withValues(
          alpha: (1 - rad / 3200).clamp(0, 1) * 0.55,
        );
      canvas.drawOval(
        Rect.fromCenter(center: s.pos, width: rad * 2, height: rad * 1.1),
        _stroke,
      );
      _stroke
        ..strokeWidth = 18
        ..color = BeejuPalette.goldenLife.withValues(
          alpha: (1 - rad / 3200).clamp(0, 1) * 0.8,
        );
      canvas.drawOval(
        Rect.fromCenter(center: s.pos, width: rad * 2, height: rad * 1.1),
        _stroke,
      );
    }
  }

  Offset? _interactionTarget() {
    if (!s.isPlaying) return null;
    switch (s.contextAction) {
      case ActionKind.pickUp:
        return s.wasteNear(s.config.pickupRadius)?.pos;
      case ActionKind.repair:
        return _nearestTree((p) => p.guard == GuardState.broken)?.pos;
      case ActionKind.clear:
        return _nearestTree((p) => p.plastic)?.pos;
      case ActionKind.fillWater:
        return (s.pos - WorldLayout.handPump).distance <
                s.config.waterSourceRadius
            ? WorldLayout.handPump
            : s.pos;
      case ActionKind.takeSeed:
        return WorldLayout.compost;
      default:
        final patch = s.plantablePatch;
        if (patch != null) return WorldLayout.soilPatches[patch];
        return s.pourCandidate?.pos;
    }
  }

  Plant? _nearestTree(bool Function(Plant) where) {
    Plant? best;
    var bd = s.config.treeRadius;
    for (final p in s.plants) {
      if (!p.alive || !where(p)) continue;
      final d = (p.pos - s.pos).distance;
      if (d < bd) {
        bd = d;
        best = p;
      }
    }
    return best;
  }

  void _renderSorted(Canvas canvas, Rect view, double t) {
    final cull = view.inflate(320);
    _draw.clear();
    for (final p in s.plants) {
      if (cull.contains(p.pos)) _draw.add((p.pos.dy, _K.tree, p));
    }
    for (final w in s.waste) {
      if (w.id == s.carriedWasteId) continue;
      if (cull.contains(w.pos)) _draw.add((w.pos.dy, _K.waste, w));
    }
    final showBeeju = !(g.stage == Stage.intro && g.stageTime < 2.9);
    if (showBeeju) _draw.add((s.pos.dy + 0.1, _K.beeju, null));
    _draw.add((WorldLayout.station.dy, _K.station, null));
    _draw.add((WorldLayout.compost.dy, _K.compost, null));
    _draw.add((WorldLayout.handPump.dy, _K.pump, null));
    for (final l in WorldLayout.lamps) {
      _draw.add((l.dy, _K.lamp, l));
    }
    for (final b in WorldLayout.benches) {
      _draw.add((b.dy, _K.bench, b));
    }
    for (final tor in s.tornados) {
      _draw.add((tor.pos.dy, _K.tornado, tor));
    }
    for (final d in s.rain) {
      if (d.delay <= 0) _draw.add((d.pos.dy + 1, _K.garbage, d));
    }
    for (final taxi in _taxis) {
      if (taxi.x > view.left - 200 && taxi.x < view.right + 200) {
        _draw.add((taxi.y, _K.taxi, taxi));
      }
    }
    _draw.sort((a, b) => a.$1.compareTo(b.$1));

    for (final (_, kind, obj) in _draw) {
      switch (kind) {
        case _K.tree:
          final p = obj! as Plant;
          final v = g.treeVis[p.id];
          if (v == null) continue;
          canvas.save();
          canvas.translate(p.pos.dx, p.pos.dy);
          v.render(canvas);
          canvas.restore();
        case _K.waste:
          final w = obj! as WasteItem;
          final appear = Curves.easeOutBack.transform(math.min(1, w.age / 0.4));
          final near = (w.pos - s.pos).distance < s.config.pickupRadius * 1.6
              ? 1.0
              : 0.0;
          final hop = near * (math.sin(t * 8 + w.id) * 0.5 + 0.5) * 6;
          _p.color = const Color(0x2A000000);
          canvas.drawOval(
            Rect.fromCenter(
              center: w.pos,
              width: 34 * appear,
              height: 11 * appear,
            ),
            _p,
          );
          canvas.save();
          canvas.translate(w.pos.dx, w.pos.dy - 16 - hop);
          canvas.scale(appear);
          canvas.rotate(math.sin(w.id * 1.7) * 0.25);
          ItemArt.paintWaste(canvas, w.kind, 40, t: t);
          canvas.restore();
        case _K.beeju:
          _renderBeeju(canvas, t);
        case _K.station:
          canvas.save();
          canvas.translate(WorldLayout.station.dx, WorldLayout.station.dy);
          CityArt.paintCollectionStation(
            canvas,
            g.binBounce,
            g.binHighlight,
            t,
          );
          canvas.restore();
        case _K.compost:
          canvas.save();
          canvas.translate(WorldLayout.compost.dx, WorldLayout.compost.dy);
          CityArt.paintCompost(
            canvas,
            0.3 + s.compostFill * 0.7,
            g.compostGlow,
            t,
          );
          canvas.restore();
          if (g.compostGlow > 0.05) {
            canvas.save();
            canvas.translate(
              WorldLayout.compost.dx,
              WorldLayout.compost.dy - 86 + math.sin(t * 3) * 6,
            );
            canvas.scale(g.compostGlow);
            ItemArt.paintSeed(canvas, 34, glow: 1, t: t);
            canvas.restore();
          }
        case _K.pump:
          canvas.save();
          canvas.translate(WorldLayout.handPump.dx, WorldLayout.handPump.dy);
          CityArt.paintHandPump(
            canvas,
            g.pumpT > 0 ? (math.sin(g.pumpT * 18) * 0.5 + 0.5) : 0,
            g.pumpFlow,
            t,
          );
          canvas.restore();
        case _K.lamp:
          final l = obj! as Offset;
          canvas.save();
          canvas.translate(l.dx, l.dy);
          CityArt.paintStreetLamp(canvas, r, t);
          canvas.restore();
        case _K.bench:
          final b = obj! as Offset;
          canvas.save();
          canvas.translate(b.dx, b.dy);
          CityArt.paintBench(canvas);
          canvas.restore();
        case _K.tornado:
          final tor = obj! as Tornado;
          canvas.save();
          canvas.translate(tor.pos.dx, tor.pos.dy);
          DhuaanArt.paintTornado(
            canvas,
            t + tor.age,
            strength: math.min(1, tor.age * 2),
          );
          canvas.restore();
        case _K.garbage:
          final d = obj! as RainDrop;
          canvas.save();
          canvas.translate(d.pos.dx, d.pos.dy);
          DhuaanArt.paintGarbageDrop(canvas, t, fall: d.t);
          canvas.restore();
        case _K.taxi:
          final taxi = obj! as _Taxi;
          canvas.save();
          canvas.translate(taxi.x, taxi.y);
          CityArt.paintTaxi(canvas, taxi.wheel, facingLeft: taxi.speed < 0);
          canvas.restore();
      }
    }
  }

  void _renderBeeju(Canvas canvas, double t) {
    final pos = s.pos;
    // Intro: the falling golden seed.
    if (g.stage == Stage.intro && g.stageTime < 2.9) {
      final k = ((g.stageTime - 1.4) / 1.5).clamp(0.0, 1.0);
      if (k <= 0) return;
      canvas.save();
      canvas.translate(pos.dx, pos.dy - (1 - k * k) * 520);
      ItemArt.paintSeed(canvas, 30, glow: 1, t: t);
      canvas.restore();
      return;
    }
    // Golden life glow while awakening.
    if (g.stage == Stage.intro ||
        g.stage == Stage.title ||
        (g.stage == Stage.awakening && g.awaken < 1)) {
      final a = g.awaken;
      final pulse = 0.5 + 0.5 * math.sin(t * (2 + a * 8));
      final rad = 50 + a * 120 + pulse * 14;
      _p.shader = ui.Gradient.radial(pos + const Offset(0, -10), rad, [
        BeejuPalette.goldenLife.withValues(alpha: 0.35 + a * 0.4),
        BeejuPalette.goldenLife.withValues(alpha: 0),
      ]);
      canvas.drawCircle(pos + const Offset(0, -10), rad, _p);
      _p.shader = null;
      // Cracks and roots spreading through the soil.
      if (a > 0.15) {
        _stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..color = Color.lerp(
            const Color(0xFF3B2414),
            BeejuPalette.goldenLife,
            a,
          )!.withValues(alpha: 0.85);
        for (var i = 0; i < 7; i++) {
          final ang = i / 7 * math.pi * 2 + 0.3;
          final len = (a - 0.15) * 160 * (0.6 + (i % 3) * 0.2);
          final path = Path()..moveTo(pos.dx, pos.dy);
          path.quadraticBezierTo(
            pos.dx + math.cos(ang + 0.4) * len * 0.5,
            pos.dy + math.sin(ang + 0.4) * len * 0.22,
            pos.dx + math.cos(ang) * len,
            pos.dy + math.sin(ang) * len * 0.38,
          );
          canvas.drawPath(path, _stroke);
        }
      }
    }
    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    g.beeju.render(canvas);
    // Carried item / seed.
    final hand = g.beeju.handAnchor;
    final w = s.carriedWaste;
    if (w != null) {
      canvas.save();
      canvas.translate(hand.dx, hand.dy + math.sin(t * 5) * 3);
      ItemArt.paintWaste(canvas, w.kind, 46, t: t);
      canvas.restore();
    } else if (s.carry == Carry.seed) {
      canvas.save();
      canvas.translate(hand.dx, hand.dy + math.sin(t * 5) * 3);
      ItemArt.paintSeed(canvas, 30, glow: 1, t: t);
      canvas.restore();
    }
    // Ending: Beeju holds the seed out towards us before it flies.
    if (g.stage == Stage.ending && g.stageTime > 4.6 && g.seedFlight < 0) {
      canvas.save();
      canvas.translate(0, -52);
      ItemArt.paintSeed(
        canvas,
        16 + math.min(1, (g.stageTime - 4.6) / 0.6) * 8,
        glow: 1,
        t: t,
      );
      canvas.restore();
    }
    canvas.restore();
    if (s.shieldT > 0) {
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      DhuaanArt.paintRootShield(canvas, 90, math.min(1, s.shieldT * 2), t);
      canvas.restore();
    }
  }

  void _renderEffects(Canvas canvas, double t) {
    // Water stream from the coconut to the plant.
    final target = s.pourTarget == null
        ? null
        : s.plants.where((p) => p.id == s.pourTarget).firstOrNull;
    if (g.pourVisual > 0.05 && target != null) {
      final from = s.pos + g.beeju.pourSpout;
      final to = target.pos + const Offset(0, -6);
      final mid = Offset.lerp(from, to, 0.5)! + const Offset(0, -70);
      final path = Path()
        ..moveTo(from.dx, from.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, to.dx, to.dy);
      _stroke
        ..strokeWidth = 9 * g.pourVisual
        ..strokeCap = StrokeCap.round
        ..shader = null
        ..color = BeejuPalette.waterBlue.withValues(alpha: 0.75);
      canvas.drawPath(path, _stroke);
      _stroke
        ..strokeWidth = 3 * g.pourVisual
        ..color = const Color(0xCCFFFFFF);
      canvas.drawPath(path, _stroke);
      // droplets travelling along the stream
      for (var i = 0; i < 7; i++) {
        final k = (t * 1.8 + i / 7) % 1.0;
        final a = Offset.lerp(
          Offset.lerp(from, mid, k)!,
          Offset.lerp(mid, to, k)!,
          k,
        )!;
        _p.color = BeejuPalette.waterBlue;
        canvas.drawCircle(
          a + Offset(math.sin(i * 3.1 + t * 9) * 4, 0),
          3.5 * g.pourVisual,
          _p,
        );
      }
      if (_rng.nextDouble() < 0.4) g.particles.splash(to, n: 2);
    }
    // Charging: roots connect every living tree to Beeju, an orb forms.
    if (s.state == SessionState.charging || s.state == SessionState.finale) {
      final c = s.state == SessionState.finale ? 1.0 : s.charge;
      final orb = s.pos + const Offset(0, -165);
      for (final p in s.plants) {
        if (!p.alive || p.growth < 1) continue;
        final mid = Offset.lerp(p.pos, s.pos, 0.5)! + const Offset(0, 30);
        final path = Path()
          ..moveTo(p.pos.dx, p.pos.dy)
          ..quadraticBezierTo(mid.dx, mid.dy, s.pos.dx, s.pos.dy);
        _stroke
          ..strokeWidth = 4 + c * 4
          ..color = BeejuPalette.goldenLife.withValues(alpha: 0.2 + c * 0.6);
        canvas.drawPath(path, _stroke);
      }
      final rad = 18 + c * 46 + math.sin(t * 10) * 3;
      _p.shader = ui.Gradient.radial(
        orb,
        rad * 2.2,
        [
          const Color(0xFFFFFFFF),
          BeejuPalette.goldenLife,
          BeejuPalette.leafGreen.withValues(alpha: 0.5),
          BeejuPalette.leafGreen.withValues(alpha: 0),
        ],
        [0, 0.25, 0.55, 1],
      );
      canvas.drawCircle(orb, rad * 2.2, _p);
      _p.shader = null;
      if (_rng.nextDouble() < 0.5) {
        final a = _rng.nextDouble() * math.pi * 2;
        g.particles.emit(
          x: orb.dx + math.cos(a) * 120,
          y: orb.dy + math.sin(a) * 120,
          vx: -math.cos(a) * 200,
          vy: -math.sin(a) * 200,
          life: 0.55,
          size: 4,
          color: BeejuPalette.goldenLife,
          kind: PKind.sparkle,
        );
      }
    }
    // Smoke wave bodies.
    for (final w in s.waves) {
      if (w.telegraph < 1) continue;
      canvas.save();
      canvas.translate(WorldLayout.width / 2, w.y);
      DhuaanArt.paintSmokeWave(canvas, WorldLayout.width + 800, t);
      canvas.restore();
    }
  }

  void _renderFlying(Canvas canvas, double t) {
    for (final f in g.flying) {
      final k = Curves.easeInOutCubic.transform(f.t.clamp(0, 1));
      final p =
          Offset.lerp(f.from, f.to, k)! +
          Offset(0, -math.sin(k * math.pi) * 180);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(k * 6);
      canvas.scale(1 - k * 0.4);
      ItemArt.paintWaste(canvas, f.kind, 44, t: t);
      canvas.restore();
    }
  }

  void _renderBadges(Canvas canvas, double t) {
    if (g.stage != Stage.playing) return;
    for (final p in s.plants) {
      if (!p.alive) continue;
      final List<Color> badges = [];
      if (p.water < 0.35) badges.add(BeejuPalette.waterBlue);
      if (p.guard == GuardState.broken) badges.add(BeejuPalette.dangerCoral);
      if (p.plastic) badges.add(BeejuPalette.pollutionPurple);
      if (badges.isEmpty) continue;
      final h = 40 + (g.treeVis[p.id]?.growth ?? 1) * 52;
      final bob = math.sin(t * 4 + p.id) * 5;
      for (var i = 0; i < badges.length; i++) {
        final c = Offset(
          p.pos.dx + (i - (badges.length - 1) / 2) * 40,
          p.pos.dy - h - 30 + bob,
        );
        _badge(canvas, c, badges[i], t);
      }
    }
  }

  void _badge(Canvas canvas, Offset c, Color color, double t) {
    _p.color = const Color(0x33000000);
    canvas.drawCircle(c + const Offset(0, 3), 17, _p);
    _p.color = BeejuPalette.warmCream;
    canvas.drawCircle(c, 17, _p);
    _p.color = color;
    canvas.drawCircle(c, 13.5, _p);
    _p.color = BeejuPalette.warmCream;
    if (color == BeejuPalette.waterBlue) {
      final drop = Path()
        ..moveTo(c.dx, c.dy - 8)
        ..quadraticBezierTo(c.dx + 7, c.dy + 1, c.dx, c.dy + 7)
        ..quadraticBezierTo(c.dx - 7, c.dy + 1, c.dx, c.dy - 8);
      canvas.drawPath(drop, _p);
    } else if (color == BeejuPalette.dangerCoral) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: c + const Offset(0, -2),
            width: 4.5,
            height: 11,
          ),
          const Radius.circular(2),
        ),
        _p,
      );
      canvas.drawCircle(c + const Offset(0, 7), 2.6, _p);
    } else {
      _stroke
        ..strokeWidth = 2.6
        ..color = BeejuPalette.warmCream
        ..shader = null;
      canvas.drawLine(
        c + const Offset(-6, -6),
        c + const Offset(6, 6),
        _stroke,
      );
      canvas.drawLine(
        c + const Offset(6, -6),
        c + const Offset(-6, 6),
        _stroke,
      );
    }
  }

  void _renderSpeech(Canvas canvas) {
    if (g.speechT <= 0 || g.speech.isEmpty) return;
    if (_speechText != g.speech) {
      _speechText = g.speech;
      _speechTp = TextPainter(
        text: TextSpan(
          text: g.speech,
          style: const TextStyle(
            fontFamily: 'Arial Rounded MT Bold',
            fontSize: 22,
            color: BeejuPalette.nightForest,
            height: 1.2,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: 320);
    }
    final tp = _speechTp!;
    final a = math
        .min(1.0, math.min(g.speechT / 0.3, (3.2 - g.speechT) / 0.2))
        .clamp(0.0, 1.0);
    final c = s.pos + const Offset(0, -175);
    final rect = Rect.fromCenter(
      center: c,
      width: tp.width + 36,
      height: tp.height + 24,
    );
    canvas.saveLayer(
      rect.inflate(30),
      Paint()..color = Color.fromRGBO(0, 0, 0, a),
    );
    _p.color = const Color(0x33000000);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.shift(const Offset(0, 4)),
        const Radius.circular(22),
      ),
      _p,
    );
    _p.color = BeejuPalette.warmCream;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(22)),
      _p,
    );
    final tail = Path()
      ..moveTo(c.dx - 10, rect.bottom - 1)
      ..lineTo(c.dx, rect.bottom + 14)
      ..lineTo(c.dx + 10, rect.bottom - 1);
    canvas.drawPath(tail, _p);
    tp.paint(canvas, Offset(rect.left + 18, rect.top + 12));
    canvas.restore();
  }

  // ======================================================================
  // Screen space: grade, vignette, cinematic darkness, the seed transfer.
  // ======================================================================

  void _renderScreen(Canvas canvas, double t) {
    final size = g.cam.screen;
    final full = Offset.zero & size;
    CityArt.paintForeground(canvas, size, r, t);

    // Colour grade: smog when polluted, warm gold when thriving.
    final smog = (1 - r / 100).clamp(0.0, 1.0);
    if (smog > 0.01) {
      _p.color = const Color(0xFF4A3D58).withValues(alpha: 0.2 * smog);
      canvas.drawRect(full, _p);
    }
    if (r > 60) {
      _p.color = BeejuPalette.goldenLife.withValues(
        alpha: 0.05 * (r - 60) / 40,
      );
      canvas.drawRect(full, _p);
    }
    final boss = g.dhuaan.rise * s.bossHp;
    if (boss > 0.01 && !s.bossDefeated) {
      _p.color = BeejuPalette.pollutionPurple.withValues(alpha: 0.18 * boss);
      canvas.drawRect(full, _p);
    }
    if (s.heatWave > 0) {
      _p.color = const Color(
        0xFFFF8A3D,
      ).withValues(alpha: 0.08 + 0.03 * math.sin(t * 5));
      canvas.drawRect(full, _p);
    }

    // Vignette
    if (_vignetteSize != size) {
      _vignetteSize = size;
      _vignette = ui.Gradient.radial(
        size.center(Offset.zero),
        size.longestSide * 0.62,
        [
          const Color(0x00000000),
          const Color(0x00000000),
          const Color(0x66000000),
        ],
        [0, 0.6, 1],
      );
    }
    _p.shader = _vignette;
    canvas.drawRect(full, _p);
    _p.shader = null;

    // Cinematic spotlight / darkness.
    double dark = 0;
    double spot = 0;
    if (g.stage == Stage.intro) {
      dark = g.stageTime < 1.3
          ? 1
          : (1 - (g.stageTime - 1.3) / 2).clamp(0.55, 1.0);
      spot = 160;
    } else if (g.stage == Stage.title) {
      dark = 0.55;
      spot = 220;
    } else if (g.stage == Stage.awakening) {
      final k = g.awaken < 1 ? 0.0 : (g.stageTime / 2.2).clamp(0.0, 1.0);
      dark = 0.55 * (1 - k) * (1 - g.awaken * 0.4);
      spot = 220 + g.awaken * 220 + k * 900;
    } else if (g.stage == Stage.ending && g.stageTime > 3) {
      dark = ((g.stageTime - 3) / 2).clamp(0.0, 0.45);
      spot = 300;
    }
    if (dark > 0.01) {
      final c = g.cam.worldToScreen(s.pos + const Offset(0, -30));
      _p.shader = ui.Gradient.radial(
        c,
        spot * 2.4 + 1,
        [
          const Color(0x00000000),
          Color.fromRGBO(0, 0, 0, dark * 0.6),
          Color.fromRGBO(0, 0, 0, dark),
        ],
        [0.0, 0.42, 1.0],
      );
      canvas.drawRect(full, _p);
      _p.shader = null;
      if (dark >= 1) {
        _p.color = const Color(0xFF000000);
        canvas.drawRect(full, _p);
      }
    }

    // Letterbox for cinematic moments.
    final lb = (g.stage == Stage.intro || g.stage == Stage.ending)
        ? size.height * 0.07
        : 0.0;
    if (lb > 0) {
      _p.color = const Color(0xFF000000);
      canvas.drawRect(Rect.fromLTWH(0, 0, size.width, lb), _p);
      canvas.drawRect(Rect.fromLTWH(0, size.height - lb, size.width, lb), _p);
    }

    // The seed flies out of the screen, towards the player's phone.
    if (g.seedFlight >= 0 && g.seedFlight < 1) {
      final k = Curves.easeInCubic.transform(g.seedFlight);
      final from = g.cam.worldToScreen(s.pos + const Offset(0, -52));
      final to = Offset(size.width / 2, size.height * 1.15);
      final p =
          Offset.lerp(from, to, k)! +
          Offset(0, -math.sin(k * math.pi) * size.height * 0.25);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      final sc = 1 + k * 9;
      canvas.scale(sc);
      ItemArt.paintSeed(canvas, 24, glow: 1, t: t);
      canvas.restore();
    }
  }
}
