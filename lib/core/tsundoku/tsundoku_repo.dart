import '../aniyomi/aniyomi_repo.dart';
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
  /// Meta-extensions from wasu-code/novel-compat-shosetsu. Each is an
  /// adapter that downloads and runs other ecosystems' code from
  /// inside its DEX (IReader APKs / Shosetsu Lua), which would bypass
  /// the ronde-52 gate for the nested code, and its `nsfw: 0` label
  /// says nothing about nested sources. Blocked explicitly, by
  /// package, even when a user adds that repo manually; the repo is
  /// also absent from one-tap suggestions for the same reason.
  static const Set<String> blockedMetaPackages = {
    'eu.kanade.tachiyomi.novelextension.all.ireader',
    'eu.kanade.tachiyomi.novelextension.all.shosetsu',
    'eu.kanade.tachiyomi.novelextension.en.tsundoku',
  };

  static bool isBlockedMeta(AniyomiRepoEntry e) =>
      blockedMetaPackages.contains(e.pkg);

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
      if (isNovelEntry(e) && !isBlockedMeta(e))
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

  static Future<List<AniyomiRepoEntry>> fetchIndex(RepoUrl repoBaseUrl) async =>
      novelEntries(await MihonRepo.fetchIndex(repoBaseUrl));
}
