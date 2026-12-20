/// What the phone controller should currently show. Driven by the host.
enum ControllerMode {
  /// Connected, waiting on the title screen.
  lobby,

  /// Opening cinematic: hold the glowing seed to give life.
  awaken,

  /// Joystick + contextual action button.
  move,

  /// A waste item is in hand: choose its bin.
  sort,

  /// Carrying a seed next to soil: shake gently (or tap) to plant.
  plant,

  /// Carrying water next to a thirsty plant: tilt (or hold) to pour.
  pour,

  /// Final attack: hold the heart, then release.
  charge,

  /// Ending: the seed arrives on the phone.
  seedGift,

  /// Guardian report shown on the host; phone offers replay.
  report,

  /// Game paused on the host (e.g. controller reconnecting).
  paused,

  /// Beeju curled into a seed; phone offers retry.
  gameOver;

  static ControllerMode? tryParse(Object? s) {
    for (final m in values) {
      if (m.name == s) return m;
    }
    return null;
  }
}

/// The label of the contextual action button in [ControllerMode.move].
enum ActionKind {
  none(''),
  pickUp('Pick up'),
  fillWater('Fill water'),
  takeSeed('Take seed'),
  repair('Repair'),
  clear('Clear roots'),
  protect('Shield'),
  burst('Water burst'),
  release('Release');

  const ActionKind(this.label);
  final String label;

  static ActionKind tryParse(Object? s) {
    for (final a in values) {
      if (a.name == s) return a;
    }
    return ActionKind.none;
  }
}

/// What Beeju is carrying (single slot inventory).
enum Carry {
  none,
  waste,
  seed;

  static Carry tryParse(Object? s) {
    for (final c in values) {
      if (c.name == s) return c;
    }
    return Carry.none;
  }
}
