/// Tunable balance values. Everything gameplay-relevant lives here so the
/// game can be rebalanced without touching systems code.
class GameConfig {
  const GameConfig({
    this.phaseDuration = 30,
    this.demo = false,
    this.scoring = const ScoringConfig(),
  });

  /// The stage-demo configuration: 90 s round, predictable layout,
  /// slower telegraphs.
  const GameConfig.demo()
      : phaseDuration = 22.5,
        demo = true,
        scoring = const ScoringConfig();

  final double phaseDuration;
  final bool demo;
  final ScoringConfig scoring;

  double get roundDuration => phaseDuration * 4;

  // ---- Beeju movement (world units, seconds) ----
  double get maxSpeed => 380;
  double get accel => 2600;
  double get decel => 3200;

  // ---- interaction radii ----
  double get pickupRadius => 78;
  double get treeRadius => 120;
  double get soilRadius => 95;
  double get waterSourceRadius => 110;
  double get compostRadius => 110;

  // ---- water ----
  /// Backpack drained per second at full pour.
  double get pourRate => 0.55;

  /// Tree water gained per unit of backpack water.
  double get pourEfficiency => 1.7;

  /// A plant counts as "watered" (scores) when its water crosses this.
  double get wateredThreshold => 0.9;

  /// ...but only if it was below this before (anti-farming).
  double get thirstyThreshold => 0.6;

  /// Per-tree cooldown between watering rewards.
  double get waterRewardCooldown => 10;

  // ---- trees ----
  double get treeWaterDecay => 0.012;
  double get heatWaterDecay => 0.05;
  double get plantedStartGrowth => 0.25;

  /// Growth gained (time-lapse) when a plant is properly watered.
  double get wateringGrowth => 1.0;

  /// Slow passive growth for healthy, watered trees (per second).
  double get passiveGrowth => 0.02;

  // ---- boss ----
  double get bossAttackInterval => demo ? 4.6 : 3.8;
  double get telegraphTime => demo ? 1.6 : 1.2;
  double get shieldDuration => 1.6;
  double get shieldCooldown => 3.5;
  double get burstCost => 0.2;
  double get hitDamage => 0.2;

  /// Final attack becomes available when this much phase-4 time remains.
  double get finalChargeAt => demo ? 7 : 9;

  /// Seconds of holding to fully charge with zero / many surviving trees.
  double get chargeTimeSlow => 3.2;
  double get chargeTimeFast => 1.4;

  // ---- spawning ----
  int get initialWaste => demo ? 10 : 14;
  int get maxWaste => 16;
  double get wasteTrickle => demo ? 2.8 : 2.2;
}

/// Points awarded for actions (from the design brief).
class ScoringConfig {
  const ScoringConfig({
    this.correctSort = 100,
    this.combo = 250,
    this.comboEvery = 5,
    this.plant = 150,
    this.water = 100,
    this.rescue = 350,
    this.repair = 200,
    this.clearPlastic = 100,
    this.survivingTree = 300,
    this.bossDefeat = 1000,
    this.wrongSort = -25,
    this.burstHit = 50,
  });

  final int correctSort;
  final int combo;
  final int comboEvery;
  final int plant;
  final int water;
  final int rescue;
  final int repair;
  final int clearPlastic;
  final int survivingTree;
  final int bossDefeat;
  final int wrongSort;
  final int burstHit;
}
