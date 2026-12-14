import '../aniyomi/aniyomi_repo.dart';
import '../cache/index_cache.dart';
import '../mihon/mihon_repo.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Tsundoku (novel DEX) repository reading, ronde 53.
///
/// The index format is the Mihon family (`index.pb` / `index.json` /
/// legacy `index.min.json`), so parsing is reused from [MihonRepo]
/// unchanged — no second parser. This layer only decides which parsed
/// entries are novel extensions Hutatsu may offer, and applies the
/// novel NSFW rule. Install still goes through the DEX trust gate.
class TsundokuRepo {
  // Nested-ecosystem adapters (the wasu-code novel-compat
  // meta-extensions, which load IReader/Shosetsu code from inside
  // their DEX) are allowed by owner decision 14 Dec 2026: loading
  // another ecosystem from inside an adapter is not a problem.
  // The adapter DEX itself still goes through the full ronde-52
  // gate (pin/TOFU/quarantine/native verify) exactly like any
  // other novel extension. Caveat, not a safety claim: code and
  // content the adapter loads nested do NOT pass that gate and
  // are not verified by the host, and the adapter's NSFW label
  // covers only the adapter metadata, not nested sources.

  /// A novel entry: declared `isNovel` (index.pb field 8000 / JSON),
  /// or a legacy entry whose package carries the novelextension
  /// segment. An explicit isNovel=false is never a novel, whatever
  /// the package says.
  static bool isNovelEntry(AniyomiRepoEntry e) {
    if (e.isNovel != null) return e.isNovel!;
    return e.pkg.contains('.novelextension.');
  }

  /// Filters parsed entries to installable novel extensions and
  /// applies the novel NSFW rule: MIXED/NSFW already arrive flagged;
  /// a declared UNSPECIFIED contentWarning is treated as NSFW here
  /// (fail closed — unspecified is not a safety claim).
  static List<AniyomiRepoEntry> novelEntries(
    List<AniyomiRepoEntry> entries,
  ) => [
    for (final e in entries)
      if (isNovelEntry(e))
        e.contentWarningUnspecified && !e.nsfw ? e.withNsfw(true) : e,
  ];

  static List<AniyomiRepoEntry> parseIndex(
    String json, {
    required RepoUrl repoBaseUrl,
  }) => novelEntries(MihonRepo.parseIndex(json, repoBaseUrl: repoBaseUrl));

  static List<AniyomiRepoEntry> parsePbIndex(
    List<int> bytes, {
    required RepoUrl repoBaseUrl,
  }) => novelEntries(
    MihonRepo.parsePbIndex(bytes, repoBaseUrl: repoBaseUrl),
  );

  static Future<List<AniyomiRepoEntry>> fetchIndex(
    RepoUrl repoBaseUrl, {
    bool force = false,
    IndexCache? indexCache,
    IndexFetcher? fetcher,
  }) async =>
      novelEntries(
        await MihonRepo.fetchIndex(
          repoBaseUrl,
          force: force,
          indexCache: indexCache,
          fetcher: fetcher,
          // Its own cache namespace: the same repo read as Mihon
          // and as Tsundoku keeps separate freshness/status.
          ecosystem: 'tsundoku',
        ),
      );
}
