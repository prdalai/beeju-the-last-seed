import '../constants/net.dart';

/// Everything a controller needs to reach and authenticate with the host.
///
/// Encoded as a plain `http://` URL so one QR code works both for the native
/// controller (which parses it) and for a phone camera (which opens the
/// optional web controller served by the host).
class PairingInfo {
  const PairingInfo({
    required this.host,
    this.port = BeejuNet.defaultPort,
    required this.session,
    required this.code,
    this.version = BeejuNet.protocolVersion,
  });

  final String host;
  final int port;
  final String session;

  /// Short-lived 4-digit pairing code (also typed in manual connection).
  final String code;
  final int version;

  Uri toUri() => Uri(
        scheme: 'http',
        host: host,
        port: port,
        path: '/',
        queryParameters: {'s': session, 'c': code, 'v': '$version'},
      );

  Uri get webSocketUri =>
      Uri(scheme: 'ws', host: host, port: port, path: BeejuNet.wsPath);

  @override
  String toString() => toUri().toString();

  /// Parses a scanned QR payload. Returns null if it is not a BEEJU code.
  static PairingInfo? tryParse(String? raw) {
    if (raw == null) return null;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'http' && uri.scheme != 'beeju') return null;
    final code = uri.queryParameters['c'];
    if (code == null || !isValidCode(code)) return null;
    return PairingInfo(
      host: uri.host,
      port: uri.hasPort ? uri.port : BeejuNet.defaultPort,
      session: uri.queryParameters['s'] ?? '',
      code: code,
      version: int.tryParse(uri.queryParameters['v'] ?? '') ?? 1,
    );
  }

  /// Manual entry: "192.168.1.5" or "192.168.1.5:47800" plus a code.
  static PairingInfo? manual(String address, String code) {
    final a = address.trim();
    if (!isValidCode(code.trim())) return null;
    final uri = Uri.tryParse('http://$a');
    if (uri == null || uri.host.isEmpty) return null;
    return PairingInfo(
      host: uri.host,
      port: uri.hasPort ? uri.port : BeejuNet.defaultPort,
      session: '',
      code: code.trim(),
    );
  }

  static bool isValidCode(String c) => RegExp(r'^\d{4}$').hasMatch(c);
}
