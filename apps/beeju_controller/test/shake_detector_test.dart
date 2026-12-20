import 'dart:math' as math;

import 'package:beeju_controller/src/input/shake_detector.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feeds samples at 50 Hz from [f] (returns x acceleration) for [ms].
List<int> feed(
  ShakeDetector d,
  int startMs,
  int ms,
  double Function(int t) f, {
  double Function(int t)? y,
}) {
  final hits = <int>[];
  for (var t = 0; t < ms; t += 20) {
    if (d.add(startMs + t, f(t), y?.call(t) ?? 0, 0)) hits.add(startMs + t);
  }
  return hits;
}

void main() {
  test('a real back-and-forth shake triggers', () {
    final d = ShakeDetector();
    // ~3.5 Hz shake, 16 m/s² peaks.
    final hits = feed(
      d,
      0,
      700,
      (t) => 16 * math.sin(2 * math.pi * 3.5 * t / 1000),
    );
    expect(hits, isNotEmpty);
  });

  test('normal handling movement does not trigger', () {
    final d = ShakeDetector();
    final hits = feed(
      d,
      0,
      5000,
      (t) => 4 * math.sin(t / 300),
      y: (t) => 3 * math.cos(t / 170),
    );
    expect(hits, isEmpty);
  });

  test('a single bump (spike + quick rebound) does not trigger', () {
    final d = ShakeDetector();
    double bump(int t) {
      if (t == 100) return 20; // impact
      if (t == 140) return -14; // rebound 40 ms later
      return 0;
    }

    expect(feed(d, 0, 1000, bump), isEmpty);
  });

  test('two peaks in the same direction do not trigger', () {
    final d = ShakeDetector();
    double pushes(int t) => (t == 100 || t == 400) ? 15 : 0;
    expect(feed(d, 0, 1000, pushes), isEmpty);
  });

  test('reversal outside the window does not trigger', () {
    final d = ShakeDetector();
    double slow(int t) {
      if (t == 100) return 15;
      if (t == 1000) return -15;
      return 0;
    }

    expect(feed(d, 0, 1400, slow), isEmpty);
  });

  test('cooldown suppresses an immediate second shake, then re-arms', () {
    final d = ShakeDetector();
    double shake(int t) => 16 * math.sin(2 * math.pi * 4 * t / 1000);
    final first = feed(d, 0, 2400, shake);
    // Continuous shaking for 2.4 s with a 1.2 s cooldown: at most 2 hits,
    // spaced by at least the cooldown.
    expect(first.length, inInclusiveRange(1, 2));
    if (first.length == 2) {
      expect(first[1] - first[0], greaterThanOrEqualTo(1200));
    }
    // Long after: triggers again.
    final later = feed(d, 10000, 700, shake);
    expect(later, isNotEmpty);
  });

  test('disabled detector ignores shakes (joystick dragging)', () {
    final d = ShakeDetector()..enabled = false;
    final hits = feed(
      d,
      0,
      700,
      (t) => 16 * math.sin(2 * math.pi * 3.5 * t / 1000),
    );
    expect(hits, isEmpty);
  });
}
