import 'package:flutter/services.dart';

/// Native macOS window controls (implemented in MainFlutterWindow.swift).
class WindowService {
  WindowService._();

  static const _channel = MethodChannel('beeju/window');

  static Future<void> toggleFullScreen() async {
    try {
      await _channel.invokeMethod<void>('toggleFullScreen');
    } on MissingPluginException {
      // Not available (e.g. tests).
    } on PlatformException {
      // Ignore.
    }
  }
}
