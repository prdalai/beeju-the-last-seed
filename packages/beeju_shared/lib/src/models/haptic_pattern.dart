/// Named haptic patterns. The host requests them; each controller maps them
/// to the best its hardware supports (Core Haptics, Android vibration
/// effects, basic HapticFeedback, or nothing).
enum HapticPattern {
  heartbeat,
  select,
  pickup,
  correct,
  wrong,
  plant,
  waterFlow,
  waterEmpty,
  growth,
  damage,
  bossStep,
  charging,
  special,
  victory;

  static HapticPattern? tryParse(Object? s) {
    for (final p in values) {
      if (p.name == s) return p;
    }
    return null;
  }
}
