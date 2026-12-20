import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';

/// Things that happened during a session tick. The presentation layer turns
/// these into visuals, audio, haptics and controller messages; tests assert
/// on them.
sealed class GameEvent {
  const GameEvent();
}

class PhaseStarted extends GameEvent {
  const PhaseStarted(this.phase);
  final int phase;
}

class WastePicked extends GameEvent {
  const WastePicked(this.id, this.kind, this.pos);
  final int id;
  final WasteKind kind;
  final Offset pos;
}

class WasteSorted extends GameEvent {
  const WasteSorted({
    required this.id,
    required this.kind,
    required this.chosen,
    required this.correctBin,
    required this.correct,
    required this.points,
  });
  final int id;
  final WasteKind kind;
  final WasteBin chosen;
  final WasteBin correctBin;
  final bool correct;
  final int points;
}

class ComboReached extends GameEvent {
  const ComboReached(this.count, this.points);
  final int count;
  final int points;
}

class WaterFilled extends GameEvent {
  const WaterFilled(this.atPump);
  final bool atPump;
}

class WaterEmpty extends GameEvent {
  const WaterEmpty();
}

class SeedTaken extends GameEvent {
  const SeedTaken();
}

class SeedPlanted extends GameEvent {
  const SeedPlanted(this.treeId, this.pos, this.points);
  final int treeId;
  final Offset pos;
  final int points;
}

class PlantWatered extends GameEvent {
  const PlantWatered(this.treeId, this.pos, this.points);
  final int treeId;
  final Offset pos;
  final int points;
}

class TreeStageReached extends GameEvent {
  const TreeStageReached(this.treeId, this.stage, this.pos);
  final int treeId;
  final int stage;
  final Offset pos;
}

class TreeRescued extends GameEvent {
  const TreeRescued(this.treeId, this.pos, this.points);
  final int treeId;
  final Offset pos;
  final int points;
}

class GuardRepaired extends GameEvent {
  const GuardRepaired(this.treeId, this.pos, this.points);
  final int treeId;
  final Offset pos;
  final int points;
}

class PlasticCleared extends GameEvent {
  const PlasticCleared(this.treeId, this.pos, this.points);
  final int treeId;
  final Offset pos;
  final int points;
}

enum HazardKind { heatWave, guardBroken, plastic }

class HazardStarted extends GameEvent {
  const HazardStarted(this.kind, this.treeId);
  final HazardKind kind;
  final int? treeId;
}

class TreeLost extends GameEvent {
  const TreeLost(this.treeId, this.pos);
  final int treeId;
  final Offset pos;
}

class BeejuHurt extends GameEvent {
  const BeejuHurt(this.from);
  final Offset from;
}

class ShieldRaised extends GameEvent {
  const ShieldRaised();
}

class AttackTelegraphed extends GameEvent {
  const AttackTelegraphed(this.kind);
  final BossAttackKind kind;
}

class AttackImpact extends GameEvent {
  const AttackImpact(this.kind, this.pos);
  final BossAttackKind kind;
  final Offset pos;
}

class TornadoBurst extends GameEvent {
  const TornadoBurst(this.pos, this.points);
  final Offset pos;
  final int points;
}

class BossDamaged extends GameEvent {
  const BossDamaged(this.amount);
  final double amount;
}

class ChargeAvailable extends GameEvent {
  const ChargeAvailable();
}

class ChargeFull extends GameEvent {
  const ChargeFull();
}

class FinalReleased extends GameEvent {
  const FinalReleased();
}

class BossDefeated extends GameEvent {
  const BossDefeated(this.points);
  final int points;
}

class RoundWon extends GameEvent {
  const RoundWon();
}

class RoundLost extends GameEvent {
  const RoundLost();
}

enum BossAttackKind { garbageRain, tornado, smokeWave }
