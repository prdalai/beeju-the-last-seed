import 'dart:async';

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'src/app.dart';
import 'src/app_services.dart';
import 'src/haptics/haptic_director.dart';
import 'src/input/motion_service.dart';
import 'src/net/controller_session.dart';
import 'src/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Color(0x00000000),
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: BeejuPalette.forestGreen,
    ),
  );

  final settings = await ControllerSettings.load();
  final haptics = HapticDirector();
  await haptics.init();
  haptics
    ..enabled = settings.hapticsOn.value
    ..intensity = settings.hapticIntensity.value
    ..reducedStimulation = settings.reducedStimulation.value;

  final motion = MotionService()..start();
  final session = ControllerSession(
    settings: settings,
    haptics: haptics,
    platformName: kIsWeb ? 'web' : defaultTargetPlatform.name,
  );
  void syncTilt() => session.hasTilt = motion.available.value;
  motion.available.addListener(syncTilt);

  // Web controller served by the host: auto-connect from the URL.
  if (kIsWeb) {
    final code = Uri.base.queryParameters['c'];
    if (code != null && PairingInfo.isValidCode(code)) {
      // Give the motion probe a moment so the join caps are honest.
      await _waitFor(motion.available, const Duration(milliseconds: 600));
      syncTilt();
      unawaited(
        session.connect(
          PairingInfo(
            host: Uri.base.host,
            port: Uri.base.hasPort ? Uri.base.port : BeejuNet.defaultPort,
            session: Uri.base.queryParameters['s'] ?? '',
            code: code,
          ),
        ),
      );
    }
  }

  runApp(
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
}

Future<void> _waitFor(ValueListenable<bool> flag, Duration max) {
  if (flag.value) return Future.value();
  final c = Completer<void>();
  void l() {
    if (flag.value && !c.isCompleted) c.complete();
  }

  flag.addListener(l);
  Timer(max, () {
    if (!c.isCompleted) c.complete();
  });
  return c.future.whenComplete(() => flag.removeListener(l));
}
