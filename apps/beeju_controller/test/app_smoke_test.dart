import 'package:beeju_controller/src/app.dart';
import 'package:beeju_controller/src/app_services.dart';
import 'package:beeju_controller/src/haptics/haptic_director.dart';
import 'package:beeju_controller/src/input/motion_service.dart';
import 'package:beeju_controller/src/net/controller_session.dart';
import 'package:beeju_controller/src/settings.dart';
import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('screen routing from status + mode', () {
    expect(screenFor(LinkStatus.idle, ControllerMode.move), ScreenKind.connect);
    expect(
      screenFor(LinkStatus.reconnecting, ControllerMode.move),
      ScreenKind.connecting,
    );
    expect(
      screenFor(LinkStatus.connected, ControllerMode.plant),
      ScreenKind.field,
    );
    expect(
      screenFor(LinkStatus.connected, ControllerMode.pour),
      ScreenKind.field,
    );
    expect(
      screenFor(LinkStatus.connected, ControllerMode.sort),
      ScreenKind.sort,
    );
    expect(
      screenFor(LinkStatus.connected, ControllerMode.seedGift),
      ScreenKind.seedGift,
    );
  });

  testWidgets('connect screen renders', (tester) async {
    final settings = ControllerSettings.memory();
    final haptics = HapticDirector();
    final motion = MotionService();
    final session = ControllerSession(settings: settings, haptics: haptics);
    await tester.pumpWidget(
      BeejuControllerApp(
        services: (child) => AppServices(
          session: session,
          settings: settings,
          haptics: haptics,
          motion: motion,
          child: child,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('BEEJU'), findsOneWidget);
    expect(find.text('SCAN THE CODE'), findsOneWidget);
    await tester.tap(find.text('Enter code'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('CONNECT'), findsOneWidget);
  });

  testWidgets('every host mode renders without errors', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final settings = ControllerSettings.memory();
    final haptics = HapticDirector();
    final motion = MotionService();
    final session = ControllerSession(settings: settings, haptics: haptics);
    await tester.pumpWidget(
      BeejuControllerApp(
        services: (child) => AppServices(
          session: session,
          settings: settings,
          haptics: haptics,
          motion: motion,
          child: child,
        ),
      ),
    );
    session.status.value = LinkStatus.connected;
    session.state.value = const StateMsg(
      phase: 2,
      timeLeft: 83,
      score: 420,
      combo: 3,
      health: 0.7,
      water: 0.6,
      action: ActionKind.fillWater,
    );
    session.action.value = ActionKind.fillWater;
    session.hasWater.value = true;
    for (final m in ControllerMode.values) {
      session.mode.value = ModeMsg(
        mode: m,
        itemId: m == ControllerMode.sort ? 7 : null,
        itemKind: m == ControllerMode.sort ? WasteKind.battery : null,
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull, reason: m.name);
    }
    // Leave cleanly (timers cancelled).
    session.status.value = LinkStatus.idle;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 7));
  });
}
