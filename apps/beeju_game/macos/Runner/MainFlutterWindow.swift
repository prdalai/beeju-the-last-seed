import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    // Open at a 16:9 size centred on the main screen.
    let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1600, height: 900)
    let width = min(1600, screen.width * 0.9)
    let height = width * 9 / 16
    let frame = NSRect(x: screen.midX - width / 2, y: screen.midY - height / 2, width: width, height: height)
    self.contentViewController = flutterViewController
    self.setFrame(frame, display: true)
    self.title = "BEEJU — The Last Seed"
    self.minSize = NSSize(width: 960, height: 540)
    self.collectionBehavior.insert(.fullScreenPrimary)
    self.backgroundColor = NSColor(red: 0.04, green: 0.1, blue: 0.08, alpha: 1)

    let channel = FlutterMethodChannel(
      name: "beeju/window",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "toggleFullScreen":
        self?.toggleFullScreen(nil)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
