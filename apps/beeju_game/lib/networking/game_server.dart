import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// One connected phone.
class ControllerConn {
  ControllerConn(this._ws, this.address);

  final WebSocket _ws;
  final String address;
  String playerId = '';
  String name = 'Guardian';
  int slot = -1;
  ControllerCaps caps = const ControllerCaps();
  bool joined = false;
  int lastSeq = -1;
  DateTime lastSeen = DateTime.now();
  double rttMs = 0;
  int received = 0;
  int dropped = 0;
  int sent = 0;

  bool get isOpen => _ws.readyState == WebSocket.open;

  void send(BeejuMessage m) {
    if (!isOpen) return;
    sent++;
    _ws.add(m.encode());
  }

  Future<void> close([int code = WebSocketStatus.normalClosure]) =>
      _ws.close(code);
}

/// Local-network host: HTTP (optional web controller) + WebSocket at /ws.
///
/// Validates every frame, enforces the pairing code and session, drops
/// duplicate / out-of-order input by sequence number and times out silent
/// clients. Game logic never sees an unvalidated message.
class GameServer {
  GameServer({this.port = BeejuNet.defaultPort});

  final int port;
  HttpServer? _http;
  Timer? _sweep;
  int _ticks = 0;
  final _rng = math.Random.secure();

  final List<ControllerConn> conns = [];

  /// Remembered slots so a reconnecting phone gets its player back.
  final Map<String, int> _slots = {};
  final Map<String, int> _badJoins = {};

  late String session = _newId(8);
  late String code = _newCode();
  DateTime _codeIssued = DateTime.now();
  String host = '127.0.0.1';
  String? error;

  final ValueNotifier<int> connectedCount = ValueNotifier(0);

  void Function(ControllerConn conn)? onJoin;
  void Function(ControllerConn conn)? onLeave;
  void Function(ControllerConn conn, BeejuMessage msg)? onMessage;

  PairingInfo get pairing =>
      PairingInfo(host: host, port: port, session: session, code: code);

  ControllerConn? get primary =>
      conns.where((c) => c.joined && c.slot == 0 && c.isOpen).firstOrNull;

  Iterable<ControllerConn> get joined =>
      conns.where((c) => c.joined && c.isOpen);

  Future<void> start() async {
    host = await localAddress() ?? '127.0.0.1';
    try {
      _http = await HttpServer.bind(
        InternetAddress.anyIPv4,
        port,
        shared: true,
      );
    } on SocketException catch (e) {
      error = 'Port $port unavailable: ${e.message}';
      debugPrint(error);
      return;
    }
    _http!.listen(_handle, onError: (Object e) => debugPrint('http error $e'));
    _sweep = Timer.periodic(const Duration(seconds: 1), (_) {
      _sweepClients();
      // Wi-Fi can change while the game runs (hotspot <-> venue Wi-Fi):
      // keep the address on the QR code current.
      if (++_ticks % 3 == 0) {
        localAddress().then((a) {
          if (a != null && a != host) {
            debugPrint('BEEJU host address changed: $host -> $a');
            host = a;
          }
        });
      }
    });
    debugPrint('BEEJU host listening on $pairing');
  }

  Future<void> stop() async {
    _sweep?.cancel();
    for (final c in List.of(conns)) {
      await c.close(WebSocketStatus.goingAway);
    }
    await _http?.close(force: true);
  }

  /// New pairing code (e.g. for a new player). Existing joins stay valid.
  void refreshCode() {
    code = _newCode();
    _codeIssued = DateTime.now();
  }

  /// Forget remembered slots (new player).
  void resetPlayers() {
    _slots.clear();
    session = _newId(8);
    refreshCode();
  }

  void broadcast(BeejuMessage m) {
    for (final c in joined) {
      c.send(m);
    }
  }

  void sendPrimary(BeejuMessage m) => primary?.send(m);

  // ------------------------------------------------------------------

  Future<void> _handle(HttpRequest req) async {
    try {
      if (req.uri.path == BeejuNet.wsPath &&
          WebSocketTransformer.isUpgradeRequest(req)) {
        final ws = await WebSocketTransformer.upgrade(req);
        ws.pingInterval = const Duration(seconds: 2);
        final conn = ControllerConn(
          ws,
          req.connectionInfo?.remoteAddress.address ?? '?',
        );
        conns.add(conn);
        ws.listen(
          (data) => _onFrame(conn, data),
          onDone: () => _drop(conn),
          onError: (_) => _drop(conn),
          cancelOnError: true,
        );
        return;
      }
      await _serveStatic(req);
    } catch (e) {
      debugPrint('request error $e');
      try {
        req.response.statusCode = HttpStatus.internalServerError;
        await req.response.close();
      } catch (_) {}
    }
  }

  void _onFrame(ControllerConn c, Object? data) {
    c.lastSeen = DateTime.now();
    final msg = BeejuMessage.decode(data);
    if (msg == null) {
      c.dropped++;
      return;
    }
    c.received++;
    if (!c.joined) {
      if (msg is JoinMsg) _join(c, msg);
      return; // nothing else is accepted before a valid join
    }
    if (msg is PingMsg) {
      c.send(PongMsg(id: msg.id, sentAtMs: msg.sentAtMs));
      return;
    }
    final seq = switch (msg) {
      MoveMsg m => m.seq,
      ActionMsg m => m.seq,
      SortMsg m => m.seq,
      ShakeMsg m => m.seq,
      TiltMsg m => m.seq,
      HoldMsg m => m.seq,
      CalibrateMsg m => m.seq,
      _ => null,
    };
    if (seq == null) {
      c.dropped++; // host->client types are not accepted from clients
      return;
    }
    if (seq <= c.lastSeq) {
      c.dropped++; // duplicate or out of order
      return;
    }
    c.lastSeq = seq;
    onMessage?.call(c, msg);
  }

  void _join(ControllerConn c, JoinMsg m) {
    final bad = _badJoins[c.address] ?? 0;
    if (bad >= 12) {
      c.send(
        const ErrorMsg(
          code: 'locked',
          message: 'Too many attempts. Wait a minute.',
        ),
      );
      c.close(WebSocketStatus.policyViolation);
      return;
    }
    if (m.version != BeejuNet.protocolVersion) {
      c.send(
        const ErrorMsg(code: 'version', message: 'Update the controller app.'),
      );
      c.close(WebSocketStatus.policyViolation);
      return;
    }
    final known = m.playerId.isNotEmpty && _slots.containsKey(m.playerId);
    final fresh =
        DateTime.now().difference(_codeIssued) < BeejuNet.tokenLifetime;
    if (!known && (m.token != code || !fresh)) {
      _badJoins[c.address] = bad + 1;
      Timer(const Duration(minutes: 1), () => _badJoins.remove(c.address));
      c.send(
        const ErrorMsg(
          code: 'bad_token',
          message: 'That code is not right. Scan again.',
        ),
      );
      c.close(WebSocketStatus.policyViolation);
      return;
    }
    // Replace a stale connection from the same phone.
    for (final old
        in conns.where((o) => o != c && o.playerId == m.playerId).toList()) {
      conns.remove(old);
      old.close(WebSocketStatus.goingAway);
    }
    var slot = _slots[m.playerId];
    if (slot == null) {
      final used = joined.map((j) => j.slot).toSet();
      slot = List.generate(
        BeejuNet.maxPlayers,
        (i) => i,
      ).where((i) => !used.contains(i)).firstOrNull;
      if (slot == null) {
        c.send(
          const ErrorMsg(
            code: 'full',
            message: 'Four guardians are already playing.',
          ),
        );
        c.close(WebSocketStatus.policyViolation);
        return;
      }
    }
    c
      ..playerId = m.playerId.isEmpty ? _newId(12) : m.playerId
      ..name = m.name
      ..caps = m.caps
      ..slot = slot
      ..joined = true;
    _slots[c.playerId] = slot;
    c.send(ConnectedMsg(playerId: c.playerId, slot: slot, session: session));
    connectedCount.value = joined.length;
    onJoin?.call(c);
  }

  void _drop(ControllerConn c) {
    if (!conns.remove(c)) return;
    connectedCount.value = joined.length;
    if (c.joined) onLeave?.call(c);
  }

  void _sweepClients() {
    final now = DateTime.now();
    for (final c in List.of(conns)) {
      if (now.difference(c.lastSeen) > BeejuNet.clientTimeout) {
        c.close(WebSocketStatus.goingAway);
        _drop(c);
      }
    }
  }

  // ---------------- optional web controller ----------------

  static const _webRoot = 'assets/web_controller/';
  Set<String>? _webAssets;

  Future<void> _serveStatic(HttpRequest req) async {
    final res = req.response;
    _webAssets ??= await _listWebAssets();
    var path = req.uri.path == '/' ? '/index.html' : req.uri.path;
    if (path.contains('..')) {
      res.statusCode = HttpStatus.forbidden;
      await res.close();
      return;
    }
    final dir = _webDir ??= _findWebDir() ?? '';
    if (dir.isNotEmpty) {
      final f = File('$dir$path');
      if (await f.exists()) {
        res.headers.contentType = _mime(path);
        res.headers.set('Cache-Control', 'no-cache');
        await res.addStream(f.openRead());
        await res.close();
        return;
      }
    }
    final key = '$_webRoot${path.substring(1)}';
    if (_webAssets!.contains(key)) {
      final data = await rootBundle.load(key);
      res.headers.contentType = _mime(path);
      res.headers.set('Cache-Control', 'no-cache');
      res.add(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      await res.close();
      return;
    }
    if (path == '/index.html') {
      res.headers.contentType = ContentType.html;
      res.write(
        '<html><body style="background:#102C24;color:#FFF5DA;font-family:sans-serif;'
        'text-align:center;padding-top:30vh"><h1>BEEJU</h1><p>Open the Beeju controller app '
        'and scan the code on the big screen.</p></body></html>',
      );
      await res.close();
      return;
    }
    res.statusCode = HttpStatus.notFound;
    await res.close();
  }

  String? _webDir;

  /// The built web controller: `BEEJU_WEB_DIR`, the app bundle's
  /// Resources/web_controller, or apps/beeju_controller/build/web found by
  /// walking up from the working directory / executable.
  static String? _findWebDir() {
    bool ok(String d) => File('$d/index.html').existsSync();
    final env = Platform.environment['BEEJU_WEB_DIR'];
    if (env != null && ok(env)) return env;
    final exe = File(Platform.resolvedExecutable).parent;
    final res = '${exe.parent.path}/Resources/web_controller';
    if (ok(res)) return res;
    for (final start in [Directory.current, exe]) {
      Directory d = start;
      for (var i = 0; i < 14; i++) {
        final c = '${d.path}/apps/beeju_controller/build/web';
        if (ok(c)) return c;
        if (d.parent.path == d.path) break;
        d = d.parent;
      }
    }
    return null;
  }

  Future<Set<String>> _listWebAssets() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      return manifest.listAssets().where((a) => a.startsWith(_webRoot)).toSet();
    } catch (_) {
      return {};
    }
  }

  static ContentType _mime(String path) {
    final ext = path.split('.').last.toLowerCase();
    return switch (ext) {
      'html' => ContentType.html,
      'js' ||
      'mjs' => ContentType('application', 'javascript', charset: 'utf-8'),
      'json' => ContentType.json,
      'wasm' => ContentType('application', 'wasm'),
      'css' => ContentType('text', 'css', charset: 'utf-8'),
      'png' => ContentType('image', 'png'),
      'svg' => ContentType('image', 'svg+xml'),
      'ttf' || 'otf' => ContentType('font', ext),
      'wav' => ContentType('audio', 'wav'),
      _ => ContentType.binary,
    };
  }

  // ---------------- helpers ----------------

  String _newCode() => (1000 + _rng.nextInt(9000)).toString();

  String _newId(int n) {
    const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
    return List.generate(n, (_) => chars[_rng.nextInt(chars.length)]).join();
  }

  /// Best-guess LAN IPv4 address of this Mac.
  static Future<String?> localAddress() async {
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      String? fallback;
      for (final i in ifaces) {
        for (final a in i.addresses) {
          if (a.isLoopback || a.isLinkLocal) continue;
          final ip = a.address;
          final private =
              ip.startsWith('192.168.') ||
              ip.startsWith('10.') ||
              RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(ip);
          if (private && (i.name == 'en0' || i.name == 'en1')) return ip;
          if (private) fallback ??= ip;
          fallback ??= ip;
        }
      }
      return fallback;
    } catch (_) {
      return null;
    }
  }
}
