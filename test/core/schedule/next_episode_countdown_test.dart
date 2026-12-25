import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/next_episode_countdown.dart';
import 'package:hutatsu/core/schedule/release_subscription_store.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/widget/continue_widget_snapshot.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 3, 45);
  final clock = FakeClock(now);

  NextReleaseCandidate cand({
    String identity = 'a|/x',
    int episode = 12,
    Duration inFuture = const Duration(days: 2, hours: 3),
    String? title,
    SourceId? sourceId,
    bool isAdult = false,
  }) => NextReleaseCandidate(
    identity: identity,
    episode: episode,
    airsAtUtc: now.add(inFuture),
    title: title,
    sourceId: sourceId,
    isAdult: isAdult,
  );

  const openGate = ContinueWidgetGate(
    identityLoaded: true,
    showTitlesOptIn: true,
    provenSafeSourceIds: {SourceId('safe-src')},
  );

  group('pickNextRelease', () {
    test('picks the nearest upcoming, ignoring released', () {
      final picked = pickNextRelease([
        cand(identity: 'far', inFuture: const Duration(days: 5)),
        cand(identity: 'past', inFuture: const Duration(hours: -1)),
        cand(identity: 'near', inFuture: const Duration(hours: 2)),
      ], now);
      expect(picked?.identity, 'near');
    });

    test('exact instant is released, not a zero countdown', () {
      expect(
        pickNextRelease([cand(inFuture: Duration.zero)], now),
        isNull,
      );
    });

    test('episode below 1 is unknown and dropped', () {
      expect(pickNextRelease([cand(episode: 0)], now), isNull);
    });

    test('ties break on episode then identity, deterministically', () {
      final picked = pickNextRelease([
        cand(identity: 'b', episode: 9),
        cand(identity: 'a', episode: 9),
        cand(identity: 'c', episode: 7),
      ], now);
      expect(picked?.identity, 'c');
      final tied = pickNextRelease([
        cand(identity: 'b', episode: 9),
        cand(identity: 'a', episode: 9),
      ], now);
      expect(tied?.identity, 'a');
    });
  });

  group('buildNextEpisodeWidgetSnapshot', () {
    test('incognito or unloaded identity clears totally', () {
      for (final gate in [
        const ContinueWidgetGate(incognito: true, identityLoaded: true),
        const ContinueWidgetGate(),
      ]) {
        final snap = buildNextEpisodeWidgetSnapshot(
          [cand(title: 'Show', sourceId: const SourceId('safe-src'))],
          gate: gate,
          labels: NextEpisodeWidgetLabels.english,
          clock: clock,
        );
        expect(snap.kind, NextEpisodeWidgetKind.clear);
        expect(snap.title, isEmpty);
        expect(snap.airsAtMs, 0);
      }
    });

    test('nothing upcoming is the honest empty state', () {
      final snap = buildNextEpisodeWidgetSnapshot(
        [cand(inFuture: const Duration(hours: -2))],
        gate: openGate,
        labels: NextEpisodeWidgetLabels.english,
        clock: clock,
      );
      expect(snap.kind, NextEpisodeWidgetKind.empty);
      expect(snap.episode, 0);
      expect(snap.toPayload()['airsAtMs'], isNull);
    });

    test('titled only with opt-in, proven-safe source, clean title', () {
      final snap = buildNextEpisodeWidgetSnapshot(
        [cand(title: 'Frieren', sourceId: const SourceId('safe-src'))],
        gate: openGate,
        labels: NextEpisodeWidgetLabels.english,
        clock: clock,
      );
      expect(snap.kind, NextEpisodeWidgetKind.titled);
      expect(snap.title, 'Frieren');
      expect(snap.sub, 'Episode 12 · in 2d 3h');
      expect(
        snap.airsAtMs,
        now.add(const Duration(days: 2, hours: 3)).millisecondsSinceEpoch,
      );
      expect(snap.toPayload()['airsAtMs'], '${snap.airsAtMs}');
    });

    test('generic when opt-in off, adult, or unproven source', () {
      final cases = <(ContinueWidgetGate, NextReleaseCandidate)>[
        (
          const ContinueWidgetGate(identityLoaded: true),
          cand(title: 'Frieren', sourceId: const SourceId('safe-src')),
        ),
        (
          openGate,
          cand(
            title: 'Frieren',
            sourceId: const SourceId('safe-src'),
            isAdult: true,
          ),
        ),
        (
          openGate,
          cand(title: 'Frieren', sourceId: const SourceId('other-src')),
        ),
        // Catalogue candidate: title but no source identity.
        (openGate, cand(title: 'Frieren')),
        // Subscription candidate: source but no stored title.
        (openGate, cand(sourceId: const SourceId('safe-src'))),
      ];
      for (final (gate, candidate) in cases) {
        final snap = buildNextEpisodeWidgetSnapshot(
          [candidate],
          gate: gate,
          labels: NextEpisodeWidgetLabels.english,
          clock: clock,
        );
        expect(snap.kind, NextEpisodeWidgetKind.generic);
        expect(snap.title, 'Release schedule');
        expect(snap.sub, 'Episode 12 · in 2d 3h');
      }
    });

    test('Kids gate no longer blocks titled when opted in', () {
      final snap = buildNextEpisodeWidgetSnapshot(
        [cand(title: 'Frieren', sourceId: const SourceId('safe-src'))],
        gate: const ContinueWidgetGate(
          identityLoaded: true,
          isKids: true,
          showTitlesOptIn: true,
          provenSafeSourceIds: {SourceId('safe-src')},
        ),
        labels: NextEpisodeWidgetLabels.english,
        clock: clock,
      );
      expect(snap.kind, NextEpisodeWidgetKind.titled);
      expect(snap.title, 'Frieren');
    });

    test('adult-marked title stays generic even when proven safe', () {
      final snap = buildNextEpisodeWidgetSnapshot(
        [
          cand(
            title: 'Sex Education',
            sourceId: const SourceId('safe-src'),
          ),
        ],
        gate: openGate,
        labels: NextEpisodeWidgetLabels.english,
        clock: clock,
      );
      expect(snap.kind, NextEpisodeWidgetKind.generic);
    });

    test('signature ignores countdown text, tracks the episode', () {
      final a = buildNextEpisodeWidgetSnapshot(
        [cand()],
        gate: openGate,
        labels: NextEpisodeWidgetLabels.english,
        clock: clock,
      );
      final b = buildNextEpisodeWidgetSnapshot(
        [cand()],
        gate: openGate,
        labels: NextEpisodeWidgetLabels.english,
        clock: FakeClock(now.add(const Duration(minutes: 30))),
      );
      expect(a.signature, b.signature);
      expect(a.sub, isNot(b.sub));
    });
  });

  group('candidate adapters', () {
    test('subscription carries no title, keeps adult flag', () {
      final sub = ReleaseSubscription(
        owner: 'o',
        profileId: 'p',
        sourceId: 'safe-src',
        url: '/show',
        episode: 4,
        airsAtUtc: now.add(const Duration(hours: 5)),
        source: 'AniList',
        isAdult: true,
        createdAtMs: 0,
      );
      final c = NextReleaseCandidate.fromSubscription(sub);
      expect(c.title, isNull);
      expect(c.sourceId, const SourceId('safe-src'));
      expect(c.isAdult, isTrue);
      expect(c.episode, 4);
    });

    test('airing entry converts local instant to UTC', () {
      final local = DateTime(2026, 12, 21, 9, 30);
      final entry = AiringEntry(
        malId: null,
        title: 'Show',
        coverUrl: null,
        episode: 3,
        airsAtLocal: local,
        format: 'TV',
      );
      final c = NextReleaseCandidate.fromAiringEntry(entry);
      expect(c.airsAtUtc, local.toUtc());
      expect(c.airsAtUtc.isUtc, isTrue);
      expect(c.sourceId, isNull);
    });
  });
}
