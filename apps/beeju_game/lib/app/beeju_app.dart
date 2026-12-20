import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../game/beeju_game.dart';
import '../game/world/world_renderer.dart';
import '../overlays/hud_layer.dart';

/// Root widget: the Flame game canvas with the Flutter HUD layered above.
class BeejuApp extends StatefulWidget {
  const BeejuApp({super.key, this.demo = false});
  final bool demo;

  @override
  State<BeejuApp> createState() => _BeejuAppState();
}

class _BeejuAppState extends State<BeejuApp> {
  late final BeejuGame game = BeejuGame(
    demo: widget.demo,
    devMode: const bool.fromEnvironment('DEV', defaultValue: true),
  );
  final GlobalKey _shotKey = GlobalKey();
  Timer? _autoShots;
  int _shot = 0;

  @override
  void initState() {
    super.initState();
    // Developer screenshots: F12, or every N seconds when BEEJU_SHOTS=<dir>.
    final dir = Platform.environment['BEEJU_SHOTS'];
    if (dir != null && dir.isNotEmpty) {
      final every =
          int.tryParse(Platform.environment['BEEJU_SHOT_EVERY'] ?? '') ?? 3;
      _autoShots = Timer.periodic(
        Duration(seconds: every),
        (_) => _screenshot(dir),
      );
    }
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  bool _onKey(KeyEvent e) {
    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.f12) {
      _screenshot(
        Platform.environment['BEEJU_SHOTS'] ??
            '${Platform.environment['HOME']}/Downloads',
      );
      return true;
    }
    return false;
  }

  Future<void> _screenshot(String dir) async {
    try {
      final boundary =
          _shotKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final img = await boundary.toImage(pixelRatio: 1);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return;
      Directory(dir).createSync(recursive: true);
      final name =
          '${(_shot++).toString().padLeft(3, '0')}_${game.stage.name}_p${game.session.phase}.png';
      await File('$dir/$name').writeAsBytes(data.buffer.asUint8List());
    } catch (e) {
      debugPrint('screenshot failed: $e');
    }
  }

  @override
  void dispose() {
    _autoShots?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BEEJU — The Last Seed',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0A1A15),
      ),
      home: Scaffold(
        body: RepaintBoundary(
          key: _shotKey,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GameWidget(game: game, autofocus: true),
              if (!WorldRenderer.skip.contains('hud')) HudLayer(game: game),
            ],
          ),
        ),
      ),
    );
  }
}
