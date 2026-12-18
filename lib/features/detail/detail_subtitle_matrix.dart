// Detail subtitle-language matrix: which episodes are KNOWN to carry which
// subtitle languages, before Play is tapped.
//
// The honest constraint that shapes everything here: an [Episode] carries
// no subtitle metadata at all. Subtitle tracks only exist on a resolved
// [VideoSource] (after a source resolve) or as offline sidecar files on a
// finished download. Detail already resolves the resume episode and the
// one after it through predictive prefetch, and downloads already record
// their sidecar languages — this module turns exactly that already-known
// data into a per-episode matrix. It never starts a fetch or a probe, and
// an episode nobody has resolved yet is "unknown", never "no subtitles".
// A language is only ever read from a track's own lang/label fields —
// never guessed from a source name, a provider name or a stream host.

import '../../core/models/video_source.dart';
import '../../core/playback/subtitle_language.dart';
import 'detail_hero_meta.dart';
import 'detail_prefetch.dart';

/// One subtitle track as the matrix needs it: the raw language fields a
/// source actually sent. [label] is the track's own label, never the
/// provider/source name (callers drop a label that merely repeats it).
class DetailSubtitleTrackRef {
  const DetailSubtitleTrackRef({required this.lang, this.label});

  final String lang;
  final String? label;

  @override
  bool operator ==(Object other) =>
      other is DetailSubtitleTrackRef &&
      other.lang == lang &&
      other.label == label;

  @override
  int get hashCode => Object.hash(lang, label);
}

/// Track refs for every subtitle on [sources], in source order. The
/// provider name is deliberately not carried: it must never be read as a
/// language, and a label that only repeats it is dropped for the same
/// reason.
List<DetailSubtitleTrackRef> detailSubtitleTracksOfSources(
  Iterable<VideoSource> sources,
) => [
  for (final source in sources)
    for (final track in source.subtitles)
      DetailSubtitleTrackRef(
        lang: track.lang,
        label:
            track.label != null &&
                track.providerName != null &&
                track.label!.trim().toLowerCase() ==
                    track.providerName!.trim().toLowerCase()
            ? null
            : track.label,
      ),
];

/// A normalised subtitle language. [code] is the canonical short code
/// (`id`, `en`, `ja`, `ms`, …), the raw base code for a plausible code
/// nobody has a name for (`yue` folds to `zh`; `prs` stays `prs`), or
/// [unknownCode] when the source said nothing usable. [name] is the
/// English name when one is known, else null — the UI shows the code.
class DetailSubtitleLanguage {
  const DetailSubtitleLanguage({required this.code, this.name});

  static const String unknownCode = 'unknown';

  final String code;
  final String? name;

  bool get isUnknown => code == unknownCode;

  /// `ID · Indonesian`, or just `PRS` / the localised unknown label is
  /// the caller's job (this module stays l10n-free).
  String get displayLabel =>
      name == null ? code.toUpperCase() : '${code.toUpperCase()} · $name';

  @override
  bool operator ==(Object other) =>
      other is DetailSubtitleLanguage && other.code == code;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => 'DetailSubtitleLanguage($code)';
}

const DetailSubtitleLanguage _unknownLanguage = DetailSubtitleLanguage(
  code: DetailSubtitleLanguage.unknownCode,
);

/// Spellings that carry no language at all. `sub`/`cc`/`sdh` describe the
/// track kind, `und`/`zxx`/`mul` are ISO for undetermined/no linguistic
/// content/multiple, and the rest are placeholders sources emit.
const Set<String> _junkTokens = {
  '',
  'unknown',
  'und',
  'unk',
  'n/a',
  'na',
  'none',
  'null',
  '-',
  '--',
  'sub',
  'subs',
  'subtitle',
  'subtitles',
  'default',
  'cc',
  'sdh',
  'forced',
  'full',
  'dub',
  'raw',
  'all',
  'multi',
  'multiple',
  'mul',
  'zxx',
  'mis',
  'other',
};

/// Languages [kSubtitleLanguages] does not cover, plus the extra
/// spellings sources really emit for covered ones (`ina`/`in` for
/// Indonesian is the big one — neither matches the canonical table).
/// Key: canonical code. Value: (English name, every alias spelling).
const Map<String, (String, List<String>)> _extraLanguages = {
  'id': ('Indonesian', ['ina', 'in']),
  'ms': ('Malay', ['ms', 'may', 'msa', 'malay', 'bahasa melayu', 'melayu']),
  'fil': ('Filipino', ['fil', 'tl', 'tgl', 'tagalog', 'filipino']),
  'he': ('Hebrew', ['he', 'heb', 'iw', 'hebrew']),
  'uk': ('Ukrainian', ['uk', 'ukr', 'ukrainian']),
  'cs': ('Czech', ['cs', 'ces', 'cze', 'czech']),
  'da': ('Danish', ['da', 'dan', 'danish']),
  'fi': ('Finnish', ['fi', 'fin', 'finnish']),
  'no': ('Norwegian', ['no', 'nor', 'nob', 'nno', 'nb', 'nn', 'norwegian']),
  'sv': ('Swedish', ['sv', 'swe', 'swedish']),
  'hu': ('Hungarian', ['hu', 'hun', 'hungarian']),
  'ro': ('Romanian', ['ro', 'ron', 'rum', 'romanian']),
  'bg': ('Bulgarian', ['bg', 'bul', 'bulgarian']),
  'hr': ('Croatian', ['hr', 'hrv', 'croatian']),
  'sr': ('Serbian', ['sr', 'srp', 'serbian']),
  'sk': ('Slovak', ['sk', 'slk', 'slo', 'slovak']),
  'sl': ('Slovenian', ['sl', 'slv', 'slovenian']),
  'lt': ('Lithuanian', ['lt', 'lit', 'lithuanian']),
  'lv': ('Latvian', ['lv', 'lav', 'latvian']),
  'et': ('Estonian', ['et', 'est', 'estonian']),
  'ca': ('Catalan', ['ca', 'cat', 'catalan']),
  'eu': ('Basque', ['eu', 'eus', 'baq', 'basque']),
  'gl': ('Galician', ['gl', 'glg', 'galician']),
  'my': ('Burmese', ['my', 'mya', 'bur', 'burmese']),
  'km': ('Khmer', ['km', 'khm', 'khmer']),
  'lo': ('Lao', ['lo', 'lao']),
  'ne': ('Nepali', ['ne', 'nep', 'nepali']),
  'si': ('Sinhala', ['si', 'sin', 'sinhala']),
  'mr': ('Marathi', ['mr', 'mar', 'marathi']),
  'kn': ('Kannada', ['kn', 'kan', 'kannada']),
  'gu': ('Gujarati', ['gu', 'guj', 'gujarati']),
  'pa': ('Punjabi', ['pa', 'pan', 'punjabi']),
  'am': ('Amharic', ['am', 'amh', 'amharic']),
  'sw': ('Swahili', ['sw', 'swa', 'swahili']),
  // Cantonese/Mandarin codes fold into Chinese, matching how
  // kSubtitleLanguages already aliases both names to `zh` — duplicates
  // from different sources must merge, not split into two chips.
  'zh': ('Chinese', ['yue', 'cmn']),
};

final Map<String, DetailSubtitleLanguage> _extraByAlias = {
  for (final entry in _extraLanguages.entries)
    for (final alias in entry.value.$2)
      alias: DetailSubtitleLanguage(code: entry.key, name: entry.value.$1),
};

final RegExp _codeLike = RegExp(r'^([a-z]{2,3})(?:[-_][a-z0-9]{2,8})*$');
final RegExp _hostLike = RegExp(
  r'(://|\b[a-z0-9-]+\.(com|net|org|io|tv|me|cc|xyz|site|online)\b)',
);

/// The language for a canonical [code] (`id`, `ms`, …), or null when
/// [code] is not a usable favourite/storage value. Unknown and junk
/// codes are null: a favourite must name a real language.
DetailSubtitleLanguage? detailSubtitleLanguageForCode(String? code) {
  final clean = code?.trim().toLowerCase() ?? '';
  if (clean.isEmpty || _junkTokens.contains(clean)) return null;
  final extra = _extraByAlias[clean];
  if (extra != null && extra.code == clean) return extra;
  for (final lang in kSubtitleLanguages) {
    if (lang.iso1 == clean) {
      return DetailSubtitleLanguage(code: lang.iso1, name: lang.name);
    }
  }
  if (extra != null) return extra;
  // A plausible bare code nobody has a name for is still a real,
  // storable choice (the matrix can show it as its code).
  if (RegExp(r'^[a-z]{2,3}$').hasMatch(clean)) {
    return DetailSubtitleLanguage(code: clean);
  }
  return null;
}

DetailSubtitleLanguage? _normaliseOne(String? raw) {
  final clean = raw?.trim().toLowerCase() ?? '';
  if (_junkTokens.contains(clean)) return null;
  // Exact extra alias first: `ina`/`in`/`yue` must win over the
  // canonical table's token matching, which cannot see them.
  final extra = _extraByAlias[clean];
  if (extra != null) return extra;
  // Canonical table: codes, English/native names and regional aliases,
  // whole-string, decorated ("English (SDH)") or token ("pt-BR").
  final canonical = languageOfSource(clean);
  if (canonical != null) {
    return DetailSubtitleLanguage(code: canonical.iso1, name: canonical.name);
  }
  // Region/script suffixes on an extra-table code: `ms-my`, `fil-ph`.
  final codeMatch = _codeLike.firstMatch(clean);
  if (codeMatch != null) {
    final base = codeMatch.group(1)!;
    if (_junkTokens.contains(base)) return null;
    final byBase = _extraByAlias[base];
    if (byBase != null) return byBase;
    return DetailSubtitleLanguage(code: base);
  }
  return null;
}

/// Normalises one track's raw fields to a language. [lang] wins; [label]
/// is only consulted when [lang] says nothing usable, and a label that
/// looks like a host/URL is never read as a language. Anything else is
/// honestly [DetailSubtitleLanguage.unknownCode] — never a guess from
/// the source or host that served the track.
DetailSubtitleLanguage normaliseDetailSubtitleLanguage(
  String? lang, {
  String? label,
}) {
  final fromLang = _normaliseOne(lang);
  if (fromLang != null) return fromLang;
  final cleanLabel = label?.trim() ?? '';
  if (cleanLabel.isNotEmpty && !_hostLike.hasMatch(cleanLabel.toLowerCase())) {
    // A display label may carry "English · Provider"; only the track's
    // own part before the separator may name a language.
    final ownPart = cleanLabel.split('·').first;
    final fromLabel = _normaliseOne(ownPart);
    if (fromLabel != null) return fromLabel;
  }
  return _unknownLanguage;
}

/// Stable language order everywhere in the matrix: the favourite first,
/// then alphabetical by name (code when unnamed), unknown last.
int compareDetailSubtitleLanguages(
  DetailSubtitleLanguage a,
  DetailSubtitleLanguage b, {
  String? favouriteCode,
}) {
  if (a.code == b.code) return 0;
  if (a.code == favouriteCode) return -1;
  if (b.code == favouriteCode) return 1;
  if (a.isUnknown) return 1;
  if (b.isUnknown) return -1;
  final byName = (a.name ?? a.code).toLowerCase().compareTo(
    (b.name ?? b.code).toLowerCase(),
  );
  return byName != 0 ? byName : a.code.compareTo(b.code);
}

List<DetailSubtitleLanguage> sortDetailSubtitleLanguages(
  Iterable<DetailSubtitleLanguage> languages, {
  String? favouriteCode,
}) {
  final out = languages.toList();
  out.sort(
    (a, b) => compareDetailSubtitleLanguages(
      a,
      b,
      favouriteCode: favouriteCode,
    ),
  );
  return out;
}

/// One episode's row in the matrix. [known] false means nobody has
/// resolved/downloaded this episode yet, so its languages are unknown —
/// distinct from known with an empty [languages] list, which means a
/// checked source carried no subtitle track at all.
class DetailSubtitleEpisodeRow {
  const DetailSubtitleEpisodeRow({
    required this.episodeKey,
    required this.known,
    required this.languages,
  });

  /// The episode URL — the same key prefetch/download data is keyed by.
  final String episodeKey;
  final bool known;
  final List<DetailSubtitleLanguage> languages;

  bool get knownNone => known && languages.isEmpty;

  bool hasLanguage(String? code) =>
      code != null && languages.any((l) => l.code == code);
}

/// The whole matrix for one Detail visit's episode list, plus the
/// summary counts the section header shows.
class DetailSubtitleMatrix {
  const DetailSubtitleMatrix({
    required this.rows,
    required this.summary,
    required this.favouriteCode,
  });

  final List<DetailSubtitleEpisodeRow> rows;

  /// Per-language known-episode counts, favourite first then
  /// alphabetical (unknown-language tracks included, last).
  final List<({DetailSubtitleLanguage language, int episodeCount})> summary;

  final String? favouriteCode;

  int get totalCount => rows.length;
  int get knownCount => rows.where((r) => r.known).length;
  int get unknownCount => totalCount - knownCount;
  int get favouriteCount =>
      rows.where((r) => r.hasLanguage(favouriteCode)).length;

  DetailSubtitleEpisodeRow? rowFor(String episodeKey) {
    for (final row in rows) {
      if (row.episodeKey == episodeKey) return row;
    }
    return null;
  }
}

/// Builds the matrix for [episodeKeys] (episode URLs, list order) from
/// [knownTracksByKey]: presence of a key means that episode was checked
/// (resolved or downloaded), even when its track list is empty.
/// Duplicate languages from several mirrors/tracks merge into one.
DetailSubtitleMatrix buildDetailSubtitleMatrix({
  required List<String> episodeKeys,
  required Map<String, List<DetailSubtitleTrackRef>> knownTracksByKey,
  String? favouriteCode,
}) {
  final favourite = detailSubtitleLanguageForCode(favouriteCode)?.code;
  final rows = <DetailSubtitleEpisodeRow>[];
  final counts = <String, ({DetailSubtitleLanguage language, int count})>{};
  for (final key in episodeKeys) {
    final tracks = knownTracksByKey[key];
    if (tracks == null) {
      rows.add(
        DetailSubtitleEpisodeRow(
          episodeKey: key,
          known: false,
          languages: const [],
        ),
      );
      continue;
    }
    final byCode = <String, DetailSubtitleLanguage>{};
    for (final track in tracks) {
      final language = normaliseDetailSubtitleLanguage(
        track.lang,
        label: track.label,
      );
      byCode[language.code] = language;
    }
    final languages = sortDetailSubtitleLanguages(
      byCode.values,
      favouriteCode: favourite,
    );
    rows.add(
      DetailSubtitleEpisodeRow(
        episodeKey: key,
        known: true,
        languages: languages,
      ),
    );
    for (final language in languages) {
      final previous = counts[language.code];
      counts[language.code] = (
        language: language,
        count: (previous?.count ?? 0) + 1,
      );
    }
  }
  final summaryLanguages = sortDetailSubtitleLanguages(
    counts.values.map((e) => e.language),
    favouriteCode: favourite,
  );
  return DetailSubtitleMatrix(
    rows: rows,
    summary: [
      for (final language in summaryLanguages)
        (
          language: language,
          episodeCount: counts[language.code]?.count ?? 0,
        ),
    ],
    favouriteCode: favourite,
  );
}

/// Whether [row] survives the favourite filter. With [onlyFavourite]
/// off (or no favourite chosen) everything stays; on, only episodes
/// KNOWN to carry the favourite stay — unknown episodes are hidden by
/// the filter, which the section copy says out loud.
bool detailSubtitleRowKeeps(
  DetailSubtitleEpisodeRow? row, {
  required String? favouriteCode,
  required bool onlyFavourite,
}) {
  if (!onlyFavourite || favouriteCode == null) return true;
  return row?.hasLanguage(favouriteCode) ?? false;
}

/// Languages offered in the favourite picker: everything the matrix
/// knows (except unknown), the three defaults a viewer most often
/// wants before anything is checked, and the current favourite —
/// favourite first, then alphabetical.
List<DetailSubtitleLanguage> detailSubtitleFavouriteCandidates(
  DetailSubtitleMatrix matrix,
) {
  final byCode = <String, DetailSubtitleLanguage>{
    for (final entry in matrix.summary)
      if (!entry.language.isUnknown) entry.language.code: entry.language,
  };
  for (final code in const ['id', 'en', 'ja']) {
    final language = detailSubtitleLanguageForCode(code);
    if (language != null) byCode.putIfAbsent(code, () => language);
  }
  final favourite = detailSubtitleLanguageForCode(matrix.favouriteCode);
  if (favourite != null) {
    byCode.putIfAbsent(favourite.code, () => favourite);
  }
  return sortDetailSubtitleLanguages(
    byCode.values,
    favouriteCode: matrix.favouriteCode,
  );
}

/// Why the matrix (and its filter) must not show or query anything.
/// [none] is the only go.
enum DetailSubtitleGateBlock {
  none,
  incognito,
  kids,
  adultNsfwOff,
  profileNotLoaded,
  reading,
}

/// The fail-closed gate, mirroring the hero/prefetch pattern:
/// incognito hides the matrix and its filter entirely; a profile whose
/// identity has not loaded is treated as Kids; Kids needs the same
/// proven-safe classification the page needs (unknown blocks); an adult
/// title additionally needs its ecosystem's NSFW switch; reading titles
/// have no subtitle tracks to matrix. Callers must not read download
/// records or stored favourites while this blocks.
DetailSubtitleGateBlock detailSubtitleGateBlock({
  required bool incognito,
  required bool profileLoaded,
  required bool isKids,
  required bool itemIsAdult,
  required bool detailIsAdult,
  Iterable<String> genres = const [],
  String? ageRating,
  required bool nsfwAllowed,
  required bool isReading,
}) {
  if (isReading) return DetailSubtitleGateBlock.reading;
  if (incognito) return DetailSubtitleGateBlock.incognito;
  if (!profileLoaded) return DetailSubtitleGateBlock.profileNotLoaded;
  if (detailKidsClassification(
        isKids: isKids,
        itemIsAdult: itemIsAdult,
        detailIsAdult: detailIsAdult,
        genres: genres,
        ageRating: ageRating,
      ) !=
      DetailKidsClassification.allowed) {
    return DetailSubtitleGateBlock.kids;
  }
  if (!nsfwAllowed &&
      detailPrefetchAdultEvidence(
        itemIsAdult: itemIsAdult,
        detailIsAdult: detailIsAdult,
        genres: genres,
        ageRating: ageRating,
      )) {
    return DetailSubtitleGateBlock.adultNsfwOff;
  }
  return DetailSubtitleGateBlock.none;
}
