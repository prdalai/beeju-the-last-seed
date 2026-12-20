/// Networking constants shared by host and controllers.
class BeejuNet {
  BeejuNet._();

  /// Bumped whenever the wire format changes incompatibly.
  static const int protocolVersion = 1;

  /// Default TCP port the macOS host listens on (HTTP + WebSocket at [wsPath]).
  static const int defaultPort = 47800;
  static const String wsPath = '/ws';

  /// Controllers send movement at this rate while input is active.
  static const int moveHz = 30;

  /// Host treats movement as neutral if no `mv` arrives within this window.
  static const Duration moveTimeout = Duration(milliseconds: 250);

  /// Host stops pouring if no `tilt` arrives within this window.
  static const Duration pourTimeout = Duration(milliseconds: 300);

  static const Duration pingInterval = Duration(seconds: 1);

  /// Host drops a client that has been silent this long.
  static const Duration clientTimeout = Duration(seconds: 6);

  /// Pairing tokens expire after this.
  static const Duration tokenLifetime = Duration(minutes: 30);

  /// Maximum accepted frame size from a controller (bytes).
  static const int maxFrameBytes = 4096;

  static const int maxPlayers = 4;
}
