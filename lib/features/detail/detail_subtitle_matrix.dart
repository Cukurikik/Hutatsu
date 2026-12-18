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
  'signs',
  'songs',
  'cc',
  'sdh',
  'forced',
  'full',
  'dub',
  'dubbed',
  'subbed',
  'subtitled',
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

/// Registered BCP47 variant subtags sources really emit
/// (`ca-valencia`, `sl-rozaj`). Whitelisted on purpose, like
/// the script subtags: an arbitrary 5-8 letter slug segment
/// (`en-foobar`, `english-indoserver`) is not a variant just
/// because of its shape. Digit-led variants (`de-1996`,
/// `de-1901`) are recognised by shape in [_isVariantSubtag].
const Set<String> _variantSubtags = {
  'valencia', 'rozaj', 'biske', 'nedis', 'lipaw', 'fonipa',
  'fonkirsh', 'pinyin', 'wadegile', 'tongyong', 'basiceng',
  'boont', 'scouse', 'oxendict', 'heploc', 'alalc97', 'baku1926',
  '1606nict', '1636nict', '1694acad', '1959acad',
};

bool _isVariantSubtag(String segment) =>
    _variantSubtags.contains(segment) ||
    RegExp(r'^[0-9][a-z0-9]{3,7}$').hasMatch(segment);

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
  'zh': ('Chinese', [
      'yue', 'cmn', '简体中文', '繁體中文', '繁体中文', '簡體中文', '简體中文',
    ]),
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
/// ISO 639-3 bases with no ISO 639-1 code: a locale unit on one
/// (`prs-AF`, `nan-TW`, `hak-TW`) claims that base exactly like
/// `ca-ES` claims Catalan, while the bare code keeps its
/// code-only reading (no display name is invented for it). An
/// unnamed slug base (`foo-ID`, `prs-x`) still vouches nothing.
const Set<String> _iso6393BaseCodes = {'prs', 'nan', 'hak'};

final Set<String> _knownLanguageCodes = {
  ..._iso6393BaseCodes,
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
  ..._iso6393BaseCodes,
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

String _alnumOnly(String raw) => _foldFullwidthPunctuation(
  raw,
).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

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

/// [raw] with fullwidth/CJK punctuation folded to its ASCII
/// separator/bracket spelling (the punctuation half of NFKC)
/// BEFORE any parsing, echo removal or veto: `ca-ES：English`,
/// `ca-ES；IndoServer Japanese`, `ca-ES、English` and
/// `ca-ES。English` read exactly like their `:`/`;`/`,` forms,
/// `（中文）`/`「中文」`/`【中文】` like `[中文]`, and a fullwidth
/// host (`https：／／example.com`) folds into the host shape the
/// veto already knows instead of slipping past it. The whole
/// fullwidth ASCII block folds, letters and digits included:
/// `ｅｎ`, `Ｅｎｇｌｉｓｈ`, `ｃａ－ＥＳ`, `ｍｓ-ＩＤ` and
/// `ca-ES（ＵＳ）` read exactly like their ASCII spellings, and
/// a fullwidth host word (`Ｈｕｂ`, `Ｓｅｒｖｅｒｓ`) folds
/// into the veto vocabulary instead of slipping past it. The ideographic comma and
/// full stop fold to the list comma, never to a dot: a dot
/// would read as a host shape (`ca-ES.IndoServer`), and in a
/// subtitle label both marks separate claims, they do not end
/// sentences. The fold is idempotent, so recursive part
/// readings may apply it again harmlessly.
String _foldFullwidthPunctuation(String raw) {
  final buffer = StringBuffer();
  for (final unit in raw.codeUnits) {
    if (unit >= 0xff01 && unit <= 0xff5e) {
      buffer.writeCharCode(unit - 0xfee0);
    } else if (unit == 0x3000) {
      buffer.write(' ');
    } else if (unit == 0x3001 ||
        unit == 0x3002 ||
        unit == 0xff61 ||
        unit == 0xff64) {
      // Ideographic comma/full stop and their halfwidth forms
      // (｡ ､) separate claims exactly like 、/。.
      buffer.write(',');
    } else if (unit == 0x301c) {
      // Wave dash 〜 is the CJK tilde: `ca-ES〜English` splits
      // exactly like `ca-ES~English`, echo segments included.
      buffer.write('~');
    } else if (unit == 0x3008 ||
        unit == 0x300a ||
        unit == 0x300c ||
        unit == 0x300e ||
        unit == 0x3010 ||
        unit == 0x3014 ||
        unit == 0x3016 ||
        unit == 0x3018 ||
        unit == 0x301a ||
        unit == 0x301d ||
        unit == 0xff5f ||
        unit == 0xff62 ||
        unit == 0x27e6 ||
        unit == 0x27e8) {
      // Every bracket pair a companion may wear — corner,
      // lenticular, tortoise, white, halfwidth corner ｢,
      // fullwidth white ｟, double prime 〝, mathematical
      // ⟨ ⟦ — folds to `[`, so `ca-ES · ｢中文｣` and glued
      // `ca-ES⟨中文⟩` read like `[中文]` and a bracketed
      // qualifier (`ca-ES｢字幕｣`) rides on its unit. The
      // content still faces the unvouched-CJK veto, so
      // `｢中文服务器｣` stays unknown.
      buffer.write('[');
    } else if (unit == 0x3009 ||
        unit == 0x300b ||
        unit == 0x300d ||
        unit == 0x300f ||
        unit == 0x3011 ||
        unit == 0x3015 ||
        unit == 0x3017 ||
        unit == 0x3019 ||
        unit == 0x301b ||
        unit == 0x301e ||
        unit == 0xff60 ||
        unit == 0xff63 ||
        unit == 0x27e7 ||
        unit == 0x27e9) {
      buffer.write(']');
    } else {
      buffer.writeCharCode(unit);
    }
  }
  final chars = buffer.toString().split('');
  const quotePairs = {
    '«': ['»'],
    '‹': ['›'],
    '“': ['”'],
    '‘': ['’'],
    '„': ['“', '”'],
    // German low single quote and the prime marks pair the
    // same way: `ca-ES ‚English‘`, `ca-ES ″English″` claim
    // both, `‚Hub‘` still faces the host veto.
    '‚': ['‘', '’'],
    '"': ['"'],
    '″': ['″'],
    '′': ['′'],
  };
  for (var i = 0; i < chars.length; i++) {
    final closers = quotePairs[chars[i]];
    if (closers == null) continue;
    var end = -1;
    for (final closer in closers) {
      final at = chars.indexOf(closer, i + 1);
      if (at > i + 1 && (end < 0 || at < end)) end = at;
    }
    if (end <= i + 1) continue;
    if (chars.sublist(i + 1, end).join().trim().isEmpty) continue;
    // A paired quote/guillemet is a bracket tail or companion
    // (`ca-ES «US»`, `ca-ES “English”`, `ca-ES ‘中文’`); the
    // content still faces every veto (`“Hub”` stays unknown).
    // An unpaired guillemet keeps its separator reading.
    chars[i] = '[';
    chars[end] = ']';
    i = end;
  }
  return chars.join();
}

/// Strong separators beyond the spaced hyphen: every one splits a
/// multi spelling and delimits a provider-echo segment exactly like
/// `·` — bullet, hyphenation point, dot operator, katakana middle
/// dot and its halfwidth form, tilde, equals, backslash and the
/// rare bullets (‣ ◦ ▪ ●) plus broken bar and division slash included,
/// and the glued decorative/arrow/dash/slash separators
/// (» « › ‹ ⁃ ★ ◆ ■ ○ → ﹣ − ‒ ― ⁄ ⧵ ╱ ▶ ▸ ☆ ◇ ⇒ ➜ ✦ …)
/// split exactly the same.
/// Colon and underscore are separators too, but guarded below: a
/// colon inside a URL/time and an underscore inside a locale unit
/// (`ms_ID`, `bahasa_melayu`) must never split.
const String _strongSeparatorChars =
    '/+,;|&·•‧⋅・･~=\\–—‣◦▪●¦∕»«›‹⁃★◆■○→﹣−‒―⁄⧵╱▶▸☆◇⇒➜✦…';

/// Whether the colon at [i] separates two claims (`ca-ES: English`,
/// `English:IndoServer`, a trailing `ca-ES:`) rather than sitting
/// inside a URL (`https://…`, the `://` is never a separator) or a
/// time/port (`12:30` — digit either side). A colon before a digit
/// after a letter (`ca-ES:12:30`, `example.com:8080`) does separate:
/// the time/port side then vouches nothing and the host veto still
/// judges the whole value, so no host is ever opened by splitting.
bool _isColonSeparator(String raw, int i) {
  if (raw[i] != ':') return false;
  var next = i + 1;
  while (next < raw.length && raw[next] == ' ') {
    next++;
  }
  if (next < raw.length && raw[next] == '/') return false;
  var prev = i - 1;
  while (prev >= 0 && raw[prev] == ' ') {
    prev--;
  }
  final prevIsDigit =
      prev >= 0 && RegExp(r'[0-9]').hasMatch(raw[prev]);
  final nextIsDigit =
      next < raw.length && RegExp(r'[0-9]').hasMatch(raw[next]);
  return !(prevIsDigit && nextIsDigit);
}

/// Whether the underscore between [left] and [rightToken] joins one
/// unit instead of separating two claims. Like [_hyphenJoinsUnit],
/// except a name beside a lowercase named code is a dual spelling
/// (`English_ms-ID`, `Japanese_ca-ES` claim both), while a bare
/// code beside its region stays one unit however cased (`ms_id`,
/// `ca_ES`) and a name beside an unnamed region stays a unit
/// (`Spanish_mx`, `English_us`).
bool _underscoreJoinsUnit(String left, String rightToken) {
  if (rightToken.isEmpty) return false;
  final head = left.trim().replaceAll(RegExp(r'^[\(\[\{]+'), '').trim();
  final tail =
      head
          .split(RegExp(r'[\s\(\[\{]+'))
          .where((part) => part.isNotEmpty)
          .lastOrNull ??
      head;
  final right = rightToken.toLowerCase();
  if (tail.length >= 4 &&
      _isKnownNameClaim(tail) &&
      rightToken == right &&
      _namedLanguageCodes.contains(right) &&
      !_knownLanguageNames.contains('${tail.toLowerCase()} $right')) {
    return false;
  }
  return _hyphenJoinsUnit(left, rightToken);
}

/// [raw] split at every strong separator (see
/// [_strongSeparatorChars], guarded colon/underscore, and a spaced
/// hyphen), empty parts preserved so a doubled or edge separator
/// stays visible to the caller. Null when no separator is present.
/// A bare hyphen never splits here: `ca-ES-English` is the hyphen
/// chain's shape, and `ca-ES-Foo` stays a vetoed slug.
List<String>? _strongSeparatorParts(String raw) {
  final parts = <String>[];
  var start = 0;
  var found = false;
  for (var i = 0; i < raw.length; i++) {
    final ch = raw[i];
    var separator = _strongSeparatorChars.contains(ch);
    if (ch == ':') separator = _isColonSeparator(raw, i);
    if (ch == '-') {
      separator =
          (i > 0 && raw[i - 1] == ' ') ||
          (i + 1 < raw.length && raw[i + 1] == ' ');
    }
    if (ch == '_') {
      final left = raw.substring(start, i);
      final rightToken =
          RegExp(
            r'^[A-Za-z0-9]+',
          ).firstMatch(raw.substring(i + 1).trimLeft())?.group(0) ??
          '';
      separator =
          left.trim().isEmpty ||
          rightToken.isEmpty ||
          !_underscoreJoinsUnit(left, rightToken);
    }
    if (!separator) continue;
    found = true;
    parts.add(raw.substring(start, i));
    start = i + 1;
  }
  if (!found) return null;
  parts.add(raw.substring(start));
  return parts;
}

/// Whether [raw] carries a CJK word run nobody can vouch for:
/// `中文服务器`, `简体中文服务器`, `繁體中文伺服器`, `服务器`,
/// `日本語サーバー`, `한국어서버` beside a claim (`ca-ES · 中文服务器`,
/// `ca-ES 中文服务器`, `ca-ES - IndoServer 中文服务器`) veto the whole
/// value to unknown, exactly like a Hub companion — the region must
/// not leak (`es`) and the base alone must not survive by ignoring
/// the companion. A run that is exactly a known native name
/// (`中文`, `简体中文`, `日本語`, `한국어`) vouches as that language,
/// unless it is glued to an ASCII word (`ca-ES中文`, `English中文`),
/// which is the same invention shape with the glue on the other
/// side. The katakana middle dot is a separator, never part of a run.
bool _hasUnvouchedCjk(String raw) {
  final runs = RegExp(
    r'[\u3040-\u30fa\u30fc-\u30ff\u3400-\u4dbf\u4e00-\u9fff'
    r'\uac00-\ud7a3\uf900-\ufaff]+',
  ).allMatches(raw);
  for (final run in runs) {
    var before = run.start - 1;
    while (before >= 0 && raw[before] == ' ') {
      before--;
    }
    var after = run.end;
    while (after < raw.length && raw[after] == ' ') {
      after++;
    }
    if (_cjkBracketQualifiers.contains(run.group(0)) &&
        before >= 0 &&
        (raw[before] == '(' || raw[before] == '[' || raw[before] == '{') &&
        after < raw.length &&
        (raw[after] == ')' || raw[after] == ']' || raw[after] == '}')) {
      // `中文（简体）` / `中文（ 简体 ）` / `日本語（字幕）`: the bracketed qualifier
      // rides on the native base name, it is not a companion.
      continue;
    }
    if (_cjkGluedQualifierLanguage(run.group(0)!) != null) {
      bool gluedAt(int index) =>
          index >= 0 &&
          index < raw.length &&
          _isWordChar(raw[index].toLowerCase());
      if (gluedAt(run.start - 1) || gluedAt(run.end)) return true;
      continue;
    }
    if (!_knownLanguageNames.contains(run.group(0)!.toLowerCase())) {
      return true;
    }
    bool gluedAt(int index) =>
        index >= 0 &&
        index < raw.length &&
        _isWordChar(raw[index].toLowerCase());
    if (gluedAt(run.start - 1) || gluedAt(run.end)) return true;
  }
  return false;
}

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
  final clean = _foldFullwidthPunctuation(
    code?.trim() ?? '',
  ).toLowerCase();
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
  var out = raw.replaceAll(
    RegExp(r'\bsigns\s*(?:&|and|/)\s*songs\b', caseSensitive: false),
    ' ',
  );
  // Track-kind version phrases are decoration as a phrase:
  // `ca-ES (subtitle version)` / `(subtitled version)` claim
  // the base alone, while a bare `(version)` and a server
  // version (`(server version)`, `（服务器版）`) vouch nothing.
  out = out.replaceAll(
    RegExp(
      r'\b(?:subtitle|subtitles|subtitled|dubbed|dub)[\s-]+'
      r'(?:version|edition)\b',
      caseSensitive: false,
    ),
    ' ',
  );
  out = out.replaceAll(_decorationTokenPattern, ' ');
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
  'latvia', 'estonia', 'catalonia', 'españa', 'espana', 'catalunya',
  'cataluña', 'u.s.', 'u.k.', 'usa', 'u.s.a.', 'u.s.a',
};

/// The language an exact base claim names (`ca`, `eng`, `Catalan`,
/// `latin-american`, `bahasa melayu`), or null when the claim is
/// not a code/name the tables know. A bare code must be a known
/// code spelling: `az`/`br` resolve as themselves, `foo`
/// vouches nothing as the base of a locale unit.
DetailSubtitleLanguage? _languageForBaseClaim(String claim) {
  final clean = claim.trim().toLowerCase();
  if (clean.isEmpty) return null;
  final gluedQualifier = _cjkGluedQualifierLanguage(clean);
  if (gluedQualifier != null) return gluedQualifier;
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

/// CJK script/track qualifiers a native name may wear in
/// brackets: `中文（简体）`, `中文（繁體）`, `日本語（字幕）` claim
/// the base name exactly like `English (US)` claims English —
/// the qualifier is part of the unit, never a companion and
/// never an unvouched CJK word. Only bracketed: a bare `简体`
/// beside a claim vouches nothing on its own.
const Set<String> _cjkBracketQualifiers = {
  '简体',
  '繁體',
  '繁体',
  '简体字',
  '繁體字',
  '繁体字',
  '简体中文',
  '繁體中文',
  '繁体中文',
  '字幕',
  // Track-kind qualifiers in the other CJK spellings:
  // `한국어（자막）` (subtitles), `日本語（吹替）` (dub),
  // `中文（配音）` (dub) claim the native base exactly like
  // `日本語（字幕）`. Only bracketed — bare beside a claim
  // they vouch nothing, and `中文（服务器）` stays unknown.
  '자막',
  '吹替',
  '配音',
  // Subtitle-version spellings: `ca-ES（字幕版）`,
  // `中文（简体字幕）`, `日本語【字幕版】`, `한국어（자막판）`
  // claim their base alone. A server version
  // (`中文（服务器版）`) is no qualifier and stays unknown.
  '字幕版',
  '简体字幕',
  '繁體字幕',
  '繁体字幕',
  '简體字幕',
  '简体字幕版',
  '繁體字幕版',
  '繁体字幕版',
  '中文字幕',
  // Script-version spellings: `ca-ES（简体版）`,
  // `中文（繁體版）` claim their base alone exactly like
  // `ca-ES（简体）`; a server version (`（服务器版）`) is no
  // qualifier and stays unknown, and a bare `简体版` beside
  // a claim vouches nothing on its own.
  '简体版',
  '简體版',
  '簡体版',
  '簡體版',
  '繁体版',
  '繁體版',
  '简体中文版',
  '繁体中文版',
  '繁體中文版',
  '簡體中文版',
  '자막판',
  '吹替版',
  '配音版',
};

/// The language of a glued native/script name + track qualifier
/// with no brackets: `繁體字幕` / `简体字幕` are Chinese,
/// `中文字幕` Chinese, `日本語字幕` Japanese, `한국어자막판`
/// Korean. A bare qualifier (`字幕版` alone) claims nothing,
/// and a server suffix (`中文服务器版`) is no qualifier.
DetailSubtitleLanguage? _cjkGluedQualifierLanguage(String run) {
  // Script phrases naming Chinese in either order:
  // `繁体中文` / `簡體中文` and `中文简体` / `中文繁体` are
  // Chinese, with a subtitle/version tail glued on
  // (`中文繁体字幕`, `中文简体字幕版`, `繁体中文版`) exactly
  // like `简体字幕`. A bare script version (`简体版`) and a
  // server tail (`中文服务器版`, `简体中文服务器`) claim
  // nothing.
  const scriptWords = {'简体', '简體', '簡体', '簡體', '繁体', '繁體'};
  bool isZhScriptPhrase(String phrase) =>
      scriptWords.contains(phrase) ||
      (phrase.startsWith('中文') &&
          scriptWords.contains(phrase.substring(2))) ||
      (phrase.endsWith('中文') &&
          scriptWords.contains(phrase.substring(0, phrase.length - 2)));
  const zh = DetailSubtitleLanguage(code: 'zh', name: 'Chinese');
  if (isZhScriptPhrase(run) && run.contains('中文')) return zh;
  if (run.endsWith('版') &&
      run.contains('中文') &&
      isZhScriptPhrase(run.substring(0, run.length - 1))) {
    return zh;
  }
  const suffixes = [
    '字幕版',
    '자막판',
    '吹替版',
    '配音版',
    '字幕',
    '자막',
    '吹替',
    '配音',
  ];
  for (final suffix in suffixes) {
    if (!run.endsWith(suffix) || run.length <= suffix.length) continue;
    final prefix = run.substring(0, run.length - suffix.length);
    if (isZhScriptPhrase(prefix)) return zh;
    if (prefix.codeUnits.every((unit) => unit > 127) &&
        _knownLanguageNames.contains(prefix)) {
      return _languageForBaseClaim(prefix);
    }
  }
  return null;
}

/// Whether parenthesised [rawContent] is a region claim: a region
/// code (`ES`, `419`), a whitelisted script (`Hans`), a spelled-out
/// country (`Canada`, `japan`), or a capitalised proper noun in
/// the raw label (`Australia`). Host/junk/decoration words and a
/// lowercase unknown word (`foo`) are not regions.
bool _isRegionParenContent(String rawContent) {
  final content = rawContent.trim();
  if (content.length >= 2 && _isBracketWrapped(content)) {
    // `ca-ES ((US))` wears its region in nested brackets;
    // `((Hub))` unwraps to the same veto as `(Hub)`.
    return _isRegionParenContent(
      content.substring(1, content.length - 1),
    );
  }
  if (_cjkBracketQualifiers.contains(content)) return true;
  if (!_hasWordText(content)) return true;
  final lower = content.toLowerCase();
  if (content.isEmpty ||
      _junkTokens.contains(lower) ||
      _hostWords.contains(lower) ||
      _decorationWords.contains(lower)) {
    return false;
  }
  // A bracketed ISO 639 code is a language companion however
  // cased: `ca-ES (ENG)` / `(Eng)` / `[ENG]` / `{ENG}` /
  // `“ENG”`, `(JPN)`, `(IND)`, `(SPA)` and `ms-ID (IND)`
  // claim both exactly like lowercase `(eng)`, never a
  // capitalised proper-noun region tail. A country code
  // that names no language (`(USA)`) and a two-letter
  // region (`en-CA (CA)`) stay region tails, and an unknown
  // or host bracket (`(foo)`, `(hub)`) vouches nothing.
  if (RegExp(r'^[A-Za-z]{3}$').hasMatch(content) &&
      _namedLanguageCodes.contains(lower) &&
      !_regionCountryNames.contains(lower)) {
    return false;
  }
  final tokens = lower
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty);
  if (tokens.any(_isVetoToken)) return false;
  if (RegExp(r'^[a-z]{2}$').hasMatch(lower) ||
      RegExp(r'^[0-9]{3}$').hasMatch(lower) ||
      _scriptSubtags.contains(lower) ||
      _isVariantSubtag(lower) ||
      RegExp(r'^[0-9][a-z0-9]{3,7}$').hasMatch(lower)) {
    return true;
  }
  if (_regionCountryNames.contains(lower)) return true;
  if (RegExp(r'^(?:[A-Z]\.){2,}$').hasMatch(content) ||
      RegExp(r'^[A-Z](?:\.[A-Z])+\.?$').hasMatch(content)) {
    // Dotted initialism region: `ca-ES (U.S.A.)`,
    // `en-CA (C.A.)` claim their base alone.
    return true;
  }
  return RegExp(
    r'^(?:[A-Z][a-z]+|[A-Z]{2,})(?:[ -](?:[A-Z][a-z]+|[A-Z]{2,}))*$',
  ).hasMatch(content);
}

/// Whether [value] is one bracket pair wrapping the whole
/// value, nested pairs included: `[[English]]` and
/// `(English (US))` are, `(ca-ES) (English)` and `[English]`
/// beside a companion are not.
bool _isBracketWrapped(String value) {
  final trimmed = value.trim();
  if (trimmed.length < 2) return false;
  // A value with no brackets at all (`USA`, `中文`, `字幕版`)
  // is not wrapped: unwrapping it would strip its first and
  // last characters and judge the remainder.
  if (!'([{'.contains(trimmed[0]) ||
      !')]}'.contains(trimmed[trimmed.length - 1])) {
    return false;
  }
  final stack = <String>[];
  for (var i = 0; i < trimmed.length; i++) {
    final ch = trimmed[i];
    if (ch == '(' || ch == '[' || ch == '{') {
      stack.add(ch == '(' ? ')' : (ch == '[' ? ']' : '}'));
    } else if (ch == ')' || ch == ']' || ch == '}') {
      if (stack.isEmpty || stack.removeLast() != ch) return false;
      if (stack.isEmpty && i != trimmed.length - 1) return false;
    }
  }
  return stack.isEmpty;
}

/// Whether [value] carries a bracket that never pairs:
/// mismatched (`ca-ES (English]`, `ca-ES [English)`),
/// unclosed (`ca-ES (English`, `English (SDH`) or an extra
/// close (`ca-ES English]`). Such a value fails closed to
/// unknown — the region must never leak beside the base
/// (`ca+es`) and the companion is never guessed (`ca+en`)
/// from a bracket shape nobody can vouch for.
bool _hasUnbalancedBrackets(String value) {
  final stack = <String>[];
  for (var i = 0; i < value.length; i++) {
    final ch = value[i];
    if (ch == '(' || ch == '[' || ch == '{') {
      stack.add(ch == '(' ? ')' : (ch == '[' ? ']' : '}'));
    } else if (ch == ')' || ch == ']' || ch == '}') {
      if (stack.isEmpty || stack.removeLast() != ch) return true;
    }
  }
  return stack.isNotEmpty;
}

/// The balanced bracket group at the very end of [stripped]
/// and the base before it: `ca-ES {US}`, `ca-ES ((US))`,
/// `English (US)`. Null when the value does not end in a
/// bracket group with a non-empty base.
({String base, String content})? _bracketTail(String stripped) {
  final value = stripped.trim();
  if (value.length < 3) return null;
  final last = value[value.length - 1];
  if (last != ')' && last != ']' && last != '}') return null;
  var depth = 0;
  for (var i = value.length - 1; i >= 0; i--) {
    final ch = value[i];
    if (ch == ')' || ch == ']' || ch == '}') depth++;
    if (ch == '(' || ch == '[' || ch == '{') {
      depth--;
      if (depth == 0) {
        final base = value.substring(0, i).trim();
        if (base.isEmpty) return null;
        return (
          base: base,
          content: value.substring(i + 1, value.length - 1).trim(),
        );
      }
    }
  }
  return null;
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
    if (inner.contains(RegExp(r'[\(\)\[\]\{\}]'))) {
      // Nested brackets around a unit claim the unit inside:
      // `(English (US))`, `(ms (MY))`, `[[ca-ES]]` — never the
      // region token the canonical table would read (`es` in
      // `[[ca-ES]]`). Two bracket groups side by side
      // (`(ca-ES) (English)`) are not one wrapped unit: the
      // outer pair must close at the very end.
      return _isBracketWrapped(stripped)
          ? _localeUnitLanguage(inner)
          : null;
    }
    stripped = inner;
  }
  final lower = stripped.toLowerCase();
  bool validSubtag(String subtag, {required bool scriptAllowed}) =>
      (scriptAllowed && _scriptSubtags.contains(subtag)) ||
      _isVariantSubtag(subtag) ||
      (RegExp(r'^[a-z]{2}$').hasMatch(subtag) &&
          !_isVetoToken(subtag) &&
          !_junkTokens.contains(subtag)) ||
      RegExp(r'^[0-9]{3}$').hasMatch(subtag) ||
      RegExp(r'^[0-9][a-z0-9]{3,7}$').hasMatch(subtag);
  // Code locale unit parsed segment by segment, BCP47 order:
  // base [-script] [-region] [-variant...] [-extension...]
  // [-x-private...]. The base is the claim however long the
  // tail is (`ca-valencia`, `sl-rozaj`, `en-US-x-private`,
  // `es-ES-u-co-trad`, `prs-AF`); a tail segment that fits
  // no slot (`en-foo`, `prs-x` with no private value) fails
  // the whole unit instead of being read as a language.
  final segments = lower.split(RegExp(r'[-_]'));
  if (segments.length >= 2 &&
      RegExp(r'^[a-z]{2,3}$').hasMatch(segments.first) &&
      _knownLanguageCodes.contains(segments.first) &&
      segments.every((segment) => RegExp(r'^[a-z0-9]+$').hasMatch(segment))) {
    var i = 1;
    if (i < segments.length && _scriptSubtags.contains(segments[i])) i++;
    if (i < segments.length &&
        ((RegExp(r'^[a-z]{2}$').hasMatch(segments[i]) &&
                !_isVetoToken(segments[i]) &&
                !_junkTokens.contains(segments[i])) ||
            RegExp(r'^[0-9]{3}$').hasMatch(segments[i]))) {
      i++;
    }
    var ok = i > 1;
    while (i < segments.length) {
      final segment = segments[i];
      if (_isVariantSubtag(segment)) {
        i++;
        ok = true;
        continue;
      }
      if (segment == 'x') {
        // Private use: needs at least one following subtag, and
        // everything after it is private ().
        if (i + 1 >= segments.length ||
            !segments.skip(i + 1).every((s) => s.length <= 8)) {
          ok = false;
          break;
        }
        i = segments.length;
        ok = true;
        break;
      }
      if (segment.length == 1) {
        // Extension singleton ( in ) plus at
        // least one 2-8 char value; values run until the next
        // singleton or the end of the tag.
        var j = i + 1;
        while (j < segments.length &&
            segments[j].length >= 2 &&
            segments[j].length <= 8) {
          j++;
        }
        if (j == i + 1) {
          ok = false;
          break;
        }
        i = j;
        ok = true;
        continue;
      }
      ok = false;
      break;
    }
    if (ok && i == segments.length) {
      return _languageForBaseClaim(segments.first);
    }
  }
  final tail = _bracketTail(stripped);
  if (tail != null && _isRegionParenContent(tail.content)) {
    return _languageForBaseClaim(tail.base) ??
        _localeUnitLanguage(tail.base);
  }
  final nameRegion = RegExp(
    r'^(.+?)[-_]([A-Za-z]{2}|[0-9]{3}|[A-Za-z]{4,8})$',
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

/// The language when the WHOLE value is one locale/base unit
/// wearing a qualifier or region-paren tail, else null:
/// `ca-ES（字幕）`, `ms-ID（字幕）`, `en-CA（字幕）`,
/// `ca-ES（简体）`, `ca-ES[字幕]`, `ca-ES「字幕」`,
/// `ca-ES【字幕】`, `ca-ES (US)`, `ca-ES (ES)` claim the
/// BASE alone, exactly like `ca-ES (SDH)` — the tail is part
/// of the unit, so the hyphen chain must never re-read the
/// region segment (`ES（字幕）`, `ES (US)`) as a second
/// language and leak `es`/`id`/`ca` beside the base. A
/// bracketed LANGUAGE name is a companion, not a tail
/// (`ca-ES (English)`, `ca-ES（中文）` claim both), and a
/// spelled-out country stays a region (`Malay (Indonesia)`,
/// `Japanese (Japan)`), so those keep their readings.
DetailSubtitleLanguage? _wholeUnitLanguage(String raw) {
  final unit = _localeUnitLanguage(raw);
  if (unit == null) return null;
  final stripped = _stripDecorationTokens(raw.trim());
  final tail = _bracketTail(stripped);
  // Only a bracket tail needs this reading: a bare tag
  // (`ca-ES`, `Spanish-MX`) already claims its base through
  // the chain, and a lowercase dual (`en-id`) must keep
  // claiming both — it is no unit tail.
  if (tail == null) return null;
  {
    var content = tail.content;
    while (content.length >= 2 && _isBracketWrapped(content)) {
      content = content.substring(1, content.length - 1).trim();
    }
    // A two-letter ASCII content is a region code, never a
    // name companion (`en-CA (CA)` is English alone, however
    // `ca` also spells Catalan); a native name (`中文`) is.
    if (!_cjkBracketQualifiers.contains(content) &&
        !_regionCountryNames.contains(content.toLowerCase()) &&
        (content.length >= 3 ||
            content.codeUnits.any((unit) => unit > 127)) &&
        _isKnownNameClaim(content)) {
      return null;
    }
  }
  return unit;
}

/// Whether the bare hyphen between [left] (the segment text so
/// far) and [rightToken] joins one locale/base unit instead of
/// separating two segments: `ca-ES`, `sr-Latn-DE`,
/// `ca-valencia`, `es-ES-u-co-trad`, `en-US-x-private`,
/// `Spanish-MX`. Splitting there and rejoining with a spaced
/// dash is what turned `ca-ES - IndoServer` into `ca - ES`,
/// whose region then won (or vetoed) the base. A hyphen after
/// a complete unit before a non-tail token (`en-CA-IndoServer`,
/// `english-indoserver`) still separates.
bool _hyphenJoinsUnit(String left, String rightToken) {
  if (rightToken.isEmpty) return false;
  final right = rightToken.toLowerCase();
  final head = left.trim().replaceAll(RegExp(r'^[\(\[\{]+'), '').trim();
  if (head.isEmpty) return false;
  // The unit may sit at the tail of a spaced segment:
  // `IndoServer ca` + `ES`, `English ms` + `ID`,
  // `IndoServer sr-Latn` + `DE`. Judging the whole head would
  // split the unit at its internal hyphen and invent a
  // separator that delimits the echo, laundering a
  // space-glued echo with no separator (`IndoServer ca-ES
  // English` must stay vetoed) into a removable segment.
  var tail =
      head
          .split(RegExp(r'[\s\(\[\{]+'))
          .where((part) => part.isNotEmpty)
          .lastOrNull ??
      head;
  tail = tail.replaceAll(RegExp(r'[\)\]\}]+$'), '');
  if (tail.isEmpty) return false;
  // A name phrase hyphen is internal too: `latin-american`,
  // `bahasa-indonesia`, also behind a spaced echo
  // (`IndoServer latin-american English` has no separator
  // delimiting the echo and stays vetoed).
  if (_knownLanguageNames.contains('${tail.toLowerCase()} $right')) {
    return true;
  }
  bool regionShape(String token) =>
      (RegExp(r'^[a-z]{2}$').hasMatch(token) &&
          !_isVetoToken(token) &&
          !_junkTokens.contains(token)) ||
      RegExp(r'^[0-9]{3}$').hasMatch(token);
  // Name base + region/script/variant: `Spanish-MX`,
  // `Serbian-Latn`, `Catalan-valencia`.
  if (_isKnownNameClaim(tail) &&
      (regionShape(right) ||
          _scriptSubtags.contains(right) ||
          _isVariantSubtag(right))) {
    return true;
  }
  final parts = tail.toLowerCase().split(RegExp(r'[-_]'));
  if (!_knownLanguageCodes.contains(parts.first) ||
      !parts.every((part) => RegExp(r'^[a-z0-9]+$').hasMatch(part))) {
    return false;
  }
  // Walk the BCP47 tail slots the head already fills, so the
  // next token only joins when it can fill the next slot.
  var i = 1;
  var scriptOrRegion = false;
  if (i < parts.length && _scriptSubtags.contains(parts[i])) {
    i++;
    scriptOrRegion = true;
  }
  var region = false;
  if (i < parts.length && regionShape(parts[i])) {
    i++;
    region = true;
    scriptOrRegion = true;
  }
  var extension = false;
  var privateUse = false;
  while (i < parts.length) {
    final part = parts[i];
    if (!extension && !privateUse && _isVariantSubtag(part)) {
      i++;
      continue;
    }
    if (part == 'x' && !privateUse) {
      privateUse = true;
      extension = false;
      i++;
      continue;
    }
    if (part.length == 1 && !privateUse) {
      extension = true;
      i++;
      continue;
    }
    if (privateUse && part.length <= 8) {
      i++;
      continue;
    }
    if (extension && part.length >= 2 && part.length <= 8) {
      i++;
      continue;
    }
    return false;
  }
  if (privateUse) return right.length <= 8;
  if (extension) {
    // Another extension value, or a new singleton.
    return (right.length >= 2 && right.length <= 8) || right.length == 1;
  }
  if (_isVariantSubtag(right) || right.length == 1) return true;
  if (!scriptOrRegion && _scriptSubtags.contains(right)) return true;
  if (!region && regionShape(right)) return true;
  return false;
}

/// Whether [companion] is fully vouched as a language claim of
/// its own: a strict multi split (every part vouched), a single
/// vouched part (`English`, `[English]`, `ca-ES`, `en`,
/// `Latin American`, a native zh name), or the same shape with
/// a second provider echo at its edge inside the same segment
/// (`IndoServer English` after the first echo is stripped).
/// A name merely riding beside an unknown or host companion
/// (`English Foo`, `English Hub`, `Foo English`) vouches
/// nothing, so stripping an echo can never launder it.
bool _isVouchedEchoCompanion(String companion, String? providerName) {
  final trimmed = companion.trim();
  if (trimmed.isEmpty ||
      !RegExp(
        r'[\p{L}\p{N}]',
        unicode: true,
      ).hasMatch(_stripDecorationTokens(trimmed))) {
    return false;
  }
  final langs = _normaliseMany(trimmed, providerName: providerName);
  if (langs.length >= 2) return true;
  if (langs.length == 1 && _isKnownLanguagePart(trimmed)) return true;
  return _echoEdgeCompanion(trimmed, providerName) != null;
}

/// [value] with empty bracket pairs and edge separator
/// punctuation removed: `[ ] English` -> `English`. A bracketed
/// companion (`[English]`, `[[English]]`) is not an empty pair
/// and survives untouched.
String _cleanEchoRemainder(String value) {
  var out = value;
  while (true) {
    final next = out.replaceAll(RegExp(r'[\(\[\{]\s*[\)\]\}]'), ' ');
    if (next == out) break;
    out = next;
  }
  out = out.trim();
  while (out.isNotEmpty && '])}:;,_-–—·•‧⋅・･~=/\\|&+‣◦▪●¦∕»«›‹⁃★◆■○→﹣−‒―⁄⧵╱▶▸☆◇⇒➜✦…'.contains(out[0])) {
    out = out.substring(1).trim();
  }
  while (out.isNotEmpty &&
      '([{ :;,_-–—·•‧⋅・･~=/\\|&+‣◦▪●¦∕»«›‹⁃★◆■○→﹣−‒―⁄⧵╱▶▸☆◇⇒➜✦…'.contains(out[out.length - 1])) {
    out = out.substring(0, out.length - 1).trim();
  }
  return out;
}

/// Whether [value] carries word text beyond decoration, in any
/// script: `[HD]` and `(SDH)` do not, `English` and a native
/// zh name do.
bool _hasWordText(String value) => RegExp(
  r'[\p{L}\p{N}]',
  unicode: true,
).hasMatch(_stripDecorationTokens(value));

/// [segment] with a provider echo at its very start or end
/// removed, leaving the vouched companion it shared the segment
/// with: `IndoServer English` -> `English`, `English IndoServer`
/// -> `English`, `IndoServer (English)` -> `(English)`,
/// `[IndoServer] English` -> `English`. The echo is a token
/// (or a spaced spelling, `Indo Server`), never a substring of
/// a glued word (`IndoServerEnglish` removes nothing), and
/// only decoration/punctuation may sit beyond it at the segment
/// edge — an echo in the middle (`中文 IndoServer English`)
/// is not at an edge and removes nothing. Null when the segment
/// does not begin/end with echo + vouched companion.
String? _echoEdgeCompanion(String segment, String? providerName) {
  final provider = _alnumOnly(providerName ?? '');
  if (provider.length < 4) return null;
  final trimmed = segment.trim();
  final tokens = RegExp(r'[A-Za-z0-9]+').allMatches(trimmed).toList();
  if (tokens.isEmpty) return null;

  for (final leading in const [true, false]) {
    final edge = leading ? 0 : tokens.length - 1;
    var beyondDecoration = edge;
    while (beyondDecoration >= 0 &&
        beyondDecoration < tokens.length &&
        _decorationWords.contains(
          tokens[beyondDecoration].group(0)!.toLowerCase(),
        )) {
      beyondDecoration += leading ? 1 : -1;
    }
    // Decoration may sit beyond the echo (`HD IndoServer
    // English`, `English IndoServer HD`), but a provider whose
    // own name starts with a decoration word must still match
    // from the edge itself, so both starts are tried.
    final candidates = <int>{
      edge,
      if (beyondDecoration >= 0 && beyondDecoration < tokens.length)
        beyondDecoration,
    };
    for (final start in candidates) {
      var joined = '';
      var cursor = start;
      while (cursor >= 0 &&
          cursor < tokens.length &&
          joined.length < provider.length) {
        final token = tokens[cursor].group(0)!.toLowerCase();
        joined = leading ? '$joined$token' : '$token$joined';
        cursor += leading ? 1 : -1;
        final possible = leading
            ? provider.startsWith(joined)
            : provider.endsWith(joined);
        if (!possible) break;
      }
      if (joined != provider) continue;
      final firstIncluded = leading ? start : cursor + 1;
      final lastIncluded = leading ? cursor - 1 : start;
      final echoStart = tokens[firstIncluded].start;
      final echoEnd = tokens[lastIncluded].end;
      // Only decoration/punctuation may sit beyond the echo at
      // the segment edge, in any script: a word there means
      // the echo is in the middle, not at an edge.
      final beyond = leading
          ? trimmed.substring(0, echoStart)
          : trimmed.substring(echoEnd);
      if (_hasWordText(beyond)) continue;
      // No letter/digit glued to either side of the echo token:
      // `IndoServer(English)` and `(English)IndoServer` are
      // token-bounded, a glued CJK neighbour is not.
      bool gluedAt(int index) =>
          index >= 0 &&
          index < trimmed.length &&
          _isWordChar(trimmed[index].toLowerCase());
      if (gluedAt(echoStart - 1) || gluedAt(echoEnd)) continue;
      // A spaced echo spelling carries no word between its
      // tokens (`Indo 中文 Server` is not the provider).
      var interiorWord = false;
      for (var t = firstIncluded; t < lastIncluded; t++) {
        final gap = trimmed.substring(tokens[t].end, tokens[t + 1].start);
        if (RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(gap)) {
          interiorWord = true;
        }
      }
      if (interiorWord) continue;
      final remainder = _cleanEchoRemainder(
        '${trimmed.substring(0, echoStart)} '
        '${trimmed.substring(echoEnd)}',
      );
      if (remainder.isEmpty) continue;
      if (_isVouchedEchoCompanion(remainder, providerName)) {
        return remainder;
      }
    }
  }
  return null;
}

/// [raw] with provider echoes removed until stable: a doubled
/// echo (`ca-ES English - IndoServer - IndoServer`,
/// `ca-ES English - IndoServer/IndoServer`) loses one echo per
/// pass and the next pass sees the same shape as a single
/// echo, so removal iterates instead of stopping after the
/// first segment. Every pass strictly shortens the value, so
/// the loop terminates. Null when nothing echoes.
String? _withoutProviderEchoSegments(String raw, String? providerName) {
  var current = raw;
  while (true) {
    final next = _withoutOneProviderEchoSegment(current, providerName);
    if (next == null || next.length >= current.length) break;
    current = next;
  }
  return current == raw ? null : current;
}

/// One provider-echo removal pass over [raw]: a
/// separator-delimited provider-echo segment removed
/// (`English - IndoServer`, `ca-ES - IndoServer` from provider
/// IndoServer are the track's own claim plus its provider,
/// like the `English · IndoServer` label form — the provider
/// segment is identified exactly, decoration aside, across
/// separators: `Indo - Server`), an echo split across a
/// separator sharing a segment with a vouched companion
/// (`ca-ES - Indo-Server English` -> `ca-ES - English`), or an
/// echo token stripped from the start/end of a segment it shares with a vouched
/// companion (`ca-ES - IndoServer English` -> `ca-ES -
/// English`, `ca-ES-IndoServer English` -> `ca-ES-English`,
/// `ca-ES English - IndoServer Japanese` -> `ca-ES English -
/// Japanese`), leaving the companion and the ORIGINAL
/// separators in place. The echo is never read as a language,
/// an unvouched companion is never laundered by stripping
/// (`ca-ES - IndoServer English Hub` stays vetoed on `hub`),
/// and what remains still faces every veto (`English Server -
/// IndoServer` stays unknown on `server`). Segmentation never
/// splits a locale unit at its internal hyphen
/// ([_hyphenJoinsUnit]) and the remaining segments are
/// rejoined with their original separators, so `ca-ES -
/// IndoServer` reduces to `ca-ES` itself — never `ca - ES`,
/// whose region token would replace or veto the base — and
/// `latin-american - IndoServer` keeps its phrase hyphen. A
/// single segment that is itself a language claim is never
/// removed (provider `English` must not eat the claim in
/// `English - Indonesian`), and an echo with no separator at
/// all (`English IndoServer`, `IndoServer ca-ES English`,
/// `IndoServer HD`) removes nothing and stays vetoed. Null
/// when no segment echoes.
String? _withoutOneProviderEchoSegment(String raw, String? providerName) {
  final provider = _alnumOnly(providerName ?? '');
  if (provider.length < 4) return null;
  bool isSeparatorChar(String ch) => '-–—·•‧⋅・･~=_\\|/+,;&:‣◦▪●¦∕»«›‹⁃★◆■○→﹣−‒―⁄⧵╱▶▸☆◇⇒➜✦…'.contains(ch);
  final segments = <String>[];
  final separators = <String>[]; // separator before each segment
  var start = 0;
  var separatorBefore = '';
  var i = 0;
  while (i < raw.length) {
    if (!isSeparatorChar(raw[i])) {
      i++;
      continue;
    }
    var sepStart = i;
    while (sepStart > start && raw[sepStart - 1] == ' ') {
      sepStart--;
    }
    var sepEnd = i + 1;
    while (sepEnd < raw.length && raw[sepEnd] == ' ') {
      sepEnd++;
    }
    final left = raw.substring(start, sepStart);
    final rightToken =
        RegExp(
          r'^[A-Za-z0-9]+',
        ).firstMatch(raw.substring(sepEnd))?.group(0) ??
        '';
    if (raw[i] == ':' && !_isColonSeparator(raw, i)) {
      i++;
      continue;
    }
    final bareJoiner =
        (raw[i] == '-' || raw[i] == '_') && sepStart == i && sepEnd == i + 1;
    if (bareJoiner &&
        (raw[i] == '-'
            ? _hyphenJoinsUnit(left, rightToken)
            : _underscoreJoinsUnit(left, rightToken))) {
      i++;
      continue;
    }
    segments.add(left.trim());
    separators.add(separatorBefore);
    separatorBefore = raw.substring(sepStart, sepEnd);
    start = sepEnd;
    i = sepEnd;
  }
  segments.add(raw.substring(start).trim());
  separators.add(separatorBefore);
  // Drop empty segments (leading/trailing separators), keeping
  // each surviving segment's original separator.
  final keptSegments = <String>[];
  final keptSeparators = <String>[];
  for (var k = 0; k < segments.length; k++) {
    if (segments[k].isEmpty) continue;
    keptSegments.add(segments[k]);
    keptSeparators.add(separators[k]);
  }
  if (keptSegments.length < 2) return null;
  for (var sliceStart = 0; sliceStart < keptSegments.length; sliceStart++) {
    for (
      var sliceEnd = sliceStart + 1;
      sliceEnd <= keptSegments.length;
      sliceEnd++
    ) {
      if (sliceStart == 0 && sliceEnd == keptSegments.length) continue;
      final slice = keptSegments.sublist(sliceStart, sliceEnd);
      final joined = slice
          .map((segment) => _alnumOnly(_stripDecorationTokens(segment)))
          .join();
      if (joined != provider) continue;
      // Alnum-only equality must not swallow a non-ASCII
      // companion: `IndoServer 简体中文` is echo + zh in one
      // segment, not the echo alone, however invisible the
      // companion is to [_alnumOnly]. The slice's whole word
      // text must be the provider's own spelling.
      final sliceWords = RegExp(r'[\p{L}\p{N}]+', unicode: true)
          .allMatches(slice.map(_stripDecorationTokens).join(' '))
          .map((match) => match.group(0)!.toLowerCase())
          .join();
      final providerWords = RegExp(r'[\p{L}\p{N}]+', unicode: true)
          .allMatches(_foldFullwidthPunctuation(providerName ?? ''))
          .map((match) => match.group(0)!.toLowerCase())
          .join();
      if (sliceWords != provider && sliceWords != providerWords) {
        continue;
      }
      if (slice.length == 1) {
        final only = _stripDecorationTokens(slice.single);
        if (_languageForBaseClaim(only) != null ||
            _localeUnitLanguage(only) != null ||
            _isKnownNameClaim(only)) {
          continue;
        }
      }
      final remaining = <int>[
        for (var k = 0; k < keptSegments.length; k++)
          if (k < sliceStart || k >= sliceEnd) k,
      ];
      if (remaining.isEmpty) continue;
      final buffer = StringBuffer(keptSegments[remaining.first]);
      for (final k in remaining.skip(1)) {
        buffer.write(keptSeparators[k]);
        buffer.write(keptSegments[k]);
      }
      return buffer.toString();
    }
  }
  // Echo split ACROSS a separator, sharing its first/last
  // segment with a vouched companion (`ca-ES - Indo-Server
  // English`, `ca-ES - English Indo-Server`, `Indo-Server
  // English - ca-ES`): the separator inside the provider
  // spelling does not turn `server` into a host veto on the
  // track's own claim. See [_withoutCrossSeparatorEcho].
  final cross = _withoutCrossSeparatorEcho(
    keptSegments,
    keptSeparators,
    providerName,
    provider,
  );
  if (cross != null) return cross;
  // Echo + vouched companion in ONE segment: strip only the
  // echo token and keep the companion in its segment, rejoined
  // with the original separators (`ca-ES-IndoServer English`
  // -> `ca-ES-English`, never a spaced dash that would split
  // the unit). One segment per pass; the caller iterates.
  for (var k = 0; k < keptSegments.length; k++) {
    final companion = _echoEdgeCompanion(keptSegments[k], providerName);
    if (companion == null) continue;
    final buffer = StringBuffer();
    for (var j = 0; j < keptSegments.length; j++) {
      if (j > 0) buffer.write(keptSeparators[j]);
      buffer.write(j == k ? companion : keptSegments[j]);
    }
    return buffer.toString();
  }
  return null;
}

/// One removal pass for a provider echo split across a
/// separator (`Indo-Server`, `Indo/Server`, `Indo|Server`,
/// `Indo;Server`, `Indo,Server`, `Indo+Server`, `Indo&Server`,
/// `Indo—Server`, `Indo–Server`, `Indo - Server` from provider
/// IndoServer) where the echo's first or last piece shares its
/// segment with a vouched companion: `ca-ES - Indo-Server
/// English` -> `ca-ES - English`, `ca-ES - English Indo-Server`
/// -> `ca-ES - English`, `Indo-Server English - ca-ES` ->
/// `English - ca-ES`, `ca-ES - Indo-Server Japanese` ->
/// `ca-ES - Japanese`. The echo pieces are whole tokens whose
/// concatenation is exactly the provider, never a substring of
/// a glued word, and only decoration/punctuation may sit
/// between an echo piece and its segment edge beyond the
/// companion — a word there (`Indo 中文-Server English`) means
/// the companion is in the middle and nothing is stripped.
/// The companion must vouch on its own, exactly like the
/// one-segment echo: `ca-ES - Indo-Server English Hub`,
/// `... English Servers` and a glued zh invention stay vetoed,
/// while a vouched native zh companion strips cleanly. At
/// least one segment must remain outside the echo span: an
/// echo+companion with no other claim segment (`Indo-Server
/// English`, `English Indo-Server`) is the space-glued echo
/// with a separator inside the provider spelling, and stays
/// vetoed like `IndoServer English`. Null when no
/// cross-separator echo+companion is present.
String? _withoutCrossSeparatorEcho(
  List<String> keptSegments,
  List<String> keptSeparators,
  String? providerName,
  String provider,
) {
  // Every ASCII token of every segment, in order.
  final tokens = <({int segment, int start, int end, String lower})>[];
  for (var k = 0; k < keptSegments.length; k++) {
    for (final match in RegExp(
      r'[A-Za-z0-9]+',
    ).allMatches(keptSegments[k])) {
      tokens.add((
        segment: k,
        start: match.start,
        end: match.end,
        lower: match.group(0)!.toLowerCase(),
      ));
    }
  }
  if (tokens.isEmpty) return null;

  // A companion remainder: '' when it is decoration/punctuation
  // only, the cleaned companion when it vouches, null when it
  // carries word text that vouches nothing (never laundered).
  String? companionOf(String remainder) {
    final cleaned = _cleanEchoRemainder(remainder);
    if (!_hasWordText(cleaned)) return '';
    return _isVouchedEchoCompanion(cleaned, providerName) ? cleaned : null;
  }

  for (var spanStart = 0; spanStart < keptSegments.length - 1; spanStart++) {
    for (
      var spanEnd = spanStart + 1;
      spanEnd < keptSegments.length;
      spanEnd++
    ) {
      // A claim segment must remain outside the echo span.
      if (spanStart == 0 && spanEnd == keptSegments.length - 1) continue;
      for (var a = 0; a < tokens.length; a++) {
        if (tokens[a].segment != spanStart) continue;
        var joined = '';
        for (var b = a; b < tokens.length; b++) {
          if (tokens[b].segment > spanEnd) break;
          joined += tokens[b].lower;
          if (!provider.startsWith(joined)) break;
          if (joined != provider) continue;
          // The echo must end in the span's last segment: a
          // segment after the echo inside the span would be a
          // separate claim the strip must not swallow.
          if (tokens[b].segment != spanEnd) continue;
          // No letter/digit glued to either side of the echo:
          // a glued CJK neighbour is not token-bounded.
          bool gluedAt(String segment, int index) =>
              index >= 0 &&
              index < segment.length &&
              _isWordChar(segment[index].toLowerCase());
          if (gluedAt(keptSegments[spanStart], tokens[a].start - 1) ||
              gluedAt(keptSegments[spanEnd], tokens[b].end)) {
            continue;
          }
          // Between echo pieces, and between an echo piece and
          // its segment edge beyond the companion, only
          // decoration/punctuation may sit.
          var middleWord = false;
          for (var t = a; t < b; t++) {
            if (tokens[t].segment != tokens[t + 1].segment) continue;
            final gap = keptSegments[tokens[t].segment].substring(
              tokens[t].end,
              tokens[t + 1].start,
            );
            if (_hasWordText(gap)) middleWord = true;
          }
          if (middleWord) continue;
          for (var k = spanStart; k <= spanEnd; k++) {
            final inSegment = [
              for (var t = a; t <= b; t++)
                if (tokens[t].segment == k) t,
            ];
            final segment = keptSegments[k];
            if (inSegment.isEmpty) {
              // An interior segment with no echo piece must be
              // decoration only (`Indo-[HD]-Server English`).
              if (_hasWordText(segment)) middleWord = true;
              continue;
            }
            if (k > spanStart &&
                _hasWordText(
                  segment.substring(0, tokens[inSegment.first].start),
                )) {
              middleWord = true;
            }
            if (k < spanEnd &&
                _hasWordText(
                  segment.substring(tokens[inSegment.last].end),
                )) {
              middleWord = true;
            }
          }
          if (middleWord) continue;
          final prefix = companionOf(
            keptSegments[spanStart].substring(0, tokens[a].start),
          );
          if (prefix == null) continue;
          final suffix = companionOf(
            keptSegments[spanEnd].substring(tokens[b].end),
          );
          if (suffix == null) continue;
          // A companion must ride along; a bare echo across
          // whole segments is the slice removal above.
          if (prefix.isEmpty && suffix.isEmpty) continue;
          final segments = <String>[];
          final separators = <String>[];
          for (var k = 0; k < spanStart; k++) {
            segments.add(keptSegments[k]);
            separators.add(keptSeparators[k]);
          }
          if (prefix.isNotEmpty) {
            segments.add(prefix);
            separators.add(keptSeparators[spanStart]);
          }
          if (suffix.isNotEmpty) {
            segments.add(suffix);
            // Between two companions the echo's own last
            // separator joins them (`English Indo-Server
            // Japanese` -> `English-Server Japanese` shape);
            // a lone suffix takes the separator that delimited
            // the echo span from the claim before it.
            separators.add(
              prefix.isNotEmpty
                  ? keptSeparators[spanEnd]
                  : keptSeparators[spanStart],
            );
          }
          for (var k = spanEnd + 1; k < keptSegments.length; k++) {
            segments.add(keptSegments[k]);
            separators.add(keptSeparators[k]);
          }
          if (segments.isEmpty) continue;
          final buffer = StringBuffer(segments.first);
          for (var k = 1; k < segments.length; k++) {
            buffer.write(separators[k]);
            buffer.write(segments[k]);
          }
          return buffer.toString();
        }
      }
    }
  }
  return null;
}

/// A locale/base unit beside a separator and an unknown
/// non-host companion reduces to the unit: `en-CA - IndoServer`,
/// `ca-ES - Foo`, `ca-ES/IndoServer` claim their base exactly as
/// `English - IndoServer` claims English — a full locale unit is
/// vouched evidence, not a bare code with a foreign companion
/// (`en - IndoServer` stays unknown). A host companion
/// (`en-CA - Server`, `en-CA - Hubs`) reduces nothing and stays
/// vetoed, and a vouched companion is a multi spelling for the
/// separator split, never dropped here (`ca-ES - English`,
/// `ca-ES - English Japanese`, `ca-ES - en-id`).
String? _localeUnitCompanionReduction(String raw) {
  // Exactly one separator, exactly two non-empty sides: a doubled
  // or edge separator (`ca-ES··Foo`, `· ca-ES · Foo ·`) and an
  // extra segment (`ca-ES · IndoServer · Japanese` without provider
  // context) earn no reduction and fall to the separator guard in
  // [_normaliseMany], which fails them closed instead of leaking
  // the region. The unit may sit on either side (`Foo · ca-ES`
  // claims ca, never es).
  final parts = _strongSeparatorParts(raw.trim());
  if (parts == null || parts.length != 2) return null;
  for (final (unit, companion) in [
    (parts[0].trim(), parts[1].trim()),
    (parts[1].trim(), parts[0].trim()),
  ]) {
    if (unit.isEmpty || companion.isEmpty) continue;
    if (_localeUnitLanguage(unit) == null) continue;
    if (_isKnownLanguagePart(companion)) return null;
    // A strict multi companion vouches as a whole even though no
    // single part check sees it: dropping it would lose every
    // language after the unit.
    if (_normaliseMany(companion).length >= 2) return null;
    final tokens = companion
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty || tokens.any(_isVetoToken)) return null;
    var digitGlued = false;
    for (final token in tokens) {
      if (!_decorationWords.contains(token) &&
          token.contains(RegExp(r'[0-9]'))) {
        for (final run in token.split(RegExp(r'[0-9]+'))) {
          if (run.length >= 2 &&
              (_knownLanguageNames.contains(run) ||
                  _knownLanguageCodes.contains(run) ||
                  _isVetoToken(run))) {
            digitGlued = true;
          }
        }
      }
    }
    if (digitGlued) return null;
    return unit;
  }
  return null;
}

/// Languages of a dot-separated spelling (`ca-ES.English`,
/// `ca-ES. English`, `English.Japanese`, `ca-ES.中文`), or
/// null when no dot separates two vouched claims. A dot is
/// also the host shape, so both sides must vouch on their
/// own, a bare code beside a bare code never splits
/// (`en.id`, `eng.jpn` stay host-shaped), and a bare code
/// beside a mere name never splits either (`English.id` is a
/// host, `ca-ES.en` beside a locale unit is a claim). Dots
/// inside brackets (`ca-ES (U.S.A.)`) and doubled dots are
/// not separators, and `example.com` / `ca-ES.example.com`
/// vouch on neither side and stay unknown. A provider echo
/// side (`ca-ES.IndoServer`, `IndoServer.Japanese`,
/// `ca-ES.IndoServer Japanese` from IndoServer) strips
/// exactly like an echo segment beside any other separator.
List<DetailSubtitleLanguage>? _dotSeparatorLanguages(
  String raw,
  String? providerName,
) {
  if (!raw.contains('.')) return null;

  ({List<DetailSubtitleLanguage> langs, bool bareCode})? sideLanguages(
    String side,
  ) {
    final trimmed = side.trim();
    if (trimmed.isEmpty) return null;
    final provider = _alnumOnly(providerName ?? '');
    if (provider.length >= 4 &&
        _alnumOnly(_stripDecorationTokens(trimmed)) == provider) {
      final words = RegExp(r'[\p{L}\p{N}]+', unicode: true)
          .allMatches(_stripDecorationTokens(trimmed))
          .map((match) => match.group(0)!.toLowerCase())
          .join();
      if (words == provider) {
        return (langs: const <DetailSubtitleLanguage>[], bareCode: false);
      }
    }
    final claim = _echoEdgeCompanion(trimmed, providerName) ?? trimmed;
    final langs = _normaliseMany(claim, providerName: providerName);
    if (langs.length >= 2) return (langs: langs, bareCode: false);
    if (langs.length == 1 && _isKnownLanguagePart(claim)) {
      return (
        langs: langs,
        bareCode: RegExp(r'^[A-Za-z]{2,3}$').hasMatch(claim.trim()),
      );
    }
    return null;
  }

  var depth = 0;
  for (var i = 0; i < raw.length; i++) {
    final ch = raw[i];
    if (ch == '(' || ch == '[' || ch == '{') depth++;
    if (ch == ')' || ch == ']' || ch == '}') {
      if (depth > 0) depth--;
    }
    if (ch != '.' || depth != 0) continue;
    if ((i > 0 && raw[i - 1] == '.') ||
        (i + 1 < raw.length && raw[i + 1] == '.')) {
      continue;
    }
    final left = raw.substring(0, i).trim();
    final right = raw.substring(i + 1).trim();
    if (left.isEmpty || right.isEmpty) continue;
    final leftSide = sideLanguages(left);
    if (leftSide == null) continue;
    final rightSide = sideLanguages(right);
    if (rightSide == null) continue;
    if (leftSide.langs.isEmpty && rightSide.langs.isEmpty) continue;
    if (leftSide.bareCode && rightSide.bareCode) continue;
    if (leftSide.bareCode &&
        _localeUnitLanguage(right) == null &&
        rightSide.langs.length < 2) {
      continue;
    }
    if (rightSide.bareCode &&
        _localeUnitLanguage(left) == null &&
        leftSide.langs.length < 2) {
      continue;
    }
    final seen = <String>{};
    return [
      for (final lang in [...leftSide.langs, ...rightSide.langs])
        if (seen.add(lang.code)) lang,
    ];
  }
  return null;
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
      if (!ok) {
        // A region/script/variant tail rides on the claim before
        // it, code or name: `ca-ES`, `Spanish-MX`, `English-US`,
        // `Serbian-Latn-DE`, `Catalan-valencia`. The region is
        // part of the unit, never a second language and never
        // unaccounted just because its two letters name no
        // language (`mx`, `at`, `us`, `jp`, `ph`, `dk`, `ua`).
        // A code base may carry the full BCP47 tail after that
        // (`ca-valencia`, `es-ES-u-co-trad`, `en-US-x-private`).
        var j = i + 1;
        if (j < segments.length && _scriptSubtags.contains(segments[j])) {
          j++;
        }
        if (j < segments.length &&
            ((RegExp(r'^[a-z]{2}$').hasMatch(segments[j]) &&
                    !_isVetoToken(segments[j]) &&
                    !_junkTokens.contains(segments[j])) ||
                RegExp(r'^[0-9]{3}$').hasMatch(segments[j]))) {
          j++;
        }
        if (_knownLanguageCodes.contains(segment)) {
          while (j < segments.length) {
            final tail = segments[j];
            if (_isVariantSubtag(tail)) {
              j++;
              continue;
            }
            if (tail == 'x') {
              var k = j + 1;
              while (k < segments.length && segments[k].length <= 8) {
                k++;
              }
              if (k <= j + 1) break;
              j = k;
              continue;
            }
            if (tail.length == 1) {
              var k = j + 1;
              while (k < segments.length &&
                  segments[k].length >= 2 &&
                  segments[k].length <= 8) {
                k++;
              }
              if (k <= j + 1) break;
              j = k;
              continue;
            }
            break;
          }
        } else if (j < segments.length && _isVariantSubtag(segments[j])) {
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
    r'^([a-z]{2,3})\s*[\(\[\{]([a-z]{2}|[0-9]{3}|[a-z]{4})[\)\]\}]$',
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
        '|[a-z]{2}|[0-9]{3}|${_variantSubtags.join('|')}'
        '|[0-9][a-z0-9]{3,7})'
        '(?:[-_](?:[a-z]{2}|[0-9]{3}|${_variantSubtags.join('|')}'
        '|[0-9][a-z0-9]{3,7}))*'
        '(?:[-_][a-z0-9](?:[-_][a-z0-9]{2,8})+)?'
        '(?:[-_]x(?:[-_][a-z0-9]{1,8})+)?\\b',
      ),
      (match) =>
          _knownLanguageCodes.contains(match.group(1)) &&
                  _localeUnitLanguage(match.group(0)!) != null
              ? ' '
              : match.group(0)!,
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
  final gluedQualifier = _cjkGluedQualifierLanguage(clean);
  if (gluedQualifier != null) return gluedQualifier;
  // Locale/base unit BEFORE canonical token matching: the
  // canonical table tokenises `ca-ES` into ca+es and would
  // return Spanish (es is listed, ca is extra-table), `ms-ID`
  // into Indonesian, `sr-Latn-DE` into German. The unit's base
  // is the claim; its region/script never replaces it, in
  // hyphen, underscore, parenthesised and decorated shapes.
  final unit = _localeUnitLanguage(raw ?? '');
  if (unit != null) return unit;
  // A code locale unit riding inside a larger value whose multi /
  // reduction readings already failed (`ca-ES Foo`, `Foo ca-ES`,
  // `ca (ES) Foo`, `English Foo ca-ES`) must not fall through to
  // canonical token matching, which reads the region as a language
  // (`es`, `id`). The whole-unit reading above already claimed
  // every honest unit spelling, decoration included.
  for (final match in RegExp(
    r'\b[a-z]{2,3}[-_](?:[a-z]{2}|[0-9]{3}|[a-z]{4,8})'
    r'(?:[-_][a-z0-9]{2,8})*\b'
    r'|\b[a-z]{2,3}\s*[\(\[\{][^\)\]\}]+[\)\]\}]',
    caseSensitive: false,
  ).allMatches(raw ?? '')) {
    if (_localeUnitLanguage(match.group(0)!) != null) return null;
  }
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
    r'^([a-z]{2,3})\s*[\(\[\{]([a-z]{2}|[0-9]{3}|[a-z]{4})[\)\]\}]$',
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
/// language). A bare unnamed-but-plausible code (`br`) does
/// not vouch for a second language on its own. [part] arrives in
/// its raw case; judging lowercases a copy.
bool _isKnownLanguagePart(String part) {
  final trimmedPart = part.trim();
  if (_cjkGluedQualifierLanguage(trimmedPart) != null) return true;
  // Decoration beside a bracketed claim vouches as the claim:
  // `[HD] [English]`, `HD [English]`, `(SDH) (Japanese)`. The
  // decoration-stripped form is strictly shorter, so the
  // recursion terminates, and a host companion inside the
  // brackets (`[HD] [English Hub]`) still vouches nothing.
  final decorationStripped = _stripDecorationTokens(trimmedPart);
  if (decorationStripped.isNotEmpty &&
      decorationStripped.length < trimmedPart.length &&
      _isKnownLanguagePart(decorationStripped)) {
    return true;
  }
  // A bracket-wrapped claim vouches as the claim inside it:
  // `[English]`, `(Japanese)`, `[ca-ES]` beside a companion.
  if (trimmedPart.length >= 2 &&
      ((trimmedPart.startsWith('(') && trimmedPart.endsWith(')')) ||
          (trimmedPart.startsWith('[') && trimmedPart.endsWith(']')) ||
          (trimmedPart.startsWith('{') && trimmedPart.endsWith('}')))) {
    final inner = trimmedPart.substring(1, trimmedPart.length - 1).trim();
    if (inner.contains(RegExp(r'[\(\)\[\]\{\}]'))) {
      // Nested brackets vouch as the claim inside them:
      // `[[English]]`, `(English (US))`, `[(Japanese)]`. The
      // inner claim still faces every check below, so
      // `(English Hub)` and `[[Servers]]` vouch nothing, and a
      // bare region in brackets (`(MY)`) is not a claim.
      return _isKnownLanguagePart(inner);
    }
    // Only a name or a unit inside brackets vouches: a bare
    // code in brackets is a region claim (`ms (MY)`,
    // `ca (ES)`), and so is a spelled-out country
    // (`Malay (Indonesia)`, `Japanese (Japan)`) — neither is
    // a second language. A language name in brackets beside
    // a unit is (`ca-ES (English)`).
    return _localeUnitLanguage(inner) != null ||
        _cjkGluedQualifierLanguage(inner) != null ||
        (inner.length == 3 &&
            RegExp(r'^[A-Za-z]{3}$').hasMatch(inner) &&
            _namedLanguageCodes.contains(inner.toLowerCase()) &&
            !_regionCountryNames.contains(inner.toLowerCase()) &&
            !_junkTokens.contains(inner.toLowerCase()) &&
            !_hostWords.contains(inner.toLowerCase()) &&
            !_decorationWords.contains(inner.toLowerCase())) ||
        (inner.length >= 4 &&
            _isKnownNameClaim(inner) &&
            !_regionCountryNames.contains(inner.toLowerCase())) ||
        // A native CJK name in brackets is the whole name,
        // however short: `[中文]`, `（中文）`, `「中文」`,
        // `【中文】` (folded to brackets before parsing) vouch
        // beside a companion exactly like `[English]`. A bare
        // ASCII code in brackets stays a region claim above.
        (inner.codeUnits.any((unit) => unit > 127) &&
            _isKnownNameClaim(inner));
  }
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
    r'^([a-z]{2,3})\s*[\(\[\{]([a-z]{2}|[0-9]{3}|[a-z]{4})[\)\]\}]$',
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

/// Atoms of a space/bracket companion spelling: bare runs and
/// bracket groups, each with whether a space preceded it, so a
/// part can be rejoined exactly (`English (US)`, `ca-ES
/// [English]`, `[ca-ES] English`, `ca-ES[English]`, and the
/// nested `ca-ES [[English]]` / `ca-ES (English (US))`, whose
/// bracket group nests instead of ending at the first close).
/// Null when
/// the value carries a strong separator or an unmatched
/// bracket — those shapes belong to the other split rules.
List<({String text, bool spaceBefore})>? _spaceBracketAtoms(String raw) {
  final atoms = <({String text, bool spaceBefore})>[];
  var i = 0;
  var spaceBefore = false;
  while (i < raw.length) {
    final ch = raw[i];
    if (ch == ' ' || ch == '\t') {
      spaceBefore = true;
      i++;
      continue;
    }
    if ('/+,;|&·•‧⋅・･~=\\:–—‣◦▪●¦∕»«›‹⁃★◆■○→﹣−‒―⁄⧵╱▶▸☆◇⇒➜✦…'.contains(ch)) return null;
    if (ch == '(' || ch == '[' || ch == '{') {
      // The group ends at its matching close, nested pairs
      // included: `[[English]]` and `(English (US))` are one
      // atom, a mismatched close is no atom at all.
      final stack = <String>[];
      var end = i;
      while (end < raw.length) {
        final inner = raw[end];
        if (inner == '(' || inner == '[' || inner == '{') {
          stack.add(inner == '(' ? ')' : (inner == '[' ? ']' : '}'));
        } else if (inner == ')' || inner == ']' || inner == '}') {
          if (stack.isEmpty || stack.removeLast() != inner) return null;
          if (stack.isEmpty) break;
        }
        end++;
      }
      if (stack.isNotEmpty || end >= raw.length) return null;
      atoms.add((text: raw.substring(i, end + 1), spaceBefore: spaceBefore));
      i = end + 1;
    } else if (ch == ')' || ch == ']' || ch == '}') {
      return null;
    } else {
      var end = i;
      while (end < raw.length &&
          !' \t()[]{} /+,;|&·•‧⋅・･~=\\:–—‣◦▪●¦∕»«›‹⁃★◆■○→﹣−‒―⁄⧵╱▶▸☆◇⇒➜✦…'.contains(raw[end])) {
        end++;
      }
      if (end == i) return null;
      atoms.add((text: raw.substring(i, end), spaceBefore: spaceBefore));
      i = end;
    }
    spaceBefore = false;
  }
  return atoms;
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
/// * `/`, `+`, `,`, `;`, `|`, `&`, `·` and the en/em dashes
///   are never locale separators, so those lists split at any case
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
  var rawTrim = _foldFullwidthPunctuation(raw?.trim() ?? '');
  // An unpaired bracket fails closed before any reduction
  // can drop it and claim a base or region (see
  // [_hasUnbalancedBrackets]).
  if (_hasUnbalancedBrackets(rawTrim)) return const [];
  // A separator-delimited provider echo is the provider, not a
  // language or a veto on the track's own claim (`English -
  // IndoServer`, `en-CA - IndoServer`), an echo sharing its
  // segment with a vouched companion strips to that companion
  // (`ca-ES - IndoServer English` -> `ca-ES - English`), and
  // removal iterates over a doubled echo; a locale unit beside
  // an unknown non-host companion claims its base (`ca-ES -
  // Foo`). Both reductions leave a value that still faces
  // every veto.
  rawTrim = _withoutProviderEchoSegments(rawTrim, providerName) ?? rawTrim;
  // An unvouched CJK companion vetoes the whole value before any
  // reduction can drop it and claim the base alone.
  if (_hasUnvouchedCjk(rawTrim)) return const [];
  rawTrim = _localeUnitCompanionReduction(rawTrim) ?? rawTrim;
  final dotLangs = _dotSeparatorLanguages(rawTrim, providerName);
  if (dotLangs != null) return dotLangs;
  final clean = rawTrim.toLowerCase();
  if (_junkTokens.contains(clean)) return const [];
  if (_hostLike.hasMatch(clean) ||
      _echoesProvider(clean, providerName) ||
      _looksLikeHostOrProvider(rawTrim)) {
    return const [];
  }
  // A whole locale/base unit claims its base before any split
  // can re-read its region: `ca-ES（字幕）` / `ca-ES (US)`
  // are Catalan alone like `ca-ES (SDH)`, never ca+es. After
  // the host veto, so `English (Server)` still dies on
  // `server`; a bracketed language companion is not a unit
  // tail and still splits below (`ca-ES (English)`).
  final wholeUnit = _wholeUnitLanguage(rawTrim);
  if (wholeUnit != null) return [wholeUnit];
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
  // Bullet, the dot variants, tilde, equals, backslash, a guarded
  // colon and a non-joining underscore split exactly like `·`.
  final separatorParts = _strongSeparatorParts(rawTrim);
  if (separatorParts != null) {
    final parts = separatorParts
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
    if (parts.length == 1) {
      // A lone vouched claim wearing an edge separator (`ca-ES·`,
      // `·English`, `ca-ES:`) claims itself, never its region.
      final langs = partLanguages(parts.single);
      if (langs != null) return langs;
    } else if (parts.length >= 2) {
      final langs = splitParts(parts);
      if (langs != null) return langs;
      // An unvouched segment beyond the one-companion shape fails
      // closed: a doubled/edge separator (`ca-ES··IndoServer
      // Japanese`, `· ca-ES · IndoServer Japanese ·`) or an extra
      // segment (`ca-ES · IndoServer · Japanese`, all without
      // provider context) must not leak the region or drop the
      // segment silently. Exactly two sides with no empty part
      // keep the established companion reading below (`English ·
      // IndoServer`, `ca-ES · Foo`).
      final hasEmptyPart = separatorParts.any((p) => p.trim().isEmpty);
      if (hasEmptyPart || parts.length > 2) return const [];
    }
  }
  // Space/bracket companions split into vouched units:
  // `ms-ID English`, `ca-ES Japanese`, `[ca-ES] English`,
  // `(ca-ES) English`, `ca-ES [English]`, `ca-ES (English)`,
  // `English (US) Japanese`. Every part must vouch on its own
  // (decoration atoms ride along dropped); a part is at most
  // three atoms so a name phrase or a name+region unit stays
  // together (`Latin American English`, `English (US)
  // Japanese`). An unknown companion vouches nothing and the
  // whole value falls through to the single reading and its
  // vetoes (`en-US blah` stays unknown, `English Foo` keeps
  // its name claim, `English Server` already died above).
  final atoms = _spaceBracketAtoms(rawTrim);
  if (atoms != null && atoms.length >= 2) {
    String joinAtoms(int from, int span) {
      final buffer = StringBuffer(atoms[from].text);
      for (var k = from + 1; k < from + span; k++) {
        if (atoms[k].spaceBefore) buffer.write(' ');
        buffer.write(atoms[k].text);
      }
      return buffer.toString();
    }

    bool decorationOnly(String part) => !RegExp(
      r'[\p{L}\p{N}]',
      unicode: true,
    ).hasMatch(_stripDecorationTokens(part));
    final memo = <int, List<String>?>{};
    List<String>? partition(int index, int vouched) {
      if (index >= atoms.length) {
        return vouched >= 2 ? const [] : null;
      }
      final capped = vouched > 2 ? 2 : vouched;
      final key = index * 3 + capped;
      if (memo.containsKey(key)) return memo[key];
      List<String>? result;
      final remaining = atoms.length - index;
      // The first part may not swallow the whole value: a
      // partition is at least two parts by construction.
      final maxSpan = index == 0
          ? (remaining - 1 < 3 ? remaining - 1 : 3)
          : (remaining < 3 ? remaining : 3);
      for (var span = maxSpan; span >= 1 && result == null; span--) {
        final part = joinAtoms(index, span);
        if (decorationOnly(part)) {
          result = partition(index + span, vouched);
        } else if (partLanguages(part) != null) {
          final rest = partition(index + span, vouched + 1);
          if (rest != null) result = [part, ...rest];
        }
      }
      memo[key] = result;
      return result;
    }

    final spacedParts = partition(0, 0);
    if (spacedParts != null) {
      final langs = splitParts(spacedParts);
      if (langs != null) return langs;
    }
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
          } else if (isRegionSegment(segments[j])) {
            j++;
          }
          // BCP47 tail: variant, extension and private-use
          // segments ride on the unit (`ca-valencia-English`,
          // `es-ES-u-co-trad+English`, `en-US-x-private`), so
          // the name after the tail is the second language and
          // the tail itself never is. Extension/private values
          // stop before a known language name: in a subtitle
          // label that name is a second claim, not a keyword.
          while (j < segments.length) {
            final tail = segments[j];
            final tailLower = tail.toLowerCase();
            if (_isVariantSubtag(tailLower)) {
              j++;
              continue;
            }
            if (tailLower == 'x') {
              var k = j + 1;
              while (k < segments.length &&
                  segments[k].length <= 8 &&
                  RegExp(r'^[A-Za-z0-9]+$').hasMatch(segments[k]) &&
                  !_knownLanguageNames.contains(
                    segments[k].toLowerCase(),
                  )) {
                k++;
              }
              if (k <= j + 1) break;
              j = k;
              continue;
            }
            if (tail.length == 1 &&
                RegExp(r'^[A-Za-z0-9]$').hasMatch(tail)) {
              var k = j + 1;
              while (k < segments.length &&
                  segments[k].length >= 2 &&
                  segments[k].length <= 8 &&
                  RegExp(r'^[A-Za-z0-9]+$').hasMatch(segments[k]) &&
                  !_knownLanguageNames.contains(
                    segments[k].toLowerCase(),
                  )) {
                k++;
              }
              if (k <= j + 1) break;
              j = k;
              continue;
            }
            break;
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
            (isRegionSegment(unit) ||
                _scriptSubtags.contains(lower) ||
                _isVariantSubtag(lower) ||
                // A lowercase two-letter segment naming no
                // language is a region after a claim, never a
                // second language (`spanish-mx-japanese`,
                // `english-us-japanese`); a known code keeps
                // the dual reading (`en-id`, `ms-my` caveat).
                (RegExp(r'^[a-z]{2}$').hasMatch(unit) &&
                    !_knownLanguageCodes.contains(lower) &&
                    !_isVetoToken(lower) &&
                    !_junkTokens.contains(lower)))) {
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
    // A label faces exactly the lang reading, `·` included as a
    // strong separator: `ca-ES · IndoServer Japanese` from
    // IndoServer claims ca+ja in a label just as in lang, and
    // the display form `English · IndoServer` still claims
    // only English — with provider context the echo segment is
    // removed, without it the unknown companion earns nothing
    // beside the full name claim.
    final fromLabel = _normaliseMany(cleanLabel, providerName: providerName);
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
