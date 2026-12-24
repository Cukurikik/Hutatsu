// S121 jarum121: _countOrZero retry fromMap tanpa batas
// atas — nextAttemptAtMs raksasa/1e30 (saturasi int64max)
// membuat flush non-force melewati entri selamanya,
// attempts int64max+1 overflow. Rusak jadi 0 pola
// jarum95; nilai sah utuh.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tracker/tracker_retry_store.dart';

void main() {
  test('jarum121: hitungan retry raksasa jadi 0, sah utuh', () {
    final now = DateTime.now().millisecondsSinceEpoch;
    final bad = TrackerQueuedWrite.fromMap({
      'trackerName': 'Fake',
      'op': 'scrobble',
      'args': {'malId': 55},
      'auto': false,
      'attempts': 9223372036854775807,
      'enqueuedAtMs': 1e30,
      'nextAttemptAtMs': 9223372036854775807,
    });
    expect(bad, isNotNull);
    expect(bad!.attempts, 0);
    expect(bad.enqueuedAtMs, 0);
    expect(bad.nextAttemptAtMs, 0);

    final farFuture = TrackerQueuedWrite.fromMap({
      'trackerName': 'Fake',
      'op': 'scrobble',
      'args': {'malId': 55},
      'attempts': 99,
      'enqueuedAtMs': now + 365 * 24 * 3600 * 1000,
      'nextAttemptAtMs': now + 365 * 24 * 3600 * 1000,
    });
    expect(farFuture!.attempts, 0);
    expect(farFuture.enqueuedAtMs, 0);
    expect(farFuture.nextAttemptAtMs, 0);

    final ok = TrackerQueuedWrite.fromMap({
      'trackerName': 'Fake',
      'op': 'scrobble',
      'args': {'malId': 55},
      'attempts': 3,
      'enqueuedAtMs': now - 1000,
      'nextAttemptAtMs': now + 3600000,
    });
    expect(ok!.attempts, 3);
    expect(ok.enqueuedAtMs, now - 1000);
    expect(ok.nextAttemptAtMs, now + 3600000);
  });
}
