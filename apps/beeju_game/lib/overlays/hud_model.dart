import 'package:flutter/foundation.dart';

enum Stage { intro, title, awakening, playing, ending, report, gameOver }

/// Snapshot of everything the Flutter overlay layer draws. Published by the
/// game at ~20 Hz so widgets never rebuild per frame.
@immutable
class HudSnapshot {
  const HudSnapshot({
    this.stage = Stage.intro,
    this.stageTime = 0,
    this.phase = 0,
    this.phaseTitle = '',
    this.timeLeft = 120,
    this.phaseTimeLeft = 30,
    this.phaseDuration = 30,
    this.score = 0,
    this.combo = 0,
    this.health = 1,
    this.restoration = 0,
    this.bossHp = 1,
    this.bossPresence = 0,
    this.charge = 0,
    this.charging = false,
    this.hint = '',
    this.hintKey = '',
    this.connected = false,
    this.pairingUrl = '',
    this.host = '',
    this.code = '',
    this.port = 0,
    this.awaken = 0,
    this.paused = false,
    this.controllerLost = false,
    this.demo = false,
    this.serverError,
    this.introLine = '',
    this.introLineAlpha = 0,
    this.logoReveal = 0,
    this.endingLine = '',
    this.endingAlpha = 0,
    this.narratorOnline = false,
    this.language = 'English',
    this.muted = false,
    this.reducedMotion = false,
  });

  final Stage stage;
  final double stageTime;
  final int phase;
  final String phaseTitle;
  final double timeLeft;
  final double phaseTimeLeft;
  final double phaseDuration;
  final int score;
  final int combo;
  final double health;
  final double restoration;
  final double bossHp;
  final double bossPresence;
  final double charge;
  final bool charging;
  final String hint;
  final String hintKey;
  final bool connected;
  final String pairingUrl;
  final String host;
  final String code;
  final int port;
  final double awaken;
  final bool paused;
  final bool controllerLost;
  final bool demo;
  final String? serverError;
  final String introLine;
  final double introLineAlpha;
  final double logoReveal;
  final String endingLine;
  final double endingAlpha;
  final bool narratorOnline;
  final String language;
  final bool muted;
  final bool reducedMotion;
}

/// Final results for the Guardian Report card.
@immutable
class ReportData {
  const ReportData({
    required this.playerName,
    required this.score,
    required this.accuracy,
    required this.correct,
    required this.wrong,
    required this.planted,
    required this.surviving,
    required this.rescued,
    required this.restoration,
    required this.rank,
    required this.performance,
    required this.maxCombo,
    required this.message,
    required this.demo,
  });

  final String playerName;
  final int score;
  final double accuracy;
  final int correct;
  final int wrong;
  final int planted;
  final int surviving;
  final int rescued;
  final double restoration;
  final String rank;
  final double performance;
  final int maxCombo;
  final String message;
  final bool demo;

  ReportData withMessage(String m) => ReportData(
        playerName: playerName,
        score: score,
        accuracy: accuracy,
        correct: correct,
        wrong: wrong,
        planted: planted,
        surviving: surviving,
        rescued: rescued,
        restoration: restoration,
        rank: rank,
        performance: performance,
        maxCombo: maxCombo,
        message: m,
        demo: demo,
      );
}

/// A short-lived banner (phase titles, combos, hazards).
@immutable
class GameBanner {
  const GameBanner(this.title, this.subtitle, this.id, {this.tone = BannerTone.info});
  final String title;
  final String subtitle;
  final int id;
  final BannerTone tone;
}

enum BannerTone { info, good, warn, boss }
