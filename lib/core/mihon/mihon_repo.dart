import 'package:hutatsu/core/types/id_url_types.dart';

import '../aniyomi/aniyomi_repo.dart';
import '../aniyomi/repo_index_parse.dart';
import '../aniyomi/source_icon_store.dart';
import '../cache/dex_index_fetch.dart';
import '../cache/index_cache.dart';
import 'mihon_extension_service.dart' show githubMirrors;

export '../aniyomi/repo_index_parse.dart' show MihonRepoException;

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

  /// Delegates to [RepoIndexParse.parseIndex] (shared with the anime
  /// fetcher; see repo_index_parse.dart).
  static List<AniyomiRepoEntry> parseIndex(
    String json, {
    required RepoUrl repoBaseUrl,
  }) => RepoIndexParse.parseIndex(json, repoBaseUrl: repoBaseUrl);

  /// Delegates to [RepoIndexParse.parsePbIndex].
  static List<AniyomiRepoEntry> parsePbIndex(
    List<int> bytes, {
    required RepoUrl repoBaseUrl,
  }) => RepoIndexParse.parsePbIndex(bytes, repoBaseUrl: repoBaseUrl);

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
  static Future<List<AniyomiRepoEntry>> fetchIndex(
    RepoUrl repoBaseUrl, {
    bool force = false,
    IndexCache? indexCache,
    IndexFetcher? fetcher,
    String ecosystem = 'mihon',
  }) async {
    final base = AniyomiRepo.normalizeBase(repoBaseUrl);
    try {
      final entries = await fetchDexIndex<AniyomiRepoEntry>(
        ecosystem: ecosystem,
        repoBaseUrl: repoBaseUrl,
        candidateGroups: [
          for (final file in _indexFiles)
            [
              (url: '$base/$file', isPb: file.endsWith('.pb')),
              for (final mirror in githubMirrors(WebUrl('$base/$file')))
                (url: mirror, isPb: file.endsWith('.pb')),
            ],
        ],
        parse: (bytes, isPb) {
          if (isPb) return parsePbIndex(bytes, repoBaseUrl: RepoUrl(base));
          final text = dexIndexText(bytes);
          if (text.trim().isEmpty) return const [];
          return parseIndex(text, repoBaseUrl: RepoUrl(base));
        },
        force: force,
        indexCache: indexCache,
        fetcher: fetcher,
      );
      // Same reason as the Aniyomi fetcher: the index is the only place
      // that names an extension's logo.
      SourceIconStore.recordAll(entries);
      return entries;
    } on DexIndexFetchException {
      throw const MihonRepoException("couldn't read this repo's index");
    }
  }
}
