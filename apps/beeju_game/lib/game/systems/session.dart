import 'dart:math' as math;
import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';

import '../art/tree_art.dart';
import '../world/layout.dart';
import 'config.dart';
import 'events.dart';
import 'stats.dart';

/// A waste item lying in the world (or carried by Beeju).
class WasteItem {
  WasteItem(this.id, this.kind, this.pos, {this.fromBoss = false});
  final int id;
  final WasteKind kind;
  Offset pos;
  final bool fromBoss;
  double age = 0;
}

/// A planted or pre-existing tree.
class Plant {
  Plant({
    required this.id,
    required this.species,
    required this.pos,
    required this.existing,
    this.patch = -1,
    this.growth = 0,
    this.water = 0.3,
    this.health = 1,
  }) : growthTarget = growth;

  final int id;
  final TreeSpecies species;
  final Offset pos;
  final bool existing;

  /// Index into [WorldLayout.soilPatches], or -1 for an existing tree.
  final int patch;

  double growth;
  double growthTarget;
  double water;
  double health;
  GuardState guard = GuardState.none;
  bool plastic = false;
  bool alive = true;
  bool rescued = false;
  double lastWaterReward = -999;
  bool _wasThirsty = true;

  int get stage => growth.floor().clamp(0, 4);
  bool get thirsty => water < 0.98;
  bool get needsCare =>
      alive && (water < 0.4 || guard == GuardState.broken || plastic);

  /// Contribution to the forest (0..1).
  double get vitality => alive ? (growth / 4) * (0.3 + 0.7 * health) : 0;
}

class Tornado {
  Tornado(this.pos, this.targetTree);
  Offset pos;
  final int targetTree;
  double age = 0;
}

class RainDrop {
  RainDrop(this.pos, this.delay);
  final Offset pos;
  double delay;
  double t = 0;
  static const double radius = 85;
}

class SmokeWave {
  SmokeWave(this.y);
  double y;
  double telegraph = 0;
  bool hitBeeju = false;
}

enum SessionState { ready, playing, charging, finale, won, lost }

/// The authoritative, deterministic BEEJU game model. No Flutter/Flame
/// dependencies beyond dart:ui geometry, so it is fully unit-testable.
class GameSession {
  GameSession({this.config = const GameConfig(), int seed = 7})
    : _rng = math.Random(seed) {
    _setup();
  }

  final GameConfig config;
  final math.Random _rng;
  final GameStats stats = GameStats();
  final List<GameEvent> _events = [];

  // ---------------- state ----------------
  SessionState state = SessionState.ready;
  int phase = 0;
  double phaseTime = 0;
  double time = 0;
  int score = 0;
  int combo = 0;

  Offset pos = const Offset(1150, 580);
  Offset vel = Offset.zero;
  Offset _move = Offset.zero;
  double _moveAt = -1;

  Carry carry = Carry.none;
  int? carriedWasteId;
  double water = 0;
  double health = 1;
  double _damage = 0;
  double _invuln = 0;
  double shieldT = 0;
  double shieldCooldown = 0;

  double _pourInput = 0;
  double _pourAt = -1;
  bool pouring = false;
  int? pourTarget;

  final List<WasteItem> waste = [];
  final List<Plant> plants = [];
  int _nextId = 1;
  double _trickle = 0;

  bool seedReady = false;
  double _seedTimer = 0;
  double compostFill = 0;

  double heatWave = 0;
  double _hazardTimer = 4;

  // boss
  double bossHp = 1;
  double bossPresence = 0;
  double _attackTimer = 3;
  int _attackIndex = 0;
  BossAttackKind? telegraph;
  final List<Tornado> tornados = [];
  final List<RainDrop> rain = [];
  final List<SmokeWave> waves = [];
  bool chargeAvailable = false;
  bool holdingHeart = false;
  double charge = 0;
  bool _chargeFullSent = false;
  double _finaleT = 0;
  bool bossDefeated = false;

  /// Smoothed restoration 0..100 for display; [restorationTarget] is exact.
  double restoration = 0;
  double restorationTarget = 0;

  // ---------------- derived ----------------
  double get timeLeft => phase == 0
      ? config.roundDuration
      : math.max(
          0,
          (4 - phase) * config.phaseDuration +
              (config.phaseDuration - phaseTime),
        );

  double get phaseTimeLeft => math.max(0, config.phaseDuration - phaseTime);

  WasteItem? get carriedWaste => carriedWasteId == null
      ? null
      : waste.where((w) => w.id == carriedWasteId).firstOrNull;

  Iterable<WasteItem> get groundWaste =>
      waste.where((w) => w.id != carriedWasteId);

  bool get isPlaying =>
      state == SessionState.playing || state == SessionState.charging;

  List<GameEvent> drainEvents() {
    final out = List<GameEvent>.of(_events);
    _events.clear();
    return out;
  }

  // ======================================================================
  // Setup
  // ======================================================================

  void _setup() {
    for (final (p, species) in WorldLayout.existingTrees) {
      final plant = Plant(
        id: _nextId++,
        species: species,
        pos: p,
        existing: true,
        growth: 2,
        water: 0.32,
        health: 0.55,
      )..guard = GuardState.intact;
      plants.add(plant);
    }
    // Each existing tree starts with a different problem.
    plants[0].guard = GuardState.broken; // neem
    plants[1].plastic = true; // mango
    plants[3].guard = GuardState.broken; // apta

    if (config.demo) {
      // Predictable first interactions right next to Beeju.
      _spawnWaste(WasteKind.bananaPeel, pos + const Offset(95, 30));
      _spawnWaste(WasteKind.plasticBottle, pos + const Offset(-120, 70));
      _spawnWaste(WasteKind.battery, pos + const Offset(40, 170));
    }
    while (waste.length < config.initialWaste) {
      _spawnWaste(_randomKind(), _randomFreeSpot());
    }
    _recomputeRestoration();
    restoration = restorationTarget;
    health = _envHealth;
  }

  WasteKind _randomKind() {
    // Weighted: mostly everyday wet/dry, some special and sanitary.
    final r = _rng.nextDouble();
    final pool = r < 0.42
        ? const [
            WasteKind.bananaPeel,
            WasteKind.appleCore,
            WasteKind.vegScraps,
            WasteKind.teaLeaves,
            WasteKind.leftoverFood,
          ]
        : r < 0.82
        ? const [
            WasteKind.plasticBottle,
            WasteKind.cardboard,
            WasteKind.newspaper,
            WasteKind.metalCan,
            WasteKind.packaging,
          ]
        : r < 0.93
        ? const [WasteKind.battery, WasteKind.brokenPhone, WasteKind.bulb]
        : const [WasteKind.sanitaryPad, WasteKind.diaper];
    return pool[_rng.nextInt(pool.length)];
  }

  Offset _randomFreeSpot() {
    for (var i = 0; i < 60; i++) {
      final p = Offset(
        WorldLayout.walkable.left +
            60 +
            _rng.nextDouble() * (WorldLayout.walkable.width - 120),
        WorldLayout.walkable.top +
            80 +
            _rng.nextDouble() * (WorldLayout.walkable.height - 140),
      );
      if (_insideLake(p, 40)) continue;
      if ((p - WorldLayout.station).distance < 230) continue;
      if ((p - WorldLayout.compost).distance < 120) continue;
      if ((p - WorldLayout.handPump).distance < 110) continue;
      if (plants.any((t) => (t.pos - p).distance < 110)) continue;
      if (WorldLayout.soilPatches.any((s) => (s - p).distance < 90)) continue;
      if (waste.any((w) => (w.pos - p).distance < 90)) continue;
      return p;
    }
    return Offset(
      400 + _rng.nextDouble() * 1600,
      400 + _rng.nextDouble() * 300,
    );
  }

  WasteItem _spawnWaste(WasteKind kind, Offset p, {bool fromBoss = false}) {
    final w = WasteItem(_nextId++, kind, p, fromBoss: fromBoss);
    waste.add(w);
    return w;
  }

  static bool _insideLake(Offset p, double margin) {
    final r = WorldLayout.lake.inflate(margin);
    final dx = (p.dx - r.center.dx) / (r.width / 2);
    final dy = (p.dy - r.center.dy) / (r.height / 2);
    return dx * dx + dy * dy <= 1;
  }

  // ======================================================================
  // Flow
  // ======================================================================

  void start() {
    if (state != SessionState.ready) return;
    state = SessionState.playing;
    _enterPhase(1);
  }

  void _enterPhase(int p) {
    phase = p;
    phaseTime = 0;
    combo = combo; // combos carry across phases
    if (p == 2) {
      seedReady = true;
    }
    if (p == 3) _hazardTimer = 2.5;
    if (p == 4) {
      _attackTimer = 3.0;
      telegraph = null;
    }
    _events.add(PhaseStarted(p));
  }

  /// Advance to the next phase immediately (dev shortcut F6).
  void skipPhase() {
    if (!isPlaying) return;
    if (phase < 4) {
      _enterPhase(phase + 1);
    } else if (!chargeAvailable) {
      phaseTime = config.phaseDuration - config.finalChargeAt;
    }
  }

  // ======================================================================
  // Inputs (validated; the host calls these from network or keyboard)
  // ======================================================================

  /// Movement intent in [-1,1]². Expires after [BeejuNet.moveTimeout].
  void setMove(double x, double y) {
    final v = Offset(x.clamp(-1.0, 1.0), y.clamp(-1.0, 1.0));
    _move = v.distance > 1 ? v / v.distance : v;
    _moveAt = time;
  }

  /// Pour intent 0..1. Expires after [BeejuNet.pourTimeout].
  void setPour(double amount) {
    _pourInput = amount.clamp(0.0, 1.0);
    _pourAt = time;
  }

  ControllerMode get controllerMode {
    if (state == SessionState.charging) return ControllerMode.charge;
    if (!isPlaying) return ControllerMode.move;
    if (carry == Carry.waste) return ControllerMode.sort;
    if (carry == Carry.seed && _nearestFreePatch() != null) {
      return ControllerMode.plant;
    }
    if (water > 0 && _pourCandidate() != null) return ControllerMode.pour;
    return ControllerMode.move;
  }

  ActionKind get contextAction {
    if (!isPlaying || state == SessionState.charging) return ActionKind.none;
    if (carry == Carry.waste) return ActionKind.none;
    if (phase == 4 &&
        water >= config.burstCost &&
        _nearestTornado(170) != null) {
      return ActionKind.burst;
    }
    if (carry == Carry.none && _nearestWaste() != null) {
      return ActionKind.pickUp;
    }
    final t = _nearestTree(config.treeRadius, (p) => p.plastic);
    if (t != null && carry == Carry.none) return ActionKind.clear;
    if (_nearestTree(config.treeRadius, (p) => p.guard == GuardState.broken) !=
        null) {
      return ActionKind.repair;
    }
    if (water < 0.98 && _nearWater()) return ActionKind.fillWater;
    if (carry == Carry.none &&
        seedReady &&
        phase >= 2 &&
        (pos - WorldLayout.compost).distance < config.compostRadius) {
      return ActionKind.takeSeed;
    }
    return ActionKind.none;
  }

  /// The contextual action button / Space.
  void pressAction() {
    if (!isPlaying) return;
    switch (contextAction) {
      case ActionKind.pickUp:
        final w = _nearestWaste();
        if (w == null) return;
        carry = Carry.waste;
        carriedWasteId = w.id;
        stats.wasteCollected++;
        _events.add(WastePicked(w.id, w.kind, w.pos));
      case ActionKind.fillWater:
        water = 1;
        _events.add(
          WaterFilled(
            (pos - WorldLayout.handPump).distance < config.waterSourceRadius,
          ),
        );
      case ActionKind.takeSeed:
        carry = Carry.seed;
        seedReady = false;
        _seedTimer = 1.2;
        _events.add(const SeedTaken());
      case ActionKind.repair:
        final t = _nearestTree(
          config.treeRadius,
          (p) => p.guard == GuardState.broken,
        );
        if (t == null) return;
        t.guard = GuardState.intact;
        stats.guardsRepaired++;
        final pts = _addScore(config.scoring.repair);
        _events.add(GuardRepaired(t.id, t.pos, pts));
      case ActionKind.clear:
        final t = _nearestTree(config.treeRadius, (p) => p.plastic);
        if (t == null) return;
        t.plastic = false;
        final pts = _addScore(config.scoring.clearPlastic);
        _events.add(PlasticCleared(t.id, t.pos, pts));
        // The plastic becomes an item to sort.
        final w = _spawnWaste(WasteKind.packaging, t.pos);
        carry = Carry.waste;
        carriedWasteId = w.id;
        stats.wasteCollected++;
        _events.add(WastePicked(w.id, w.kind, w.pos));
      case ActionKind.burst:
        final tor = _nearestTornado(170);
        if (tor == null) return;
        tornados.remove(tor);
        water = math.max(0, water - config.burstCost);
        final pts = _addScore(config.scoring.burstHit);
        _damageBoss(0.06);
        _events.add(TornadoBurst(tor.pos, pts));
      case ActionKind.protect:
      case ActionKind.release:
      case ActionKind.none:
        break;
    }
  }

  /// Root shield (Shift / power button) in the boss phase.
  void pressPower() {
    if (!isPlaying || phase != 4 || shieldCooldown > 0) return;
    shieldT = config.shieldDuration;
    shieldCooldown = config.shieldCooldown;
    _events.add(const ShieldRaised());
  }

  /// Classify the carried item. Ignores stale/duplicate requests.
  void sort(int itemId, WasteBin bin) {
    if (!isPlaying || carry != Carry.waste || carriedWasteId != itemId) return;
    final w = carriedWaste;
    if (w == null) return;
    final correctBin = WasteRules.standard.binFor(w.kind);
    if (correctBin == bin) {
      waste.remove(w);
      carry = Carry.none;
      carriedWasteId = null;
      combo++;
      stats.correct++;
      stats.maxCombo = math.max(stats.maxCombo, combo);
      if (bin == WasteBin.wet) compostFill = math.min(1, compostFill + 0.2);
      final pts = _addScore(config.scoring.correctSort);
      if (phase == 4) _damageBoss(0.03);
      _events.add(
        WasteSorted(
          id: w.id,
          kind: w.kind,
          chosen: bin,
          correctBin: correctBin,
          correct: true,
          points: pts,
        ),
      );
      if (combo % config.scoring.comboEvery == 0) {
        final cp = _addScore(config.scoring.combo);
        stats.combos++;
        _events.add(ComboReached(combo, cp));
      }
    } else {
      combo = 0;
      stats.wrong++;
      final pts = _addScore(config.scoring.wrongSort);
      _events.add(
        WasteSorted(
          id: w.id,
          kind: w.kind,
          chosen: bin,
          correctBin: correctBin,
          correct: false,
          points: pts,
        ),
      );
    }
  }

  /// A gentle shake (or tap) while holding a seed next to soil.
  void shake() {
    if (!isPlaying || carry != Carry.seed) return;
    final patch = _nearestFreePatch();
    if (patch == null) return;
    const species = TreeSpecies.values;
    final plant = Plant(
      id: _nextId++,
      species: species[stats.seedsPlanted % species.length],
      pos: WorldLayout.soilPatches[patch],
      existing: false,
      patch: patch,
      growth: 0,
      water: 0.3,
      health: 1,
    )..growthTarget = 1.0;
    plants.add(plant);
    carry = Carry.none;
    stats.seedsPlanted++;
    final pts = _addScore(config.scoring.plant);
    _events.add(SeedPlanted(plant.id, plant.pos, pts));
  }

  /// Holding / releasing the heart during the final attack.
  void holdHeart(bool down) {
    if (state != SessionState.charging) return;
    if (down) {
      holdingHeart = true;
    } else {
      holdingHeart = false;
      if (charge >= 1) {
        state = SessionState.finale;
        _finaleT = 0;
        _events.add(const FinalReleased());
      }
    }
  }

  // ======================================================================
  // Simulation
  // ======================================================================

  void update(double dt) {
    if (dt <= 0) return;
    dt = math.min(dt, 1 / 20); // bounded step
    time += dt;

    if (state == SessionState.ready ||
        state == SessionState.won ||
        state == SessionState.lost) {
      _smoothRestoration(dt);
      return;
    }

    _updateMovement(dt);
    _updateTrees(dt);

    if (state == SessionState.finale) {
      _finaleT += dt;
      bossHp = math.max(0, bossHp - dt * 1.2);
      if (_finaleT > 1.2 && !bossDefeated) {
        bossDefeated = true;
        final pts = _addScore(config.scoring.bossDefeat);
        _events.add(BossDefeated(pts));
      }
      if (_finaleT > 2.5) _win();
      _recomputeRestoration();
      _smoothRestoration(dt);
      return;
    }

    if (state == SessionState.playing) {
      phaseTime += dt;
      if (phaseTime >= config.phaseDuration && phase < 4) {
        _enterPhase(phase + 1);
      }
    }

    _updateWaste(dt);
    _updateWater(dt);
    if (phase >= 2) _updateSeeds(dt);
    if (phase == 3) _updateHazards(dt);
    if (phase == 4) _updateBoss(dt);

    _recomputeRestoration();
    _smoothRestoration(dt);
    _updateHealth(dt);
  }

  void _updateMovement(double dt) {
    var input = _move;
    if (time - _moveAt > BeejuNet.moveTimeout.inMilliseconds / 1000) {
      input = Offset.zero; // stale input never moves Beeju
    }
    // Beeju stands still while sorting, charging or in the finale.
    if (carry == Carry.waste || state != SessionState.playing) {
      input = Offset.zero;
    }
    final target = input * config.maxSpeed;
    final diff = target - vel;
    final rate =
        (target.distance > vel.distance ? config.accel : config.decel) * dt;
    vel = diff.distance <= rate ? target : vel + diff / diff.distance * rate;
    var next = pos + vel * dt;
    // Keep inside the park and out of the lake.
    final r = WorldLayout.walkable;
    next = Offset(
      next.dx.clamp(r.left, r.right),
      next.dy.clamp(r.top, r.bottom),
    );
    if (_insideLake(next, -30)) {
      next = pos;
      vel = vel * 0.2;
    }
    pos = next;
  }

  void _updateWaste(double dt) {
    for (final w in waste) {
      w.age += dt;
    }
    if (phase <= 3) {
      _trickle += dt;
      if (_trickle > config.wasteTrickle && waste.length < config.maxWaste) {
        _trickle = 0;
        _spawnWaste(_randomKind(), _randomFreeSpot());
      }
    }
  }

  void _updateWater(double dt) {
    final stale = time - _pourAt > BeejuNet.pourTimeout.inMilliseconds / 1000;
    final amount = stale ? 0.0 : _pourInput;
    final target = controllerMode == ControllerMode.pour
        ? _pourCandidate()
        : null;
    final wasPouring = pouring;
    pouring = false;
    pourTarget = null;
    if (target == null || amount <= 0.02 || water <= 0) return;
    final used = math.min(water, config.pourRate * amount * dt);
    water -= used;
    stats.waterUsed += used;
    target.water = math.min(1, target.water + used * config.pourEfficiency);
    pouring = true;
    pourTarget = target.id;
    if (target.water >= config.wateredThreshold &&
        target._wasThirsty &&
        time - target.lastWaterReward > config.waterRewardCooldown) {
      target._wasThirsty = false;
      target.lastWaterReward = time;
      target.growthTarget = math.min(
        4,
        target.growthTarget + config.wateringGrowth,
      );
      stats.waterings++;
      final pts = _addScore(config.scoring.water);
      _events.add(PlantWatered(target.id, target.pos, pts));
    }
    if (water <= 0 && wasPouring) {
      water = 0;
      _events.add(const WaterEmpty());
    }
  }

  void _updateTrees(double dt) {
    final (waterDecay, dryHarm) = switch (phase) {
      0 || 1 => (0.003, 0.0),
      2 => (0.010, 0.015),
      3 => (0.018, 0.035),
      _ => (0.012, 0.025),
    };
    for (final t in plants) {
      if (!t.alive) continue;
      // Growth time-lapse toward target.
      if (t.growth < t.growthTarget) {
        final before = t.stage;
        t.growth = math.min(t.growthTarget, t.growth + dt * 0.85);
        if (t.stage > before) {
          _events.add(TreeStageReached(t.id, t.stage, t.pos));
        }
      }
      if (!isPlaying && state != SessionState.finale) continue;
      final decay =
          waterDecay + (heatWave > 0 ? config.heatWaterDecay * 0.7 : 0);
      t.water = math.max(0, t.water - decay * dt);
      if (t.water < config.thirstyThreshold) t._wasThirsty = true;
      var dh = 0.0;
      if (t.water < 0.25) {
        dh -= dryHarm;
      } else if (t.water > 0.5) {
        dh += 0.06;
      }
      if (phase >= 2) {
        if (t.guard == GuardState.broken) dh -= 0.012;
        if (t.plastic) dh -= 0.015;
      }
      t.health = (t.health + dh * dt).clamp(0.0, 1.0);
      if (t.water > 0.4 &&
          t.health > 0.6 &&
          t.growthTarget < 4 &&
          t.growth >= t.growthTarget) {
        t.growthTarget = math.min(
          4,
          t.growthTarget + config.passiveGrowth * dt,
        );
      }
      if (t.existing &&
          !t.rescued &&
          t.health >= 0.85 &&
          t.water >= 0.5 &&
          t.guard != GuardState.broken &&
          !t.plastic) {
        t.rescued = true;
        stats.treesRescued++;
        final pts = _addScore(config.scoring.rescue);
        _events.add(TreeRescued(t.id, t.pos, pts));
      }
      if (t.health <= 0) {
        t.alive = false;
        _events.add(TreeLost(t.id, t.pos));
      }
    }
  }

  void _updateSeeds(double dt) {
    if (!seedReady && carry != Carry.seed) {
      _seedTimer -= dt;
      if (_seedTimer <= 0 &&
          WorldLayout.soilPatches.length >
              plants.where((p) => p.patch >= 0).length) {
        seedReady = true;
      }
    }
  }

  void _updateHazards(double dt) {
    heatWave = math.max(0, heatWave - dt);
    _hazardTimer -= dt;
    if (_hazardTimer > 0) return;
    _hazardTimer = config.demo ? 6 : 4.5;
    final alive = plants.where((p) => p.alive).toList();
    final roll = _rng.nextInt(3);
    if (roll == 0 && heatWave <= 0) {
      heatWave = 7;
      _events.add(const HazardStarted(HazardKind.heatWave, null));
      return;
    }
    if (roll == 1) {
      final c = alive.where((p) => p.guard == GuardState.intact).toList();
      if (c.isNotEmpty) {
        final t = c[_rng.nextInt(c.length)];
        t.guard = GuardState.broken;
        _events.add(HazardStarted(HazardKind.guardBroken, t.id));
        return;
      }
    }
    final c = alive.where((p) => !p.plastic && p.growth >= 1).toList();
    if (c.isNotEmpty) {
      final t = c[_rng.nextInt(c.length)];
      t.plastic = true;
      _events.add(HazardStarted(HazardKind.plastic, t.id));
    }
  }

  void _updateBoss(double dt) {
    bossPresence = math.min(1, bossPresence + dt / 2.5);
    shieldT = math.max(0, shieldT - dt);
    shieldCooldown = math.max(0, shieldCooldown - dt);

    // The living forest weakens Dhuaan continuously.
    final forest = plants.fold<double>(0, (s, p) => s + p.vitality);
    if (state == SessionState.playing) {
      _damageBoss(0.0045 * forest * dt, silent: true);
    }

    if (state == SessionState.charging) {
      final alive = plants.where((p) => p.alive && p.growth >= 1).length;
      final f = (alive / 8).clamp(0.0, 1.0);
      final chargeTime =
          config.chargeTimeSlow +
          (config.chargeTimeFast - config.chargeTimeSlow) * f;
      if (holdingHeart) {
        charge = math.min(1, charge + dt / chargeTime);
        if (charge >= 1 && !_chargeFullSent) {
          _chargeFullSent = true;
          _events.add(const ChargeFull());
        }
      } else {
        charge = math.max(0, charge - dt * 0.4);
        if (charge < 1) _chargeFullSent = false;
      }
      _updateAttacks(dt, spawn: false);
      return;
    }

    final remaining = config.phaseDuration - phaseTime;
    if (!chargeAvailable &&
        (remaining <= config.finalChargeAt || bossHp <= 0.3)) {
      chargeAvailable = true;
      state = SessionState.charging;
      telegraph = null;
      tornados.clear();
      _events.add(const ChargeAvailable());
      return;
    }
    _updateAttacks(dt, spawn: true);
  }

  void _updateAttacks(double dt, {required bool spawn}) {
    if (spawn) {
      _attackTimer -= dt;
      if (_attackTimer <= 0) {
        _attackTimer = config.bossAttackInterval;
        _launchAttack(BossAttackKind.values[_attackIndex++ % 3]);
      }
    }
    // Garbage rain
    for (final d in List.of(rain)) {
      if (d.delay > 0) {
        d.delay -= dt;
        continue;
      }
      d.t += dt / config.telegraphTime;
      if (d.t >= 1) {
        rain.remove(d);
        _events.add(AttackImpact(BossAttackKind.garbageRain, d.pos));
        if ((pos - d.pos).distance < RainDrop.radius) _hurt(d.pos);
        for (final t in plants) {
          if (t.alive && (t.pos - d.pos).distance < RainDrop.radius) {
            t.health = math.max(0.05, t.health - 0.15);
          }
        }
        if (waste.length < config.maxWaste + 4 && !_insideLake(d.pos, 10)) {
          _spawnWaste(_randomKind(), d.pos, fromBoss: true);
        }
      }
    }
    // Tornados
    for (final tor in List.of(tornados)) {
      tor.age += dt;
      final target = plants
          .where((p) => p.id == tor.targetTree && p.alive)
          .firstOrNull;
      final goal = target?.pos ?? pos;
      final d = goal - tor.pos;
      final speed = config.demo ? 110.0 : 140.0;
      if (d.distance > 1) {
        tor.pos += d / d.distance * math.min(d.distance, speed * dt);
      }
      if ((tor.pos - pos).distance < 60) {
        if (shieldT > 0) {
          tornados.remove(tor);
          _events.add(AttackImpact(BossAttackKind.tornado, tor.pos));
          continue;
        }
        _hurt(tor.pos);
      }
      if (target != null && (tor.pos - target.pos).distance < 40) {
        tornados.remove(tor);
        target.health = math.max(0, target.health - 0.4);
        if (target.guard == GuardState.intact) target.guard = GuardState.broken;
        _events.add(AttackImpact(BossAttackKind.tornado, tor.pos));
        _spawnWaste(
          _randomKind(),
          tor.pos + const Offset(-50, 30),
          fromBoss: true,
        );
      } else if (tor.age > 14) {
        tornados.remove(tor);
      }
    }
    // Smoke waves
    for (final w in List.of(waves)) {
      if (w.telegraph < 1) {
        w.telegraph += dt / config.telegraphTime;
        continue;
      }
      final prev = w.y;
      w.y += (config.demo ? 330 : 420) * dt;
      if (!w.hitBeeju && prev <= pos.dy && w.y >= pos.dy) {
        w.hitBeeju = true;
        if (shieldT <= 0) _hurt(Offset(pos.dx, w.y));
        _events.add(
          AttackImpact(BossAttackKind.smokeWave, Offset(pos.dx, w.y)),
        );
      }
      if (w.y > WorldLayout.height + 100) waves.remove(w);
    }
    if (rain.isEmpty &&
        tornados.isEmpty &&
        waves.every((w) => w.telegraph >= 1)) {
      telegraph = null;
    }
  }

  void _launchAttack(BossAttackKind kind) {
    telegraph = kind;
    _events.add(AttackTelegraphed(kind));
    switch (kind) {
      case BossAttackKind.garbageRain:
        rain.add(RainDrop(pos + Offset(vel.dx * 0.3, vel.dy * 0.3), 0));
        final alive = plants.where((p) => p.alive).toList()..shuffle(_rng);
        for (final t in alive.take(2)) {
          rain.add(
            RainDrop(t.pos + Offset(_rng.nextDouble() * 60 - 30, 20), 0.25),
          );
        }
        rain.add(RainDrop(_randomFreeSpot(), 0.4));
      case BossAttackKind.tornado:
        final alive = plants.where((p) => p.alive).toList();
        if (alive.isEmpty) return;
        alive.sort((a, b) => (b.vitality).compareTo(a.vitality));
        final target = alive[_rng.nextInt(math.min(3, alive.length))];
        tornados.add(Tornado(Offset(WorldLayout.bossHome.dx, 230), target.id));
      case BossAttackKind.smokeWave:
        waves.add(SmokeWave(200));
    }
  }

  void _hurt(Offset from) {
    if (_invuln > 0 || shieldT > 0) return;
    _invuln = 1.2;
    _damage += config.hitDamage;
    stats.hitsTaken++;
    _events.add(BeejuHurt(from));
  }

  void _damageBoss(double amount, {bool silent = false}) {
    if (amount <= 0) return;
    bossHp = math.max(0.05, bossHp - amount);
    stats.bossDamage += amount;
    if (!silent) _events.add(BossDamaged(amount));
  }

  double get _envHealth => 0.42 + 0.58 * (restoration / 100);

  void _updateHealth(double dt) {
    _invuln = math.max(0, _invuln - dt);
    _damage = math.max(0, _damage - 0.025 * dt);
    health = (_envHealth - _damage).clamp(0.0, 1.0);
    if (health <= 0 && isPlaying) {
      state = SessionState.lost;
      _events.add(const RoundLost());
    }
  }

  void _win() {
    if (state == SessionState.won) return;
    state = SessionState.won;
    var survivors = 0;
    for (final t in plants) {
      if (t.alive && t.growth >= 1) survivors++;
    }
    stats.treesSurviving = survivors;
    _addScore(config.scoring.survivingTree * math.min(survivors, 10));
    stats.bossDefeated = bossDefeated;
    _events.add(const RoundWon());
  }

  void _recomputeRestoration() {
    final onGround = groundWaste.length;
    final cleanliness = (1 - onGround / config.initialWaste).clamp(0.0, 1.0);
    final sorted = (stats.correct / 12).clamp(0.0, 1.0);
    final forest = (plants.fold<double>(0, (s, p) => s + p.vitality) / 5).clamp(
      0.0,
      1.0,
    );
    var r =
        30 * cleanliness +
        10 * sorted +
        45 * forest +
        15 * (1 - bossHp) * (phase == 4 ? 1 : 0);
    if (phase == 4 && !bossDefeated) r -= 12 * bossPresence * bossHp;
    if (bossDefeated) r = math.min(100, r + 30);
    restorationTarget = r.clamp(0.0, 100.0);
  }

  void _smoothRestoration(double dt) {
    restoration += (restorationTarget - restoration) * math.min(1, dt * 1.2);
    stats.restoration = restoration;
  }

  int _addScore(int delta) {
    final before = score;
    score = math.max(0, score + delta);
    stats.score = score;
    return score - before;
  }

  // ======================================================================
  // Queries
  // ======================================================================

  WasteItem? _nearestWaste() {
    WasteItem? best;
    var bd = config.pickupRadius;
    for (final w in waste) {
      if (w.id == carriedWasteId) continue;
      final d = (w.pos - pos).distance;
      if (d < bd) {
        bd = d;
        best = w;
      }
    }
    return best;
  }

  /// Closest waste item within [radius] (for eye tracking / magnet).
  WasteItem? wasteNear(double radius) {
    WasteItem? best;
    var bd = radius;
    for (final w in groundWaste) {
      final d = (w.pos - pos).distance;
      if (d < bd) {
        bd = d;
        best = w;
      }
    }
    return best;
  }

  Plant? _nearestTree(double radius, bool Function(Plant) where) {
    Plant? best;
    var bd = radius;
    for (final t in plants) {
      if (!t.alive || !where(t)) continue;
      final d = (t.pos - pos).distance;
      if (d < bd) {
        bd = d;
        best = t;
      }
    }
    return best;
  }

  Plant? _pourCandidate() => _nearestTree(config.treeRadius, (p) => p.thirsty);

  /// The plant currently being (or about to be) watered.
  Plant? get pourCandidate => water > 0 ? _pourCandidate() : null;

  int? _nearestFreePatch() {
    int? best;
    var bd = config.soilRadius;
    for (var i = 0; i < WorldLayout.soilPatches.length; i++) {
      if (plants.any((p) => p.patch == i && p.alive)) continue;
      final d = (WorldLayout.soilPatches[i] - pos).distance;
      if (d < bd) {
        bd = d;
        best = i;
      }
    }
    return best;
  }

  /// Index of the empty soil patch Beeju could plant in right now.
  int? get plantablePatch => carry == Carry.seed ? _nearestFreePatch() : null;

  bool isPatchFree(int i) => !plants.any((p) => p.patch == i && p.alive);

  Tornado? _nearestTornado(double radius) {
    Tornado? best;
    var bd = radius;
    for (final t in tornados) {
      final d = (t.pos - pos).distance;
      if (d < bd) {
        bd = d;
        best = t;
      }
    }
    return best;
  }

  bool _nearWater() =>
      (pos - WorldLayout.handPump).distance < config.waterSourceRadius ||
      _insideLake(pos, 70);

  // ======================================================================
  // Developer shortcuts (F4, F5, F7, F8)
  // ======================================================================

  void debugSpawnWaste() =>
      _spawnWaste(_randomKind(), pos + const Offset(90, 20));

  void debugPlant() {
    for (var i = 0; i < WorldLayout.soilPatches.length; i++) {
      if (!isPatchFree(i)) continue;
      plants.add(
        Plant(
          id: _nextId++,
          species: TreeSpecies.values[i % 4],
          pos: WorldLayout.soilPatches[i],
          existing: false,
          patch: i,
          water: 0.2,
        )..growthTarget = 2,
      );
      return;
    }
  }

  void debugBoss() {
    if (!isPlaying) start();
    if (phase < 4) _enterPhase(4);
  }

  void debugVictory() {
    if (!isPlaying) start();
    if (phase < 4) _enterPhase(4);
    state = SessionState.finale;
    chargeAvailable = true;
    _finaleT = 0;
    _events.add(const FinalReleased());
  }

  /// Normalised 0..1 performance and the guardian rank.
  RankResult get rank => RankResult.from(stats, finalRestoration: restoration);
}
