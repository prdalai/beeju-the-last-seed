import 'package:beeju_controller/src/input/move_sender.dart';
import 'package:beeju_controller/src/net/backoff.dart';
import 'package:beeju_controller/src/net/input_composer.dart';
import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter_test/flutter_test.dart';

int seqOf(BeejuMessage m) => switch (m) {
  MoveMsg(:final seq) ||
  ActionMsg(:final seq) ||
  SortMsg(:final seq) ||
  ShakeMsg(:final seq) ||
  TiltMsg(:final seq) ||
  HoldMsg(:final seq) ||
  CalibrateMsg(:final seq) => seq,
  _ => throw StateError('no seq'),
};

void main() {
  test('every input message gets a strictly increasing seq', () {
    final c = InputComposer();
    final msgs = <BeejuMessage>[
      c.move(0.5, -0.5),
      c.action(ControllerAction.primary),
      c.sort(3, WasteBin.wet),
      c.shake(tapped: true),
      c.tilt(0.7, roll: 0.2),
      c.hold(HoldTarget.awaken, down: true),
      c.hold(HoldTarget.awaken, down: false),
      c.calibrate(),
      c.move(0, 0),
    ];
    var last = 0;
    for (final m in msgs) {
      final s = seqOf(m);
      expect(s, greaterThan(last));
      last = s;
      // And it survives the wire round trip.
      final back = BeejuMessage.decode(m.encode());
      expect(back, isNotNull);
      expect(seqOf(back!), s);
    }
    expect(c.lastSeq, last);
  });

  test('tilt values are clamped into protocol range', () {
    final c = InputComposer();
    final t = c.tilt(3, roll: 9);
    expect(t.pour, 1);
    expect(t.roll, 3.2);
  });

  test('reconnect backoff: 0.5 -> 1 -> 2 -> 4 -> 4, reset restarts', () {
    final b = Backoff();
    expect(
      [for (var i = 0; i < 6; i++) b.next().inMilliseconds],
      [500, 1000, 2000, 4000, 4000, 4000],
    );
    b.reset();
    expect(b.next().inMilliseconds, 500);
  });

  group('MoveSender', () {
    late int now;
    late List<List<double>> sent;
    late MoveSender s;
    setUp(() {
      now = 0;
      sent = [];
      s = MoveSender((x, y, _) => sent.add([x, y]), clockMs: () => now);
    });
    tearDown(() => s.dispose());

    test('coalesces to the latest vector per tick', () {
      s.set(0.1, 0);
      s.set(0.2, 0);
      s.set(0.3, 0.1);
      now += 33;
      s.flush();
      expect(sent, [
        [0.3, 0.1],
      ]);
    });

    test('unchanged non-zero input sends a keepalive every ~100 ms', () {
      s.set(0.5, 0.5);
      now += 33;
      s.flush();
      now += 33;
      s.flush(); // unchanged, not stale
      expect(sent.length, 1);
      now += 70;
      s.flush(); // stale -> keepalive
      expect(sent.length, 2);
    });

    test('release always sends an explicit zero immediately', () {
      s.set(0.9, 0);
      now += 33;
      s.flush();
      s.release();
      expect(sent.last, [0.0, 0.0]);
      expect(s.isActive, isFalse);
    });
  });
}
