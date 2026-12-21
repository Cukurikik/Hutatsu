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
  static final RegExp _param = RegExp(
    r'([?&#;])([_%A-Za-z][A-Za-z0-9_.%-]*)=([^&#;?}\]]*)',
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
    r'''/([_%A-Za-z][A-Za-z0-9_.%-]*)=([^/&#;?\s"'}\]]*)''',
  );
  // The same pair with no separator at all: a form body or
  // log fragment starting the string (`access_token=...&x=1`)
  // or following whitespace/a quote.
  static final RegExp _bareParam = RegExp(
    r'''(^|[\s"'({,\[])([_%A-Za-z][A-Za-z0-9_.%-]*)=([^\s&#;?"'}\]]*)''',
  );
  // Encoded equals (`/watch/token%3D...`, `?token%3D...`):
  // the receiving side decodes %3D to `=` and reads the same
  // credential assignment the literal shapes above scrub, so
  // the encoded form is judged by the same name rules. The
  // name is non-greedy so it stops at the FIRST %3D; an
  // innocent encoded pair (`genre%3Daction`) stands.
  static final RegExp _paramEncodedEq = RegExp(
    r'([?&#;])([_%A-Za-z][A-Za-z0-9_.%-]*?)%3[Dd]([^&#;?}\]]*)',
  );
  static final RegExp _pathParamEncodedEq = RegExp(
    r'''/([_%A-Za-z][A-Za-z0-9_.%-]*?)%3[Dd]([^/&#;?\s"'}]]*)''',
  );
  // A JSON object carried inside a string value (provider
  // settings are free-form strings in the payload):
  // `{"access_token": "..."}` - the map-key stripper never
  // sees inside the string.
  static final RegExp _jsonPair = RegExp(
    r'''["']([_%A-Za-z][A-Za-z0-9_.%-]*)["']\s*:\s*("(?:[^"\\]|\\.)*"|'[^']*'|[0-9]+)''',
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
  static final RegExp _colonName = RegExp(
    r'''(^|[\s\"'({,\[/?&#;=:|-]|\b)([_%A-Za-z][A-Za-z0-9_.%-]*)([\"']?)\s*:''',
  );
  // Encoded colon (`token%3A <value>`, double-encoded
  // `token%253A`): the receiving side decodes %3A to
  // `:` and reads the same credential pair. The name
  // is non-greedy so it stops at the FIRST encoded
  // colon; an innocent encoded pair (`genre%3Aaction`,
  // `time%3A12`) stands by the same name judging.
  static final RegExp _colonEncodedName = RegExp(
    r'''(^|[\s\"'({,\[/?&#;=:|-])([_%A-Za-z][A-Za-z0-9_.%-]*?)(?:%3[Aa]|%253[Aa]|%25253[Aa])([\"']?)''',
  );

  static (String, int) _scrubColonPairs(String input) {
    var (out, count) = _scrubColonMatches(input, _colonName);
    final (out2, count2) = _scrubColonMatches(out, _colonEncodedName);
    return (out2, count + count2);
  }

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
      if (m.start < pos || !_isCredentialName(m.group(2)!)) {
        search = m.start + 1;
        continue;
      }
      var end = input.indexOf('\n', m.end);
      if (end < 0) end = input.length;
      if (input.substring(m.end, end).trim().isEmpty) {
        search = m.start + 1;
        continue;
      }
      out.write(input.substring(pos, m.start));
      out.write('${m.group(1)}${m.group(2)}${m.group(3)}:');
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
    'sig',
    'signature',
    'sid',
    'authentication',
    'authorization',
    'pwd',
    'jwt',
    'otp',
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
    var decoded = name;
    for (var pass = 0; pass < 3; pass++) {
      final next = decoded.replaceAllMapped(
        RegExp(r'%([0-9A-Fa-f]{2})'),
        (m) {
          final c = int.parse(m.group(1)!, radix: 16);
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
      final judged = core.endsWith('s') && core.length > 1
          ? [core, core.substring(0, core.length - 1)]
          : [core];
      for (final core in judged) {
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
        }
      }
      }
      if (i + 1 < segments.length &&
          ((segments[i] == 'api' && segments[i + 1] == 'key') ||
              (segments[i] == 'private' && segments[i + 1] == 'key'))) {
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

  static bool _isShortAuthValue(
    String scheme,
    String value, {
    required bool followedByWord,
  }) {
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
    // Under 4 letters single-case is prose-shaped
    // (`Bearer of`, `Basic law`); only the
    // token-shaped tells above count there.
    if (value.length < 4) return false;
    if (!_authProseWords.contains(value.toLowerCase())) {
      return true;
    }
    // Stoplist prosa (sisa papan siklus 34): `Basic
    // skills` is a noun phrase, but `Bearer skills`
    // standing alone is a value wearing a prose word.
    // Bearer keeps a stoplist word only when prose
    // continues after it (`Bearer token of ...`).
    if (scheme.toLowerCase() == 'bearer' && !followedByWord) {
      return true;
    }
    return false;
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
      if (_isCredentialName(name) && _isPathCredentialValue(name, value)) {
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
  };

  static bool _isPathCredentialValue(String name, String value) {
    if (value.length < 8) return false;
    if (value.contains(RegExp(r'[0-9]'))) return true;
    if (value.contains(RegExp(r'[._~+=-]'))) return true;
    if (value.contains(RegExp(r'[a-z]')) &&
        value.contains(RegExp(r'[A-Z]'))) {
      return true;
    }
    // Plain lowercase letters (review silang 33:
    // `/token/abcdefgh` leaked). A known endpoint word
    // stands; under the bare `auth`/`oauth` namespace a
    // short slug is an endpoint/provider name
    // (`/auth/callback`, `/auth/betaseries` in this
    // repo). Sisa papan siklus 34: an unknown slug of
    // 12+ letters there is token-length, not a provider
    // name (known long endpoint words above stand), so
    // the namespace shelter ends at 11.
    if (!RegExp(r'^[A-Za-z]+$').hasMatch(value)) return false;
    if (_pathEndpointWords.contains(value.toLowerCase())) {
      return false;
    }
    final bare = name.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    if ((bare == 'auth' || bare == 'oauth') && value.length < 12) {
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
        out = out.replaceAllMapped(_param, (m) {
          if (m.group(3)!.isEmpty) return m.group(0)!;
          if (!_isCredentialName(m.group(2)!)) return m.group(0)!;
          scrubbed++;
          return '${m.group(1)}${m.group(2)}=';
        });
        out = out.replaceAllMapped(_pathParam, (m) {
          if (m.group(2)!.isEmpty) return m.group(0)!;
          if (!_isCredentialName(m.group(1)!)) return m.group(0)!;
          scrubbed++;
          return '/${m.group(1)}=';
        });
        out = out.replaceAllMapped(_paramEncodedEq, (m) {
          if (m.group(3)!.isEmpty) return m.group(0)!;
          if (!_isCredentialName(m.group(2)!)) return m.group(0)!;
          scrubbed++;
          return '${m.group(1)}${m.group(2)}=';
        });
        out = out.replaceAllMapped(_pathParamEncodedEq, (m) {
          if (m.group(2)!.isEmpty) return m.group(0)!;
          if (!_isCredentialName(m.group(1)!)) return m.group(0)!;
          scrubbed++;
          return '/${m.group(1)}=';
        });
        out = out.replaceAllMapped(_bareParam, (m) {
          if (m.group(3)!.isEmpty) return m.group(0)!;
          if (!_isCredentialName(m.group(2)!)) return m.group(0)!;
          scrubbed++;
          return '${m.group(1)}${m.group(2)}=';
        });
        out = out.replaceAllMapped(_jsonPair, (m) {
          if (m.group(2) == '""' || m.group(2) == "''") {
            return m.group(0)!;
          }
          if (!_isCredentialName(m.group(1)!)) return m.group(0)!;
          scrubbed++;
          return '"${m.group(1)}": ""';
        });
        out = out.replaceAllMapped(_authHeader, (m) {
          scrubbed++;
          return m.group(1)!;
        });
        out = out.replaceAllMapped(_authHeaderShort, (m) {
          final rest = m.input.substring(m.end);
          if (!_isShortAuthValue(
            m.group(1)!,
            m.group(2)!,
            followedByWord:
                RegExp(r'^\s+[A-Za-z]').hasMatch(rest),
          )) {
            return m.group(0)!;
          }
          scrubbed++;
          return m.group(1)!;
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
            contents: _csv(tables[name]!),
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
