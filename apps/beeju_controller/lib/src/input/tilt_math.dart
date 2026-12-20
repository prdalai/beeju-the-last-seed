import 'dart:math' as math;
import 'dart:ui';

/// Pure orientation maths on a gravity vector in device coordinates
/// (sensors_plus convention: phone upright facing you -> y ≈ +9.8; flat face
/// up -> z ≈ +9.8; x points to the right edge of the screen).
class TiltMath {
  TiltMath._();

  static const double g = 9.80665;
  static const double rad2deg = 180 / math.pi;

  /// Pitch in degrees: 0 = flat face up, 90 = upright facing you, negative =
  /// the top edge dipped below horizontal (tipping forward, "pouring").
  static double pitchDeg(double gx, double gy, double gz) =>
      math.atan2(gy, gz) * rad2deg;

  /// Sideways tilt in degrees, independent of pitch. Positive = left edge
  /// down, negative = right edge down.
  static double sideDeg(double gx, double gy, double gz) =>
      math.atan2(gx, math.sqrt(gy * gy + gz * gz)) * rad2deg;

  /// Angle (radians) by which a canvas must be rotated so that its local
  /// "down" points along real-world gravity projected onto the screen.
  /// 0 when upright; continuous through ±π when tipped past flat.
  static double screenGravityAngle(double gx, double gy) => math.atan2(gx, gy);

  /// How strongly gravity lies in the screen plane (0 = flat, 1 = upright).
  static double inPlaneStrength(double gx, double gy) =>
      (math.sqrt(gx * gx + gy * gy) / g).clamp(0.0, 1.0);

  /// Pour intent 0..1 from forward tilt (pitch drop relative to [neutralPitch])
  /// or sideways roll. Flow starts at [thresholdDeg] and is full at [fullDeg].
  static double pourAmount({
    required double neutralPitch,
    required double pitch,
    double side = 0,
    double thresholdDeg = 25,
    double fullDeg = 70,
  }) {
    final forward = neutralPitch - pitch;
    final f = _ramp(forward, thresholdDeg, fullDeg);
    final s = _ramp(side.abs(), thresholdDeg + 10, fullDeg);
    final p = math.max(f, s);
    // Ease-in so the first few degrees past the threshold give a trickle.
    return p * p * (3 - 2 * p);
  }

  static double _ramp(double v, double a, double b) =>
      ((v - a) / (b - a)).clamp(0.0, 1.0);

  /// Tilt steering vector in [-1,1]² relative to the calibrated neutral
  /// gravity. Tipping the right edge down steers right; tipping the top edge
  /// away steers up (negative y). [rangeDeg] of tilt gives full speed.
  static Offset steer({
    required double gx,
    required double gy,
    required double gz,
    required double neutralPitch,
    required double neutralSide,
    double rangeDeg = 28,
    double deadZone = 0.12,
  }) {
    final side = sideDeg(gx, gy, gz) - neutralSide;
    final pitch = pitchDeg(gx, gy, gz) - neutralPitch;
    var v = Offset(-side / rangeDeg, pitch / rangeDeg);
    // pitch decreases when tipping forward -> negative y (up the screen).
    final r = v.distance;
    if (r <= deadZone) return Offset.zero;
    final mag = ((r - deadZone) / (1 - deadZone)).clamp(0.0, 1.0);
    v = v / r * mag;
    return v;
  }

  /// Exponential low-pass coefficient for a time constant [tau] seconds.
  static double lowPassAlpha(double dt, double tau) =>
      (dt / (tau + dt)).clamp(0.0, 1.0);

  /// Shortest signed angular difference b - a, in (-π, π].
  static double angleDelta(double a, double b) {
    var d = (b - a) % (2 * math.pi);
    if (d > math.pi) d -= 2 * math.pi;
    if (d <= -math.pi) d += 2 * math.pi;
    return d;
  }
}
