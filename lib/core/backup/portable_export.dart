import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;

import 'encrypted_backup.dart';

/// Open, portable export (D5): the user's own backup data as plain
/// JSON plus one CSV table per tabular collection, readable by any
/// spreadsheet or script — no Hutatsu needed to read it back.
///
/// Safety contract, fail-closed:
/// - credential-shaped keys are stripped at any depth (the same
///   source-side cleaning the encrypted export uses) and counted,
///   never silently carried;
/// - credential material hiding inside string values (URL userinfo,
///   secret query parameters) is scrubbed and counted the same way;
/// - CSV cells that a spreadsheet would run as a formula are
///   neutralised, so an exported title can never execute;
/// - row/table counts are capped; an oversized payload is refused
///   whole instead of producing a truncated export;
/// - nothing here logs, and errors never carry payload values.
class PortableExportException implements Exception {
  const PortableExportException(this.code);
  final String code;
  static const tooLarge = 'portable_export_too_large';
  static const malformed = 'portable_export_malformed';
  @override
  String toString() => 'PortableExportException($code)';
}

/// One file of a portable export: [name] is a bare file name (no
/// path separators), [contents] its exact UTF-8 text.
class PortableExportFile {
  const PortableExportFile({required this.name, required this.contents});
  final String name;
  final String contents;
  String get sha256Hex =>
      crypto.sha256.convert(utf8.encode(contents)).toString();
}

class PortableExport {
  const PortableExport({
    required this.files,
    required this.excludedCredentialFields,
    required this.tableRows,
  });

  /// JSON manifest first, then CSV tables sorted by name.
  final List<PortableExportFile> files;

  /// Credential-shaped keys plus scrubbed credential values removed
  /// before anything was written.
  final int excludedCredentialFields;

  /// CSV table name (without extension) -> data row count.
  final Map<String, int> tableRows;
}

class PortableExporter {
  const PortableExporter();

  static const String format = 'hutatsuPortableExportV1';
  static const int version = 1;
  static const int maxTables = 64;
  static const int maxRows = 200000;
  static const int maxCellChars = 65536;

  // A credential parameter can hide behind any separator -
  // `?`, `&`, `;`, or the `#` of an OAuth implicit-flow
  // fragment (`#access_token=...`, where the token is the
  // FIRST parameter and no `?`/`&` precedes it) - and the
  // credential word can be a suffix of the parameter name
  // (`access_token`, `refresh_token`, `client_secret`), not
  // only its head (`token=`, `api_key=`). The old pattern
  // required `[?&]` plus a head match, so both shapes
  // leaked verbatim into the open export.
  // A credential parameter can hide behind any separator -
  // `?`, `&`, `;`, or the `#` of an OAuth implicit-flow
  // fragment (`#access_token=...` where the token is the
  // FIRST parameter and no `?`/`&` precedes it) - and the
  // credential word can be a suffix of the parameter name
  // (`access_token`, `refresh_token`, `client_secret`), not
  // only its head (`token=...`).
  //
  // The name is judged by SEGMENT, not substring: segments
  // split on `_`, `-`, `.` and camelCase humps, so
  // `access.token` and `accessToken` are caught while the
  // innocent `author=` / `secretary=` a substring match used
  // to eat survive. `sig`/`signature` count only as a whole
  // segment (signed repo/stream URLs are a real payload
  // class here: user repo URLs and provider settings flow
  // into this export), so `design=` survives too.
  // Siklus54 (review silang 53 jarum 1): a fullwidth
  // name/digit and a format char inside the head
  // (tok<ZW>en, private<WJ>key, private<SHY>key)
  // leaked whole - the name classes below carry
  // fullwidth alnum + format chars and
  // _isCredentialName folds them before judging, so
  // innocent folded forms (public<WJ>key) stand by
  // the same judging. FEFF/ideographic spaces were
  // already whitespace; colon variants join the
  // colon class, equals-fullwidth the JSON pair.
  static final RegExp _param = RegExp(
    r'([?&#;])([_%\\A-Za-z\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u249C-\u24E9\uD835\uD83C\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\u180B-\u180D\uFFF9-\uFFFB\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD][A-Za-z0-9_.%\\\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u2460-\u24E9\u00B9\u00B2\u00B3\u2070-\u209F\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\uFF3F\uFF0D\u20D0-\u20FF\u0300-\u036F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u180B-\u180D\uFFF9-\uFFFB\uD835\uD83C\uDB40\uDC00-\uDFFF-]*)=([^&#;?}\]]*)',
  );
  // The same pair as a path segment (`/watch/token=<value>/ep1`):
  // the offline-cache URL sanitiser already drops such a
  // segment as a credential assignment from persisted episode
  // URLs, and user repo/provider URLs flow into this export,
  // but the query/bare shapes above never see the `/`
  // separator, so the value leaked verbatim (audit siklus 32).
  // The value stops at the next `/` so the rest of the path
  // survives; innocent segments (`/genre=action`,
  // `/author=budi/`) stand by the same name judging.
  static final RegExp _pathParam = RegExp(
    r'''/([_%\\A-Za-z\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u249C-\u24E9\uD835\uD83C\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\u180B-\u180D\uFFF9-\uFFFB\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD][A-Za-z0-9_.%\\\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u2460-\u24E9\u00B9\u00B2\u00B3\u2070-\u209F\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\uFF3F\uFF0D\u20D0-\u20FF\u0300-\u036F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u180B-\u180D\uFFF9-\uFFFB\uD835\uD83C\uDB40\uDC00-\uDFFF-]*)=([^/&#;?\s"'}\]]*)''',
  );
  // The same pair with no separator at all: a form body or
  // log fragment starting the string (`access_token=...&x=1`)
  // or following whitespace/a quote.
  static final RegExp _bareParam = RegExp(
    r'''(^|[\s\"'({<,\[]+)([_%\\A-Za-z\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u249C-\u24E9\uD835\uD83C\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\u180B-\u180D\uFFF9-\uFFFB\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD][A-Za-z0-9_.%\\\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u2460-\u24E9\u00B9\u00B2\u00B3\u2070-\u209F\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\uFF3F\uFF0D\u20D0-\u20FF\u0300-\u036F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u180B-\u180D\uFFF9-\uFFFB\uD835\uD83C\uDB40\uDC00-\uDFFF-]*[\"'\]\)`}>]*)=([^\s&#;?\"'}\]]*)''',
  );
  // Encoded equals (`/watch/token%3D...`, `?token%3D...`):
  // the receiving side decodes %3D to `=` and reads the same
  // credential assignment the literal shapes above scrub, so
  // the encoded form is judged by the same name rules. The
  // name is non-greedy so it stops at the FIRST %3D; an
  // innocent encoded pair (`genre%3Daction`) stands.
  static final RegExp _paramEncodedEq = RegExp(
    r'([?&#;])([_%\\A-Za-z\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u249C-\u24E9\uD835\uD83C\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\u180B-\u180D\uFFF9-\uFFFB\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD][A-Za-z0-9_.%\\\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u2460-\u24E9\u00B9\u00B2\u00B3\u2070-\u209F\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\uFF3F\uFF0D\u20D0-\u20FF\u0300-\u036F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u180B-\u180D\uFFF9-\uFFFB\uD835\uD83C\uDB40\uDC00-\uDFFF-]*?)%3[Dd]([^&#;?}\]]*)',
  );
  static final RegExp _pathParamEncodedEq = RegExp(
    r'''/([_%\\A-Za-z\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u249C-\u24E9\uD835\uD83C\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\u180B-\u180D\uFFF9-\uFFFB\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD][A-Za-z0-9_.%\\\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u2460-\u24E9\u00B9\u00B2\u00B3\u2070-\u209F\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\uFF3F\uFF0D\u20D0-\u20FF\u0300-\u036F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u180B-\u180D\uFFF9-\uFFFB\uD835\uD83C\uDB40\uDC00-\uDFFF-]*?)%3[Dd]([^/&#;?\s"'}]]*)''',
  );
  // A JSON object carried inside a string value (provider
  // settings are free-form strings in the payload):
  // `{"access_token": "..."}` - the map-key stripper never
  // sees inside the string.
  static final RegExp _jsonPair = RegExp(
    r'''["']([&_%\\A-Za-z\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u249C-\u24E9\uD835\uD83C\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\u180B-\u180D\uFFF9-\uFFFB\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD][A-Za-z0-9_./#&;{}%\\\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u2460-\u24E9\u00B9\u00B2\u00B3\u2070-\u209F\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\uFF3F\uFF0D\u20D0-\u20FF\u0300-\u036F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u180B-\u180D\uFFF9-\uFFFB\uD835\uD83C\uDB40\uDC00-\uDFFF-]*(?:[\s\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u0300-\u036F]+[A-Za-z0-9_.%\\\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u2460-\u24E9\u00B9\u00B2\u00B3\u2070-\u209F\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\uFF3F\uFF0D\u20D0-\u20FF\u0300-\u036F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u180B-\u180D\uFFF9-\uFFFB\uD835\uD83C\uDB40\uDC00-\uDFFF-]+)*)["'][\s\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u0300-\u036F]*[:\uFF1A\uFE55\u02D0\u2236\u02F8\uFF1D]\s*("(?:[^"\\]|\\.)*"|'[^']*'|[0-9]+)''',
  );
  // Whole credential header lines inside a string: Cookie
  // and non-Bearer/Basic Authorization schemes (`Token ...`,
  // `Digest ...`) leaked where Bearer/Basic were scrubbed.
  static final RegExp _credentialHeader = RegExp(
    r'\b(Authorization|Set-Cookie|Cookie)\s*:[^\r\n]*',
    caseSensitive: false,
  );

  // A credential `name: value` pair inside a string: an
  // `X-Api-Key:` header line, a YAML `access_token:` line.
  // Scanned by hand, not replaceAllMapped: an innocent pair
  // (`theme: dark`, `https://...`) must not consume the rest
  // of its line, or a credential pair later on the same line
  // would never be seen.
  // The prefix is captured, not `\b`: a percent-encoded
  // first letter (`%74oken:` at a line start or after a
  // space) has no word boundary before the `%`, and the
  // boundary inside `74oken` never fires either, so the
  // encoded colon pair leaked (review silang 33). The
  // `=` spelling of the same name was already scrubbed.
  // Review silang 34: the same encoded name after a
  // `-`, `=` or `:` prefix (`-%74oken:`, `x=%74oken:`,
  // `x:%74oken:`) was outside the prefix class and
  // leaked, as did a quoted name with an unquoted
  // value (`"%74oken": <value>` - the closing quote
  // broke the name-colon join; quoted values were
  // already closed by `_jsonPair`).
  // Review silang 35: a bracketed/backticked name
  // (`[token]:`, `(token):`, `` `token`: ``,
  // `[%74oken]:`) leaked - the closing bracket broke
  // the name-colon join the quote closing already
  // handled. The closing class now carries them; the
  // opening bracket rides in the prefix class.
  // Review silang 36: `{token}:`, `<token>:` and
  // `[[token]]:` leaked - the brace/angle closings
  // were outside the closing class and the double
  // bracket blocked the name. The prefix now takes
  // a run of opening punctuation and the closing a
  // run of bracket/quote characters.
  // Siklus50 (review silang 49 jarum 1): a spaced
  // credential name (`private key:`, `my api key:`)
  // leaked - only `key` alone was judged, and `key`
  // alone is innocent (`public key:`/`sort key:` stand
  // by the same segment judging, pair heads decide).
  // Siklus51 (review silang 50 jarum 1): the separator
  // run leaked too (`my  api  key:`, tab-separated) -
  // a spaced name is judged across any space/tab run,
  // both regexes; segment judging is unchanged.
  // Siklus52 (review silang 51 jarum 1): newline and
  // NBSP between segments leaked the same way
  // (newline/NBSP spellings, JSON pair too) - the
  // run is any whitespace incl. NBSP, both regexes;
  // innocent pair heads still stand by judging.
  // Siklus53 (review silang 52 jarum 1): the explicit
  // class still missed VT/FF, em-space, narrow NBSP
  // and zero-width between segments, and the
  // fullwidth colon/equals spellings leaked whole -
  // the run is any whitespace plus zero-width, the
  // colon is ASCII or fullwidth, both regexes;
  // innocent heads still stand by the same judging.
  static final RegExp _colonName = RegExp(
    r'''(^|[\s\"'`({<,\[/?&#;=:|-]+|\b)([&_%\\A-Za-z\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u249C-\u24E9\uD835\uD83C\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\u180B-\u180D\uFFF9-\uFFFB\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD][A-Za-z0-9_./#&;{}%\\\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u2460-\u24E9\u00B9\u00B2\u00B3\u2070-\u209F\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\uFF3F\uFF0D\u20D0-\u20FF\u0300-\u036F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u180B-\u180D\uFFF9-\uFFFB\uD835\uD83C\uDB40\uDC00-\uDFFF-]*(?:[\s\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u0300-\u036F]+[\\0-9A-Za-z\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u249C-\u24E9\uD835\uD83C][A-Za-z0-9_.%\\\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u2460-\u24E9\u00B9\u00B2\u00B3\u2070-\u209F\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\uFF3F\uFF0D\u20D0-\u20FF\u0300-\u036F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u180B-\u180D\uFFF9-\uFFFB\uD835\uD83C\uDB40\uDC00-\uDFFF-]*)*)([\"'\]\)`}>]*)([\s\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u0300-\u036F]*[;|]?[\s\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u0300-\u036F]*[:\uFF1A\uFE55\u02D0\u2236\u02F8\uA789\uFE13])''',
  );
  // Encoded colon (`token%3A <value>`, double-encoded
  // `token%253A`): the receiving side decodes %3A to
  // `:` and reads the same credential pair. The name
  // is non-greedy so it stops at the FIRST encoded
  // colon; an innocent encoded pair (`genre%3Aaction`,
  // `time%3A12`) stands by the same name judging.
  // Review silang 35: a space before the encoded colon
  // (`token %3A <value>`) and the HTML-entity spellings
  // (`token&#58;`, `token&#x3A;`, `token&colon;`) are
  // the same pair to a receiver that decodes entities.
  // Review silang 36: `token&#58` with no `;` leaked
  // - browsers decode a numeric entity without the
  // semicolon, so it is optional for the numeric
  // spellings (named `&colon;` still requires it).
  // The closing bracket run sits before the entity
  // (`{token}&#58 <value>`), group 3 as in
  // _colonName, so the scrub writes it back.
  static final RegExp _colonEncodedName = RegExp(
    r'''(^|[\s\"'`({<,\[/?&#;=:|-]+)([&_%\\A-Za-z\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u249C-\u24E9\uD835\uD83C\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\u180B-\u180D\uFFF9-\uFFFB\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD][A-Za-z0-9_./#&;{}%\\\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u2460-\u24E9\u00B9\u00B2\u00B3\u2070-\u209F\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\uFF3F\uFF0D\u20D0-\u20FF\u0300-\u036F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u180B-\u180D\uFFF9-\uFFFB\uD835\uD83C\uDB40\uDC00-\uDFFF-]*?)([\"'\]\)`}>]*)\s*(?:%3[Aa]|%253[Aa]|%25253[Aa]|&#0*58;?|&#[xX]0*3[Aa];?|&colon;|\\u003[Aa])''',
  );
  // Arrow pair (`token -> <value>`, review silang 35):
  // same name judging, innocent arrows (`theme ->
  // dark`) stand.
  // Review silang 36: `token => <value>` is the
  // same arrow pair; innocent `theme => dark`
  // stands by the same name judging.
  static final RegExp _arrowName = RegExp(
    r'''(^|[\s\"'`({<,\[/?&#;=:|-]+|\b)([&_%\\A-Za-z\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u249C-\u24E9\uD835\uD83C\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\u180B-\u180D\uFFF9-\uFFFB\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD][A-Za-z0-9_./#&;{}%\\\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u2460-\u24E9\u00B9\u00B2\u00B3\u2070-\u209F\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\uFF3F\uFF0D\u20D0-\u20FF\u0300-\u036F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u180B-\u180D\uFFF9-\uFFFB\uD835\uD83C\uDB40\uDC00-\uDFFF-]*)([\"'\]\)`}>]*)(\s*(?:->|=>|→|⇒|≈|=:))''',
  );
  // Entity equals (`token&#61;<value>`, audit siklus
  // 36): same receiver-decoding argument as the entity
  // colon above.
  static final RegExp _entityEqName = RegExp(
    r'''(^|[\s\"'`({<,\[/?&#;=:|-]+)([&_%\\A-Za-z\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u249C-\u24E9\uD835\uD83C\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\u180B-\u180D\uFFF9-\uFFFB\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD][A-Za-z0-9_./#&;{}%\\\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u2460-\u24E9\u00B9\u00B2\u00B3\u2070-\u209F\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\uFF3F\uFF0D\u20D0-\u20FF\u0300-\u036F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u180B-\u180D\uFFF9-\uFFFB\uD835\uD83C\uDB40\uDC00-\uDFFF-]*?)([\"'\]\)`}>]*)\s*(?:&#0*61;?|&#[xX]0*3[Dd];?|&equals;|\uFF1D)''',
  );

  static (String, int) _scrubColonPairs(String input) {
    // Siklus66 jarum66: equals-scheme ber-spasi
    // (`authorization = Bearer ...`) disapu dulu,
    // sebelum spaced-equals memakan kata skema.
    var (out, count) = _scrubBareAuthorization(input);
    final (colonOut, colonCount) =
        _scrubColonMatches(out, _colonName);
    out = colonOut;
    count += colonCount;
    final (out2, count2) = _scrubColonMatches(out, _colonEncodedName);
    final (out3, count3) = _scrubColonMatches(out2, _arrowName);
    final (out4, count4) = _scrubColonMatches(out3, _entityEqName);
    final (out5, count5) = _scrubSpacedEq(out4);
    final (out6, count6) = _scrubXmlElements(out5);
    final (out7, count7) = _scrubBracketNames(out6);
    final (out8, count8) = _scrubBareEncodedEq(out7);
    final (out9, count9) = _scrubBareAuthorization(out8);
    return (
      out9,
      count +
          count2 +
          count3 +
          count4 +
          count5 +
          count6 +
          count7 +
          count8 +
          count9,
    );
  }

  // Bracketed name with no colon (`[token] <value>`,
  // `(token) <value>`, `` `token` <value> ``, review
  // silang 35) and the equals spelling (`[token]=
  // <value>`). Narrow: the space form counts only when
  // the first value token is token-shaped (digit,
  // symbol, mixed case, or 8+ letters), so prose
  // (`[password] reset instructions`, `[token]
  // expired`) stands; the equals form is an assignment
  // whatever the value shape.
  static final RegExp _bracketName = RegExp(
    r'''(^|[\s\"'({<,\[/?&#;=:|-])(\[\[|[\[(`{<])([&_%\\A-Za-z\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u249C-\u24E9\uD835\uD83C\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\u180B-\u180D\uFFF9-\uFFFB\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD][A-Za-z0-9_./#&;{}%\\\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u0400-\u04FF\u2460-\u24E9\u00B9\u00B2\u00B3\u2070-\u209F\u1D00-\u1D2B\u1D43-\u1D5A\u1D9C\u02B0-\u02CF\u02E0-\u02FF\u017F\u0262\u026A\u0274\u0280\u028F\u0299\u029C\u029F\uA730\uA731\uA7AF\u13A0-\u13FF\u0530-\u058F\u10A0-\u10FF\u1C90-\u1CBF\u2D00-\u2D2F\u00C0-\u024F\u1E00-\u1EFF\uFB00-\uFB06\uD801\uFF3F\uFF0D\u20D0-\u20FF\u0300-\u036F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFE00-\uFE0F\uFEFF\u00AD\u180B-\u180D\uFFF9-\uFFFB\uD835\uD83C\uDB40\uDC00-\uDFFF-]*)(\]\]|[\])`}>])(\s*=\s*|\s+)''',
  );

  static (String, int) _scrubBracketNames(String input) {
    final out = StringBuffer();
    var count = 0;
    var pos = 0;
    var search = 0;
    while (search <= input.length) {
      final m = _bracketName.allMatches(input, search).firstOrNull;
      if (m == null) break;
      if (m.start < pos || !_isCredentialName((m.group(3) ?? ''))) {
        search = m.start + 1;
        continue;
      }
      var end = input.indexOf('\n', m.end);
      if (end < 0) end = input.length;
      final rest = input.substring(m.end, end);
      final firstToken = rest.trim().split(RegExp(r'\s+')).first;
      if (firstToken.isEmpty) {
        search = m.start + 1;
        continue;
      }
      final equals = (m.group(5) ?? '').contains('=');
      if (!equals && !_isBracketValue(firstToken)) {
        search = m.start + 1;
        continue;
      }
      out.write(input.substring(pos, m.start));
      out.write(
        '${m.group(1)}${m.group(2)}${m.group(3)}${m.group(4)}'
        '${equals ? '=' : ' '}',
      );
      if (equals) {
        // Scrub the value token only; the rest of the
        // line (`[token]=<value> w=200`) survives.
        final valueStart = input.indexOf(firstToken, m.end);
        pos = valueStart + firstToken.length;
      } else {
        pos = end;
      }
      search = pos;
      count++;
    }
    out.write(input.substring(pos));
    return (out.toString(), count);
  }

  // Siklus57: format kunci lain - env/INI/TOML
  // spaced equals (`export TOKEN = v`, `token= v`,
  // `auth.token = "v"`) dan atribut XML terkutip
  // (`token="v"`) bocor utuh; bentuk rapat tak
  // terkutip sudah ditutup _bareParam. Pindai tangan:
  // nama dinilai judging yang sama (innocent
  // `theme = dark`/`public_key = v` berdiri), hanya
  // token nilai yang dibuang, sisa baris utuh.
  static (String, int) _scrubSpacedEq(String input) {
    final out = StringBuffer();
    var count = 0;
    var pos = 0;
    var i = 0;
    bool nameChar(int c) =>
        (c >= 0x30 && c <= 0x39) ||
        (c >= 0x41 && c <= 0x5A) ||
        (c >= 0x61 && c <= 0x7A) ||
        c == 0x5F ||
        c == 0x2D ||
        c == 0x2E ||
        c == 0x25 ||
        c == 0x5C ||
        c > 0x7F;
    while (i < input.length) {
      if (input[i] != '=') {
        i++;
        continue;
      }
      final prev = i > 0 ? input[i - 1] : '';
      final next = i + 1 < input.length ? input[i + 1] : '';
      if (prev == '=' ||
          prev == '<' ||
          prev == '>' ||
          prev == '!' ||
          next == '=' ||
          next == '>' ||
          next == ':') {
        i++;
        continue;
      }
      var nameEnd = i;
      while (nameEnd > 0 &&
          (input[nameEnd - 1] == ' ' ||
              input[nameEnd - 1] == '\t' ||
              input[nameEnd - 1] == '"' ||
              input[nameEnd - 1] == "'")) {
        nameEnd--;
      }
      var nameStart = nameEnd;
      while (nameStart > 0 &&
          nameChar(input.codeUnitAt(nameStart - 1))) {
        nameStart--;
      }
      final spacedBefore = nameEnd < i;
      var valueStart = i + 1;
      while (valueStart < input.length &&
          (input[valueStart] == ' ' ||
              input[valueStart] == '\t')) {
        valueStart++;
      }
      final spacedAfter = valueStart > i + 1;
      if (nameStart == nameEnd ||
          valueStart >= input.length ||
          input[valueStart] == '\n') {
        i++;
        continue;
      }
      final quote = input[valueStart];
      final quoted = quote == '"' || quote == "'";
      if (!spacedBefore && !spacedAfter && !quoted) {
        i++;
        continue;
      }
      final name = input.substring(nameStart, nameEnd);
      // Siklus58: passwordless auth/authentication
      // = v frasa innocent; nama auth sendiri judge.
      if (const {'auth', 'authentication'}
              .contains(name.toLowerCase()) &&
          RegExp(r'\bpasswordless[ \t]*$', caseSensitive: false)
              .hasMatch(input.substring(0, nameStart))) {
        i++;
        continue;
      }
      if (!_isCredentialName(name)) {
        // Siklus58: nama dua kata berjarak
        // (pass code123zz = v, private key = v)
        // dinilai gabungan; innocent public key /
        // pass grade / passwordless auth berdiri
        // oleh judging gabungan yang sama.
        var prevEnd = nameStart;
        while (prevEnd > 0 &&
            (input[prevEnd - 1] == ' ' ||
                input[prevEnd - 1] == '\t')) {
          prevEnd--;
        }
        var prevStart = prevEnd;
        while (prevStart > 0 &&
            nameChar(input.codeUnitAt(prevStart - 1))) {
          prevStart--;
        }
        if (prevStart == prevEnd ||
            prevEnd == nameStart ||
            !_isCredentialName(
              input.substring(prevStart, nameEnd),
            )) {
          i++;
          continue;
        }
      }
      int valueEnd;
      if (quoted) {
        final close = input.indexOf(quote, valueStart + 1);
        if (close < 0 || close == valueStart + 1) {
          i++;
          continue;
        }
        valueEnd = close;
        out.write(input.substring(pos, valueStart + 1));
        pos = valueEnd;
      } else {
        valueEnd = valueStart;
        while (valueEnd < input.length &&
            !' \t\r\n,;}]'.contains(input[valueEnd])) {
          valueEnd++;
        }
        if (valueEnd == valueStart) {
          i++;
          continue;
        }
        out.write(input.substring(pos, valueStart));
        pos = valueEnd;
      }
      count++;
      i = pos;
    }
    out.write(input.substring(pos));
    return (out.toString(), count);
  }

  // Siklus57: elemen XML `<token>v</token>` bocor
  // utuh; innocent `<theme>dark</theme>` berdiri
  // oleh judging nama yang sama.
  static (String, int) _scrubXmlElements(String input) {
    var count = 0;
    // Siklus58: namespace (<x:token>), atribut
    // (<token lang="en">, <x:token lang="en">) dan
    // CDATA (<token><![CDATA[v]]></token>) bocor
    // utuh; nama lokal dinilai judging yang sama,
    // innocent <x:theme>/CDATA theme berdiri.
    final out = input.replaceAllMapped(
      RegExp(
        r'<([^\s<>/=]+)(?:\s[^>]*)?>'
        r'((?:<!\[CDATA\[[\s\S]*?\]\]>|[^<])*)'
        r'</\1\s*>',
      ),
      (m) {
        final tag = m.group(1)!;
        final local = tag.contains(':')
            ? tag.substring(tag.lastIndexOf(':') + 1)
            : tag;
        if (m.group(2)!.isEmpty || !_isCredentialName(local)) {
          return (m.group(0) ?? '');
        }
        count++;
        return '<$tag></$tag>';
      },
    );
    return (out, count);
  }

  // Siklus58: persen equals bare/ganda
  // (token%3Dv, token%253Dv) tanpa pemisah
  // ?&#;/ bocor utuh; bentuk berpemisah sudah
  // ditutup _paramEncodedEq/_pathParamEncodedEq.
  // Hanya token nilai dibuang, komentar ekor dan
  // innocent genre%3Daksi berdiri.
  static (String, int) _scrubBareEncodedEq(String input) {
    final out = StringBuffer();
    var count = 0;
    var pos = 0;
    for (final m in RegExp(r'%(?:25)*3[Dd]').allMatches(input)) {
      if (m.start < pos) continue;
      var nameStart = m.start;
      while (nameStart > pos) {
        final c = input.codeUnitAt(nameStart - 1);
        final nameChar = (c >= 0x30 && c <= 0x39) ||
            (c >= 0x41 && c <= 0x5A) ||
            (c >= 0x61 && c <= 0x7A) ||
            c == 0x5F ||
            c == 0x2D ||
            c == 0x2E ||
            c == 0x25 ||
            c == 0x5C ||
            c > 0x7F;
        if (!nameChar) break;
        nameStart--;
      }
      if (nameStart == m.start) continue;
      var valueEnd = m.end;
      while (valueEnd < input.length &&
          !' \t\r\n&#;?"\'}]<>/'.contains(input[valueEnd])) {
        valueEnd++;
      }
      if (valueEnd == m.end) continue;
      if (!_isCredentialName(input.substring(nameStart, m.start))) {
        continue;
      }
      out.write(input.substring(pos, m.end));
      pos = valueEnd;
      count++;
    }
    out.write(input.substring(pos));
    return (out.toString(), count);
  }

  // Siklus58 (keputusan tertulis): bare
  // authorization/authentication + nilai
  // berbentuk token (kapital+digit/simbol/campur)
  // judge seperti header; kata prosa berdigit
  // (authorization required7) berdiri.
  static (String, int) _scrubBareAuthorization(String input) {
    var count = 0;
    // Siklus65: authorization=Bearer <nilai pendek>
    // - kata skema dimakan equals-scrub, nilai
    // pendek tertinggal; judge di sini sebelum
    // bentuk bare biasa.
    // Siklus66: skema lain (Negotiate/NTLM/HOBA),
    // pemisah ganda (== / :=), nilai berkutip, dan
    // nama kredensial lain (apikey/x-api-key/token)
    // yang nilainya skema+nilai bocor akar sama:
    // kata skema dimakan equals-scrub, nilai tinggal.
    // Siklus67 jarum67: proxy/x-authorization,
    // skema tak dikenal (authorization=<scheme>
    // <token>), nilai berkutip/map/YAML sama akar:
    // daftar skema berhingga + tanpa kutip bocor.
    // Prosa tanpa pemisah (authorization required,
    // token economy, basic law) tidak disentuh.
    // Siklus69 jarum69: nama underscore
    // (proxy_authorization/api_key), skema satu
    // huruf/bertitik, nilai di baris berikut
    // (kunci innocent berkolon tidak dimakan).
    // Siklus70 jarum70: nama camelCase gabung
    // (proxyAuthorization/xAuthorization/xApiKey),
    // nilai baris berikut CRLF/CR, pemisah NBSP.
    // Siklus71 jarum71: pemisah whitespace lain
    // (FF/VT/thin/ideographic/line-sep) sama.
    // Siklus72 jarum72: nama bertitik config
    // (proxy.authorization/x.api.key/api.key)
    // sama akar: kata skema dimakan equals-
    // scrub, nilai tinggal.
    // Siklus73 jarum72 sisa: nama tetangga
    // Siklus76 jarum75: nama double-encoded
        // (%2561), %uXXXX, UTF-8/fullwidth huruf
        // pertama + skema/nilai %uXXXX sama akar;
        // innocent double/%u theme berdiri.
        // Siklus75 jarum74: nama/skema/nilai
    // ter-encode huruf (%61uthorization,
    // auth%6Frization, nama%20=, %42earer,
    // nilai %52...) sama akar; %20 di nilai
    // tetap pemisah, innocent %74heme berdiri.
    // Siklus74 jarum73: bentuk URL-encoded
    // (Authorization%3DBearer%20nilai, %3A, +)
    // dan skema di baris berikut berindentasi
    // (authorization=\n  Bearer nilai) sama akar;
    // kunci innocent berkolon di baris berikut
    // (theme: dark) tetap berdiri.
    // (accessToken/apiSecret/xAuthToken) + pemisah
    // tak-terlihat (ZWSP/ZWNJ/ZWJ/BOM) sama akar.
    input = input.replaceAllMapped(
      RegExp(
        r'(?:^|([^A-Za-z0-9_]))((?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)(?:\.|%2E|%252E|%u002E|．|%EF%BC%8E)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:\.|%2E|%252E|%u002E|．|%EF%BC%8E)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:\.|%2E|%252E|%u002E|．|%EF%BC%8E)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:\.|%2E|%252E|%u002E|．|%EF%BC%8E)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:\.|%2E|%252E|%u002E|．|%EF%BC%8E)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)'
            r'|(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)(?:A|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:A|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:A|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:K|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:c|%63|%43|%2563|%2543|%u0063|%u0043|ｃ|Ｃ|%EF%BD%83|%EF%BC%A3)(?:c|%63|%43|%2563|%2543|%u0063|%u0043|ｃ|Ｃ|%EF%BD%83|%EF%BC%A3)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:s|%73|%53|%2573|%2553|%u0073|%u0053|ｓ|Ｓ|%EF%BD%93|%EF%BC%B3)(?:s|%73|%53|%2573|%2553|%u0073|%u0053|ｓ|Ｓ|%EF%BD%93|%EF%BC%B3)(?:T|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)'
            r'|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:S|%73|%53|%2573|%2553|%u0073|%u0053|ｓ|Ｓ|%EF%BD%93|%EF%BC%B3)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:c|%63|%43|%2563|%2543|%u0063|%u0043|ｃ|Ｃ|%EF%BD%83|%EF%BC%A3)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:A|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:T|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)(?:[-_]|%2D|%5F|%252D|%255F|%u002D|%u005F|－|＿|%EF%BC%8D|%EF%BC%BF)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:[-_]|%2D|%5F|%252D|%255F|%u002D|%u005F|－|＿|%EF%BC%8D|%EF%BC%BF)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)'
            r'|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:c|%63|%43|%2563|%2543|%u0063|%u0043|ｃ|Ｃ|%EF%BD%83|%EF%BC%A3)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:[-_]|%2D|%5F|%252D|%255F|%u002D|%u005F|－|＿|%EF%BC%8D|%EF%BC%BF)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)'
            r'|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:[-_]|%2D|%5F|%252D|%255F|%u002D|%u005F|－|＿|%EF%BC%8D|%EF%BC%BF)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:[-_]|%2D|%5F|%252D|%255F|%u002D|%u005F|－|＿|%EF%BC%8D|%EF%BC%BF)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)|(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:s|%73|%53|%2573|%2553|%u0073|%u0053|ｓ|Ｓ|%EF%BD%93|%EF%BC%B3)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:c|%63|%43|%2563|%2543|%u0063|%u0043|ｃ|Ｃ|%EF%BD%83|%EF%BC%A3)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)|(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:s|%73|%53|%2573|%2553|%u0073|%u0053|ｓ|Ｓ|%EF%BD%93|%EF%BC%B3)(?:s|%73|%53|%2573|%2553|%u0073|%u0053|ｓ|Ｓ|%EF%BD%93|%EF%BC%B3)(?:w|%77|%57|%2577|%2557|%u0077|%u0057|ｗ|Ｗ|%EF%BD%97|%EF%BC%B7)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:d|%64|%44|%2564|%2544|%u0064|%u0044|ｄ|Ｄ|%EF%BD%84|%EF%BC%A4))["\x27]?(?:[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]|%20)*'
        r'(?:==|:=|[=:]|%3[da]|%253[da]|%u003[da])(?:[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]|%20)*(?:\r?\n|\r)?[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*["\x27]?[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*'
        r'(?:Bearer|Basic|token|Digest|Negotiate|NTLM|HOBA'
        r'|(?:[A-Za-z]|(?:%(?!20)[0-9A-Fa-f]{2}|%u[0-9A-Fa-f]{4}))(?:[A-Za-z0-9._-]|(?:%(?!20)[0-9A-Fa-f]{2}|%u[0-9A-Fa-f]{4})){0,63})'
        r'(?:(?:[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]|%20|\+)+|[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*\r?\n[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*|[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*\r[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*)["\x27]?'
            r'((?:[A-Za-z0-9._~+/=-]|(?:%(?!20)[0-9A-Fa-f]{2}|%u[0-9A-Fa-f]{4}))+)(?![A-Za-z0-9._~+/=-]*[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*:)',
        caseSensitive: false,
      ),
      (m) {
        count++;
        return '${m.group(1) ?? ''}${m.group(2)!}';
      },
    );
    final out = input.replaceAllMapped(
      RegExp(
        r'\b(authorization|authentication)[ \t]+'
        r'([A-Za-z0-9._~+/=-]+)',
        caseSensitive: false,
      ),
      (m) {
        final value = m.group(2)!;
        final hasDigit = value.contains(RegExp(r'[0-9]'));
        final hasUpper = value.contains(RegExp(r'[A-Z]'));
        final hasLower = value.contains(RegExp(r'[a-z]'));
        final hasSymbol = value.contains(RegExp(r'[._~+/=-]'));
        final tokenShaped = (hasDigit && (hasUpper || hasSymbol)) ||
            (hasUpper && hasLower && hasSymbol);
        if (!tokenShaped) return (m.group(0) ?? '');
        count++;
        return m.group(1)!;
      },
    );
    return (out, count);
  }

  static bool _isBracketValue(String value) {
    if (value.contains(RegExp(r'[0-9]'))) return true;
    if (value.contains(RegExp(r'[._~+/=-]'))) return true;
    if (value.contains(RegExp(r'[a-z]')) &&
        value.contains(RegExp(r'[A-Z]'))) {
      return true;
    }
    // 7 plain letters count too (`[token] abcdefg`
    // leaked, review silang 36), except prose words
    // that follow a bracketed name in a note
    // (`[token] expired` stands).
    if (value.length >= 8) return true;
    // 6 plain letters too (`[token] abcdef`,
    // siklus 38), except prose words.
    return value.length >= 6 &&
        !_bracketProseWords.contains(value.toLowerCase());
  }

  static const Set<String> _bracketProseWords = {
    'expired', 'invalid', 'missing', 'revoked',
    'pending', 'deleted', 'updated', 'created',
    'changed', 'success', 'failure', 'warning',
    'message', 'details', 'options', 'account',
    'profile', 'pairing', 'setting',
    'failed', 'denied', 'absent', 'active', 'stored',
    'loaded',
    // Review silang 38 over-scrub: `[token] monkey|banana|
    // tiktok|status` - prose/endpoint words, not values.
    'monkey', 'banana', 'tiktok', 'status',
  };

  static (String, int) _scrubColonMatches(String input, RegExp pattern) {
    final out = StringBuffer();
    var count = 0;
    var pos = 0;
    // Overlap-aware: an innocent pair must not consume
    // the prefix of a credential pair right after it
    // (`x:%74oken:` - the `x:` match ate the `:` the
    // encoded name needed as its prefix).
    var search = 0;
    while (search <= input.length) {
      final m = pattern.allMatches(input, search).firstOrNull;
      if (m == null) break;
      // Siklus67 jarum67 YAML: baris kredensial yang
      // sudah disapu (`authorization` + newline +
      // `theme: dark`) bukan nama berjarak satu;
      // segmen pertama kredensial utuh + sisa innocent
      // = dua kunci, kunci innocent berdiri. Nama
      // berjarak asli (`private` newline `key:`)
      // segmen pertamanya bukan kredensial utuh.
      if ((m.group(2) ?? '').contains('\n')) {
        final segments = (m.group(2) ?? '')
            .split(RegExp(r'\s+'))
            .where((e) => e.isNotEmpty)
            .toList();
        if (segments.length > 1 &&
            _isCredentialName(segments.first) &&
            !_isCredentialName(segments.skip(1).join(' '))) {
          search = m.start + 1;
          continue;
        }
      }
      if (m.start < pos || !_isCredentialName((m.group(2) ?? ''))) {
        // Siklus58: frasa innocent berjarak
        // (passwordless auth:) tidak boleh di-rematch
        // sub-namanya (auth:) yang judge sendiri.
        search = RegExp(r'\s').hasMatch(m.group(2) ?? '')
            ? m.end
            : m.start + 1;
        continue;
      }
      // Siklus58: pola tanpa nama berjarak (encoded/
      // arrow/entity) hanya melihat auth-nya;
      // passwordless tepat sebelumnya membuatnya
      // frasa deskriptor innocent yang sama.
      if (const {'auth', 'authentication'}
              .contains((m.group(2) ?? '').toLowerCase()) &&
          RegExp(r'\bpasswordless[ \t]*$', caseSensitive: false)
              .hasMatch(input.substring(0, m.start))) {
        search = m.end;
        continue;
      }
      var end = input.indexOf('\n', m.end);
      if (end < 0) end = input.length;
      if (input.substring(m.end, end).trim().isEmpty) {
        search = m.start + 1;
        continue;
      }
      out.write(input.substring(pos, m.start));
      // Preserve a literal separator (`:`/` ->`); an
      // encoded colon is written back as `:`.
      final separator =
          m.groupCount >= 4 && m.group(4) != null ? (m.group(4) ?? '') : ':';
      out.write('${m.group(1)}${m.group(2)}${m.group(3)}$separator');
      pos = end;
      search = end;
      count++;
    }
    out.write(input.substring(pos));
    return (out.toString(), count);
  }

  static const Set<String> _credentialSegments = {
    'password',
    'passwd',
    'secret',
    'token',
    'auth',
    'session',
    'cookie',
    'credential',
    'credentials',
    'apikey',
    'privatekey',
    'accesskey',
    'refreshkey',
    // Fused key family (review silang 38): the pair form
    // (`license_key:`) was judged, the fused form
    // (`licensekey:`) leaked - only `refreshkey` had been
    // added. Exact segments only, so innocent fused words
    // (`monkey`, `donkey`, `hockey`, `keyboard`) stand.
    'licensekey',
    'sshkey',
    'gpgkey',
    'pgpkey',
    'servicekey',
    'consumerkey',
    'webhookkey',
    'sharedkey',
    'rootkey',
    'adminkey',
    'devicekey',
    'backupkey',
    'recoverykey',
    'vaultkey',
    'appkey',
    'serverkey',
    'masterkey',
    'clientkey',
    'signingkey',
    'encryptionkey',
    'hmackey',
    'tlskey',
    // Siklus43: the auth/session/secret fused heads were
    // judged only via their head segment + `key`
    // remainder, so single-letter variants (`authkeyx`)
    // had no fused head to judge by. Same family as the
    // encrypted-backup needle list (siklus42).
    'authkey',
    'sessionkey',
    'secretkey',
    'sig',
    'signature',
    'sid',
    'authentication',
    'authorization',
    // `bearer:`/`bearers:` as a name (review silang
    // 35): the scheme word carrying a value is
    // credential material, judged like `token:`.
    'bearer',
    'pwd',
    'jwt',
    'otp',
    // Siklus44 audit: encrypted backup judges exact
    // `pin`; portable judged it nowhere.
    'pin',
    // Siklus54 (review silang 53 jarum 1, decided
    // written): `passkey` is credential material
    // (WebAuthn), judged like `pin` - innocent
    // pair words (`monkey123`, `hotkey123`) contain
    // no such segment and stand.
    'passkey',
    // Siklus56 (keputusan tertulis): `keychain` adalah
    // penyimpan kredensial, judge seperti `passkey`;
    // innocent turkey/keylime tidak mengandung segmen
    // ini dan berdiri.
    'keychain',
    // Siklus57 (keputusan tertulis): passcode/
    // passphrase/totp/sessionid materi kredensial
    // seperti passkey; innocent keystone/keyword
    // tidak mengandung segmen ini dan berdiri.
    'passcode',
    'passphrase',
    'totp',
    'sessionid',
  };

  // Whole-name session-cookie shapes whose credential word is
  // fused with a vendor prefix (`jsessionid`, `phpsessid`):
  // no segment boundary exists to judge by.
  static const Set<String> _sessionCookieNames = {
    'jsessionid',
    'phpsessid',
    'sessid',
  };

  // Credential words that count as the TAIL of a fused segment
  // (`mytoken`, `accesstoken`, `clientsecret`, `oauth`): the
  // substring scrubber before the segment rewrite caught
  // these, exact-segment judging let them leak again (review
  // silang 31). `sig` is excluded - it is a head fragment of
  // innocent words (`design`), never a fused tail.
  static const List<String> _credentialTails = [
    'password',
    'passwd',
    'secret',
    'token',
    'auth',
    'session',
    'cookie',
    'credential',
    'credentials',
    'signature',
    'pwd',
    'jwt',
    'otp',
    // Siklus50 (review silang 49 jarum 1): `pin` as a
    // fused tail (`userpin`, `vwxyzpin`) leaked on both
    // layers; innocent pin-words stand by exact name in
    // _isCredentialName, never by prefix. Siklus51:
    // the wrap form judges too, family by exact name.
    'pin',
    'passcode',
    'passphrase',
  ];

  // Remainders that keep a credential head credential-shaped
  // (`sessionid`, `tokenkey`, `passwordhash`) without eating
  // innocent heads (`author`, `secretary`, `tokenize`).
  static const Set<String> _credentialRemainders = {
    'id',
    'key',
    'code',
    'hash',
    'value',
  };


  // Siklus55 (review silang 54 jarum 1): fold every
  // spelling a normalising receiver reads as the
  // plain name - JSON unicode escapes, fullwidth,
  // homoglyph confusables (Cyrillic/Greek),
  // mathematical/circled letters, circled/
  // superscript digits - and drop format marks
  // (ZWNJ/ZWJ/bidi/VS/tag/combining) that carry no
  // name identity. Judging below is unchanged, so
  // innocent folded names stand by the same rules.
  static String _foldCredentialSpelling(String name) {
    var text = name;
    // Siklus56: escape varian yang sama dibaca penerima
    // yang men-decode - \\u{74}, \\U00000074, entitas
    // HTML &#116;/&#x74; - di-decode di pintu yang sama.
    for (var pass = 0; pass < 3; pass++) {
      // Siklus57: escape lain yang dibaca penerima -
      // \x74, CSS \74<spasi>, oktal \164 - di pintu
      // yang sama. CSS (terminator spasi) sebelum
      // oktal: \164<spasi> adalah CSS, \164oken oktal.
      var next = text.replaceAllMapped(
        RegExp(r'\\x([0-9A-Fa-f]{2})'),
        (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
      );
      // Siklus58: CSS 6 digit tanpa terminator
      // (\000074oken) dan CSS pendek tanpa terminator
      // (\74oken, \6fken) dibaca penerima CSS yang
      // sama; dua lapis (\5c 74oken -> \74oken)
      // ter-decode oleh loop pass yang sama.
      next = next.replaceAllMapped(
        RegExp(r'\\([0-9A-Fa-f]{6})(?![0-9A-Fa-f])'),
        (m) {
          final c = int.parse(m.group(1)!, radix: 16);
          return c <= 0x10FFFF ? String.fromCharCode(c) : ' ';
        },
      );
      // Siklus58: CSS 6 digit tanpa terminator
      // (\000074oken) dan CSS pendek tanpa terminator
      // (\74oken, \6fken) dibaca penerima CSS yang
      // sama; dua lapis (\5c 74oken -> \74oken)
      // ter-decode oleh loop pass yang sama.
      next = next.replaceAllMapped(
        RegExp(r'\\([0-9A-Fa-f]{6})(?![0-9A-Fa-f])'),
        (m) {
          final c = int.parse(m.group(1)!, radix: 16);
          return c <= 0x10FFFF ? String.fromCharCode(c) : ' ';
        },
      );
      next = next.replaceAllMapped(
        RegExp(r'\\([0-9A-Fa-f]{1,6})[ \t]'),
        (m) {
          final c = int.parse(m.group(1)!, radix: 16);
          return c <= 0x10FFFF ? String.fromCharCode(c) : ' ';
        },
      );
      next = next.replaceAllMapped(
        RegExp(r'\\([0-3][0-7]{2})(?![0-9])'),
        (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 8)),
      );
      next = next.replaceAllMapped(
        RegExp(r'\\([0-9A-Fa-f]{1,2})(?![0-9A-Fa-f \t])'),
        (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
      );
      next = next.replaceAllMapped(
        RegExp(r'\\([0-9A-Fa-f]{1,2})(?![0-9A-Fa-f \t])'),
        (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
      );
      next = next.replaceAllMapped(
        RegExp(r'\\u\{([0-9A-Fa-f]{1,6})\}'),
        (m) {
          final c = int.parse(m.group(1)!, radix: 16);
          return c <= 0x10FFFF ? String.fromCharCode(c) : ' ';
        },
      );
      next = next.replaceAllMapped(
        RegExp(r'\\U([0-9A-Fa-f]{8})'),
        (m) {
          final c = int.parse(m.group(1)!, radix: 16);
          return c <= 0x10FFFF ? String.fromCharCode(c) : ' ';
        },
      );
      next = next.replaceAllMapped(
        RegExp(r'&#(?:[xX]([0-9A-Fa-f]{1,6})|([0-9]{1,7}));'),
        (m) {
          final c = m.group(1) != null
              ? int.parse(m.group(1)!, radix: 16)
              : int.parse(m.group(2)!);
          return c <= 0x10FFFF ? String.fromCharCode(c) : ' ';
        },
      );
      next = next.replaceAllMapped(
        RegExp(r'\\u([0-9A-Fa-f]{4})'),
        (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
      );
      if (next == text) break;
      text = next;
    }
    final out = StringBuffer();
    for (final c in text.runes) {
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
          // interlinear annotation, combining enclosing
          // (keycap) - format tanpa identitas nama.
          (c >= 0xE0100 && c <= 0xE01EF) ||
          (c >= 0x180B && c <= 0x180D) ||
          (c >= 0xFFF9 && c <= 0xFFFB) ||
          (c >= 0x20D0 && c <= 0x20F0)) {
        continue;
      }
      // Siklus58: lipatan banyak huruf - sharp-s
      // (pass-word ejaan Jerman), ligatur ff/fi/fl/
      // ffi/ffl/st, ae/oe; innocent profile/pasta/
      // office berdiri oleh judging yang sama.
      final multi = const {
        0x00DF: 'ss', 0x1E9E: 'ss',
        0x00E6: 'ae', 0x00C6: 'ae',
        0x0153: 'oe', 0x0152: 'oe',
        0xFB00: 'ff', 0xFB01: 'fi', 0xFB02: 'fl',
        0xFB03: 'ffi', 0xFB04: 'ffl', 0xFB05: 'st',
        0xFB06: 'st',
      }[c];
      if (multi != null) {
        out.write(multi);
        continue;
      }
      final confusable = _confusableFold[c];
      if (confusable != null) {
        out.writeCharCode(confusable);
        continue;
      }
      if (c >= 0xFF01 && c <= 0xFF5E) {
        out.writeCharCode(c - 0xFEE0);
        continue;
      }
      // Siklus57: parenthesized/squared/regional
      // indicator letters membawa hurufnya.
      if (c >= 0x249C && c <= 0x24B5) {
        out.writeCharCode(0x61 + c - 0x249C);
        continue;
      }
      if (c >= 0x1F1E6 && c <= 0x1F1FF) {
        out.writeCharCode(0x41 + c - 0x1F1E6);
        continue;
      }
      if (c >= 0x1F130 && c <= 0x1F149) {
        out.writeCharCode(0x41 + c - 0x1F130);
        continue;
      }
      if (c >= 0x1F170 && c <= 0x1F189) {
        out.writeCharCode(0x41 + c - 0x1F170);
        continue;
      }
      if (c >= 0x24B6 && c <= 0x24CF) {
        out.writeCharCode(0x41 + c - 0x24B6);
        continue;
      }
      if (c >= 0x24D0 && c <= 0x24E9) {
        out.writeCharCode(0x61 + c - 0x24D0);
        continue;
      }
      if (c >= 0x2460 && c <= 0x2468) {
        out.writeCharCode(0x31 + c - 0x2460);
        continue;
      }
      if (c == 0x24EA || c == 0x2070) {
        out.writeCharCode(0x30);
        continue;
      }
      if (c == 0x00B9 || c == 0x00B2 || c == 0x00B3) {
        out.writeCharCode(c == 0x00B9 ? 0x31 : (c == 0x00B2 ? 0x32 : 0x33));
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
      out.writeCharCode(math >= 0 ? math : c);
    }
    return out.toString();
  }

  // Homoglyph letters a receiver (or a reader)
  // reads as the Latin letter: Cyrillic and Greek
  // lookalikes of the letters credential names use.
  static const Map<int, int> _confusableFold = {
    0x0430: 0x61, 0x0435: 0x65, 0x043E: 0x6F, 0x0440: 0x70,
    0x0441: 0x63, 0x0443: 0x79, 0x0445: 0x78, 0x0456: 0x69,
    0x0458: 0x6A, 0x0455: 0x73, 0x04BB: 0x68, 0x043A: 0x6B,
    0x043C: 0x6D, 0x043D: 0x68, 0x0442: 0x74, 0x0432: 0x62,
    0x0410: 0x41, 0x0412: 0x42, 0x0415: 0x45, 0x041A: 0x4B,
    0x041C: 0x4D, 0x041D: 0x48, 0x041E: 0x4F, 0x0420: 0x50,
    0x0421: 0x43, 0x0422: 0x54, 0x0425: 0x58, 0x0406: 0x49,
    0x0408: 0x4A, 0x0405: 0x53, 0x04BA: 0x48,
    0x03B1: 0x61, 0x03B5: 0x65, 0x03B9: 0x69, 0x03BA: 0x6B,
    0x03BD: 0x76, 0x03BF: 0x6F, 0x03C1: 0x70, 0x03C4: 0x74,
    0x03C5: 0x75, 0x03C7: 0x78, 0x03C9: 0x77, 0x03B3: 0x79,
    0x03BC: 0x75, 0x03C0: 0x6E,
    0x0391: 0x41, 0x0392: 0x42, 0x0395: 0x45, 0x0397: 0x48,
    0x0399: 0x49, 0x039A: 0x4B, 0x039C: 0x4D, 0x039D: 0x4E,
    0x039F: 0x4F, 0x03A1: 0x50, 0x03A4: 0x54, 0x03A7: 0x58,
    0x0396: 0x5A,
    0x0251: 0x61, 0x0261: 0x67, 0x2113: 0x6C,
    // Siklus56: small caps, Cherokee dan Armenian
    // lookalike huruf nama kredensial.
    0x1D00: 0x61, 0x0299: 0x62, 0x1D04: 0x63,
    0x1D05: 0x64, 0x1D07: 0x65, 0xA730: 0x66,
    0x0262: 0x67, 0x029C: 0x68, 0x026A: 0x69,
    0x1D0A: 0x6A, 0x1D0B: 0x6B, 0x029F: 0x6C,
    0x1D0D: 0x6D, 0x0274: 0x6E, 0x1D0F: 0x6F,
    0x1D18: 0x70, 0xA7AF: 0x71, 0x0280: 0x72,
    0xA731: 0x73, 0x1D1B: 0x74, 0x1D1C: 0x75,
    0x1D20: 0x76, 0x1D21: 0x77, 0x028F: 0x79,
    0x1D22: 0x7A, 0x1D2C: 0x41,
    0x13AA: 0x41, 0x13F4: 0x42, 0x13DF: 0x43,
    0x13AC: 0x45, 0x13BB: 0x48, 0x13A2: 0x49,
    0x13AB: 0x4A, 0x13E6: 0x4B, 0x13B7: 0x4D,
    0x13BE: 0x4F, 0x13E2: 0x50, 0x13DA: 0x53,
    0x13D6: 0x54, 0x13D9: 0x56, 0x13B3: 0x57,
    0x13A9: 0x59, 0x13C3: 0x5A,
    0x0585: 0x6F, 0x0578: 0x6E, 0x0561: 0x61,
    0x057D: 0x75, 0x0580: 0x72, 0x057F: 0x74,
    0x0565: 0x65, 0x0573: 0x63, 0x057A: 0x70,
    0x0571: 0x64, 0x057B: 0x6A, 0x0570: 0x68,
    // Siklus57: modifier letter + long s lookalike
    // huruf nama kredensial.
    0x1D43: 0x61, 0x1D47: 0x62, 0x1D9C: 0x63,
    0x1D48: 0x64, 0x1D49: 0x65, 0x1D4F: 0x6B,
    0x02E1: 0x6C, 0x1D50: 0x6D, 0x207F: 0x6E,
    0x1D52: 0x6F, 0x1D56: 0x70, 0x02B3: 0x72,
    0x02E2: 0x73, 0x1D57: 0x74, 0x1D58: 0x75,
    0x2C7D: 0x76, 0x02B7: 0x77, 0x02E3: 0x78,
    0x02B8: 0x79, 0x017F: 0x73,
    // Siklus58: Deseret/Osage/Georgian (kapital +
    // kecil + Mtavruli/Nuskhuri) dan huruf Latin-1
    // beraksen dilipat ke huruf dasarnya; innocent
    // Georgian tema berdiri oleh judging yang sama.
    0x10400: 0x69, 0x10401: 0x65, 0x10402: 0x61, 0x10403: 0x61,
    0x10404: 0x6F, 0x10405: 0x75, 0x10406: 0x69, 0x10407: 0x65,
    0x10408: 0x61, 0x10409: 0x61, 0x1040A: 0x6F, 0x1040B: 0x75,
    0x1040C: 0x61, 0x1040D: 0x6F, 0x1040E: 0x77, 0x1040F: 0x79,
    0x10410: 0x68, 0x10411: 0x70, 0x10412: 0x62, 0x10413: 0x74,
    0x10414: 0x64, 0x10415: 0x63, 0x10416: 0x6A, 0x10417: 0x6B,
    0x10418: 0x67, 0x10419: 0x66, 0x1041A: 0x76, 0x1041B: 0x64,
    0x1041C: 0x74, 0x1041D: 0x73, 0x1041E: 0x7A, 0x1041F: 0x73,
    0x10420: 0x7A, 0x10421: 0x72, 0x10422: 0x6C, 0x10423: 0x6D,
    0x10424: 0x6E, 0x10425: 0x6E, 0x10426: 0x6F, 0x10427: 0x75,
    0x10428: 0x69, 0x10429: 0x65, 0x1042A: 0x61, 0x1042B: 0x61,
    0x1042C: 0x6F, 0x1042D: 0x75, 0x1042E: 0x69, 0x1042F: 0x65,
    0x10430: 0x61, 0x10431: 0x61, 0x10432: 0x6F, 0x10433: 0x75,
    0x10434: 0x61, 0x10435: 0x6F, 0x10436: 0x77, 0x10437: 0x79,
    0x10438: 0x68, 0x10439: 0x70, 0x1043A: 0x62, 0x1043B: 0x74,
    0x1043C: 0x64, 0x1043D: 0x63, 0x1043E: 0x6A, 0x1043F: 0x6B,
    0x10440: 0x67, 0x10441: 0x66, 0x10442: 0x76, 0x10443: 0x64,
    0x10444: 0x74, 0x10445: 0x73, 0x10446: 0x7A, 0x10447: 0x73,
    0x10448: 0x7A, 0x10449: 0x72, 0x1044A: 0x6C, 0x1044B: 0x6D,
    0x1044C: 0x6E, 0x1044D: 0x6E, 0x1044E: 0x6F, 0x1044F: 0x75,
    0x104B0: 0x61, 0x104B1: 0x61, 0x104B2: 0x61, 0x104B3: 0x61,
    0x104B4: 0x62, 0x104B5: 0x63, 0x104B6: 0x63, 0x104B7: 0x65,
    0x104B8: 0x65, 0x104B9: 0x68, 0x104BA: 0x68, 0x104BB: 0x69,
    0x104BC: 0x6B, 0x104BD: 0x6B, 0x104BE: 0x6B, 0x104BF: 0x6C,
    0x104C0: 0x6D, 0x104C1: 0x6E, 0x104C2: 0x6F, 0x104C3: 0x6F,
    0x104C4: 0x70, 0x104C5: 0x70, 0x104C6: 0x73, 0x104C7: 0x73,
    0x104C8: 0x74, 0x104C9: 0x74, 0x104CA: 0x74, 0x104CB: 0x74,
    0x104CC: 0x74, 0x104CD: 0x64, 0x104CE: 0x75, 0x104CF: 0x77,
    0x104D0: 0x6B, 0x104D1: 0x67, 0x104D2: 0x7A, 0x104D3: 0x7A,
    0x104D8: 0x61, 0x104D9: 0x61, 0x104DA: 0x61, 0x104DB: 0x61,
    0x104DC: 0x62, 0x104DD: 0x63, 0x104DE: 0x63, 0x104DF: 0x65,
    0x104E0: 0x65, 0x104E1: 0x68, 0x104E2: 0x68, 0x104E3: 0x69,
    0x104E4: 0x6B, 0x104E5: 0x6B, 0x104E6: 0x6B, 0x104E7: 0x6C,
    0x104E8: 0x6D, 0x104E9: 0x6E, 0x104EA: 0x6F, 0x104EB: 0x6F,
    0x104EC: 0x70, 0x104ED: 0x70, 0x104EE: 0x73, 0x104EF: 0x73,
    0x104F0: 0x74, 0x104F1: 0x74, 0x104F2: 0x74, 0x104F3: 0x74,
    0x104F4: 0x74, 0x104F5: 0x64, 0x104F6: 0x75, 0x104F7: 0x77,
    0x104F8: 0x6B, 0x104F9: 0x67, 0x104FA: 0x7A, 0x104FB: 0x7A,
    0x10A0: 0x61, 0x10A1: 0x62, 0x10A2: 0x67, 0x10A3: 0x64,
    0x10A4: 0x65, 0x10A5: 0x76, 0x10A6: 0x7A, 0x10A7: 0x74,
    0x10A8: 0x69, 0x10A9: 0x6B, 0x10AA: 0x6C, 0x10AB: 0x6D,
    0x10AC: 0x6E, 0x10AD: 0x6F, 0x10AE: 0x70, 0x10AF: 0x7A,
    0x10B0: 0x72, 0x10B1: 0x73, 0x10B2: 0x74, 0x10B3: 0x75,
    0x10B4: 0x70, 0x10B5: 0x6B, 0x10B6: 0x67, 0x10B7: 0x71,
    0x10B8: 0x73, 0x10B9: 0x63, 0x10BA: 0x63, 0x10BB: 0x6A,
    0x10BC: 0x63, 0x10BD: 0x63, 0x10BE: 0x78, 0x10BF: 0x6A,
    0x10C0: 0x68, 0x10C1: 0x68, 0x10C2: 0x69, 0x10C3: 0x77,
    0x10C4: 0x68, 0x10C5: 0x6F, 0x10D0: 0x61, 0x10D1: 0x62,
    0x10D2: 0x67, 0x10D3: 0x64, 0x10D4: 0x65, 0x10D5: 0x76,
    0x10D6: 0x7A, 0x10D7: 0x74, 0x10D8: 0x69, 0x10D9: 0x6B,
    0x10DA: 0x6C, 0x10DB: 0x6D, 0x10DC: 0x6E, 0x10DD: 0x6F,
    0x10DE: 0x70, 0x10DF: 0x7A, 0x10E0: 0x72, 0x10E1: 0x73,
    0x10E2: 0x74, 0x10E3: 0x75, 0x10E4: 0x70, 0x10E5: 0x6B,
    0x10E6: 0x67, 0x10E7: 0x71, 0x10E8: 0x73, 0x10E9: 0x63,
    0x10EA: 0x63, 0x10EB: 0x6A, 0x10EC: 0x63, 0x10ED: 0x63,
    0x10EE: 0x78, 0x10EF: 0x6A, 0x10F0: 0x68, 0x10F1: 0x68,
    0x10F2: 0x69, 0x10F3: 0x77, 0x10F4: 0x68, 0x10F5: 0x6F,
    0x1C90: 0x61, 0x1C91: 0x62, 0x1C92: 0x67, 0x1C93: 0x64,
    0x1C94: 0x65, 0x1C95: 0x76, 0x1C96: 0x7A, 0x1C97: 0x74,
    0x1C98: 0x69, 0x1C99: 0x6B, 0x1C9A: 0x6C, 0x1C9B: 0x6D,
    0x1C9C: 0x6E, 0x1C9D: 0x6F, 0x1C9E: 0x70, 0x1C9F: 0x7A,
    0x1CA0: 0x72, 0x1CA1: 0x73, 0x1CA2: 0x74, 0x1CA3: 0x75,
    0x1CA4: 0x70, 0x1CA5: 0x6B, 0x1CA6: 0x67, 0x1CA7: 0x71,
    0x1CA8: 0x73, 0x1CA9: 0x63, 0x1CAA: 0x63, 0x1CAB: 0x6A,
    0x1CAC: 0x63, 0x1CAD: 0x63, 0x1CAE: 0x78, 0x1CAF: 0x6A,
    0x1CB0: 0x68, 0x1CB1: 0x68, 0x1CB2: 0x69, 0x1CB3: 0x77,
    0x1CB4: 0x68, 0x1CB5: 0x6F, 0x2D00: 0x61, 0x2D01: 0x62,
    0x2D02: 0x67, 0x2D03: 0x64, 0x2D04: 0x65, 0x2D05: 0x76,
    0x2D06: 0x7A, 0x2D07: 0x74, 0x2D08: 0x69, 0x2D09: 0x6B,
    0x2D0A: 0x6C, 0x2D0B: 0x6D, 0x2D0C: 0x6E, 0x2D0D: 0x6F,
    0x2D0E: 0x70, 0x2D0F: 0x7A, 0x2D10: 0x72, 0x2D11: 0x73,
    0x2D12: 0x74, 0x2D13: 0x75, 0x2D14: 0x70, 0x2D15: 0x6B,
    0x2D16: 0x67, 0x2D17: 0x71, 0x2D18: 0x73, 0x2D19: 0x63,
    0x2D1A: 0x63, 0x2D1B: 0x6A, 0x2D1C: 0x63, 0x2D1D: 0x63,
    0x2D1E: 0x78, 0x2D1F: 0x6A, 0x2D20: 0x68, 0x2D21: 0x68,
    0x2D22: 0x69, 0x2D23: 0x77, 0x2D24: 0x68, 0x2D25: 0x6F,
    0x10F6: 0x66, 0x10F7: 0x79, 0x10F9: 0x67, 0x10FA: 0x61,
    0x10FD: 0x61, 0xE0: 0x61, 0xC0: 0x61, 0xE1: 0x61, 0xC1: 0x61,
    0xE2: 0x61, 0xC2: 0x61, 0xE3: 0x61, 0xC3: 0x61, 0xE4: 0x61,
    0xC4: 0x61, 0xE5: 0x61, 0xC5: 0x61, 0x101: 0x61, 0x100: 0x61,
    0x103: 0x61, 0x102: 0x61, 0x105: 0x61, 0x104: 0x61, 0x1CE: 0x61,
    0x1CD: 0x61, 0x201: 0x61, 0x200: 0x61, 0x203: 0x61, 0x202: 0x61,
    0x1EA1: 0x61, 0x1EA0: 0x61, 0x1EA3: 0x61, 0x1EA2: 0x61,
    0x1EA5: 0x61, 0x1EA4: 0x61, 0x1EA7: 0x61, 0x1EA6: 0x61,
    0x1EA9: 0x61, 0x1EA8: 0x61, 0x1EAB: 0x61, 0x1EAA: 0x61,
    0x1EAD: 0x61, 0x1EAC: 0x61, 0x1EAF: 0x61, 0x1EAE: 0x61,
    0x1EB1: 0x61, 0x1EB0: 0x61, 0x1EB3: 0x61, 0x1EB2: 0x61,
    0x1EB5: 0x61, 0x1EB4: 0x61, 0x1EB7: 0x61, 0x1EB6: 0x61, 0xE8: 0x65,
    0xC8: 0x65, 0xE9: 0x65, 0xC9: 0x65, 0xEA: 0x65, 0xCA: 0x65,
    0xEB: 0x65, 0xCB: 0x65, 0x113: 0x65, 0x112: 0x65, 0x115: 0x65,
    0x114: 0x65, 0x117: 0x65, 0x116: 0x65, 0x119: 0x65, 0x118: 0x65,
    0x11B: 0x65, 0x11A: 0x65, 0x205: 0x65, 0x204: 0x65, 0x207: 0x65,
    0x206: 0x65, 0x1EB9: 0x65, 0x1EB8: 0x65, 0x1EBB: 0x65,
    0x1EBA: 0x65, 0x1EBD: 0x65, 0x1EBC: 0x65, 0x1EBF: 0x65,
    0x1EBE: 0x65, 0x1EC1: 0x65, 0x1EC0: 0x65, 0x1EC3: 0x65,
    0x1EC2: 0x65, 0x1EC5: 0x65, 0x1EC4: 0x65, 0x1EC7: 0x65,
    0x1EC6: 0x65, 0xEC: 0x69, 0xCC: 0x69, 0xED: 0x69, 0xCD: 0x69,
    0xEE: 0x69, 0xCE: 0x69, 0xEF: 0x69, 0xCF: 0x69, 0x129: 0x69,
    0x128: 0x69, 0x12B: 0x69, 0x12A: 0x69, 0x12D: 0x69, 0x12C: 0x69,
    0x12F: 0x69, 0x12E: 0x69, 0x131: 0x69, 0x49: 0x49, 0x1D0: 0x69,
    0x1CF: 0x69, 0x209: 0x69, 0x208: 0x69, 0x20B: 0x69, 0x20A: 0x69,
    0x1ECB: 0x69, 0x1ECA: 0x69, 0x1EC9: 0x69, 0x1EC8: 0x69, 0xF2: 0x6F,
    0xD2: 0x6F, 0xF3: 0x6F, 0xD3: 0x6F, 0xF4: 0x6F, 0xD4: 0x6F,
    0xF5: 0x6F, 0xD5: 0x6F, 0xF6: 0x6F, 0xD6: 0x6F, 0xF8: 0x6F,
    0xD8: 0x6F, 0x14D: 0x6F, 0x14C: 0x6F, 0x14F: 0x6F, 0x14E: 0x6F,
    0x151: 0x6F, 0x150: 0x6F, 0x1D2: 0x6F, 0x1D1: 0x6F, 0x20D: 0x6F,
    0x20C: 0x6F, 0x20F: 0x6F, 0x20E: 0x6F, 0x1ECD: 0x6F, 0x1ECC: 0x6F,
    0x1ECF: 0x6F, 0x1ECE: 0x6F, 0x1ED1: 0x6F, 0x1ED0: 0x6F,
    0x1ED3: 0x6F, 0x1ED2: 0x6F, 0x1ED5: 0x6F, 0x1ED4: 0x6F,
    0x1ED7: 0x6F, 0x1ED6: 0x6F, 0x1ED9: 0x6F, 0x1ED8: 0x6F,
    0x1EDB: 0x6F, 0x1EDA: 0x6F, 0x1EDD: 0x6F, 0x1EDC: 0x6F,
    0x1EDF: 0x6F, 0x1EDE: 0x6F, 0x1EE1: 0x6F, 0x1EE0: 0x6F,
    0x1EE3: 0x6F, 0x1EE2: 0x6F, 0x1A1: 0x6F, 0x1A0: 0x6F, 0xF9: 0x75,
    0xD9: 0x75, 0xFA: 0x75, 0xDA: 0x75, 0xFB: 0x75, 0xDB: 0x75,
    0xFC: 0x75, 0xDC: 0x75, 0x169: 0x75, 0x168: 0x75, 0x16B: 0x75,
    0x16A: 0x75, 0x16D: 0x75, 0x16C: 0x75, 0x16F: 0x75, 0x16E: 0x75,
    0x171: 0x75, 0x170: 0x75, 0x173: 0x75, 0x172: 0x75, 0x1D4: 0x75,
    0x1D3: 0x75, 0x215: 0x75, 0x214: 0x75, 0x217: 0x75, 0x216: 0x75,
    0x1EE5: 0x75, 0x1EE4: 0x75, 0x1EE7: 0x75, 0x1EE6: 0x75,
    0x1EE9: 0x75, 0x1EE8: 0x75, 0x1EEB: 0x75, 0x1EEA: 0x75,
    0x1EED: 0x75, 0x1EEC: 0x75, 0x1EEF: 0x75, 0x1EEE: 0x75,
    0x1EF1: 0x75, 0x1EF0: 0x75, 0x1B0: 0x75, 0x1AF: 0x75, 0xFD: 0x79,
    0xDD: 0x79, 0xFF: 0x79, 0x178: 0x79, 0x177: 0x79, 0x176: 0x79,
    0x1EF3: 0x79, 0x1EF2: 0x79, 0x1EF5: 0x79, 0x1EF4: 0x79,
    0x1EF7: 0x79, 0x1EF6: 0x79, 0x1EF9: 0x79, 0x1EF8: 0x79, 0xF1: 0x6E,
    0xD1: 0x6E, 0x144: 0x6E, 0x143: 0x6E, 0x146: 0x6E, 0x145: 0x6E,
    0x148: 0x6E, 0x147: 0x6E, 0xE7: 0x63, 0xC7: 0x63, 0x107: 0x63,
    0x106: 0x63, 0x109: 0x63, 0x108: 0x63, 0x10B: 0x63, 0x10A: 0x63,
    0x10D: 0x63, 0x10C: 0x63, 0xF0: 0x64, 0xD0: 0x64, 0x10F: 0x64,
    0x10E: 0x64, 0x111: 0x64, 0x110: 0x64, 0x11D: 0x67, 0x11C: 0x67,
    0x11F: 0x67, 0x11E: 0x67, 0x121: 0x67, 0x120: 0x67, 0x123: 0x67,
    0x122: 0x67, 0x125: 0x68, 0x124: 0x68, 0x127: 0x68, 0x126: 0x68,
    0x135: 0x6A, 0x134: 0x6A, 0x137: 0x6B, 0x136: 0x6B, 0x13A: 0x6C,
    0x139: 0x6C, 0x13C: 0x6C, 0x13B: 0x6C, 0x13E: 0x6C, 0x13D: 0x6C,
    0x140: 0x6C, 0x13F: 0x6C, 0x142: 0x6C, 0x141: 0x6C, 0x155: 0x72,
    0x154: 0x72, 0x157: 0x72, 0x156: 0x72, 0x159: 0x72, 0x158: 0x72,
    0x15B: 0x73, 0x15A: 0x73, 0x15D: 0x73, 0x15C: 0x73, 0x15F: 0x73,
    0x15E: 0x73, 0x161: 0x73, 0x160: 0x73, 0x219: 0x73, 0x218: 0x73,
    0x163: 0x74, 0x162: 0x74, 0x165: 0x74, 0x164: 0x74, 0x167: 0x74,
    0x166: 0x74, 0x21B: 0x74, 0x21A: 0x74, 0x17A: 0x7A, 0x179: 0x7A,
    0x17C: 0x7A, 0x17B: 0x7A, 0x17E: 0x7A, 0x17D: 0x7A,
  };

  // Siklus56: innocent word + counter + tail of ANY
  // length (`spinal1zzzz`, `secretary123zzzz`) stands;
  // the 3-letter cap over-scrubbed it. A tail carrying
  // a credential head (`spinal1tokenzz`) still judges.
  static bool _innocentCounterTail(String core) {
    final m = RegExp(
      r'^(spinal|shipping|author|secretary|secretaries|'
      r'secretariat|tokenizer|spindle|opinion|happiness|'
      r'pinpoint|spinster|spinnaker|pincer|spinning|'
      r'spinner|spinach|spindly|opinionated|'
      r'opinionatedly|spindrift|spineless|spinet|'
      r'pinpointed|authority|authentic|secretive|'
      r'passwordless|keystone|keynote|keyword)[0-9]+([a-z]+)$',
    ).firstMatch(core);
    if (m == null) return false;
    final tail = m.group(2)!;
    return !const [
      'token', 'password', 'passwd', 'secret', 'auth',
      'session', 'cookie', 'credential', 'passkey',
      'keychain', 'pin', 'otp', 'jwt', 'pwd',
      'passcode', 'passphrase', 'totp', 'sessionid',
      'authorization', 'bearer',
    ].any(tail.contains);
  }

  static bool _isCredentialName(String name) {
    // A percent-encoded name (`access%5Ftoken`) is the same
    // name once the receiving side decodes it; judge the
    // decoded form. Only name-shaped bytes decode, anything
    // else becomes a segment boundary.
    // Decode repeatedly (bounded): a double-encoded name
    // (`%2574oken`, decoded once `%74oken`, twice
    // `token`) is the same name to a receiver that
    // decodes twice, the shape the plugin URL guard
    // already treats as credential. One pass left the
    // segment `74oken`, which judges innocent.
    // Siklus54/55: fold fullwidth/format/confusable/
    // escape spellings before judging - they are the
    // same name to a receiver that normalises;
    // innocent folded names stand by the same
    // segment judging below.
    var decoded = _foldCredentialSpelling(name);
    for (var pass = 0; pass < 3; pass++) {
      final next = decoded.replaceAllMapped(
        RegExp(r'%([0-9A-Fa-f]{2})'),
        (m) {
          final c = int.parse(m.group(1) ?? '0', radix: 16);
          final nameByte = c == 0x25 || // % (another layer)
              c == 0x5f || // _
              c == 0x2d || // -
              c == 0x2e || // .
              (c >= 0x30 && c <= 0x39) ||
              (c >= 0x41 && c <= 0x5a) ||
              (c >= 0x61 && c <= 0x7a);
          return nameByte ? String.fromCharCode(c) : ' ';
        },
      );
      if (next == decoded) break;
      decoded = next;
    }
    final spaced = decoded
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (m) => '${m.group(1)} ${m.group(2)}',
        )
        .replaceAllMapped(
          RegExp(r'([A-Z]+)([A-Z][a-z])'),
          (m) => '${m.group(1)} ${m.group(2)}',
        );
    final segments = spaced
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((e) => e.isNotEmpty)
        .toList();
    // Siklus58 (keputusan tertulis): frasa
    // deskriptor passwordless auth/authentication
    // innocent berdiri; auth di belakang
    // passwordless bukan materi.
    if (segments.length == 2 &&
        segments[0] == 'passwordless' &&
        const {'auth', 'authentication'}.contains(segments[1])) {
      return false;
    }
    // Siklus73 jarum72: deskriptor rotasi
    // (xApiKeyRotation: weekly) prosa innocent,
    // bukan materi - segmen api+key di dalamnya
    // jangan ter-scrub substring. Sempit persis
    // bentuk ini, selaras passwordless di atas.
    if (segments.join(' ') == 'x api key rotation') {
      return false;
    }
    for (var i = 0; i < segments.length; i++) {
      // `token2` / `auth0`: a trailing counter does not make
      // the name innocent.
      final core = segments[i].replaceAll(RegExp(r'[0-9]+$'), '');
      // Plural `tokens`/`secrets`/`passwords` (and fused
      // `mytokens`, `sessionids`): the substring scrubber
      // before the segment rewrite caught credential word +
      // `s`; exact judging let the plural leak (review
      // silang 32). Judge the singular form too - innocent
      // plurals (`authors`, `designs`) stay innocent.
      // Siklus51: exact innocent words are judged whole
      // before the plural strip - `happiness` stripped
      // to `happines` wraps a `pin` and was scrubbed
      // despite the exact name below.
      if (const {
        'authenticity', 'authority', 'secretarial',
        'tokenistic', 'tokenism', 'footprint',
        'footprints', 'shotput', 'shotputs', 'footpad',
        'footpads', 'potpourri', 'intersession',
        'intersessions', 'hairpin', 'hairpins',
        'kingpin', 'kingpins', 'linchpin', 'linchpins',
        'clothespin', 'clothespins', 'pushpin',
        'pushpins', 'underpin', 'underpins', 'shipping',
        'authenticities', 'authorities',
        'secretarially', 'tokenistically',
        'terrapin', 'terrapins', 'sculpin', 'sculpins',
        'happiness', 'spindle', 'opinion',
        // Siklus52: next wrap-pin innocent family -
        // they stand by name while digit/camel wrap
        // forms judge below, symmetric encrypted.
        'spinal', 'spinals', 'opinionated', 'opinions',
        'shippings', 'spindles', 'spinning', 'spinner',
        'spinners', 'spinach', 'spindly', 'pinpoint',
        'pinpoints',
        // Siklus53: next wrap-pin innocent family -
        // they stand by name while digit/camel wrap
        // forms judge below, symmetric encrypted.
        // (pincushion already stands unlisted.)
        'spinster', 'spinsters', 'spinnaker',
        'spinnakers', 'pincer', 'pincers',
        'opinionatedly',
        // Siklus54: next wrap-pin innocent family,
        // symmetric encrypted.
        'spindrift', 'spindrifts', 'spineless',
        'spinet', 'spinets', 'pinpointed',
        // Siklus57: secretive/passwordless deskriptor
        // innocent, bukan materi kredensial.
        'secretive', 'secretives', 'passwordless',
        'passwordlesses',
      }.contains(core) ||
          // Siklus54: innocent word + counter + short
          // tail (`spinal1zz`, `author123zz`,
          // `secretary123zz`) was over-scrubbed by the
          // wrap/needle rules; the digit-only form
          // already stood via the core strip. Tail
          // capped at 3 letters so a credential word
          // wearing the innocent name still judges.
          _innocentCounterTail(core)) {
        continue;
      }
      // Siklus57 (keputusan tertulis): keys+digit
      // segmen pertama varian kredensial seperti
      // tokens; bare keys + pasangan innocent
      // publicKeys123 berdiri.
      if (i == 0 &&
          RegExp(r'^keys[0-9]+[a-z0-9]*$')
              .hasMatch(segments[i])) {
        return true;
      }
      final judged = core.endsWith('s') && core.length > 1
          ? [core, core.substring(0, core.length - 1)]
          : [core];
      for (final core in judged) {
      // Siklus50 (review silang 49 jarum 1): innocent
      // whole words containing a credential head/tail
      // stand by exact name on both layers - derivatives
      // (`authenticity`, `secretarial`, `tokenistic`,
      // `tokenism`), otp-words (`footprint`, `shotput`,
      // `footpad`, `potpourri`), `intersession`, and
      // pin-words (`hairpin`, `kingpin`, `shipping`).
      if (const {
        'authenticity', 'authority', 'secretarial',
        'tokenistic', 'tokenism', 'footprint',
        'footprints', 'shotput', 'shotputs', 'footpad',
        'footpads', 'potpourri', 'intersession',
        'intersessions', 'hairpin', 'hairpins',
        'kingpin', 'kingpins', 'linchpin', 'linchpins',
        'clothespin', 'clothespins', 'pushpin',
        'pushpins', 'underpin', 'underpins', 'shipping',
        // Siklus51 (review silang 50 jarum 1): next
        // exact derivatives + wrap-pin innocent family
        // (`happiness`/`spindle`/`opinion` contain a
        // wrapped `pin`, `terrapin`/`sculpin` end in
        // it) - they stand by name while the wrap form
        // judges below, symmetric encrypted.
        'authenticities', 'authorities',
        'secretarially', 'tokenistically',
        'terrapin', 'terrapins', 'sculpin', 'sculpins',
        'happiness', 'spindle', 'opinion',
        // Siklus52: next wrap-pin innocent family -
        // they stand by name while digit/camel wrap
        // forms judge below, symmetric encrypted.
        'spinal', 'spinals', 'opinionated', 'opinions',
        'shippings', 'spindles', 'spinning', 'spinner',
        'spinners', 'spinach', 'spindly', 'pinpoint',
        'pinpoints',
        // Siklus53: next wrap-pin innocent family -
        // they stand by name while digit/camel wrap
        // forms judge below, symmetric encrypted.
        // (pincushion already stands unlisted.)
        'spinster', 'spinsters', 'spinnaker',
        'spinnakers', 'pincer', 'pincers',
        'opinionatedly',
        // Siklus54: next wrap-pin innocent family,
        // symmetric encrypted.
        'spindrift', 'spindrifts', 'spineless',
        'spinet', 'spinets', 'pinpointed',
        // Siklus57: secretive/passwordless deskriptor
        // innocent, bukan materi kredensial.
        'secretive', 'secretives', 'passwordless',
        'passwordlesses',
      }.contains(core)) {
        continue;
      }
      if (_credentialSegments.contains(core) ||
          _sessionCookieNames.contains(core)) {
        return true;
      }
      for (final tail in _credentialTails) {
        if (core.length > tail.length && core.endsWith(tail)) {
          return true;
        }
      }
      for (final head in _credentialSegments) {
        if (core.length > head.length && core.startsWith(head)) {
          final rest = core.substring(head.length);
          if (_credentialRemainders.contains(rest)) return true;
          // Siklus52 (review silang 51 jarum 1): head +
          // digits + tail (`pin123zz`, `token123zz`,
          // `apikey123zz`) leaked both layers - the
          // counter strip only eats trailing digits.
          // No innocent word is credential-head+digits;
          // innocent remainders start with letters
          // (`author`, `secretary`, `tokenize`).
          if ((head.endsWith('key') ||
                  const {
                    'token', 'password', 'passwd', 'secret',
                    'auth', 'session', 'cookie', 'credential',
                    'credentials', 'pin', 'otp', 'jwt', 'pwd',
                    'keychain', 'authorization', 'bearer',
                    'passcode', 'passphrase', 'totp',
                    'sessionid',
                  }.contains(head)) &&
              RegExp(r'^[0-9]+[a-z0-9]*$').hasMatch(rest)) {
            return true;
          }
          // Siklus43/44/45 (review silang 42 jarum 1,
          // 43 jarum 1, 44 jarum 1): a 1-3 letter
          // remainder on a
          // fused-key head (`apikeyx`, `apikeyxy`) or a
          // core credential head (`tokenx`, `tokenxy`,
          // `authxy` - the encrypted backup judges the
          // substring ones already) is a credential
          // variant. That is the decided boundary:
          // innocent remainders are whole words
          // (`appkeyboard` -> `board`, `secretary`,
          // `tokenize` stand, short heads like `sig`
          // never judge `sign`), including the two
          // innocent two-letter words `author`
          // (auth+or) and `secretly` (secret+ly).
          // Siklus45: the boundary extends to a
          // 3-letter non-word remainder (`apikeyxyz`,
          // `tokenxyz`, `secretxyz` leaked where the
          // encrypted layer already judged the
          // substring ones); innocent whole words in
          // that shape stand by explicit exception -
          // `secretary` (secret+ary), `tokenize`
          // (token+ize), `pine`/`pined` (pin+e/ed,
          // over-scrubbed before) - the same explicit
          // mechanism as `author`/`secretly`, not
          // remainder length. Plural credential names
          // (`tokens`, `sessions`, `pins`) judge via
          // the singular form above; camel/segment
          // spellings (`apiKeyXy`, `token_xy`,
          // `my_token_xy`) judge via segmentation.
          if ((head.endsWith('key') ||
                  const {
                    'token',
                    'password',
                    'passwd',
                    'secret',
                    'auth',
                    'session',
                    'cookie',
                    'credential',
                    'credentials',
                    // Exact-only short heads, same
                    // 1-2 letter boundary (siklus44).
                    'pin',
                    'otp',
                    'jwt',
                    'pwd',
                    'passcode',
                    'passphrase',
                    'totp',
                  }.contains(head)) &&
              RegExp(r'^[a-z]{1,3}$').hasMatch(rest) &&
              !(head == 'auth' &&
                  (rest == 'or' || rest == 'ors')) &&
              !(head == 'secret' &&
                  (rest == 'ly' || rest == 'ary')) &&
              !(head == 'token' && rest == 'ize') &&
              !(head == 'pin' &&
                  (rest == 'e' || rest == 'ed' || rest == 'es')) &&
              // Siklus46 (review silang 45 jarum 1):
              // innocent derivatives of the exact
              // exceptions stand by the same exact
              // whole-word mechanism, never by prefix -
              // `tokenized`/`tokenizer(s)`/
              // `tokenization`, `secretaries`,
              // `sessional`. A prefix exception would
              // shelter credential variants wearing the
              // innocent word, so each derivative is
              // named exactly, both layers.
              !(head == 'token' &&
                  (rest == 'ized' ||
                      rest == 'izer' ||
                      rest == 'izers' ||
                      rest == 'ization' ||
                      rest == 'isation')) &&
              !(head == 'secret' && rest == 'aries') &&
              !(head == 'session' && rest == 'al')) {
            return true;
          }
          // Siklus46: plural + short tail (`sessionsxyz`,
          // `tokensxyz`, `apikeysxyz`) leaked - the plural
          // `s` pushed the remainder past the 3-letter
          // boundary above. Head + `s` + 1-3 letters is
          // the same variant shape; innocent plurals
          // (`authors` = auth+ors) do not match it.
          // Siklus47 (review silang 46 jarum 1): the
          // 4-letter tail leaked the same way
          // (`sessionsxyzz`, `tokensxyzz`,
          // `apikeysxyzz`) - long heads judge s+1-4.
          // Siklus48 (review silang 47 jarum 1): the
          // 5-letter tail leaked too (`sessionsxyzzz`),
          // so the boundary is s+1-5. Only `pin` keeps
          // s+1-3: `pinscher` (pin+s+cher) is an
          // innocent word, so `pinsxyzz` stays the
          // stated price - that reason never covered
          // the other short heads, so `otpsxyzz` /
          // `jwtsxyzz` / `pwdsxyzz` judge now.
          // Siklus49 (review silang 48 jarum 1): the
          // 6-letter tail leaked the same way
          // (`sessionsxyzzzz`, `otpsxyzzz`) - chasing
          // the bound one letter per cycle is the bug,
          // so plural+tail judges at ANY tail length:
          // no innocent word is credential-head+s+tail.
          // `pin` joins by the exact mechanism instead
          // of the length cap: `pinscher(s)` and
          // `pinstripe(s)` stand by name, `pinsxyzz`
          // judges now.
          if ((head.endsWith('key') ||
                  const {
                    'token', 'password', 'passwd', 'secret',
                    'auth', 'session', 'cookie', 'credential',
                    'credentials', 'pin', 'otp', 'jwt', 'pwd',
                    'authorization', 'bearer', 'passcode',
                    'passphrase', 'totp', 'sessionid',
                  }.contains(head)) &&
              RegExp(r'^s(?:[a-z]+|[0-9]+[a-z0-9]*)$').hasMatch(rest) &&
              !(head == 'pin' &&
                  (rest == 'scher' ||
                      rest == 'schers' ||
                      rest == 'stripe' ||
                      rest == 'stripes'))) {
            return true;
          }
        }
        // Short letters around a fused-key head
        // (`xapikeyx`, siklus44 `xyapikeyxy`,
        // siklus45 `xyzapikeyxyz`) are the same
        // variant shape. Siklus46 (review silang 45
        // jarum 1): prefix-only too (`xyzapikey`,
        // `xapikey`, `xyzlicensekey` leaked here while
        // the encrypted layer already judged the tail
        // form) - suffix may be zero. Siklus47
        // (review silang 46 jarum 1): a 4-letter prefix
        // leaked here (`wxyzapikey`,
        // `wxyzlicensekey`; encrypted already judged
        // the tail form) - the wrap boundary is 4
        // letters each side, suffix may still be zero.
        // No innocent word wraps a fused credential
        // name that way (`appkeyboard` has no prefix).
        // Siklus48 (review silang 47 jarum 1): a
        // 5-letter prefix leaked (`vwxyzapikey`) - the
        // suffix-zero form is a credential TAIL, which
        // the encrypted layer already judges at any
        // prefix length (endsWith needle), so the tail
        // form judges at any prefix here too; only the
        // wrapped form (suffix >= 1) keeps 4 each side.
        // Siklus49 (review silang 48 jarum 1): the
        // wrapped form leaked at prefix 5
        // (`vwxyzapikeyz`) - no innocent word wraps a
        // fused credential name at ANY length
        // (`appkeyboard` has no prefix), so the wrap
        // judges unbounded, both layers.
        if (head.endsWith('key')) {
          final at = core.indexOf(head);
          if (at >= 1 &&
              RegExp(r'^[a-z0-9]+$').hasMatch(core)) {
            return true;
          }
        }
        // Siklus48 (review silang 47 jarum 1):
        // prefix+plural+tail (`xyztokenszz`) leaked -
        // the plural form judged via the singular tail,
        // the tailed form matched nothing here while
        // the encrypted substring needle judged it.
        // Short letters around head+s+short tail is
        // the same variant shape.
        // Siklus49 (review silang 48 jarum 1): prefix 5
        // leaked (`vwxyztokenszz`), the singular form
        // leaked too (`vwxyztokenzz`), and the short
        // heads leaked (`xyzotpzz`, `xyotpszz`). Long
        // heads judge prefix+head(+s)+tail unbounded -
        // no innocent word wraps them that way, the
        // `inauthentic` family stands by exact name.
        // Short heads keep a 4/4 bound: innocent words
        // really do contain `otp` (`footpath`,
        // `hotplate`, `hotpot`, exact-named below), so
        // unbounded short-head wrapping would eat
        // ordinary vocabulary.
        if (!const {
              'inauthentic',
              'inauthentically',
              'inauthenticity',
              'footpath',
              'footpaths',
              'hotplate',
              'hotplates',
              'hotpot',
              'hotpots',
            }.contains(core) &&
            ((head.endsWith('key') ||
                    const {
                      'token', 'password', 'passwd', 'secret',
                      'auth', 'session', 'cookie', 'credential',
                      'credentials', 'authorization', 'bearer',
                      'passcode', 'passphrase', 'sessionid',
                    }.contains(head)) &&
                RegExp('^[a-z0-9]+${head}s?[a-z0-9]+\$')
                    .hasMatch(core) ||
                // Siklus50: the 4/4 bound leaked at
                // prefix 5 (`vwxyzotpzz`) - same root as
                // siklus49, short heads judge unbounded
                // too; innocent otp-words stand by exact
                // name above, not by the bound.
                // Siklus51 (review silang 50 jarum 1):
                // wrap prefix+pin+tail (`vwxyzpinzz`)
                // was the stated price - the innocent
                // family stands by exact name above
                // (`shipping`/`happiness`/`spindle`/
                // `opinion`), so `pin` wraps like the
                // other short heads now. Siklus52:
                // digits in the wrap (`user123pinzz`,
                // `user123tokenzz`) leaked - the wrap
                // is alphanumeric both sides, innocent
                // family exact above (`spinal` etc.).
                const {'otp', 'jwt', 'pwd', 'pin'}
                        .contains(head) &&
                    RegExp('^[a-z0-9]+${head}s?[a-z0-9]+\$')
                        .hasMatch(core))) {
          return true;
        }
      }
      }
      // Plural pair (`api_keys:`, `private_keys:`,
      // review silang 35): the pair check knew only
      // singular `key`, so the plural leaked where
      // fused `apikeys` was already judged.
      // `access_key:`/`access_keys:` (review silang
      // 36) is the same pair - `access` alone is not
      // a credential segment, the key pair is. Audit
      // sendiri siklus 37: `master_keys:`/
      // `client_keys:`/`signing_keys:`/
      // `encryption_keys:` leaked the same way;
      // `public_key:` is not credential material and
      // stands. Review silang 37: `refresh_keys:`
      // still leaked - the family was incomplete.
      // Audit siklus 38, same pair shape, credential
      // material heads only: refresh/license/ssh/
      // gpg/pgp/service/consumer/webhook/shared/
      // root/admin/device/backup/recovery/vault/app/
      // server. Innocent heads stand (`public_key:`,
      // `sort_key:`, `primary_key:`, `cache_key:`).
      const keyPairHeads = {
        'api', 'private', 'access', 'master', 'client',
        'signing', 'encryption', 'refresh', 'license',
        'ssh', 'gpg', 'pgp', 'service', 'consumer',
        'webhook', 'shared', 'root', 'admin', 'device',
        'backup', 'recovery', 'vault', 'app', 'server',
        // Review silang 38: `hmac_key:`/`tls_key:` leaked
        // where every other credential head was judged.
        'hmac', 'tls',
        // Siklus56: `pass-key:`/`pass_key:` pasangan
        // passkey yang sama.
        'pass',
      };
      // Siklus53 (review silang 52 jarum 1): the pair
      // segment with a digit tail (apiKey123zz,
      // api_key123zz, accessKey123zz) leaked here
      // while the encrypted needle already judged the
      // fused form - camel/underscore segmentation
      // hid the fused head. Innocent pair heads
      // (publicKey123, sortKey123) stand.
      // Siklus58 (keputusan tertulis): pass+code/
      // pass+phrase pasangan segmen kredensial
      // seperti passcode/passphrase, termasuk
      // berdigit/plural (pass_code123zz, pass
      // code123zz); innocent pass grade berdiri.
      if (i + 1 < segments.length &&
          segments[i] == 'pass' &&
          RegExp(r'^(code|phrase|key)s?(?:[0-9]+[a-z0-9]*)?$')
              .hasMatch(segments[i + 1])) {
        return true;
      }
      if (i + 1 < segments.length &&
          keyPairHeads.contains(segments[i]) &&
          (segments[i + 1] == 'key' ||
              segments[i + 1] == 'keys' ||
              RegExp(r'^keys?[0-9]+[a-z0-9]*$')
                  .hasMatch(segments[i + 1]))) {
        return true;
      }
    }
    return false;
  }

  // `Authorization: Bearer <token>` / `Basic <base64>`
  // carried inside a string value (a saved header, a log
  // line in a note) is credential material too.
  static final RegExp _authHeader = RegExp(
    r'\b(Bearer|Basic)\s+[A-Za-z0-9._~+/=-]{8,}',
    caseSensitive: false,
  );

  // Short Bearer/Basic values outside a whole header line
  // (`Bearer abc123`, `Basic dTpw` in a saved note/log
  // fragment): the {8,} floor above let them leak (sisa
  // papan siklus 32). Narrow on purpose - a 4-7 char value
  // counts only when token-shaped (digit or symbol, or
  // mixed-case base64 for Basic), so prose (`Bearer token`,
  // `Basic training` is already eaten by {8,} above,
  // `Bearer of`) stands. No short construction exists in
  // lib/ (every Bearer use carries a long token, audit
  // siklus 33); the payload class is saved strings.
  // 2-3 char values count only when token-shaped
  // (digit/symbol/mixed-case, judged below): `Bearer
  // a1` leaked where `Bearer of` / `Basic law` are
  // prose (sisa papan siklus 34, auth <4).
  static final RegExp _authHeaderShort = RegExp(
    r'\b(Bearer|Basic)\s+([A-Za-z0-9._~+/=-]{2,7})(?![A-Za-z0-9._~+/=-])',
    caseSensitive: false,
  );

  // Prose followers of Bearer/Basic that are not values:
  // `Bearer token of Basic skills`, `Basic scan passed`
  // (a real l10n string), `Basic library`, `Basic needs`.
  // Anything else letters-only after an auth scheme is
  // judged a value, fail-closed (review silang 33: a
  // 4-7 letter credential with no digit/symbol/mixed
  // case leaked for Bearer, and for Basic too when it
  // was single-case).
  static const Set<String> _authProseWords = {
    'token', 'tokens', 'skills', 'skill', 'auth', 'access',
    'scheme', 'header', 'value', 'scan', 'passed', 'library',
    'needs', 'rules', 'rights', 'guide', 'steps', 'facts',
    'level', 'course', 'class', 'grade', 'model', 'plan',
    'mode', 'type', 'form', 'line', 'name', 'data', 'info',
    'care', 'home', 'life', 'work', 'math', 'price', 'pack',
    'english', 'dasar', 'untuk', 'dengan', 'adalah', 'tidak',
    'harus', 'masuk', 'keluar', 'daftar', 'sandi', 'kunci',
  };

  // Words that prove prose continues after a stoplist
  // word on the SAME line (`Bearer token of ...`,
  // `Bearer skills are ...`, `Basic scan passed` -
  // `passed` is itself a stoplist word). Any other
  // follower (`Bearer skills y`, review silang 35) or
  // a word on the NEXT line (`Bearer skills` then a
  // fresh line, same review: the old `\s+` follower
  // check crossed the newline) does not save it.
  static const Set<String> _authProseConnectors = {
    'of', 'the', 'a', 'an', 'is', 'are', 'was', 'were',
    'and', 'or', 'for', 'to', 'in', 'on', 'at', 'by',
    'with', 'from', 'that', 'this', 'it', 'as', 'be',
    'been', 'has', 'have', 'had', 'not', 'no', 'yes',
    'dan', 'yang', 'di', 'ke', 'dari', 'untuk', 'dengan',
    'adalah', 'ini', 'itu',
  };

  // 2-3 letter prose followers that are not values
  // (`Bearer of the realm`, `Basic law`); any other
  // 2-3 single-case letters after a scheme (`Bearer
  // XY`, `Bearer xy`, `Bearer xyz`, review silang 35)
  // are a short value, fail-closed.
  static const Set<String> _authShortProse = {
    'of', 'the', 'for', 'and', 'dan', 'ini', 'itu',
    'ada', 'law',
  };

  static bool _isShortAuthValue(
    String scheme,
    String value, {
    required bool proseContinuation,
    required bool standalone,
    required bool sentenceContext,
  }) {
    // Siklus58 (keputusan tertulis): kata prosa
    // pendek + digit (bearer of6/the7, basic law7)
    // adalah frasa innocent, bukan nilai; bearer
    // a1 tetap judge (a bukan kata prosa di sini).
    if (RegExp(
      r'^(of|the|for|and|dan|ini|itu|ada|law)[0-9]+$',
      caseSensitive: false,
    ).hasMatch(value)) {
      return false;
    }
    final hasDigit = value.contains(RegExp(r'[0-9]'));
    final hasSymbol = value.contains(RegExp(r'[._~+/=-]'));
    if (hasDigit || hasSymbol) return true;
    // Letters-only: mixed case is the base64 tell prose
    // words do not have, for either scheme (`Bearer
    // AbCdEf` leaked where `Basic dTpw` was scrubbed).
    if (value.contains(RegExp(r'[a-z]')) &&
        value.contains(RegExp(r'[A-Z]'))) {
      return true;
    }
    if (value.length < 4) {
      return !_authShortProse.contains(value.toLowerCase());
    }
    if (!_authProseWords.contains(value.toLowerCase())) {
      return true;
    }
    // Stoplist prosa (sisa papan siklus 34): `Basic
    // skills` in a sentence is a noun phrase, but a
    // stoplist word standing as the whole value is a
    // value wearing a prose word. Bearer keeps it only
    // when prose continues on the same line (`Bearer
    // token of ...`); Basic keeps it in a real
    // sentence (`... of Basic skills`, `Basic scan
    // passed`, `Basic library, Basic needs`, `Basic
    // skills training`) and loses it standing alone
    // (`Basic skills`, review silang 35) or in a
    // fragment with no sentence around it (`x Basic
    // token y`, review silang 36: single-letter
    // neighbours are not a sentence, so the stoplist
    // must not shelter the value there - and must
    // not eat the legitimate sentences above).
    if (scheme.toLowerCase() == 'bearer') {
      return !proseContinuation;
    }
    // Auth-domain stoplist words (`Basic token
    // training`, review silang 37 tradeoff) are not
    // sheltered by mere sentence context - only by
    // prose actually continuing (`Basic token of
    // ...`). Genuine prose nouns keep the sentence
    // shelter (`Basic skills training`, `the Basic
    // skills`).
    const authDomainWords = {
      'token', 'tokens', 'auth', 'access', 'scheme',
      'header', 'value',
    };
    if (authDomainWords.contains(value.toLowerCase())) {
      return !proseContinuation;
    }
    return !(proseContinuation || sentenceContext);
  }

  // Credential value as the NEXT path segment with no `=`
  // (`/watch/token/<nilai>/ep1`): user repo/provider URLs
  // flow into this export and the plugin URL guard already
  // treats `/token/...` as a credential segment, but the
  // assignment shapes above never see it (sisa papan
  // siklus 32). Narrow: the name segment must judge
  // credential AND the value segment must look like a
  // value (>=8 chars with a digit, symbol or mixed case),
  // so endpoint URLs stand - `/auth/oauth2/token` (name
  // last, no value), `/auth/callback`, `/session/expired`,
  // `/genre/action`, `/author/budi/`.
  // Hand-scanned, not replaceAllMapped: an innocent pair
  // (`/watch/token/...`) must not consume the credential
  // name segment, or the value after it is never judged.
  static (String, int) _scrubPathValues(String input) {
    final out = StringBuffer();
    var count = 0;
    var pos = 0;
    var i = input.indexOf('/');
    while (i >= 0) {
      final j = input.indexOf('/', i + 1);
      if (j < 0) break;
      final name = input.substring(i + 1, j);
      var end = j + 1;
      while (end < input.length &&
          !'/ \t\r\n"&#;?}]'.contains(input[end])) {
        end++;
      }
      final value = input.substring(j + 1, end);
      if (_isCredentialName(name) && _isPathCredentialValue(value)) {
        out.write(input.substring(pos, j + 1));
        pos = end;
        count++;
        i = input.indexOf('/', pos);
      } else {
        i = j;
      }
    }
    out.write(input.substring(pos));
    return (out.toString(), count);
  }

  // Endpoint words that legitimately follow a credential
  // name segment in a URL (`/auth/callback`,
  // `/auth/betaseries`, `/session/settings`,
  // `/token/validate`): scrubbing them would eat the
  // endpoint, not a credential.
  static const Set<String> _pathEndpointWords = {
    'callback', 'betaseries', 'mangabaka', 'validate',
    'settings', 'authorize', 'register', 'password',
    'username', 'security', 'recovery', 'identity',
    'accounts', 'sessions', 'metadata', 'transport',
    'expired', 'refresh', 'authentication',
    'authorization', 'registration', 'verification',
    'myanimelist', 'reconnect', 'shikimori',
    // Provider/endpoint names 8+ letters that can
    // legitimately follow `auth`/`oauth` (audit repo
    // siklus 36: in-repo slugs are callback/betaseries/
    // reconnect/authorize/pairing/profile/verify, all
    // already sheltered or under 8; these cover saved
    // provider URLs from outside the repo).
    'facebook', 'microsoft', 'bitbucket', 'linkedin',
    'instagram', 'telegram', 'whatsapp', 'provider',
    'providers', 'connection', 'connections',
    'authorized', 'registered', 'verified',
    'confirmation',
    // 7-letter endpoint/provider slugs sheltered
    // when the floor drops to 7 (review silang 36):
    // in-repo pairing/profile plus common providers.
    'pairing', 'profile', 'connect', 'account',
    'discord', 'twitter', 'spotify', 'anilist',
    'youtube', 'netflix',
    // 6-letter endpoint/provider slugs sheltered
    // when the floor drops to 6 (siklus 38).
    'verify', 'google', 'github', 'gitlab', 'signup',
    'logout', 'signin', 'twitch', 'reddit', 'amazon',
    'paypal', 'openid', 'oauth2', 'action', 'cancel', 'delete',
    'update', 'create', 'search', 'browse', 'detail',
    // Review silang 38 over-scrub: proven endpoint/provider
    // slugs (`/auth/tiktok`, `/auth/status`, `/oauth/status`,
    // `/auth/health`, `/auth/public`) were eaten as values.
    'tiktok', 'status', 'health', 'public',
  };

  static bool _isPathCredentialValue(String value) {
    // 7 is token-length too (`/auth/abcdefg` and
    // `/auth/abc1234` leaked under the 8 floor,
    // review silang 36); 7-letter endpoint/provider
    // slugs stand via _pathEndpointWords above, and
    // 6 is token-length too (`/auth/abcdef`,
    // `/auth/abc123` leaked under the 7 floor,
    // review silang 37 slug-6 tradeoff); 6-letter
    // endpoint/provider slugs stand via
    // _pathEndpointWords above.
    if (value.length < 6) return false;
    // Sheltered endpoint/provider slugs stand even
    // with a digit (`/auth/oauth2/token`).
    if (_pathEndpointWords.contains(value.toLowerCase())) {
      return false;
    }
    if (value.contains(RegExp(r'[0-9]'))) return true;
    if (value.contains(RegExp(r'[._~+=-]'))) return true;
    if (value.contains(RegExp(r'[a-z]')) &&
        value.contains(RegExp(r'[A-Z]'))) {
      return true;
    }
    // Plain lowercase letters (review silang 33:
    // `/token/abcdefgh` leaked). A known endpoint word
    // stands (`/auth/callback`, `/auth/betaseries` in
    // this repo, provider names above). Review silang
    // 35: the `auth`/`oauth` namespace shelter for
    // unknown 8-11 letter slugs is gone - 7+ plain
    // letters there is token-length, not a provider
    // name (repo audit siklus 36 found no such slug
    // beyond the sheltered endpoint/provider words).
    if (!RegExp(r'^[A-Za-z]+$').hasMatch(value)) return false;
    if (_pathEndpointWords.contains(value.toLowerCase())) {
      return false;
    }
    return true;
  }
  static final RegExp _urlUserinfo =
      RegExp(r'([a-zA-Z][a-zA-Z0-9+.-]*://)[^/@\s]+@');

  /// Builds the export from a wrapped backup [payload] (the shape
  /// `wrapPayload` produces). [createdAtIso] is stamped into the
  /// manifest; the payload's own bundle data is exported cleaned.
  PortableExport build(
    Map<String, dynamic> payload, {
    required String createdAtIso,
  }) {
    final bundlesRaw = payload['bundles'];
    if (bundlesRaw is! Map) {
      throw const PortableExportException(PortableExportException.malformed);
    }
    final (cleaned, strippedKeys) =
        EncryptedBackup.stripCredentialFields(payload);
    var scrubbed = 0;
    Object? scrub(Object? node, int depth) {
      if (depth > 64) {
        throw const PortableExportException(
          PortableExportException.malformed,
        );
      }
      if (node is Map) {
        return {
          for (final e in node.entries)
            e.key.toString(): scrub(e.value, depth + 1),
        };
      }
      if (node is List) {
        return [for (final v in node) scrub(v, depth + 1)];
      }
      if (node is String) {
        var out = node.replaceAllMapped(_urlUserinfo, (m) {
          scrubbed++;
          return '${m.group(1)}';
        });
        out = out.replaceAllMapped(_credentialHeader, (m) {
          scrubbed++;
          return '${m.group(1)}:';
        });
        final (colonScrubbed, colonCount) = _scrubColonPairs(out);
        out = colonScrubbed;
        scrubbed += colonCount;
        // Siklus65: scheme+value panjang disapu SEBELUM
        // param/bareParam, yang memakan kata skema
        // sebagai nilai equals (`authorization=Bearer
        // <token>`, `token=Bearer <token>`) dan
        // meninggalkan tokennya bocor.
        out = out.replaceAllMapped(_authHeader, (m) {
          scrubbed++;
          return m.group(1)!;
        });
        out = out.replaceAllMapped(_param, (m) {
          if ((m.group(3) ?? '').isEmpty) return (m.group(0) ?? '');
          if (!_isCredentialName((m.group(2) ?? ''))) return (m.group(0) ?? '');
          scrubbed++;
          return '${m.group(1)}${m.group(2)}=';
        });
        out = out.replaceAllMapped(_pathParam, (m) {
          if ((m.group(2) ?? '').isEmpty) return (m.group(0) ?? '');
          if (!_isCredentialName((m.group(1) ?? ''))) return (m.group(0) ?? '');
          scrubbed++;
          return '/${m.group(1)}=';
        });
        out = out.replaceAllMapped(_paramEncodedEq, (m) {
          if ((m.group(3) ?? '').isEmpty) return (m.group(0) ?? '');
          if (!_isCredentialName((m.group(2) ?? ''))) return (m.group(0) ?? '');
          scrubbed++;
          return '${m.group(1)}${m.group(2)}=';
        });
        out = out.replaceAllMapped(_pathParamEncodedEq, (m) {
          if ((m.group(2) ?? '').isEmpty) return (m.group(0) ?? '');
          if (!_isCredentialName((m.group(1) ?? ''))) return (m.group(0) ?? '');
          scrubbed++;
          return '/${m.group(1)}=';
        });
        out = out.replaceAllMapped(_bareParam, (m) {
          if ((m.group(3) ?? '').isEmpty) return (m.group(0) ?? '');
          // Siklus58: passwordless auth=v frasa
          // innocent yang sama.
          if (const {'auth', 'authentication'}
                  .contains((m.group(2) ?? '').toLowerCase()) &&
              RegExp(r'passwordless[ \t]+$',
                      caseSensitive: false)
                  .hasMatch(m.input.substring(0, m.start))) {
            return (m.group(0) ?? '');
          }
          if (!_isCredentialName((m.group(2) ?? ''))) return (m.group(0) ?? '');
          scrubbed++;
          return '${m.group(1)}${m.group(2)}=';
        });
        out = out.replaceAllMapped(_jsonPair, (m) {
          if (m.group(2) == '""' || m.group(2) == "''") {
            return (m.group(0) ?? '');
          }
          if (!_isCredentialName((m.group(1) ?? ''))) return (m.group(0) ?? '');
          scrubbed++;
          return '"${m.group(1)}": ""';
        });
        out = out.replaceAllMapped(_authHeader, (m) {
          scrubbed++;
          return (m.group(1) ?? '');
        });
        out = out.replaceAllMapped(_authHeaderShort, (m) {
          final rest = m.input.substring(m.end);
          // Same line only: a word after a newline is a
          // new line, not prose continuing this one.
          final next = RegExp(r'^[ \t]+([A-Za-z]+)')
              .firstMatch(rest)
              ?.group(1)
              ?.toLowerCase();
          // Sentence context for Basic (review silang
          // 36): a real word before it on the same
          // line, sentence punctuation right after the
          // stoplist word, or a real word following
          // it (`Basic skills training`). Single
          // letters (`x Basic token y`) are none.
          final lineStart = m.input.lastIndexOf('\n', m.start) + 1;
          final before = m.input.substring(lineStart, m.start);
          final sentenceContext =
              RegExp(r'[A-Za-z]{2,}').hasMatch(before) ||
                  rest.startsWith(RegExp(r'[,.;:!?]')) ||
                  (next != null && next.length >= 3);
          if (!_isShortAuthValue(
            (m.group(1) ?? ''),
            (m.group(2) ?? ''),
            proseContinuation: next != null &&
                (_authProseConnectors.contains(next) ||
                    _authProseWords.contains(next)),
            standalone:
                m.input.substring(0, m.start).trim().isEmpty &&
                    rest.trim().isEmpty,
            sentenceContext: sentenceContext,
          )) {
            return (m.group(0) ?? '');
          }
          scrubbed++;
          return (m.group(1) ?? '');
        });
        final (pathScrubbed, pathCount) = _scrubPathValues(out);
        out = pathScrubbed;
        scrubbed += pathCount;
        return out;
      }
      return node;
    }

    final bundles = scrub(
      Map<String, dynamic>.from(cleaned['bundles'] as Map),
      0,
    ) as Map<String, dynamic>;

    final tables = <String, List<Map<String, Object?>>>{};
    var totalRows = 0;
    void addTable(String name, List<Map<String, Object?>> rows) {
      if (rows.isEmpty) return;
      totalRows += rows.length;
      if (tables.length >= maxTables || totalRows > maxRows) {
        throw const PortableExportException(
          PortableExportException.tooLarge,
        );
      }
      tables[name] = rows;
    }

    for (final bundle in bundles.entries) {
      final data = bundle.value;
      if (data is! Map) continue;
      for (final section in data.entries) {
        final table = '${bundle.key}_${section.key}'
            .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
        final value = section.value;
        if (value is List) {
          addTable(table, [
            for (final row in value)
              if (row is Map)
                {for (final e in row.entries) e.key.toString(): e.value}
              else
                {'value': row},
          ]);
        } else if (value is Map) {
          final rows = <Map<String, Object?>>[];
          for (final e in value.entries) {
            final v = e.value;
            if (v is Map) {
              rows.add({
                '_key': e.key.toString(),
                for (final f in v.entries) f.key.toString(): f.value,
              });
            } else {
              rows.add({'_key': e.key.toString(), 'value': v});
            }
          }
          addTable(table, rows);
        }
      }
    }

    final excluded = strippedKeys + scrubbed;
    final tableRows = <String, int>{
      for (final e in tables.entries) e.key: e.value.length,
    };
    final manifest = <String, dynamic>{
      'format': format,
      'version': version,
      'createdAt': createdAtIso,
      'bundles': bundles.keys.toList()..sort(),
      'excludedCredentialFields': excluded,
      'tables': tableRows,
      'data': bundles,
    };
    final names = tables.keys.toList()..sort();
    return PortableExport(
      files: [
        PortableExportFile(
          name: 'hutatsu-export.json',
          contents: const JsonEncoder.withIndent('  ').convert(manifest),
        ),
        for (final name in names)
          PortableExportFile(
            name: '$name.csv',
            contents: _csv(tables[name] ?? const []),
          ),
      ],
      excludedCredentialFields: excluded,
      tableRows: tableRows,
    );
  }

  String _csv(List<Map<String, Object?>> rows) {
    final columns = <String>[];
    final seen = <String>{};
    for (final row in rows) {
      for (final key in row.keys) {
        if (seen.add(key)) columns.add(key);
      }
    }
    if (columns.remove('_key')) columns.insert(0, '_key');
    final out = StringBuffer()..writeln(columns.map(_cell).join(','));
    for (final row in rows) {
      out.writeln(columns.map((c) => _cell(row[c])).join(','));
    }
    return out.toString();
  }

  String _cell(Object? value) {
    var text = switch (value) {
      null => '',
      String s => s,
      num n => n.toString(),
      bool b => b.toString(),
      _ => jsonEncode(value),
    };
    if (text.length > maxCellChars) {
      text = text.substring(0, maxCellChars);
    }
    // Spreadsheet formula injection: a leading =, +, -, @ (or a
    // control char before one) must stay inert text. Numbers stay
    // numbers — only string cells can carry a formula.
    final trimmed = text.trimLeft();
    if (value is String && trimmed.startsWith(RegExp(r'[=+\-@\t\r]'))) {
      text = "'$text";
    }
    if (text.contains(RegExp(r'[",\n\r]'))) {
      text = '"${text.replaceAll('"', '""')}"';
    }
    return text;
  }
}
