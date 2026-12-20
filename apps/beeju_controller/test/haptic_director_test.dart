import 'package:beeju_controller/src/haptics/haptic_director.dart';
import 'package:beeju_controller/src/haptics/haptic_patterns.dart';
import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('beeju/haptics');
  late List<MethodCall> calls;
  late int now;
  late HapticDirector d;

  setUp(() async {
    calls = [];
    now = 1000;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'capabilities') return {'support': 'coreHaptics'};
          return null;
        });
    d = HapticDirector(clockMs: () => now);
    await d.init();
    calls.clear();
  });

  test('every HapticPattern has a design', () {
    for (final p in HapticPattern.values) {
      expect(HapticPatterns.designs[p], isNotNull, reason: p.name);
    }
  });

  test('reports Core Haptics support from the native side', () {
    expect(d.support, HapticSupport.coreHaptics);
  });

  test('per-pattern cooldown', () {
    expect(d.play(HapticPattern.damage), isTrue);
    now += 100;
    expect(d.play(HapticPattern.damage), isFalse);
    now += 1000;
    expect(d.play(HapticPattern.damage), isTrue);
  });

  test('a low-priority pattern cannot interrupt a high-priority one', () {
    expect(d.play(HapticPattern.victory), isTrue);
    now += 50;
    expect(d.play(HapticPattern.waterFlow), isFalse);
    now += 2000;
    expect(d.play(HapticPattern.waterFlow), isTrue);
  });

  test('disabled / zero intensity plays nothing', () {
    d.enabled = false;
    expect(d.play(HapticPattern.plant), isFalse);
    d
      ..enabled = true
      ..intensity = 0;
    expect(d.play(HapticPattern.plant), isFalse);
  });

  test('reduced stimulation scales intensity down', () async {
    d.reducedStimulation = true;
    d.play(HapticPattern.damage);
    await Future<void>.delayed(Duration.zero);
    final args = calls.single.arguments as Map;
    expect(args['intensity'], lessThan(0.6));
  });
}
