import 'dart:math' as math;

import 'package:beeju_controller/src/input/tilt_math.dart';
import 'package:flutter_test/flutter_test.dart';

/// Gravity for a phone pitched [deg] from flat (0 flat face-up, 90 upright).
List<double> pitched(double deg) {
  final r = deg * math.pi / 180;
  return [0, TiltMath.g * math.sin(r), TiltMath.g * math.cos(r)];
}

void main() {
  test('pitch: flat, upright, tipped past flat', () {
    expect(TiltMath.pitchDeg(0, 0, TiltMath.g), closeTo(0, 1e-9));
    expect(TiltMath.pitchDeg(0, TiltMath.g, 0), closeTo(90, 1e-9));
    final g = pitched(-30);
    expect(TiltMath.pitchDeg(g[0], g[1], g[2]), closeTo(-30, 1e-9));
  });

  double pourAt(double neutral, double pitch) {
    final g = pitched(pitch);
    return TiltMath.pourAmount(
      neutralPitch: neutral,
      pitch: TiltMath.pitchDeg(g[0], g[1], g[2]),
      side: TiltMath.sideDeg(g[0], g[1], g[2]),
    );
  }

  test('no pour at neutral or below the 25° threshold', () {
    expect(pourAt(45, 45), 0);
    expect(pourAt(45, 21), 0); // 24° forward
  });

  test('pour ramps between 25° and 70° and is full beyond', () {
    final a = pourAt(45, 10); // 35°
    final b = pourAt(45, -5); // 50°
    expect(a, greaterThan(0));
    expect(b, greaterThan(a));
    expect(pourAt(45, -25), closeTo(1, 1e-9)); // 70°
    expect(pourAt(45, -60), closeTo(1, 1e-9));
  });

  test('tipping backwards never pours', () {
    expect(pourAt(45, 85), 0);
  });

  test('strong sideways roll also pours', () {
    final r = 80 * math.pi / 180;
    final p = TiltMath.pourAmount(
      neutralPitch: 45,
      pitch: 45,
      side: TiltMath.sideDeg(
        -TiltMath.g * math.sin(r),
        TiltMath.g * math.cos(r) * 0.7,
        TiltMath.g * math.cos(r) * 0.7,
      ),
    );
    expect(p, greaterThan(0.5));
  });

  test('screen gravity angle: upright 0, right edge down negative', () {
    expect(TiltMath.screenGravityAngle(0, TiltMath.g), closeTo(0, 1e-9));
    expect(TiltMath.screenGravityAngle(-5, 8), lessThan(0));
    // Tipped past flat: gravity points to the top of the screen.
    expect(
      TiltMath.screenGravityAngle(0, -TiltMath.g).abs(),
      closeTo(math.pi, 1e-9),
    );
  });

  test(
    'steer: neutral is zero, right-edge-down steers right, forward steers up',
    () {
      final n = pitched(40);
      final pn = TiltMath.pitchDeg(n[0], n[1], n[2]);
      expect(
        TiltMath.steer(
          gx: n[0],
          gy: n[1],
          gz: n[2],
          neutralPitch: pn,
          neutralSide: 0,
        ),
        Offset.zero,
      );
      final fwd = pitched(10);
      final v = TiltMath.steer(
        gx: fwd[0],
        gy: fwd[1],
        gz: fwd[2],
        neutralPitch: pn,
        neutralSide: 0,
      );
      expect(v.dy, lessThan(-0.5));
      final right = TiltMath.steer(
        gx: -4,
        gy: n[1],
        gz: n[2],
        neutralPitch: pn,
        neutralSide: 0,
      );
      expect(right.dx, greaterThan(0.3));
      expect(right.distance, lessThanOrEqualTo(1.0 + 1e-9));
    },
  );

  test('angleDelta wraps', () {
    expect(TiltMath.angleDelta(3.0, -3.0), closeTo(2 * math.pi - 6, 1e-9));
    expect(TiltMath.angleDelta(-3.0, 3.0), closeTo(6 - 2 * math.pi, 1e-9));
  });
}
