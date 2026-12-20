import 'dart:io';

import 'package:beeju_game/services/nature_narrator.dart';
import 'package:flutter_test/flutter_test.dart';

/// One real Claude call. Skipped unless BEEJU_LIVE_NARRATOR=1 (costs a request).
void main() {
  test('narrator final message (live)', () async {
    final n = NatureNarrator();
    await n.init();
    expect(n.online, isTrue, reason: 'no API key found');
    final sw = Stopwatch()..start();
    final line = await n.finalMessage({'score': 4200, 'sorted': 14, 'accuracy': 0.86, 'planted': 4, 'rescued': 2, 'restoration': 78});
    // ignore: avoid_print
    print('live line (${sw.elapsedMilliseconds} ms): $line');
    expect(line.split(' ').length, lessThanOrEqualTo(35));
  }, skip: Platform.environment['BEEJU_LIVE_NARRATOR'] != '1', timeout: const Timeout(Duration(seconds: 30)));
}
