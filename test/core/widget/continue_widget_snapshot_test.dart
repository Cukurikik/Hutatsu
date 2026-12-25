import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/widget/continue_widget_snapshot.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

HistoryEntry entry({
  String title = 'Frieren',
  String source = 'src1',
  String? cover = 'https://img.example/cover.jpg',
}) => HistoryEntry(
  sourceId: SourceId(source),
  showId: const ShowId('show1'),
  showTitle: title,
  cover: ImageUrl.fromNullable(cover),
  showUrl: const ShowUrl('https://example.com/show1'),
  category: 'anime',
  episodeId: const EpisodeId('ep1'),
  episodeNumber: 12,
  episodeUrl: const EpisodeUrl('https://example.com/ep1'),
  position: const Duration(minutes: 11),
  duration: const Duration(minutes: 20),
  updatedAt: 1,
);

ContinueWidgetSnapshot build(
  HistoryEntry? e, {
  bool incognito = false,
  bool identityLoaded = true,
  bool isKids = false,
  bool optIn = false,
  Set<SourceId> nsfw = const {},
  Set<SourceId> safe = const {SourceId('src1'), SourceId('bad')},
}) => buildContinueWidgetSnapshot(
  e,
  gate: ContinueWidgetGate(
    incognito: incognito,
    identityLoaded: identityLoaded,
    isKids: isKids,
    showTitlesOptIn: optIn,
    provenSafeSourceIds: safe,
    nsfwSourceIds: nsfw,
  ),
  labels: ContinueWidgetLabels.english,
);

void main() {
  group('continue widget gate (ronde 75)', () {
    test('default opt-in off: generic, no title/cover/identity', () {
      final s = build(entry());
      expect(s.kind, ContinueWidgetKind.generic);
      expect(s.title, 'Continue Watching');
      expect(s.coverUrl, isNull);
      expect(s.sourceId, isNull);
      expect(s.showId, isNull);
      expect(s.progress, 55);
    });

    test('opt-in + safe title: titled with cover and episode line', () {
      final s = build(entry(), optIn: true);
      expect(s.kind, ContinueWidgetKind.titled);
      expect(s.title, 'Frieren');
      expect(s.sub, 'Episode 12 · 9 min left');
      expect(s.coverUrl, isNotNull);
      expect(s.sourceId, const SourceId('src1'));
    });

    test('Kids gate no longer blocks titled when opted in', () {
      final s = build(entry(), optIn: true, isKids: true);
      expect(s.kind, ContinueWidgetKind.titled);
      expect(s.title, 'Frieren');
      expect(s.coverUrl, isNotNull);
    });

    test('NSFW source never titled', () {
      final s = build(
        entry(source: 'bad'),
        optIn: true,
        nsfw: {const SourceId('bad')},
      );
      expect(s.kind, ContinueWidgetKind.generic);
    });

    test('fix H2: unknown/unproven source never titled (allowlist)', () {
      // Absent from every denylist is not proof: ecosystems
      // without a per-source flag (cs:, unknown ids) stay generic
      // even opted in with an unmarked title.
      for (final source in ['cs:plugin', 'mihon-x', 'kotatsu-y', '???']) {
        final s = build(entry(source: source), optIn: true);
        expect(s.kind, ContinueWidgetKind.generic, reason: source);
        expect(s.coverUrl, isNull, reason: source);
      }
      // Empty allowlist titles nothing at all.
      expect(
        build(entry(), optIn: true, safe: const {}).kind,
        ContinueWidgetKind.generic,
      );
    });

    test('fix H2: conflicting NSFW flag vetoes a safe claim', () {
      final s = build(
        entry(),
        optIn: true,
        safe: {const SourceId('src1')},
        nsfw: {const SourceId('src1')},
      );
      expect(s.kind, ContinueWidgetKind.generic);
    });

    test('adult-marked title never titled (fail-closed)', () {
      for (final title in ['Sex Education', 'Hentai Nights', 'Adult Swim']) {
        expect(
          build(entry(title: title), optIn: true).kind,
          ContinueWidgetKind.generic,
          reason: title,
        );
      }
    });

    test('incognito clears totally', () {
      final s = build(entry(), optIn: true, incognito: true);
      expect(s.kind, ContinueWidgetKind.clear);
      expect(s.title, isEmpty);
    });

    test('identity not loaded clears totally (transition)', () {
      final s = build(entry(), optIn: true, identityLoaded: false);
      expect(s.kind, ContinueWidgetKind.clear);
    });

    test('no entry is honest empty, not clear', () {
      final s = build(null, optIn: true);
      expect(s.kind, ContinueWidgetKind.empty);
      expect(s.sub, 'Nothing to continue yet');
    });

    test('title capped and control-stripped', () {
      final s = build(entry(title: 'A\nB${'x' * 200}'), optIn: true);
      expect(s.title.length, lessThanOrEqualTo(continueWidgetTitleCap));
      expect(s.title.contains('\n'), isFalse);
    });

    test('labels exist in all 12 locales', () {
      expect(AppLocalizations.supportedLocales.length, 12);
      for (final locale in AppLocalizations.supportedLocales) {
        final labels = ContinueWidgetLabels.fromL10n(
          lookupAppLocalizations(locale),
        );
        expect(labels.continueWatching, isNotEmpty, reason: '$locale');
        expect(labels.openToContinue, isNotEmpty, reason: '$locale');
        expect(labels.episodeNumber('3'), contains('3'), reason: '$locale');
        expect(labels.minutesLeft(5), contains('5'), reason: '$locale');
      }
    });
  });
}
