// Declarative synced-lyrics plugin entries for Echo. Every
// fixture is invented here; no real lyrics, plugin, or network.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_declarative_lyrics.dart';

const _gate = EchoLyricsGateContext(
  identityLoaded: true,
  isKids: false,
  incognito: false,
  adultContentEnabled: false,
);

const _lrc = '[00:01.00] first line\n'
    '[00:05.50] second line\n'
    '[00:09.000]\n'
    '[00:12.25] last line\n';

Map<String, dynamic> _entry({
  String pluginId = 'lyrics.example',
  int priority = 10,
  String language = 'id',
  bool explicit = false,
  int? declaredDurationMs = 180000,
  String lrc = _lrc,
}) =>
    {
      'pluginId': pluginId,
      'kind': 'metadata',
      'hook': 'lyrics',
      'runtime': 'declarative',
      'priority': priority,
      'language': language,
      'explicit': explicit,
      'declaredDurationMs': declaredDurationMs,
      'lrc': lrc,
    };

void main() {
  group('parseEchoSyncedLrc', () {
    test('parses centisecond and millisecond stamps', () {
      final lines = parseEchoSyncedLrc(_lrc)!;
      expect(lines.map((l) => l.startMs), [1000, 5500, 9000, 12250]);
      expect(lines[2].text, isEmpty);
    });

    test('rejects plain untimed lyrics and metadata tags', () {
      expect(parseEchoSyncedLrc('just words\nmore words'), isNull);
      expect(parseEchoSyncedLrc('[ti:Title]\n[00:01.00] x'), isNull);
      expect(parseEchoSyncedLrc('[offset:+500]\n[00:01.00] x'), isNull);
    });

    test('rejects non-monotonic and out-of-duration stamps', () {
      expect(
        parseEchoSyncedLrc('[00:05.00] a\n[00:04.00] b'),
        isNull,
      );
      expect(
        parseEchoSyncedLrc('[03:01.01] a', trackDurationMs: 180000),
        isNull,
      );
      expect(
        parseEchoSyncedLrc('[03:00.50] a', trackDurationMs: 180000),
        isNotNull,
      );
      expect(parseEchoSyncedLrc('[721:00.00] a'), isNull);
      expect(parseEchoSyncedLrc('[00:60.00] a'), isNull);
    });

    test('rejects dirty text: controls, bidi, urls, credentials', () {
      expect(parseEchoSyncedLrc('[00:01.00] a\u202eb'), isNull);
      expect(parseEchoSyncedLrc('[00:01.00] a\u0007b'), isNull);
      expect(parseEchoSyncedLrc('[00:01.00] a\u200bb'), isNull);
      expect(
        parseEchoSyncedLrc('[00:01.00] see https://example.invalid/x'),
        isNull,
      );
      expect(parseEchoSyncedLrc('[00:01.00] token=abc'), isNull);
      expect(parseEchoSyncedLrc('[00:01.00] visit www.example.invalid'), isNull);
      expect(parseEchoSyncedLrc('[00:01.00] javascript:alert'), isNull);
      expect(parseEchoSyncedLrc('[00:01.00] a\ud800b'), isNull);
    });

    test('caps lines, line length, and same-stamp pileup', () {
      final many = List.generate(
        501,
        (i) => '[${(i ~/ 60).toString().padLeft(2, '0')}:'
            '${(i % 60).toString().padLeft(2, '0')}.00] x',
      ).join('\n');
      expect(parseEchoSyncedLrc(many), isNull);
      expect(
        parseEchoSyncedLrc('[00:01.00] ${'x' * 501}'),
        isNull,
      );
      final pileup = List.generate(5, (i) => '[00:01.00] line $i').join('\n');
      expect(parseEchoSyncedLrc(pileup), isNull);
    });

    test('rejects empty and all-instrumental input', () {
      expect(parseEchoSyncedLrc(''), isNull);
      expect(parseEchoSyncedLrc('[00:01.00]\n[00:02.00]'), isNull);
    });
  });

  group('parseEchoDeclarativeLyricsEntry', () {
    test('accepts a well-formed entry', () {
      final candidate = parseEchoDeclarativeLyricsEntry(_entry())!;
      expect(candidate.pluginId, 'lyrics.example');
      expect(candidate.lines, hasLength(4));
      expect(candidate.isBuiltin, isFalse);
    });

    test('closed field set: credential and unknown fields refused', () {
      expect(
        parseEchoDeclarativeLyricsEntry(_entry()..['apiKey'] = 'x'),
        isNull,
      );
      expect(
        parseEchoDeclarativeLyricsEntry(_entry()..['url'] = 'https://x'),
        isNull,
      );
    });

    test('kind, hook, and runtime are pinned', () {
      expect(
        parseEchoDeclarativeLyricsEntry(_entry()..['kind'] = 'player'),
        isNull,
      );
      expect(
        parseEchoDeclarativeLyricsEntry(_entry()..['hook'] = 'poster'),
        isNull,
      );
      expect(
        parseEchoDeclarativeLyricsEntry(_entry()..['runtime'] = 'dart'),
        isNull,
      );
      expect(
        parseEchoDeclarativeLyricsEntry(_entry()..['runtime'] = 'js'),
        isNull,
      );
    });

    test('priority, language, explicit, duration are typed', () {
      expect(parseEchoDeclarativeLyricsEntry(_entry(priority: 101)), isNull);
      expect(parseEchoDeclarativeLyricsEntry(_entry(priority: -101)), isNull);
      expect(
        parseEchoDeclarativeLyricsEntry(_entry()..['priority'] = 1.5),
        isNull,
      );
      expect(
        parseEchoDeclarativeLyricsEntry(_entry(language: 'not a tag')),
        isNull,
      );
      expect(
        parseEchoDeclarativeLyricsEntry(_entry()..['explicit'] = 'no'),
        isNull,
      );
      expect(
        parseEchoDeclarativeLyricsEntry(_entry(declaredDurationMs: -1)),
        isNull,
      );
      expect(
        parseEchoDeclarativeLyricsEntry(_entry(pluginId: '../evil')),
        isNull,
      );
      expect(
        parseEchoDeclarativeLyricsEntry(_entry(pluginId: 'builtin')),
        isNull,
      );
    });
  });

  group('resolveEchoLyrics gate', () {
    test('kids, incognito, and unloaded identity block entirely', () {
      for (final gate in [
        const EchoLyricsGateContext(
          identityLoaded: false,
          isKids: false,
          incognito: false,
          adultContentEnabled: true,
        ),
        const EchoLyricsGateContext(
          identityLoaded: true,
          isKids: true,
          incognito: false,
          adultContentEnabled: true,
        ),
        const EchoLyricsGateContext(
          identityLoaded: true,
          isKids: false,
          incognito: true,
          adultContentEnabled: true,
        ),
      ]) {
        final result = resolveEchoLyrics(
          gate: gate,
          trackExplicit: false,
          pluginEntries: [_entry()],
          builtin: EchoLyricsCandidate.builtin(lrc: _lrc),
        );
        expect(result.candidate, isNull);
        expect(result.blockReason, isNotNull);
        expect(result.rejectedPluginIds, isEmpty);
      }
    });

    test('explicit track under closed 18+ gate blocks entirely', () {
      final result = resolveEchoLyrics(
        gate: _gate,
        trackExplicit: true,
        pluginEntries: [_entry()],
      );
      expect(result.blockReason, EchoLyricsBlockReason.explicitTrack);
      expect(result.candidate, isNull);
    });

    test('explicit candidate filtered, clean alternative wins', () {
      final result = resolveEchoLyrics(
        gate: _gate,
        trackExplicit: false,
        pluginEntries: [
          _entry(pluginId: 'lyrics.explicit', priority: 50, explicit: true),
          _entry(pluginId: 'lyrics.clean', priority: 5),
        ],
        trackDurationMs: 180000,
      );
      expect(result.candidate?.pluginId, 'lyrics.clean');
      expect(result.rejectedPluginIds, contains('lyrics.explicit'));
    });

    test('explicit candidate allowed when 18+ enabled', () {
      final result = resolveEchoLyrics(
        gate: const EchoLyricsGateContext(
          identityLoaded: true,
          isKids: false,
          incognito: false,
          adultContentEnabled: true,
        ),
        trackExplicit: true,
        pluginEntries: [_entry(explicit: true)],
        trackDurationMs: 180000,
      );
      expect(result.candidate, isNotNull);
    });
  });

  group('resolveEchoLyrics ordering and matching', () {
    test('positive priority plugin overrides builtin', () {
      final result = resolveEchoLyrics(
        gate: _gate,
        trackExplicit: false,
        pluginEntries: [_entry(priority: 1)],
        builtin: EchoLyricsCandidate.builtin(lrc: _lrc),
        trackDurationMs: 180000,
      );
      expect(result.candidate?.isBuiltin, isFalse);
    });

    test('builtin wins ties and non-positive plugin priority', () {
      for (final priority in [0, -10]) {
        final result = resolveEchoLyrics(
          gate: _gate,
          trackExplicit: false,
          pluginEntries: [_entry(priority: priority)],
          builtin: EchoLyricsCandidate.builtin(lrc: _lrc),
          trackDurationMs: 180000,
        );
        expect(result.candidate?.isBuiltin, isTrue, reason: '$priority');
      }
    });

    test('invalid entry skipped, next candidate wins', () {
      final result = resolveEchoLyrics(
        gate: _gate,
        trackExplicit: false,
        pluginEntries: [
          _entry(pluginId: 'lyrics.broken', priority: 90, lrc: 'plain'),
          _entry(pluginId: 'lyrics.good', priority: 1),
        ],
        trackDurationMs: 180000,
      );
      expect(result.candidate?.pluginId, 'lyrics.good');
      expect(result.rejectedPluginIds, contains('lyrics.broken'));
    });

    test('duplicate plugin id refused', () {
      final result = resolveEchoLyrics(
        gate: _gate,
        trackExplicit: false,
        pluginEntries: [_entry(), _entry()],
        trackDurationMs: 180000,
      );
      expect(result.candidate?.pluginId, 'lyrics.example');
      expect(result.rejectedPluginIds, ['lyrics.example']);
    });

    test('id reserved by invalid entry cannot be reused', () {
      final result = resolveEchoLyrics(
        gate: _gate,
        trackExplicit: false,
        pluginEntries: [
          _entry(lrc: 'plain'),
          _entry(),
        ],
        trackDurationMs: 180000,
      );
      expect(result.candidate, isNull);
    });

    test('language primary subtag must match request', () {
      final mismatch = resolveEchoLyrics(
        gate: _gate,
        trackExplicit: false,
        pluginEntries: [_entry(language: 'ja')],
        trackDurationMs: 180000,
        requestedLanguage: 'id-ID',
      );
      expect(mismatch.candidate, isNull);
      final match = resolveEchoLyrics(
        gate: _gate,
        trackExplicit: false,
        pluginEntries: [_entry(language: 'id-ID')],
        trackDurationMs: 180000,
        requestedLanguage: 'id',
      );
      expect(match.candidate, isNotNull);
    });

    test('declared duration beyond two seconds refused', () {
      final result = resolveEchoLyrics(
        gate: _gate,
        trackExplicit: false,
        pluginEntries: [_entry(declaredDurationMs: 190000)],
        trackDurationMs: 180000,
      );
      expect(result.candidate, isNull);
      final near = resolveEchoLyrics(
        gate: _gate,
        trackExplicit: false,
        pluginEntries: [_entry(declaredDurationMs: 181500)],
        trackDurationMs: 180000,
      );
      expect(near.candidate, isNotNull);
    });

    test('no candidates resolves empty without block', () {
      final result = resolveEchoLyrics(
        gate: _gate,
        trackExplicit: false,
        pluginEntries: const [],
      );
      expect(result.candidate, isNull);
      expect(result.blockReason, isNull);
    });
  });

  group('echoActiveLyricIndex', () {
    test('binary search boundaries', () {
      final lines = parseEchoSyncedLrc(_lrc)!;
      expect(echoActiveLyricIndex(lines, 0), -1);
      expect(echoActiveLyricIndex(lines, 1000), 0);
      expect(echoActiveLyricIndex(lines, 5499), 0);
      expect(echoActiveLyricIndex(lines, 5500), 1);
      expect(echoActiveLyricIndex(lines, 999999), 3);
      expect(echoActiveLyricIndex(const [], 1000), -1);
    });
  });
}
