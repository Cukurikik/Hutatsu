// L4: a guessed Apple TV answer must not be cached for the
// process lifetime — capability gates (push included) would
// otherwise run on a wrong platform fact after a channel that
// simply was not ready yet.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/platform/apple_tv.dart';

void main() {
  setUp(resetAppleTvForTest);
  tearDown(resetAppleTvForTest);

  test('channel failure is not cached, later answer wins', () async {
    var calls = 0;
    Future<bool?> probe() async {
      calls++;
      if (calls == 1) throw StateError('channel not ready');
      return true;
    }

    // First call falls back to the guess (false on this host)…
    expect(await resolveAppleTv(probe: probe, isIos: true), isFalse);
    // …but does not cache it: the retry learns the truth.
    expect(await resolveAppleTv(probe: probe, isIos: true), isTrue);
    expect(isAppleTv, isTrue);
    // The definitive answer is cached.
    expect(await resolveAppleTv(probe: probe, isIos: true), isTrue);
    expect(calls, 2);
  });

  test('explicit false answer is cached', () async {
    var calls = 0;
    Future<bool?> probe() async {
      calls++;
      return false;
    }

    expect(await resolveAppleTv(probe: probe, isIos: true), isFalse);
    expect(await resolveAppleTv(probe: probe, isIos: true), isFalse);
    expect(calls, 1);
  });

  test('non-iOS is definitively not Apple TV, probe untouched', () async {
    var calls = 0;
    expect(
      await resolveAppleTv(
        probe: () async {
          calls++;
          return true;
        },
        isIos: false,
      ),
      isFalse,
    );
    expect(calls, 0);
    expect(isAppleTv, isFalse);
  });
}
