import Flutter
import UIKit

/// Registers plugins (and our Core Haptics channel) on every Flutter view
/// controller created from the storyboard. Required with the UIScene life
/// cycle, which iOS 27 enforces: without a scene manifest the app traps at
/// launch.
final class BeejuPluginRegistrant: NSObject, FlutterPluginRegistrant {
  func register(with registry: FlutterPluginRegistry) {
    GeneratedPluginRegistrant.register(with: registry)
    if let registrar = registry.registrar(forPlugin: "BeejuHaptics") {
      BeejuHaptics.register(with: registrar)
    }
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    pluginRegistrant = BeejuPluginRegistrant()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
