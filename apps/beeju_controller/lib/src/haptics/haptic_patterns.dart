import 'package:beeju_shared/beeju_shared.dart';

/// One haptic event. [duration] == 0 is a transient tap; > 0 a continuous
/// buzz. Times in seconds; [intensity]/[sharpness] 0..1 (Core Haptics
/// semantics; Android maps intensity to amplitude).
class HapticEvent {
  const HapticEvent(
    this.time,
    this.intensity, {
    this.sharpness = 0.5,
    this.duration = 0,
  });
  final double time;
  final double intensity;
  final double sharpness;
  final double duration;

  Map<String, Object> toWire(double scale) => {
    't': time,
    'i': (intensity * scale).clamp(0.0, 1.0),
    's': sharpness,
    'd': duration,
  };
}

/// Design of every pattern: the events, a cooldown and a priority (a lower
/// priority request never interrupts a higher one that is still playing).
class HapticDesign {
  const HapticDesign(this.events, {this.cooldownMs = 0, this.priority = 1});
  final List<HapticEvent> events;
  final int cooldownMs;
  final int priority;

  double get length {
    var end = 0.0;
    for (final e in events) {
      final t = e.time + (e.duration > 0 ? e.duration : 0.03);
      if (t > end) end = t;
    }
    return end;
  }
}

class HapticPatterns {
  HapticPatterns._();

  static const Map<HapticPattern, HapticDesign> designs = {
    // Lub-dub: strong soft pulse then a softer one.
    HapticPattern.heartbeat: HapticDesign([
      HapticEvent(0, 0.75, sharpness: 0.15, duration: 0.06),
      HapticEvent(0.17, 0.45, sharpness: 0.1, duration: 0.05),
    ], cooldownMs: 250),
    HapticPattern.select: HapticDesign(
      [HapticEvent(0, 0.35, sharpness: 0.8)],
      cooldownMs: 40,
      priority: 0,
    ),
    HapticPattern.pickup: HapticDesign([
      HapticEvent(0, 0.55, sharpness: 0.6),
      HapticEvent(0.07, 0.35, sharpness: 0.9),
    ], cooldownMs: 120),
    HapticPattern.correct: HapticDesign(
      [
        HapticEvent(0, 0.5, sharpness: 0.7),
        HapticEvent(0.09, 0.8, sharpness: 0.9),
      ],
      cooldownMs: 150,
      priority: 2,
    ),
    HapticPattern.wrong: HapticDesign(
      [
        HapticEvent(0, 0.6, sharpness: 0.2, duration: 0.08),
        HapticEvent(0.14, 0.6, sharpness: 0.2, duration: 0.08),
      ],
      cooldownMs: 300,
      priority: 2,
    ),
    // Short impact, then a gentle rising pulse (roots taking hold).
    HapticPattern.plant: HapticDesign(
      [
        HapticEvent(0, 0.9, sharpness: 0.5),
        HapticEvent(0.12, 0.2, sharpness: 0.2, duration: 0.12),
        HapticEvent(0.24, 0.35, sharpness: 0.25, duration: 0.12),
        HapticEvent(0.36, 0.55, sharpness: 0.3, duration: 0.14),
      ],
      cooldownMs: 600,
      priority: 3,
    ),
    // Low-intensity, intermittent trickle.
    HapticPattern.waterFlow: HapticDesign(
      [
        HapticEvent(0, 0.22, sharpness: 0.05, duration: 0.05),
        HapticEvent(0.09, 0.16, sharpness: 0.05, duration: 0.04),
        HapticEvent(0.2, 0.25, sharpness: 0.05, duration: 0.05),
      ],
      cooldownMs: 260,
      priority: 0,
    ),
    HapticPattern.waterEmpty: HapticDesign(
      [
        HapticEvent(0, 0.4, sharpness: 0.3),
        HapticEvent(0.12, 0.25, sharpness: 0.3),
        HapticEvent(0.24, 0.12, sharpness: 0.3),
      ],
      cooldownMs: 900,
      priority: 2,
    ),
    // Ramp up: growth.
    HapticPattern.growth: HapticDesign(
      [
        HapticEvent(0, 0.15, sharpness: 0.2, duration: 0.1),
        HapticEvent(0.1, 0.3, sharpness: 0.3, duration: 0.1),
        HapticEvent(0.2, 0.5, sharpness: 0.4, duration: 0.1),
        HapticEvent(0.3, 0.75, sharpness: 0.5, duration: 0.1),
        HapticEvent(0.42, 1.0, sharpness: 0.8),
      ],
      cooldownMs: 400,
      priority: 2,
    ),
    // Heavy impact with a long cooldown.
    HapticPattern.damage: HapticDesign(
      [
        HapticEvent(0, 1.0, sharpness: 0.35),
        HapticEvent(0.02, 0.6, sharpness: 0.1, duration: 0.14),
      ],
      cooldownMs: 600,
      priority: 4,
    ),
    HapticPattern.bossStep: HapticDesign(
      [HapticEvent(0, 0.7, sharpness: 0.05, duration: 0.1)],
      cooldownMs: 300,
      priority: 1,
    ),
    HapticPattern.charging: HapticDesign(
      [HapticEvent(0, 0.3, sharpness: 0.4, duration: 0.18)],
      cooldownMs: 160,
      priority: 1,
    ),
    HapticPattern.special: HapticDesign(
      [
        HapticEvent(0, 1.0, sharpness: 1.0),
        HapticEvent(0.05, 0.8, sharpness: 0.6, duration: 0.25),
        HapticEvent(0.32, 0.5, sharpness: 0.3, duration: 0.2),
      ],
      cooldownMs: 500,
      priority: 4,
    ),
    // Short celebratory rhythm: ta-ta-taa ... ta-daa.
    HapticPattern.victory: HapticDesign(
      [
        HapticEvent(0, 0.6, sharpness: 0.8),
        HapticEvent(0.12, 0.6, sharpness: 0.8),
        HapticEvent(0.24, 0.9, sharpness: 0.9, duration: 0.12),
        HapticEvent(0.55, 0.7, sharpness: 0.7),
        HapticEvent(0.68, 1.0, sharpness: 1.0, duration: 0.2),
      ],
      cooldownMs: 1500,
      priority: 5,
    ),
  };
}
