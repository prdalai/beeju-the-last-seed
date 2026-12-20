import 'dart:async';
import 'dart:math' as math;

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';

/// All game sounds. File names match scripts/gen_audio.py output.
enum Sfx {
  heartbeat,
  seedCrack('seed_crack'),
  footstep1('footstep_1'),
  footstep2('footstep_2'),
  pickup,
  sortCorrect('sort_correct'),
  sortWrong('sort_wrong'),
  combo,
  plant,
  waterFill('water_fill'),
  splash,
  treeGrow('tree_grow'),
  beejuChirp('beeju_chirp'),
  beejuHappy('beeju_happy'),
  beejuHurt('beeju_hurt'),
  beejuSneeze('beeju_sneeze'),
  bossArrival('boss_arrival'),
  bossAttack('boss_attack'),
  bossHit('boss_hit'),
  bossDefeat('boss_defeat'),
  shield,
  energyRelease('energy_release'),
  whoosh,
  uiSelect('ui_select'),
  countdownTick('countdown_tick'),
  phaseStart('phase_start'),
  birdChirp('bird_chirp'),
  victory,
  repair,
  rescue;

  const Sfx([this._file]);
  final String? _file;
  String get file => 'sounds/${_file ?? name}.wav';
}

/// Low-latency SFX via pre-warmed pools, plus layered adaptive music whose
/// intensity follows the environment's restoration.
class AudioDirector {
  AudioDirector();

  final Map<Sfx, AudioPool> _pools = {};
  final Map<String, AudioPlayer> _loops = {};
  final Map<String, double> _loopVol = {};
  final Map<String, double> _loopTarget = {};
  bool _ready = false;

  double master = 0.9;
  double musicVolume = 0.7;
  double sfxVolume = 0.9;
  final ValueNotifier<bool> muted = ValueNotifier(false);

  static const _frequent = {
    Sfx.footstep1: 3,
    Sfx.footstep2: 3,
    Sfx.pickup: 3,
    Sfx.sortCorrect: 3,
    Sfx.splash: 3,
    Sfx.heartbeat: 2,
    Sfx.uiSelect: 2,
    Sfx.bossAttack: 3,
    Sfx.bossHit: 3,
    Sfx.countdownTick: 2,
    Sfx.birdChirp: 2,
  };

  Future<void> init() async {
    FlameAudio.updatePrefix('assets/');
    try {
      await Future.wait(
        Sfx.values.map((s) async {
          try {
            _pools[s] = await FlameAudio.createPool(
              s.file,
              maxPlayers: _frequent[s] ?? 2,
            );
          } catch (e) {
            debugPrint('audio: missing ${s.file}');
          }
        }),
      );
      for (final l in const [
        'music_title',
        'music_base',
        'music_mid',
        'music_full',
        'music_boss',
        'amb_city',
        'amb_nature',
        'water_pour',
        'energy_charge',
      ]) {
        try {
          final file = l.startsWith('music')
              ? 'music/$l.wav'
              : (l.startsWith('amb') ? 'music/$l.wav' : 'sounds/$l.wav');
          final p = AudioPlayer()..audioCache = FlameAudio.audioCache;
          await p.setReleaseMode(ReleaseMode.loop);
          await p.setSource(AssetSource(file));
          await p.setVolume(0);
          _loops[l] = p;
          _loopVol[l] = 0;
          _loopTarget[l] = 0;
        } catch (e) {
          debugPrint('audio: missing loop $l');
        }
      }
      _ready = true;
    } catch (e) {
      debugPrint('audio init failed: $e');
    }
  }

  /// Fire-and-forget a sound effect.
  void play(Sfx s, {double volume = 1, double? pan}) {
    if (!_ready || muted.value) return;
    final pool = _pools[s];
    if (pool == null) return;
    unawaited(
      pool
          .start(volume: (volume * sfxVolume * master).clamp(0.0, 1.0))
          .catchError((_) => () async {}),
    );
  }

  /// Set the target volume (0..1, before master/music scaling) of a loop.
  void setLoop(String name, double volume) {
    _loopTarget[name] = volume;
  }

  void stopAllLoops() {
    for (final k in _loopTarget.keys) {
      _loopTarget[k] = 0;
    }
  }

  /// Call every frame: eases loop volumes and starts/pauses players.
  void update(double dt) {
    if (!_ready) return;
    for (final e in _loops.entries) {
      final name = e.key;
      final target = muted.value ? 0.0 : _loopTarget[name]!;
      final cur = _loopVol[name]!;
      if ((cur - target).abs() < 0.002) {
        if (cur != target) _apply(name, e.value, target);
        continue;
      }
      final speed = name.startsWith('water') || name.startsWith('energy')
          ? 6.0
          : 1.2;
      final next = cur + (target - cur) * math.min(1, dt * speed);
      _apply(name, e.value, (next - target).abs() < 0.004 ? target : next);
    }
  }

  void _apply(String name, AudioPlayer p, double v) {
    final was = _loopVol[name]!;
    _loopVol[name] = v;
    final scale = name.startsWith('music') || name.startsWith('amb')
        ? musicVolume
        : sfxVolume;
    final out = (v * scale * master).clamp(0.0, 1.0);
    if (v > 0 && was == 0) {
      unawaited(p.setVolume(out).then((_) => p.resume()).catchError((_) {}));
    } else if (v == 0 && was > 0) {
      unawaited(p.pause().catchError((_) {}));
    } else {
      unawaited(p.setVolume(out).catchError((_) {}));
    }
  }

  /// Adaptive score: sparse when polluted, full and joyful when restored.
  void setMusicMood({
    required double restoration,
    required bool boss,
    required bool playing,
    bool title = false,
  }) {
    final r = (restoration / 100).clamp(0.0, 1.0);
    if (title) {
      setLoop('music_title', 0.55);
      for (final l in ['music_base', 'music_mid', 'music_full', 'music_boss']) {
        setLoop(l, 0);
      }
      setLoop('amb_city', 0.35);
      setLoop('amb_nature', 0);
      return;
    }
    setLoop('music_title', 0);
    if (!playing) {
      for (final l in ['music_base', 'music_mid', 'music_full', 'music_boss']) {
        setLoop(l, 0);
      }
    } else if (boss) {
      setLoop('music_base', 0.25);
      setLoop('music_mid', 0);
      setLoop('music_full', 0);
      setLoop('music_boss', 0.7);
    } else {
      setLoop('music_base', 0.5);
      setLoop('music_mid', (r * 1.6 - 0.25).clamp(0.0, 0.55));
      setLoop('music_full', (r * 1.8 - 0.8).clamp(0.0, 0.55));
      setLoop('music_boss', 0);
    }
    setLoop('amb_city', 0.45 * (1 - r) + 0.05);
    setLoop('amb_nature', 0.5 * r);
  }

  void toggleMute() => muted.value = !muted.value;

  Future<void> dispose() async {
    for (final p in _loops.values) {
      await p.dispose();
    }
    for (final p in _pools.values) {
      await p.dispose();
    }
  }
}
