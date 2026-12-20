import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter_test/flutter_test.dart';

T roundTrip<T extends BeejuMessage>(T m) {
  final back = BeejuMessage.decode(m.encode());
  expect(back, isA<T>());
  return back as T;
}

void main() {
  group('serialisation round trips', () {
    test('join', () {
      final m = roundTrip(
        const JoinMsg(
          token: '1234',
          playerId: 'abc',
          name: 'Asha',
          caps: ControllerCaps(
            tilt: true,
            haptics: HapticSupport.coreHaptics,
            platform: 'ios',
          ),
        ),
      );
      expect(m.token, '1234');
      expect(m.name, 'Asha');
      expect(m.caps.haptics, HapticSupport.coreHaptics);
      expect(m.caps.tilt, isTrue);
    });

    test('move is compact and keeps precision to 3 decimals', () {
      const m = MoveMsg(seq: 7, x: 0.123456, y: -1);
      expect(m.encode().length, lessThan(40));
      final b = roundTrip(m);
      expect(b.x, closeTo(0.123, 1e-9));
      expect(b.y, -1);
      expect(b.seq, 7);
    });

    test('every message type round-trips', () {
      final all = <BeejuMessage>[
        const ActionMsg(seq: 1, action: ControllerAction.power),
        const SortMsg(seq: 2, itemId: 9, bin: WasteBin.special),
        const ShakeMsg(seq: 3, tapped: true),
        const TiltMsg(seq: 4, pour: 0.5, roll: 0.2, touch: true),
        const HoldMsg(seq: 5, down: true, target: HoldTarget.heart),
        const HoldMsg(seq: 6, down: false, target: HoldTarget.awaken),
        const CalibrateMsg(seq: 7),
        const PingMsg(id: 1, sentAtMs: 1000),
        const ConnectedMsg(playerId: 'p', slot: 0, session: 's'),
        const ModeMsg(
          mode: ControllerMode.sort,
          prompt: 'Sort',
          itemId: 4,
          itemKind: WasteKind.battery,
        ),
        const StateMsg(
          phase: 2,
          timeLeft: 33.3,
          score: 900,
          water: 0.5,
          action: ActionKind.fillWater,
          carry: Carry.seed,
        ),
        const HapticMsg(pattern: HapticPattern.plant, intensity: 0.7),
        const FeedbackMsg(
          kind: FeedbackKind.wrong,
          text: 'Try dry',
          bin: WasteBin.dry,
        ),
        const PhaseMsg(index: 3, title: 'Protect'),
        const VictoryMsg(
          score: 5000,
          rank: 'Forest Guardian',
          message: 'Thanks',
        ),
        const GameOverMsg(),
        const PongMsg(id: 1, sentAtMs: 1000),
        const ErrorMsg(code: 'bad_token', message: 'nope'),
      ];
      for (final m in all) {
        final b = BeejuMessage.decode(m.encode());
        expect(b, isNotNull, reason: m.type);
        expect(b!.encode(), m.encode(), reason: m.type);
      }
    });
  });

  group('invalid messages are rejected, never thrown', () {
    final bad = <Object?>[
      null,
      42,
      '',
      'not json',
      '[]',
      '{}',
      '{"t":"nope"}',
      '{"t":"mv","q":1,"x":"left","y":0}',
      '{"t":"mv","q":1.5,"x":0,"y":0}',
      '{"t":"mv","x":0,"y":0}',
      '{"t":"sort","q":1,"id":3,"bin":"compost"}',
      '{"t":"act","q":1,"a":"teleport"}',
      '{"t":"holdStart","q":1,"w":"nothing"}',
      '{"t":"haptic","p":"earthquake"}',
      '{"t":"mode","m":"godmode"}',
      'x' * 5000,
    ];
    for (final b in bad) {
      test(
        'rejects ${b.toString().length > 40 ? '${b.toString().substring(0, 40)}…' : b}',
        () {
          expect(BeejuMessage.decode(b), isNull);
        },
      );
    }

    test('out of range values are clamped', () {
      final m =
          BeejuMessage.decode('{"t":"mv","q":1,"x":50,"y":-9}')! as MoveMsg;
      expect(m.x, 1);
      expect(m.y, -1);
      final t =
          BeejuMessage.decode('{"t":"tilt","q":1,"p":7,"r":0}')! as TiltMsg;
      expect(t.pour, 1);
    });

    test('NaN-like / infinite numbers are rejected', () {
      expect(BeejuMessage.decode('{"t":"mv","q":1,"x":1e999,"y":0}'), isNull);
    });

    test('long strings are truncated', () {
      final m =
          BeejuMessage.decode(
                '{"t":"join","v":1,"token":"1234","pid":"a","name":"${'n' * 200}"}',
              )!
              as JoinMsg;
      expect(m.name.length, 24);
    });
  });

  group('pairing', () {
    test('QR url round trip', () {
      const p = PairingInfo(host: '192.168.1.20', session: 'abc', code: '4821');
      final back = PairingInfo.tryParse(p.toString())!;
      expect(back.host, '192.168.1.20');
      expect(back.port, BeejuNet.defaultPort);
      expect(back.code, '4821');
      expect(back.webSocketUri.toString(), 'ws://192.168.1.20:47800/ws');
    });

    test('rejects foreign QR codes', () {
      expect(PairingInfo.tryParse('https://example.com'), isNull);
      expect(PairingInfo.tryParse('http://192.168.1.2:47800/?c=12'), isNull);
      expect(PairingInfo.tryParse('hello'), isNull);
    });

    test('manual entry', () {
      expect(PairingInfo.manual('10.0.0.5', '1234')!.port, 47800);
      expect(PairingInfo.manual('10.0.0.5:5000', '1234')!.port, 5000);
      expect(PairingInfo.manual('10.0.0.5', 'abcd'), isNull);
    });
  });
}
