import 'package:flutter/material.dart';

import 'app/beeju_app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BeejuApp(demo: bool.fromEnvironment('DEMO')));
}
