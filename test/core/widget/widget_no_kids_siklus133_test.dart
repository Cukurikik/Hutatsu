import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/schedule/next_episode_countdown.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/widget/continue_widget_snapshot.dart';

// Siklus133: leg Kids judul widget dicabut. Opt-in, proven-safe,
// adult-marker, incognito, identity fail-closed tetap utuh.
void main() {
  const kidsGate = ContinueWidgetGate(
    identityLoaded: true,
    isKids: true,
    showTitlesOptIn: true,
    provenSafeSourceIds: {SourceId('src1'), SourceId('safe-src')},
  );

  test('continue widget: Kids gate no longer blocks titled snapshot', () {
    final s = buildContinueWidgetSnapshot(
      HistoryEntry(
        sourceId: const SourceId('src1'),
        showId: const ShowId('show1'),
        showTitle: 'Frieren',
        cover: ImageUrl.fromNullable('https://img.example/cover.jpg'),
        showUrl: const ShowUrl('https://example.com/show1'),
        category: 'anime',
        episodeId: const EpisodeId('ep1'),
        episodeNumber: 12,
        episodeUrl: const EpisodeUrl('https://example.com/ep1'),
        position: const Duration(minutes: 11),
        duration: const Duration(minutes: 20),
        updatedAt: 1,
      ),
      gate: kidsGate,
      labels: ContinueWidgetLabels.english,
    );
    expect(s.kind, ContinueWidgetKind.titled);
    expect(s.title, 'Frieren');
    expect(s.coverUrl, isNotNull);
  });

  test('next episode widget: Kids gate no longer blocks titled', () {
    final now = DateTime.utc(2026, 12, 20, 3, 45);
    final snap = buildNextEpisodeWidgetSnapshot(
      [
        NextReleaseCandidate(
          identity: 'a|/x',
          episode: 12,
          airsAtUtc: now.add(const Duration(days: 2, hours: 3)),
          title: 'Frieren',
          sourceId: const SourceId('safe-src'),
        ),
      ],
      gate: kidsGate,
      labels: NextEpisodeWidgetLabels.english,
      clock: FakeClock(now),
    );
    expect(snap.kind, NextEpisodeWidgetKind.titled);
    expect(snap.title, 'Frieren');
  });

  test('opt-in off and incognito still fail closed under Kids gate', () {
    const optOut = ContinueWidgetGate(
      identityLoaded: true,
      isKids: true,
      provenSafeSourceIds: {SourceId('src1')},
    );
    final entry = HistoryEntry(
      sourceId: const SourceId('src1'),
      showId: const ShowId('show1'),
      showTitle: 'Frieren',
      showUrl: const ShowUrl('https://example.com/show1'),
      category: 'anime',
      episodeId: const EpisodeId('ep1'),
      episodeNumber: 12,
      episodeUrl: const EpisodeUrl('https://example.com/ep1'),
      position: const Duration(minutes: 11),
      duration: const Duration(minutes: 20),
      updatedAt: 1,
    );
    expect(
      buildContinueWidgetSnapshot(
        entry,
        gate: optOut,
        labels: ContinueWidgetLabels.english,
      ).kind,
      ContinueWidgetKind.generic,
    );
    const incognito = ContinueWidgetGate(
      identityLoaded: true,
      isKids: true,
      incognito: true,
      showTitlesOptIn: true,
      provenSafeSourceIds: {SourceId('src1')},
    );
    expect(
      buildContinueWidgetSnapshot(
        entry,
        gate: incognito,
        labels: ContinueWidgetLabels.english,
      ).kind,
      ContinueWidgetKind.clear,
    );
  });
}
