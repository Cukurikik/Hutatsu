import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/search/tv_voice_search_gate.dart';

TvVoiceGateFacts facts({
  bool identityLoaded = true,
  bool incognito = false,
  bool recognizerAvailable = true,
  bool microphoneGranted = true,
  String contextKey = 'owner/viewer',
}) => TvVoiceGateFacts(
  identityLoaded: identityLoaded,
  incognito: incognito,
  recognizerAvailable: recognizerAvailable,
  microphoneGranted: microphoneGranted,
  contextKey: contextKey,
);

void main() {
  group('TvVoiceGateFacts', () {
    test('open only when every fact passes', () {
      expect(facts().allowed, isTrue);
      expect(facts().affordanceVisible, isTrue);
    });

    test('identity and incognito hide the affordance entirely', () {
      for (final f in [
        facts(identityLoaded: false),
        facts(incognito: true),
        facts(recognizerAvailable: false),
      ]) {
        expect(f.affordanceVisible, isFalse);
        expect(f.allowed, isFalse);
      }
    });

    test('denied microphone shows the mic but never allows listening', () {
      final f = facts(microphoneGranted: false);
      expect(f.affordanceVisible, isTrue);
      expect(f.block, TvVoiceBlock.microphoneDenied);
    });

    test('block order decides incognito before the microphone', () {
      expect(
        facts(incognito: true, microphoneGranted: false).block,
        TvVoiceBlock.incognito,
      );
      expect(
        facts(identityLoaded: false, incognito: true).block,
        TvVoiceBlock.identityNotLoaded,
      );
    });

    test('a context change invalidates a late result', () {
      expect(facts().sameContextAs(facts()), isTrue);
      expect(
        facts().sameContextAs(facts(contextKey: 'owner/other')),
        isFalse,
      );
      expect(facts().sameContextAs(facts(incognito: true)), isFalse);
      expect(facts().sameContextAs(facts(identityLoaded: false)), isFalse);
    });
  });

  group('sanitizeTvVoiceQuery', () {
    test('trims and collapses whitespace', () {
      expect(sanitizeTvVoiceQuery('  Frieren   Beyond  '), 'Frieren Beyond');
    });

    test('null, blank, and control-only results are no query', () {
      expect(sanitizeTvVoiceQuery(null), isNull);
      expect(sanitizeTvVoiceQuery('   '), isNull);
      expect(sanitizeTvVoiceQuery('\x00\x01\x1F'), isNull);
    });

    test('control characters cannot smuggle line breaks into search', () {
      expect(sanitizeTvVoiceQuery('Naruto\nShippuden\t'), 'Naruto Shippuden');
    });

    test('an overlong transcript is capped', () {
      final q = sanitizeTvVoiceQuery('a' * 500)!;
      expect(q.length, kTvVoiceMaxQueryLength);
    });
  });
}
