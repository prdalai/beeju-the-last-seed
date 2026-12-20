import 'package:beeju_controller/src/input/joystick_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const max = JoystickMath.maxRadius;

  group('JoystickMath.vector', () {
    test('zero drag is zero', () {
      expect(JoystickMath.vector(Offset.zero), Offset.zero);
    });

    test('inside the dead zone is zero', () {
      expect(JoystickMath.vector(const Offset(max * 0.1, 0)), Offset.zero);
      expect(JoystickMath.vector(const Offset(0, -max * 0.119)), Offset.zero);
    });

    test('just past the dead zone is small but non-zero', () {
      final v = JoystickMath.vector(const Offset(max * 0.15, 0));
      expect(v.dx, greaterThan(0));
      expect(v.dx, lessThan(0.05));
    });

    test('full deflection normalises to magnitude 1', () {
      final v = JoystickMath.vector(const Offset(max, 0));
      expect(v.distance, closeTo(1, 1e-9));
    });

    test('beyond max clamps to 1 and keeps direction', () {
      final v = JoystickMath.vector(const Offset(-3 * max, 3 * max));
      expect(v.distance, closeTo(1, 1e-9));
      expect(v.dx, closeTo(-v.dy, 1e-9));
      expect(v.dx, lessThan(0));
    });

    test('magnitude grows monotonically', () {
      var last = -1.0;
      for (var r = 0.0; r <= max * 1.5; r += 2) {
        final m = JoystickMath.vector(Offset(0, r)).distance;
        expect(m, greaterThanOrEqualTo(last));
        last = m;
      }
    });

    test('dead zone is circular, not per axis', () {
      // Diagonal of 0.1 on each axis = 0.141 radius > dead zone.
      final v = JoystickMath.vector(const Offset(max * 0.1, max * 0.1));
      expect(v, isNot(Offset.zero));
    });
  });

  group('JoystickMath.knobOffset', () {
    test('linear before the knee', () {
      expect(JoystickMath.knobOffset(const Offset(20, 0)), const Offset(20, 0));
    });

    test('soft clamps below max even when dragged far', () {
      final k = JoystickMath.knobOffset(const Offset(1000, 0));
      expect(k.dx, lessThanOrEqualTo(max));
      expect(k.dx, greaterThan(max * 0.95));
    });

    test('continuous at the knee', () {
      const knee = max * JoystickMath.softStart;
      final a = JoystickMath.knobOffset(const Offset(knee - 0.01, 0)).dx;
      final b = JoystickMath.knobOffset(const Offset(knee + 0.01, 0)).dx;
      expect((b - a).abs(), lessThan(0.05));
    });
  });

  test('base follows a thumb that wanders far away', () {
    const base = Offset(100, 100);
    expect(JoystickMath.followBase(base, const Offset(150, 100)), base);
    final nb = JoystickMath.followBase(base, const Offset(500, 100));
    expect(
      (const Offset(500, 100) - nb).distance,
      closeTo(max * JoystickMath.followBeyond, 1e-9),
    );
  });
}
