import CoreHaptics
import Flutter
import UIKit

/// Core Haptics backend for the `beeju/haptics` method channel.
///
/// Methods:
///  - `capabilities` -> {"support": "coreHaptics" | "basic" | "none"}
///  - `play` {pattern, intensity, events: [{t, i, s, d}]} -> plays the event
///    list (transient when d == 0, continuous otherwise). A new play stops
///    the running player first, so patterns never overlap uncontrolled.
///  - `stop`
final class BeejuHaptics: NSObject {
  private let channel: FlutterMethodChannel
  private var engine: CHHapticEngine?
  private var player: CHHapticAdvancedPatternPlayer?
  private var engineRunning = false
  private let supportsHaptics: Bool
  private let fallback = UIImpactFeedbackGenerator(style: .medium)

  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = BeejuHaptics(messenger: registrar.messenger())
    // Keep alive for the lifetime of the app.
    BeejuHaptics.shared = instance
  }

  private static var shared: BeejuHaptics?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "beeju/haptics", binaryMessenger: messenger)
    supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(didEnterBackground),
      name: UIApplication.didEnterBackgroundNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(willEnterForeground),
      name: UIApplication.willEnterForegroundNotification, object: nil)
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "capabilities":
      NSLog("BeejuHaptics capabilities supportsHaptics=\(supportsHaptics)")
      result(["support": supportsHaptics ? "coreHaptics" : "basic", "basic": true])
    case "play":
      guard let args = call.arguments as? [String: Any] else {
        result(FlutterError(code: "args", message: "missing arguments", details: nil))
        return
      }
      let events = args["events"] as? [[String: Any]] ?? []
      let intensity = (args["intensity"] as? NSNumber)?.floatValue ?? 1
      if supportsHaptics {
        play(events: events)
      } else {
        fallback.impactOccurred(intensity: CGFloat(max(0.1, min(1, intensity))))
      }
      result(nil)
    case "stop":
      stopPlayer()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: Engine lifecycle

  private func ensureEngine() -> CHHapticEngine? {
    if let engine = engine {
      if !engineRunning {
        do {
          try engine.start()
          engineRunning = true
        } catch {
          return nil
        }
      }
      return engine
    }
    do {
      let e = try CHHapticEngine()
      e.playsHapticsOnly = true
      e.isAutoShutdownEnabled = true
      e.stoppedHandler = { [weak self] _ in
        self?.engineRunning = false
        self?.player = nil
      }
      e.resetHandler = { [weak self] in
        // The server restarted: restart lazily on the next play.
        self?.engineRunning = false
        self?.player = nil
        do {
          try self?.engine?.start()
          self?.engineRunning = true
        } catch {}
      }
      try e.start()
      NSLog("BeejuHaptics engine started")
      engine = e
      engineRunning = true
      return e
    } catch {
      NSLog("BeejuHaptics engine failed: \(error)")
      engine = nil
      return nil
    }
  }

  @objc private func didEnterBackground() {
    stopPlayer()
    engine?.stop(completionHandler: nil)
    engineRunning = false
  }

  @objc private func willEnterForeground() {
    // Engine restarts lazily on the next play.
  }

  // MARK: Playback

  private func stopPlayer() {
    if let p = player {
      try? p.stop(atTime: CHHapticTimeImmediate)
    }
    player = nil
  }

  private func play(events raw: [[String: Any]]) {
    guard let engine = ensureEngine() else { return }
    var events: [CHHapticEvent] = []
    for e in raw {
      let t = (e["t"] as? NSNumber)?.doubleValue ?? 0
      let i = Float((e["i"] as? NSNumber)?.doubleValue ?? 0.5)
      let s = Float((e["s"] as? NSNumber)?.doubleValue ?? 0.5)
      let d = (e["d"] as? NSNumber)?.doubleValue ?? 0
      let params = [
        CHHapticEventParameter(parameterID: .hapticIntensity, value: max(0, min(1, i))),
        CHHapticEventParameter(parameterID: .hapticSharpness, value: max(0, min(1, s))),
      ]
      if d > 0 {
        events.append(
          CHHapticEvent(
            eventType: .hapticContinuous, parameters: params, relativeTime: t, duration: d))
      } else {
        events.append(CHHapticEvent(eventType: .hapticTransient, parameters: params, relativeTime: t))
      }
    }
    guard !events.isEmpty else { return }
    NSLog("BeejuHaptics play \(events.count) events")
    do {
      let pattern = try CHHapticPattern(events: events, parameters: [])
      stopPlayer()
      let p = try engine.makeAdvancedPlayer(with: pattern)
      player = p
      try p.start(atTime: CHHapticTimeImmediate)
    } catch {
      NSLog("BeejuHaptics play failed: \(error)")
      // Engine may have stopped underneath us; retry once from scratch.
      engineRunning = false
      if let e = ensureEngine(),
        let pattern = try? CHHapticPattern(events: events, parameters: []),
        let p = try? e.makeAdvancedPlayer(with: pattern)
      {
        player = p
        try? p.start(atTime: CHHapticTimeImmediate)
      }
    }
  }
}
