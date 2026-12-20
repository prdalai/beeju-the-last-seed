import 'dart:math' as math;
import 'dart:ui';

/// Pure joystick maths, shared by the widget and the tests.
class JoystickMath {
  JoystickMath._();

  /// Circular dead zone as a fraction of [maxRadius].
  static const double deadZone = 0.12;

  /// Maximum knob displacement in logical pixels.
  static const double maxRadius = 72;

  /// Where the soft clamp starts bending (fraction of [maxRadius]).
  static const double softStart = 0.8;

  /// If the thumb wanders further than this (x [maxRadius]) the base drifts
  /// after it, so reversing direction is instant.
  static const double followBeyond = 1.7;

  /// Visual knob offset for a raw drag [delta]: linear up to
  /// [softStart]·max, then asymptotically approaching [maxRadius] (elastic).
  static Offset knobOffset(Offset delta, {double max = maxRadius}) {
    final r = delta.distance;
    if (r == 0) return Offset.zero;
    final knee = max * softStart;
    double out;
    if (r <= knee) {
      out = r;
    } else {
      final span = max - knee;
      out = knee + span * (1 - math.exp(-(r - knee) / span));
    }
    return delta * (out / r);
  }

  /// Normalised movement vector in the unit disc for a raw drag [delta].
  /// Applies a radial dead zone and rescales so output magnitude ramps
  /// smoothly from 0 at the dead-zone edge to 1 at [max].
  static Offset vector(
    Offset delta, {
    double max = maxRadius,
    double dz = deadZone,
  }) {
    final r = delta.distance;
    if (r == 0) return Offset.zero;
    final n = (r / max).clamp(0.0, 1.0);
    if (n <= dz) return Offset.zero;
    final mag = ((n - dz) / (1 - dz)).clamp(0.0, 1.0);
    return delta / r * mag;
  }

  /// New base position when the thumb at [thumb] drags beyond
  /// [followBeyond]·max from [base]: the base is pulled along.
  static Offset followBase(
    Offset base,
    Offset thumb, {
    double max = maxRadius,
  }) {
    final d = thumb - base;
    final limit = max * followBeyond;
    final r = d.distance;
    if (r <= limit) return base;
    return thumb - d / r * limit;
  }
}
