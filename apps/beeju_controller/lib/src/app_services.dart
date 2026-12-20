import 'package:flutter/widgets.dart';

import 'haptics/haptic_director.dart';
import 'input/motion_service.dart';
import 'net/controller_session.dart';
import 'settings.dart';

/// App-wide singletons, provided once at the root.
class AppServices extends InheritedWidget {
  const AppServices({
    super.key,
    required this.session,
    required this.settings,
    required this.haptics,
    required this.motion,
    required super.child,
  });

  final ControllerSession session;
  final ControllerSettings settings;
  final HapticDirector haptics;
  final MotionService motion;

  static AppServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppServices>()!;

  @override
  bool updateShouldNotify(AppServices old) => false;
}
