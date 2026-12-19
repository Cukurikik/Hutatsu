import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/next_episode_countdown.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 12);
  NextReleaseCandidate c(String title, int ep, Duration ahead) =>
      NextReleaseCandidate(title: title, episode: ep, airsAt: now.add(ahead));

  group('pickNextRelease', () {
    test('picks the nearest still-upcoming episode', () {
      final picked = pickNextRelease([
        c('Later', 3, const Duration(days: 2)),
        c('Soon', 12, const Duration(hours: 5)),
        c('Past', 11, const Duration(hours: -1)),
      ], now);
      expect(picked?.title, 'Soon');
      expect(picked?.episode, 12);
    });

    test('an instant exactly at now is released, not upcoming', () {
      expect(pickNextRelease([c('Now', 1, Duration.zero)], now), isNull);
    });

    test('unknown episode numbers never fill the widget', () {
      expect(
        pickNextRelease([c('Mystery', 0, const Duration(hours: 1))], now),
        isNull,
      );
    });

    test('ties break deterministically by episode then title', () {
      final picked = pickNextRelease([
        c('Beta', 2, const Duration(hours: 1)),
        c('Alpha', 2, const Duration(hours: 1)),
        c('Gamma', 1, const Duration(hours: 1)),
      ], now);
      expect(picked?.title, 'Gamma');
    });

    test('builds a candidate from an airing entry', () {
      final entry = AiringEntry(
        malId: const MalId(1),
        title: 'Show',
        coverUrl: null,
        episode: 7,
        airsAtLocal: now.add(const Duration(hours: 3)),
        format: 'TV',
      );
      final candidate = NextReleaseCandidate.fromAiringEntry(entry);
      expect(candidate.episode, 7);
      expect(candidate.airsAt, entry.airsAtLocal);
    });
  });

  group('countdownLabel', () {
    test('rounds minutes up so a future episode never reads in 0m', () {
      expect(
        countdownLabel(airsAt: now.add(const Duration(seconds: 20)), now: now),
        'in 1m',
      );
      expect(
        countdownLabel(
          airsAt: now.add(const Duration(minutes: 59, seconds: 1)),
          now: now,
        ),
        'in 1h 0m',
      );
    });

    test('formats hours and days', () {
      expect(
        countdownLabel(
          airsAt: now.add(const Duration(hours: 5, minutes: 12)),
          now: now,
        ),
        'in 5h 12m',
      );
      expect(
        countdownLabel(
          airsAt: now.add(const Duration(days: 2, hours: 3)),
          now: now,
        ),
        'in 2d 3h',
      );
      expect(countdownLabel(airsAt: now, now: now), 'Airing now');
    });
  });

  group('nextEpisodeSnapshot privacy gate', () {
    final candidate = c('Secret Show', 12, const Duration(hours: 5));

    test('incognito clears even with a candidate and opt-in', () {
      final s = nextEpisodeSnapshot(
        candidate: candidate,
        incognito: true,
        identityLoaded: true,
        showTitleOptIn: true,
      );
      expect(s.kind, NextEpisodeWidgetKind.clear);
      expect(s.payload, {'kind': 'clear'});
    });

    test('unloaded identity clears (fail-closed)', () {
      final s = nextEpisodeSnapshot(
        candidate: candidate,
        incognito: false,
        identityLoaded: false,
        showTitleOptIn: true,
      );
      expect(s.kind, NextEpisodeWidgetKind.clear);
      expect(s.title, isNull);
      expect(s.episode, isNull);
    });

    test('no candidate is an honest empty, not a stale episode', () {
      final s = nextEpisodeSnapshot(
        candidate: null,
        incognito: false,
        identityLoaded: true,
        showTitleOptIn: true,
      );
      expect(s.kind, NextEpisodeWidgetKind.empty);
      expect(s.payload.containsKey('episode'), isFalse);
    });

    test('without opt-in the snapshot is generic: no title anywhere', () {
      final s = nextEpisodeSnapshot(
        candidate: candidate,
        incognito: false,
        identityLoaded: true,
        showTitleOptIn: false,
      );
      expect(s.kind, NextEpisodeWidgetKind.generic);
      expect(s.title, isNull);
      expect(s.payload.toString(), isNot(contains('Secret')));
      expect(s.episode, 12);
      expect(
        s.payload['airsAtMs'],
        '${candidate.airsAt.millisecondsSinceEpoch}',
      );
    });

    test('opt-in shows the sanitized title', () {
      final s = nextEpisodeSnapshot(
        candidate: c('  My\nShow\u0000  ', 4, const Duration(hours: 1)),
        incognito: false,
        identityLoaded: true,
        showTitleOptIn: true,
      );
      expect(s.kind, NextEpisodeWidgetKind.titled);
      expect(s.title, 'My Show');
    });

    test('opt-in with an unprintable title downgrades to generic', () {
      final s = nextEpisodeSnapshot(
        candidate: c('\u0001\u0002', 4, const Duration(hours: 1)),
        incognito: false,
        identityLoaded: true,
        showTitleOptIn: true,
      );
      expect(s.kind, NextEpisodeWidgetKind.generic);
      expect(s.title, isNull);
    });
  });

  test('sanitizeWidgetTitle caps length and rejects blanks', () {
    expect(sanitizeWidgetTitle(null), isNull);
    expect(sanitizeWidgetTitle('   '), isNull);
    expect(sanitizeWidgetTitle('x' * 200)?.length, 80);
  });
}
