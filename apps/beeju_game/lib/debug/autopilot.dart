import 'dart:math' as math;
import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';

import '../game/art/tree_art.dart';
import '../game/systems/session.dart';
import '../game/world/layout.dart';

/// A simple bot that plays a full round through the same input API as the
/// phone/keyboard. Used to verify the whole loop end-to-end (F11 or
/// `--dart-define=AUTOPILOT=true`). Makes an occasional deliberate sorting
/// mistake so wrong-answer feedback is exercised too.
class Autopilot {
  Autopilot({this.mistakeEvery = 6});

  final int mistakeEvery;
  int _sorts = 0;
  double _cool = 0;
  bool _holding = false;

  void drive(GameSession s, double dt) {
    _cool -= dt;
    if (!s.isPlaying && s.state != SessionState.finale) return;

    if (s.state == SessionState.charging) {
      if (!_holding) {
        s.holdHeart(true);
        _holding = true;
      } else if (s.charge >= 1) {
        s.holdHeart(false);
        _holding = false;
      }
      return;
    }

    // Sorting
    final w = s.carriedWaste;
    if (w != null) {
      if (_cool > 0) return;
      _cool = 0.35;
      _sorts++;
      final right = WasteRules.standard.binFor(w.kind);
      final bin = _sorts % mistakeEvery == 0
          ? WasteBin.values[(right.index + 1) % 4]
          : right;
      s.sort(w.id, bin);
      return;
    }

    // Boss: shield against waves and rain near us.
    if (s.phase == 4) {
      final danger =
          s.waves.any(
            (wv) => wv.telegraph >= 1 && (wv.y - s.pos.dy).abs() < 160,
          ) ||
          s.rain.any(
            (d) => d.delay <= 0 && d.t > 0.6 && (d.pos - s.pos).distance < 100,
          );
      if (danger) s.pressPower();
    }

    final mode = s.controllerMode;
    if (mode == ControllerMode.plant) {
      s.shake();
      return;
    }
    if (mode == ControllerMode.pour) {
      s.setPour(1);
      s.setMove(0, 0);
      return;
    }
    final action = s.contextAction;
    if (action != ActionKind.none && _cool <= 0) {
      // Don't refill when nothing is thirsty; don't burst with no water.
      if (!(action == ActionKind.fillWater && !_anyThirsty(s))) {
        _cool = 0.25;
        s.pressAction();
        return;
      }
    }

    final goal = _goal(s);
    if (goal == null) {
      s.setMove(0, 0);
      return;
    }
    final d = goal - s.pos;
    if (d.distance < 30) {
      s.setMove(0, 0);
    } else {
      final v = d / d.distance;
      s.setMove(v.dx, v.dy);
    }
  }

  bool _anyThirsty(GameSession s) =>
      s.plants.any((p) => p.alive && p.water < 0.6);

  Offset? _goal(GameSession s) {
    final careTree = _closest(
      s,
      s.plants
          .where((p) => p.alive && (p.guard == GuardState.broken || p.plastic))
          .map((p) => p.pos),
    );
    final thirsty = _closest(
      s,
      s.plants.where((p) => p.alive && p.water < 0.6).map((p) => p.pos),
    );
    if (s.carry == Carry.seed) {
      final free = <Offset>[];
      for (var i = 0; i < WorldLayout.soilPatches.length; i++) {
        if (s.isPatchFree(i)) free.add(WorldLayout.soilPatches[i]);
      }
      return _closest(s, free);
    }
    if (s.phase == 4) {
      final tor = _closest(s, s.tornados.map((t) => t.pos));
      if (tor != null && s.water >= 0.2) return tor;
    }
    if (s.phase >= 3 && careTree != null) return careTree;
    if (s.phase >= 2) {
      if (thirsty != null && s.water > 0.05) return thirsty;
      if (thirsty != null) return WorldLayout.handPump + const Offset(-40, 30);
      if (s.seedReady) return WorldLayout.compost + const Offset(0, 40);
    }
    if (careTree != null && s.phase >= 2) return careTree;
    return _closest(s, s.groundWaste.map((w) => w.pos));
  }

  Offset? _closest(GameSession s, Iterable<Offset> ps) {
    Offset? best;
    var bd = double.infinity;
    for (final p in ps) {
      final d = (p - s.pos).distance;
      if (d < bd) {
        bd = d;
        best = p;
      }
    }
    return best;
  }

  static double angle(Offset v) => math.atan2(v.dy, v.dx);
}
