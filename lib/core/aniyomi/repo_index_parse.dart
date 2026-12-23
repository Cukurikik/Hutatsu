// Shared extension-repo index parsing (RB6 isi ulang 26).
//
// Both fetchers read the same wire shapes and map onto
// [AniyomiRepoEntry]: the anime fetcher (aniyomi_repo.dart) and the
// manga twin (mihon/mihon_repo.dart, which delegates here). The
// parsers used to live on MihonRepo, so aniyomi_repo imported
// mihon_repo while mihon imported the aniyomi entry types -- the
// aniyomi<->mihon bidirectional pair. They live beside the entry
// type now; mihon -> aniyomi stays one-way.
import 'dart:convert';

import 'package:hutatsu/core/types/id_url_types.dart';

import '../dexgate/dex_trust.dart' show IntegrityField;
import 'aniyomi_repo.dart';
import 'aniyomi_source_info.dart' show normalizeAniyomiBaseUrl;
import 'repo_pb_index.dart';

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

/// Parsers for the modern (`index.json`/`index.pb`) and legacy
/// (`index.min.json`) extension-repo index shapes.
class RepoIndexParse {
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
            baseUrl: normalizeAniyomiBaseUrl(_str(s['homeUrl'])),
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
  /// data. Throws (via [decodeMihonPbIndex]) on malformed bytes so [MihonRepo.fetchIndex]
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
}
