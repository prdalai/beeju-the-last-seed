import 'dart:async';
import 'dart:math' as math;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flame/game.dart';
import 'package:flame/events.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../audio/audio_director.dart';
import '../debug/autopilot.dart';
import '../networking/game_server.dart';
import '../overlays/hud_model.dart';
import '../services/nature_narrator.dart';
import '../services/window_service.dart';
import 'art/city_art.dart';
import 'art/dhuaan_art.dart';
import 'art/tree_art.dart';
import 'camera/game_camera.dart';
import 'particles/particles.dart';
import 'systems/config.dart';
import 'systems/events.dart';
import 'systems/session.dart';
import 'world/layout.dart';
import 'world/world_renderer.dart';

/// An item flying from Beeju's hands into a bin.
class FlyingItem {
  FlyingItem(this.kind, this.from, this.to, this.bin, {this.duration = 0.55});
  final WasteKind kind;
  final Offset from;
  final Offset to;
  final WasteBin bin;
  final double duration;
  double t = 0;
}

/// BEEJU — the macOS game host. Owns the authoritative [GameSession], the
/// local WebSocket server, presentation state and the stage flow
/// (intro → title/pairing → awakening → play → ending → report).
class BeejuGame extends FlameGame with KeyboardEvents {
  BeejuGame({this.devMode = kDebugMode, bool demo = false}) : demoMode = demo;

  final bool devMode;
  bool demoMode;
  Autopilot? autopilot = const bool.fromEnvironment('AUTOPILOT')
      ? Autopilot()
      : null;

  final GameServer server = GameServer(
    port: int.tryParse(const String.fromEnvironment('PORT')) ?? BeejuNet.defaultPort,
  );
  final AudioDirector audio = AudioDirector();
  final NatureNarrator narrator = NatureNarrator();
  final GameCamera cam = GameCamera();
  final ParticleSystem particles = ParticleSystem();
  final FloatingTexts texts = FloatingTexts();
  late final WorldRenderer world_ = WorldRenderer(this);

  late GameSession session = _newSession();

  // ---------------- presentation state ----------------
  Stage stage = Stage.intro;
  double stageTime = 0;
  double awaken = 0;
  bool _awakenHeld = false;
  bool _awakened = false;
  double _heartbeatT = 0;
  double hitPause = 0;
  bool userPaused = false;
  bool controllerLost = false;
  bool reducedMotion = false;
  double time = 0;

  final BeejuRig beeju = BeejuRig();
  final DhuaanRig dhuaan = DhuaanRig();
  final Map<int, TreeVisual> treeVis = {};
  final List<double> binBounce = [0, 0, 0, 0];
  WasteBin? binHighlight;
  double _binHighlightT = 0;
  final List<FlyingItem> flying = [];
  final List<(Offset, double)> ripples = [];
  double pumpT = 0;
  double pumpFlow = 0;
  double finalWave = -1; // radius of the final green wave, -1 = none
  double pourVisual = 0;
  double compostGlow = 0;
  double seedFlight = -1; // ending seed flight progress
  bool seedSent = false;
  double bossDefeatAnim = 0;
  String speech = '';
  double speechT = 0;
  double _lastNarration = -99;
  double _footstepT = 0;
  bool _footAlt = false;
  bool _bossArrived = false;
  int _lastTick = -1;

  // keyboard
  final Set<LogicalKeyboardKey> _keys = {};
  bool _spaceHeld = false;

  // HUD
  final ValueNotifier<HudSnapshot> hud = ValueNotifier(const HudSnapshot());
  final ValueNotifier<GameBanner?> banner = ValueNotifier(null);
  final ValueNotifier<ReportData?> report = ValueNotifier(null);
  final ValueNotifier<String?> devPanel = ValueNotifier(null);
  int _bannerId = 0;
  double _hudT = 0;
  String playerName = 'Guardian';

  // controller sync
  ControllerMode? _sentMode;
  String _sentModeKey = '';
  StateMsg? _sentState;
  double _stateT = 0;

  // perf
  /// Periodic `perf ...` log lines: on in dev mode, AUTOPILOT or PERF builds.
  late final bool perfLog =
      devMode ||
      const bool.fromEnvironment('AUTOPILOT') ||
      const bool.fromEnvironment('PERF');
  int _ftBuildUs = 0, _ftRasterUs = 0, _ftRasterMaxUs = 0, _ftCount = 0;
  void _onTimings(List<FrameTiming> ts) {
    for (final t in ts) {
      _ftBuildUs += t.buildDuration.inMicroseconds;
      final r = t.rasterDuration.inMicroseconds;
      _ftRasterUs += r;
      if (r > _ftRasterMaxUs) _ftRasterMaxUs = r;
      _ftCount++;
    }
  }

  final List<double> frameTimes = List.filled(120, 0);
  int _frameIdx = 0;

  GameSession _newSession() => GameSession(
    config: demoMode ? const GameConfig.demo() : const GameConfig(),
    seed: demoMode ? 42 : DateTime.now().millisecondsSinceEpoch & 0xffff,
  );

  @override
  Color backgroundColor() => const Color(0xFF0A1A15);

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    if (perfLog) SchedulerBinding.instance.addTimingsCallback(_onTimings);
    CityArt.warmUp();
    server
      ..onJoin = _onJoin
      ..onLeave = _onLeave
      ..onMessage = _onMessage;
    unawaited(server.start());
    unawaited(audio.init());
    unawaited(narrator.init());
    _resetVisuals();
    cam.target = _introFocus;
    cam.targetZoom = 2.6;
    cam.snap();
    beeju.awaken = 0;
  }

  static const Offset _introFocus = Offset(1150, 540);

  // ======================================================================
  // Stage flow
  // ======================================================================

  void _setStage(Stage s) {
    stage = s;
    stageTime = 0;
    _publishHud(force: true);
  }

  void skip() {
    switch (stage) {
      case Stage.intro:
        _setStage(Stage.title);
      case Stage.title:
      case Stage.awakening:
        _finishAwakening(instant: true);
      case Stage.ending:
        _showReport();
      case Stage.report:
      case Stage.gameOver:
        restart();
      case Stage.playing:
        break;
    }
  }

  void _finishAwakening({bool instant = false}) {
    awaken = 1;
    beeju.awaken = 1;
    if (!_awakened) {
      _awakened = true;
      beeju.play(BeejuState.wake);
      audio.play(Sfx.seedCrack);
      audio.play(Sfx.beejuChirp, volume: 0.9);
      particles.burst(
        session.pos + const Offset(0, -10),
        BeejuPalette.goldenLife,
        n: 30,
        speed: 220,
      );
      particles.leaves(session.pos, n: 10, z: 20);
      _haptic(HapticPattern.growth);
    }
    if (stage != Stage.awakening) _setStage(Stage.awakening);
    stageTime = instant ? 6 : 0;
  }

  void _startRound() {
    session.start();
    _setStage(Stage.playing);
    cam.targetZoom = 1;
    cam.followSpeed = 4.5;
  }

  /// Play again with the same player (skips the intro).
  void restart({bool keepAwake = true}) {
    session = _newSession();
    _resetVisuals();
    report.value = null;
    beeju.play(BeejuState.idle);
    beeju.awaken = 1;
    awaken = 1;
    _awakened = true;
    cam.target = session.pos;
    cam.targetZoom = 1;
    _setStage(Stage.playing);
    session.start();
    audio.play(Sfx.phaseStart);
  }

  /// Back to the title for a new player.
  void newPlayer() {
    session = _newSession();
    _resetVisuals();
    report.value = null;
    server.resetPlayers();
    for (final c in List.of(server.conns)) {
      c.close();
    }
    awaken = 0;
    _awakened = false;
    beeju.awaken = 0;
    beeju.play(BeejuState.seed);
    cam.target = _introFocus;
    cam.targetZoom = 2.6;
    _setStage(Stage.title);
  }

  void _resetVisuals() {
    treeVis.clear();
    flying.clear();
    ripples.clear();
    particles.clear();
    finalWave = -1;
    seedFlight = -1;
    seedSent = false;
    bossDefeatAnim = 0;
    dhuaan
      ..hp = 1
      ..rise = 0
      ..defeat = 0
      ..attack = DhuaanAttack.none;
    _bossArrived = false;
    speech = '';
    controllerLost = false;
    userPaused = false;
    _sentMode = null;
    _sentModeKey = '';
    for (var i = 0; i < 4; i++) {
      binBounce[i] = 0;
    }
  }

  void _showReport() {
    if (stage == Stage.report) return;
    final s = session.stats;
    final rank = session.rank;
    final data = ReportData(
      playerName: playerName,
      score: session.score,
      accuracy: s.accuracy,
      correct: s.correct,
      wrong: s.wrong,
      planted: s.seedsPlanted,
      surviving: s.treesSurviving,
      rescued: s.treesRescued,
      restoration: session.restoration,
      rank: rank.title,
      performance: rank.performance,
      maxCombo: s.maxCombo,
      message: _finalMessage ?? narrator.localFinal(s.toJson()),
      demo: demoMode,
    );
    report.value = data;
    server.sendPrimary(
      VictoryMsg(score: session.score, rank: rank.title, message: data.message),
    );
    _setStage(Stage.report);
  }

  String? _finalMessage;

  // ======================================================================
  // Update
  // ======================================================================

  @override
  void update(double dt) {
    final sw = Stopwatch()..start();
    super.update(dt);
    _update(dt);
    _updUs += sw.elapsedMicroseconds;
  }

  int _updUs = 0;

  void _update(double dt) {
    final rawDt = dt;
    dt = math.min(dt, 1 / 12); // only clamp real hitches
    time += dt;
    stageTime += dt;
    frameTimes[_frameIdx++ % frameTimes.length] = rawDt;
    if (perfLog && _frameIdx % 300 == 0) {
      final n = math.max(1, _ftCount);
      debugPrint(
        'perf fps=${fps.toStringAsFixed(1)} worst=${worstFrameMs.toStringAsFixed(1)}ms '
        'build=${(_ftBuildUs / n / 1000).toStringAsFixed(2)} raster=${(_ftRasterUs / n / 1000).toStringAsFixed(2)} '
        'rasterMax=${(_ftRasterMaxUs / 1000).toStringAsFixed(1)} '
        'particles=${particles.count} stage=${stage.name} phase=${session.phase} upd=${(_updUs / 300000).toStringAsFixed(2)} ms: ${world_.perfReport()}',
      );
      _updUs = 0;
      _ftBuildUs = _ftRasterUs = _ftRasterMaxUs = _ftCount = 0;
    }

    cam.screen = Size(size.x, size.y);
    cam.reducedMotion = reducedMotion;
    particles.density = reducedMotion ? 0.4 : 1;

    switch (stage) {
      case Stage.intro:
        _updateIntro(dt);
      case Stage.title:
        _updateTitle(dt);
      case Stage.awakening:
        _updateAwakening(dt);
      case Stage.playing:
        _updatePlaying(dt);
      case Stage.ending:
        _updateEnding(dt);
      case Stage.report:
      case Stage.gameOver:
        session.update(dt);
        _updateCommon(dt);
    }

    cam.update(dt);
    particles.update(dt);
    texts.update(dt);
    audio.update(dt);
    _syncController(dt);
    _hudT += dt;
    if (_hudT > 0.05) {
      _hudT = 0;
      _publishHud();
    }
  }

  void _updateIntro(double dt) {
    audio.setMusicMood(
      restoration: 0,
      boss: false,
      playing: false,
      title: stageTime > 9,
    );
    audio.setLoop('amb_city', math.min(0.4, stageTime / 8));
    // heartbeat in the dark
    if (stageTime < 9) {
      _heartbeatT -= dt;
      if (_heartbeatT <= 0) {
        _heartbeatT = 1.25;
        audio.play(Sfx.heartbeat, volume: 0.5);
      }
    }
    cam.target = _introFocus + Offset(0, -30 + stageTime * 3);
    cam.targetZoom = 2.6 + stageTime * 0.02;
    cam.zoomSpeed = 0.8;
    if (stageTime > 2.9 && stageTime - dt <= 2.9) {
      particles.burst(
        session.pos,
        BeejuPalette.goldenLife,
        n: 18,
        speed: 120,
        z: 4,
      );
      particles.dust(session.pos, n: 8);
      audio.play(Sfx.seedCrack, volume: 0.5);
    }
    _updateCommon(dt);
    if (stageTime > 12.5) _setStage(Stage.title);
  }

  void _updateTitle(double dt) {
    audio.setMusicMood(
      restoration: 0,
      boss: false,
      playing: false,
      title: true,
    );
    cam.target = _introFocus + const Offset(0, -20);
    cam.targetZoom = 2.2;
    _updateCommon(dt);
    // A connected phone, or holding Space, starts the awakening.
    if (server.primary != null ||
        _spaceHeld ||
        (autopilot != null && stageTime > 1.5)) {
      _setStage(Stage.awakening);
    }
  }

  void _updateAwakening(double dt) {
    audio.setMusicMood(
      restoration: 0,
      boss: false,
      playing: false,
      title: true,
    );
    if (!_awakened) {
      final holding = _awakenHeld || _spaceHeld || autopilot != null;
      awaken = holding
          ? math.min(1, awaken + dt / 3.2)
          : math.max(0, awaken - dt * 0.25);
      beeju.awaken = awaken * 0.95;
      // Accelerating heartbeat, synchronised to the phone.
      final bpm = 50 + awaken * 110;
      _heartbeatT -= dt;
      if (_heartbeatT <= 0 && (holding || awaken > 0.05)) {
        _heartbeatT = 60 / bpm;
        audio.play(Sfx.heartbeat, volume: 0.4 + awaken * 0.6);
        _haptic(HapticPattern.heartbeat, intensity: 0.4 + awaken * 0.6);
        if (awaken > 0.3) {
          particles.dust(session.pos, n: 2, color: const Color(0xFF8A6A4A));
        }
      }
      if (holding && time % 0.1 < dt) {
        particles.emit(
          x: session.pos.dx + particles.r(-40, 40),
          y: session.pos.dy + particles.r(-6, 6),
          z: 2,
          vz: particles.r(30, 90),
          life: 1.2,
          size: 3,
          color: BeejuPalette.goldenLife,
          kind: PKind.sparkle,
        );
      }
      cam.target = session.pos + Offset(0, -40 - awaken * 20);
      cam.targetZoom = 2.4 + awaken * 0.5;
      cam.zoomSpeed = 1.5;
      if (awaken >= 1) _finishAwakening();
    } else {
      // Camera pullback, wave, go.
      cam.zoomSpeed = 0.9;
      cam.target = session.pos + const Offset(0, -40);
      cam.targetZoom = stageTime < 1.4 ? 2.6 : 1.0;
      if (stageTime > 2.0 && stageTime - dt <= 2.0) {
        beeju.play(BeejuState.wave);
        audio.play(Sfx.beejuHappy);
        _showBanner(
          'Shake. Plant. Protect.',
          'Help Beeju bring Upwan Valley back to life',
          BannerTone.good,
        );
      }
      if (stageTime > 4.2) _startRound();
    }
    _updateCommon(dt);
  }

  void _updatePlaying(double dt) {
    if (userPaused || controllerLost) {
      _updateCommon(dt, frozen: true);
      return;
    }
    _applyKeyboard();
    autopilot?.drive(session, dt);
    if (hitPause > 0) {
      hitPause -= dt;
    } else {
      session.update(dt);
    }
    _handleEvents(session.drainEvents());
    _updateCommon(dt);

    // Camera: follow Beeju, look ahead, show the sky during the boss.
    final look = Offset(session.vel.dx * 0.25, session.vel.dy * 0.18);
    var target = session.pos + look + const Offset(0, -30);
    var zoom = 1.0;
    if (session.phase == 4) {
      target = Offset(target.dx, target.dy - 140);
      zoom = 0.86;
    }
    if (session.pouring && session.pourTarget != null) {
      final t = session.plants.firstWhere((p) => p.id == session.pourTarget);
      target = Offset.lerp(session.pos, t.pos, 0.5)! + const Offset(0, -60);
      zoom = 1.25;
    }
    if (session.state == SessionState.charging) zoom = 0.92;
    if (session.state == SessionState.finale) {
      target = Offset(WorldLayout.width / 2, 420);
      zoom = 0.62;
    }
    cam.target = target;
    cam.targetZoom = zoom;
    cam.zoomSpeed = 2;

    audio.setMusicMood(
      restoration: session.restoration,
      boss: session.phase == 4 && !session.bossDefeated,
      playing: true,
    );
    audio.setLoop('water_pour', session.pouring ? 0.7 : 0);
    audio.setLoop(
      'energy_charge',
      session.holdingHeart ? 0.35 + session.charge * 0.5 : 0,
    );

    // Countdown ticks in the last 5 seconds of each phase.
    final left = session.phaseTimeLeft.ceil();
    if (left <= 5 &&
        left != _lastTick &&
        session.state == SessionState.playing &&
        left > 0) {
      _lastTick = left;
      if (session.phase < 4) audio.play(Sfx.countdownTick, volume: 0.5);
    }
  }

  void _updateEnding(double dt) {
    session.update(dt);
    _handleEvents(session.drainEvents());
    _updateCommon(dt);
    audio.setMusicMood(restoration: 100, boss: false, playing: true);
    audio.setLoop('water_pour', 0);
    audio.setLoop('energy_charge', 0);
    beeju.velocity = Offset.zero;
    // 0–3 s celebrate, 3–5 s camera to Beeju, 4 s offer seed, 6–7.2 seed flies.
    if (stageTime < 3) {
      cam.target = session.pos + const Offset(0, -120);
      cam.targetZoom = 0.9;
      if (time % 0.25 < dt) {
        particles.leaves(
          session.pos + Offset(particles.r(-500, 500), particles.r(-200, 200)),
          n: 2,
          z: 200,
        );
      }
    } else {
      cam.zoomSpeed = 0.7;
      cam.target = session.pos + const Offset(0, -55);
      cam.targetZoom = 3.0;
    }
    if (stageTime > 4.0 && stageTime - dt <= 4.0) {
      beeju.play(BeejuState.offerSeed);
      audio.setLoop('music_full', 0);
      audio.setLoop('music_mid', 0.25);
    }
    if (stageTime > 6.0 && seedFlight < 0) {
      seedFlight = 0;
      audio.play(Sfx.whoosh);
    }
    if (seedFlight >= 0 && seedFlight < 1) {
      seedFlight = math.min(1, seedFlight + dt / 1.2);
      if (seedFlight >= 1 && !seedSent) {
        seedSent = true;
        _haptic(HapticPattern.heartbeat);
        audio.play(Sfx.heartbeat);
      }
    }
    if (stageTime > 12.5) _showReport();
  }

  void _updateCommon(double dt, {bool frozen = false}) {
    // Beeju rig inputs
    if (!frozen) {
      beeju.velocity = stage == Stage.playing ? session.vel : Offset.zero;
      beeju.health = session.health;
      beeju.carrying = session.carry != Carry.none;
      beeju.backpackWater = session.water;
      pourVisual +=
          ((session.pouring ? 1.0 : 0.0) - pourVisual) * math.min(1, dt * 8);
      beeju.pour = pourVisual;
      beeju.charge = session.state == SessionState.charging
          ? math.max(0.15, session.charge)
          : 0;
      final near = session.wasteNear(260);
      beeju.lookAt = near != null
          ? near.pos - session.pos
          : (session.phase == 4 ? WorldLayout.bossHome - session.pos : null);
      if (session.pourTarget != null) {
        final t = session.plants
            .where((p) => p.id == session.pourTarget)
            .firstOrNull;
        if (t != null) beeju.facingLeft = t.pos.dx < session.pos.dx;
      }
    }
    beeju.update(dt);

    // Footsteps
    final speed = session.vel.distance;
    if (stage == Stage.playing && speed > 60) {
      _footstepT -= dt * (speed / 300);
      if (_footstepT <= 0) {
        _footstepT = 0.32;
        _footAlt = !_footAlt;
        audio.play(_footAlt ? Sfx.footstep1 : Sfx.footstep2, volume: 0.35);
        particles.dust(
          session.pos + Offset(_footAlt ? -8 : 8, 0),
          n: 2,
          color: Color.lerp(
            const Color(0xFFC9B89A),
            BeejuPalette.mint,
            session.restoration / 100,
          )!,
        );
      }
    }

    // Trees
    for (final p in session.plants) {
      final v = treeVis.putIfAbsent(
        p.id,
        () => TreeVisual(p.species, seed: p.id * 31),
      );
      v.growth += (p.growth - v.growth) * math.min(1, dt * 6);
      v.health = p.alive ? p.health : 0.02;
      v.thirst = (1 - p.water / 0.6).clamp(0.0, 1.0);
      v.guard = p.guard;
      v.plastic = p.plastic;
      final healthy = p.alive && p.health > 0.8 && p.water > 0.5;
      v.glow +=
          ((healthy ? 0.6 : 0.0) +
              (session.state == SessionState.charging
                  ? session.charge * 0.6
                  : 0) -
              v.glow) *
          math.min(1, dt * 2);
      final watering = session.pourTarget == p.id;
      v.rootGlow +=
          ((watering || finalWave >= 0 ? 1.0 : 0.0) - v.rootGlow) *
          math.min(1, dt * 3);
      v.wet += ((watering ? 1.0 : p.water * 0.5) - v.wet) * math.min(1, dt * 2);
      v.bloom +=
          ((session.bossDefeated ? 1.0 : 0.0) - v.bloom) *
          math.min(1, dt * 0.8);
      v.update(dt, wind: 0.3 + (session.phase == 4 ? 0.5 : 0));
    }

    // Bins / flying items
    for (var i = 0; i < 4; i++) {
      binBounce[i] = math.max(0, binBounce[i] - dt * 2.2);
    }
    if (_binHighlightT > 0) {
      _binHighlightT -= dt;
      if (_binHighlightT <= 0) binHighlight = null;
    }
    for (final f in List.of(flying)) {
      f.t += dt / f.duration;
      if (f.t >= 1) {
        flying.remove(f);
        binBounce[f.bin.index] = 1;
        particles.burst(
          f.to,
          ItemArt.binColor(f.bin),
          n: 14,
          speed: 140,
          z: 10,
        );
        particles.burst(f.to, BeejuPalette.goldenLife, n: 6, speed: 90, z: 10);
      }
    }
    // Ripples
    for (var i = ripples.length - 1; i >= 0; i--) {
      final (c, a) = ripples[i];
      final na = a + dt * 0.7;
      if (na >= 1) {
        ripples.removeAt(i);
      } else {
        ripples[i] = (c, na);
      }
    }
    if (time % 1.7 < dt && ripples.length < 6) {
      final l = WorldLayout.lake;
      ripples.add((
        Offset(
          l.left + l.width * (0.25 + particles.r(0, 0.5)),
          l.top + l.height * (0.3 + particles.r(0, 0.4)),
        ),
        0,
      ));
    }
    pumpT = math.max(0, pumpT - dt);
    pumpFlow = math.max(0, pumpFlow - dt * 0.8);
    compostGlow +=
        ((session.seedReady && session.phase >= 2 ? 1.0 : 0.0) - compostGlow) *
        math.min(1, dt * 3);

    // Boss visuals
    final bossOn =
        session.phase == 4 && stage == Stage.playing || bossDefeatAnim > 0;
    dhuaan.rise +=
        ((bossOn && !session.bossDefeated ? 1.0 : 0.0) - dhuaan.rise) *
        math.min(1, dt * 0.8);
    dhuaan.hp = session.bossHp;
    dhuaan.lookAt = session.pos - WorldLayout.bossHome;
    dhuaan.attack = switch (session.telegraph) {
      BossAttackKind.garbageRain => DhuaanAttack.garbageRain,
      BossAttackKind.tornado => DhuaanAttack.tornado,
      BossAttackKind.smokeWave => DhuaanAttack.smokeWave,
      null => DhuaanAttack.none,
    };
    dhuaan.attackProgress = session.telegraph == null
        ? 0
        : math.min(1, dhuaan.attackProgress + dt / 1.2);
    if (session.bossDefeated) {
      bossDefeatAnim = math.min(1, bossDefeatAnim + dt / 3);
      dhuaan.defeat = bossDefeatAnim;
    }
    dhuaan.update(dt);
    if (finalWave >= 0) {
      finalWave += dt * 1400;
      if (finalWave > 3200) finalWave = -1;
    }

    // Ambient pollution / life particles
    final r = session.restoration / 100;
    if (!reducedMotion && particles.count < 600) {
      final view = cam.visibleWorld;
      if (particles.r(0, 1) < (1 - r) * 0.5) {
        particles.emit(
          x: particles.r(view.left, view.right),
          y: particles.r(view.top, view.bottom),
          z: particles.r(10, 120),
          vx: particles.r(10, 40),
          vz: particles.r(-5, 5),
          life: 3,
          size: particles.r(1.5, 3),
          color: const Color(0x55B8A99A),
        );
      }
      if (particles.r(0, 1) < r * 0.35) {
        particles.emit(
          x: particles.r(view.left, view.right),
          y: particles.r(view.top, view.bottom),
          z: particles.r(10, 140),
          vx: particles.r(-15, 15),
          vz: particles.r(-6, 12),
          life: 3.5,
          size: particles.r(1.5, 2.6),
          color: const Color(0xAAFFE89A),
        );
      }
    }
    if (speechT > 0) speechT -= dt;
    world_.update(dt);
  }

  // ======================================================================
  // Events → feedback (visual + character + sound + haptic + consequence)
  // ======================================================================

  void _handleEvents(List<GameEvent> events) {
    for (final e in events) {
      switch (e) {
        case PhaseStarted(:final phase):
          _lastTick = -1;
          audio.play(Sfx.phaseStart);
          server.broadcast(PhaseMsg(index: phase, title: phaseTitle(phase)));
          _showBanner(
            phaseTitle(phase),
            phaseSubtitle(phase),
            phase == 4 ? BannerTone.boss : BannerTone.info,
          );
          if (phase == 4 && !_bossArrived) {
            _bossArrived = true;
            audio.play(Sfx.bossArrival);
            cam.impulse(10, duration: 1.2);
            _haptic(HapticPattern.bossStep);
            _narrate('boss');
          }
        case WastePicked(:final pos):
          beeju.play(BeejuState.collect);
          audio.play(Sfx.pickup);
          particles.dust(pos, n: 4);
          particles.burst(pos, BeejuPalette.warmCream, n: 6, speed: 80, z: 10);
          _haptic(HapticPattern.pickup);
        case WasteSorted(
          :final kind,
          :final correct,
          :final correctBin,
          :final points,
          :final chosen,
        ):
          if (correct) {
            final to = WorldLayout.station + _binOpening(chosen);
            flying.add(
              FlyingItem(kind, session.pos + beeju.handAnchor, to, chosen),
            );
            beeju.play(BeejuState.throwItem);
            audio.play(Sfx.sortCorrect);
            texts.add(
              '+$points',
              session.pos + const Offset(0, -130),
              BeejuPalette.goldenLife,
            );
            _haptic(HapticPattern.correct);
            server.sendPrimary(
              FeedbackMsg(
                kind: FeedbackKind.correct,
                text: '${correctBin.label}!',
                bin: correctBin,
              ),
            );
            hitPause = 0.05;
            if (session.stats.correct == 1 || session.stats.correct % 4 == 0) {
              _narrate('sorted');
            }
          } else {
            beeju.play(BeejuState.sneeze);
            audio.play(Sfx.sortWrong);
            binHighlight = correctBin;
            _binHighlightT = 2.4;
            binBounce[correctBin.index] = 0.6;
            if (points != 0) {
              texts.add(
                '$points',
                session.pos + const Offset(0, -130),
                BeejuPalette.dangerCoral,
                size: 24,
              );
            }
            texts.add(
              'Try ${correctBin.label}',
              session.pos + const Offset(0, -165),
              BeejuPalette.warmCream,
              size: 22,
              life: 1.8,
            );
            _haptic(HapticPattern.wrong);
            server.sendPrimary(
              FeedbackMsg(
                kind: FeedbackKind.wrong,
                text: 'Not quite — try ${correctBin.label}',
                bin: correctBin,
              ),
            );
          }
        case ComboReached(:final count, :final points):
          audio.play(Sfx.combo);
          beeju.play(BeejuState.celebrate);
          texts.add(
            'COMBO x$count  +$points',
            session.pos + const Offset(0, -200),
            BeejuPalette.leafGreen,
            size: 34,
            life: 1.8,
          );
          particles.burst(
            session.pos + const Offset(0, -60),
            BeejuPalette.leafGreen,
            n: 30,
            speed: 260,
            z: 60,
          );
          _showBanner('Combo x$count!', 'Five right in a row', BannerTone.good);
          server.sendPrimary(
            FeedbackMsg(kind: FeedbackKind.combo, text: 'Combo x$count!'),
          );
          _haptic(HapticPattern.special);
        case WaterFilled(:final atPump):
          audio.play(Sfx.waterFill);
          if (atPump) {
            pumpT = 1;
            pumpFlow = 1;
          } else {
            ripples.add((session.pos + const Offset(0, 40), 0));
          }
          particles.splash(
            atPump
                ? WorldLayout.handPump + const Offset(20, 0)
                : session.pos + const Offset(0, 20),
            n: 14,
          );
          texts.add(
            'Water!',
            session.pos + const Offset(0, -130),
            BeejuPalette.waterBlue,
            size: 26,
          );
          _haptic(HapticPattern.pickup);
          server.sendPrimary(
            const FeedbackMsg(kind: FeedbackKind.info, text: 'Coconut full!'),
          );
        case WaterEmpty():
          _haptic(HapticPattern.waterEmpty);
          server.sendPrimary(
            const FeedbackMsg(
              kind: FeedbackKind.waterEmpty,
              text: 'Out of water — refill at the pump',
            ),
          );
          texts.add(
            'Empty!',
            session.pos + const Offset(0, -130),
            BeejuPalette.warmCream,
            size: 22,
          );
        case SeedTaken():
          audio.play(Sfx.pickup);
          particles.burst(
            WorldLayout.compost + const Offset(0, -40),
            BeejuPalette.goldenLife,
            n: 12,
          );
          _haptic(HapticPattern.pickup);
        case SeedPlanted(:final pos, :final points):
          beeju.play(BeejuState.plant);
          audio.play(Sfx.plant);
          particles.burst(
            pos,
            BeejuPalette.goldenLife,
            n: 24,
            speed: 170,
            z: 8,
          );
          particles.dust(pos, n: 8, color: const Color(0xFF7A5434));
          texts.add(
            '+$points',
            pos + const Offset(0, -80),
            BeejuPalette.goldenLife,
          );
          cam.impulse(2);
          _haptic(HapticPattern.plant);
          server.sendPrimary(
            const FeedbackMsg(kind: FeedbackKind.planted, text: 'Planted!'),
          );
          _narrate('planted');
        case PlantWatered(:final pos, :final points):
          audio.play(Sfx.treeGrow);
          beeju.play(BeejuState.celebrate);
          particles.leaves(pos, n: 14, z: 80);
          particles.burst(
            pos + const Offset(0, -60),
            BeejuPalette.leafGreen,
            n: 18,
            speed: 150,
            z: 60,
          );
          texts.add(
            '+$points',
            pos + const Offset(0, -150),
            BeejuPalette.waterBlue,
          );
          cam.impulse(1.5);
          _haptic(HapticPattern.growth);
          server.sendPrimary(
            const FeedbackMsg(
              kind: FeedbackKind.watered,
              text: 'It\'s growing!',
            ),
          );
          _narrate('watered');
        case TreeStageReached(:final stage, :final pos):
          if (stage >= 2) particles.leaves(pos, n: 6, z: 40 + stage * 40.0);
          server.sendPrimary(
            FeedbackMsg(kind: FeedbackKind.grown, text: treeStageNames[stage]),
          );
        case TreeRescued(:final pos, :final points):
          audio.play(Sfx.rescue);
          beeju.play(BeejuState.celebrate);
          texts.add(
            'Rescued! +$points',
            pos + const Offset(0, -200),
            BeejuPalette.goldenLife,
            size: 32,
            life: 1.8,
          );
          particles.burst(
            pos + const Offset(0, -100),
            BeejuPalette.goldenLife,
            n: 30,
            speed: 220,
            z: 100,
          );
          _showBanner(
            'Old friend rescued',
            'Caring for existing trees matters most',
            BannerTone.good,
          );
          _haptic(HapticPattern.growth);
          server.sendPrimary(
            const FeedbackMsg(
              kind: FeedbackKind.rescued,
              text: 'You saved an old tree!',
            ),
          );
          _narrate('rescued');
        case GuardRepaired(:final pos, :final points):
          audio.play(Sfx.repair);
          beeju.play(BeejuState.plant);
          texts.add(
            'Repaired +$points',
            pos + const Offset(0, -120),
            BeejuPalette.warmCream,
            size: 26,
          );
          particles.burst(
            pos + const Offset(0, -30),
            const Color(0xFFDDE3E8),
            n: 14,
            speed: 160,
            z: 30,
          );
          _haptic(HapticPattern.correct);
          server.sendPrimary(
            const FeedbackMsg(
              kind: FeedbackKind.repaired,
              text: 'Guard fixed!',
            ),
          );
        case PlasticCleared(:final pos, :final points):
          audio.play(Sfx.pickup);
          texts.add(
            '+$points',
            pos + const Offset(0, -110),
            BeejuPalette.warmCream,
            size: 24,
          );
          particles.dust(pos, n: 6);
        case HazardStarted(:final kind):
          switch (kind) {
            case HazardKind.heatWave:
              _showBanner(
                'Heat wave!',
                'Thirsty trees dry out fast',
                BannerTone.warn,
              );
            case HazardKind.guardBroken:
              audio.play(Sfx.repair, volume: 0.5);
              _showBanner(
                'A tree guard broke',
                'Repair it before the tree gets hurt',
                BannerTone.warn,
              );
            case HazardKind.plastic:
              _showBanner(
                'Plastic around the roots',
                'Clear it and sort it',
                BannerTone.warn,
              );
          }
          _haptic(HapticPattern.select);
        case TreeLost(:final pos):
          particles.leaves(pos, n: 10, z: 60);
          particles.smoke(pos, n: 4, color: const Color(0x887C7684));
          texts.add(
            'A tree was lost',
            pos + const Offset(0, -120),
            BeejuPalette.dangerCoral,
            size: 22,
            life: 2,
          );
        case BeejuHurt():
          beeju.play(BeejuState.hurt);
          audio.play(Sfx.beejuHurt);
          cam.impulse(9);
          hitPause = 0.08;
          particles.smoke(session.pos + const Offset(0, -40), n: 6, size: 14);
          _haptic(HapticPattern.damage);
          server.sendPrimary(
            const FeedbackMsg(kind: FeedbackKind.hurt, text: 'Ouch!'),
          );
        case ShieldRaised():
          audio.play(Sfx.shield);
          _haptic(HapticPattern.special);
        case AttackTelegraphed(:final kind):
          audio.play(Sfx.bossAttack, volume: 0.8);
          dhuaan.attackProgress = 0;
          _haptic(HapticPattern.bossStep, intensity: 0.6);
          if (kind == BossAttackKind.smokeWave) {
            server.sendPrimary(
              const FeedbackMsg(
                kind: FeedbackKind.info,
                text: 'Smoke wave — Shield!',
              ),
            );
          }
        case AttackImpact(:final kind, :final pos):
          cam.impulse(kind == BossAttackKind.smokeWave ? 4 : 5);
          particles.smoke(pos, n: 6, size: 22);
          if (kind == BossAttackKind.garbageRain) particles.dust(pos, n: 10);
        case TornadoBurst(:final pos, :final points):
          audio.play(Sfx.splash);
          audio.play(Sfx.bossHit);
          particles.splash(pos, n: 24);
          particles.burst(
            pos + const Offset(0, -60),
            BeejuPalette.waterBlue,
            n: 20,
            speed: 220,
            z: 60,
          );
          texts.add(
            'Burst! +$points',
            pos + const Offset(0, -150),
            BeejuPalette.waterBlue,
            size: 28,
          );
          dhuaan.hit();
          _haptic(HapticPattern.special);
        case BossDamaged():
          dhuaan.hit();
          audio.play(Sfx.bossHit, volume: 0.6);
        case ChargeAvailable():
          _showBanner(
            'Hold the heart!',
            'Every tree you saved lends its strength',
            BannerTone.good,
          );
          audio.play(Sfx.phaseStart);
          _haptic(HapticPattern.charging);
        case ChargeFull():
          _haptic(HapticPattern.charging);
          audio.play(Sfx.beejuChirp);
          server.sendPrimary(
            const ModeMsg(mode: ControllerMode.charge, prompt: 'Release!'),
          );
          _sentModeKey = 'charge:Release!';
        case FinalReleased():
          finalWave = 0;
          audio.play(Sfx.energyRelease);
          audio.setLoop('energy_charge', 0);
          cam.impulse(14, duration: 0.8);
          _haptic(HapticPattern.special);
          beeju.play(BeejuState.celebrate);
        case BossDefeated(:final points):
          audio.play(Sfx.bossDefeat);
          texts.add(
            'Dhuaan defeated! +$points',
            session.pos + const Offset(0, -220),
            BeejuPalette.goldenLife,
            size: 36,
            life: 2.5,
          );
          for (var i = 0; i < 6; i++) {
            particles.burst(
              WorldLayout.bossHome +
                  Offset(particles.r(-200, 200), particles.r(-80, 80)),
              i.isEven ? BeejuPalette.goldenLife : BeejuPalette.leafGreen,
              n: 20,
              speed: 260,
              z: 0,
            );
          }
        case RoundWon():
          beeju.play(BeejuState.victoryDance);
          audio.play(Sfx.victory);
          _haptic(HapticPattern.victory);
          _finalMessage = null;
          narrator.finalMessage(session.stats.toJson()).then((m) {
            _finalMessage = m;
            final r = report.value;
            if (r != null) report.value = r.withMessage(m);
          });
          _setStage(Stage.ending);
        case RoundLost():
          beeju.play(BeejuState.curl);
          audio.play(Sfx.beejuHurt);
          server.sendPrimary(const GameOverMsg());
          _setStage(Stage.gameOver);
      }
    }
  }

  Offset _binOpening(WasteBin b) => world_.binOpening(b);

  void _narrate(String moment) {
    if (time - _lastNarration < 7) return;
    _lastNarration = time;
    narrator.react(
      moment,
      {
        'score': session.score,
        'phase': session.phase,
        'restoration': session.restoration.round(),
        'treesPlanted': session.stats.seedsPlanted,
      },
      (line) {
        speech = line;
        speechT = 3.2;
        audio.play(Sfx.beejuChirp, volume: 0.6);
      },
    );
  }

  void _showBanner(String title, String subtitle, BannerTone tone) {
    banner.value = GameBanner(title, subtitle, ++_bannerId, tone: tone);
  }

  static String phaseTitle(int p) => switch (p) {
    1 => 'Clean the City',
    2 => 'Give Life',
    3 => 'Protect What You Plant',
    4 => 'Defeat Dhuaan',
    _ => '',
  };

  static String phaseSubtitle(int p) => switch (p) {
    1 => 'Pick up waste and sort it right',
    2 => 'Take seeds from the compost, plant and water them',
    3 => 'Thirsty trees, broken guards, plastic at the roots',
    4 => 'The smoke monster rises. Shield, burst, and hold on',
    _ => '',
  };

  // ======================================================================
  // Input: keyboard
  // ======================================================================

  @override
  KeyEventResult onKeyEvent(
    KeyEvent event,
    Set<LogicalKeyboardKey> keysPressed,
  ) {
    _keys
      ..clear()
      ..addAll(keysPressed);
    final down = event is KeyDownEvent;
    final up = event is KeyUpEvent;
    final k = event.logicalKey;

    if (k == LogicalKeyboardKey.space) {
      if (down) {
        _spaceHeld = true;
        _onPrimaryPress(fromKeyboard: true);
      } else if (up) {
        _spaceHeld = false;
        if (session.state == SessionState.charging) session.holdHeart(false);
      }
      return KeyEventResult.handled;
    }
    if (!down) return KeyEventResult.handled;

    if (k == LogicalKeyboardKey.keyE) _onPrimaryPress(fromKeyboard: true);
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      if (stage == Stage.report) {
        restart();
      } else {
        skip();
      }
    }
    if (k == LogicalKeyboardKey.escape && stage == Stage.playing) {
      userPaused = !userPaused;
    }
    if (k == LogicalKeyboardKey.keyR &&
        (stage == Stage.playing ||
            stage == Stage.report ||
            stage == Stage.gameOver)) {
      restart();
    }
    if (k == LogicalKeyboardKey.keyN && stage == Stage.report) newPlayer();
    if (k == LogicalKeyboardKey.keyF) {
      unawaited(WindowService.toggleFullScreen());
    }
    if (k == LogicalKeyboardKey.keyM) audio.toggleMute();
    if (k == LogicalKeyboardKey.keyL) {
      final langs = NarratorLanguage.values;
      narrator.language = langs[(narrator.language.index + 1) % langs.length];
    }
    if (k == LogicalKeyboardKey.keyG &&
        (stage == Stage.title || stage == Stage.intro)) {
      demoMode = !demoMode;
      session = _newSession();
      _resetVisuals();
    }
    if (k == LogicalKeyboardKey.keyV) reducedMotion = !reducedMotion;
    if (k == LogicalKeyboardKey.shiftLeft || k == LogicalKeyboardKey.shiftRight) {
      session.pressPower();
    }
    if (k == LogicalKeyboardKey.keyP) session.shake();
    const sortKeys = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
    ];
    final si = sortKeys.indexOf(k);
    if (si >= 0 && session.carriedWasteId != null) {
      session.sort(session.carriedWasteId!, WasteBin.values[si]);
    }

    if (devMode) _devKey(k);
    return KeyEventResult.handled;
  }

  void _devKey(LogicalKeyboardKey k) {
    if (k == LogicalKeyboardKey.f1) {
      devPanel.value = devPanel.value == 'character' ? null : 'character';
    }
    if (k == LogicalKeyboardKey.f2) {
      devPanel.value = devPanel.value == 'network' ? null : 'network';
    }
    if (k == LogicalKeyboardKey.f3) {
      devPanel.value = devPanel.value == 'perf' ? null : 'perf';
    }
    if (k == LogicalKeyboardKey.f4) session.debugSpawnWaste();
    if (k == LogicalKeyboardKey.f5) session.debugPlant();
    if (k == LogicalKeyboardKey.f6) session.skipPhase();
    if (k == LogicalKeyboardKey.f7) session.debugBoss();
    if (k == LogicalKeyboardKey.f8) session.debugVictory();
    if (k == LogicalKeyboardKey.f9) newPlayer();
    if (k == LogicalKeyboardKey.f11) {
      autopilot = autopilot == null ? Autopilot() : null;
    }
    if (k == LogicalKeyboardKey.f10) {
      demoMode = true;
      restart();
    }
  }

  void _onPrimaryPress({bool fromKeyboard = false}) {
    switch (stage) {
      case Stage.intro:
        if (fromKeyboard) skip();
      case Stage.title:
        _setStage(Stage.awakening);
      case Stage.awakening:
        break; // hold handled in update
      case Stage.playing:
        if (userPaused || controllerLost) {
          userPaused = false;
          controllerLost = false;
          return;
        }
        if (session.state == SessionState.charging) {
          session.holdHeart(true);
          return;
        }
        final mode = session.controllerMode;
        if (mode == ControllerMode.plant) {
          session.shake();
        } else if (mode == ControllerMode.pour &&
            session.contextAction == ActionKind.none) {
          // Space held pours (handled in _applyKeyboard).
        } else {
          session.pressAction();
        }
      case Stage.ending:
        break;
      case Stage.report:
      case Stage.gameOver:
        restart();
    }
  }

  void _applyKeyboard() {
    var x = 0.0, y = 0.0;
    if (_keys.contains(LogicalKeyboardKey.keyA) ||
        _keys.contains(LogicalKeyboardKey.arrowLeft)) {
      x -= 1;
    }
    if (_keys.contains(LogicalKeyboardKey.keyD) ||
        _keys.contains(LogicalKeyboardKey.arrowRight)) {
      x += 1;
    }
    if (_keys.contains(LogicalKeyboardKey.keyW) ||
        _keys.contains(LogicalKeyboardKey.arrowUp)) {
      y -= 1;
    }
    if (_keys.contains(LogicalKeyboardKey.keyS) ||
        _keys.contains(LogicalKeyboardKey.arrowDown)) {
      y += 1;
    }
    if (x != 0 || y != 0) session.setMove(x, y);
    if (_spaceHeld && session.controllerMode == ControllerMode.pour) {
      session.setPour(1);
    }
    if (_spaceHeld &&
        session.state == SessionState.charging &&
        !session.holdingHeart) {
      session.holdHeart(true);
    }
  }

  // ======================================================================
  // Input: network
  // ======================================================================

  void _onJoin(ControllerConn c) {
    _sentMode = null;
    _sentModeKey = '';
    _sentState = null;
    if (c.slot != 0) {
      c.send(
        const ModeMsg(
          mode: ControllerMode.lobby,
          prompt: 'Cheer Beeju on! (multiplayer coming soon)',
        ),
      );
      return;
    }
    playerName = c.name;
    audio.play(Sfx.beejuChirp, volume: 0.7);
    _haptic(HapticPattern.heartbeat);
    if (controllerLost) {
      controllerLost = false;
      _showBanner('Controller back', 'Let\'s keep going', BannerTone.good);
    }
  }

  void _onLeave(ControllerConn c) {
    if (c.slot != 0) return;
    if (stage == Stage.playing && session.isPlaying) {
      controllerLost = true;
      session.setMove(0, 0);
    }
    _awakenHeld = false;
  }

  void _onMessage(ControllerConn c, BeejuMessage m) {
    if (c.slot != 0) return; // single-player: only P1 drives Beeju
    switch (m) {
      case MoveMsg(:final x, :final y):
        if (stage == Stage.playing) session.setMove(x, y);
      case ActionMsg(:final action):
        switch (action) {
          case ControllerAction.primary:
            if (stage == Stage.playing &&
                session.state != SessionState.charging) {
              if (controllerLost || userPaused) {
                controllerLost = false;
                userPaused = false;
              } else {
                session.pressAction();
              }
            }
          case ControllerAction.power:
            session.pressPower();
          case ControllerAction.skip:
            skip();
          case ControllerAction.replay:
            if (stage == Stage.report || stage == Stage.gameOver) restart();
          case ControllerAction.newPlayer:
            if (stage == Stage.report || stage == Stage.gameOver) newPlayer();
        }
      case SortMsg(:final itemId, :final bin):
        session.sort(itemId, bin);
      case ShakeMsg():
        session.shake();
      case TiltMsg(:final pour):
        session.setPour(pour);
      case HoldMsg(:final down, :final target):
        switch (target) {
          case HoldTarget.awaken:
            _awakenHeld = down;
            if (down && stage == Stage.title) _setStage(Stage.awakening);
          case HoldTarget.heart:
            session.holdHeart(down);
          case HoldTarget.pour:
            if (!down) session.setPour(0);
          case HoldTarget.repair:
            break; // repair is driven by the primary action; ignore to avoid double counting
        }
      case CalibrateMsg():
        break;
      default:
        break;
    }
  }

  // ======================================================================
  // Output: controller sync
  // ======================================================================

  void _haptic(HapticPattern p, {double intensity = 1}) {
    server.sendPrimary(HapticMsg(pattern: p, intensity: intensity));
  }

  void _syncController(double dt) {
    final c = server.primary;
    if (c == null) return;
    // Mode
    ModeMsg mode;
    switch (stage) {
      case Stage.intro:
        mode = const ModeMsg(
          mode: ControllerMode.lobby,
          prompt: 'Look at the big screen',
        );
      case Stage.title:
      case Stage.awakening:
        mode = _awakened
            ? const ModeMsg(
                mode: ControllerMode.lobby,
                prompt: 'Beeju is awake!',
              )
            : const ModeMsg(
                mode: ControllerMode.awaken,
                prompt: 'Hold to give life',
              );
      case Stage.playing:
        if (controllerLost || userPaused) {
          mode = const ModeMsg(mode: ControllerMode.paused, prompt: 'Paused');
        } else {
          final m = session.controllerMode;
          final w = session.carriedWaste;
          mode = switch (m) {
            ControllerMode.sort => ModeMsg(
              mode: m,
              prompt: 'Where does it go?',
              itemId: w?.id,
              itemKind: w?.kind,
            ),
            ControllerMode.plant => const ModeMsg(
              mode: ControllerMode.plant,
              prompt: 'Shake gently to plant',
            ),
            ControllerMode.pour => const ModeMsg(
              mode: ControllerMode.pour,
              prompt: 'Tilt to pour',
            ),
            ControllerMode.charge => ModeMsg(
              mode: m,
              prompt: session.charge >= 1 ? 'Release!' : 'Hold the heart',
            ),
            _ => ModeMsg(mode: m),
          };
        }
      case Stage.ending:
        mode = seedSent
            ? const ModeMsg(
                mode: ControllerMode.seedGift,
                prompt: 'Will you save yours?',
              )
            : const ModeMsg(mode: ControllerMode.lobby, prompt: '');
      case Stage.report:
        mode = const ModeMsg(mode: ControllerMode.report);
      case Stage.gameOver:
        mode = const ModeMsg(
          mode: ControllerMode.gameOver,
          prompt: 'Beeju curled into a seed',
        );
    }
    final key = '${mode.mode.name}:${mode.prompt}:${mode.itemId}';
    if (key != _sentModeKey) {
      _sentModeKey = key;
      _sentMode = mode.mode;
      c.send(mode);
    }
    // State at ~15 Hz when changed
    _stateT += dt;
    if (_stateT >= 1 / 15) {
      _stateT = 0;
      final s = StateMsg(
        phase: stage == Stage.playing ? session.phase : 0,
        timeLeft: session.timeLeft,
        score: session.score,
        combo: session.combo,
        health: session.health,
        water: session.water,
        restoration: session.restoration,
        action: stage == Stage.playing
            ? session.contextAction
            : ActionKind.none,
        carry: session.carry,
        charge: stage == Stage.awakening ? awaken : session.charge,
        pouring: session.pouring,
      );
      if (s != _sentState) {
        _sentState = s;
        c.send(s);
      }
    }
    // Gentle water-flow haptics while pouring.
    if (session.pouring && time % 0.35 < dt) {
      _haptic(HapticPattern.waterFlow, intensity: 0.5);
    }
  }

  ControllerMode? get sentMode => _sentMode;

  // ======================================================================
  // Rendering
  // ======================================================================

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    world_.render(canvas);
  }

  // ======================================================================
  // HUD publishing
  // ======================================================================

  void _publishHud({bool force = false}) {
    final p = server.pairing;
    String hint = '';
    String hintKey = '';
    if (stage == Stage.playing && session.isPlaying) {
      final a = session.contextAction;
      final m = session.controllerMode;
      if (m == ControllerMode.sort) {
        hint = 'Sort it on your phone';
        hintKey = '1-4';
      } else if (m == ControllerMode.plant) {
        hint = 'Shake gently to plant';
        hintKey = 'P';
      } else if (m == ControllerMode.pour && a == ActionKind.none) {
        hint = 'Tilt your phone to pour';
        hintKey = 'Hold Space';
      } else if (m == ControllerMode.charge) {
        hint = session.charge >= 1 ? 'Release!' : 'Hold the heart';
        hintKey = 'Hold Space';
      } else if (a != ActionKind.none) {
        hint = a.label;
        hintKey = 'Space';
      } else if (session.carry == Carry.seed) {
        hint = 'Find an empty soil bed';
      } else if (session.phase == 2 &&
          session.water <= 0 &&
          session.plants.any((p) => p.alive && p.water < 0.5)) {
        hint = 'Fill your coconut at the pump or lake';
      }
    }
    final (introLine, introAlpha) = _introText();
    final (endLine, endAlpha) = _endingText();
    hud.value = HudSnapshot(
      stage: stage,
      stageTime: stageTime,
      phase: session.phase,
      phaseTitle: phaseTitle(session.phase),
      timeLeft: session.timeLeft,
      phaseTimeLeft: session.phaseTimeLeft,
      phaseDuration: session.config.phaseDuration,
      score: session.score,
      combo: session.combo,
      health: session.health,
      restoration: session.restoration,
      bossHp: session.bossHp,
      bossPresence: session.bossPresence,
      charge: session.charge,
      charging: session.state == SessionState.charging,
      hint: hint,
      hintKey: hintKey,
      connected: server.primary != null,
      pairingUrl: p.toString(),
      host: p.host,
      code: p.code,
      port: p.port,
      awaken: awaken,
      paused: userPaused,
      controllerLost: controllerLost,
      demo: demoMode,
      serverError: server.error,
      introLine: introLine,
      introLineAlpha: introAlpha,
      logoReveal: stage == Stage.intro
          ? ((stageTime - 8.6) / 2.4).clamp(0.0, 1.0)
          : 1,
      endingLine: endLine,
      endingAlpha: endAlpha,
      narratorOnline: narrator.online,
      language: narrator.language.label,
      muted: audio.muted.value,
      reducedMotion: reducedMotion,
    );
  }

  (String, double) _introText() {
    if (stage != Stage.intro) return ('', 0);
    double fade(double a, double b) {
      final t = stageTime;
      if (t < a || t > b) return 0;
      return math.min(1, math.min((t - a) / 0.9, (b - t) / 0.9));
    }

    if (stageTime < 6.2) {
      return ('Mumbai has forgotten how to breathe.', fade(3.2, 6.2));
    }
    return ('One seed remembers.', fade(6.4, 8.8));
  }

  (String, double) _endingText() {
    if (stage != Stage.ending || seedFlight < 1) return ('', 0);
    return (
      'You saved my world.',
      ((stageTime - 7.2) / 1.2).clamp(0.0, 1.0).toDouble(),
    );
  }

  double get fps {
    final valid = frameTimes.where((t) => t > 0).toList();
    if (valid.isEmpty) return 0;
    return 1 / (valid.reduce((a, b) => a + b) / valid.length);
  }

  double get worstFrameMs =>
      frameTimes.fold<double>(0, (a, b) => math.max(a, b)) * 1000;

  @override
  void onRemove() {
    if (perfLog) SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    unawaited(server.stop());
    unawaited(audio.dispose());
    narrator.dispose();
    super.onRemove();
  }
}
