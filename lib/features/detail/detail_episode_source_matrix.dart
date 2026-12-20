// Detail episode x source availability matrix: for every episode, which
// resolved stream sources are KNOWN to carry it, and what subtitle /
// audio metadata each of those sources actually sent.
//
// The honest constraint, shared with detail_subtitle_matrix.dart: an
// [Episode] carries no source, subtitle or audio metadata at all. A
// [VideoSource] only exists after a resolve, and Detail already
// resolves the resume episode and the one after it through predictive
// prefetch; finished downloads already prove offline availability.
// This module turns exactly that already-known data into a matrix. It
// never starts a fetch or a probe, and it never invents availability:
//
//  * an episode nobody has resolved or downloaded yet is `unknown` for
//    every source -- never "unavailable";
//  * a source missing from one episode's resolved list is only
//    `notInResolve` ("not in the resolved list"): a resolve can be
//    filtered or truncated, so absence is not proof the source lacks
//    the episode;
//  * subtitle languages are read only from a track's own lang/label
//    fields (the subtitle matrix normaliser), audio only from the
//    source's own kind/audioLang fields -- never guessed from a source
//    name, a provider name or a stream host;
//  * a finished download with no saved sidecars proves the episode is
//    available offline, but proves nothing about subtitles, so its
//    subtitle state stays unknown rather than "none".

import '../../core/models/video_source.dart';
import 'detail_subtitle_matrix.dart';

/// One resolved stream source (or the finished download) as the matrix
/// needs it. [identity] is the stable column key across episodes; it
/// is never rendered. [label] is the display name the source itself
/// sent (stream label, else quality, else stream host -- the same
/// fallback the download sheet uses), or null when it sent none, in
/// which case the UI numbers the column instead of inventing a name.
class DetailEpisodeSourceRef {
  const DetailEpisodeSourceRef({
    required this.identity,
    this.label,
    this.quality,
    this.kind = AudioKind.unknown,
    this.audioLang,
    this.subtitles = const [],
    this.subtitlesKnown = true,
    this.isDownload = false,
  });

  final String identity;
  final String? label;
  final String? quality;
  final AudioKind kind;
  final String? audioLang;
  final List<DetailSubtitleTrackRef> subtitles;

  /// False only for a finished download whose sidecars were not saved:
  /// availability is proven, subtitle languages are not.
  final bool subtitlesKnown;
  final bool isDownload;

  @override
  bool operator ==(Object other) =>
      other is DetailEpisodeSourceRef &&
      other.identity == identity &&
      other.label == label &&
      other.quality == quality &&
      other.kind == kind &&
      other.audioLang == audioLang &&
      other.subtitlesKnown == subtitlesKnown &&
      other.isDownload == isDownload;

  @override
  int get hashCode => Object.hash(
    identity,
    label,
    quality,
    kind,
    audioLang,
    subtitlesKnown,
    isDownload,
  );
}

String _norm(String? value) => (value ?? '').trim().toLowerCase();

String _hostOf(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return host.startsWith('www.') ? host.substring(4) : host;
}

/// Source refs for every stream in [sources], in resolve order.
///
/// Identity: a labelled stream is the same column across episodes by
/// label + quality + audio kind/lang, ignoring the host (CDN hosts
/// rotate between episodes and would split one server into many
/// columns). An unlabelled stream falls back to quality + host, then
/// host alone, so two different unlabelled servers never merge just
/// because they share a quality.
List<DetailEpisodeSourceRef> detailEpisodeSourceRefsOfSources(
  Iterable<VideoSource> sources,
) {
  final refs = <DetailEpisodeSourceRef>[];
  for (final source in sources) {
    final label = source.label?.trim();
    final quality = source.quality?.trim();
    final host = _hostOf(source.url);
    final identity = [
      if (label != null && label.isNotEmpty)
        'label:${_norm(label)}'
      else ...[
        'host:${_norm(host)}',
        'quality:${_norm(quality)}',
      ],
      if (label != null && label.isNotEmpty) 'quality:${_norm(quality)}',
      'kind:${source.kind.name}',
      'audio:${_norm(source.audioLang)}',
    ].join('|');
    refs.add(
      DetailEpisodeSourceRef(
        identity: identity,
        label: (label != null && label.isNotEmpty)
            ? label
            : (quality != null && quality.isNotEmpty)
            ? quality
            : (host.isNotEmpty ? host : null),
        quality: (quality != null && quality.isNotEmpty) ? quality : null,
        kind: source.kind,
        audioLang: source.audioLang,
        subtitles: detailSubtitleTracksOfSources([source]),
      ),
    );
  }
  return refs;
}

/// The synthetic column for a finished download. [quality] is the
/// requested quality label the record kept; the audio kind/lang of the
/// downloaded file were never recorded, so they stay unknown -- the
/// sub/dub category is the cut that was asked for, not proof of the
/// file's audio.
DetailEpisodeSourceRef detailEpisodeDownloadSourceRef({
  required String? quality,
  required List<DetailSubtitleTrackRef> subtitles,
}) => DetailEpisodeSourceRef(
  identity: 'download',
  quality: (quality != null && quality.trim().isNotEmpty)
      ? quality.trim()
      : null,
  subtitles: subtitles,
  subtitlesKnown: subtitles.isNotEmpty,
  isDownload: true,
);

enum DetailEpisodeSourceCellState {
  /// Episode not resolved/downloaded yet: nothing is known.
  unknown,

  /// The source was in this episode's resolved list (or the download
  /// finished): availability is proven for this visit's data.
  available,

  /// Episode was checked and this source was not in its resolved
  /// list. Not proof the source lacks the episode.
  notInResolve,
}

/// One episode x source cell.
class DetailEpisodeSourceCell {
  const DetailEpisodeSourceCell({
    required this.state,
    this.subtitleLanguages = const [],
    this.subtitlesKnown = true,
    this.kind = AudioKind.unknown,
    this.audioLanguages = const [],
    this.quality,
  });

  final DetailEpisodeSourceCellState state;

  /// Normalised subtitle languages this source sent for this episode,
  /// favourite first. Empty with [subtitlesKnown] true means the
  /// checked source carried no subtitle track; empty with it false
  /// means subtitle languages are unknown (download without sidecars).
  final List<DetailSubtitleLanguage> subtitleLanguages;
  final bool subtitlesKnown;

  /// Audio kind/lang the source itself sent. [AudioKind.unknown] with
  /// no [audioLanguages] means the audio is unknown, never guessed.
  final AudioKind kind;
  final List<DetailSubtitleLanguage> audioLanguages;
  final String? quality;

  bool get audioKnown =>
      kind != AudioKind.unknown || audioLanguages.isNotEmpty;

  bool hasSubtitleLanguage(String? code) =>
      code != null && subtitleLanguages.any((l) => l.code == code);
}

/// One source column, in first-seen order (download first).
class DetailEpisodeSourceColumn {
  const DetailEpisodeSourceColumn({
    required this.identity,
    required this.label,
    this.quality,
    required this.isDownload,
    required this.availableCount,
    required this.subtitleLanguages,
  });

  final String identity;

  /// Display label, or null when the source sent none (UI numbers it;
  /// the download column's label is localised by the UI).
  final String? label;

  /// Quality the source sent, when it differs from [label] the UI
  /// appends it so two quality variants of one server do not render
  /// as identical column headers.
  final String? quality;
  final bool isDownload;

  /// Episodes this source is known to carry, of the checked ones.
  final int availableCount;

  /// Union of subtitle languages seen on this source, favourite first.
  final List<DetailSubtitleLanguage> subtitleLanguages;
}

/// One episode row; [cells] aligns with the matrix columns.
class DetailEpisodeSourceRow {
  const DetailEpisodeSourceRow({
    required this.episodeKey,
    required this.known,
    required this.cells,
  });

  final String episodeKey;

  /// True when the episode was resolved or downloaded, even if no
  /// shown column carries it.
  final bool known;
  final List<DetailEpisodeSourceCell> cells;
}

class DetailEpisodeSourceMatrix {
  const DetailEpisodeSourceMatrix({
    required this.columns,
    required this.rows,
    required this.hiddenColumnCount,
    required this.favouriteCode,
  });

  final List<DetailEpisodeSourceColumn> columns;
  final List<DetailEpisodeSourceRow> rows;

  /// Known sources past the column cap, counted but not rendered.
  final int hiddenColumnCount;
  final String? favouriteCode;

  int get totalCount => rows.length;
  int get knownCount => rows.where((r) => r.known).length;
  int get unknownCount => totalCount - knownCount;
  int get sourceCount => columns.length + hiddenColumnCount;

  DetailEpisodeSourceRow? rowFor(String episodeKey) {
    for (final row in rows) {
      if (row.episodeKey == episodeKey) return row;
    }
    return null;
  }
}

List<DetailSubtitleLanguage> _languagesOf(
  Iterable<DetailSubtitleTrackRef> tracks,
  String? favourite,
) {
  final byCode = <String, DetailSubtitleLanguage>{};
  for (final track in tracks) {
    for (final language in normaliseDetailSubtitleLanguages(
      track.lang,
      label: track.label,
      providerName: track.providerName,
    )) {
      byCode[language.code] = language;
    }
  }
  return sortDetailSubtitleLanguages(
    byCode.values,
    favouriteCode: favourite,
  );
}

/// Builds the matrix for [episodeKeys] (episode URLs, list order) from
/// [knownSourcesByKey]: presence of a key means that episode was
/// checked (resolved or downloaded), even when its source list is
/// empty. Duplicate identities inside one episode merge (subtitle
/// tracks union). At most [maxColumns] columns are kept, download
/// first then first-seen; the rest are counted in
/// [DetailEpisodeSourceMatrix.hiddenColumnCount].
DetailEpisodeSourceMatrix buildDetailEpisodeSourceMatrix({
  required List<String> episodeKeys,
  required Map<String, List<DetailEpisodeSourceRef>> knownSourcesByKey,
  String? favouriteCode,
  int maxColumns = 12,
}) {
  final favourite = detailSubtitleLanguageForCode(favouriteCode)?.code;

  // Merge duplicate identities per episode, preserving first-seen
  // column order across the episode list.
  final mergedByKey = <String, Map<String, DetailEpisodeSourceRef>>{};
  final columnOrder = <String>[];
  final columnSeed = <String, DetailEpisodeSourceRef>{};
  for (final key in episodeKeys) {
    final refs = knownSourcesByKey[key];
    if (refs == null) continue;
    final merged = <String, DetailEpisodeSourceRef>{};
    for (final ref in refs) {
      final previous = merged[ref.identity];
      merged[ref.identity] = previous == null
          ? ref
          : DetailEpisodeSourceRef(
              identity: ref.identity,
              label: previous.label ?? ref.label,
              quality: previous.quality ?? ref.quality,
              kind: previous.kind,
              audioLang: previous.audioLang ?? ref.audioLang,
              subtitles: [...previous.subtitles, ...ref.subtitles],
              subtitlesKnown:
                  previous.subtitlesKnown || ref.subtitlesKnown,
              isDownload: previous.isDownload || ref.isDownload,
            );
      if (!columnSeed.containsKey(ref.identity)) {
        columnSeed[ref.identity] = ref;
        columnOrder.add(ref.identity);
      }
    }
    mergedByKey[key] = merged;
  }

  // Download first: offline availability is the one column that does
  // not depend on a resolve.
  // Partition, not sort: List.sort is not stable and first-seen order
  // of the stream columns must survive.
  final ordered = [
    for (final identity in columnOrder)
      if (columnSeed[identity]!.isDownload) identity,
    for (final identity in columnOrder)
      if (!columnSeed[identity]!.isDownload) identity,
  ];
  columnOrder
    ..clear()
    ..addAll(ordered);
  final shown = columnOrder.take(maxColumns < 0 ? 0 : maxColumns).toList();

  final rows = <DetailEpisodeSourceRow>[];
  final availableCounts = <String, int>{};
  final columnTracks = <String, List<DetailSubtitleTrackRef>>{};
  for (final key in episodeKeys) {
    final merged = mergedByKey[key];
    if (merged == null) {
      rows.add(
        DetailEpisodeSourceRow(
          episodeKey: key,
          known: false,
          cells: [
            for (final _ in shown)
              const DetailEpisodeSourceCell(
                state: DetailEpisodeSourceCellState.unknown,
              ),
          ],
        ),
      );
      continue;
    }
    final cells = <DetailEpisodeSourceCell>[];
    for (final identity in shown) {
      final ref = merged[identity];
      if (ref == null) {
        cells.add(
          const DetailEpisodeSourceCell(
            state: DetailEpisodeSourceCellState.notInResolve,
          ),
        );
        continue;
      }
      availableCounts[identity] = (availableCounts[identity] ?? 0) + 1;
      columnTracks.putIfAbsent(identity, () => []).addAll(ref.subtitles);
      cells.add(
        DetailEpisodeSourceCell(
          state: DetailEpisodeSourceCellState.available,
          subtitleLanguages: _languagesOf(ref.subtitles, favourite),
          subtitlesKnown: ref.subtitlesKnown,
          kind: ref.kind,
          audioLanguages: _languagesOf(
            ref.audioLang == null || ref.audioLang!.trim().isEmpty
                ? const []
                : [DetailSubtitleTrackRef(lang: ref.audioLang!)],
            favourite,
          ).where((l) => !l.isUnknown).toList(),
          quality: ref.quality,
        ),
      );
    }
    rows.add(
      DetailEpisodeSourceRow(episodeKey: key, known: true, cells: cells),
    );
  }

  return DetailEpisodeSourceMatrix(
    columns: [
      for (final identity in shown)
        DetailEpisodeSourceColumn(
          identity: identity,
          label: columnSeed[identity]!.label,
          quality: columnSeed[identity]!.quality,
          isDownload: columnSeed[identity]!.isDownload,
          availableCount: availableCounts[identity] ?? 0,
          subtitleLanguages: _languagesOf(
            columnTracks[identity] ?? const [],
            favourite,
          ),
        ),
    ],
    rows: rows,
    hiddenColumnCount: columnOrder.length - shown.length,
    favouriteCode: favourite,
  );
}
