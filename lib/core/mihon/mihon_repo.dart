import 'dart:convert';

import 'package:dio/dio.dart';

import '../aniyomi/aniyomi_repo.dart';
import '../di/injector.dart';
import '../hive/source_icon_store.dart';
import 'mihon_extension_service.dart' show githubMirrors;
import 'mihon_pb_index.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../dexgate/dex_trust.dart' show IntegrityField;

/// Raised when a repo index was reachable but unusable (wrong format, invalid
/// JSON) or unreachable on every URL we tried.
///
/// This exists because [AniyomiRepo.parseIndex] swallows every failure and
/// returns an empty list, which renders as the perfectly innocent-looking
/// "No extensions found in this repo." — a silent lie when the real problem is
/// a format the app doesn't understand. `_MihonRepoSectionState._fetchCatalog`
/// catches this and shows `Failed to load: <message>` instead.
class MihonRepoException implements Exception {
  const MihonRepoException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads Mihon (manga) extension repository indexes.
///
/// The manga twin of [AniyomiRepo], and NOT a thin wrapper around it: Mihon
/// repos publish a different file in a different shape.
///
/// * `index.json` — what Mihon 0.20+ repos (keiyoushi and friends) publish:
///   an object `{name, badgeLabel, signingKey, contact, extensionList}` whose
///   `extensionList.extensions[]` holds the extensions.
/// * `index.min.json` — the legacy Tachiyomi/Aniyomi array. keiyoushi still
///   serves one, but has gutted it to two "your app is outdated" stubs with a
///   placeholder APK, so reading it installs nothing. Third-party repos that
///   never migrated may still publish only this file, so it stays as a
///   fallback — parsed by [AniyomiRepo.parseIndex], unchanged.
///
/// Both shapes map onto [AniyomiRepoEntry] so nothing downstream (install,
/// update check, the repo tab) had to learn a second entry type.
class MihonRepo {
  /// Index file names in preference order. `index.pb` first: it's the same data
  /// as `index.json` (keiyoushi regenerates both in one commit) but ~13x smaller
  /// on the wire, and `repo.json` advertises it as the canonical `index_v2`. A
  /// pb that won't fetch or decode falls through to `index.json`; `index.min.json`
  /// is the legacy-only last resort.
  static const List<String> _indexFiles = [
    'index.pb',
    'index.json',
    'index.min.json',
  ];

  /// Parses either index shape into [AniyomiRepoEntry]s, picking the parser by
  /// the JSON's top-level type (array = legacy, object = Mihon).
  ///
  /// Throws [MihonRepoException] when [json] is not valid JSON or is neither
  /// shape. Individual malformed entries are still skipped rather than failing
  /// the whole repo.
  static List<AniyomiRepoEntry> parseIndex(
    String json, {
    required RepoUrl repoBaseUrl,
  }) {
    final base = AniyomiRepo.normalizeBase(repoBaseUrl);

    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } catch (_) {
      throw const MihonRepoException("the repo index isn't valid JSON");
    }

    // Legacy Tachiyomi/Aniyomi `index.min.json`: a bare array of entries.
    if (decoded is List) {
      return AniyomiRepo.parseIndex(json, repoBaseUrl: RepoUrl(base));
    }

    if (decoded is Map) {
      final extensionList = decoded['extensionList'];
      final raw = extensionList is Map ? extensionList['extensions'] : null;
      if (raw is List) {
        // Repo-level signer fingerprint (ronde 52): captured, never
        // dropped. A malformed value stays malformed so the trust gate
        // rejects instead of treating it as absent.
        final signingKey = IntegrityField.parse(decoded['signingKey']);
        final entries = <AniyomiRepoEntry>[];
        for (final e in raw) {
          final entry = _entryFrom(e, base, signingKey: signingKey);
          if (entry != null) entries.add(entry);
        }
        return entries;
      }
    }

    throw const MihonRepoException(
      'unrecognised repo index format — expected a Mihon index.json object '
      'with extensionList.extensions, or a legacy index.min.json array',
    );
  }

  /// Maps one `extensionList.extensions[]` object onto an [AniyomiRepoEntry],
  /// or null when it is too broken to install (no package name / no APK).
  static AniyomiRepoEntry? _entryFrom(
    Object? raw,
    String base, {
    IntegrityField signingKey = const IntegrityField.absent(),
  }) {
    if (raw is! Map) return null;

    final pkg = _str(raw['packageName']);
    // `resources.apkUrl` is absolute. Keep the filename for [AniyomiRepoEntry.apk]
    // (it names the file on disk and drives update comparisons), but KEEP THE
    // URL TOO and hand it over as-is.
    //
    // It used to be a jsDelivr mirror of `<base>/apk/<file>`, so rebuilding that
    // path from the repo the user actually added was the more robust choice.
    // That stopped being true: Keiyoushi publishes to GitHub Releases under a
    // per-build tag (`.../releases/download/88e1412-0/…`) which simply isn't
    // derivable from the base, so the rebuilt `<base>/apk/<file>` 404s for every
    // one of its ~1400 extensions and nothing installs. Both `index.pb` and
    // `index.json` land here, so honouring the absolute URL fixes both.
    final apkUrl = _str(
      (raw['resources'] is Map ? (raw['resources'] as Map)['apkUrl'] : null),
    );
    final apk = apkUrl.split('?').first.split('/').last;
    final iconUrl = _str(
      (raw['resources'] is Map ? (raw['resources'] as Map)['iconUrl'] : null),
    );
    if (pkg.isEmpty || apk.isEmpty) return null;

    final sources = <AniyomiRepoSource>[];
    final rawSources = raw['sources'];
    if (rawSources is List) {
      for (final s in rawSources) {
        if (s is! Map) continue;
        sources.add(
          AniyomiRepoSource(
            // Source ids are decimal strings here (they overflow JS numbers),
            // and the keys are `language`/`homeUrl`, not `lang`/`baseUrl`.
            id: EntityNumericId(int.tryParse(_str(s['id'])) ?? 0),
            lang: _str(s['language']),
            name: _str(s['name']),
            baseUrl: BaseUrl(_str(s['homeUrl'])),
          ),
        );
      }
    }

    // A multi-language extension (MangaDex is a SourceFactory with one source
    // per language) must be tagged 'all', not its FIRST source's language —
    // otherwise it looks single-language (e.g. "af", the alphabetically-first
    // one) and the language filter wrongly hides it even though it contains
    // English. Only a genuinely single-language extension keeps its language.
    final distinctLangs =
        sources.map((s) => s.lang).where((l) => l.isNotEmpty).toSet();
    final lang = distinctLangs.length == 1 ? distinctLangs.first : 'all';

    return AniyomiRepoEntry(
      name: _str(raw['name']),
      pkg: pkg,
      apk: apk,
      lang: lang,
      version: _str(raw['versionName']),
      // A String in this schema ("4"), a number in the legacy one.
      code: _int(raw['versionCode']),
      // CONTENT_WARNING_MIXED counts as NSFW too (ronde 45): an extension
      // whose sources are partly adult must not slip past the 18+ filter
      // as clean. Only CONTENT_WARNING_SAFE / absent stays unflagged.
      nsfw: _contentWarning(raw['contentWarning']) == 'NSFW' ||
          _contentWarning(raw['contentWarning']) == 'MIXED',
      isNovel: _boolOrNull(raw['isNovel']),
      contentWarningUnspecified:
          _contentWarning(raw['contentWarning']) == 'UNSPECIFIED',
      sources: sources,
      repoBaseUrl: RepoUrl(base),
      absoluteApkUrl: DownloadUrl(apkUrl),
      absoluteIconUrl: ImageUrl(iconUrl),
      signingKey: signingKey,
      // No current index declares a per-extension hash; if one appears
      // under a known key it is verified, never silently dropped.
      apkHash: IntegrityField.parse(
        raw['sha256'] ?? raw['hash'] ?? raw['checksum'],
      ),
    );
  }

  /// Decodes a Mihon `index.pb` (gzip-compressed protobuf) into entries, reusing
  /// the same [_entryFrom] mapping as `index.json` — the two carry identical
  /// data. Throws (via [decodeMihonPbIndex]) on malformed bytes so [fetchIndex]
  /// can fall back to `index.json`.
  static List<AniyomiRepoEntry> parsePbIndex(
    List<int> bytes, {
    required RepoUrl repoBaseUrl,
  }) {
    final base = AniyomiRepo.normalizeBase(repoBaseUrl);
    final decoded = decodeMihonPbIndex(bytes);
    final signingKey = IntegrityField.parse(decoded.signingKey);
    final entries = <AniyomiRepoEntry>[];
    for (final e in decoded.extensions) {
      final entry = _entryFrom(e, base, signingKey: signingKey);
      if (entry != null) entries.add(entry);
    }
    return entries;
  }

  static String _str(Object? v) => v == null ? '' : '$v';

  /// Normalises contentWarning from JSON string enum, JSON int, or the
  /// protobuf decoder's string form. Absent stays '' (not unspecified:
  /// only a declared UNSPECIFIED is fail-closed on the novel path).
  static String _contentWarning(Object? v) {
    if (v == null) return '';
    if (v is num) {
      return switch (v.toInt()) {
        1 => 'SAFE',
        2 => 'MIXED',
        3 => 'NSFW',
        _ => 'UNSPECIFIED',
      };
    }
    final s = '$v'.toUpperCase();
    for (final name in const ['SAFE', 'MIXED', 'NSFW', 'UNSPECIFIED']) {
      if (s.endsWith(name)) return name;
    }
    return 'UNSPECIFIED';
  }

  static bool? _boolOrNull(Object? v) => switch (v) {
    bool b => b,
    num n => n != 0,
    String s when s == 'true' || s == '1' => true,
    String s when s == 'false' || s == '0' => false,
    _ => null,
  };

  static int _int(Object? v) =>
      v is num ? v.toInt() : int.tryParse(_str(v).trim()) ?? 0;

  /// Fetches and parses the index for [repoBaseUrl].
  ///
  /// Tries `index.pb`, then `index.json`, then `index.min.json`, each one direct
  /// first and then through the GitHub-raw mirrors — raw.githubusercontent.com is
  /// blocked on some devices (see `aniyomi_extension_service.dart`'s note).
  ///
  /// Only an *unreachable* URL (network error, 404, any non-2xx, empty body)
  /// falls through to the next one, so `index.min.json` is reached exactly
  /// when the repo never published an `index.json` — the case that fallback
  /// exists for. An `index.json` that answers 2xx with something unparseable
  /// throws instead: that's a schema change, and it must be seen.
  ///
  /// Unlike [AniyomiRepo.fetchIndex] this THROWS a [MihonRepoException] when
  /// nothing could be fetched or parsed, so the UI shows a failure instead of
  /// an empty repo.
  static Future<List<AniyomiRepoEntry>> fetchIndex(RepoUrl repoBaseUrl) async {
    final dio = sl<Dio>();
    final base = AniyomiRepo.normalizeBase(repoBaseUrl);
    // jsDelivr answers with `application/json`, which Dio would helpfully
    // decode into a Map and then fail to cast to String — force plain text.
    final options = Options(responseType: ResponseType.plain);

    Object? lastError;
    for (final file in _indexFiles) {
      final isPb = file.endsWith('.pb');
      final direct = '$base/$file';
      for (final url in <String>[direct, ...githubMirrors(WebUrl(direct))]) {
        if (isPb) {
          List<int>? bytes;
          try {
            final resp = await dio.get<List<int>>(
              url,
              options: Options(responseType: ResponseType.bytes),
            );
            if ((resp.statusCode ?? 0) < 300) bytes = resp.data;
          } catch (e) {
            lastError = e;
            continue;
          }
          if (bytes == null || bytes.isEmpty) continue;
          // Unlike index.json below, a pb that decodes badly does NOT fail the
          // repo: it's just a smaller mirror of the identical index.json, so on
          // any decode error (schema drift, corrupt gzip) fall through to JSON.
          try {
            final entries = parsePbIndex(bytes, repoBaseUrl: RepoUrl(base));
            // Same reason as the Aniyomi fetcher: the index is the only place
            // that names an extension's logo.
            SourceIconStore.recordAll(entries);
            return entries;
          } catch (e) {
            lastError = e;
            break; // give up on pb mirrors; move on to index.json
          }
        }

        String? body;
        try {
          final resp = await dio.get<String>(url, options: options);
          if ((resp.statusCode ?? 0) < 300) body = resp.data;
        } catch (e) {
          lastError = e;
          continue;
        }
        if (body == null || body.trim().isEmpty) continue;
        // Reachable and non-empty: this IS the repo's index, so a parse
        // failure is the answer and it propagates. Falling through to
        // index.min.json here would hide the next schema change behind
        // whatever legacy stub the repo still serves — which is exactly how
        // the two "Outdated App" rows got shipped in the first place.
        final entries = parseIndex(body, repoBaseUrl: RepoUrl(base));
        SourceIconStore.recordAll(entries);
        return entries;
      }
    }

    throw MihonRepoException(
      "couldn't read this repo's index — ${lastError ?? 'no response'}",
    );
  }
}
