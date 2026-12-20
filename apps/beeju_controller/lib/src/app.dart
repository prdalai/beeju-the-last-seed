import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/material.dart' show MaterialApp, ThemeData, Brightness;
import 'package:flutter/widgets.dart';

import 'app_services.dart';
import 'net/controller_session.dart';
import 'ui/clock.dart';
import 'ui/screens/connect_screen.dart';
import 'ui/screens/field_screen.dart';
import 'ui/screens/sort_screen.dart';
import 'ui/screens/story_screens.dart';
import 'ui/theme.dart';

class BeejuControllerApp extends StatelessWidget {
  const BeejuControllerApp({super.key, required this.services});
  final AppServices Function(Widget child) services;

  @override
  Widget build(BuildContext context) {
    return services(
      MaterialApp(
        title: 'Beeju',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: BeejuPalette.nightForest,
        ),
        builder: (context, child) => ClockScope(
          child: DefaultTextStyle(
            style: BeejuText.body,
            child: child ?? const SizedBox.shrink(),
          ),
        ),
        home: const ControllerRoot(),
      ),
    );
  }
}

/// Which full screen is showing.
enum ScreenKind {
  connect,
  connecting,
  lobby,
  awaken,
  field,
  sort,
  charge,
  seedGift,
  report,
  paused,
  gameOver,
}

ScreenKind screenFor(LinkStatus status, ControllerMode mode) {
  switch (status) {
    case LinkStatus.idle:
    case LinkStatus.failed:
      return ScreenKind.connect;
    case LinkStatus.connecting:
    case LinkStatus.reconnecting:
      return ScreenKind.connecting;
    case LinkStatus.connected:
      break;
  }
  return switch (mode) {
    ControllerMode.lobby => ScreenKind.lobby,
    ControllerMode.awaken => ScreenKind.awaken,
    ControllerMode.move ||
    ControllerMode.plant ||
    ControllerMode.pour => ScreenKind.field,
    ControllerMode.sort => ScreenKind.sort,
    ControllerMode.charge => ScreenKind.charge,
    ControllerMode.seedGift => ScreenKind.seedGift,
    ControllerMode.report => ScreenKind.report,
    ControllerMode.paused => ScreenKind.paused,
    ControllerMode.gameOver => ScreenKind.gameOver,
  };
}

/// Routes between screens from connection status + host mode, and keeps
/// input neutral across app lifecycle changes.
class ControllerRoot extends StatefulWidget {
  const ControllerRoot({super.key});
  @override
  State<ControllerRoot> createState() => _ControllerRootState();
}

class _ControllerRootState extends State<ControllerRoot>
    with WidgetsBindingObserver {
  late AppServices svc;
  final screen = ValueNotifier<ScreenKind>(ScreenKind.connect);
  bool _init = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    svc = AppServices.of(context);
    svc.session.status.addListener(_recompute);
    svc.session.mode.addListener(_recompute);
    _recompute();
  }

  void _recompute() {
    screen.value = screenFor(
      svc.session.status.value,
      svc.session.mode.value.mode,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    svc.session.status.removeListener(_recompute);
    svc.session.mode.removeListener(_recompute);
    screen.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
        // Control centre / incoming call: never leave input held.
        svc.session.releaseAll();
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        svc.session.releaseAll();
        svc.motion.stop();
      case AppLifecycleState.resumed:
        svc.motion.start();
        svc.session.resume();
      case AppLifecycleState.detached:
        svc.session.releaseAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: BeejuPalette.nightForest,
      child: ValueListenableBuilder<ScreenKind>(
        valueListenable: screen,
        builder: (context, kind, _) => AnimatedSwitcher(
          duration: const Duration(milliseconds: 420),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: ScaleTransition(
              scale: Tween(begin: 1.04, end: 1.0).animate(a),
              child: child,
            ),
          ),
          child: KeyedSubtree(key: ValueKey(kind), child: _build(kind)),
        ),
      ),
    );
  }

  Widget _build(ScreenKind k) => switch (k) {
    ScreenKind.connect => const ConnectScreen(),
    ScreenKind.connecting => const ReconnectingScreen(),
    ScreenKind.lobby => const LobbyScreen(),
    ScreenKind.awaken => const AwakenScreen(),
    ScreenKind.field => const FieldScreen(),
    ScreenKind.sort => const SortScreen(),
    ScreenKind.charge => const ChargeScreen(),
    ScreenKind.seedGift => const SeedGiftScreen(),
    ScreenKind.report => const ReportScreen(),
    ScreenKind.paused => const PausedScreen(),
    ScreenKind.gameOver => const GameOverScreen(),
  };
}
