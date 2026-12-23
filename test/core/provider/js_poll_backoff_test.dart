// AY60: JS bridge polling must not spin at a fixed 10 ms for the
// whole call timeout (100 polls/s of eval + native-request drain).
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/provider/js_poll_backoff.dart';

void main() {
  group('JsPollBackoff', () {
    test('fast path keeps 10 ms for the first polls', () {
      final b = JsPollBackoff();
      for (var i = 0; i < JsPollBackoff.fastPolls; i++) {
        expect(b.next(), const Duration(milliseconds: 10));
      }
    });

    test('delay grows after the fast path and caps', () {
      final b = JsPollBackoff();
      Duration last = Duration.zero;
      for (var i = 0; i < JsPollBackoff.fastPolls + 30; i++) {
        last = b.next();
      }
      expect(last, JsPollBackoff.maxDelay);
      expect(JsPollBackoff.maxDelay.inMilliseconds, lessThanOrEqualTo(150));
    });

    test('a 30 s call polls far fewer than 3000 times', () {
      final b = JsPollBackoff();
      var elapsed = Duration.zero;
      var polls = 0;
      while (elapsed < const Duration(seconds: 30)) {
        elapsed += b.next();
        polls++;
      }
      // Fixed 10 ms would be 3000 polls; backoff must cut that hard.
      expect(polls, lessThan(400));
    });

    test('delays are monotonic non-decreasing', () {
      final b = JsPollBackoff();
      var prev = Duration.zero;
      for (var i = 0; i < 60; i++) {
        final d = b.next();
        expect(d >= prev, isTrue);
        prev = d;
      }
    });
  });
}
