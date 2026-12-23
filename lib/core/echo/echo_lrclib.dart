import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'echo_lyrics.dart';
import 'echo_track.dart';

/// LRCLIB automatic synced-lyrics fetch (EA4).
///
/// Privacy: a fetch sends the track title/artist/album/
/// duration to lrclib.net, so it is allowed only when the
/// display gate is open AND incognito is off — incognito
/// must not record what is playing anywhere, including a
/// third-party lyrics service. Callers re-check the gate
/// after the await before showing or caching the result.
///
/// Honesty rules (fetch-lrc skill): synced lyrics are
/// preferred, plain lyrics are the fallback and are never
/// given invented timestamps, a candidate whose declared
/// duration differs from the track by more than 2 s is a
/// different recording and is rejected, and a search
/// candidate whose artist or title does not match is
/// rejected. Instrumental tracks return
/// null rather than someone else's words.
bool echoLyricsFetchAllowed({
  required bool incognito,
  required bool displayAllowed,
}) => !incognito && displayAllowed;

/// Transport seam for tests: returns status + body, or null
/// on transport failure. Production uses a capped stream.
typedef EchoLrclibFetcher =
    Future<({int status, String body})?> Function(Uri uri);

const int echoLrclibMaxBodyBytes = 512 * 1024;
const Duration echoLrclibTimeout = Duration(seconds: 12);

class EchoLrclibClient {
  EchoLrclibClient({EchoLrclibFetcher? fetcher})
    : _fetcher = fetcher ?? _defaultFetch;

  final EchoLrclibFetcher _fetcher;

  static const _base = 'https://lrclib.net/api';

  /// Fetches lyrics for [track], or null when LRCLIB has
  /// no acceptable candidate. Never throws: network and
  /// parse failures are "no lyrics", not a player error.
  Future<EchoLyrics?> fetch(EchoTrack track) async {
    final title = track.title.trim();
    if (title.isEmpty) return null;
    final artist = track.artists
        .map((a) => a.trim())
        .where((a) => a.isNotEmpty)
        .firstOrNull;
    final durationSec = track.durationMs == null
        ? null
        : (track.durationMs! / 1000).round();
    // Without an artist AND without a duration there is no
    // way to tell the right recording from a same-title
    // stranger, so do not guess.
    if (artist == null && durationSec == null) return null;

    if (artist != null) {
      final exact = await _get(
        Uri.parse('$_base/get').replace(
          queryParameters: {
            'track_name': title,
            'artist_name': artist,
            if (track.album != null && track.album!.trim().isNotEmpty)
              'album_name': track.album!.trim(),
            if (durationSec != null) 'duration': '$durationSec',
          },
        ),
      );
      final parsed = exact == null
          ? null
          : parseEchoLrclibCandidate(
              exact,
              trackTitle: title,
              trackArtist: artist,
              trackDurationSec: durationSec,
            );
      if (parsed != null && parsed.isSynced) return parsed;
      // Plain from the exact endpoint is kept only as a
      // fallback if search finds nothing synced.
      final plainFallback = parsed;
      final searched = await _search(title, artist, durationSec);
      return resolveEchoLyrics(primary: searched, fallback: plainFallback);
    }
    return _search(title, null, durationSec);
  }

  Future<EchoLyrics?> _search(
    String title,
    String? artist,
    int? durationSec,
  ) async {
    final body = await _getBody(
      Uri.parse('$_base/search').replace(
        queryParameters: {
          'track_name': title,
          'artist_name': ?artist,
        },
      ),
    );
    if (body == null) return null;
    Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      return null;
    }
    if (decoded is! List) return null;
    EchoLyrics? plain;
    // Bound candidate work: LRCLIB search can return many.
    for (final entry in decoded.take(20)) {
      if (entry is! Map) continue;
      final parsed = parseEchoLrclibCandidate(
        entry.cast<String, dynamic>(),
        trackTitle: title,
        trackArtist: artist,
        trackDurationSec: durationSec,
      );
      if (parsed == null) continue;
      if (parsed.isSynced) return parsed;
      plain ??= parsed;
    }
    return plain;
  }

  Future<Map<String, dynamic>?> _get(Uri uri) async {
    final body = await _getBody(uri);
    if (body == null) return null;
    try {
      final decoded = jsonDecode(body);
      return decoded is Map ? decoded.cast<String, dynamic>() : null;
    } on FormatException {
      return null;
    }
  }

  Future<String?> _getBody(Uri uri) async {
    try {
      final result = await _fetcher(uri).timeout(echoLrclibTimeout);
      if (result == null || result.status != 200) return null;
      if (result.body.length > echoLrclibMaxBodyBytes) return null;
      return result.body;
    } catch (_) {
      return null;
    }
  }

  static Future<({int status, String body})?> _defaultFetch(Uri uri) async {
    final client = http.Client();
    try {
      final request = http.Request('GET', uri)
        ..headers['User-Agent'] = 'Hutatsu (Echo lyrics)'
        ..headers['Accept'] = 'application/json';
      final response = await client
          .send(request)
          .timeout(echoLrclibTimeout);
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(
        echoLrclibTimeout,
      )) {
        bytes.addAll(chunk);
        if (bytes.length > echoLrclibMaxBodyBytes) return null;
      }
      return (
        status: response.statusCode,
        body: utf8.decode(bytes, allowMalformed: true),
      );
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }
}

/// Validates one LRCLIB candidate object and parses its
/// lyrics through the same sanitising parser as imports.
/// Returns null for instrumental, duration-mismatched
/// (>2 s when both sides known), title- or
/// artist-mismatched, or unparseable candidates. The title
/// check matters most when the track has no artist: live
/// 2026-12-21, search `track_name=Stay` returns
/// `Stay Stay Stay` (Taylor Swift, 205 s, synced) first, so
/// an artist-less 205 s track called "Stay" was handed a
/// different song's lyrics on duration alone.
EchoLyrics? parseEchoLrclibCandidate(
  Map<String, dynamic> candidate, {
  required String trackTitle,
  required String? trackArtist,
  required int? trackDurationSec,
}) {
  if (candidate['instrumental'] == true) return null;
  final duration = candidate['duration'];
  // No artist to check and no declared duration: nothing
  // ties this candidate to the track, so reject it.
  if (trackArtist == null && duration is! num) return null;
  if (trackDurationSec != null && duration is num) {
    if ((duration.round() - trackDurationSec).abs() > 2) return null;
  }
  final trackName = candidate['trackName'];
  if (trackName is! String ||
      !echoLrclibTitleMatches(trackTitle, trackName)) {
    return null;
  }
  if (trackArtist != null) {
    final artistName = candidate['artistName'];
    if (artistName is! String ||
        !echoLrclibArtistMatches(trackArtist, artistName)) {
      return null;
    }
  }
  final synced = candidate['syncedLyrics'];
  if (synced is String && synced.trim().isNotEmpty) {
    final parsed = parseEchoLyrics(synced);
    if (parsed != null && parsed.isSynced) return parsed;
  }
  final plain = candidate['plainLyrics'];
  if (plain is String && plain.trim().isNotEmpty) {
    final parsed = parseEchoLyrics(plain);
    if (parsed != null && !parsed.isSynced) return parsed;
  }
  return null;
}

/// Normalised title comparison: bracketed suffixes
/// (`(Remastered 2011)`, `[Hello, 2015]`, live-verbatim
/// LRCLIB spellings), ` - ` segments (remaster suffix or an
/// `Artist - Title` prefix), case, punctuation and Latin
/// diacritics are ignored, but the remaining core must be
/// EQUAL - containment would still accept `halo-halo` for
/// "Halo" and `Stay Stay Stay` for "Stay" (both live
/// first hits for an artist-less search, 2026-12-21).
// Siklus54 (review silang 53 jarum 2): a fullwidth
// spelling (fullwidth comma/digit/dot/letters,
// ideographic space) is the same title to a receiver
// that normalises (NFKC) - fold it to ASCII before
// every discriminator/core check, so discrimination
// (decimal tail, malformed chain, bare alias
// fail-closed, the name `Ed`) is preserved exactly.
// Siklus55 (review silang 54 jarum 2): the same
// spelling family one step further - a non-ASCII
// digit (Arabic-Indic/Devanagari/superscript/
// circled), a roman numeral, a mathematical or
// circled letter, a unicode space, and a
// zero-width/combining mark inside the title are
// the same title to a receiver that normalises
// (NFKC) or reads the digit value, but the
// discriminator only parsed ASCII digits, so
// `ED <arabic-2>` borrowed `Ending 1` on the
// shared core. Fold at the same door, before
// every check, so number/decimal/bare-alias/name
// discrimination is preserved exactly. A title
// that is only a bracket (`[ED 1]`) unwraps to
// the title inside it.
String _foldFullwidthTitle(String raw) {
  // Siklus80 jarum79: digit ASCII berdampingan numeral
  // skrip bertanda/circled jangan konkatenasi digit fold
  // meminjam nomor (kappa+0374 lalu 2 jadi 202); campuran
  // fail-closed token khas, bentuk murni tidak berubah.
  // Roman Unicode+digit pin lama siklus67 tidak disentuh.
  // Siklus81 jarum80: digit non-ASCII (fullwidth/Arabic-
  // Indic) sama akar — fold belakangan mengubahnya jadi
  // digit ASCII lalu konkatenasi (kappa+0374+fullwidth-2
  // jadi 202); digit murni non-ASCII tetap fold biasa.
  // Siklus82 jarum81: digit Devanagari/Indic/Thai dll +
  // superscript/subscript sama akar — fold belakangan jadi
  // digit ASCII lalu konkatenasi (kappa+0374+Devanagari-2
  // atau +superscript-2 jadi 202); circled sudah fail-closed
  // pass keluarga di bawah, digit murni tetap fold biasa.
  // Siklus83 jarum82: blok Nd lain yang di-fold di bawah
  // (Nko/Limbu/Vai BMP + Osmanya/Brahmi/Adlam dll astral)
  // sama akar — fold belakangan jadi digit ASCII lalu
  // konkatenasi (kappa+0374+Osmanya-2 jadi 202). Satu daftar
  // digitBases dipakai pass campuran DAN fold di bawah agar
  // tidak drift lagi; Sinhala 0DE6 yang dulu hanya di pass
  // kini ikut fold murni seperti digit Nd lain. Pass
  // campuran ditulis scan rune (bukan RegExp) agar digit
  // astral (surrogate pair) tergrup utuh.
  const digitBases = <int>[
    0x0660, 0x06F0, 0x07C0, 0x0966, 0x09E6, 0x0A66,
    0x0AE6, 0x0B66, 0x0BE6, 0x0C66, 0x0CE6, 0x0D66,
    0x0DE6, 0x0E50, 0x0ED0, 0x0F20, 0x1040, 0x17E0,
    0x1810, 0x1946, 0x19D0, 0x1A80, 0x1A90, 0x1B50,
    0x1BB0, 0x1C40, 0x1C50, 0xA620, 0xA8D0, 0xA900,
    0xA9D0, 0xA9F0, 0xAA50, 0xABF0,
    0x104A0, 0x10D30, 0x11066, 0x110F0, 0x11136,
    0x111D0, 0x112F0, 0x11450, 0x114D0, 0x11650,
    0x116C0, 0x11730, 0x118E0, 0x11950, 0x11C50,
    0x11D50, 0x11DA0, 0x11F50, 0x16A60, 0x16AC0,
    0x16B50, 0x1E140, 0x1E2F0, 0x1E4F0, 0x1E950,
    // Siklus88 jarum87: digit mathematical lima gaya
    // (bold/double/sans/sans-bold/mono) sama akar Nd
    // di atas — fold mathematical di bawah mengubahnya
    // jadi digit ASCII sesudah scan campuran, jadi
    // kappa0374+math-2 meminjam 202. Basis sama persis
    // rentang fold 1D7CE-1D7FF; murni tetap fold biasa.
    0x1D7CE, 0x1D7D8, 0x1D7E2, 0x1D7EC, 0x1D7F6,
  ];
  bool isPlainDigit(int c) =>
      (c >= 0x30 && c <= 0x39) ||
      (c >= 0xFF10 && c <= 0xFF19) ||
      digitBases.any((base) => c >= base && c <= base + 9) ||
      c == 0x00B9 ||
      c == 0x00B2 ||
      c == 0x00B3 ||
      c == 0x2070 ||
      (c >= 0x2074 && c <= 0x2079) ||
      (c >= 0x2080 && c <= 0x2089);
  // Siklus84 jarum83: Greek lower numeral sign U+0375
  // di depan huruf numeral = ribuan (0375+alpha=1000);
  // Roman ASCII polos berdampingan numeral skrip sama
  // akar konkatenasi (I + kappa0374=20 jadi 120).
  // Siklus85 jarum84: Roman fullwidth polos sama akar
  // ASCII — fold fullwidth belakangan jadi huruf Roman
  // ASCII, jadi berdampingan numeral skrip harus
  // fail-closed di scan ini juga (Ｉ+kappa0374
  // meminjam Ｉ20, ASCII-nya scriptinvalid).
  // Murni fullwidth tidak dikonsumsi tanpa skrip
  // berdampingan, fold biasa di bawah utuh.
  // Siklus86 jarum85: Roman mathematical polos sama
  // akar fullwidth — normalisasi mathematical jadi
  // huruf Roman ASCII sesudah scan campuran, jadi
  // berdampingan numeral skrip harus fail-closed di
  // scan ini juga (\u{1D408}+kappa0374 meminjam
  // \u{1D408}20). Basis+offset sama persis normalisasi
  // mathematical di bawah; murni mathematical tidak
  // dikonsumsi tanpa skrip berdampingan.
  bool isMathRomanPlainLetter(int c) {
    for (final base in const [
      0x1D400, 0x1D434, 0x1D468, 0x1D49C, 0x1D4D0,
      0x1D504, 0x1D538, 0x1D56C, 0x1D5A0, 0x1D5D4,
      0x1D608, 0x1D63C, 0x1D670,
    ]) {
      if (c >= base && c < base + 52) {
        return const {2, 3, 8, 11, 12, 21, 23}
            .contains((c - base) % 26);
      }
    }
    return false;
  }

  // Siklus87 jarum86: Roman circled polos sama akar
  // mathematical — scan campuran menilai circled-I
  // numeral circled (skrip 2460-24FE), normalisasi
  // circled belakangan jadi huruf Roman ASCII, jadi
  // berdampingan numeral skrip harus fail-closed di
  // scan ini juga (circled-I+kappa0374 meminjam I20).
  // Offset sama persis normalisasi circled di bawah;
  // murni circled tidak dikonsumsi tanpa skrip
  // berdampingan, fold biasa utuh.
  bool isCircledRomanPlainLetter(int c) {
    final int? offset = (c >= 0x24B6 && c <= 0x24CF)
        ? c - 0x24B6
        : (c >= 0x24D0 && c <= 0x24E9)
            ? c - 0x24D0
            : null;
    return offset != null &&
        const {2, 3, 8, 11, 12, 21, 23}.contains(offset);
  }

  // Siklus89 jarum88: letterlike/parenthesized/squared
  // murni belum fold — receiver NFKC membacanya huruf
  // ASCII sama seperti circled/mathematical, tapi
  // judul murninya false lawan ejaan ASCII. Satu
  // definisi compatLetter dipakai scan campuran DAN
  // fold di bawah agar tidak drift: Roman keluarga
  // ini (letterlike L/M/C/I/D, parenthesized
  // i/v/x/l/c/d/m, squared I/V/X/L/C/D/M) berdampingan
  // numeral skrip fail-closed di scan, murni fold
  // biasa. Negative-squared/squared-word NFKC bukan
  // huruf ASCII tunggal, tidak ikut.
  // Siklus90 jarum89: modifier/smallcap yang NFKC-nya
  // huruf ASCII tunggal (02B0-02E3 terpilih, modifier
  // capital/small 1D2C-1D65 terpilih, A7F2-A7F4) sama
  // akar letterlike — murni belum fold, Roman-nya
  // (D/I/L/M/x/l/v/C) berdampingan numeral skrip
  // fail-closed lewat definisi yang sama. Negative-
  // circled 1F150-1F159 dan squared-word 1F191-1F19A
  // NFKC tidak terurai huruf ASCII, tetap tidak ikut.
  int? compatLetter(int c) {
    if (c >= 0x249C && c <= 0x24B5) return 0x61 + c - 0x249C;
    if (c >= 0x1F130 && c <= 0x1F149) return 0x41 + c - 0x1F130;
    return const {
      0x2102: 0x43, 0x210A: 0x67, 0x210B: 0x48,
      0x210C: 0x48, 0x210D: 0x48, 0x210E: 0x68,
      0x2110: 0x49, 0x2111: 0x49, 0x2112: 0x4C,
      0x2113: 0x6C, 0x2115: 0x4E, 0x2119: 0x50,
      0x211A: 0x51, 0x211B: 0x52, 0x211C: 0x52,
      0x211D: 0x52, 0x2124: 0x5A, 0x2128: 0x5A,
      0x212A: 0x4B, 0x212C: 0x42, 0x212D: 0x43,
      0x212F: 0x65, 0x2130: 0x45, 0x2131: 0x46,
      0x2133: 0x4D, 0x2134: 0x6F, 0x2139: 0x69,
      0x2145: 0x44, 0x2146: 0x64, 0x2147: 0x65,
      0x2148: 0x69, 0x2149: 0x6A,
      0x02B0: 0x68, 0x02B2: 0x6A, 0x02B3: 0x72, 0x02B7: 0x77,
      0x02B8: 0x79, 0x02E1: 0x6C, 0x02E2: 0x73, 0x02E3: 0x78,
      0x1D2C: 0x41, 0x1D2E: 0x42, 0x1D30: 0x44, 0x1D31: 0x45,
      0x1D33: 0x47, 0x1D34: 0x48, 0x1D35: 0x49, 0x1D36: 0x4A,
      0x1D37: 0x4B, 0x1D38: 0x4C, 0x1D39: 0x4D, 0x1D3A: 0x4E,
      0x1D3C: 0x4F, 0x1D3E: 0x50, 0x1D3F: 0x52, 0x1D40: 0x54,
      0x1D41: 0x55, 0x1D42: 0x57, 0x1D43: 0x61, 0x1D47: 0x62,
      0x1D48: 0x64, 0x1D49: 0x65, 0x1D4D: 0x67, 0x1D4F: 0x6B,
      0x1D50: 0x6D, 0x1D52: 0x6F, 0x1D56: 0x70, 0x1D57: 0x74,
      0x1D58: 0x75, 0x1D5B: 0x76, 0x1D62: 0x69, 0x1D63: 0x72,
      0x1D64: 0x75, 0x1D65: 0x76, 0xA7F2: 0x43, 0xA7F3: 0x46,
      0xA7F4: 0x51,
    }[c];
  }

  bool isCompatRomanPlainLetter(int c) {
    final compat = compatLetter(c);
    return compat != null &&
        'IVXLCDMivxlcdm'.contains(String.fromCharCode(compat));
  }

  bool isRomanPlainLetter(int c) =>
      'IVXLCDMivxlcdm'.contains(String.fromCharCode(c)) ||
      isMathRomanPlainLetter(c) ||
      isCircledRomanPlainLetter(c) ||
      isCompatRomanPlainLetter(c) ||
      c == 0xFF29 ||
      c == 0xFF36 ||
      c == 0xFF38 ||
      c == 0xFF2C ||
      c == 0xFF23 ||
      c == 0xFF24 ||
      c == 0xFF2D ||
      c == 0xFF49 ||
      c == 0xFF56 ||
      c == 0xFF78 ||
      c == 0xFF6C ||
      c == 0xFF63 ||
      c == 0xFF64 ||
      c == 0xFF6D;
  bool isGreekNumeralLetter(int c) =>
      (c >= 0x0391 && c <= 0x03A1) ||
      (c >= 0x03A3 && c <= 0x03A9) ||
      (c >= 0x03B1 && c <= 0x03C9) ||
      c == 0x03D8 ||
      c == 0x03DA ||
      c == 0x03DB ||
      c == 0x03DF ||
      c == 0x03E0 ||
      c == 0x03E1;
  {
    final runes = raw.runes.toList();
    final out = StringBuffer();
    var i = 0;
    while (i < runes.length) {
      final start = i;
      var hasDigit = false;
      var hasScript = false;
      var hasRomanPlain = false;
      while (i < runes.length) {
        final c = runes[i];
        if (isPlainDigit(c)) {
          hasDigit = true;
          i++;
        } else if (c >= 0x2460 &&
            c <= 0x24FE &&
            !isCircledRomanPlainLetter(c) &&
            !isCompatRomanPlainLetter(c)) {
          hasScript = true;
          i++;
        } else if (((c >= 0x0531 && c <= 0x0554) ||
                (c >= 0x0561 && c <= 0x0584)) &&
            i + 1 < runes.length &&
            runes[i + 1] == 0x0305) {
          hasScript = true;
          i += 2;
        } else if (c == 0x0375 &&
            i + 1 < runes.length &&
            isGreekNumeralLetter(runes[i + 1])) {
          hasScript = true;
          i += 2;
        } else if (isRomanPlainLetter(c)) {
          var j = i;
          while (j < runes.length && isRomanPlainLetter(runes[j])) {
            j++;
          }
          var scriptAfter = false;
          if (j < runes.length) {
            final n = runes[j];
            if (n >= 0x2460 && n <= 0x24FE) {
              scriptAfter = true;
            } else if (n == 0x0375 &&
                j + 1 < runes.length &&
                isGreekNumeralLetter(runes[j + 1])) {
              scriptAfter = true;
            } else if (isGreekNumeralLetter(n)) {
              var k = j;
              while (k < runes.length && isGreekNumeralLetter(runes[k])) {
                k++;
              }
              scriptAfter = k < runes.length && runes[k] == 0x0374;
            } else if (n >= 0x05D0 && n <= 0x05EA) {
              var k = j;
              while (k < runes.length &&
                  runes[k] >= 0x05D0 &&
                  runes[k] <= 0x05EA) {
                k++;
              }
              scriptAfter = k < runes.length && runes[k] == 0x05F3;
            } else if (((n >= 0x0531 && n <= 0x0554) ||
                    (n >= 0x0561 && n <= 0x0584)) &&
                j + 1 < runes.length &&
                runes[j + 1] == 0x0305) {
              scriptAfter = true;
            }
          }
          if (!hasScript && !scriptAfter) break;
          hasRomanPlain = true;
          i = j;
        } else if (isGreekNumeralLetter(c)) {
          var j = i;
          while (j < runes.length && isGreekNumeralLetter(runes[j])) {
            j++;
          }
          if (j >= runes.length || runes[j] != 0x0374) break;
          hasScript = true;
          i = j + 1;
        } else if (c >= 0x05D0 && c <= 0x05EA) {
          var j = i;
          while (j < runes.length &&
              runes[j] >= 0x05D0 &&
              runes[j] <= 0x05EA) {
            j++;
          }
          if (j >= runes.length || runes[j] != 0x05F3) break;
          hasScript = true;
          i = j + 1;
        } else {
          break;
        }
      }
      if (i == start) {
        out.writeCharCode(runes[i]);
        i++;
      } else if ((hasDigit || hasRomanPlain) && hasScript) {
        out.write('scriptinvalid${runes.sublist(start, i).join('x')}');
      } else {
        out.write(String.fromCharCodes(runes.sublist(start, i)));
      }
    }
    raw = out.toString();
  }
  // Siklus76 jarum75: campuran numeral skrip lain
  // bertanda (Armenian overline, Greek U+0374, Hebrew
  // U+05F3, circled numeral) berdampingan Roman
  // vinculum sebelumnya dipecah pass terpisah lalu
  // konkatenasi digit fold (1 + 1000 = 11000 meminjam
  // nomor). Sistem numeral berbeda berdampingan
  // fail-closed token khas; bentuk murni tiap skrip
  // dan Roman vinculum murni tidak berubah.
  raw = raw.replaceAllMapped(
    RegExp(r'(?:[\u0531-\u0554\u0561-\u0584]\u0305'
        r'|[\u0391-\u03A1\u03A3-\u03A9\u03B1-\u03C9'
        r'\u03D8\u03DA\u03DB\u03DF\u03E0\u03E1]+\u0374'
        r'|\u0375[\u0391-\u03A1\u03A3-\u03A9\u03B1-\u03C9'
        r'\u03D8\u03DA\u03DB\u03DF\u03E0\u03E1]'
        r'|[\u05D0-\u05EA]+\u05F3'
        r'|[\u2460-\u2473\u24EA]'
        r'|[\u2474-\u2487]'
        r'|[\u2488-\u249B]'
        r'|[\u24F5-\u24FE]'
        r'|[\u2160-\u2188]'
        r'|[IVXLCDMivxlcdm'
        r'\uFF29\uFF36\uFF38\uFF2C\uFF23\uFF24\uFF2D'
        r'\uFF49\uFF56\uFF78\uFF6C\uFF63\uFF64\uFF6D'
        r'\u2160-\u2188][\u200B-\u200D\uFEFF]*'
        r'[\u0305\u033F])+'),
    (m) {
      final text = m.group(0)!;
      final hasScript = text.runes.any((c) =>
          (c >= 0x0531 && c <= 0x0584) ||
          c == 0x0374 ||
          c == 0x0375 ||
          c == 0x05F3 ||
          (c >= 0x2460 && c <= 0x2473) ||
          (c >= 0x2474 && c <= 0x2487) ||
          (c >= 0x2488 && c <= 0x249B) ||
          (c >= 0x24F5 && c <= 0x24FE) ||
          c == 0x24EA);
      final hasRomanMark =
          text.contains('\u0305') || text.contains('\u033F');
      final hasRoman = text.runes.any((c) =>
          'IVXLCDMivxlcdm'.contains(String.fromCharCode(c)) ||
          (c >= 0x2160 && c <= 0x2188) ||
          (c >= 0xFF00 && c < 0xFF5F));
      // Armenian overline sendiri memakai U+0305:
      // tanpa huruf Roman, ini bentuk murni. Dua
      // keluarga skrip berbeda berdampingan juga
      // campuran, walau tanpa Roman.
      final families = <int>{
        for (final c in text.runes)
          if (c >= 0x0531 && c <= 0x0584)
            1
          else if (c == 0x0374 || c == 0x0375)
            2
          else if (c == 0x05F3)
            3
          else if ((c >= 0x2460 && c <= 0x2473) || c == 0x24EA)
            4
          else if (c >= 0x2474 && c <= 0x2487)
            5
          else if (c >= 0x2488 && c <= 0x249B)
            6
          else if (c >= 0x24F5 && c <= 0x24FE)
            7,
      };
      // Siklus77 jarum76: parenthesized numeral keluarga
      // sendiri dan Roman Unicode polos tanpa mark juga
      // campuran dua sistem berdampingan skrip lain.
      final hasRomanUnicode =
          text.runes.any((c) => c >= 0x2160 && c <= 0x2188);
      if (!hasScript ||
          (families.length < 2 &&
              !(hasRoman && hasRomanMark) &&
              !hasRomanUnicode)) {
        return text;
      }
      return 'scriptinvalid${text.runes.join('x')}';
    },
  );
  // Siklus57: huruf numeral dengan tanda numeral
  // (Greek alpha+U+0374, Hebrew alef+U+05F3) membawa
  // nilainya; huruf polos tidak di-fold karena
  // huruf biasa di judul skrip itu.
  // Siklus79 jarum78: rentang penuh nilai numeral
  // benar (Greek kappa=20/lambda=30/iota=10, bukan
  // posisi alfabet; Hebrew kaf=20), majemuk tanda
  // akhir dijumlah (ka+0374=21, kaf-alef+05F3=21).
  // Siklus80: Greek kapital nilai sama huruf kecil
  // (Kappa=20, stigma/koppa/sampi kapital 6/90/900).
  const greekValues = <int, int>{
    0x03B1: 1, 0x03B2: 2, 0x03B3: 3, 0x03B4: 4, 0x03B5: 5,
    0x03DB: 6, 0x03B6: 7, 0x03B7: 8, 0x03B8: 9, 0x03B9: 10,
    0x03BA: 20, 0x03BB: 30, 0x03BC: 40, 0x03BD: 50, 0x03BE: 60,
    0x03BF: 70, 0x03C0: 80, 0x03DF: 90, 0x03C1: 100,
    0x03C2: 200, 0x03C3: 200, 0x03C4: 300, 0x03C5: 400,
    0x03C6: 500, 0x03C7: 600, 0x03C8: 700, 0x03C9: 800,
    0x03E1: 900,
    0x0391: 1, 0x0392: 2, 0x0393: 3, 0x0394: 4, 0x0395: 5,
    0x03DA: 6, 0x0396: 7, 0x0397: 8, 0x0398: 9, 0x0399: 10,
    0x039A: 20, 0x039B: 30, 0x039C: 40, 0x039D: 50, 0x039E: 60,
    0x039F: 70, 0x03A0: 80, 0x03D8: 90, 0x03A1: 100,
    0x03A3: 200, 0x03A4: 300, 0x03A5: 400, 0x03A6: 500,
    0x03A7: 600, 0x03A8: 700, 0x03A9: 800, 0x03E0: 900,
  };
  // Siklus84: 0375+huruf = nilai huruf x1000; ekor
  // huruf+0374 sesudahnya dijumlah satu fold
  // (0375+alpha beta0374 = 1002, bukan 1000 lalu 2).
  // Tanda ganda 0375+huruf+0374 rusak fail-closed.
  raw = raw.replaceAllMapped(
    RegExp(r'\u0375([\u0391-\u03A1\u03A3-\u03A9\u03B1-\u03C9'
        r'\u03D8\u03DA\u03DB\u03DF\u03E0\u03E1])'
        r'(\u0374|([\u0391-\u03A1\u03A3-\u03A9\u03B1-\u03C9'
        r'\u03D8\u03DA\u03DB\u03DF\u03E0\u03E1]+)\u0374)?'),
    (m) {
      if (m.group(2) == '\u0374') {
        return 'scriptinvalid${m.group(0)!.runes.join('x')}';
      }
      final tail = m.group(3);
      final tailValue = tail == null
          ? 0
          : tail.runes.fold(0, (sum, c) => sum + (greekValues[c] ?? 0));
      return '${(greekValues[m.group(1)!.runes.first] ?? 0) * 1000 + tailValue}';
    },
  );
  raw = raw.replaceAllMapped(
    RegExp(r'([\u0391-\u03A1\u03A3-\u03A9\u03B1-\u03C9'
        r'\u03D8\u03DA\u03DB\u03DF\u03E0\u03E1]+)\u0374'),
    (m) =>
        '${m.group(1)!.runes.fold(0, (sum, c) => sum + (greekValues[c] ?? 0))}',
  );
  const hebrewValues = <int, int>{
    0x05D0: 1, 0x05D1: 2, 0x05D2: 3, 0x05D3: 4, 0x05D4: 5,
    0x05D5: 6, 0x05D6: 7, 0x05D7: 8, 0x05D8: 9, 0x05D9: 10,
    0x05DA: 20, 0x05DB: 20, 0x05DC: 30, 0x05DD: 40, 0x05DE: 40,
    0x05DF: 50, 0x05E0: 50, 0x05E1: 60, 0x05E2: 70,
    0x05E3: 80, 0x05E4: 80, 0x05E5: 90, 0x05E6: 90,
    0x05E7: 100, 0x05E8: 200, 0x05E9: 300, 0x05EA: 400,
  };
  raw = raw.replaceAllMapped(
    RegExp(r'([\u05D0-\u05EA]+)\u05F3'),
    (m) =>
        '${m.group(1)!.runes.fold(0, (sum, c) => sum + (hebrewValues[c] ?? 0))}',
  );
  // Siklus58: Armenian numeral bertanda overline
  // (U+0305) membawa nilainya - 36 huruf pertama
  // 1-9/10-90/100-900/1000-9000, majemuk bertanda
  // tiap huruf dijumlah (10+1=11, bukan 101);
  // huruf polos tidak di-fold (huruf biasa).
  raw = raw.replaceAllMapped(
    RegExp(r'(?:[\u0531-\u0554\u0561-\u0584]\u0305)+'),
    (m) {
      var sum = 0;
      for (final c in m.group(0)!.runes) {
        if (c == 0x0305) continue;
        final idx = c >= 0x0561 ? c - 0x0561 : c - 0x0531;
        var mag = 1;
        for (var i = 0; i < idx ~/ 9; i++) {
          mag *= 10;
        }
        sum += (idx % 9 + 1) * mag;
      }
      return '$sum';
    },
  );
  // Siklus66 jarum66: Roman majemuk berurutan
  // (\u2180\u2180) adalah jumlah nilainya (2000),
  // bukan konkatenasi digit fold per karakter.
  // Siklus67 jarum67: majemuk standar subtraktif
  // (\u2160\u2164=4, bukan 6) dinilai kanonis;
  // bentuk tak valid (\u2164\u2164, \u2160\u216C)
  // fail-closed sebagai token khasnya sendiri,
  // bukan meminjam nomor polos mana pun. Campuran
  // arkais tetap aditif (sistem arkais memang
  // penjumlahan), campuran ASCII di luar run ini
  // konkatenasi digit fold seperti numeral lain
  // (\u21801=10001, bukan 1001/1).
  // Siklus69 jarum69: vinculum (U+0305 di tiap numeral)
  // mengalikan x1000 (\u2164\u0305=5000, bukan 5 yang
  // dipinjam sesudah combining mark dibuang di bawah).
  // Campuran overline sebagian fail-closed token khas.
  // Siklus70 jarum70: vinculum ganda (U+033F di tiap
  // numeral) mengalikan x1000000 (\u2164\u033F=5000000,
  // bukan 5/5000). Campuran jenis overline, overline
  // sebagian, dan mark bertumpuk satu numeral semuanya
  // fail-closed token khas, bukan meminjam nomor polos.
  // Siklus75 jarum74: normalisasi circled/mathematical
  // dipindah sebelum pass campuran supaya campuran
  // circled/mathematical + numeral Unicode bertanda
  // dinilai satu run, bukan konkatenasi dua pass.
  // Siklus72-plum residual: bentuk circled (U+24CB)
  // dan mathematical (U+1D415 dst) huruf Roman yang
  // sama dilipat fold di bawah jadi huruf ASCII, tapi
  // vinculum-nya dibuang lebih dulu sehingga meminjam
  // nilai polos (5, bukan 5000). Normalisasi tujuh
  // huruf itu ke ASCII di pintu ini (cermin fold
  // circled/mathematical di bawah; run polos tak
  // berubah makna) supaya pass vinculum menilai
  // seragam/sebagian/tak-kanonis sama seperti ASCII.
  raw = String.fromCharCodes(raw.runes.map((c) {
    int? offset;
    if (c >= 0x24B6 && c <= 0x24CF) {
      offset = c - 0x24B6;
    } else if (c >= 0x24D0 && c <= 0x24E9) {
      offset = c - 0x24D0;
    } else {
      for (final base in const [
        0x1D400, 0x1D434, 0x1D468, 0x1D49C, 0x1D4D0,
        0x1D504, 0x1D538, 0x1D56C, 0x1D5A0, 0x1D5D4,
        0x1D608, 0x1D63C, 0x1D670,
      ]) {
        if (c >= base && c < base + 52) offset = (c - base) % 26;
      }
    }
    if (offset == null ||
        !const {2, 3, 8, 11, 12, 21, 23}.contains(offset)) {
      return c;
    }
    return 0x41 + offset;
  }));
  // Siklus74 jarum73: run bertanda campuran huruf
  // ASCII + numeral Unicode (I+mark + numeral-V+mark)
  // dinilai satu run seperti campuran circled/
  // mathematical siklus72; sebelumnya pass numeral
  // Unicode memakan numeral bertandanya sendiri lalu
  // huruf ASCII konkatenasi digit (1000+5000), bukan
  // IV x1000=4000. Joiner tak-terlihat di numeral
  // Unicode (numeral-V+ZWJ+mark) sama akar siklus73:
  // mark jangan dibuang lalu numeral meminjam 5.
  // Run murni ASCII / murni Unicode tanpa joiner
  // diserahkan pass di bawah; campuran polos tanpa
  // mark tetap konkatenasi fold siklus67. Sebagian/
  // jenis campur/tak-kanonis fail-closed token khas.
  raw = raw.replaceAllMapped(
    RegExp(r'(?:(?:[IVXLCDMivxlcdm'
        r'\uFF29\uFF36\uFF38\uFF2C\uFF23\uFF24\uFF2D'
        r'\uFF49\uFF56\uFF78\uFF6C\uFF63\uFF64\uFF6D]'
        r'|[\u2160-\u2188])'
        r'[\u200B-\u200D\uFEFF]*[\u0305\u033F]*'
        r'[\u200B-\u200D\uFEFF]*)+'),
    (m) {
      final text = m.group(0)!;
      final hasMark =
          text.contains('\u0305') || text.contains('\u033F');
      final hasUnicode =
          text.runes.any((c) => c >= 0x2160 && c <= 0x2188);
      final hasAscii = text.runes.any((c) =>
          'IVXLCDMivxlcdm'.contains(String.fromCharCode(c)) ||
          (c >= 0xFF00 && c < 0xFF5F));
      final hasJoiner = text.runes.any(
          (c) => (c >= 0x200B && c <= 0x200D) || c == 0xFEFF);
      if (!hasMark || !hasUnicode || (!hasAscii && !hasJoiner)) {
        return text;
      }
      const unitLetters = [
        'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII',
        'IX', 'X', 'XI', 'XII', 'L', 'C', 'D', 'M',
      ];
      const letterValues = {
        'I': 1, 'V': 5, 'X': 10, 'L': 50,
        'C': 100, 'D': 500, 'M': 1000,
      };
      const archaicValues = [
        1000, 5000, 10000, 100, 100, 6, 50, 50000, 100000,
      ];
      final letters = <String>[];
      final marks = <String>[];
      final unitValues = <int>[];
      var hasArchaic = false;
      var unitStart = 0;
      for (final c in text.runes) {
        if ((c >= 0x200B && c <= 0x200D) || c == 0xFEFF) {
          continue;
        } else if (c == 0x0305 || c == 0x033F) {
          final sig = c == 0x0305 ? '5' : 'F';
          for (var i = unitStart; i < marks.length; i++) {
            marks[i] = marks[i] == '0' ? sig : '${marks[i]}$sig';
          }
        } else {
          unitStart = marks.length;
          if (c >= 0x2180 && c <= 0x2188) {
            // Siklus75: arkais campuran ASCII/fullwidth/
            // circled bertanda aditif satu run (sistem
            // arkais penjumlahan), bukan konkatenasi.
            hasArchaic = true;
            unitValues.add(archaicValues[c - 0x2180]);
            marks.add('0');
            continue;
          }
          final expanded = c >= 0x2160 && c <= 0x217F
              ? unitLetters[c - (c >= 0x2170 ? 0x2170 : 0x2160)]
              : String.fromCharCode(c >= 0xFF00 ? c - 0xFEE0 : c)
                  .toUpperCase();
          var unitValue = 0;
          for (final l in expanded.split('')) {
            letters.add(l);
            marks.add('0');
            unitValue += letterValues[l]!;
          }
          // Nilai unit prakomposisi subtraktif (IV=4)
          // untuk jumlah aditif campuran arkais.
          if (expanded.length > 1) {
            var total = 0;
            for (var i = 0; i < expanded.length; i++) {
              final v = letterValues[expanded[i]]!;
              final next = i + 1 < expanded.length
                  ? letterValues[expanded[i + 1]]!
                  : 0;
              total += v < next ? -v : v;
            }
            unitValue = total;
          }
          unitValues.add(unitValue);
        }
      }
      final vals = [for (final l in letters) letterValues[l]!];
      final uniform = marks.every((sig) => sig == marks.first);
      if (hasArchaic) {
        if (!uniform ||
            (marks.first != '5' && marks.first != 'F')) {
          return 'romaninvalid${unitValues.join('x')}'
              'v${marks.join('-')}';
        }
        final sum = unitValues.fold(0, (a, b) => a + b);
        return '${sum * (marks.first == '5' ? 1000 : 1000000)}';
      }
      final expanded = letters.join();
      final canonical = RegExp(
        r'^M{0,3}(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})'
        r'(IX|IV|V?I{0,3})$',
      );
      if (!uniform ||
          (marks.first != '5' && marks.first != 'F') ||
          !canonical.hasMatch(expanded)) {
        return 'romaninvalid${vals.join('x')}v${marks.join('-')}';
      }
      var total = 0;
      for (var i = 0; i < expanded.length; i++) {
        final v = letterValues[expanded[i]]!;
        final next = i + 1 < expanded.length
            ? letterValues[expanded[i + 1]]!
            : 0;
        total += v < next ? -v : v;
      }
      return '${total * (marks.first == '5' ? 1000 : 1000000)}';
    },
  );
  raw = raw.replaceAllMapped(
    RegExp(r'(?:[\u2160-\u2188][\u0305\u033F]*){2,}'
        r'|[\u2160-\u2188][\u0305\u033F]+'),
    (m) {
      const values = [
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12,
        50, 100, 500, 1000,
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12,
        50, 100, 500, 1000,
        1000, 5000, 10000, 100, 100, 6, 50, 50000,
        100000,
      ];
      final runes = <int>[];
      final marks = <String>[];
      for (final c in m.group(0)!.runes) {
        if (c == 0x0305 || c == 0x033F) {
          final sig = c == 0x0305 ? '5' : 'F';
          marks[marks.length - 1] =
              marks.last == '0' ? sig : '${marks.last}$sig';
        } else {
          runes.add(c);
          marks.add('0');
        }
      }
      final vals = [for (final c in runes) values[c - 0x2160]];
      final marked = marks.where((sig) => sig != '0').length;
      final uniform = marks.every((sig) => sig == marks.first);
      if (marked > 0 &&
          (!uniform || (marks.first != '5' && marks.first != 'F'))) {
        return 'romaninvalid${vals.join('x')}v${marks.join('-')}';
      }
      final mult = marked == 0
          ? 1
          : marks.first == '5'
              ? 1000
              : 1000000;
      if (runes.any((c) => c >= 0x2180)) {
        return '${vals.fold(0, (a, b) => a + b) * mult}';
      }
      // Perluas numeral prakomposisi (2/3/4/6-9/11/12)
      // ke hurufnya, lalu validasi bentuk kanonis.
      const letters = {
        1: 'I', 2: 'II', 3: 'III', 4: 'IV', 5: 'V',
        6: 'VI', 7: 'VII', 8: 'VIII', 9: 'IX', 10: 'X',
        11: 'XI', 12: 'XII', 50: 'L', 100: 'C',
        500: 'D', 1000: 'M',
      };
      final expanded = vals.map((v) => letters[v]!).join();
      final canonical = RegExp(
        r'^M{0,3}(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})'
        r'(IX|IV|V?I{0,3})$',
      );
      if (!canonical.hasMatch(expanded)) {
        return 'romaninvalid${vals.join('x')}';
      }
      const letterValues = {
        'I': 1, 'V': 5, 'X': 10, 'L': 50,
        'C': 100, 'D': 500, 'M': 1000,
      };
      var total = 0;
      for (var i = 0; i < expanded.length; i++) {
        final v = letterValues[expanded[i]]!;
        final next = i + 1 < expanded.length
            ? letterValues[expanded[i + 1]]!
            : 0;
        total += v < next ? -v : v;
      }
      return '${total * mult}';
    },
  );
  // Siklus71 jarum71: vinculum notasi baku di huruf
  // ASCII (V+U+0305=5000, V+U+033F=5000000) sama seperti
  // numeral Unicode di atas; sebelumnya mark dibuang dan
  // huruf meminjam nilai polosnya (5). Campuran sebagian/
  // jenis/bertumpuk dan bentuk tak kanonis fail-closed
  // token khas; run tanpa mark tidak diubah.
  // Siklus72 jarum72: ejaan fullwidth huruf yang sama
  // (U+FF36+U+0305) dilipat NFKC penerima jadi V+mark,
  // tapi di sini mark dibuang dan fullwidth dilipat
  // sesudahnya jadi nilai polos 5; fold di pintu sama.
  // Siklus73 jarum72 sisa: joiner tak-terlihat
  // (ZWSP/ZWNJ/ZWJ/BOM) antara huruf dan mark sama
  // akar - penerima membuang joiner, mark jangan
  // dibuang di sini lalu huruf meminjam nilai polos.
  // Joiner tanpa mark tidak mengubah run.
  raw = raw.replaceAllMapped(
    RegExp(r'(?:[IVXLCDMivxlcdm'
        r'\uFF29\uFF36\uFF38\uFF2C\uFF23\uFF24\uFF2D'
        r'\uFF49\uFF56\uFF78\uFF6C\uFF63\uFF64\uFF6D]'
        r'[\u200B-\u200D\uFEFF]*[\u0305\u033F]*'
        r'[\u200B-\u200D\uFEFF]*)+'),
    (m) {
      final text = m.group(0)!;
      if (!text.contains('\u0305') && !text.contains('\u033F')) {
        // Joiner saja dibuang supaya huruf polos dinilai
        // pass Roman di bawah sama seperti tanpa joiner.
        return text.replaceAll(
            RegExp(r'[\u200B-\u200D\uFEFF]'), '');
      }
      const letterValues = {
        'I': 1, 'V': 5, 'X': 10, 'L': 50,
        'C': 100, 'D': 500, 'M': 1000,
      };
      final letters = <String>[];
      final marks = <String>[];
      for (final c in text.runes) {
        if ((c >= 0x200B && c <= 0x200D) || c == 0xFEFF) {
          continue;
        } else if (c == 0x0305 || c == 0x033F) {
          final sig = c == 0x0305 ? '5' : 'F';
          marks[marks.length - 1] =
              marks.last == '0' ? sig : '${marks.last}$sig';
        } else {
          letters.add(String.fromCharCode(
                  c >= 0xFF00 ? c - 0xFEE0 : c)
              .toUpperCase());
          marks.add('0');
        }
      }
      final vals = [for (final l in letters) letterValues[l]!];
      final uniform = marks.every((sig) => sig == marks.first);
      final expanded = letters.join();
      final canonical = RegExp(
        r'^M{0,3}(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})'
        r'(IX|IV|V?I{0,3})$',
      );
      if (!uniform ||
          (marks.first != '5' && marks.first != 'F') ||
          !canonical.hasMatch(expanded)) {
        return 'romaninvalid${vals.join('x')}v${marks.join('-')}';
      }
      var total = 0;
      for (var i = 0; i < expanded.length; i++) {
        final v = letterValues[expanded[i]]!;
        final next = i + 1 < expanded.length
            ? letterValues[expanded[i + 1]]!
            : 0;
        total += v < next ? -v : v;
      }
      return '${total * (marks.first == '5' ? 1000 : 1000000)}';
    },
  );
  final out = StringBuffer();
  for (final c in raw.runes) {
    // Format/combining marks carry no title identity.
    if ((c >= 0x0300 && c <= 0x036F) ||
        c == 0x061C ||
        c == 0x180E ||
        (c >= 0x200B && c <= 0x200F) ||
        (c >= 0x202A && c <= 0x202E) ||
        (c >= 0x2060 && c <= 0x2064) ||
        (c >= 0x2066 && c <= 0x206F) ||
        c == 0xFEFF ||
        c == 0x00AD ||
        (c >= 0xFE00 && c <= 0xFE0F) ||
        c == 0xE0001 ||
        (c >= 0xE0020 && c <= 0xE007F) ||
        // Siklus56: VS supplement, Mongolian FVS,
        // interlinear, combining enclosing (keycap).
        (c >= 0xE0100 && c <= 0xE01EF) ||
        (c >= 0x180B && c <= 0x180D) ||
        (c >= 0xFFF9 && c <= 0xFFFB) ||
        (c >= 0x20D0 && c <= 0x20F0)) {
      continue;
    }
    // Unicode spaces are the plain space.
    if (c == 0x00A0 ||
        c == 0x1680 ||
        (c >= 0x2000 && c <= 0x200A) ||
        c == 0x202F ||
        c == 0x205F ||
        c == 0x3000) {
      out.writeCharCode(0x20);
      continue;
    }
    // Fullwidth ASCII.
    if (c >= 0xFF01 && c <= 0xFF5E) {
      out.writeCharCode(c - 0xFEE0);
      continue;
    }
    // Decimal digit blocks with the same values.
    var digit = -1;
    for (final base in digitBases) {
      if (c >= base && c <= base + 9) digit = c - base;
    }
    if (digit >= 0) {
      out.writeCharCode(0x30 + digit);
      continue;
    }
    // Superscript/subscript/circled digits.
    if (c == 0x2070 || c == 0x24EA) {
      out.writeCharCode(0x30);
      continue;
    }
    if (c == 0x00B9) {
      out.writeCharCode(0x31);
      continue;
    }
    if (c == 0x00B2) {
      out.writeCharCode(0x32);
      continue;
    }
    if (c == 0x00B3) {
      out.writeCharCode(0x33);
      continue;
    }
    if (c >= 0x2074 && c <= 0x2079) {
      out.writeCharCode(0x34 + c - 0x2074);
      continue;
    }
    if (c >= 0x2080 && c <= 0x2089) {
      out.writeCharCode(0x30 + c - 0x2080);
      continue;
    }
    if (c >= 0x2460 && c <= 0x2468) {
      out.writeCharCode(0x31 + c - 0x2460);
      continue;
    }
    // Siklus56: circled 10-20, parenthesized 1-20 dan
    // numeral CJK membawa nilainya.
    if (c >= 0x2469 && c <= 0x2473) {
      out.write('${c - 0x2469 + 10}');
      continue;
    }
    if (c >= 0x2474 && c <= 0x247C) {
      out.writeCharCode(0x31 + c - 0x2474);
      continue;
    }
    if (c >= 0x247D && c <= 0x2487) {
      out.write('${c - 0x247D + 10}');
      continue;
    }
    // Siklus78 jarum77: dotted circled 1-20 dan
    // double-circled 1-10 membawa nilainya sama;
    // campuran keluarga lain fail-closed pass atas.
    if (c >= 0x2488 && c <= 0x2490) {
      out.writeCharCode(0x31 + c - 0x2488);
      continue;
    }
    if (c >= 0x2491 && c <= 0x249B) {
      out.write('${c - 0x2491 + 10}');
      continue;
    }
    if (c >= 0x24F5 && c <= 0x24FD) {
      out.writeCharCode(0x31 + c - 0x24F5);
      continue;
    }
    if (c == 0x24FE) {
      out.write('10');
      continue;
    }
    const cjkNumeral = {
      0x4E00: '1', 0x4E8C: '2', 0x4E09: '3',
      0x56DB: '4', 0x4E94: '5', 0x516D: '6',
      0x4E03: '7', 0x516B: '8', 0x4E5D: '9',
      0x5341: '10', 0x58F1: '1', 0x8D30: '2',
      0x53C1: '3', 0x8086: '4', 0x4F0D: '5',
      0x9646: '6', 0x67D2: '7', 0x634C: '8',
      0x7396: '9', 0x62FE: '10',
    };
    final cjk = cjkNumeral[c];
    if (cjk != null) {
      out.write(cjk);
      continue;
    }
    // Siklus57: numeral non-Nd membawa nilainya -
    // Kaktovik, counting rod, Aegean, Tamil
    // sepuluh/seratus/seribu, pecahan vulgar.
    if (c >= 0x1D2C0 && c <= 0x1D2D3) {
      out.write('${c - 0x1D2C0}');
      continue;
    }
    if (c >= 0x1D360 && c <= 0x1D368) {
      out.write('${c - 0x1D35F}');
      continue;
    }
    if (c >= 0x1D369 && c <= 0x1D371) {
      out.write('${(c - 0x1D368) * 10}');
      continue;
    }
    if (c >= 0x10107 && c <= 0x1010F) {
      out.write('${c - 0x10106}');
      continue;
    }
    if (c >= 0x10110 && c <= 0x10118) {
      out.write('${(c - 0x1010F) * 10}');
      continue;
    }
    if (c >= 0x10119 && c <= 0x10121) {
      out.write('${(c - 0x10118) * 100}');
      continue;
    }
    if (c >= 0x10122 && c <= 0x1012A) {
      out.write('${(c - 0x10121) * 1000}');
      continue;
    }
    if (c >= 0x1012B && c <= 0x10133) {
      out.write('${(c - 0x1012A) * 10000}');
      continue;
    }
    const tamilNumeral = {0x0BF0: '10', 0x0BF1: '100', 0x0BF2: '1000'};
    final tamil = tamilNumeral[c];
    if (tamil != null) {
      out.write(tamil);
      continue;
    }
    const fractionNumeral = {
      0x00BC: '0.25', 0x00BD: '0.5', 0x00BE: '0.75',
      0x2150: '0.142857', 0x2151: '0.111111',
      0x2152: '0.1', 0x2153: '0.333333',
      0x2154: '0.666667', 0x2155: '0.2',
      0x2156: '0.4', 0x2157: '0.6', 0x2158: '0.8',
      0x2159: '0.166667', 0x215A: '0.833333',
      0x215B: '0.125', 0x215C: '0.375',
      0x215D: '0.625', 0x215E: '0.875',
    };
    final fraction = fractionNumeral[c];
    if (fraction != null) {
      out.write(fraction);
      continue;
    }
    // Circled letters.
    if (c >= 0x24B6 && c <= 0x24CF) {
      out.writeCharCode(0x41 + c - 0x24B6);
      continue;
    }
    if (c >= 0x24D0 && c <= 0x24E9) {
      out.writeCharCode(0x61 + c - 0x24D0);
      continue;
    }
    // Siklus89 jarum88: letterlike/parenthesized/
    // squared murni fold huruf ASCII-nya (definisi
    // compatLetter yang sama dengan scan campuran).
    final compat = compatLetter(c);
    if (compat != null) {
      out.writeCharCode(compat);
      continue;
    }
    // Roman numerals I-XII + L/C/D/M, either case
    // (siklus58b: yang besar belum ter-fold).
    if ((c >= 0x2160 && c <= 0x216F) ||
        (c >= 0x2170 && c <= 0x217F)) {
      // The numeral character carries its value;
      // the discriminator reads values, not letters.
      const roman = [
        '1', '2', '3', '4', '5', '6',
        '7', '8', '9', '10', '11', '12',
        '50', '100', '500', '1000',
      ];
      out.write(roman[c - (c >= 0x2170 ? 0x2170 : 0x2160)]);
      continue;
    }
    // Siklus65: Roman arkais 1000/5000/10000
    // + reversed-C (100) membawa nilainya sama.
    // Siklus66: sisa blok 2185-2188 (6/50/50000/
    // 100000) nilai sama, jangan tertinggal.
    if (c >= 0x2180 && c <= 0x2188) {
      const archaic = [
        '1000', '5000', '10000', '100', '100',
        '6', '50', '50000', '100000',
      ];
      out.write(archaic[c - 0x2180]);
      continue;
    }
    // Mathematical alphanumeric letters/digits.
    var math = -1;
    for (final base in const [
      0x1D400, 0x1D434, 0x1D468, 0x1D49C, 0x1D4D0,
      0x1D504, 0x1D538, 0x1D56C, 0x1D5A0, 0x1D5D4,
      0x1D608, 0x1D63C, 0x1D670,
    ]) {
      if (c >= base && c < base + 52) {
        final offset = c - base;
        math = offset < 26 ? 0x41 + offset : 0x61 + offset - 26;
      }
    }
    if (c >= 0x1D7CE && c <= 0x1D7FF) {
      math = 0x30 + (c - 0x1D7CE) % 10;
    }
    if (math >= 0) {
      out.writeCharCode(math);
      continue;
    }
    out.writeCharCode(c);
  }
  var folded = out.toString().trim();
  // A title that is only a bracket unwraps, repeatedly.
  while (folded.length >= 2) {
    final open = folded[0];
    final close = folded[folded.length - 1];
    final pair = (open == '[' && close == ']') ||
        (open == '(' && close == ')') ||
        (open == '{' && close == '}') ||
        // Siklus56: kurung CJK utuh sama.
        (open == '\u3010' && close == '\u3011') ||
        (open == '\u300C' && close == '\u300D') ||
        (open == '\u300E' && close == '\u300F') ||
        (open == '\u300A' && close == '\u300B') ||
        (open == '\u3008' && close == '\u3009') ||
        // Siklus57: kurung lain utuh sama.
        (open == '\u00AB' && close == '\u00BB') ||
        (open == '\u3014' && close == '\u3015') ||
        (open == '\uFF62' && close == '\uFF63') ||
        // Siklus58: kurung lain utuh sama.
        (open == '\u2997' && close == '\u2998') ||
        (open == '\u27E8' && close == '\u27E9') ||
        (open == '\u27E6' && close == '\u27E7') ||
        (open == '\u2983' && close == '\u2984') ||
        // Siklus65: kurung superscript/subscript/
        // ornamen utuh sama.
        (open == '\u207D' && close == '\u207E') ||
        (open == '\u208D' && close == '\u208E') ||
        (open == '\u2768' && close == '\u2769') ||
        (open == '\u276A' && close == '\u276B') ||
        (open == '\u2985' && close == '\u2986') ||
        // Siklus66: kurung ornamen/sudut lain utuh.
        (open == '\u276C' && close == '\u276D') ||
        (open == '\u276E' && close == '\u276F') ||
        (open == '\u27EA' && close == '\u27EB') ||
        (open == '\u2987' && close == '\u2988');
    if (!pair) break;
    final inner = folded.substring(1, folded.length - 1).trim();
    // Siklus66 jarum66: kurung bersarang seimbang
    // (((ED 1))) unwrap berulang; tak seimbang
    // ((ED 1) / (Alpha) (Beta) tetap berhenti.
    var depth = 0;
    var balanced = true;
    for (final ch in inner.split('')) {
      if (ch == open) depth++;
      if (ch == close) depth--;
      if (depth < 0) balanced = false;
    }
    if (!balanced || depth != 0) break;
    folded = inner;
  }
  // A dash/slash/underscore/colon between a kind
  // word or alias and its number (`ED-1`, `ED/1`,
  // `ED_1`, `ED:1`, en-dash spelling) is the same
  // kind+number; narrow to that join so segment
  // boundaries (`Alpha - Live`) stay intact and
  // the name shape `Ed-1` never joins.
  folded = folded.replaceAllMapped(
    RegExp(
      r'\b(part|pt|chapter|chpt|chap|chp|ch|vol|volume|episode|ep|disc|disk|act'
      r'|take|session|version|outtake|opening|ending)'
      r'[-\u2013\u2014/_:\u00B7\u2022~|;\u3001\\+= >\u0027\u0022@#%&*$^`?!<]([0-9])',
      caseSensitive: false,
    ),
    (m) => '${m.group(1)} ${m.group(2)}',
  );
  // Siklus57: End1 alias fused ending yang sama
  // (kapital-End saja; nama Ed1 tetap bukan).
  folded = folded.replaceAllMapped(
    RegExp(r'\bEnd([0-9])'),
    (m) => 'Ending ${m.group(1)}',
  );
  folded = folded.replaceAllMapped(
    RegExp(r'\b(OP|ED|op|ed|Op|oP|eD)[-\u2013\u2014/_:\u00B7\u2022~|;\u3001\\+= >\u0027\u0022@#%&*$^`?!<]([0-9])'),
    (m) => '${m.group(1)} ${m.group(2)}',
  );
  // Siklus65: nomor berkurung menempel kind/alias
  // (`ED(1)`, `ED[1]`, `Ending (1)`) adalah
  // kind+nomor yang sama; nama `Ed(1)` tidak ikut.
  folded = folded.replaceAllMapped(
    RegExp(
      r'\b(part|pt|chapter|chpt|chap|chp|ch|vol|volume|episode|ep|disc|disk|act'
      r'|take|session|version|outtake|opening|ending)'
      r'[ \t]*[\(\[\{]([0-9][0-9.,]*[a-zA-Z]?)[ \t]*[\)\]\}]',
      caseSensitive: false,
    ),
    (m) => '${m.group(1)} ${m.group(2)}',
  );
  folded = folded.replaceAllMapped(
    RegExp(
      r'\b(OP|ED|op|ed|Op|oP|eD)'
      r'[ \t]*[\(\[\{]([0-9][0-9.,]*[a-zA-Z]?)[ \t]*[\)\]\}]',
    ),
    (m) => '${m.group(1)} ${m.group(2)}',
  );
  return folded;
}

bool echoLrclibTitleMatches(String a, String b) {
  a = _foldFullwidthTitle(a);
  b = _foldFullwidthTitle(b);
  // A part/volume/episode/disc/act number discriminates
  // different songs even when the base title is shared:
  // `Alpha - Part 2` and `Alpha - Part 3`, `Alpha - Vol. 2`
  // and `Alpha - Vol. 3`, `Alpha - Part Two` and
  // `Alpha - Part Three` (or the bracketed spellings) are
  // not the same recording, however the cores intersect
  // (review silang 32 probe). One-sided numbers keep
  // matching - LRCLIB often stores the plain title only.
  final partsA = _titlePartNumbers(a);
  final partsB = _titlePartNumbers(b);
  for (final kind in partsA.keys) {
    final other = partsB[kind];
    if (other != null && (partsA[kind] ?? const <String>{}).intersection(other).isEmpty) {
      return false;
    }
  }
  // The discriminator KIND itself discriminates, numbered
  // or not (review silang 35): `Alpha - Opening` matched
  // `Alpha - Ending`, `Opening 1` matched `Ending 1` and
  // `Outtake 1` matched `Take 1`, because only same-kind
  // numbers were compared and the shared core `alpha`
  // carried the match - an opening and an ending of one
  // work are different songs with different lyrics. Both
  // sides naming a discriminator kind with no kind in
  // common is a different recording; one-sided kinds keep
  // matching the plain title LRCLIB usually stores.
  // Siklus46: a letter tail on the same kind+number
  // discriminates too (`Alpha - Pt2a` matched
  // `Alpha - Pt2` on the shared core; a sub-part is a
  // different recording, like `OP1a` vs `OP1`).
  final tailsA = _titleKindTails(a);
  final tailsB = _titleKindTails(b);
  for (final key in tailsA.keys) {
    final other = tailsB[key];
    if (other != null && other != tailsA[key]) return false;
  }
  final kindsA = _titleDiscriminatorKinds(a, partsA);
  final kindsB = _titleDiscriminatorKinds(b, partsB);
  if (kindsA.isNotEmpty &&
      kindsB.isNotEmpty &&
      kindsA.intersection(kindsB).isEmpty) {
    return false;
  }
  final coresA = _titleCores(a);
  final coresB = _titleCores(b);
  if (coresA.isEmpty || coresB.isEmpty) return false;
  final shared = coresA.intersection(coresB);
  if (shared.isEmpty) return false;
  // A shared core that is only a generic word proves
  // nothing when either title has a real core besides
  // it: `Alpha - Ed` and `Beta - Ed` share `ed`, and
  // `Alpha - Ed` is not the whole title `Ed` (review
  // silang 36, segmen generik-tunggal). Two titles that
  // are ONLY generic (`Live`/`Live`, `OP`/`OP`) still
  // match themselves through the generic-core fallback.
  bool hasRealCore(Set<String> cores) =>
      cores.any((c) => !_genericTitleWords.contains(c));
  if (shared.every(_genericTitleWords.contains) &&
      (hasRealCore(coresA) || hasRealCore(coresB))) {
    return false;
  }
  // Same guard, multiword form (review silang 37):
  // a shared core that is only a non-first segment
  // opening with an unproven generic word
  // (`Alpha - Ed Sheeran` / `Beta - Ed Sheeran`,
  // `Alpha - Piano Man` / `Piano Man`) proves
  // nothing - it is a name/other title, not this
  // song. The plain title still matches one-sided
  // (`Alpha - Ed Sheeran` / `Alpha`), as with the
  // single-word form above.
  final namedA = _namedGenericSegmentCores(a);
  final namedB = _namedGenericSegmentCores(b);
  if (shared.every((c) => namedA.contains(c) || namedB.contains(c)) &&
      (namedA.isNotEmpty || namedB.isNotEmpty)) {
    return false;
  }
  return true;
}

const Map<String, int> _romanPartNumbers = {
  'i': 1,
  'ii': 2,
  'iii': 3,
  'iv': 4,
  'v': 5,
  'vi': 6,
  'vii': 7,
  'viii': 8,
  'ix': 9,
  'x': 10,
  'xi': 11,
  'xii': 12,
};

const Map<String, String> _discriminatorKinds = {
  'part': 'part',
  'pt': 'part',
  // Siklus46 (review silang 45 jarum 2): Chapter is
  // its own kind, never Part - chapter != part in
  // part of the catalogue, and no real LRCLIB data
  // proves the equation, so equating them borrowed
  // wrong lyrics. `Ch` is the same chapter kind.
  'chapter': 'chapter',
  'ch': 'chapter',
  // Siklus47 (review silang 46 jarum 2): the other
  // chapter abbreviations are the same kind - without
  // them `Alpha - Chap2` borrowed `Alpha - Chapter 3`
  // on the shared core, because no number was parsed.
  // Bare `Chap` (a fellow) names no kind: these judge
  // only with a number, like `Ch`.
  'chap': 'chapter',
  'chpt': 'chapter',
  'chp': 'chapter',
  'vol': 'vol',
  'volume': 'vol',
  'episode': 'episode',
  'ep': 'episode',
  'disc': 'disc',
  'disk': 'disc',
  'act': 'act',
  // `Take 1` and `Take 2` are different recordings of the
  // same song (review silang 33); one-sided takes still
  // match the plain title LRCLIB usually stores.
  'take': 'take',
  // Same discriminator family, audit siklus 34:
  // `Session 1`/`Session 2` and `Version 2`/`Version 3`
  // are different recordings of one song.
  'session': 'session',
  'version': 'version',
  // Audit siklus 35, same family: `Outtake 1`/`Outtake 2`
  // (live LRCLIB spelling) and anime `Opening 1`/
  // `Ending 2` are different recordings of one work.
  'outtake': 'outtake',
  'opening': 'opening',
  'ending': 'ending',
  // Anime shorthand for the same two kinds (live LRCLIB
  // 2026-12-21: `DYNAMITE EXPLOSION [OP Theme]`,
  // `Parade [ED Theme]`): `OP 1` is `Opening 1`, never
  // `Ending 1`.
  'op': 'opening',
  'ed': 'ending',
};

const Map<String, int> _wordPartNumbers = {
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
};

/// Decimal fraction suffix for a kind number (`2.50`
/// -> `.5`, `2.0` -> ``, `2.05` -> `.05`): the same
/// fraction spelled with trailing zeros is the same
/// sub-number, a leading zero is a different one.
String _fractionSuffix(String? fraction) {
  if (fraction == null || fraction.isEmpty) return '';
  // Siklus50 (review silang 49 jarum 2): the fraction
  // may be a chain (`2.5.1` is a sub-sub-number, never
  // `2.5`) and a comma is the same decimal separator in
  // locale spelling (`2,5` = `2.5`, never `2`). Each
  // segment normalises trailing zeros; trailing empty
  // segments drop (`2.5.0` = `2.5`, `2.0` = `2`).
  // Siklus51 audit: a doubled separator (`2..5`) is
  // a malformed chain, never `2` or `2.5` - the empty
  // interior segment stays in the suffix (`..5`) so
  // it discriminates both ways, fail-safe. Siklus52:
  // the whole malformed family (`2...5`, `2,,5`,
  // `2.,5`, `2.5..1`) discriminates the same way by
  // empty-segment count; a trailing run (`2..`,
  // `2.5.,`) is punctuation, never a segment.
  final rawSegments = fraction.split(RegExp(r'[.,]'));
  if (rawSegments.isNotEmpty && rawSegments.first.isEmpty) {
    rawSegments.removeAt(0);
  }
  final segments = rawSegments
      .map((e) => e.replaceAll(RegExp(r'0+$'), ''))
      .toList();
  while (segments.isNotEmpty && segments.last.isEmpty) {
    segments.removeLast();
  }
  if (segments.isEmpty) return '';
  return '.${segments.join('.')}';
}

/// Letter tail per kind+number (`Pt2a` -> `part2: a`,
/// `Part 2` -> `part2: ''`, `OP1a` -> `opening1: a`).
Map<String, String> _titleKindTails(String raw) {
  final tails = <String, String>{};
  for (final m in RegExp(
    r'\b(part|pt|chapter|chpt|chap|chp|ch|vol|volume|episode|ep|disc|disk|act'
    r'|take|session|version|outtake|opening|ending)'
    // Siklus48 (review silang 47 jarum 2): a dotted
    // abbreviation (`Chap.2`) is the same kind+number.
    // Siklus49 (review silang 48 jarum 2): a decimal
    // fraction (`Chap.2.5`/`Chap2.5`/`Chapter 2.5`) is
    // a sub-number, never the whole number - it
    // discriminates like a letter tail, so `Chapter
    // 2.5` no longer borrows `Chapter 2` on the shared
    // core. Trailing zeros are the same fraction
    // (`2.50` = `2.5`); `2.05` is not `2.5`.
    r'(\s*)([.,]*)(\s*)([0-9]+)((?:[.,]+[0-9]+)*)([A-Za-z]*)\b',
    caseSensitive: false,
  ).allMatches(raw)) {
    final kind = _discriminatorKinds[m.group(1)!.toLowerCase()];
    if (kind == null) continue;
    // Siklus53 (review silang 52 jarum 2): a doubled
    // separator before the number (Chapter..2) and a
    // leading-dot number (Chapter .5 / ..5) are
    // malformed chains, never the plain number - the
    // separator run stays in the tail so it
    // discriminates fail-safe, like the fraction
    // chain. A single separator is punctuation
    // (Chap.2, Chapter, 2, Chapter ,2); a spaced dot
    // (Chapter . 5) is punctuation too.
    final sep = m.group(3)!;
    final malformed = sep.length >= 2
        ? '.' * sep.length
        : (sep == '.' && m.group(2)!.isNotEmpty && m.group(4)!.isEmpty
            ? '.'
            : '');
    tails['$kind${int.parse(m.group(5)!)}'] =
        '$malformed${_fractionSuffix(m.group(6))}'
        '${m.group(7)!.toLowerCase()}';
  }
  for (final m in RegExp(
          // Siklus50: dotted alias (`OP.1.5`) is the
          // same kind+sub-number, chain/comma as above.
          // Siklus52 (review silang 51 jarum 2): comma
          // alias (`ED,1`) is the same kind+number -
          // without it the decimal tail borrowed across
          // (`ED,1` matched `Ending 1.5`); bare `ED,`
          // still names no number, fail-closed.
          r'\b(OP|ED|op|ed|Op|oP|eD)\s*([.,]*)\s*([0-9]+)((?:[.,]+[0-9]+)*)([A-Za-z]*)\b')
      .allMatches(raw)) {
    final kind =
        m.group(1)!.toLowerCase() == 'op' ? 'opening' : 'ending';
    // Siklus53: spaced comma alias (ED, 1 / OP ,1) is
    // the same kind+number; a doubled separator
    // (ED,,1 / ED..1 / ED...1) is a malformed chain
    // that discriminates by separator count, never
    // the plain number. Bare ED, still fail-closed.
    final sep = m.group(2)!;
    final malformed = sep.length >= 2 ? '.' * sep.length : '';
    tails['$kind${int.parse(m.group(3)!)}'] =
        '$malformed${_fractionSuffix(m.group(4))}'
        '${m.group(5)!.toLowerCase()}';
  }
  return tails;
}

Map<String, Set<int>> _titlePartNumbers(String raw) {
  final words = raw
      .toLowerCase()
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((w) => w.isNotEmpty)
      .toList();
  final parts = <String, Set<int>>{};
  // Fused alias spelling (siklus42 probe): `OP1`/`ED1`
  // name the opening/ending kind + number like `OP 1`;
  // without this `Alpha - OP1` borrowed across artists on
  // the shared fused core. Siklus43 (review silang 42
  // jarum 2): the lowercase fused spellings `op1`/`ed1`
  // and mixed `Op1` borrowed the same way, so they judge
  // too - a digit fused to the alias is descriptor-shaped
  // in any case. The one exception stays the name shape
  // `Ed1` (review silang 38): capital-E lowercase-d is a
  // person's name, never an ending. Siklus44 (review
  // silang 43 jarum 2): `eD1` is not that name shape -
  // the weird mixed case is still the descriptor - and
  // a letter tail (`OP1a`, `op1remix`) does not make
  // the fused alias a real title core either.
  for (final m in RegExp(
      r'\b(OP|ED|op|ed|Op|oP|eD)[.,]?([0-9]+)(?:[.,]+[0-9]+)*(?:[A-Za-z]+)?\b')
      .allMatches(raw)) {
    parts
        .putIfAbsent(
            m.group(1)!.toLowerCase() == 'op' ? 'opening' : 'ending',
            () => <int>{})
        .add(int.parse(m.group(2)!));
  }
  // Audit siklus44: fused full kind words (`Opening1`,
  // `Part2`) borrowed across artists on the fused core
  // exactly like the alias spellings above.
  for (final m in RegExp(
    r'\b(part|pt|chapter|chpt|chap|chp|ch|vol|volume|episode|ep|disc|disk|act|take'
    r'|session|version|outtake|opening|ending)[.,]?([0-9]+)(?:[.,]+[0-9]+)*(?:[A-Za-z]+)?\b',
    caseSensitive: false,
  ).allMatches(raw)) {
    final kind = _discriminatorKinds[m.group(1)!.toLowerCase()];
    if (kind == null) continue;
    parts.putIfAbsent(kind, () => <int>{}).add(int.parse(m.group(2)!));
  }
  // Siklus57: `End1` alias fused ending yang sama;
  // sempit kapital-End saja, nama Ed1 tetap bukan.
  for (final m in RegExp(
    r'\bEnd([0-9]+)(?:[.,]+[0-9]+)*(?:[A-Za-z]+)?\b',
  ).allMatches(raw)) {
    parts
        .putIfAbsent('ending', () => <int>{})
        .add(int.parse(m.group(1)!));
  }
  for (var i = 0; i + 1 < words.length; i++) {
    // `A-Side`/`Side B`: the side letter discriminates
    // like a number (audit siklus 34).
    if ((words[i] == 'a' || words[i] == 'b') &&
        words[i + 1] == 'side') {
      parts.putIfAbsent('side', () => <int>{}).add(
        words[i] == 'a' ? 1 : 2,
      );
      continue;
    }
    if (words[i] == 'side' &&
        (words[i + 1] == 'a' || words[i + 1] == 'b')) {
      parts.putIfAbsent('side', () => <int>{}).add(
        words[i + 1] == 'a' ? 1 : 2,
      );
      continue;
    }
    final kind = _discriminatorKinds[words[i]];
    if (kind == null) continue;
    final n = int.tryParse(words[i + 1]) ??
        _romanPartNumbers[words[i + 1]] ??
        _wordPartNumbers[words[i + 1]];
    if (n != null) parts.putIfAbsent(kind, () => <int>{}).add(n);
  }
  return parts;
}

/// Discriminator kinds a title names, numbered (from
/// [_titlePartNumbers]) or bare: a descriptor segment -
/// after ` - `, bracketed, or leading before another
/// segment - made only of generic/number words that
/// carries a kind word (`Alpha - Opening`, `Alpha
/// (Ending)`, `Opening - Alpha`, `Alpha - Alternate
/// Take`). A subtitle merely containing the word (`Alpha
/// - Part of Your World`) names no kind, and a whole
/// title that IS the kind (`Opening`) is judged by its
/// generic core, not here.
Set<String> _titleDiscriminatorKinds(
  String raw,
  Map<String, Set<int>> parts,
) {
  final kinds = {...parts.keys};
  final bracketed = [
    for (final m in RegExp(r'\(([^)]*)\)|\[([^\]]*)\]|\{([^}]*)\}')
        .allMatches(raw))
      m.group(1) ?? m.group(2) ?? m.group(3) ?? '',
  ];
  final unbracketed = raw
      .replaceAll(RegExp(r'\([^)]*\)'), ' ')
      .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
      .replaceAll(RegExp(r'\{[^}]*\}'), ' ');
  final segments = unbracketed.split(RegExp(r'\s[-\u2013\u2014]\s'));
  final candidates = <(String, bool)>[
    for (final segment in bracketed) (segment, false),
    for (var i = 0; i < segments.length; i++)
      if (i > 0 || segments.length > 1) (segments[i], i == 0),
  ];
  // Anime descriptor phrases name a kind too: a theme
  // song and an insert song of one work are different
  // songs (`Alpha - Theme Song` matched `Alpha -
  // Insert Song` on the shared core, audit siklus 36).
  const phraseKinds = {
    'character theme song': 'character',
    // `Character Theme` (no Song) is the same character
    // family; without this it borrowed plain `Theme`
    // through the last-word kind (review silang 38).
    'character theme': 'character',
    'theme song': 'theme',
    'main theme': 'theme',
    // Bare `Theme` names the theme kind too; with no
    // kind it matched one-sided against `Character
    // Theme` (review silang 38).
    'theme': 'theme',
    'insert song': 'insert',
    'character song': 'character',
    'opening theme': 'opening',
    'op theme': 'opening',
    'ending theme': 'ending',
    'ed theme': 'ending',
  };
  for (final (segment, isFirst) in candidates) {
    final words = segment
        .toLowerCase()
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) continue;
    final phraseKind = phraseKinds[words.join(' ')];
    if (phraseKind != null) kinds.add(phraseKind);
    // A descriptor segment ENDING in a phrase names
    // that kind too, longest phrase first so
    // `... Character Theme Song` (live LRCLIB
    // 2026-12-22: `Wish You - Lucia: Inverse Crown
    // Character Theme Song`) is character, not theme.
    // The exact suffix `Character Song` itself was
    // NOT proven in that probe (no exact segment in
    // 20 hits); it stays below as a fail-closed
    // family member, not as a proven spelling.
    // An exact phrase segment names only its own kind:
    // `Character Theme Song` also ends in `Theme Song`,
    // and adding theme made it intersect a plain theme
    // song (review silang 37). Longest suffix only.
    final suffixPhrases = phraseKinds.entries.toList()
      ..sort((x, y) => y.key.length.compareTo(x.key.length));
    for (final entry in phraseKind == null
        ? suffixPhrases
        : const <MapEntry<String, String>>[]) {
      final phraseWords = entry.key.split(' ');
      if (words.length > phraseWords.length &&
          words.sublist(words.length - phraseWords.length).join(' ') ==
              entry.key &&
          _isDescriptorTitleSegment(segment, isFirst: false)) {
        kinds.add(entry.value);
        break;
      }
    }
    bool genericWord(String w) =>
        _genericTitleWords.contains(w) || int.tryParse(w) != null;
    if (words.every(genericWord)) {
      // An exact phrase segment names only its own kind
      // (same rule as the suffix loop above): without
      // this, `Character Theme` also added plain `theme`
      // from its last generic word (review silang 38).
      if (phraseKind == null) {
        for (final w in words) {
          final kind = _discriminatorKinds[w];
          if (kind != null) kinds.add(kind);
        }
      }
      if (words.contains('side')) kinds.add('side');
      continue;
    }
    // A descriptor segment ending in a kind word names
    // that kind even with a name in front (`Taylor's
    // Version` vs `Take 1`, audit siklus 36); a
    // subtitle merely starting with one (`Part of Your
    // World`) does not.
    if (!isFirst && _isDescriptorTitleSegment(segment, isFirst: false)) {
      final kind = _discriminatorKinds[words.last];
      if (kind != null) kinds.add(kind);
    }
  }
  return kinds;
}

Set<String> _namedGenericSegmentCores(String raw) {
  final unbracketed = raw
      .replaceAll(RegExp(r'\([^)]*\)'), ' ')
      .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
      .replaceAll(RegExp(r'\{[^}]*\}'), ' ');
  final segments = unbracketed.split(RegExp(r'\s[-\u2013\u2014]\s'));
  final cores = <String>{};
  for (var i = 1; i < segments.length; i++) {
    // Siklus45 (review silang 44 jarum 2 + sisa
    // penulis siklus44): a lone name segment `Ed01` /
    // `Ed1a` / `Ed0` is a name, never an ending - but
    // as a shared core it borrowed across artists
    // (`Alpha - Ed01` matched `Beta - Ed01`) exactly
    // like the multiword `Ed Sheeran` shape below.
    // Guard it the same way: it proves nothing alone,
    // the plain title still matches one-sided, and
    // the whole title `Ed01` still matches itself.
    if (RegExp(r'^Ed[0-9]+[A-Za-z]*$')
        .hasMatch(segments[i].trim())) {
      cores.add(_normaliseArtist(segments[i]));
      continue;
    }
    final words = segments[i]
        .toLowerCase()
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.length < 2) continue;
    if (!_unprovenGenericSingles.contains(words.first)) continue;
    if (words.any(_descriptorMarkers.contains)) continue;
    if (words.every(
        (w) => _genericTitleWords.contains(w) || int.tryParse(w) != null)) {
      continue;
    }
    cores.add(_normaliseArtist(segments[i]));
  }
  return cores;
}

Set<String> _titleCores(String raw) {
  final unbracketed = raw
      .replaceAll(RegExp(r'\([^)]*\)'), ' ')
      .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
      .replaceAll(RegExp(r'\{[^}]*\}'), ' ');
  final segments = unbracketed.split(RegExp(r'\s[-\u2013\u2014]\s'));
  final cores = <String>{};
  final genericCores = <String>{};
  for (var i = 0; i < segments.length; i++) {
    var core = _normaliseArtist(segments[i]);
    // Whole-title alias (review silang 37): `OP` is
    // `Opening`, `ED` is `Ending`, numbered too
    // (`OP 1`/`Opening 1`); the segment forms already
    // matched via kinds, the bare titles did not.
    // Exact-case only (review silang 38): the alias is
    // read off the RAW segment, so a song/artist called
    // `Ed` (or `Ed 1`) no longer borrows `Ending`.
    // Siklus51 (review silang 50 jarum 2): a trailing
    // comma after a chain (`Chapter 2.5,`) is the same
    // punctuation as the trailing dot - but only where
    // a number is required, so bare `ED.`/`ED,` stays
    // fail-closed (review40).
    // Siklus50: dotted/decimal alias whole title
    // (`OP.1.5`, `ED1.5`) canonicalises like the spaced
    // spelling; a trailing dot is punctuation (`Chap.2.`
    // family below), never a different recording.
    final alias = RegExp(
      // A bare punctuated alias (`ED.`) stays
      // fail-closed (review40): the dot joins only
      // when a number follows it (`OP.1.5`).
      // Siklus51: numbered alias takes trailing
      // punctuation (`OP.1,5,`); bare alias takes
      // none (`ED,` fail-closed, review40).
      r'^(OP|ED|op|ed|eD)(?:\s*[.,]\s*([0-9]+)|\s*([0-9]+))((?:[.,]+[0-9]+)*)[.,]*$'
      r'|^(OP|ED|op|ed|eD)\s*$'
      r'|^(Op|oP)[.,]?([0-9]+)((?:[.,]+[0-9]+)*)[.,]*$'
      // Siklus58: ekor huruf ber-spasi (`ED 1a`)
      // kanonik sama seperti fused (`ED1a`).
      r'|^(OP|ED|op|ed|Op|oP|eD)[.,]?\s*([0-9]+)((?:[.,]+[0-9]+)*)([A-Za-z]+)[.,]*$',
    ).firstMatch(segments[i].trim());
    if (alias != null) {
      final kindWord = alias.group(1) ??
          alias.group(5) ??
          alias.group(6) ??
          alias.group(9)!;
      final digits = alias.group(2) ??
          alias.group(3) ??
          alias.group(7) ??
          alias.group(10) ??
          '';
      // Siklus44: a letter tail stays part of the core
      // (`OP1a` is not plain `OP1` as a whole title),
      // but the segment is still a descriptor, never a
      // shared real core across artists.
      final fraction =
          alias.group(4) ?? alias.group(8) ?? alias.group(11);
      final tail = (alias.group(12) ?? '').toLowerCase();
      // Zero-padded numbers are the same number (siklus43:
      // whole-title `OP01` did not match `OP1`).
      final number = digits.isEmpty ? '' : '${int.parse(digits)}';
      core = '${kindWord.toLowerCase() == 'op' ? 'opening' : 'ending'}'
          '$number${_fractionSuffix(fraction)}$tail';
    }
    // Audit siklus44: fused full kind word segment
    // (`Opening1`, `Part2`) is a descriptor segment
    // like the alias form, with the same normalised
    // core as its spaced spelling.
    final fusedKind = alias == null
        ? RegExp(
            r'^(part|pt|chapter|chpt|chap|chp|ch|vol|volume|episode|ep|disc|disk|act'
            r'|take|session|version|outtake|opening|ending)'
            // Siklus49: decimal sub-number stays in the
            // canonical core (`Chap.2.5` = `chapter2.5`).
            r'[.,]?([0-9]+)((?:[.,]+[0-9]+)*)([A-Za-z]*)[.,]*$',
            caseSensitive: false,
          ).firstMatch(segments[i].trim())
        : null;
    if (fusedKind != null) {
      // Siklus45 (sisa penulis siklus44): the
      // abbreviated fused kind is the same
      // discriminator as the full word - `Pt2` is
      // `Part 2`, `Vol2` is `Volume 2`, `Ep2` is
      // `Episode 2`, `Disk2` is `Disc 2` - so the
      // core carries the canonical kind, not the
      // spelling that happened to be fused.
      final kindWord = _discriminatorKinds[
              fusedKind.group(1)!.toLowerCase()] ??
          fusedKind.group(1)!.toLowerCase();
      core = '$kindWord${int.parse(fusedKind.group(2)!)}'
          '${_fractionSuffix(fusedKind.group(3))}'
          '${fusedKind.group(4)!.toLowerCase()}';
    }
    // Siklus45 audit, same family spaced: a bare
    // kind+number segment (`Volume 2`, `Ep 2`,
    // `Disk 2`) canonicalises to the same core as
    // its fused/abbreviated spelling above.
    if (alias == null && fusedKind == null) {
      final spacedKind = RegExp(
        r'^(part|pt|chapter|chpt|chap|chp|ch|vol|volume|episode|ep|disc|disk|act'
        r'|take|session|version|outtake|opening|ending)'
        r'(?:[.,]\s*|\s+)([0-9]+)((?:[.,]+[0-9]+)*)([A-Za-z]*)[.,]*$',
        caseSensitive: false,
      ).firstMatch(segments[i].trim());
      if (spacedKind != null) {
        final kindWord = _discriminatorKinds[
                spacedKind.group(1)!.toLowerCase()] ??
            spacedKind.group(1)!.toLowerCase();
        core = '$kindWord${int.parse(spacedKind.group(2)!)}'
            '${_fractionSuffix(spacedKind.group(3))}'
            '${spacedKind.group(4)!.toLowerCase()}';
      }
    }
    if (core.isEmpty) continue;
    // A generic descriptor segment (`Live`, `Remastered 2011`,
    // `Live at Wembley`) is shared by countless different songs,
    // so it must never be the segment that makes two titles
    // match: `Stay - Live` vs `Other Song - Live` intersected
    // on `live` alone (review probe, 2026-12-21). LRCLIB really
    // spells candidates this way (`Stay - Live`, live-verified
    // the same day), so the segment is dropped, not the title.
    if ((alias != null || fusedKind != null) && segments.length > 1) {
      // A kind-only alias segment (`Alpha - OP1`) is a
      // descriptor like `Alpha - Opening 1`: it must never
      // be the shared core across different songs
      // (siklus42 fused-alias probe).
      genericCores.add(core);
    } else if (_isDescriptorTitleSegment(segments[i], isFirst: i == 0)) {
      genericCores.add(core);
    } else {
      cores.add(core);
    }
  }
  if (cores.isNotEmpty) return cores;
  if (genericCores.isNotEmpty) {
    // The title IS only a descriptor (a song actually called
    // "Live"): it can still match itself, nothing else.
    return genericCores;
  }
  // A title that is only a bracket, e.g. "(Intro)":
  // fall back to the whole spelling rather than nothing.
  final whole = _normaliseArtist(raw);
  if (whole.isNotEmpty) cores.add(whole);
  return cores;
}

const Set<String> _genericTitleWords = {
  'live',
  'remaster',
  'remastered',
  'acoustic',
  'instrumental',
  'version',
  'edit',
  'mix',
  'remix',
  'radio',
  'single',
  'album',
  'deluxe',
  'bonus',
  'track',
  'demo',
  'reprise',
  'mono',
  'stereo',
  'explicit',
  'clean',
  'original',
  'extended',
  'karaoke',
  'cover',
  'tribute',
  'sped',
  'up',
  'unplugged',
  'nightcore',
  'recorded',
  'part',
  'pt',
  'chapter',
  'movie',
  'film',
  'soundtrack',
  'slowed',
  'reverb',
  'vol',
  'volume',
  'episode',
  'ep',
  'disc',
  'disk',
  'act',
  'vault',
  'feat',
  'ft',
  'featuring',
  'rework',
  'bootleg',
  // Review silang 33 probe: upload/format descriptors
  // (`8D Audio`, `Bass Boosted`, `Official Audio`,
  // `Visualizer`, `Lyrics`, `Spatial Audio`), recording
  // descriptors (`Alternate Take`, `Hidden Track`,
  // `B-Side`, `Session`) and form descriptors (`Mashup`,
  // `VIP`, `Dub`, `Skit`, `Freestyle`, `Cypher`) were
  // still a shared core across different songs. LRCLIB
  // really spells candidates this way, bracketed and
  // after ` - ` (live 2026-12-21: `(8D Audio)`,
  // `[Bass Boosted]`, `(Official Audio)`,
  // `(Alternate Take)`, `Wasteland - Alternate Take`,
  // `(Hidden Track)`, `(Spatial Audio)`, `- Lyrics`).
  // As a whole title they stay matchable through the
  // generic-core fallback (`VIP`, `B-Side`, `Freestyle`
  // and `Cypher` are also real song titles, same probe).
  '8d',
  'audio',
  'official',
  'visualizer',
  'lyrics',
  'lyric',
  'mashup',
  'vip',
  'dub',
  'skit',
  'freestyle',
  'cypher',
  'session',
  'sessions',
  'take',
  'alternate',
  'hidden',
  'spatial',
  'boosted',
  'bass',
  'side',
  'a',
  'b',
  // Review silang 34 probe: format/upload descriptors
  // (`Music Video`, `Dolby Atmos`, `Hi-Res`, `Lossless`,
  // `Vinyl/CD/Web Rip`, `AI Cover`), arrangement
  // descriptors (`Orchestral`, `Outtake`, `Backing
  // Track`, `Minus One`) and anime-size descriptors
  // (`TV Size`, `Full Size`, `Opening`, `Ending`) were
  // still a shared core across different songs. LRCLIB
  // really spells candidates this way (live 2026-12-21:
  // `(Music Video)`, `(Orchestral)`, `(Outtake)`,
  // `(Dolby Atmos)`, `(Vinyl Rip)`, `Zivot Moj - CD
  // Rip`, `(AI Cover)`, `- backing track`, `(Minus
  // One)`, `- TV Size`, `(Full Size)`); `Outtake`,
  // `Lossless`, `Full Size`, `Opening` and `Ending`
  // are also real whole titles and stay matchable
  // through the generic-core fallback. Short format
  // words (`hi`, `res`, `cd`, `web`, `ai`, `tv`) are
  // generic only, never markers, so a title segment
  // merely containing them (`Say Hi`) keeps its core;
  // `full`/`one` are not generic at all (`Full Moon`,
  // `One More Time` are titles) - `Full Size` drops
  // via the `size` marker, `Minus One` via `minus`.
  'music',
  'video',
  'orchestral',
  'outtake',
  'outtakes',
  'dolby',
  'atmos',
  'hi',
  'res',
  'hires',
  'lossless',
  'vinyl',
  'cd',
  'web',
  'rip',
  'ai',
  'backing',
  'minus',
  'tv',
  'opening',
  'ending',
  // Review silang 35 family, probe live LRCLIB
  // 2026-12-21 before coding: `Clear Mind (Insert
  // Song)`, `DYNAMITE EXPLOSION [OP Theme]`, `Parade
  // [ED Theme]`, `BURNING (432Hz)`, `Daisy (speed up)`,
  // `(Phonk)`, `295 LoFi - LoFi`, `Despacito (Piano
  // Cover)`, `Stay (Guitar Cover)`, `Prisoner (Vocal
  // Cover)`, `Proud (String Quartet)`, `2U - Symphonic`,
  // `Poppin' - Acappella`, `(Off Vocal)`, `Favorite
  // Band - voice memo`, `Colocao - Tiny Desk`, `so
  // bitter - daycore`, `Holes (Anniversary Edition)`,
  // `Blackbird (Special Edition)`, `Drown (Synthwave)`,
  // `(Earrape)`, `09 - Muffled`, `HIP (Inst.)`,
  // Short/common words
  // (`op`, `ed`, `theme`, `piano`, `guitar`,
  // `vocal`, `off`, `inst`, `hz`, `lo`, `fi`) are
  // generic only, never markers, so a segment merely
  // containing them keeps its core; `OP`/`Ed`/`Theme
  // Song`/`Piano`-family words are also whole titles
  // and stay matchable through the generic-core
  // fallback. `song` is deliberately NOT generic: it
  // ate the first segment of `Song A - Re-recorded`
  // vs `Song B - Re-recorded` (existing test) - `Theme
  // Song`/`Insert Song` drop via their markers.
  // Multiword phrases whose words are common
  // title words (`Tiny Desk`, `Voice Memo`, `Speed
  // Up`, `String Quartet`, `Drama CD`) are matched as
  // phrases below, not by genericising `tiny`/`voice`/
  // `speed`/`string`/`drama`. Unproven as suffixes in
  // the probe and deliberately NOT added: `Dance
  // Cover`, `Chipmunk`,
  // `Soundcheck`, `Surround`, `Vaporwave`, `Rain
  // Sounds`, `Limited/Collector Edition`, instrument
  // words beyond piano/guitar (`Violin`, `Cello`,
  // `Flute`... whole titles only), `Underwater`,
  // `Dirty`, `HQ`/`HD`.
  'op',
  'ed',
  'theme',
  'insert',
  'edition',
  'piano',
  'guitar',
  'vocal',
  'off',
  'inst',
  'hz',
  '432hz',
  'lo',
  'fi',
  'lofi',
  'symphonic',
  'acappella',
  'cappella',
  'rehearsal',
  'daycore',
  'synthwave',
  'earrape',
  'muffled',
  'phonk',
  'choir',
  'quartet',
  // Probe live LRCLIB 2026-12-22 (siklus 38):
  // `Caribbean Blue (Violin)`, `(Violin
  // Instrumental)`, `(HQ Audio)`, `(HQ)`, `- HQ`
  // prove violin/hq descriptor segments. Chipmunk
  // (artist/whole title), Soundcheck and
  // Underwater (whole titles only) are generic
  // only + unproven singles below, fail-closed.
  'violin',
  'hq',
  'chipmunk',
  'soundcheck',
  'underwater',
  'intro',
  'outro',
  'interlude',
  'at',
  'the',
  'in',
  'on',
  'of',
  'and',
};

/// Strong descriptor markers: a non-first segment carrying one
/// of these anywhere describes the recording/version, not the
/// song - `Taylor's Version`, `DJ Snake Remix`, `From The
/// Movie`, `Part 2`. Left as cores they intersect across
/// different songs (`Love Story - Taylor's Version` matched
/// `You Belong With Me - Taylor's Version`, review probe
/// 2026-12-21). LRCLIB itself stores these bracketed
/// (`Love Story (Taylor's Version)`, live-verified the same
/// day); track metadata spells them after ` - `, so dropping
/// the segment keeps the same-song match and kills the
/// cross-song one.
const Set<String> _descriptorMarkers = {
  'version',
  'remix',
  'unplugged',
  'nightcore',
  'recorded',
  'movie',
  'film',
  'soundtrack',
  // Review silang 32 probe: these suffixes were still a
  // shared core across different songs (`Alpha - DJ Snake
  // Edit` matched `Beta - DJ Snake Edit`, `Teeth - Live
  // From The Vault` and `Easier - Live From The Vault`
  // are both real LRCLIB spellings, live-verified
  // 2026-12-21, as are bracketed `(Club Mix)` and
  // `(feat. ...)` suffixes).
  'edit',
  'mix',
  'tribute',
  'vault',
  'feat',
  'ft',
  'featuring',
  'rework',
  'bootleg',
  // Review silang 33, same family: a non-first segment
  // carrying one of these anywhere (`DJ Snake Mashup`,
  // `Studio Take`, `Official Visualizer`) describes the
  // upload/recording, not the song.
  '8d',
  'audio',
  'official',
  'visualizer',
  'lyrics',
  'lyric',
  'mashup',
  'vip',
  'dub',
  'skit',
  'freestyle',
  'cypher',
  'session',
  'sessions',
  'take',
  'alternate',
  'hidden',
  'spatial',
  'boosted',
  'bass',
  'side',
  // Review silang 34, same family: a non-first segment
  // carrying one of these anywhere (`Official Music
  // Video`, `Studio Outtake`, `Papa Roach AI Cover`
  // via `cover`+`ai` generic) describes the upload/
  // arrangement, not the song.
  'music',
  'video',
  'orchestral',
  'outtake',
  'outtakes',
  'dolby',
  'atmos',
  'hires',
  'lossless',
  'vinyl',
  'rip',
  'backing',
  'minus',
  'size',
  'opening',
  'ending',
  // Review silang 35, same family: `cover` was generic
  // only, so `Alpha - Piano Cover` kept a shared core
  // (the siklus 35 comment claiming otherwise was
  // wrong); `edition`/`theme`/`insert` likewise carry
  // the descriptor wherever they sit in the segment
  // (`Anniversary Edition`, `Main Theme`, `Insert
  // Song`), as do the strong single-word descriptors
  // probed live above.
  'cover',
  'edition',
  'theme',
  'insert',
  '432hz',
  'lofi',
  'symphonic',
  'acappella',
  'cappella',
  'rehearsal',
  'daycore',
  'synthwave',
  'earrape',
  'muffled',
  'phonk',
  'choir',
  'quartet',
  'violin',
  'hq',
};

/// Descriptor phrases whose words are common title words
/// on their own: a non-first segment that is the phrase,
/// or the phrase plus generic/number words (`Tiny Desk
/// 2`, `Voice Memo Version`), describes the recording.
/// As a whole title (`Tiny Desk`, `Voice Memo`, `Speed
/// Up` are real LRCLIB titles) the phrase keeps its
/// core and matches itself.
// `character song` is the one fail-closed exception
// to proven-only: probe live 2026-12-22 found no
// exact `Character Song` segment, only the family
// spelling `... Character Theme Song` (above), so
// the phrase is kept solely so two different songs
// cannot share a `charactersong` core and a
// character song cannot borrow insert/theme
// lyrics; it still matches its own plain title and
// itself as a whole title. The siklus 36 comment
// claiming it was not added was wrong (review
// silang 36).
const Set<String> _descriptorPhrases = {
  'character theme song',
  // `(Tiny Desk Concert)` / `(Tiny Desk Version)`
  // proven live 2026-12-22; the whole title
  // `Tiny Desk Concert` is also real and keeps
  // its core via isFirst.
  'tiny desk concert',
  'tiny desk',
  'voice memo',
  'speed up',
  'string quartet',
  'drama cd',
  'off vocal',
  'theme song',
  'insert song',
  'character song',
  'opening theme',
  'ending theme',
  'main theme',
  'op theme',
  'ed theme',
};

/// Generic words whose SINGLE-word segment was not
/// proven a descriptor suffix live (probe LRCLIB
/// 2026-12-22: `OP`/`Ed`/`Piano`/`Guitar`/`Vocal`
/// appear as whole titles or artist prefixes -
/// `Ed Sheeran - Perfect` - never as a lone suffix
/// segment; `Theme` and `Inst` singles ARE proven:
/// `Knight Rider - Theme`, `HIP (Inst.)`, a title
/// ending `- Inst.`). A lone segment of one of
/// these words is therefore a subtitle/name core,
/// not a dropped descriptor: `Alpha - Ed` keeps
/// `ed` beside `alpha`, and the shared-generic-core
/// guard in [echoLrclibTitleMatches] stops
/// `Alpha - Ed` matching `Beta - Ed` or the whole
/// title `Ed`. Proven multiword forms still drop
/// (`OP Theme`, `Piano Cover`, `Off Vocal` via
/// phrase/marker).
const Set<String> _unprovenGenericSingles = {
  'op',
  'ed',
  'piano',
  'guitar',
  'vocal',
  'off',
  'hz',
  'lo',
  'fi',
  // Probe 2026-12-22: whole titles/artist only,
  // never a lone suffix segment.
  'chipmunk',
  'soundcheck',
  'underwater',
};

bool _isDescriptorTitleSegment(String segment, {required bool isFirst}) {
  final words = segment
      .toLowerCase()
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return false;
  bool genericWord(String w) =>
      _genericTitleWords.contains(w) || int.tryParse(w) != null;
  if (!isFirst &&
      words.length == 1 &&
      _unprovenGenericSingles.contains(words.single)) {
    return false;
  }
  if (words.every(genericWord)) return true;
  if (isFirst) return false;
  // Descriptor phrase (`Tiny Desk`, `Voice Memo`,
  // `Speed Up`) alone or with generic/number words
  // after it; a longer title segment starting with the
  // phrase words (`Tiny Desk Concert` is a segment
  // title of its own) keeps its core unless a marker
  // below catches it.
  for (final phrase in _descriptorPhrases) {
    final phraseWords = phrase.split(' ');
    if (words.length >= phraseWords.length &&
        words.take(phraseWords.length).join(' ') == phrase &&
        words.skip(phraseWords.length).every(genericWord)) {
      return true;
    }
  }
  // A suffix segment opening with a descriptor describes the
  // recording, not the song (`Live at Wembley`, `Acoustic
  // Sessions`); a first segment keeps its words (`Live
  // Forever` is a title, not a descriptor).
  // Multiword segment opening with an unproven
  // generic word is a name/title, not a descriptor
  // (review silang 37): `Alpha - Ed Sheeran` and
  // `Alpha - Piano Man` (both real LRCLIB names/
  // titles, probe 2026-12-22) were dropped to
  // `Alpha`. Proven forms still drop via phrase/
  // marker above/below (`Piano Cover`, `OP Theme`).
  if (_unprovenGenericSingles.contains(words.first) &&
      !words.any(_descriptorMarkers.contains)) {
    return false;
  }
  if (genericWord(words.first)) return true;
  if (words.any(_descriptorMarkers.contains)) return true;
  // `Part 2` / `Pt. II` / `Vol. 2` / `Episode 2` /
  // `Disc 2` / `Act 2` / `Part Two` as a suffix segment.
  if (words.length >= 2 &&
      _discriminatorKinds.containsKey(words.first) &&
      (int.tryParse(words[1]) != null ||
          _romanPartNumbers.containsKey(words[1]) ||
          _wordPartNumbers.containsKey(words[1]))) {
    return true;
  }
  return false;
}

/// Normalised artist comparison: case/punctuation/feature
/// suffixes ignored, containment either way counts (e.g.
/// "Artist" vs "Artist feat. Guest"). Letters and numbers
/// of EVERY script are kept: the old [^a-z0-9] strip erased
/// a Japanese/Korean/Cyrillic artist name entirely, so it
/// normalised to empty and never matched - LRCLIB holds
/// synced lyrics for e.g. the exact Japanese artist
/// (verified live 2026-12-21, search + get both 200 with
/// synced lyrics) yet the sheet rejected every candidate
/// and showed no lyrics. Same Unicode classes the player
/// lyrics source already uses.
bool echoLrclibArtistMatches(String a, String b) {
  final na = _normaliseArtist(a);
  final nb = _normaliseArtist(b);
  if (na.isEmpty || nb.isEmpty) return false;
  if (na == nb) return true;
  // Containment with a 1-char name matches almost anyone.
  if (na.length < 2 || nb.length < 2) return false;
  return na.contains(nb) || nb.contains(na);
}

String _normaliseArtist(String raw) {
  var text = raw.toLowerCase();
  for (final marker in [' feat.', ' feat ', ' ft.', ' ft ', ' featuring ']) {
    final at = text.indexOf(marker);
    if (at > 0) text = text.substring(0, at);
  }
  // Fold Latin diacritics to their base letters: track
  // metadata very often spells the artist in plain ASCII
  // ("Beyonce", "Bjork", "Motorhead") while LRCLIB stores
  // the accented spelling ("Beyoncé", "Björk", "Motörhead")
  // - verified live 2026-12-21, search and get for the ASCII
  // spelling both return the accented candidate WITH synced
  // lyrics, yet the comparison kept é/ö distinct from e/o,
  // containment failed, and every candidate was rejected.
  // Combining marks are dropped too, so a decomposed (NFD)
  // spelling from file metadata matches the precomposed
  // one LRCLIB returns. Non-Latin scripts are untouched:
  // only the Latin letters below fold, everything else
  // keeps its identity (isi ulang 25).
  final folded = StringBuffer();
  for (final rune in text.runes) {
    if (rune >= 0x0300 && rune <= 0x036F) continue;
    folded.write(_latinFold[String.fromCharCode(rune)] ??
        String.fromCharCode(rune));
  }
  return folded
      .toString()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
}

/// Latin letters with diacritics (already lower-cased) ->
/// base spelling, for artist comparison only.
const Map<String, String> _latinFold = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a',
  'ā': 'a', 'ă': 'a', 'ą': 'a', 'ǎ': 'a', 'ȁ': 'a', 'ȃ': 'a',
  'ạ': 'a', 'ả': 'a', 'ấ': 'a', 'ầ': 'a', 'ẩ': 'a', 'ẫ': 'a',
  'ậ': 'a', 'ắ': 'a', 'ằ': 'a', 'ẳ': 'a', 'ẵ': 'a', 'ặ': 'a',
  'æ': 'ae', 'ǽ': 'ae',
  'ç': 'c', 'ć': 'c', 'ĉ': 'c', 'ċ': 'c', 'č': 'c',
  'ď': 'd', 'đ': 'd', 'ð': 'd',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ĕ': 'e',
  'ė': 'e', 'ę': 'e', 'ě': 'e', 'ȅ': 'e', 'ȇ': 'e', 'ẹ': 'e',
  'ẻ': 'e', 'ẽ': 'e', 'ế': 'e', 'ề': 'e', 'ể': 'e', 'ễ': 'e',
  'ệ': 'e',
  'ĝ': 'g', 'ğ': 'g', 'ġ': 'g', 'ģ': 'g', 'ǧ': 'g',
  'ĥ': 'h', 'ħ': 'h', 'ȟ': 'h', 'ḥ': 'h',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ĩ': 'i', 'ī': 'i',
  'ĭ': 'i', 'į': 'i', 'ı': 'i', 'ị': 'i', 'ỉ': 'i',
  'ĳ': 'ij',
  'ĵ': 'j', 'ǰ': 'j',
  'ķ': 'k', 'ǩ': 'k',
  'ĺ': 'l', 'ļ': 'l', 'ľ': 'l', 'ŀ': 'l', 'ł': 'l',
  'ñ': 'n', 'ń': 'n', 'ņ': 'n', 'ň': 'n', 'ŋ': 'n', 'ṇ': 'n',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o',
  'ō': 'o', 'ŏ': 'o', 'ő': 'o', 'ǒ': 'o', 'ȍ': 'o', 'ȏ': 'o',
  'ọ': 'o', 'ỏ': 'o', 'ố': 'o', 'ồ': 'o', 'ổ': 'o', 'ỗ': 'o',
  'ộ': 'o', 'ớ': 'o', 'ờ': 'o', 'ở': 'o', 'ỡ': 'o', 'ợ': 'o',
  'œ': 'oe',
  'ŕ': 'r', 'ŗ': 'r', 'ř': 'r', 'ȑ': 'r', 'ȓ': 'r',
  'ś': 's', 'ŝ': 's', 'ş': 's', 'š': 's', 'ș': 's', 'ṣ': 's',
  'ß': 'ss',
  'ţ': 't', 'ť': 't', 'ŧ': 't', 'ț': 't', 'ṭ': 't',
  'þ': 'th',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ũ': 'u', 'ū': 'u',
  'ŭ': 'u', 'ů': 'u', 'ű': 'u', 'ų': 'u', 'ǔ': 'u', 'ȕ': 'u',
  'ȗ': 'u', 'ụ': 'u', 'ủ': 'u', 'ứ': 'u', 'ừ': 'u', 'ử': 'u',
  'ữ': 'u', 'ự': 'u',
  'ŵ': 'w',
  'ý': 'y', 'ÿ': 'y', 'ŷ': 'y', 'ỳ': 'y', 'ỵ': 'y', 'ỷ': 'y',
  'ỹ': 'y',
  'ź': 'z', 'ż': 'z', 'ž': 'z',
};
