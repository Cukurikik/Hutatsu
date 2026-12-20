// UX8: episode x source availability matrix (pure builder + section
// widget). Pins the honesty rules: unchecked episodes are unknown,
// absence from a resolved list is not "unavailable", subtitle/audio
// metadata is read only from the source's own fields, and a download
// without sidecars proves availability but not subtitle absence.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_episode_source_matrix.dart';
import 'package:hutatsu/features/detail/detail_episode_source_section.dart';
import 'package:hutatsu/features/detail/detail_subtitle_matrix.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

VideoSource _source({
  String url = 'https://cdn1.example.com/v.m3u8',
  String? label = 'Server A',
  String? quality = '1080p',
  AudioKind kind = AudioKind.sub,
  String? audioLang = 'ja',
  List<Subtitle> subtitles = const [],
}) => VideoSource(
  url: WebUrl(url),
  label: label,
  quality: quality,
  kind: kind,
  audioLang: audioLang,
  subtitles: subtitles,
);

Subtitle _sub(String lang, {String? label}) =>
    Subtitle(url: WebUrl('https://subs.example.com/$lang.vtt'), lang: lang, label: label);

DetailEpisodeSourceMatrix _matrix({
  Map<String, List<DetailEpisodeSourceRef>> known = const {},
  String? favourite,
  int maxColumns = 12,
}) => buildDetailEpisodeSourceMatrix(
  episodeKeys: const ['e1', 'e2', 'e3'],
  knownSourcesByKey: known,
  favouriteCode: favourite,
  maxColumns: maxColumns,
);

Widget _app(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('id'),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

Episode _ep(int n) => Episode(
  id: EntityId('ep$n'),
  title: 'Episode $n',
  number: n.toDouble(),
  url: WebUrl('e$n'),
);

void main() {
  group('detailEpisodeSourceRefsOfSources identity', () {
    test('labelled stream keeps one identity across rotating CDN hosts', () {
      final a = detailEpisodeSourceRefsOfSources([
        _source(url: 'https://cdn1.example.com/a.m3u8'),
      ]).single;
      final b = detailEpisodeSourceRefsOfSources([
        _source(url: 'https://cdn9.other.net/b.m3u8'),
      ]).single;
      expect(a.identity, b.identity);
      expect(a.label, 'Server A');
    });

    test('unlabelled streams do not merge on quality alone', () {
      final refs = detailEpisodeSourceRefsOfSources([
        _source(url: 'https://one.example.com/a.m3u8', label: null),
        _source(url: 'https://two.example.com/b.m3u8', label: null),
      ]);
      expect(refs[0].identity, isNot(refs[1].identity));
      expect(refs[0].label, '1080p');
    });

    test('sub and dub cuts of one server are separate columns', () {
      final refs = detailEpisodeSourceRefsOfSources([
        _source(),
        _source(kind: AudioKind.dub, audioLang: 'en'),
      ]);
      expect(refs[0].identity, isNot(refs[1].identity));
    });

    test('no label quality or host leaves label null for UI numbering', () {
      final ref = detailEpisodeSourceRefsOfSources([
        _source(url: 'not a url', label: null, quality: null),
      ]).single;
      expect(ref.label, isNull);
    });
  });

  group('buildDetailEpisodeSourceMatrix', () {
    test('unchecked episode is unknown for every source', () {
      final matrix = _matrix(
        known: {
          'e1': detailEpisodeSourceRefsOfSources([_source()]),
        },
      );
      expect(matrix.knownCount, 1);
      expect(matrix.unknownCount, 2);
      final row = matrix.rowFor('e2')!;
      expect(row.known, isFalse);
      expect(
        row.cells.single.state,
        DetailEpisodeSourceCellState.unknown,
      );
    });

    test('source missing from a checked episode is notInResolve only', () {
      final matrix = _matrix(
        known: {
          'e1': detailEpisodeSourceRefsOfSources([_source()]),
          'e2': detailEpisodeSourceRefsOfSources([
            _source(label: 'Server B'),
          ]),
        },
      );
      expect(matrix.columns.map((c) => c.label), ['Server A', 'Server B']);
      expect(
        matrix.rowFor('e2')!.cells[0].state,
        DetailEpisodeSourceCellState.notInResolve,
      );
      expect(
        matrix.rowFor('e2')!.cells[1].state,
        DetailEpisodeSourceCellState.available,
      );
      expect(matrix.columns[0].availableCount, 1);
    });

    test('subtitle and audio come from the source own fields', () {
      final matrix = _matrix(
        favourite: 'id',
        known: {
          'e1': detailEpisodeSourceRefsOfSources([
            _source(
              subtitles: [_sub('en'), _sub('id')],
            ),
          ]),
        },
      );
      final cell = matrix.rowFor('e1')!.cells.single;
      expect(cell.subtitleLanguages.map((l) => l.code), ['id', 'en']);
      expect(cell.subtitlesKnown, isTrue);
      expect(cell.kind, AudioKind.sub);
      expect(cell.audioLanguages.map((l) => l.code), ['ja']);
      expect(cell.audioKnown, isTrue);
      expect(cell.hasSubtitleLanguage('id'), isTrue);
    });

    test('checked source with no tracks is known-none, audio unknown '
        'when the source sent nothing usable', () {
      final matrix = _matrix(
        known: {
          'e1': detailEpisodeSourceRefsOfSources([
            _source(kind: AudioKind.unknown, audioLang: 'und'),
          ]),
        },
      );
      final cell = matrix.rowFor('e1')!.cells.single;
      expect(cell.subtitleLanguages, isEmpty);
      expect(cell.subtitlesKnown, isTrue);
      expect(cell.audioKnown, isFalse);
      expect(cell.audioLanguages, isEmpty);
    });

    test('audio language name normalises, junk does not invent one', () {
      final matrix = _matrix(
        known: {
          'e1': detailEpisodeSourceRefsOfSources([
            _source(kind: AudioKind.dub, audioLang: 'Japanese'),
          ]),
          'e2': detailEpisodeSourceRefsOfSources([
            _source(kind: AudioKind.unknown, audioLang: 'IndoServer'),
          ]),
        },
      );
      final dubCell = matrix
          .rowFor('e1')!
          .cells
          .firstWhere(
            (c) => c.state == DetailEpisodeSourceCellState.available,
          );
      expect(dubCell.audioLanguages.map((l) => l.code), ['ja']);
      // A server-ish name is not a language claim.
      final junkCell = matrix
          .rowFor('e2')!
          .cells
          .firstWhere(
            (c) => c.state == DetailEpisodeSourceCellState.available,
          );
      expect(junkCell.audioKnown, isFalse);
    });

    test('duplicate identities in one episode merge subtitle tracks', () {
      final matrix = _matrix(
        known: {
          'e1': detailEpisodeSourceRefsOfSources([
            _source(subtitles: [_sub('en')]),
            _source(
              url: 'https://cdn2.example.com/x.m3u8',
              subtitles: [_sub('id')],
            ),
          ]),
        },
      );
      expect(matrix.columns, hasLength(1));
      expect(
        matrix.rowFor('e1')!.cells.single.subtitleLanguages
            .map((l) => l.code)
            .toSet(),
        {'en', 'id'},
      );
    });

    test('download column first; no sidecars = subtitle unknown', () {
      final matrix = _matrix(
        known: {
          'e1': [
            ...detailEpisodeSourceRefsOfSources([_source()]),
            detailEpisodeDownloadSourceRef(
              quality: '720p',
              subtitles: const [],
            ),
          ],
          'e2': [
            detailEpisodeDownloadSourceRef(
              quality: '720p',
              subtitles: const [
                DetailSubtitleTrackRef(lang: 'id'),
              ],
            ),
          ],
        },
      );
      expect(matrix.columns.first.isDownload, isTrue);
      final downloadCell = matrix.rowFor('e1')!.cells.first;
      expect(downloadCell.state, DetailEpisodeSourceCellState.available);
      expect(downloadCell.subtitlesKnown, isFalse);
      expect(downloadCell.subtitleLanguages, isEmpty);
      expect(downloadCell.audioKnown, isFalse);
      expect(
        matrix.rowFor('e2')!.cells.first.subtitleLanguages
            .map((l) => l.code),
        ['id'],
      );
      expect(matrix.columns.first.availableCount, 2);
    });

    test('column cap counts hidden sources instead of dropping them', () {
      final matrix = _matrix(
        maxColumns: 2,
        known: {
          'e1': detailEpisodeSourceRefsOfSources([
            _source(label: 'A'),
            _source(label: 'B'),
            _source(label: 'C'),
          ]),
        },
      );
      expect(matrix.columns, hasLength(2));
      expect(matrix.hiddenColumnCount, 1);
      expect(matrix.sourceCount, 3);
      expect(matrix.rowFor('e1')!.cells, hasLength(2));
    });

    test('empty known list still marks the episode checked', () {
      final matrix = _matrix(known: {'e1': const []});
      expect(matrix.rowFor('e1')!.known, isTrue);
      expect(matrix.columns, isEmpty);
      expect(matrix.knownCount, 1);
    });
  });

  group('DetailEpisodeSourceSection widget', () {
    testWidgets('shows available, not-in-resolve and unknown counts', (
      tester,
    ) async {
      final matrix = _matrix(
        known: {
          'e1': detailEpisodeSourceRefsOfSources([
            _source(subtitles: [_sub('id')]),
          ]),
          'e2': detailEpisodeSourceRefsOfSources([
            _source(label: 'Server B', kind: AudioKind.dub, audioLang: 'en'),
          ]),
        },
      );
      await tester.pumpWidget(
        _app(
          DetailEpisodeSourceSection(
            matrix: matrix,
            episodes: [_ep(1), _ep(2), _ep(3)],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ketersediaan episode × sumber'), findsOneWidget);
      expect(find.textContaining('Server A'), findsWidgets);
      expect(find.textContaining('Server B'), findsWidgets);
      expect(find.text('Tersedia'), findsWidgets);
      expect(find.text('Tidak ada di hasil resolve'), findsWidgets);
      expect(
        find.byKey(
          const ValueKey('detail-episode-source-unknown-episodes'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('1 episode belum dicek'), findsOneWidget);
      // Unchecked episode 3 is never rendered as a row.
      expect(find.text('Episode 3'), findsNothing);
    });

    testWidgets('nothing checked yet shows the honest note only', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          DetailEpisodeSourceSection(
            matrix: _matrix(),
            episodes: [_ep(1), _ep(2), _ep(3)],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ketersediaan episode × sumber'), findsOneWidget);
      expect(find.text('Tersedia'), findsNothing);
      expect(find.textContaining('3 episode belum dicek'), findsOneWidget);
    });

    testWidgets('TV caps columns and counts the rest', (tester) async {
      final matrix = _matrix(
        known: {
          'e1': detailEpisodeSourceRefsOfSources([
            for (var i = 0; i < 8; i++) _source(label: 'S$i'),
          ]),
        },
      );
      await tester.pumpWidget(
        _app(
          DetailEpisodeSourceSection(
            matrix: matrix,
            episodes: [_ep(1), _ep(2), _ep(3)],
            isTv: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('detail-episode-source-more-sources')),
        findsOneWidget,
      );
      expect(find.textContaining('2 sumber lain'), findsOneWidget);
    });

    testWidgets('phone episode cell tap opens that episode; TV has none', (
      tester,
    ) async {
      final matrix = _matrix(
        known: {
          'e2': detailEpisodeSourceRefsOfSources([_source()]),
        },
      );
      int? tapped;
      await tester.pumpWidget(
        _app(
          DetailEpisodeSourceSection(
            matrix: matrix,
            episodes: [_ep(1), _ep(2), _ep(3)],
            onEpisodeTap: (i) => tapped = i,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('detail-episode-source-episode-1')),
      );
      expect(tapped, 1);
      // Unchecked episodes have no tappable row.
      expect(
        find.byKey(const ValueKey('detail-episode-source-episode-0')),
        findsNothing,
      );
      await tester.pumpWidget(
        _app(
          DetailEpisodeSourceSection(
            matrix: matrix,
            episodes: [_ep(1), _ep(2), _ep(3)],
            isTv: true,
            onEpisodeTap: (i) => tapped = i,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('detail-episode-source-episode-1')),
        findsNothing,
      );
    });
  });
}
