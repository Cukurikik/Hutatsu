import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/tts/piper_downloads.dart';
import 'package:hutatsu/features/tts/piper_store.dart';

void main() {
  test(
    'two concurrent downloads do not both start (ronde 21)',
    () async {
      // The guard is `if (busy) return false` — but the claim (`_set(v, 0)`)
      // only happens AFTER `await _store.engineReady()`, so two calls that
      // arrive together both pass the guard while the first is still
      // awaiting the engine check, and both install at once. On the host
      // engineReady() answers immediately (no engine on non-Android), so
      // the gap is a single microtask — exactly the window a second call
      // slips through.
      final downloads = PiperDownloads.instance;
      final first = piperVoices[0];
      final second = piperVoices[1];
      var bothActive = false;
      void listener() {
        if (downloads.of(first) != null && downloads.of(second) != null) {
          bothActive = true;
        }
      }

      downloads.addListener(listener);
      try {
        final f1 = downloads.download(first);
        final f2 = downloads.download(second);
        await Future.wait([f1, f2]);
        expect(
          bothActive,
          isFalse,
          reason: 'the second call must see busy and return false',
        );
        expect(downloads.busy, isFalse);
      } finally {
        downloads.removeListener(listener);
      }
    },
  );
}
