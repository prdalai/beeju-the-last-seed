import 'dart:ui';

import '../constants/palette.dart';

/// Beeju's animation states. Looping states are chosen automatically from
/// the rig inputs; one-shot states are triggered with [BeejuRig.play].
enum BeejuState {
  // automatic / looping
  seed, // sleeping seed (awaken < 1 drives germination)
  idle, // breathing, blinking, looking around
  walk,
  run,
  carry, // walking/idle while holding something overhead
  pour, // tilting the coconut backpack, water stream origin
  exhausted, // low health idle
  charge, // holding the energy orb overhead
  // one-shots (return to automatic state afterwards)
  wake, // eyes open, stretch, little hop
  wave,
  lookAround,
  jump,
  land,
  collect, // crouch + grab
  throwItem,
  plant, // kneel + push seed into soil
  sneeze,
  hurt,
  celebrate,
  victoryDance, // loops until another state is played
  curl, // curls back into a seed (game over), holds
  offerSeed, // reaches into backpack, holds a seed out towards camera, holds
}

/// Beeju — procedural, part-based character rig.
///
/// Usage (game or controller):
/// ```dart
/// final rig = BeejuRig();
/// // every frame
/// rig.velocity = Offset(vx, vy);   // world units / s
/// rig.health = 0.8;
/// rig.lookAt = itemPos - beejuPos; // optional
/// rig.update(dt);
/// canvas.save(); canvas.translate(x, y); rig.render(canvas); canvas.restore();
/// ```
///
/// Coordinate contract: the origin is the centre of Beeju's feet on the
/// ground. At scale 1 Beeju is ~[height] units tall (top of leaves). The rig
/// draws its own soft contact shadow.
class BeejuRig {
  BeejuRig({this.scarfColor = const Color(0xFFFFD23F)});

  /// Total character height at scale 1 (feet to leaf tips).
  static const double height = 96;

  /// Signature scarf colour (P1 yellow; other players use other colours).
  Color scarfColor;

  /// Movement velocity in world units / second. Drives walk/run, lean,
  /// facing and leaf/scarf follow-through. ~>220 u/s reads as running.
  Offset velocity = Offset.zero;

  /// 0..1. High: bright leaves, glowing heart. Mid: droop. Low: yellow
  /// leaves, tired eyes, heavy breathing.
  double health = 1;

  /// Point (relative to feet origin, world units) the eyes should track.
  Offset? lookAt;

  /// Holding something overhead (waste item / seed). The holder draws the
  /// item itself at [handAnchor].
  bool carrying = false;

  /// 0..1 pour strength; > 0 switches to the pour pose.
  double pour = 0;

  /// 0..1 final-attack energy; > 0 switches to the charge pose.
  double charge = 0;

  /// Opening only: 0 = seed buried in soil, 1 = fully awake.
  /// While < 1 the rig renders the germinating seed.
  double awaken = 1;

  /// 0..1 amount of water in the coconut backpack (visual only).
  double backpackWater = 0;

  bool facingLeft = false;

  BeejuState _state = BeejuState.idle;
  BeejuState get state => _state;
  double _t = 0;

  /// Trigger a one-shot (or holding) state.
  void play(BeejuState s) {
    _state = s;
  }

  void update(double dt) {
    _t += dt;
    if (velocity.dx.abs() > 4) facingLeft = velocity.dx < 0;
  }

  /// Where a carried item should be drawn, relative to the feet origin.
  Offset get handAnchor => const Offset(0, -height - 14);

  /// Where the pour stream leaves the backpack, relative to the feet origin.
  Offset get pourSpout => Offset(facingLeft ? -26 : 26, -60);

  /// Where the golden heart is, relative to the feet origin.
  Offset get heartAnchor => const Offset(0, -40);

  void render(Canvas canvas, {double scale = 1}) {
    // Placeholder until the character-art workstream lands.
    canvas.save();
    canvas.scale(scale);
    final bob = (_t * 4).remainder(6.283);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 56, height: 16),
      Paint()..color = const Color(0x33000000),
    );
    canvas.drawCircle(
      Offset(0, -38 + bob * 0),
      30,
      Paint()..color = BeejuPalette.warmWood,
    );
    canvas.restore();
  }
}
