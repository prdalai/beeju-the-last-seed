import 'package:beeju_game/game/art/tree_art.dart';
import 'package:beeju_game/game/systems/config.dart';
import 'package:beeju_game/game/systems/events.dart';
import 'package:beeju_game/game/systems/session.dart';
import 'package:beeju_game/game/systems/stats.dart';
import 'package:beeju_game/game/world/layout.dart';
import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter_test/flutter_test.dart';

GameSession started({GameConfig config = const GameConfig(), int seed = 1}) {
  final s = GameSession(config: config, seed: seed)..start();
  s.drainEvents();
  return s;
}

void tick(GameSession s, double seconds, {double dt = 1 / 60, void Function()? each}) {
  var t = 0.0;
  while (t < seconds) {
    each?.call();
    s.update(dt);
    t += dt;
  }
}

/// Stand on an item and pick it up.
WasteItem pickNearest(GameSession s) {
  final w = s.groundWaste.first;
  s.pos = w.pos;
  s.pressAction();
  expect(s.carriedWasteId, w.id);
  return w;
}

void main() {
  group('phases', () {
    test('starts in phase 1 and advances every phaseDuration', () {
      final s = GameSession(seed: 3);
      expect(s.phase, 0);
      s.start();
      expect(s.phase, 1);
      expect(s.drainEvents().whereType<PhaseStarted>().single.phase, 1);
      tick(s, 30.05);
      expect(s.phase, 2);
      tick(s, 30);
      expect(s.phase, 3);
      tick(s, 30);
      expect(s.phase, 4);
    });

    test('demo mode is a 90 second round', () {
      expect(const GameConfig.demo().roundDuration, 90);
      final s = started(config: const GameConfig.demo());
      tick(s, 22.6);
      expect(s.phase, 2);
    });

    test('final charge becomes available near the end of phase 4 and release wins', () {
      final s = started();
      s.skipPhase();
      s.skipPhase();
      s.skipPhase();
      expect(s.phase, 4);
      tick(s, 30 - s.config.finalChargeAt + 0.2);
      expect(s.state, SessionState.charging);
      s.holdHeart(true);
      tick(s, s.config.chargeTimeSlow + 0.2);
      expect(s.charge, 1);
      s.holdHeart(false);
      expect(s.state, SessionState.finale);
      tick(s, 3);
      expect(s.state, SessionState.won);
      expect(s.bossDefeated, isTrue);
      expect(s.stats.bossDefeated, isTrue);
    });

    test('releasing the heart early does not win', () {
      final s = started();
      s.skipPhase();
      s.skipPhase();
      s.skipPhase();
      s.bossHp = 0.2;
      tick(s, 0.1);
      expect(s.state, SessionState.charging);
      s.holdHeart(true);
      tick(s, 0.5);
      s.holdHeart(false);
      expect(s.state, SessionState.charging);
    });
  });

  group('waste classification and scoring', () {
    test('correct sort scores +100 and removes the item', () {
      final s = started();
      final w = pickNearest(s);
      s.sort(w.id, WasteRules.standard.binFor(w.kind));
      expect(s.score, 100);
      expect(s.carry, Carry.none);
      expect(s.waste.any((x) => x.id == w.id), isFalse);
      expect(s.stats.correct, 1);
    });

    test('wrong sort costs 25 (never below zero), keeps the item for retry', () {
      final s = started();
      final w = pickNearest(s);
      final right = WasteRules.standard.binFor(w.kind);
      final wrong = WasteBin.values[(right.index + 1) % 4];
      s.sort(w.id, wrong);
      expect(s.score, 0, reason: 'score is clamped at zero');
      expect(s.carriedWasteId, w.id);
      final ev = s.drainEvents().whereType<WasteSorted>().single;
      expect(ev.correct, isFalse);
      expect(ev.correctBin, right);
      s.sort(w.id, right);
      expect(s.score, 100);
      expect(s.stats.accuracy, 0.5);
    });

    test('duplicate sort messages are ignored', () {
      final s = started();
      final w = pickNearest(s);
      final bin = WasteRules.standard.binFor(w.kind);
      s.sort(w.id, bin);
      s.sort(w.id, bin);
      s.sort(w.id, bin);
      expect(s.score, 100);
      expect(s.stats.correct, 1);
    });

    test('sorting an item that is not carried is ignored', () {
      final s = started();
      final w = s.groundWaste.first;
      s.sort(w.id, WasteRules.standard.binFor(w.kind));
      expect(s.score, 0);
    });

    test('five correct in a row gives a combo bonus', () {
      final s = started();
      for (var i = 0; i < 5; i++) {
        final w = pickNearest(s);
        s.sort(w.id, WasteRules.standard.binFor(w.kind));
      }
      expect(s.score, 5 * 100 + 250);
      expect(s.drainEvents().whereType<ComboReached>(), hasLength(1));
    });

    test('a wrong answer resets the combo', () {
      final s = started();
      for (var i = 0; i < 4; i++) {
        final w = pickNearest(s);
        s.sort(w.id, WasteRules.standard.binFor(w.kind));
      }
      final w = pickNearest(s);
      final right = WasteRules.standard.binFor(w.kind);
      s.sort(w.id, WasteBin.values[(right.index + 1) % 4]);
      expect(s.combo, 0);
      s.sort(w.id, right);
      expect(s.drainEvents().whereType<ComboReached>(), isEmpty);
    });

    test('classification table covers every item and all four bins', () {
      for (final k in WasteKind.values) {
        expect(WasteRules.standard.mapping.containsKey(k), isTrue, reason: k.name);
      }
      expect(WasteRules.standard.mapping.values.toSet(), WasteBin.values.toSet());
      expect(WasteRules.standard.binFor(WasteKind.battery), WasteBin.special);
      expect(WasteRules.standard.binFor(WasteKind.bananaPeel), WasteBin.wet);
      expect(WasteRules.standard.binFor(WasteKind.newspaper), WasteBin.dry);
      expect(WasteRules.standard.binFor(WasteKind.diaper), WasteBin.sanitary);
    });

    test('cannot pick up a second item while carrying one', () {
      final s = started();
      pickNearest(s);
      expect(s.contextAction, ActionKind.none);
      expect(s.controllerMode, ControllerMode.sort);
    });
  });

  group('water', () {
    GameSession atThirstyTree() {
      final s = started();
      s.skipPhase(); // phase 2
      final tree = s.plants.first;
      tree.water = 0.2;
      s.water = 1;
      s.pos = tree.pos + const Offset(40, 20);
      return s;
    }

    test('filling at the pump sets water to full', () {
      final s = started();
      s.pos = WorldLayout.handPump + const Offset(30, 30);
      expect(s.contextAction, ActionKind.fillWater);
      s.pressAction();
      expect(s.water, 1);
    });

    test('pouring transfers host-side water into the plant', () {
      final s = atThirstyTree();
      expect(s.controllerMode, ControllerMode.pour);
      tick(s, 0.5, each: () => s.setPour(1));
      expect(s.water, lessThan(1));
      expect(s.plants.first.water, greaterThan(0.2));
      expect(s.pouring, isTrue);
    });

    test('pouring stops when input goes stale', () {
      final s = atThirstyTree();
      s.setPour(1);
      tick(s, 1.0); // no further tilt messages
      final w = s.water;
      tick(s, 0.5);
      expect(s.water, w);
      expect(s.pouring, isFalse);
    });

    test('pouring stops when Beeju walks away', () {
      final s = atThirstyTree();
      tick(s, 0.2, each: () => s.setPour(1));
      s.pos = s.plants.first.pos + const Offset(400, 0);
      final w = s.water;
      tick(s, 0.5, each: () => s.setPour(1));
      expect(s.water, w);
    });

    test('water never goes negative and empty is reported once', () {
      final s = atThirstyTree();
      s.water = 0.05;
      tick(s, 2, each: () => s.setPour(1));
      expect(s.water, 0);
      expect(s.drainEvents().whereType<WaterEmpty>(), hasLength(1));
    });

    test('watering a thirsty plant scores once, not repeatedly (no farming)', () {
      final s = atThirstyTree();
      tick(s, 3, each: () {
        s.setPour(1);
        if (s.water < 0.2) s.water = 1;
      });
      final waterings = s.drainEvents().whereType<PlantWatered>().length;
      expect(waterings, 1);
      // Keep pouring on the already watered tree: no more points.
      final score = s.score;
      tick(s, 3, each: () {
        s.setPour(1);
        s.water = 1;
      });
      expect(s.drainEvents().whereType<PlantWatered>(), isEmpty);
      expect(s.score, score);
    });
  });

  group('planting and growth', () {
    test('a seed from the compost can be planted with a shake', () {
      final s = started();
      s.skipPhase();
      s.pos = WorldLayout.compost + const Offset(0, 40);
      expect(s.contextAction, ActionKind.takeSeed);
      s.pressAction();
      expect(s.carry, Carry.seed);
      s.pos = WorldLayout.soilPatches.first;
      expect(s.controllerMode, ControllerMode.plant);
      final before = s.plants.length;
      s.shake();
      expect(s.plants.length, before + 1);
      expect(s.score, 150);
      expect(s.carry, Carry.none);
      expect(s.isPatchFree(0), isFalse);
    });

    test('shaking without a seed does nothing', () {
      final s = started();
      s.pos = WorldLayout.soilPatches.first;
      s.shake();
      expect(s.stats.seedsPlanted, 0);
    });

    test('planted seeds sprout, and watering grows them a stage', () {
      final s = started();
      s.skipPhase();
      s.pos = WorldLayout.compost + const Offset(0, 40);
      s.pressAction();
      s.pos = WorldLayout.soilPatches.first;
      s.shake();
      final p = s.plants.last;
      tick(s, 2);
      expect(p.growth, greaterThanOrEqualTo(1));
      s.water = 1;
      s.pos = p.pos + const Offset(30, 10);
      tick(s, 3, each: () => s.setPour(1));
      tick(s, 2);
      expect(p.stage, greaterThanOrEqualTo(2));
      expect(s.drainEvents().whereType<TreeStageReached>(), isNotEmpty);
    });

    test('rescuing an existing tree is worth more than planting', () {
      final s = started();
      s.skipPhase();
      final t = s.plants.firstWhere((p) => p.existing && p.guard == GuardState.broken);
      s.pos = t.pos + const Offset(30, 10);
      s.pressAction(); // repair
      expect(t.guard, GuardState.intact);
      t.water = 0.9;
      t.health = 0.84;
      tick(s, 0.5);
      expect(t.rescued, isTrue);
      final ev = s.drainEvents().whereType<TreeRescued>().single;
      expect(ev.points, greaterThan(s.config.scoring.plant));
      // Only once.
      tick(s, 1);
      expect(s.drainEvents().whereType<TreeRescued>(), isEmpty);
    });

    test('repair only works on broken guards', () {
      final s = started();
      final t = s.plants.firstWhere((p) => p.guard == GuardState.intact && !p.plastic);
      s.pos = t.pos + const Offset(20, 10);
      expect(s.contextAction, isNot(ActionKind.repair));
    });

    test('neglected trees eventually die in phase 3', () {
      final s = started();
      s.skipPhase();
      s.skipPhase();
      final t = s.plants.first..water = 0;
      tick(s, 29);
      expect(t.health, lessThan(0.55));
    });
  });

  group('input timeouts', () {
    test('stale movement input stops Beeju', () {
      final s = started();
      s.setMove(1, 0);
      tick(s, 0.2);
      expect(s.vel.dx, greaterThan(0));
      tick(s, 1.0); // no new input: must decelerate to zero
      expect(s.vel.distance, lessThan(1));
    });

    test('movement input is clamped to the unit circle', () {
      final s = started();
      tick(s, 2, each: () => s.setMove(1, 1));
      expect(s.vel.distance, lessThanOrEqualTo(s.config.maxSpeed + 0.01));
    });

    test('Beeju cannot walk into the lake', () {
      final s = started();
      s.pos = WorldLayout.lake.center + Offset(0, -WorldLayout.lake.height / 2 - 60);
      tick(s, 2, each: () => s.setMove(0, 1));
      final l = WorldLayout.lake;
      final dx = (s.pos.dx - l.center.dx) / (l.width / 2), dy = (s.pos.dy - l.center.dy) / (l.height / 2);
      expect(dx * dx + dy * dy, greaterThan(0.5));
    });
  });

  group('rank', () {
    test('rank thresholds', () {
      expect(RankResult.titleFor(0), 'Seed Keeper');
      expect(RankResult.titleFor(0.29), 'Seed Keeper');
      expect(RankResult.titleFor(0.3), 'Green Explorer');
      expect(RankResult.titleFor(0.5), 'Nature Defender');
      expect(RankResult.titleFor(0.7), 'Forest Guardian');
      expect(RankResult.titleFor(0.9), 'Guardian of Earth');
      expect(RankResult.titleFor(1), 'Guardian of Earth');
    });

    test('a perfect run reaches Guardian of Earth; nothing reaches it alone', () {
      final perfect = GameStats()
        ..correct = 12
        ..treesSurviving = 8
        ..bossDefeated = true;
      expect(RankResult.from(perfect, finalRestoration: 100).title, 'Guardian of Earth');

      final sortsOnly = GameStats()..correct = 200;
      expect(RankResult.from(sortsOnly, finalRestoration: 0).performance, closeTo(0.3, 1e-9));

      final nothing = GameStats();
      expect(RankResult.from(nothing, finalRestoration: 0).title, 'Seed Keeper');
    });

    test('accuracy matters', () {
      final careful = GameStats()..correct = 10;
      final careless = GameStats()
        ..correct = 10
        ..wrong = 10;
      expect(RankResult.from(careful, finalRestoration: 50).performance,
          greaterThan(RankResult.from(careless, finalRestoration: 50).performance));
    });
  });

  test('whole round is deterministic for a seed', () {
    String run() {
      final s = started(seed: 99);
      tick(s, 40, each: () => s.setMove(0.5, 0.2));
      return '${s.pos} ${s.waste.length} ${s.restoration.toStringAsFixed(3)}';
    }

    expect(run(), run());
  });
}
