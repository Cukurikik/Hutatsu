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
  const DetailSubtitleTrackRef({
    required this.lang,
    this.label,
    this.providerName,
  });

  final String lang;
  final String? label;

  /// The provider that served the track, carried ONLY so a lang/label
  /// that merely echoes it can be rejected — never read as a language
  /// itself (a provider called IndoServer does not make a track
  /// Indonesian).
  final String? providerName;

  @override
  bool operator ==(Object other) =>
      other is DetailSubtitleTrackRef &&
      other.lang == lang &&
      other.label == label &&
      other.providerName == providerName;

  @override
  int get hashCode => Object.hash(lang, label, providerName);
}

/// Track refs for every subtitle on [sources], in source order. The
/// provider name rides along only as a veto (see
/// [DetailSubtitleTrackRef.providerName]): it must never be read as a
/// language, and a label that only repeats it is dropped outright.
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
        providerName: track.providerName,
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
  // Format / quality / delivery words sources stuff into lang/label.
  // None of these names a language, and a favourite must never be one.
  'hd',
  'sd',
  'fhd',
  'uhd',
  'qhd',
  '4k',
  '8k',
  '360p',
  '480p',
  '720p',
  '1080p',
  '1440p',
  '2160p',
  'srt',
  'ass',
  'vtt',
  'ttml',
  'dfxp',
  'vid',
  'video',
  'audio',
  'stream',
  'server',
  'embed',
  'player',
  'watch',
  'online',
  'free',
  'premium',
  'vip',
  'quality',
  'source',
  'mirror',
  'backup',
  'auto',
  'original',
  'hardsub',
  'softsub',
  'fansub',
  'subbed',
  'dubbed',
  'webrip',
  'bluray',
  'hdrip',
  'x264',
  'x265',
  'h264',
  'h265',
  'hevc',
  'aac',
  'mp3',
  'mp4',
  'mkv',
  'avi',
  'mov',
  'wmv',
  'flv',
  'm3u8',
  'hls',
  'dash',
  'main',
  'alt',
  'pro',
  'plus',
  'max',
  'ultra',
  'xx',
  // Host/provider words (see _hostWords): standalone they name where
  // a track was served from, never a language or a favourite.
  'cdn',
  'www',
  'host',
  'hosting',
  'node',
  'edge',
  'play',
  'example',
  'animeindo',
  'anime',
  'provider',
  'domain',
  'site',
  'website',
  'web',
  'link',
  'url',
  'cloud',
  'api',
  'download',
  'streaming',
  'portal',
  'proxy',
  'relay',
  'primary',
  'secondary',
  'tv',
  'app',
  // Distant/standalone host words (see _hostWords): `English Hub`,
  // `Indo Files`, a bare `hub`/`net`/`box` — where a track was
  // served from, never a language or a favourite. None of these is
  // a language name or code (`net`/`box` included).
  'hub',
  'hubs',
  'file',
  'files',
  'storage',
  'storages',
  'network',
  'networks',
  'upload',
  'uploads',
  'drive',
  'drives',
  'cache',
  'caches',
  'delivery',
  'deliveries',
  'broadcast',
  'broadcasts',
  'box',
  'boxes',
  'net',
  'nets',
  'tube',
  'tubes',
  'zone',
  'zones',
  'vault',
  'vaults',
};

/// Host/provider vocabulary. A lang/label containing one of these as
/// a token (`English Server`, `stream-id`, `Indo Mirror`,
/// `Server Indonesia`, `animeindo-id`) names where the track came
/// from, even when a real language name/code rides along — without
/// provider context (the download-sidecar path has none) there is no
/// way to tell `Indo Server HD` the provider from a language claim,
/// so it fails closed to unknown. Decorated labels survive because
/// their companions are decoration words (SDH/CC/HD/sub), not these.
const Set<String> _hostWords = {
  'server',
  'stream',
  'streaming',
  'mirror',
  'vid',
  'video',
  'www',
  'example',
  'cdn',
  'host',
  'hosting',
  'node',
  'edge',
  'play',
  'player',
  'watch',
  'animeindo',
  'anime',
  'embed',
  'domain',
  'site',
  'website',
  'web',
  'link',
  'url',
  'cloud',
  'api',
  'download',
  'online',
  'source',
  'provider',
  'portal',
  'gateway',
  'proxy',
  'relay',
  'origin',
  'upstream',
  'backup',
  'main',
  'alt',
  'primary',
  'secondary',
  'media',
  'tv',
  'app',
  // Host words at any distance from the language token, plurals
  // included: `English Hub`, `Hub English`, `English Files`,
  // `Indo Files`, `English Box`. A full language name standing as
  // its own phrase does NOT survive these (`English - IndoServer`
  // does; `English Hub` does not) — the vocabulary is the veto.
  // Deliberately absent: channel/movie/film/series/episode/cinema
  // and plus/max name content or tiers, not a host.
  'hub',
  'hubs',
  'file',
  'files',
  'storage',
  'storages',
  'network',
  'networks',
  'upload',
  'uploads',
  'drive',
  'drives',
  'cache',
  'caches',
  'delivery',
  'deliveries',
  'broadcast',
  'broadcasts',
  'box',
  'boxes',
  'net',
  'nets',
  'tube',
  'tubes',
  'zone',
  'zones',
  'vault',
  'vaults',
};

/// Decoration vocabulary a real label may carry next to its language:
/// track kind, format and quality words. These may accompany a name
/// or code (`English [CC]`, `indo-sub`, `en-hd`) without inventing
/// anything; anything else in a slug, or next to a bare code, is
/// treated as a host/provider word the tables do not know.
const Set<String> _decorationWords = {
  'sub',
  'subs',
  'subtitle',
  'subtitles',
  'cc',
  'sdh',
  'forced',
  'full',
  'dub',
  'dubbed',
  'subbed',
  'hardsub',
  'softsub',
  'fansub',
  'raw',
  'original',
  'auto',
  'default',
  'hd',
  'sd',
  'fhd',
  'uhd',
  'qhd',
  '4k',
  '8k',
  '360p',
  '480p',
  '720p',
  '1080p',
  '1440p',
  '2160p',
  'srt',
  'ass',
  'vtt',
  'ttml',
  'dfxp',
  'webrip',
  'bluray',
  'hdrip',
  'x264',
  'x265',
  'h264',
  'h265',
  'hevc',
  'aac',
  'mp3',
  'mp4',
  'mkv',
  'avi',
  'mov',
  'wmv',
  'flv',
  'm3u8',
  'hls',
  'dash',
  'quality',
  'free',
  'premium',
  'vip',
  'pro',
  'plus',
  'max',
  'ultra',
};

/// Script subtags a locale tag may carry (`zh-Hans`, `sr-Latn`).
/// Whitelisted on purpose: an arbitrary four-letter slug segment
/// (`en-node` is already a host word, `en-zzzz` is nothing) must not
/// pass as a script just because of its shape.
const Set<String> _scriptSubtags = {
  'hans',
  'hant',
  'latn',
  'cyrl',
  'arab',
  'hebr',
  'deva',
  'thai',
  'kore',
  'jpan',
  'hang',
  'guru',
  'beng',
  'taml',
  'telu',
  'knda',
  'mlym',
  'gujr',
  'orya',
  'khmr',
  'laoo',
  'mymr',
  'sinh',
  'ethi',
  'geor',
  'armn',
  'grek',
  'mong',
  'tibt',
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
  // CONSCIOUS DECISION: Cantonese/Mandarin codes (yue/cmn) fold into
  // Chinese `zh`, matching how kSubtitleLanguages already aliases both
  // names to `zh` — duplicates from different sources must merge, not
  // split into two chips, and a favourite stored as `zh` must keep
  // matching them. Splitting them out would orphan stored favourites
  // and contradict the canonical table, so the fold stays and a test
  // locks it.
  // Native script spellings sources really emit: Simplified and
  // Traditional Chinese in their own characters. The bare native
  // name (中文) rides the canonical table; these two phrases are
  // not in it, and the bounded-match guard below keeps a glued
  // invention (简体中文服务器) from passing on their prefix.
  'zh': ('Chinese', ['yue', 'cmn', '简体中文', '繁體中文']),
};

final Map<String, DetailSubtitleLanguage> _extraByAlias = {
  for (final entry in _extraLanguages.entries)
    for (final alias in entry.value.$2)
      alias: DetailSubtitleLanguage(code: entry.key, name: entry.value.$1),
};

/// Every code spelling the tables actually know: canonical ISO-1/2/2T,
/// the extra table's short aliases (`ina`, `fil`, `yue`) and ISO 639-1
/// itself (`az`). A slug base outside this set (`foo-id`, `prs-x`) is
/// not a locale tag anyone can vouch for, however code-shaped it is.
final Set<String> _knownLanguageCodes = {
  for (final lang in kSubtitleLanguages) ...{
    lang.iso1,
    lang.iso2,
    lang.iso2t,
  },
  for (final alias in _extraByAlias.keys)
    if (alias.length <= 3 &&
        alias.codeUnits.every((unit) => unit < 128) &&
        !alias.contains(' '))
      alias,
  ..._iso6391Codes,
}..removeAll(_junkTokens);

/// Code spellings that name a language in the tables themselves
/// (canonical ISO-1/2/2T, extra-table canonical codes and their
/// short aliases) — narrower than [_knownLanguageCodes], which
/// also holds every ISO 639-1 code. A dual-language hyphen pair
/// (`en-id`) must be built from these: `pt-br` is a locale tag,
/// and `br` (Breton) is a real ISO code no table here names, so
/// it must never be read as a second language.
final Set<String> _namedLanguageCodes = {
  for (final lang in kSubtitleLanguages) ...{
    lang.iso1,
    lang.iso2,
    lang.iso2t,
  },
  for (final entry in _extraLanguages.entries) ...{
    entry.key,
    for (final alias in entry.value.$2)
      if (alias.length <= 3 && alias.codeUnits.every((unit) => unit < 128))
        alias,
  },
}..removeAll(_junkTokens);

/// Every language name/alias phrase the tables know, lowercased:
/// `english`, `indo`, `bahasa melayu`, `latin american`, …
final Set<String> _knownLanguageNames = {
  for (final lang in kSubtitleLanguages) ...{
    lang.name.toLowerCase(),
    for (final n in lang.native) n.toLowerCase(),
    for (final a in lang.aliases) a.toLowerCase(),
  },
  for (final entry in _extraLanguages.entries) ...{
    entry.value.$1.toLowerCase(),
    for (final a in entry.value.$2) a.toLowerCase(),
  },
};

final RegExp _codeLike = RegExp(r'^([a-z]{2,3})(?:[-_][a-z0-9]{2,8})*$');
/// Host-shaped text for ANY TLD: `stream.id`, `example.en`,
/// `animeindo.to`, a URL. A lang/label shaped like a host names where
/// the track was served from, never its language — the TLD itself
/// (`id`, `en`) must not be tokenised into a language. Decorated real
/// labels survive: `English (U.S.)` has no two-letter run after a dot,
/// `Pt. Brasileiro` has a space after its dot.
final RegExp _hostLike = RegExp(r'(://|\b[a-z0-9-]+\.[a-z]{2,}\b)');

/// ISO 639-1 two-letter codes (plus the retired `in`/`iw`/`ji`/`jw`
/// spellings sources still emit). A bare two-letter code outside this
/// set (`xx`) is not a language anyone can name; a bare three-letter
/// code outside the junk list (`prs`) is kept as its code, because
/// ISO 639-3 has thousands of real ones no table here enumerates.
const Set<String> _iso6391Codes = {
  'aa', 'ab', 'ae', 'af', 'ak', 'am', 'an', 'ar', 'as', 'av', 'ay', 'az',
  'ba', 'be', 'bg', 'bh', 'bi', 'bm', 'bn', 'bo', 'br', 'bs', 'ca', 'ce',
  'ch', 'co', 'cr', 'cs', 'cu', 'cv', 'cy', 'da', 'de', 'dv', 'dz', 'ee',
  'el', 'en', 'eo', 'es', 'et', 'eu', 'fa', 'ff', 'fi', 'fj', 'fo', 'fr',
  'fy', 'ga', 'gd', 'gl', 'gn', 'gu', 'gv', 'ha', 'he', 'hi', 'ho', 'hr',
  'ht', 'hu', 'hy', 'ia', 'id', 'ie', 'ig', 'ii', 'ik', 'io', 'is', 'it',
  'iu', 'ja', 'jv', 'ka', 'kg', 'ki', 'kj', 'kk', 'kl', 'km', 'kn', 'ko',
  'kr', 'ks', 'ku', 'kv', 'kw', 'ky', 'la', 'lb', 'lg', 'li', 'ln', 'lo',
  'lt', 'lu', 'lv', 'mg', 'mh', 'mi', 'mk', 'ml', 'mn', 'mr', 'ms', 'mt',
  'my', 'na', 'nb', 'nd', 'ne', 'ng', 'nl', 'nn', 'no', 'nr', 'nv', 'ny',
  'oc', 'oj', 'om', 'or', 'os', 'pa', 'pi', 'pl', 'ps', 'pt', 'qu', 'rm',
  'rn', 'ro', 'ru', 'rw', 'sa', 'sc', 'sd', 'se', 'sg', 'si', 'sk', 'sl',
  'sm', 'sn', 'so', 'sq', 'sr', 'ss', 'st', 'su', 'sv', 'sw', 'ta', 'te',
  'tg', 'th', 'ti', 'tk', 'tl', 'tn', 'to', 'tr', 'ts', 'tt', 'ty', 'ug',
  'uk', 'ur', 'uz', 've', 'vi', 'vo', 'wa', 'wo', 'xh', 'yi', 'yo', 'za',
  'zh', 'zu', 'in', 'iw', 'ji', 'jw',
};

bool _isKnownBareCode(String code) =>
    code.length == 3 || _iso6391Codes.contains(code);

String _alnumOnly(String raw) =>
    raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// True when [raw] merely echoes [providerName] (case-insensitive,
/// punctuation/spacing ignored): `IndoServer HD`, `english-server`.
/// Providers shorter than four alphanumerics are too generic to veto
/// a label (`EN` must not kill `English`); boundary matching below
/// already stops a short provider inventing a language on its own.
bool _echoesProvider(String raw, String? providerName) {
  final provider = _alnumOnly(providerName ?? '');
  if (provider.length < 4) return false;
  return _alnumOnly(raw).contains(provider);
}

final RegExp _unicodeWordChar = RegExp(r'^[\p{L}\p{N}]$', unicode: true);

bool _isWordChar(String ch) {
  final c = ch.codeUnitAt(0);
  if ((c >= 0x61 && c <= 0x7a) || (c >= 0x30 && c <= 0x39)) return true;
  // A letter/digit in any script glues just as hard as an ASCII
  // one: 中文 inside 中文服务器 or 假中文 is a glued invention, not
  // a decorated label, and `english` glued to a CJK character is
  // not bounded either.
  return c > 127 && _unicodeWordChar.hasMatch(ch);
}

/// [needle] occurs in [haystack] (both already lowercased) with no
/// letter OR digit glued to either side: `english` in
/// `english (sdh)` yes, in `englishserver` / `english123` no; `indo`
/// in `indo hd` yes, in `animeindo` / `indoserver` / `indo123` no;
/// 中文 in `中文 (sdh)` yes, in `中文服务器` no. This is the line
/// between a decorated language label and a provider/host name
/// that happens to contain a language name.
bool _containsBounded(String haystack, String needle) {
  var from = 0;
  while (true) {
    final at = haystack.indexOf(needle, from);
    if (at < 0) return false;
    final beforeOk = at == 0 || !_isWordChar(haystack[at - 1]);
    final end = at + needle.length;
    final afterOk = end >= haystack.length || !_isWordChar(haystack[end]);
    if (beforeOk && afterOk) return true;
    from = at + 1;
  }
}

/// Whether [name] may bounded-match inside a decorated label.
/// Three-plus characters as before, plus a known two-character
/// native name (中文): two ASCII letters are a code, never a name
/// to find inside a label, but a two-ideograph native name is the
/// whole name — and [_containsBounded]'s letter-aware boundary
/// keeps it from matching glued inside a longer invented word.
bool _isBoundedNameCandidate(String name) =>
    name.length >= 3 ||
    (name.length == 2 && name.codeUnits.every((unit) => unit > 127));

/// Canonical-table match with the boundary rule above. Mirrors
/// `languageOfSource` (whole string, decorated name, standalone
/// token, first table entry wins) except a name glued inside a
/// larger word never matches — that substring match is exactly how
/// `IndoServer`/`EnglishServer` invented languages. Playback's own
/// matcher is untouched; only the matrix is this strict.
DetailSubtitleLanguage? _canonicalLanguage(String clean) {
  // Alnum tokens, so a digit-glued spelling (`english123`, `id2`)
  // never tokenises back into the name/code it is glued to.
  final tokens = clean.split(RegExp(r'[^a-z0-9]+')).toSet();
  for (final lang in kSubtitleLanguages) {
    final codes = {lang.iso1, lang.iso2, lang.iso2t};
    final names = [
      lang.name.toLowerCase(),
      ...lang.native.map((n) => n.toLowerCase()),
      ...lang.aliases.map((a) => a.toLowerCase()),
    ];
    if (codes.contains(clean) || names.contains(clean)) {
      return DetailSubtitleLanguage(code: lang.iso1, name: lang.name);
    }
    for (final name in names) {
      if (_isBoundedNameCandidate(name) && _containsBounded(clean, name)) {
        return DetailSubtitleLanguage(code: lang.iso1, name: lang.name);
      }
    }
    if (tokens.any(codes.contains) || tokens.any(names.contains)) {
      return DetailSubtitleLanguage(code: lang.iso1, name: lang.name);
    }
  }
  return null;
}

/// The language for a canonical [code] (`id`, `ms`, …), or null when
/// [code] is not a usable favourite/storage value. Unknown and junk
/// codes are null: a favourite must name a real language. A plural
/// or numbered junk/host spelling is junk too (`tvs`, `hds` — see
/// [_isVetoToken]); real codes ending in `s` (`es`, `ms`, `prs`)
/// stem to nothing in the veto tables and stay storable.
DetailSubtitleLanguage? detailSubtitleLanguageForCode(String? code) {
  final clean = code?.trim().toLowerCase() ?? '';
  if (clean.isEmpty || _junkTokens.contains(clean) || _isVetoToken(clean)) {
    return null;
  }
  final extra = _extraByAlias[clean];
  if (extra != null && extra.code == clean) return extra;
  for (final lang in kSubtitleLanguages) {
    if (lang.iso1 == clean) {
      return DetailSubtitleLanguage(code: lang.iso1, name: lang.name);
    }
  }
  if (extra != null) return extra;
  // A plausible bare code nobody has a name for is still a real,
  // storable choice (the matrix can show it as its code) — but a
  // two-letter code must be a known ISO 639-1 code: `xx`/`hd` are
  // not languages and must never be stored as a favourite.
  if (RegExp(r'^[a-z]{2,3}$').hasMatch(clean) && _isKnownBareCode(clean)) {
    return DetailSubtitleLanguage(code: clean);
  }
  return null;
}

final RegExp _decorationTokenPattern = RegExp(
  r'\b(?:' +
      (_decorationWords.toList()
            ..sort((a, b) => b.length.compareTo(a.length)))
          .join('|') +
      r')\b',
  caseSensitive: false,
);

/// [raw] with decoration tokens (SDH/CC/HD/sub/…) removed, case of
/// the remainder preserved: `en-US (SDH)` → `en-US`, `SDH en-US` →
/// `en-US`, `latin-american (SDH)` → `latin-american`, `en (US)` →
/// `en (US)`. The companion veto judges what is left, so a locale
/// tag wearing decoration is recognised as the tag it is instead
/// of a bare code with a foreign companion — while `en us` (no
/// hyphen, no parentheses) and `foo id` stay exactly as vetoed as
/// before, and host vocabulary is never decoration, so
/// `English Server HD` still fails on `server`.
String _stripDecorationTokens(String raw) {
  var out = raw.replaceAll(_decorationTokenPattern, ' ');
  out = out.replaceAll(RegExp(r'[\(\[\{]\s*[\)\]\}]'), ' ');
  out = out.replaceAll(RegExp(r'\s+'), ' ').trim();
  out = out.replaceAll(RegExp(r'^[-_ ]+|[-_ ]+$'), '');
  return out;
}


/// Country/region names a parenthesised region may spell out
/// (`en (Canada)`, `Japanese (Japan)`, `ca (Spain)`), lowercased.
/// A capitalised proper noun in the raw label is the same claim
/// shape; a lowercase unknown word (`en (foo)`) is not.
const Set<String> _regionCountryNames = {
  'canada', 'japan', 'brazil', 'brasil', 'spain', 'france', 'germany',
  'indonesia', 'malaysia', 'philippines', 'china', 'taiwan', 'hong kong',
  'korea', 'south korea', 'thailand', 'vietnam', 'india', 'italy',
  'portugal', 'netherlands', 'poland', 'russia', 'ukraine', 'turkey',
  'mexico', 'argentina', 'chile', 'colombia', 'peru', 'australia',
  'britain', 'england', 'america', 'united states', 'united kingdom',
  'singapore', 'myanmar', 'cambodia', 'laos', 'nepal', 'sri lanka',
  'bangladesh', 'pakistan', 'iran', 'iraq', 'egypt', 'greece', 'czechia',
  'denmark', 'sweden', 'norway', 'finland', 'hungary', 'romania',
  'bulgaria', 'croatia', 'serbia', 'slovakia', 'slovenia', 'lithuania',
  'latvia', 'estonia', 'catalonia', 'u.s.', 'u.k.', 'usa',
};

/// The language an exact base claim names (`ca`, `eng`, `Catalan`,
/// `latin-american`, `bahasa melayu`), or null when the claim is
/// not a code/name the tables know. A bare code must be a known
/// code spelling: `az`/`br` resolve as themselves, `foo`/`prs`
/// vouch nothing as the base of a locale unit.
DetailSubtitleLanguage? _languageForBaseClaim(String claim) {
  final clean = claim.trim().toLowerCase();
  if (clean.isEmpty) return null;
  final phrase = clean.replaceAll(RegExp(r'[-_]'), ' ');
  for (final form in {clean, phrase}) {
    final extra = _extraByAlias[form];
    if (extra != null) return extra;
    for (final lang in kSubtitleLanguages) {
      final codes = {lang.iso1, lang.iso2, lang.iso2t};
      final names = [
        lang.name.toLowerCase(),
        ...lang.native.map((n) => n.toLowerCase()),
        ...lang.aliases.map((a) => a.toLowerCase()),
      ];
      if (codes.contains(form) || names.contains(form)) {
        return DetailSubtitleLanguage(code: lang.iso1, name: lang.name);
      }
    }
  }
  if (_knownLanguageCodes.contains(clean)) {
    return DetailSubtitleLanguage(code: clean);
  }
  return null;
}

/// Whether [claim] is a known language name/alias phrase, hyphenated
/// or spaced (`Catalan`, `latin-american`, `bahasa melayu`) — as
/// opposed to a bare code, whose region suffix is a locale tag.
bool _isKnownNameClaim(String claim) {
  final clean = claim.trim().toLowerCase();
  return _knownLanguageNames.contains(clean) ||
      _knownLanguageNames.contains(clean.replaceAll(RegExp(r'[-_]'), ' '));
}

/// Whether parenthesised [rawContent] is a region claim: a region
/// code (`ES`, `419`), a whitelisted script (`Hans`), a spelled-out
/// country (`Canada`, `japan`), or a capitalised proper noun in
/// the raw label (`Australia`). Host/junk/decoration words and a
/// lowercase unknown word (`foo`) are not regions.
bool _isRegionParenContent(String rawContent) {
  final content = rawContent.trim();
  final lower = content.toLowerCase();
  if (content.isEmpty ||
      _junkTokens.contains(lower) ||
      _hostWords.contains(lower) ||
      _decorationWords.contains(lower)) {
    return false;
  }
  final tokens = lower
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty);
  if (tokens.any(_isVetoToken)) return false;
  if (RegExp(r'^[a-z]{2}$').hasMatch(lower) ||
      RegExp(r'^[0-9]{3}$').hasMatch(lower) ||
      _scriptSubtags.contains(lower) ||
      RegExp(r'^[0-9][a-z0-9]{3,7}$').hasMatch(lower)) {
    return true;
  }
  if (_regionCountryNames.contains(lower)) return true;
  return RegExp(
    r'^(?:[A-Z][a-z]+|[A-Z]{2,})(?:[ -](?:[A-Z][a-z]+|[A-Z]{2,}))*$',
  ).hasMatch(content);
}

/// The language of one locale/base unit, resolved from its BASE
/// before any token matching can read the region as a language:
/// `ca-ES` is Catalan, never Spanish; `ms-ID` Malay, never
/// Indonesian; `sr-Latn-DE` Serbian, never German. Shapes:
///
/// * code locale tag, hyphen or underscore, decoration aside,
///   optionally bracket-wrapped: `ca-ES`, `ms_ID`, `ca_ES (SDH)`,
///   `ms-ID [CC]`, `(en-CA)`, `sr-Latn-DE`, `es-419`;
/// * base claim + parenthesised region/country: `ca (ES)`,
///   `ms (ID)`, `English (US)`, `Japanese (Japan)`,
///   `en (Canada)`, `Catalan (Spain)`;
/// * name claim + hyphen/underscore region or script:
///   `Catalan-ES`, `Malay-ID`, `Japanese-EN`, `Serbian-Latn`
///   (a single region segment after a name is a region, never a
///   second language — see the hyphen-chain rule for the
///   two-segment `Japanese-EN-CA` locale-unit reading);
/// * name claim + spaced capitalised region: `Indonesian EN`.
///
/// Null when the whole value is not such a unit (`en-foo`,
/// `foo-ID`, `en (foo)`, `ca-ES-English` — the last is a multi
/// spelling the hyphen chain splits, each side resolving here).
DetailSubtitleLanguage? _localeUnitLanguage(String raw) {
  var stripped = _stripDecorationTokens(raw.trim());
  while (stripped.length >= 2 &&
      ((stripped.startsWith('(') && stripped.endsWith(')')) ||
          (stripped.startsWith('[') && stripped.endsWith(']')) ||
          (stripped.startsWith('{') && stripped.endsWith('}')))) {
    final inner = stripped.substring(1, stripped.length - 1).trim();
    if (inner.contains(RegExp(r'[\(\)\[\]\{\}]'))) break;
    stripped = inner;
  }
  final lower = stripped.toLowerCase();
  bool validSubtag(String subtag, {required bool scriptAllowed}) =>
      (scriptAllowed && _scriptSubtags.contains(subtag)) ||
      (RegExp(r'^[a-z]{2}$').hasMatch(subtag) &&
          !_isVetoToken(subtag) &&
          !_junkTokens.contains(subtag)) ||
      RegExp(r'^[0-9]{3}$').hasMatch(subtag) ||
      RegExp(r'^[0-9][a-z0-9]{3,7}$').hasMatch(subtag);
  final codeUnit = RegExp(
    r'^([a-z]{2,3})(?:[-_]([a-z]{4}|[a-z]{2}|[0-9]{3}|[0-9][a-z0-9]{3,7}))'
    r'(?:[-_]([a-z]{2}|[0-9]{3}|[0-9][a-z0-9]{3,7}))?$',
  ).firstMatch(lower);
  if (codeUnit != null &&
      _knownLanguageCodes.contains(codeUnit.group(1)) &&
      validSubtag(codeUnit.group(2)!, scriptAllowed: true) &&
      (codeUnit.group(3) == null ||
          validSubtag(codeUnit.group(3)!, scriptAllowed: false))) {
    return _languageForBaseClaim(codeUnit.group(1)!);
  }
  final paren = RegExp(
    r'^(.+?)\s*[\(\[]([^\]\)]+)[\]\)]$',
  ).firstMatch(stripped);
  if (paren != null && _isRegionParenContent(paren.group(2)!)) {
    final base = paren.group(1)!.trim();
    return _languageForBaseClaim(base) ?? _localeUnitLanguage(base);
  }
  final nameRegion = RegExp(
    r'^(.+?)[-_]([A-Za-z]{2}|[0-9]{3}|[A-Za-z]{4})$',
  ).firstMatch(stripped);
  if (nameRegion != null) {
    final base = nameRegion.group(1)!.trim();
    final suffix = nameRegion.group(2)!.toLowerCase();
    if (validSubtag(suffix, scriptAllowed: true) &&
        _isKnownNameClaim(base)) {
      return _languageForBaseClaim(base);
    }
  }
  final spacedRegion = RegExp(
    r'^(.+?)\s+([A-Z]{2}|[0-9]{3})$',
  ).firstMatch(stripped);
  if (spacedRegion != null) {
    final base = spacedRegion.group(1)!.trim();
    final suffix = spacedRegion.group(2)!.toLowerCase();
    if (!_isVetoToken(suffix) &&
        !_junkTokens.contains(suffix) &&
        _isKnownNameClaim(base)) {
      return _languageForBaseClaim(base);
    }
  }
  return null;
}

/// [raw] with a separator-delimited provider-echo segment removed:
/// `English - IndoServer` and `en-CA - IndoServer` from provider
/// IndoServer are the track's own claim plus its provider, like
/// the `English · IndoServer` label form — the provider segment
/// is identified exactly (decoration aside, across separators:
/// `Indo - Server`), never read as a language, and what remains
/// still faces every veto (`English Server - IndoServer` stays
/// unknown on `server`). A single segment that is itself a
/// language claim is never removed (provider `English` must not
/// eat the claim in `English - Indonesian`), and a glued echo
/// with no separator (`English IndoServer`, `IndoServer HD`)
/// removes nothing and stays vetoed. Null when no segment echoes.
String? _withoutProviderEchoSegments(String raw, String? providerName) {
  final provider = _alnumOnly(providerName ?? '');
  if (provider.length < 4) return null;
  final segments = raw
      .split(RegExp(r'\s*(?:[-–—·|/+,;&])\s*'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (segments.length < 2) return null;
  for (var start = 0; start < segments.length; start++) {
    for (var end = start + 1; end <= segments.length; end++) {
      if (start == 0 && end == segments.length) continue;
      final slice = segments.sublist(start, end);
      final joined = slice
          .map((s) => _alnumOnly(_stripDecorationTokens(s)))
          .join();
      if (joined != provider) continue;
      if (slice.length == 1 &&
          _languageForBaseClaim(_stripDecorationTokens(slice.single)) !=
              null) {
        continue;
      }
      final remaining = [
        ...segments.sublist(0, start),
        ...segments.sublist(end),
      ];
      if (remaining.isEmpty) continue;
      return remaining.join(' - ');
    }
  }
  return null;
}

/// A locale/base unit followed by a separator and an unknown
/// non-host companion reduces to the unit: `en-CA - IndoServer`,
/// `ca-ES - Foo`, `ca-ES/IndoServer` claim their base exactly as
/// `English - IndoServer` claims English — a full locale unit is
/// vouched evidence, not a bare code with a foreign companion
/// (`en - IndoServer` stays unknown). A host companion
/// (`en-CA - Server`, `en-CA - Hubs`) reduces nothing and stays
/// vetoed, and a vouched companion is a multi spelling for the
/// separator split, never dropped here (`ca-ES - English`).
String? _localeUnitCompanionReduction(String raw) {
  final match = RegExp(
    r'^(.+?)(?:\s+[-–—]\s+|\s*[/+,;|&·]\s*)(.+)$',
  ).firstMatch(raw.trim());
  if (match == null) return null;
  final unit = match.group(1)!.trim();
  final companion = match.group(2)!.trim();
  if (_localeUnitLanguage(unit) == null) return null;
  if (companion.contains(RegExp(r'\s+[-–—]\s+|[/+,;|&·]'))) return null;
  if (_isKnownLanguagePart(companion)) return null;
  final tokens = companion
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty)
      .toList();
  if (tokens.isEmpty || tokens.any(_isVetoToken)) return null;
  for (final token in tokens) {
    if (!_decorationWords.contains(token) &&
        token.contains(RegExp(r'[0-9]'))) {
      for (final run in token.split(RegExp(r'[0-9]+'))) {
        if (run.length >= 2 &&
            (_knownLanguageNames.contains(run) ||
                _knownLanguageCodes.contains(run) ||
                _isVetoToken(run))) {
          return null;
        }
      }
    }
  }
  return unit;
}

/// Singular stems of one alnum [token], digit numbering stripped
/// from either end: `servers`, `servers2`, `2servers` and
/// `server2s` all stem to `server`; `boxes` to `box`, `proxies`
/// to `proxy`, `caches` to `cache` (both the `-s` and `-es`
/// readings are kept, because English plural spelling is
/// ambiguous: `sites` is `site` + s, `boxes` is `box` + es).
/// Only ever used for the veto lookup below, never to match a
/// language: a legit word ending in `s` (`nederlands`, `series`,
/// `glass`; `bahasa` has no plural ending to strip) stems to
/// something in neither veto table and survives untouched.
Set<String> _tokenStems(String token) {
  String undigit(String value) => value
      .replaceAll(RegExp(r'^[0-9]+'), '')
      .replaceAll(RegExp(r'[0-9]+$'), '');
  final core = undigit(token);
  final stems = <String>{core};
  if (core.endsWith('ies') && core.length > 3) {
    stems.add('${core.substring(0, core.length - 3)}y');
  }
  if (core.endsWith('es') && core.length > 2) {
    stems.add(core.substring(0, core.length - 2));
  }
  if (core.endsWith('s') && core.length > 1) {
    stems.add(core.substring(0, core.length - 1));
  }
  return stems.map(undigit).where((stem) => stem.isNotEmpty).toSet();
}

/// True when [token] is host/provider or junk vocabulary in any
/// numbered/plural spelling (`servers`, `2servers`, `tvs`,
/// `audios`): pluralising or numbering a veto word does not
/// launder it into a language claim. Systematic over every
/// [_hostWords]/[_junkTokens] entry via [_tokenStems], instead
/// of a plural patch list that the next host word would slip
/// past. The one exemption is an exact decoration spelling
/// (`hd`, `cc`, `subs`, `subtitles`): those are whitelisted
/// companions a real label may carry (`English [CC]`), and the
/// whitelist is exact — `hds`/`dubs` stem to junk and veto.
bool _isVetoToken(String token) {
  if (_decorationWords.contains(token)) return false;
  return _tokenStems(
    token,
  ).any((stem) => _hostWords.contains(stem) || _junkTokens.contains(stem));
}

/// True when [clean] (lowercased) is shaped like a host/provider
/// slug or label rather than a language claim, however real the
/// language token inside it is:
///
/// * a host/provider word rides along, spaced, hyphenated,
///   underscored or dotted (`English Server`, `Indo-Server HD`,
///   `stream-id`, `stream .id`, `Server Indonesia`, `id_cdn`,
///   `server2-id`), in any plural/numbered spelling (`English
///   Servers`, `English 2Servers`, a bare `tvs` — see
///   [_isVetoToken]) — the sidecar path has no provider name to
///   veto against, so the vocabulary itself is the veto;
/// * a name/code is digit-glued (`English123`, `Indo123`, `id2`,
///   `en01`) — a numbered server/track, not a decorated label;
/// * it is a hyphen/underscore slug that is neither a locale tag
///   with a known base (`id-ID`, `en-US`, `zh-TW`, `pt-BR`,
///   `es-419`, `zh-Hans`), a hyphenated language phrase
///   (`bahasa-indonesia`), nor language+decoration (`english-sdh`,
///   `en-cc`) — `foo-id`, `en-foo`, `english-indoserver` are slugs
///   naming a source, and an unknown slug base (`prs-x`) is not a
///   locale tag anyone can vouch for;
/// * the only language evidence is a bare code token with a
///   non-decoration companion (`foo id`, `vidio en`) — spaced, that
///   is the same host slug with the hyphen taken out.
///
/// A full language name standing as its own phrase survives an
/// unknown companion (`English - IndoServer`, like the existing
/// `English · IndoServer`): the name itself is the claim, and the
/// companion is not host vocabulary. `English - Server` still
/// fails: `server` is.
/// Whether every hyphen/underscore [segments] (lowercased) of a slug
/// is accounted for by a language claim: decoration, a known name
/// phrase spanning segments (`latin-american`), a known code/name,
/// or a locale unit whose script/region/variant subtags ride on a
/// known code base (`zh-hans-english`, `es-419-english`,
/// `en-ca-japanese` — the region/script segment is part of the
/// locale unit, never a second language, and the name after it is).
/// Anything else (`foo-id`, `en-foo`, `zh-hans-foo`,
/// `english-indoserver`) is a host/provider slug segment nobody can
/// vouch for.
bool _slugSegmentsAccounted(List<String> segments) {
  final memo = <int, bool>{};
  bool from(int i) {
    if (i >= segments.length) return true;
    final cached = memo[i];
    if (cached != null) return cached;
    var ok = false;
    final segment = segments[i];
    if (_decorationWords.contains(segment)) ok = from(i + 1);
    if (!ok) {
      for (var span = 3; span >= 2 && !ok; span--) {
        if (i + span <= segments.length &&
            _knownLanguageNames.contains(
              segments.sublist(i, i + span).join(' '),
            )) {
          ok = from(i + span);
        }
      }
    }
    if (!ok &&
        (_knownLanguageCodes.contains(segment) ||
            _knownLanguageNames.contains(segment))) {
      ok = from(i + 1);
      if (!ok && _knownLanguageCodes.contains(segment)) {
        var j = i + 1;
        if (j < segments.length && _scriptSubtags.contains(segments[j])) {
          j++;
        }
        if (j < segments.length &&
            (RegExp(r'^[a-z]{2}$').hasMatch(segments[j]) ||
                RegExp(r'^[0-9]{3}$').hasMatch(segments[j])) &&
            !_isVetoToken(segments[j])) {
          j++;
        }
        if (j < segments.length &&
            RegExp(r'^[0-9][a-z0-9]{3,7}$').hasMatch(segments[j])) {
          j++;
        }
        if (j > i + 1) ok = from(j);
      }
    }
    memo[i] = ok;
    return ok;
  }

  return from(0);
}

bool _looksLikeHostOrProvider(String rawInput) {
  final clean = rawInput.toLowerCase();
  final tokens = clean
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty)
      .toList();
  if (tokens.isEmpty) return false;
  for (final token in tokens) {
    // Host/junk word, plural or numbered or not (`servers`,
    // `server2`, `2servers`, `stream01`, a bare `tvs`).
    if (_isVetoToken(token)) return true;
    // Digit-glued name/code/host (`english123`, `id2`, `123indo`,
    // `foo2servers`). Decoration tokens (`1080p`, `x264`) and
    // version-ish tokens whose letter run names nothing (`v2`)
    // are not glued claims.
    if (!_decorationWords.contains(token) &&
        token.contains(RegExp(r'[0-9]'))) {
      for (final run in token.split(RegExp(r'[0-9]+'))) {
        if (run.length >= 2 &&
            (_knownLanguageNames.contains(run) ||
                _knownLanguageCodes.contains(run) ||
                _isVetoToken(run))) {
          return true;
        }
      }
    }
  }
  // Judge the shape with decoration removed: `en-US (SDH)`,
  // `SDH en-US` and `en_US (SDH)` are the locale tag `en-US`
  // wearing SDH, not a bare code with a foreign companion (`us`).
  // Host vocabulary above was checked on the original tokens, so
  // stripping decoration can never launder a host word away.
  final stripped = _stripDecorationTokens(clean);
  if (stripped.isEmpty) return false;
  // Slug-shaped: every segment must be accounted for.
  if (RegExp(r'^[a-z0-9]+([-_][a-z0-9]+)+$').hasMatch(stripped)) {
    final segments = stripped.split(RegExp(r'[-_]'));
    // Every segment accounted for as decoration, a name phrase, a
    // known code/name, or a locale unit (base + script/region):
    // `bahasa-indonesia`, `en-ca-japanese`, `zh-hans-english`.
    if (!_slugSegmentsAccounted(segments)) return true;
    return false;
  }
  // A whole locale/base unit is vouched evidence, not a bare
  // code with a foreign companion: `en (Canada)`, `ca (Spain)`,
  // `English (US)`, `(en-CA)`. The unit shape is what makes the
  // region a region — spaced `en us` stays vetoed below, and a
  // parenthesised non-region (`en (foo)`, `en-US (foo)`) or an
  // unknown base (`foo (ID)`) earns nothing.
  if (_localeUnitLanguage(rawInput) != null) return false;
  // Parenthesised region/script on a known code: `en (US)`,
  // `zh (TW)`, `fil (PH)`.
  final parenRegion = RegExp(
    r'^([a-z]{2,3})\s*[\(\[]([a-z]{2}|[0-9]{3}|[a-z]{4})[\)\]]$',
  ).firstMatch(stripped);
  if (parenRegion != null &&
      _knownLanguageCodes.contains(parenRegion.group(1)) &&
      _isLocaleSubtag(parenRegion.group(2)!)) {
    return false;
  }
  // Bare-code evidence with an unknown companion. A name/alias
  // phrase anywhere is its own evidence and skips this veto.
  final strippedTokens = stripped
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty)
      .toList();
  // A hyphenated/underscored name phrase is the same evidence
  // as its spaced form: `latin-american+en` and
  // `latin-american;ja` carry the phrase `latin american`, so
  // the bare code beside it is a second language, not a host
  // companion. Neither `latin` nor `american` vouches alone.
  final phraseForm = stripped.replaceAll(RegExp(r'[-_]'), ' ');
  final hasNameEvidence = _knownLanguageNames.any(
    (name) =>
        name.length >= 4 &&
        (_containsBounded(stripped, name) ||
            _containsBounded(phraseForm, name)),
  );
  if (!hasNameEvidence &&
      strippedTokens.any(_knownLanguageCodes.contains)) {
    // A hyphen-joined locale tag is one unit, so its script/region
    // segment is not an unknown companion: `zh-hans+en` and
    // `ms-my, en` pass, while spaced `en us` (no hyphen, no unit)
    // and `en-us blah` (unit removed, `blah` left unaccounted)
    // still fail.
    final withoutLocaleUnits = stripped.replaceAllMapped(
      RegExp(
        '\\b([a-z]{2,3})[-_](?:${_scriptSubtags.join('|')}'
        '|[a-z]{2}|[0-9]{3}|[0-9][a-z0-9]{3,7})'
        '(?:[-_](?:[a-z]{2}|[0-9]{3}|[0-9][a-z0-9]{3,7}))?\\b',
      ),
      (match) =>
          _knownLanguageCodes.contains(match.group(1)) ? ' ' : match.group(0)!,
    );
    final remainingTokens = withoutLocaleUnits
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.isNotEmpty);
    if (remainingTokens.any(
      (t) =>
          !_knownLanguageCodes.contains(t) &&
          !_decorationWords.contains(t) &&
          !_knownLanguageNames.contains(t) &&
          !RegExp(r'^[0-9]+$').hasMatch(t),
    )) {
      return true;
    }
  }
  return false;
}

/// A locale subtag shape that cannot be a host/provider word:
/// region (`US`, `419`), whitelisted script (`Hans`), or a
/// digit-led variant (`1901`). A three-letter segment is only a
/// subtag when it is itself a known code (`zh-cmn`, via the
/// decorated-slug path); `en-foo` is a slug, not a locale tag.
bool _isLocaleSubtag(String segment) {
  if (_junkTokens.contains(segment) ||
      _hostWords.contains(segment) ||
      _isVetoToken(segment)) {
    return false;
  }
  if (RegExp(r'^[a-z]{2}$').hasMatch(segment)) return true;
  if (RegExp(r'^[0-9]{3}$').hasMatch(segment)) return true;
  if (_scriptSubtags.contains(segment)) return true;
  if (RegExp(r'^[0-9][a-z0-9]{3,7}$').hasMatch(segment)) return true;
  return false;
}

DetailSubtitleLanguage? _normaliseOne(String? raw, {String? providerName}) {
  final clean = raw?.trim().toLowerCase() ?? '';
  if (_junkTokens.contains(clean)) return null;
  // Host-shaped for any TLD (`stream.id`, `example.en`), echoing
  // the provider (`IndoServer HD` from IndoServer), or carrying
  // host/provider vocabulary / slug shape (`English Server`,
  // `stream-id` with no provider context at all): where the track
  // came from, never what language it is. Checked on lang AND label.
  if (_hostLike.hasMatch(clean) ||
      _echoesProvider(clean, providerName) ||
      _looksLikeHostOrProvider(raw ?? '')) {
    return null;
  }
  // Exact extra alias first: `ina`/`in`/`yue` must win over the
  // canonical table's token matching, which cannot see them.
  final extra = _extraByAlias[clean];
  if (extra != null) return extra;
  // Locale/base unit BEFORE canonical token matching: the
  // canonical table tokenises `ca-ES` into ca+es and would
  // return Spanish (es is listed, ca is extra-table), `ms-ID`
  // into Indonesian, `sr-Latn-DE` into German. The unit's base
  // is the claim; its region/script never replaces it, in
  // hyphen, underscore, parenthesised and decorated shapes.
  final unit = _localeUnitLanguage(raw ?? '');
  if (unit != null) return unit;
  // Canonical table: codes, English/native names and regional
  // aliases, whole-string, decorated ("English (SDH)",
  // "Indonesia (SDH)", "English [CC]") or token ("pt-BR") — but a
  // name glued inside a provider/host word never matches.
  final canonical = _canonicalLanguage(clean);
  if (canonical != null) return canonical;
  // Decorated extra-table names: `Bahasa Melayu (SDH)`, `Tagalog [CC]`,
  // 简体中文 / 繁體中文 wearing decoration. The letter-aware boundary
  // keeps 简体中文服务器 (glued) out.
  for (final entry in _extraByAlias.entries) {
    if (_isBoundedNameCandidate(entry.key) &&
        _containsBounded(clean, entry.key)) {
      return entry.value;
    }
  }
  // Name phrase with its space hyphenated/underscored and/or
  // decoration riding along: `latin-american`, `latin-american-hd`,
  // `latin-american (SDH)`, `bahasa-melayu [CC]`. The bounded
  // checks above cannot see a phrase whose space became a hyphen,
  // and no single segment of it names the language on its own.
  // Safe to de-hyphenate here: host/provider slugs (`foo-id`,
  // `english-indoserver`) were already vetoed above.
  final phrase = _stripDecorationTokens(
    clean.replaceAll(RegExp(r'[-_]'), ' '),
  ).replaceAll(RegExp(r'[^a-z0-9\u0080-\uffff ]'), ' ');
  final phraseClean = phrase.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (phraseClean.isNotEmpty && phraseClean != clean) {
    final byPhraseName = _canonicalLanguage(phraseClean);
    if (byPhraseName != null) return byPhraseName;
    final byPhrase = _extraByAlias[phraseClean];
    if (byPhrase != null) return byPhrase;
    for (final entry in _extraByAlias.entries) {
      if (_isBoundedNameCandidate(entry.key) &&
          _containsBounded(phraseClean, entry.key)) {
        return entry.value;
      }
    }
  }
  // Region/script suffixes on an extra-table or bare code:
  // `ms-my`, `fil-ph` — decoration aside, so `ms-MY (SDH)` and
  // the parenthesised `ms (MY)` reach the same base (a two-letter
  // extra-table code like `ms` has no bounded-name or canonical
  // token path to fall back on). A two-letter base must be a
  // known ISO code (`xx`/`xx-yy` stay unknown); a bare
  // three-letter code that is not registered junk keeps its code
  // (`prs`), but an unknown slug base (`prs-x`) was already
  // vetoed above.
  final stripped = _stripDecorationTokens(clean);
  final parenRegion = RegExp(
    r'^([a-z]{2,3})\s*[\(\[]([a-z]{2}|[0-9]{3}|[a-z]{4})[\)\]]$',
  ).firstMatch(stripped);
  final codeMatch = _codeLike.firstMatch(stripped);
  final base =
      (parenRegion != null && _isLocaleSubtag(parenRegion.group(2)!))
      ? parenRegion.group(1)
      : codeMatch?.group(1);
  if (base != null) {
    if (_junkTokens.contains(base)) return null;
    final byBase = _extraByAlias[base];
    if (byBase != null) return byBase;
    if (!_isKnownBareCode(base)) return null;
    return DetailSubtitleLanguage(code: base);
  }
  return null;
}

/// Whether one side of a dual-language spelling (`en` / `id` in
/// `en/id`, `English` / `Indonesian`, `en-CA` in `en-CA+Japanese`)
/// is a language claim the tables can vouch for: a known name/alias
/// phrase (decoration aside), a named code, or a locale tag whose
/// base is a known code (`en-CA`, `zh-Hans`, `en (US)` — the
/// capitalised region/script is part of the tag, never a second
/// language). A bare unnamed-but-plausible code (`br`, `prs`) does
/// not vouch for a second language on its own. [part] arrives in
/// its raw case; judging lowercases a copy.
bool _isKnownLanguagePart(String part) {
  // A locale/base unit vouches as its base: `ca-ES`, `ms_ID`,
  // `English (US)`, `Japanese (Japan)`, `en (Canada)`,
  // `(en-CA)`, `Catalan-ES` — beside a strong separator each
  // side must vouch, and the region/country in parentheses is
  // part of the unit, never a companion that un-vouches it.
  if (_localeUnitLanguage(part) != null) return true;
  final stripped = _stripDecorationTokens(part.trim()).toLowerCase();
  if (_knownLanguageNames.contains(stripped) ||
      _namedLanguageCodes.contains(stripped)) {
    return true;
  }
  final phrase = stripped.replaceAll(RegExp(r'[-_]'), ' ');
  if (_knownLanguageNames.contains(phrase)) return true;
  final parenRegion = RegExp(
    r'^([a-z]{2,3})\s*[\(\[]([a-z]{2}|[0-9]{3}|[a-z]{4})[\)\]]$',
  ).firstMatch(stripped);
  if (parenRegion != null &&
      _knownLanguageCodes.contains(parenRegion.group(1)) &&
      _isLocaleSubtag(parenRegion.group(2)!)) {
    return true;
  }
  if (RegExp(r'^[a-z0-9]+([-_][a-z0-9]+)+$').hasMatch(stripped)) {
    final segments = stripped.split(RegExp(r'[-_]'));
    return _knownLanguageCodes.contains(segments.first) &&
        segments
            .skip(1)
            .every((s) => _isLocaleSubtag(s) || _decorationWords.contains(s));
  }
  return false;
}

/// Every language one raw lang/label value claims, in listed
/// order, deduplicated — empty when it claims nothing usable.
///
/// A multi-language track really does carry several languages,
/// and the matrix merges all of them per episode, so `en-id`,
/// `id-en`, `en/id`, `en+id`, `en, id`, `en-id-ja` and
/// `English-Indonesian-Japanese` yield every language instead of
/// whichever the canonical table happens to list first. The
/// separators are read strictly:
///
/// * `/`, `+`, `,`, `;`, `|`, `&` and the en/em dashes are never
///   locale separators, so those lists split at any case
///   (`EN/ID`, `English + Indonesian`, `en;id`, `English &
///   Indonesian`, `English—Indonesian`) — but the split runs on
///   the RAW value, case intact, so a locale tag on either side
///   stays one unit: `en-CA+Japanese` is English+Japanese, never
///   English+Catalan+Japanese, and `English+ms-MY` never leaks
///   Burmese from the region. Every side must be a vouched
///   language part (a decoration-only side is dropped like
///   decoration anywhere: `en, SDH, id`) — `English/Server`,
///   `English + Servers` and `en/hub` already died on the host
///   veto, `and/or` on the companion veto.
/// * `-` splits a hyphen chain, spaced or not (`English -
///   Indonesian`), but the chain is first tokenised into units
///   from the raw case: a locale tag (lowercase known code +
///   capitalised region and/or whitelisted script: `en-CA`,
///   `zh-Hans`, `zh-Hans-CN`, `es-419`), a known name phrase
///   (`latin-american`, `bahasa-melayu`), a name/code, with
///   decoration segments dropped (`en-SDH-id`,
///   `English-SDH-Indonesian`). A region/script segment after a
///   language unit is absorbed, never read as a second language
///   (`English-CA`, `Malay-MY`, `en-CA-Japanese` →
///   English+Japanese), and a bare code right after a locale
///   unit reads as its variant, not a second language
///   (`en-ID-ja` stays single). An all-code chain splits only
///   when every code is named in the tables AND written
///   lowercase: `en-ID`, `ms-MY`, `pt-BR` stay single-language
///   locale tags, while lowercase `en-id` / `en-id-ja` is the
///   multi spelling sources emit. (Caveat, accepted: a sloppy
///   lowercase locale tag whose region is also a named language
///   code — `ms-my`, `en-ca` — reads as dual. The capitalised
///   tag is the unambiguous locale spelling and the one the
///   tables/tests lock.)
/// * Name phrases never split on their own hyphen:
///   `latin-american` (neither side vouches alone) and
///   `bahasa-indonesia` are one phrase unit.
///
/// Anything else is the single-language reading of [_normaliseOne].
List<DetailSubtitleLanguage> _normaliseMany(
  String? raw, {
  String? providerName,
}) {
  var rawTrim = raw?.trim() ?? '';
  // A separator-delimited provider echo is the provider, not a
  // language or a veto on the track's own claim (`English -
  // IndoServer`, `en-CA - IndoServer`); a locale unit beside an
  // unknown non-host companion claims its base (`ca-ES - Foo`).
  // Both reductions leave a value that still faces every veto.
  rawTrim = _withoutProviderEchoSegments(rawTrim, providerName) ?? rawTrim;
  rawTrim = _localeUnitCompanionReduction(rawTrim) ?? rawTrim;
  final clean = rawTrim.toLowerCase();
  if (_junkTokens.contains(clean)) return const [];
  if (_hostLike.hasMatch(clean) ||
      _echoesProvider(clean, providerName) ||
      _looksLikeHostOrProvider(rawTrim)) {
    return const [];
  }
  List<DetailSubtitleLanguage> dedupe(List<DetailSubtitleLanguage> langs) {
    final seen = <String>{};
    return [
      for (final lang in langs)
        if (seen.add(lang.code)) lang,
    ];
  }

  // Languages for one separator side, or null when the side
  // vouches nothing: a vouched single part, or a strict multi
  // split of its own (`en-id` inside `en-id+ja`). A side that
  // merely contains a name with an unknown companion
  // (`english-foo`) vouches nothing here, however the single
  // reading of the whole label would treat it. Sides are proper
  // substrings of the whole, so the recursion terminates.
  List<DetailSubtitleLanguage>? partLanguages(String part) {
    final langs = _normaliseMany(part, providerName: providerName);
    if (langs.length >= 2) return langs;
    if (langs.length == 1 && _isKnownLanguagePart(part)) return langs;
    return null;
  }

  List<DetailSubtitleLanguage>? splitParts(List<String> parts) {
    if (parts.length < 2) return null;
    final langs = <DetailSubtitleLanguage>[];
    for (final part in parts) {
      final partLangs = partLanguages(part);
      if (partLangs == null) return null;
      langs.addAll(partLangs);
    }
    return dedupe(langs);
  }

  // Strong separators split the RAW value, case intact: lowering
  // first would turn the locale tag in `en-CA+Japanese` into the
  // dual-looking `en-ca` and leak Catalan as a second language.
  final strongSeparator = RegExp(r'[/+,;|&–—]');
  if (rawTrim.contains(strongSeparator)) {
    final parts = rawTrim
        .split(strongSeparator)
        .map((p) => p.trim())
        .where(
          (p) =>
              p.isNotEmpty &&
              RegExp(
                r'[\p{L}\p{N}]',
                unicode: true,
              ).hasMatch(_stripDecorationTokens(p)),
        )
        .toList();
    final langs = splitParts(parts);
    if (langs != null) return langs;
  }
  if (rawTrim.contains('-')) {
    final rawSegments = rawTrim.split('-').map((s) => s.trim()).toList();
    if (rawSegments.every((s) => s.isNotEmpty)) {
      // Decoration segments ride along and are dropped, case of
      // the rest preserved: `en-SDH-id` → [en, id],
      // `en-US (SDH) - Japanese` → [en, US, Japanese].
      final segments = <String>[
        for (final segment in rawSegments)
          if (RegExp(
            r'[\p{L}\p{N}]',
            unicode: true,
          ).hasMatch(_stripDecorationTokens(segment)))
            _stripDecorationTokens(segment),
      ];
      bool isRegionSegment(String segment) =>
          (RegExp(r'^[A-Z]{2}$').hasMatch(segment) &&
              !_isVetoToken(segment.toLowerCase())) ||
          RegExp(r'^[0-9]{3}$').hasMatch(segment);
      bool isVariantSegment(String segment) =>
          RegExp(r'^[0-9][a-zA-Z0-9]{3,7}$').hasMatch(segment) &&
          !_decorationWords.contains(segment.toLowerCase());
      // Tokenise into units before splitting: locale tag, name
      // phrase, or single name/code segment.
      final units = <String>[];
      final unitKinds = <String>[];
      var i = 0;
      while (i < segments.length) {
        var phraseSpan = 0;
        for (var span = 3; span >= 2; span--) {
          if (i + span <= segments.length &&
              _knownLanguageNames.contains(
                segments
                    .sublist(i, i + span)
                    .map((s) => s.toLowerCase())
                    .join(' '),
              )) {
            phraseSpan = span;
            break;
          }
        }
        if (phraseSpan > 0) {
          units.add(segments.sublist(i, i + phraseSpan).join('-'));
          unitKinds.add('phrase');
          i += phraseSpan;
          continue;
        }
        final segment = segments[i];
        final lower = segment.toLowerCase();
        var j = i + 1;
        // A lowercase code + region/script is a locale unit
        // (`en-CA`, `zh-Hans`); so is an UPPERCASE code followed
        // by a region/script segment (`Japanese-EN-CA` is
        // Japanese + en-CA, `English-JA-JP`, `Indonesian-MS-MY`):
        // two uppercase segments can only be code+region. A
        // single uppercase segment after a name stays a region
        // (`Japanese-EN` is Japanese, `English-CA` English) —
        // that ambiguity is locked by test, not guessed twice.
        final isCodeSegment =
            segment == lower ||
            RegExp(r'^[A-Z]{2,3}$').hasMatch(segment);
        if (isCodeSegment &&
            _knownLanguageCodes.contains(lower) &&
            j < segments.length) {
          if (_scriptSubtags.contains(segments[j].toLowerCase())) {
            j++;
            if (j < segments.length && isRegionSegment(segments[j])) j++;
          } else if (isRegionSegment(segments[j]) ||
              isVariantSegment(segments[j])) {
            j++;
          }
          if (j > i + 1 &&
              j < segments.length &&
              isVariantSegment(segments[j])) {
            j++;
          }
        }
        if (j > i + 1) {
          units.add(segments.sublist(i, j).join('-'));
          unitKinds.add('locale');
          i = j;
        } else {
          units.add(segment);
          unitKinds.add('part');
          i++;
        }
      }
      // Absorb what can only be a subtag of the unit before it: a
      // capitalised region / script / numeric region after a
      // language (`English-CA`, `Malay-MY`), and a bare code right
      // after a locale unit or an absorbed region (`en-ID-ja`).
      // A region is never a second language.
      final kept = <String>[];
      final keptKinds = <String>[];
      var regionAbsorbed = false;
      for (var u = 0; u < units.length; u++) {
        final unit = units[u];
        final kind = unitKinds[u];
        final lower = unit.toLowerCase();
        if (kept.isNotEmpty &&
            kind == 'part' &&
            (isRegionSegment(unit) || _scriptSubtags.contains(lower))) {
          regionAbsorbed = true;
          continue;
        }
        final isBareCode =
            kind == 'part' &&
            RegExp(r'^[a-z]{2,3}$').hasMatch(unit) &&
            _knownLanguageCodes.contains(lower);
        if (isBareCode &&
            kept.isNotEmpty &&
            (keptKinds.last == 'locale' || regionAbsorbed)) {
          continue;
        }
        kept.add(unit);
        keptKinds.add(kind);
        regionAbsorbed = false;
      }
      if (kept.length >= 2) {
        final langs = splitParts(kept);
        if (langs != null) {
          final codeChain = kept.every(
            RegExp(r'^[A-Za-z]{2,3}$').hasMatch,
          );
          final lowercaseNamedChain = kept.every(
            (part) =>
                part == part.toLowerCase() &&
                _namedLanguageCodes.contains(part),
          );
          if (!codeChain || lowercaseNamedChain) return langs;
        }
      }
    }
  }
  final single = _normaliseOne(rawTrim, providerName: providerName);
  return single == null ? const [] : [single];
}

/// Normalises one track's raw fields to every language it claims
/// (see [_normaliseMany] for dual spellings). [lang] wins; [label]
/// is only consulted when [lang] says nothing usable, and a label
/// that looks like a host/URL is never read as a language.
/// Anything else is honestly [DetailSubtitleLanguage.unknownCode]
/// — never a guess from the source or host that served the track.
List<DetailSubtitleLanguage> normaliseDetailSubtitleLanguages(
  String? lang, {
  String? label,
  String? providerName,
}) {
  final fromLang = _normaliseMany(lang, providerName: providerName);
  if (fromLang.isNotEmpty) return fromLang;
  final cleanLabel = label?.trim() ?? '';
  if (cleanLabel.isNotEmpty) {
    // A display label may carry "English · Provider"; only the track's
    // own part before the separator may name a language, and that
    // part still faces the host/provider vetoes in _normaliseMany.
    final ownPart = cleanLabel.split('·').first;
    final fromLabel = _normaliseMany(ownPart, providerName: providerName);
    if (fromLabel.isNotEmpty) return fromLabel;
  }
  return const [_unknownLanguage];
}

/// The primary (first-listed) language of one track — the
/// singular reading of [normaliseDetailSubtitleLanguages]. The
/// matrix itself merges every language a dual track claims.
DetailSubtitleLanguage normaliseDetailSubtitleLanguage(
  String? lang, {
  String? label,
  String? providerName,
}) => normaliseDetailSubtitleLanguages(
  lang,
  label: label,
  providerName: providerName,
).first;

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
      // A dual-language track (`en-id`) contributes every language
      // it claims to the episode row, not just the first-listed.
      for (final language in normaliseDetailSubtitleLanguages(
        track.lang,
        label: track.label,
        providerName: track.providerName,
      )) {
        byCode[language.code] = language;
      }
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
