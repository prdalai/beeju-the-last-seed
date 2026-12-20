// A tiny stand-in for the macOS game host, for testing the controller
// without the real game.
//
//   dart run tool/fake_host.dart [--code 1234] [--port 47800] [--fast]
//                                [--start lobby|awaken|move|sort|plant|pour|charge|seedGift|report]
//
// - Serves HTTP on 0.0.0.0:<port>; `/ws` upgrades to the BEEJU WebSocket.
// - Serves build/web (if built) at `/`, so `http://<mac-ip>:47800/?c=1234`
//   opens the web controller, which auto-connects.
// - Answers join with ConnectedMsg (or ErrorMsg bad_token), echoes pongs,
//   streams StateMsg at 15 Hz and cycles through every ControllerMode.
// - Prints what the controller sends (movement/tilt summarised per second).
//
// Uses only the pure-Dart protocol files from beeju_shared (no dart:ui), so
// it runs on the plain Dart VM.
// ignore_for_file: avoid_print, implementation_imports

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:beeju_shared/src/constants/net.dart';
import 'package:beeju_shared/src/models/controller_mode.dart';
import 'package:beeju_shared/src/models/haptic_pattern.dart';
import 'package:beeju_shared/src/models/waste.dart';
import 'package:beeju_shared/src/protocol/messages.dart';

Future<void> main(List<String> args) async {
  String opt(String name, String def) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : def;
  }

  final code = opt('code', '1234');
  final port = int.parse(opt('port', '${BeejuNet.defaultPort}'));
  final fast = args.contains('--fast');
  final start =
      ControllerMode.tryParse(opt('start', 'lobby')) ?? ControllerMode.lobby;
  final webRoot = Directory('build/web');

  final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  final ips = <String>[];
  for (final ni in await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  )) {
    for (final a in ni.addresses) {
      if (!a.isLoopback) ips.add(a.address);
    }
  }
  print('BEEJU fake host on port $port, code $code');
  for (final ip in ips) {
    print('  pair: http://$ip:$port/?s=fake&c=$code&v=1');
  }
  print('  local: http://localhost:$port/?s=fake&c=$code&v=1');

  await for (final req in server) {
    if (req.uri.path == BeejuNet.wsPath &&
        WebSocketTransformer.isUpgradeRequest(req)) {
      final ws = await WebSocketTransformer.upgrade(req);
      FakeSession(ws, code, fast: fast, start: start).run();
      continue;
    }
    await _serveStatic(req, webRoot);
  }
}

Future<void> _serveStatic(HttpRequest req, Directory root) async {
  var path = req.uri.path;
  if (path == '/' || path.isEmpty) path = '/index.html';
  final file = File('${root.path}$path');
  if (!path.contains('..') && await file.exists()) {
    final ext = path.split('.').last;
    const types = {
      'html': 'text/html; charset=utf-8',
      'js': 'application/javascript',
      'mjs': 'application/javascript',
      'json': 'application/json',
      'wasm': 'application/wasm',
      'png': 'image/png',
      'otf': 'font/otf',
      'ttf': 'font/ttf',
      'css': 'text/css',
    };
    req.response.headers.set(
      HttpHeaders.contentTypeHeader,
      types[ext] ?? 'application/octet-stream',
    );
    req.response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    await req.response.addStream(file.openRead());
  } else {
    req.response.statusCode = HttpStatus.notFound;
    req.response.write(
      'BEEJU fake host: build the web controller first '
      '(flutter build web --release) or use the native app.',
    );
  }
  await req.response.close();
}

class FakeSession {
  FakeSession(
    this.ws,
    this.code, {
    this.fast = false,
    this.start = ControllerMode.lobby,
  });
  final WebSocket ws;
  final String code;
  final bool fast;
  final ControllerMode start;

  bool joined = false;
  int lastSeq = 0;
  ControllerMode mode = ControllerMode.lobby;
  double modeTime = 0;
  int phase = 0;
  double timeLeft = 120;
  int score = 0;
  int combo = 0;
  double health = 1;
  double water = 0;
  double charge = 0;
  double pour = 0;
  bool heartHeld = false;
  bool awakenHeld = false;
  double awakenProgress = 0;
  int itemId = 0;
  WasteKind item = WasteKind.bananaPeel;
  bool pouring = false;
  ActionKind action = ActionKind.none;
  Carry carry = Carry.none;
  Timer? _tick;
  final _rng = math.Random();

  // Per-second input summary.
  int mvCount = 0, tiltCount = 0;
  double lastX = 0, lastY = 0, lastPour = 0;

  void run() {
    print('[ws] client connected');
    ws.listen(
      _onRaw,
      onDone: () {
        print('[ws] client left');
        _tick?.cancel();
      },
    );
    var secAcc = 0.0;
    _tick = Timer.periodic(const Duration(milliseconds: 66), (_) {
      if (!joined) return;
      const dt = 0.066;
      _step(dt);
      secAcc += dt;
      if (secAcc >= 1) {
        secAcc = 0;
        if (mvCount > 0 || tiltCount > 0) {
          print(
            '  mv x$mvCount last(${lastX.toStringAsFixed(2)}, '
            '${lastY.toStringAsFixed(2)})  tilt x$tiltCount last pour '
            '${lastPour.toStringAsFixed(2)}',
          );
        }
        mvCount = 0;
        tiltCount = 0;
      }
      _send(
        StateMsg(
          phase: phase,
          timeLeft: timeLeft,
          score: score,
          combo: combo,
          health: health,
          water: water,
          restoration: score / 30,
          action: action,
          carry: carry,
          charge: charge,
          pouring: pouring,
        ),
      );
    });
  }

  void _send(BeejuMessage m) {
    try {
      ws.add(m.encode());
    } catch (_) {}
  }

  void _setMode(ControllerMode m, {String prompt = ''}) {
    mode = m;
    modeTime = 0;
    print('-> mode ${m.name}');
    _send(
      ModeMsg(
        mode: m,
        prompt: prompt,
        itemId: m == ControllerMode.sort ? itemId : null,
        itemKind: m == ControllerMode.sort ? item : null,
      ),
    );
  }

  double get _speed => fast ? 3 : 1;

  void _step(double dt) {
    modeTime += dt * _speed;
    if (phase > 0) timeLeft = math.max(0, timeLeft - dt);
    switch (mode) {
      case ControllerMode.lobby:
        if (modeTime > 3) _setMode(ControllerMode.awaken);
      case ControllerMode.awaken:
        if (awakenHeld) awakenProgress += dt / 3;
        if (awakenProgress >= 1 || modeTime > 15) {
          awakenProgress = 0;
          phase = 1;
          _send(const PhaseMsg(index: 1, title: 'The Sleeping City'));
          _send(const HapticMsg(pattern: HapticPattern.growth));
          _setMode(ControllerMode.move);
        }
      case ControllerMode.move:
        // Cycle the contextual action label so the morph is visible.
        final kinds = [
          ActionKind.pickUp,
          ActionKind.fillWater,
          ActionKind.takeSeed,
          ActionKind.none,
        ];
        action = kinds[(modeTime / 2).floor() % kinds.length];
        if (modeTime > 9) {
          action = ActionKind.none;
          itemId++;
          item = WasteKind.values[_rng.nextInt(WasteKind.values.length)];
          carry = Carry.waste;
          _setMode(ControllerMode.sort);
        }
      case ControllerMode.sort:
        if (modeTime > 20) {
          carry = Carry.none;
          _setMode(ControllerMode.plant);
        }
      case ControllerMode.plant:
        if (modeTime > 12) _toPour();
      case ControllerMode.pour:
        pouring = pour > 0.05 && water > 0;
        if (pouring) {
          water = math.max(0, water - pour * dt * 0.25);
          if (_rng.nextDouble() < 0.05) {
            score += 10;
            _send(
              const FeedbackMsg(
                kind: FeedbackKind.watered,
                text: '+10 Watered',
              ),
            );
          }
        }
        if (modeTime > 14) {
          pouring = false;
          phase = 4;
          _send(const PhaseMsg(index: 4, title: 'Dhuaan Rises'));
          _setMode(ControllerMode.charge);
        }
      case ControllerMode.charge:
        charge = heartHeld
            ? math.min(1, charge + dt / 3)
            : math.max(0, charge - dt);
        if (modeTime > 25) _victory();
      case ControllerMode.seedGift:
        if (modeTime > 9) _setMode(ControllerMode.report);
      case ControllerMode.report:
      case ControllerMode.paused:
      case ControllerMode.gameOver:
        break;
    }
  }

  /// `--start <mode>`: jump straight to a mode with plausible state.
  void _jumpTo(ControllerMode m) {
    phase = switch (m) {
      ControllerMode.charge => 4,
      ControllerMode.awaken => 0,
      _ => 2,
    };
    if (m == ControllerMode.pour) {
      _toPour();
      return;
    }
    if (m == ControllerMode.move) water = 0.6;
    if (m == ControllerMode.sort) {
      itemId++;
      item = WasteKind.battery;
      carry = Carry.waste;
    }
    if (m == ControllerMode.seedGift || m == ControllerMode.report) {
      _send(VictoryMsg(score: 1840, rank: 'Forest Guardian'));
    }
    _setMode(m);
  }

  void _toPour() {
    carry = Carry.none;
    water = 0.9;
    phase = 2;
    _send(const PhaseMsg(index: 2, title: 'Rivers Remember'));
    _setMode(ControllerMode.pour, prompt: 'Tilt to pour');
  }

  void _victory() {
    charge = 0;
    _send(const HapticMsg(pattern: HapticPattern.victory));
    _send(VictoryMsg(score: score, rank: 'Forest Guardian'));
    _setMode(ControllerMode.seedGift);
  }

  void _onRaw(Object? raw) {
    final m = BeejuMessage.decode(raw);
    if (m == null) {
      print('[!] invalid frame: $raw');
      return;
    }
    final seq = switch (m) {
      MoveMsg(:final seq) ||
      ActionMsg(:final seq) ||
      SortMsg(:final seq) ||
      ShakeMsg(:final seq) ||
      TiltMsg(:final seq) ||
      HoldMsg(:final seq) ||
      CalibrateMsg(:final seq) => seq,
      _ => null,
    };
    if (seq != null) {
      if (seq <= lastSeq) print('[!] non-monotonic seq $seq after $lastSeq');
      lastSeq = seq;
    }
    switch (m) {
      case JoinMsg():
        print('<- join pid=${m.playerId} caps=${m.caps.toJson()}');
        if (m.token != code) {
          _send(const ErrorMsg(code: 'bad_token', message: 'Wrong code'));
          return;
        }
        joined = true;
        _send(ConnectedMsg(playerId: m.playerId, slot: 0, session: 'fake'));
        if (mode == ControllerMode.lobby && start != ControllerMode.lobby) {
          _jumpTo(start);
        } else {
          _setMode(mode);
        }
      case PingMsg():
        _send(PongMsg(id: m.id, sentAtMs: m.sentAtMs));
      case MoveMsg():
        mvCount++;
        lastX = m.x;
        lastY = m.y;
      case TiltMsg():
        tiltCount++;
        pour = m.pour;
        lastPour = m.pour;
      case HoldMsg():
        print('<- hold ${m.down ? 'start' : 'end'} ${m.target.name}');
        if (m.target == HoldTarget.awaken) awakenHeld = m.down;
        if (m.target == HoldTarget.heart) {
          heartHeld = m.down;
          if (!m.down && charge >= 1 && mode == ControllerMode.charge) {
            _victory();
          }
        }
        if (m.target == HoldTarget.pour) pour = m.down ? 1 : 0;
      case SortMsg():
        print('<- sort item=${m.itemId} bin=${m.bin.name}');
        final correct = WasteRules.standard.binFor(item);
        if (m.bin == correct) {
          score += 50;
          combo++;
          _send(
            const FeedbackMsg(kind: FeedbackKind.correct, text: '+50 Sorted'),
          );
          _send(const HapticMsg(pattern: HapticPattern.correct));
          Timer(const Duration(milliseconds: 700), () {
            carry = Carry.seed;
            _setMode(ControllerMode.plant);
          });
        } else {
          combo = 0;
          _send(
            FeedbackMsg(
              kind: FeedbackKind.wrong,
              text: 'Try again',
              bin: correct,
            ),
          );
          _send(const HapticMsg(pattern: HapticPattern.wrong));
        }
      case ShakeMsg():
        print('<- shake tapped=${m.tapped}');
        if (mode == ControllerMode.plant) {
          score += 30;
          _send(
            const FeedbackMsg(kind: FeedbackKind.planted, text: '+30 Planted'),
          );
          _send(const HapticMsg(pattern: HapticPattern.plant));
          Timer(const Duration(milliseconds: 900), _toPour);
        }
      case ActionMsg():
        print('<- action ${m.action.name}');
        if (m.action == ControllerAction.replay ||
            m.action == ControllerAction.newPlayer) {
          phase = 0;
          score = 0;
          timeLeft = 120;
          water = 0;
          _setMode(ControllerMode.lobby);
        }
        if (m.action == ControllerAction.primary &&
            mode == ControllerMode.move) {
          _send(const HapticMsg(pattern: HapticPattern.pickup));
        }
      case CalibrateMsg():
        print('<- calibrate');
      default:
        print('<- ${m.type}');
    }
  }
}
