import 'package:flutter/services.dart';

import 'package:hutatsu/core/logging/error_reporting.dart';

import '../platform/platform_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Redacts query strings + long tokens so a logged stream URL stays readable
/// and doesn't leak signed credentials. Keeps host + path for diagnosis.
WebUrl _safeUrl(WebUrl url) {
  final q = url.indexOf('?');
  return WebUrl(q >= 0 ? '${url.substring(0, q)}?…' : url);
}

/// Bridge to the native `hutatsu/external_player` channel: lists installed
/// external video players and hands a resolved stream off to one via an
/// Android `ACTION_VIEW` intent (URL + headers + subtitles + title).
///
/// Android-only — every method is a no-op (returns empty/false) elsewhere.
class ExternalPlayer {
  ExternalPlayer({PlatformInfo? platform})
    : _platform = platform ?? PlatformInfo.system();

  final PlatformInfo _platform;

  static const MethodChannel _ch = MethodChannel('hutatsu/external_player');

  /// An Android package is dot-separated segments, each starting with a
  /// letter and then letters/digits/underscores. Anything else (empty
  /// segment, slash, hyphen, digit-first segment, whitespace/control)
  /// can never name an installed player.
  static final RegExp _packageShape = RegExp(
    r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)*$',
  );

  /// Installed video players as `(package, label, known)` rows, empty on
  /// non-Android.
  ///
  /// Ordered known-first: `known` players are the ones whose intent extras we
  /// know, so subtitles and the resume position reach them. The rest are
  /// whatever else on the device answers an `ACTION_VIEW` video intent — real
  /// players we've never heard of, but also galleries and browsers. Those still
  /// play (header-gated streams included — anything outside
  /// `kHeaderForwardingPlayers` is handed the local header-injecting proxy URL),
  /// they just may ignore the subtitle and position extras. Callers should
  /// present them under their own heading rather than mixed in.
  Future<List<({String package, String label, bool known})>> installed() async {
    if (!_platform.isAndroid) return const [];
    try {
      final raw = await _ch.invokeMethod<List<dynamic>>('getPlayers');
      final players = <({String package, String label, bool known})>[];
      final seenPackages = <String>{};
      for (final e in raw ?? const []) {
        // A mistyped row from an older or broken native build must
        // drop alone: casting it would throw into the catch below
        // and lose every valid player with it, and interpolating a
        // missing or mistyped package/label would invent a 'null'
        // row the picker could offer and launch. Only a non-blank
        // String package names a player: a whitespace-only package
        // would list a ghost row whose launch can only fail, and a
        // padded one never matches a real Android package, so trim
        // first and drop blanks alone. A missing or mistyped label
        // falls back to the trimmed package, as the native side does
        // for a blank application label. A padded label is trimmed
        // exact too: kept raw it would sit padded in the picker and
        // in the saved default-player name, with the no-subtitles
        // suffix stuck on after the padding.
        if (e is! Map) continue;
        final rawPackage = e['package'];
        if (rawPackage is! String) continue;
        final package = rawPackage.trim();
        if (package.isEmpty) continue;
        // Whitespace/control inside the trimmed package, or any
        // other impossible Android package charset (empty segment,
        // slash, hyphen, digit-first segment), can never name an
        // Android package either: kept, the row is a ghost in the
        // picker whose launch can only open the chooser, never the
        // named player. Drop it alone, before dedupe, so valid
        // rows keep exact. Deleting the bad characters would
        // invent a package identity.
        if (!_packageShape.hasMatch(package)) continue;
        // A duplicate row for a package already listed must drop
        // alone, first row wins: the native side dedupes known-first
        // with a seen set, but a duplicate from an older or broken
        // native build (including a padded variant that trims to
        // the same package) would list one player twice in the
        // picker, possibly under both the known and other-apps
        // headings with different no-subtitles warnings.
        if (!seenPackages.add(package)) continue;
        final rawLabel = e['label'];
        // Trim alone keeps a control-only label (trim does not strip
        // \x00-\x1f/\x7f or the C1 controls \x80-\x9f) as an
        // invisible picker row, and lets
        // newline/tab/control inside a label through verbatim into
        // the picker and the saved default-player name. Collapse
        // every whitespace/control run to one space and trim, so a
        // normal label stays exact and a label that cleans to empty
        // falls back to the package, as a blank label already did.
        // Bidi/format controls and zero-width characters are the
        // same invisible-row class one layer up: a label made only
        // of them shows nothing in the picker, and an embedded bidi
        // override can reorder how the picker and the saved
        // default-player name render. Strip those format characters
        // first (the set source_transparency already refuses);
        // ZWNJ/ZWJ stay, as legitimate shaping/emoji joiners.
        final label = rawLabel is String
            ? rawLabel
                  .replaceAll(
                    RegExp(
                      '[\u00AD\u061C\u180E\u200B\u200E\u200F'
                      '\u202A-\u202E\u2060-\u2064\u2066-\u2069\uFEFF]',
                    ),
                    '',
                  )
                  .replaceAll(RegExp(r'[\s\x00-\x1f\x7f\x80-\x9f]+'), ' ')
                  .trim()
            : '';
        // One invisible class still survives that cleaning whole:
        // a label made only of ZWNJ/ZWJ, variation selectors, tag
        // characters, braille blank, Hangul fillers or combining
        // grapheme joiners renders as nothing in the picker and
        // the saved default-player name. The same holds for the
        // remaining default-ignorable/format classes: Mongolian
        // variation selectors, deprecated format characters,
        // interlinear annotation anchors, shorthand/musical/
        // Egyptian format controls and the language tag. Those
        // characters are legitimate embedded (ZWJ shaping, emoji
        // variation selectors), so keep a label with any visible
        // character exact and only fall back to the package when
        // nothing visible remains, as a blank label already did.
        final hasVisible = label.replaceAll(
          RegExp(
            '[\u034F\u115F\u1160\u17B4\u17B5\u180B-\u180F\u200C'
            '\u200D\u206A-\u206F\u2800\u3164\uFE00-\uFE0F\uFFA0'
            '\uFFF9-\uFFFB\u{13430}-\u{1343F}\u{1BCA0}-\u{1BCA3}'
            '\u{1D173}-\u{1D17A}\u{E0000}-\u{E0001}'
            '\u{E0020}-\u{E007F}\u{E0100}-\u{E01EF}]',
            unicode: true,
          ),
          '',
        ).isNotEmpty;
        players.add((
          package: package,
          label: hasVisible ? label : package,
          // Absent on an older native build that predates the flag — treating
          // those as known keeps the previous behaviour instead of dumping the
          // whole list under "Other apps". A present flag is the native
          // side's '1'/'0' string contract: anything else (0, false, '',
          // another word from a broken native build) fails closed to
          // unknown, so the picker keeps its no-subtitles/resume warning
          // instead of promising extras this player may ignore. The row
          // itself stays listed and playable under "Other apps".
          known: e['known'] == null || e['known'] == '1',
        ));
      }
      return players;
    } catch (e) {
      // A MissingPluginException here means the native channel isn't in the
      // running build (e.g. native changes applied via hot reload — they need a
      // full reinstall).
      ErrorReporting.error('[ext-player] getPlayers failed: $e');
      return const [];
    }
  }

  /// Registers [url] + [headers] with the native stream proxy and returns a
  /// URL the external player can play WITHOUT headers (the proxy injects them
  /// upstream). Advertises the phone's LAN IP when available so a Cast
  /// receiver (Shield / Chromecast) can fetch it; otherwise `127.0.0.1`.
  /// Returns null on non-Android or any failure, so the caller can fall back
  /// to the built-in player.
  Future<String?> proxyStreamUrl(
    WebUrl url,
    Map<String, String> headers,
  ) async {
    if (!_platform.isAndroid) return null;
    try {
      final local = await _ch.invokeMethod<String?>(
        'proxyUrl',
        <String, dynamic>{'url': url, 'headers': headers},
      );
      // A whitespace-only or padded answer from an older or broken
      // native build is not a playable URL: returning it would skip
      // the caller's null fallback to the built-in player and hand
      // the external player garbage. Trimming keeps a valid URL
      // exact; blank fails closed to null, as documented above. The
      // same holds for a non-blank answer that is not a URL at all,
      // carries a non-http(s) scheme, has no host, or still holds
      // whitespace/control (C0, DEL or C1) inside: the native proxy only ever
      // answers an http loopback/LAN URL, so anything else is that
      // same garbage and must fail closed to the built-in fallback
      // instead of launching it in the external player.
      final trimmed = local?.trim();
      final uri = trimmed == null ? null : Uri.tryParse(trimmed);
      final usable =
          (trimmed != null &&
              trimmed.isNotEmpty &&
              !(local?.contains(RegExp(r'[\x80-\x9f]')) ?? false) &&
              !trimmed.contains(RegExp(r'[\s\x00-\x1f\x7f\x80-\x9f]')) &&
              uri != null &&
              (uri.scheme == 'http' || uri.scheme == 'https') &&
              uri.host.isNotEmpty)
          ? trimmed
          : null;
      ErrorReporting.log(
        '[ext-player] proxyUrl ${usable == null ? "failed (null)" : "ok"} '
        'for ${_safeUrl(url)}',
        level: usable == null ? 'E' : 'I',
      );
      return usable;
    } catch (e) {
      ErrorReporting.error('[ext-player] proxyUrl error: $e');
      return null;
    }
  }

  /// Launches [url] in the external player [package]. Forwards [headers]
  /// (so header-gated streams work in players that honour them, e.g. MX
  /// Player), [subtitles] (`[{url, name}]`), [title], and a resume [positionMs].
  ///
  /// The Future completes when the external player **returns** (closes), with:
  ///  - `launched`: the player started at all (false = not installed / no
  ///    activity → caller should fall back immediately).
  ///  - `played`: the player reported it actually loaded/played the media.
  ///    When false, the player opened but couldn't play it → caller should fall
  ///    back to the built-in player.
  ///  - `positionMs`: watched position reported back (0 if unknown).
  Future<({bool launched, bool played, int positionMs})> launch({
    required WebUrl url,
    required String package,
    String? title,
    Map<String, String> headers = const {},
    List<Map<String, String>> subtitles = const [],
    int positionMs = 0,
  }) async {
    if (!_platform.isAndroid) {
      return (launched: false, played: false, positionMs: 0);
    }
    // A padded package from stored prefs (backup/sync/older build) never
    // matches a real Android package, and a whitespace-only one is not
    // the empty chooser value: installed() already trims its rows, so
    // trim at this launch boundary too and keep a valid package exact.
    // Whitespace/control inside the trimmed value, or any other
    // impossible Android package charset, can never name an Android
    // package either, so forwarding it only guarantees a failed
    // launch and the built-in fallback; the empty chooser value
    // lets the user pick a real player instead. Deleting the bad
    // characters would invent a package identity.
    final trimmedPackage = package.trim();
    final launchPackage =
        trimmedPackage.isNotEmpty && !_packageShape.hasMatch(trimmedPackage)
        ? ''
        : trimmedPackage;
    final isHls = url.toLowerCase().contains('.m3u8');
    // Logged so external-player failures are visible in exported logs (they
    // previously used debugPrint, which the log buffer doesn't capture). Header
    // presence matters: header-gated HLS only plays in players that honour the
    // Referer/UA extras (MX Player), and 403s in ones that ignore them (VLC).
    ErrorReporting.info(
      '[ext-player] launch pkg=${launchPackage.isEmpty ? "(chooser)" : launchPackage} '
      'hls=$isHls headers=${headers.keys.toList()} subs=${subtitles.length} '
      'url=${_safeUrl(url)}',
    );
    try {
      final res = await _ch.invokeMethod<dynamic>('launch', <String, dynamic>{
        'url': url,
        'package': launchPackage,
        'title': title,
        'headers': headers,
        'subtitles': subtitles,
        'positionMs': positionMs,
      });
      // A non-String key from an older or broken native build must
      // not throw in Map.from into the catch below and discard a
      // launch that already happened: the caller would fall back to
      // the built-in player on top of the external one. Only
      // String-keyed entries name a result field; foreign keys are
      // ignored and valid values are kept exact.
      final m = <String, dynamic>{};
      if (res is Map) {
        for (final e in res.entries) {
          final key = e.key;
          if (key is String) m[key] = e.value;
        }
      }
      final launched = m['launched'] == true;
      final played = m['played'] == true;
      // A mistyped positionMs from an older or broken native build
      // must not throw into the catch below and discard a launch
      // that already happened: the caller would fall back to the
      // built-in player on top of the external one. Only a numeric
      // position is known; anything else stays unknown (0), as
      // documented above. The native side sends a Long or omits it.
      // A non-finite number is numeric yet its toInt() still throws
      // that same discard, and a negative number is no position at
      // all, so only a finite value counts, capped to the same
      // sane range the phone-native path uses; the rest is unknown.
      final rawPositionMs = m['positionMs'];
      final reportedPositionMs = rawPositionMs is num && rawPositionMs.isFinite
          ? rawPositionMs.toInt().clamp(0, 1 << 62)
          : 0;
      // `played` is not a failure signal and never has been: VLC and friends
      // hand playback to their own task and return immediately, so a perfectly
      // healthy launch reports played=false. The caller keys off `launched`
      // alone — see PlayerScreen's launch handler, which leaves this screen on
      // launched=true and only opens the built-in player when the launch
      // itself failed. Logged at info for that reason; this line used to claim
      // a fallback that the code doesn't do, and reading it as gospel sent a
      // debugging session hunting through fallback logic while the real fault
      // was upstream of the player entirely.
      ErrorReporting.log(
        '[ext-player] result launched=$launched played=$played '
        'pos=$reportedPositionMs'
        '${launched && !played ? " — handed off; the player reports no "
                  "progress of its own, which is normal" : ""}',
        level: launched ? 'I' : 'E',
      );
      return (
        launched: launched,
        played: played,
        positionMs: reportedPositionMs,
      );
    } catch (e) {
      ErrorReporting.error('[ext-player] launch failed: $e');
      return (launched: false, played: false, positionMs: 0);
    }
  }
}
