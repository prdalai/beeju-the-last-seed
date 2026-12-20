import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

enum NarratorLanguage {
  english('English', 'en'),
  hindi('Hindi', 'hi'),
  marathi('Marathi', 'mr');

  const NarratorLanguage(this.label, this.code);
  final String label;
  final String code;
}

/// Beeju's voice. Generates short personalised reactions with Claude when an
/// API key is available on this Mac, with instant local fallbacks so the
/// game never waits on (or depends on) the network.
///
/// Never called from the game loop: callers fire a request and read the
/// result later via callbacks. Key comes from `ANTHROPIC_API_KEY` or a local
/// git-ignored `secrets.json` (searched upwards from the working directory
/// and the app bundle) — never from the controller and never bundled.
class NatureNarrator {
  NatureNarrator({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  String? _apiKey;
  bool _keyLoaded = false;
  NarratorLanguage language = NarratorLanguage.english;
  final _rng = math.Random();
  bool _inFlight = false;

  static const model = 'claude-opus-5-5';
  static const _endpoint = 'https://api.anthropic.com/v1/messages';

  /// Whether Claude is available (a key was found).
  bool get online => _apiKey != null;

  Future<void> init() async {
    if (_keyLoaded) return;
    _keyLoaded = true;
    final env = Platform.environment['ANTHROPIC_API_KEY'];
    if (env != null && env.trim().isNotEmpty) {
      _apiKey = env.trim();
      return;
    }
    final starts = <Directory>{
      Directory.current,
      File(Platform.resolvedExecutable).parent,
    };
    for (final start in starts) {
      var dir = start.absolute;
      for (var i = 0; i < 12; i++) {
        final f = File('${dir.path}/secrets.json');
        if (f.existsSync()) {
          try {
            final j = jsonDecode(f.readAsStringSync());
            final k = j is Map ? j['ANTHROPIC_API_KEY'] : null;
            if (k is String && k.startsWith('sk-')) {
              _apiKey = k;
              return;
            }
          } catch (_) {}
        }
        final parent = dir.parent;
        if (parent.path == dir.path) break;
        dir = parent;
      }
    }
  }

  // ------------------------------------------------------------------
  // Local fallbacks (always available, instant)
  // ------------------------------------------------------------------

  static const _local = <String, Map<NarratorLanguage, List<String>>>{
    'sorted': {
      NarratorLanguage.english: [
        'Right bin, happy city!',
        'You sort like a true guardian!',
        'Clean streets breathe easier.',
      ],
      NarratorLanguage.hindi: [
        'सही डिब्बा, खुश शहर!',
        'वाह, एकदम सही!',
        'साफ़ गली, खुली साँस।',
      ],
      NarratorLanguage.marathi: [
        'योग्य डबा, आनंदी शहर!',
        'वा, अगदी बरोबर!',
        'स्वच्छ रस्ता, मोकळा श्वास।',
      ],
    },
    'planted': {
      NarratorLanguage.english: [
        'A new friend is growing!',
        'Roots down, hope up!',
        'Grow, little one, grow!',
      ],
      NarratorLanguage.hindi: [
        'एक नया दोस्त उग रहा है!',
        'जड़ें नीचे, उम्मीद ऊपर!',
      ],
      NarratorLanguage.marathi: ['नवा मित्र वाढतोय!', 'मुळे खाली, आशा वर!'],
    },
    'watered': {
      NarratorLanguage.english: [
        'You remembered the thirsty trees!',
        'Ahh, a cool drink!',
        'Every drop counts!',
      ],
      NarratorLanguage.hindi: [
        'प्यासे पेड़ों को याद रखा!',
        'हर बूँद कीमती है!',
      ],
      NarratorLanguage.marathi: [
        'तहानलेल्या झाडांची आठवण ठेवलीस!',
        'प्रत्येक थेंब मोलाचा!',
      ],
    },
    'rescued': {
      NarratorLanguage.english: [
        'You saved an old friend!',
        'This tree will remember you.',
      ],
      NarratorLanguage.hindi: ['तुमने एक पुराने दोस्त को बचाया!'],
      NarratorLanguage.marathi: ['तू एका जुन्या मित्राला वाचवलंस!'],
    },
    'boss': {
      NarratorLanguage.english: [
        'Dhuaan is here. Stay close to the trees!',
        'Together, we are stronger than smoke!',
      ],
      NarratorLanguage.hindi: ['धुआँ आ गया! पेड़ों के पास रहो!'],
      NarratorLanguage.marathi: ['धुआं आला! झाडांजवळ राहा!'],
    },
  };

  String localLine(String moment) {
    final byLang = _local[moment];
    if (byLang == null) return '';
    final lines = byLang[language] ?? byLang[NarratorLanguage.english]!;
    return lines[_rng.nextInt(lines.length)];
  }

  String localFinal(Map<String, Object> stats) {
    final trees = stats['treesSurviving'] ?? 0;
    final acc = stats['accuracyPercent'] ?? 0;
    return switch (language) {
      NarratorLanguage.hindi =>
        '$trees पेड़ आज भी साँस ले रहे हैं क्योंकि तुम लौटे। $acc% सही छँटाई! एक छोटा बीज भी शहर बदल सकता है।',
      NarratorLanguage.marathi =>
        '$trees झाडे आज श्वास घेत आहेत कारण तू परत आलास. $acc% अचूक वर्गीकरण! एक छोटं बीजही शहर बदलू शकतं.',
      NarratorLanguage.english =>
        '$trees trees are still breathing because you came back. You sorted with $acc% care. Even a tiny seed can change a city.',
    };
  }

  // ------------------------------------------------------------------
  // Claude
  // ------------------------------------------------------------------

  /// A ≤12-word in-game reaction. Returns the local line immediately via
  /// [onLine], then (if Claude answers in time) nothing else — in-game
  /// lines must not arrive late. So we only use Claude when idle and fast.
  void react(
    String moment,
    Map<String, Object> context,
    void Function(String line) onLine,
  ) {
    final fallback = localLine(moment);
    if (!online || _inFlight) {
      if (fallback.isNotEmpty) onLine(fallback);
      return;
    }
    _inFlight = true;
    var delivered = false;
    final timer = Timer(const Duration(milliseconds: 2500), () {
      if (!delivered && fallback.isNotEmpty) {
        delivered = true;
        onLine(fallback);
      }
    });
    _ask(
          system: _system,
          prompt:
              'Moment: $moment. Game stats: ${jsonEncode(context)}. '
              'Reply in ${language.label} with ONE short excited line from Beeju, '
              'at most 12 words, no quotes, no emojis.',
          maxWords: 12,
          timeout: const Duration(milliseconds: 2400),
        )
        .then((line) {
          timer.cancel();
          if (delivered) return;
          delivered = true;
          onLine(line ?? fallback);
        })
        .whenComplete(() => _inFlight = false);
  }

  /// The ≤35-word personalised end-of-game message.
  Future<String> finalMessage(Map<String, Object> stats) async {
    final fallback = localFinal(stats);
    if (!online) return fallback;
    final line = await _ask(
      system: _system,
      prompt:
          'The round is over. Final stats: ${jsonEncode(stats)}. '
          'Write Beeju\'s warm, personal thank-you to the player in ${language.label}, '
          'at most 35 words, mentioning one specific thing they did well '
          '(based on the stats) and one gentle hope for their real neighbourhood. '
          'Do not claim real-world environmental impact. No quotes, no emojis.',
      maxWords: 35,
      timeout: const Duration(seconds: 8),
    );
    return line ?? fallback;
  }

  static const _system =
      'You are Beeju, a tiny living seed guardian in a family-friendly game set in '
      'an Indian city (Mumbai/Thane). You speak in short, warm, playful, hopeful '
      'lines suitable for children. Never lecture. Never use emojis. Output only '
      'the line itself.';

  Future<String?> _ask({
    required String system,
    required String prompt,
    required int maxWords,
    required Duration timeout,
  }) async {
    final key = _apiKey;
    if (key == null) return null;
    try {
      final res = await _client
          .post(
            Uri.parse(_endpoint),
            headers: {
              'content-type': 'application/json',
              'x-api-key': key,
              'anthropic-version': '2026-10-21',
              'anthropic-beta': 'server-side-fallback-2026-07-01',
            },
            body: jsonEncode({
              'model': model,
              'max_tokens': 2048,
              'output_config': {'effort': 'low'},
              'fallbacks': 'default',
              'system': system,
              'messages': [
                {'role': 'user', 'content': prompt},
              ],
            }),
          )
          .timeout(timeout);
      if (res.statusCode != 200) {
        debugPrint('narrator http ${res.statusCode}');
        return null;
      }
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      if (j is! Map || j['stop_reason'] == 'refusal') return null;
      final content = j['content'];
      if (content is! List) return null;
      final text = content
          .whereType<Map>()
          .where((b) => b['type'] == 'text')
          .map((b) => b['text'])
          .whereType<String>()
          .join(' ');
      return validate(text, maxWords);
    } catch (e) {
      debugPrint('narrator unavailable: $e');
      return null;
    }
  }

  /// Cleans a model reply; null if unusable.
  @visibleForTesting
  static String? validate(String raw, int maxWords) {
    var t = raw
        .trim()
        .replaceAll(RegExp(r'^["“”\x27]+|["“”\x27]+$'), '')
        .trim();
    t = t.replaceAll(RegExp(r'\s+'), ' ');
    if (t.isEmpty) return null;
    final words = t.split(' ');
    if (words.length > maxWords) {
      t = '${words.take(maxWords).join(' ')}…';
    }
    if (t.length > 260) return null;
    return t;
  }

  void dispose() => _client.close();
}
