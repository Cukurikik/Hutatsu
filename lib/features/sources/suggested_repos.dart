import 'package:hive/hive.dart';

import '../../core/aniyomi/aniyomi_repo.dart';
import '../../core/network/canonical_repo_url.dart';
import '../../core/nuvio/nuvio_repo_url.dart';
import '../../core/seanime/seanime_repo_url.dart';
import '../../core/shosetsu/shosetsu_repo_url.dart';
import '../../core/hayase/hayase_repo_url.dart';
import '../../core/echo/echo_repo_url.dart';

export '../../core/network/canonical_repo_url.dart'
    show canonicalRepoUrl;
import '../../core/provider/cs_repo_url.dart';
import '../../core/profiles/profile_sources.dart';
import '../../core/stremio/stremio_addon_url.dart';

/// Curated one-tap repository suggestions for the extension formats Hutatsu
/// already loads (owner decision, ronde 45: suggestions, never active by
/// default — nothing here is fetched, added, or downloaded until the user
/// taps Add in a format's add-repo dialog, and that tap goes through the
/// exact same add-repo path as a manually pasted URL for the format).
/// Ronde-48 exception, explicit and narrow: the section's "Check
/// availability" button fetches index/manifest files only, only when
/// the user taps it — opening a dialog still fetches nothing, and a
/// health check never adds, downloads, or executes anything.
///
/// Every URL comes from the owner's repository documentation. Index shapes
/// were verified live before inclusion by fetching the index file only —
/// no extension was downloaded or executed. Aniyomi/Mihon entries store
/// the repo BASE directory, the same value their add-repo dialogs ask
/// for, derived by stripping the documented index filename (which
/// [AniyomiRepo.normalizeBase] also does for a pasted index URL).
///
/// Adult-only repositories are deliberately absent from this list; adding
/// one stays a manual paste. Mixed repositories stay listed with a badge:
/// the per-extension NSFW filter (Privacy toggles, off by default) is what
/// hides their flagged catalogue entries.
///
/// Stremio addons (ronde 47) are stricter still: no NSFW toggle applies
/// to Stremio at all, so an addon whose manifest declares `adult: true`
/// or `configurationRequired: true` never enters this list (and
/// [suggestedReposFor] filters such an entry out defensively), and no
/// Stremio entry claims [SuggestedRepoNsfw.clean] or
/// [SuggestedRepoNsfw.mixed] — server-side content can change without
/// the manifest changing, so every one is
/// [SuggestedRepoNsfw.unverified].
///
/// Nuvio plugin repos (ronde 49) follow the same rule: manifests
/// carry no NSFW flag at all, so no entry claims clean or mixed —
/// every one is [SuggestedRepoNsfw.unverified] and the tile says
/// 18+ is unmarked. Adding a repo enables no scraper; the user
/// turns each one on in the Nuvio screen.
///
/// Shosetsu repositories (ronde 56) carry no NSFW flag at
/// all, so every entry is [SuggestedRepoNsfw.unverified],
/// never clean, and the tile says 18+ is unmarked. Adding a
/// repo enables no extension and downloads no Lua; the user
/// turns each extension on in the Shosetsu screen.
///
/// Hayase indexes (ronde 58) carry no NSFW flag at all, so the
/// sub/dub/multi entries are [SuggestedRepoNsfw.unverified],
/// never clean, and the tile says 18+ is unmarked. The adult
/// index is [SuggestedRepoNsfw.mixed] and its tile is hidden
/// while the 18+ toggle is off (the Hayase screen filters it);
/// the NZB index is deliberately absent — NZB needs a Usenet
/// client Hutatsu does not have. Adding an index enables no
/// extension, downloads no code, and contacts no peer.
///
/// Echo indexes (ronde 59) are JSON arrays of music/lyrics/
/// tracker/misc extensions with no NSFW, hash or login marking,
/// so the entry is [SuggestedRepoNsfw.unverified], never clean,
/// and the tile says 18+ is unmarked. Only music extensions are
/// offered; lyrics/tracker/misc and non-music entries are
/// filtered out and counted. Adding an index enables nothing
/// and downloads no APK; enabling one extension installs it
/// through the DEX trust gate. No login is performed.
///
/// Seanime marketplaces (ronde 51) list five extension types;
/// Hutatsu supports only online-stream and manga providers, so
/// torrent/plugin/custom-source entries are filtered out and
/// counted. Adding a marketplace enables no extension and
/// downloads no code. Entries are [SuggestedRepoNsfw.mixed] only
/// where the fetched index proved explicitly adult extensions
/// in the supported subset; otherwise unverified, never clean.
enum SuggestedRepoFormat {
  hutatsu,
  mangayomi,
  aniyomi,
  mihon,
  lnreader,
  cloudstream,
  stremio,
  nuvio,
  seanime,
  tsundoku,
  ireader,
  kotatsu,
  shosetsu,
  hayase,
  echo,
}

/// Primary function of a suggested Stremio addon, from the `resources`
/// its manifest declared at verification time, for the tile subtitle.
/// Multi-resource addons record their primary function here; the full
/// resource list lives on the installation snapshot after install.
enum SuggestedStremioFunction { catalog, stream, subtitles, meta }

/// What the repo's catalogue mostly holds, for the tile subtitle. Mangayomi
/// suggestions are also keyed by this: its add flow validates the index
/// filename per type, so an anime tile only appears in the anime dialog.
enum SuggestedRepoKind { streaming, anime, manga, novel, animeManga, music }

/// Repo-level NSFW class, from index metadata at verification time.
///
/// [clean] is only claimed where a sampled index proved every entry
/// unflagged. [mixed] means flagged entries sit beside unflagged ones, so
/// the tile badges it. [unverified] means no clean claim is made — the
/// per-extension filter still applies once the repo is added (LNReader
/// has no per-plugin NSFW metadata at all, so it can never leave this
/// class).
enum SuggestedRepoNsfw { clean, mixed, unverified }

/// Language/region group for the CloudStream suggestions (ronde 46),
/// assigned only from evidence fetched at verification time: the
/// repo.json name/description and the dominant `language` of its
/// plugins. Repositories with mixed or unproven language sit in
/// [general]; bridge/game/aggregator/education repositories whose
/// plugins are not ordinary providers sit in [special]. Null for the
/// ronde-45 formats, whose dialogs are already per-format.
enum SuggestedRepoGroup {
  indonesia,
  arabic,
  french,
  italian,
  german,
  ukrainian,
  turkish,
  portuguese,
  spanish,
  hindi,
  bengali,
  nordic,
  vietnamese,
  general,
  special,
}

class SuggestedRepo {
  const SuggestedRepo({
    required this.name,
    required this.format,
    required this.kind,
    required this.url,
    required this.nsfw,
    this.group,
    this.manifestId,
    this.stremioFunction,
    this.configurable,
    this.configurationRequired,
    this.p2p,
    this.adult,
    this.freemium = false,
  });

  /// Proper name of the repository (not translated).
  final String name;
  final SuggestedRepoFormat format;
  final SuggestedRepoKind kind;

  /// The exact value handed to the format's manual add-repo path.
  final String url;
  final SuggestedRepoNsfw nsfw;

  /// Language/region group (CloudStream suggestions only).
  final SuggestedRepoGroup? group;

  /// Manifest `id` verified at curation time (Stremio suggestions
  /// only, null for every other format). Curation/test data only —
  /// never an install de-duplication key: the same manifest id from a
  /// different URL or configuration is a legitimate separate
  /// installation, exactly as with a manual paste.
  final String? manifestId;

  /// Primary Stremio function (Stremio suggestions only).
  final SuggestedStremioFunction? stremioFunction;

  /// `behaviorHints` as declared by the manifest at verification time
  /// (Stremio suggestions only). Null means the manifest did not
  /// declare the hint — that is recorded honestly, never read as
  /// false. [adult] and [configurationRequired] are never true in
  /// this list; [configurable] true badges the tile (configuration is
  /// optional, the addon works without it).
  final bool? configurable;
  final bool? configurationRequired;
  final bool? p2p;
  final bool? adult;

  /// The manifest/id advertises a paid tier beside the free one
  /// (Stremio suggestions only); badges the tile so the upsell is not
  /// a surprise after install.
  final bool freemium;
}

/// The curated list: the 11 ronde-45 entries (9 unique repositories —
/// Swakshan and Mallyd11 each publish separate anime/manga indexes),
/// then 47 CloudStream repositories grouped by language/region
/// (ronde 46, completed ronde 48), then 8 curated Stremio addons
/// (ronde 47).
///
/// CloudStream verification (13 Dec 2026, index files only, no `.cs3`
/// downloaded): of the owner's 47 unique documented URLs, 45 served a
/// repo.json `{pluginLists}` whose plugin list parsed with at least
/// one plugin. The two held back then — eclipsia (HTTP 403) and the
/// Vietnamese repo (plugin list unreadable at first fetch) — were
/// re-verified in ronde 48: both answered 200 with a parseable
/// plugin list (Eclipsia 5 plugins, Vietnamese 7), so both are
/// suggested now, unverified like every CloudStream entry. No
/// CloudStream entry claims [SuggestedRepoNsfw.clean]:
/// a snapshot with no NSFW-flagged plugin is not a promise. Entries
/// are [SuggestedRepoNsfw.mixed] only where the fetched plugin list
/// carried `tvTypes: [NSFW]` plugins; the catalogue filter hides
/// those while the general 18+ toggle is off.
const List<SuggestedRepo> kSuggestedRepos = [
  // Hutatsu JS providers — sampled index: 10 sources, all `nsfw: false`.
  // Visible label is Hutatsu; the index URL is still the legacy provider
  // repo (class C call) until the official Hutatsu extension repo exists.
  SuggestedRepo(
    name: 'Hutatsu JS providers',
    format: SuggestedRepoFormat.hutatsu,
    kind: SuggestedRepoKind.streaming,
    url:
        'https://raw.githubusercontent.com/Spyou/zangetsu-providers/main/index.json',
    nsfw: SuggestedRepoNsfw.clean,
  ),
  // Mangayomi — Swakshan anime sampled index: 15 entries, all
  // `isNsfw: false`. The manga index makes no clean claim here.
  SuggestedRepo(
    name: 'Swakshan (anime)',
    format: SuggestedRepoFormat.mangayomi,
    kind: SuggestedRepoKind.anime,
    url:
        'https://raw.githubusercontent.com/Swakshan/mangayomi-swak-extensions/refs/heads/main/anime_index.json',
    nsfw: SuggestedRepoNsfw.clean,
  ),
  SuggestedRepo(
    name: 'Swakshan (manga)',
    format: SuggestedRepoFormat.mangayomi,
    kind: SuggestedRepoKind.manga,
    url:
        'https://raw.githubusercontent.com/Swakshan/mangayomi-swak-extensions/refs/heads/main/index.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // Mallyd11 — index verified live for this round: the anime index mixes
  // `isNsfw: true` entries in; the manga index makes no clean claim here.
  SuggestedRepo(
    name: 'Mallyd11 (anime)',
    format: SuggestedRepoFormat.mangayomi,
    kind: SuggestedRepoKind.anime,
    url:
        'https://raw.githubusercontent.com/Mallyd11/mangayomi-anime-extensions/main/anime_index.json',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  SuggestedRepo(
    name: 'Mallyd11 (manga)',
    format: SuggestedRepoFormat.mangayomi,
    kind: SuggestedRepoKind.manga,
    url:
        'https://raw.githubusercontent.com/Mallyd11/mangayomi-anime-extensions/main/index.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // Aniyomi — yuzono mixes `nsfw: 1` entries into the general index;
  // Secozzi carries mixed content warnings (its legacy index.min.json is
  // a stub, which is why the stored value is the base directory).
  SuggestedRepo(
    name: 'yuzono',
    format: SuggestedRepoFormat.aniyomi,
    kind: SuggestedRepoKind.anime,
    url: 'https://raw.githubusercontent.com/yuzono/anime-repo/repo',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  SuggestedRepo(
    name: 'Secozzi',
    format: SuggestedRepoFormat.aniyomi,
    kind: SuggestedRepoKind.anime,
    url:
        'https://raw.githubusercontent.com/Secozzi/aniyomi-extensions/refs/heads/repo',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  // Mihon — keiyoushi mixes NSFW/mixed content warnings into the general
  // index; Kareadita (Kavita) and Suwayomi make no clean claim here.
  SuggestedRepo(
    name: 'keiyoushi',
    format: SuggestedRepoFormat.mihon,
    kind: SuggestedRepoKind.manga,
    url: 'https://raw.githubusercontent.com/keiyoushi/extensions/repo',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  SuggestedRepo(
    name: 'Kareadita (Kavita)',
    format: SuggestedRepoFormat.mihon,
    kind: SuggestedRepoKind.manga,
    url: 'https://raw.githubusercontent.com/Kareadita/tach-extension/repo',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  SuggestedRepo(
    name: 'Suwayomi',
    format: SuggestedRepoFormat.mihon,
    kind: SuggestedRepoKind.manga,
    url: 'https://raw.githubusercontent.com/Suwayomi/tachiyomi-extension/repo',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // Tsundoku novel DEX (ronde 53) — NovelSourcery index.pb verified
  // live by index fetch only: 191 entries, every one isNovel, repo
  // signingKey declared, contentWarning SAFE 155 / MIXED 27 / NSFW 9,
  // so mixed; the per-extension filter hides flagged entries while
  // the 18+ toggle is off.
  SuggestedRepo(
    name: 'NovelSourcery',
    format: SuggestedRepoFormat.tsundoku,
    kind: SuggestedRepoKind.novel,
    url: 'https://raw.githubusercontent.com/NovelSourcery/extensions/repo',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  // wasu-code novel-compat (ronde 54 follow-up, owner decision
  // 14 Dec 2026: loading another ecosystem from inside an adapter
  // is allowed) — index.min.json/index.json verified live by index
  // fetch only: 3 meta-extensions (IReader/Shosetsu/Tsundoku Docs),
  // legacy novelextension packages so novel by segment, nsfw:0 on
  // all three, no signingKey, no contentWarning, no index.pb, so
  // first installs are TOFU behind the trust gate. Class is
  // unverified, never clean: the nsfw:0 label covers only the
  // adapter metadata, nested code/content is not gated or
  // verified. Suggestion is not activation.
  SuggestedRepo(
    name: 'wasu-code novel-compat',
    format: SuggestedRepoFormat.tsundoku,
    kind: SuggestedRepoKind.novel,
    url:
        'https://raw.githubusercontent.com/wasu-code/novel-compat-shosetsu/repo',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // IReader novel DEX (ronde 54) — official IReaderorg index on
  // branch repov2, verified live by index fetch only: 153 entries /
  // 148 packages, nsfw:true on 6 entries, no signingKey/hash, so
  // mixed and first installs are TOFU behind the trust gate; the
  // per-extension filter hides flagged entries while the 18+
  // toggle is off. Suggestion is not activation.
  SuggestedRepo(
    name: 'IReader',
    format: SuggestedRepoFormat.ireader,
    kind: SuggestedRepoKind.novel,
    url:
        'https://raw.githubusercontent.com/IReaderorg/IReader-extensions/refs/heads/repov2',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  // Kotatsu classic plugin JAR (ronde 57) — the one proven
  // installable shape: skepsun/k-parsers-r branch `repo`,
  // index.min.json with 1 plugin entry, sha256 present, no
  // signingKey, sources[] mixed MANGA/HENTAI_MANGA/NOVEL, so
  // mixed and first installs are explicit TOFU behind the
  // trust gate. The owner's five kotatsu-83g.pages.dev files
  // are site catalogues, not plugin indexes, and stay out.
  // Suggestion is not activation; adding enables no source.
  SuggestedRepo(
    name: 'Kotatsu-Redo Parsers',
    format: SuggestedRepoFormat.kotatsu,
    kind: SuggestedRepoKind.manga,
    url: 'https://raw.githubusercontent.com/skepsun/k-parsers-r/repo',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  // LNReader — the index carries no per-plugin NSFW metadata, so entries
  // cannot be flagged or filtered individually; the tile says so.
  SuggestedRepo(
    name: 'LNReader plugins',
    format: SuggestedRepoFormat.lnreader,
    kind: SuggestedRepoKind.novel,
    url:
        'https://raw.githubusercontent.com/LNReader/lnreader-plugins/plugins/v3.0.0/.dist/plugins.min.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // CloudStream — grouped by language/region, Indonesia first. Group
  // and NSFW class per entry come from the fetched repo.json +
  // plugins.json evidence recorded in the ronde-46 report.
  SuggestedRepo(
    name: 'CloudX',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/Asm0d3usX/CloudX/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.indonesia,
  ),
  SuggestedRepo(
    name: 'Indostream Repo',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/TeKuma25/IndoStream/builds/repo.json',
    nsfw: SuggestedRepoNsfw.mixed,
    group: SuggestedRepoGroup.indonesia,
  ),
  SuggestedRepo(
    name: 'AnimeX (Asm0d3usX)',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/Asm0d3usX/AnimeX/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.indonesia,
  ),
  SuggestedRepo(
    name: 'AnimeX (HatsuneMikuUwU)',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/HatsuneMikuUwU/AnimeX/refs/heads/master/repo.json',
    nsfw: SuggestedRepoNsfw.mixed,
    group: SuggestedRepoGroup.indonesia,
  ),
  SuggestedRepo(
    name: 'nonton-indo',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/ExtremeBoyGG/nonton-indo/builds/repo.json',
    nsfw: SuggestedRepoNsfw.mixed,
    group: SuggestedRepoGroup.indonesia,
  ),
  SuggestedRepo(
    name: 'MiraiExt',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/arranoust/MiraiExt-CloudStream/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.indonesia,
  ),
  SuggestedRepo(
    name: '3rabi عربي',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/Abodabodd/re-3arabi/refs/heads/main/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.arabic,
  ),
  SuggestedRepo(
    name: 'Cartoony Repo',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/med1245/cartoonyrepo/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.arabic,
  ),
  SuggestedRepo(
    name: 'SM-ARB',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/sagemoon1996/cloudstream-repo/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.arabic,
  ),
  SuggestedRepo(
    name: 'AMSC French',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/mouradchaouche/cloudstream-frenchrepo/main/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.french,
  ),
  SuggestedRepo(
    name: 'aslafy-z CloudStream plugins',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://github.com/aslafy-z/cloudstream-plugins/releases/download/catalog-stable/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.french,
  ),
  SuggestedRepo(
    name: 'French providers (yorik100)',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/yorik100/Cloudstream/refs/heads/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.french,
  ),
  SuggestedRepo(
    name: 'FStream',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://git.disroot.org/ayza/FStream/raw/branch/main/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.french,
  ),
  SuggestedRepo(
    name: 'French Repo (frencharchive)',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://codeberg.org/zzikozz/frencharchive/raw/branch/Release/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.french,
  ),
  SuggestedRepo(
    name: 'DieGon Repository',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/DieGon7771/ItaliaInStreaming/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.italian,
  ),
  SuggestedRepo(
    name: 'doGior\'s Had Enough',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/doGior/doGiorsHadEnough/refs/heads/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.italian,
  ),
  SuggestedRepo(
    name: 'Italian providers repository',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/Gian-Fr/ItalianProvider/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.italian,
  ),
  SuggestedRepo(
    name: 'German providers repository',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/Bnyro/GermanProviders/refs/heads/master/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.german,
  ),
  SuggestedRepo(
    name: 'CakesTwix Providers Repository',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/CakesTwix/cloudstream-extensions-uk/master/repo.json',
    nsfw: SuggestedRepoNsfw.mixed,
    group: SuggestedRepoGroup.ukrainian,
  ),
  SuggestedRepo(
    name: 'BigBullApp',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/F0Rextasy/bigbullapp-cs/master/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.turkish,
  ),
  SuggestedRepo(
    name: 'AnimesFHD',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/animesfhd/cloudstream-extensions/main/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.portuguese,
  ),
  SuggestedRepo(
    name: 'saimuel repo',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/saimuelbr/saimuelrepo/refs/heads/main/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.portuguese,
  ),
  SuggestedRepo(
    name: 'Storm-ext (redblacker8)',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/redblacker8/storm-ext/refs/heads/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.spanish,
  ),
  SuggestedRepo(
    name: 'Desi Extensions',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/Faisal0786/Desi/main/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.hindi,
  ),
  SuggestedRepo(
    name: 'Indflix',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/dipender98/Indflix/main/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.hindi,
  ),
  SuggestedRepo(
    name: 'Megix Repo',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/SaurabhKaperwan/CSX/builds/CS.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.hindi,
  ),
  SuggestedRepo(
    name: 'NetMirror',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/Sushan64/NetMirror-Extension/refs/heads/builds/Netflix.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.hindi,
  ),
  SuggestedRepo(
    name: 'Mamun015 BDIX Repository',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/Mamun015/mamun015-cloudstream-bdix/master/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.bengali,
  ),
  SuggestedRepo(
    name: 'Redowan\'s BDIX repository',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/redowan99/Redowan-CloudStream/master/repo.json',
    nsfw: SuggestedRepoNsfw.mixed,
    group: SuggestedRepoGroup.bengali,
  ),
  SuggestedRepo(
    name: 'North',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/sealinwater/north/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.nordic,
  ),
  // Vietnamese (ronde 48 re-verification): repo.json 200 and its
  // plugins.json parses with 7 plugins, none NSFW-flagged; the
  // plugins declare no language, so the group rests on the repo's
  // own name and the class stays unverified.
  SuggestedRepo(
    name: 'Vietnamese Extension',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://gitlab.com/tearrs/cloudstream-vietnamese/-/raw/main/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.vietnamese,
  ),
  SuggestedRepo(
    name: 'AllForU',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/RVRBEAST76/allforu-repo/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.general,
  ),
  SuggestedRepo(
    name: 'Cinephile',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/rockhero1234/cinephile/refs/heads/builds/repo.json',
    nsfw: SuggestedRepoNsfw.mixed,
    group: SuggestedRepoGroup.general,
  ),
  SuggestedRepo(
    name: 'Cloudstream providers repository',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.general,
  ),
  SuggestedRepo(
    name: 'CNC Repo',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/NivinCNC/CNCVerse-Cloud-Stream-Extension/refs/heads/builds/CNC.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.general,
  ),
  SuggestedRepo(
    name: 'cs-karma',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/Kraptor123/cs-Karma/refs/heads/master/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.general,
  ),
  // Eclipsia (ronde 48 re-verification): repo.json 200 after the
  // ronde-46 403, plugin list parses with 5 English plugins, none
  // NSFW-flagged; general group, unverified.
  SuggestedRepo(
    name: 'Eclipsia',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://cs.eclipsia.dpdns.org/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.general,
  ),
  SuggestedRepo(
    name: 'FLUMMOX Repo',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/FlummoxGamer/FLUMMOX-Repo/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.general,
  ),
  SuggestedRepo(
    name: 'Luna712\'s CloudStream extensions',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/Luna712/Luna712-CloudStream-Extensions/master/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.general,
  ),
  SuggestedRepo(
    name: 'Phisher Repo',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/phisher98/cloudstream-extensions-phisher/refs/heads/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.general,
  ),
  SuggestedRepo(
    name: 'PlavioHD',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/kotlinsyd/plaviohd/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.general,
  ),
  SuggestedRepo(
    name: 'raghav repo',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/KSHITIJ8473/raghav/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.general,
  ),
  SuggestedRepo(
    name: 'Reflex Repo',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/Reflex755/ReflexRepo/refs/heads/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.general,
  ),
  SuggestedRepo(
    name: 'Aniyomi Compat',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/CranberrySoup/AniyomiCompatExtension/master/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.special,
  ),
  SuggestedRepo(
    name: 'Ayu CloudStream Games',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/errorcode26/Ayu-CloudStream-Games/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.special,
  ),
  SuggestedRepo(
    name: 'Mega repository',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/self-similarity/MegaRepo/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.special,
  ),
  SuggestedRepo(
    name: 'SkillShare-Repo',
    format: SuggestedRepoFormat.cloudstream,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/techtanic/SkillShare-Repo/builds/repo.json',
    nsfw: SuggestedRepoNsfw.unverified,
    group: SuggestedRepoGroup.special,
  ),
  // Stremio addons (ronde 47), Indonesia first, then by function.
  // Manifests verified live 13 Dec 2026 by fetching manifest.json
  // only — no catalogue/meta/stream/subtitle was fetched and no addon
  // content was exercised, so inclusion proves the manifest shape,
  // not that content plays on device. Cinemeta is absent on purpose:
  // it already ships as the built-in metadata addon. Addons that
  // answered 502, declared configurationRequired, were seasonal/
  // niche/region-only, aggregated torrent/debrid sources, declared
  // adult, or duplicated Cinemeta are absent (ronde report lists
  // them). Every entry is unverified: no NSFW toggle covers Stremio.
  // PencariMovie: catalog/meta/stream/subtitles, 64 catalogues
  // including Indonesia (movie+series); adult/p2p declared false,
  // configurable optional.
  SuggestedRepo(
    name: 'PencariMovie',
    format: SuggestedRepoFormat.stremio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://stream1.pencarimovie.com/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
    manifestId: 'org.pencarimovie.addon.server',
    stremioFunction: SuggestedStremioFunction.stream,
    configurable: true,
    configurationRequired: false,
    p2p: false,
    adult: false,
  ),
  // Muvibox: catalog/meta/stream/subtitles, 19 catalogues including
  // Indonesian (movie+series). No behaviorHints declared (adult/p2p
  // undeclared, not false); the freemium id and PRO upsell in its
  // description badge the tile.
  SuggestedRepo(
    name: 'Muvibox',
    format: SuggestedRepoFormat.stremio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://muvibox.znzcloud.my.id/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
    manifestId: 'net.muvibox.freemium',
    stremioFunction: SuggestedStremioFunction.stream,
    freemium: true,
  ),
  // OpenSubtitles v3: subtitles for tt ids, no configuration; the
  // only subtitle candidate whose manifest required none.
  SuggestedRepo(
    name: 'OpenSubtitles v3',
    format: SuggestedRepoFormat.stremio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://opensubtitles-v3.strem.io/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
    manifestId: 'org.stremio.opensubtitlesv3',
    stremioFunction: SuggestedStremioFunction.subtitles,
  ),
  // The Movie Database Addon: catalog/meta over tmdb: ids, 12
  // catalogues; configurable optional (e.g. language), not required.
  SuggestedRepo(
    name: 'The Movie Database Addon',
    format: SuggestedRepoFormat.stremio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://94c8cb9f702d-tmdb-addon.baby-beamup.club/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
    manifestId: 'tmdb-addon',
    stremioFunction: SuggestedStremioFunction.meta,
    configurable: true,
    configurationRequired: false,
  ),
  // Anime Kitsu: anime catalog/meta/subtitles over kitsu/mal/anilist/
  // anidb ids, 6 catalogues, no configuration.
  SuggestedRepo(
    name: 'Anime Kitsu',
    format: SuggestedRepoFormat.stremio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://anime-kitsu.strem.fun/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
    manifestId: 'community.anime.kitsu',
    stremioFunction: SuggestedStremioFunction.catalog,
  ),
  // Archive.org: stream only, public-domain films for tt ids.
  // Stream kind unproven (manifest only); p2p/adult undeclared.
  SuggestedRepo(
    name: 'Archive.org',
    format: SuggestedRepoFormat.stremio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://dev.nebulawp.org/stremio/archive.org-addon/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
    manifestId: 'org.archive.clean',
    stremioFunction: SuggestedStremioFunction.stream,
  ),
  // Streaming Catalogs: per-platform catalogues (Netflix/HBO Max/
  // Disney+/Prime Video/Apple TV+, movie+series) over tt ids;
  // configurable optional (choose services).
  SuggestedRepo(
    name: 'Streaming Catalogs',
    format: SuggestedRepoFormat.stremio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://7a82163c306e-stremio-netflix-catalog-addon.baby-beamup.club/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
    manifestId: 'pw.ers.netflix-catalog',
    stremioFunction: SuggestedStremioFunction.catalog,
    configurable: true,
  ),
  // NoTorrent: catalog/stream. The no-torrent claim is the name
  // only; p2p/adult are undeclared in its manifest.
  SuggestedRepo(
    name: 'NoTorrent',
    format: SuggestedRepoFormat.stremio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://addon.notorrent2.workers.dev/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
    manifestId: 'com.notorrent.addon',
    stremioFunction: SuggestedStremioFunction.stream,
  ),
  // Nuvio plugin repos (ronde 49): all six from the owner's
  // documentation, manifests verified live 13 Dec 2026 by
  // fetching manifest.json only — no scraper JS was downloaded
  // or executed, so inclusion proves the manifest shape, not
  // that streams play on device. Names are the manifest names
  // verbatim. Every entry is unverified: Nuvio manifests carry
  // no NSFW flag, and no repo/plugin name was explicitly adult.
  // Gowaru's Repo 1.2.4: 38 scrapers (36 enabled), en/fr/ja.
  SuggestedRepo(
    name: "Gowaru's Repo",
    format: SuggestedRepoFormat.nuvio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/Gowaru/gowaru-nuvio-providers/refs/heads/main/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // Kamirama 0.1.27: 29 scrapers, all enabled.
  SuggestedRepo(
    name: 'Kamirama',
    format: SuggestedRepoFormat.nuvio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/kaminarizz/Kamirama-Plugin/main/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // Latino Providers 2.0.0: 10 scrapers, Spanish.
  SuggestedRepo(
    name: 'Latino Providers',
    format: SuggestedRepoFormat.nuvio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/KennethJYS/Nuvio-Providers-Latino/refs/heads/main/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // MoOnCrOwN-NUVİO 0.4: 18 scrapers (17 enabled); one entry
  // mixes addon fields and omits supportedTypes — the parser
  // tolerates it per-entry.
  SuggestedRepo(
    name: 'MoOnCrOwN-NUVİO',
    format: SuggestedRepoFormat.nuvio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/mooncrown04/nuviotr/refs/heads/main/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // Turkish Nuvio 1.21.0: 4 scrapers, Turkish.
  SuggestedRepo(
    name: 'Turkish Nuvio',
    format: SuggestedRepoFormat.nuvio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/fmustafayaman/turkish-nuvio/main/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // Wekmed Turkish Repo 1.0.0: 16 scrapers, Turkish.
  SuggestedRepo(
    name: 'Wekmed Turkish Repo',
    format: SuggestedRepoFormat.nuvio,
    kind: SuggestedRepoKind.streaming,
    url: 'https://raw.githubusercontent.com/Wekmed/nuvio/refs/heads/main/manifest.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // Seanime marketplaces (ronde 51): four of the owner's six
  // documented URLs, indexes verified live 13 Dec 2026 by
  // fetching the index only — no manifest or payload was
  // downloaded or executed. 5rahim's marketplace lists zero
  // supported extensions (57 plugin + 11 custom-source) and
  // Carloss616's URL answers 404, so neither is suggested.
  // Bas1874: 300 entries, 150 supported (76 online-stream +
  // 74 manga, 91 TypeScript), explicitly adult extensions in
  // the subset — mixed.
  SuggestedRepo(
    name: 'Bas1874 Seanime Marketplace',
    format: SuggestedRepoFormat.seanime,
    kind: SuggestedRepoKind.animeManga,
    url: 'https://raw.githubusercontent.com/Bas1874/Seanime-Marketplace/main/Marketplace/Main.json',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  // Seanime-contributions: 60 entries, 47 supported
  // (20 online-stream + 27 manga), nsfw-tagged entries in the
  // subset — mixed.
  SuggestedRepo(
    name: 'Seanime Providers (community)',
    format: SuggestedRepoFormat.seanime,
    kind: SuggestedRepoKind.animeManga,
    url: 'https://raw.githubusercontent.com/Seanime-contributions/Seanime-Providers/main/marketplace/main.json',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  // ASleepyDrink: 132 entries, 52 supported (21 online-stream
  // + 31 manga), explicitly adult extensions in the subset —
  // mixed.
  SuggestedRepo(
    name: 'ASleepyDrink Seanime Stuff',
    format: SuggestedRepoFormat.seanime,
    kind: SuggestedRepoKind.animeManga,
    url: 'https://raw.githubusercontent.com/ASleepyDrink/Seanime-Stuff/refs/heads/main/marketplace.json',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  // Jhoorodre: 29 entries, 24 supported (12 + 12, mostly
  // pt-BR), no adult signal in the index — unverified, not
  // clean: Seanime has no standard 18+ flag to prove it by.
  SuggestedRepo(
    name: 'Jhoorodre Seanime Providers',
    format: SuggestedRepoFormat.seanime,
    kind: SuggestedRepoKind.animeManga,
    url: 'https://raw.githubusercontent.com/Jhoorodre/seanime-provider/master/marketplace.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // Shosetsu repositories (ronde 56): three of the owner's
  // five documented URLs, indexes verified live 14 Dec 2026
  // by fetching index.json only — no extension or library
  // Lua was downloaded or executed. The suhan-paradkar repo
  // lists 8 scripts whose md5 is empty for every entry, so
  // integrity is unverifiable there and it stays manual-only;
  // the GitLab dev repo's index fetch failed mid-body and its
  // mirror below is NOT claimed equivalent to it.
  // Universe mirror: 60 scripts, 11 libraries.
  SuggestedRepo(
    name: 'Shosetsu Universe',
    format: SuggestedRepoFormat.shosetsu,
    kind: SuggestedRepoKind.novel,
    url: 'https://repo.shosetsu.app/universe/',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // jobobby04: 12 scripts, 2 libraries.
  SuggestedRepo(
    name: 'jobobby04 Shosetsu Extensions',
    format: SuggestedRepoFormat.shosetsu,
    kind: SuggestedRepoKind.novel,
    url: 'https://jobobby04.github.io/ShosetsuExtensions/master/',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // capthehacker99: 54 scripts, 3 libraries, libVer up to
  // 1.1.0.
  SuggestedRepo(
    name: 'capthehacker99 ShosetLazy Extensions',
    format: SuggestedRepoFormat.shosetsu,
    kind: SuggestedRepoKind.novel,
    url: 'https://raw.githubusercontent.com/capthehacker99/ShosetLazyExtensions/master/',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // Hayase torrent indexes (ronde 58): four of the owner's five
  // exten.pages.dev indexes. The NZB index is absent on purpose
  // (no Usenet client); the adult index is mixed-class and its
  // tile hides while the 18+ toggle is off.
  SuggestedRepo(
    name: 'Hayase Extensions (sub)',
    format: SuggestedRepoFormat.hayase,
    kind: SuggestedRepoKind.anime,
    url: 'https://exten.pages.dev/index.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  SuggestedRepo(
    name: 'Hayase Extensions (dub)',
    format: SuggestedRepoFormat.hayase,
    kind: SuggestedRepoKind.anime,
    url: 'https://exten.pages.dev/dub/index.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  SuggestedRepo(
    name: 'Hayase Extensions (multi-sub)',
    format: SuggestedRepoFormat.hayase,
    kind: SuggestedRepoKind.anime,
    url: 'https://exten.pages.dev/multi/index.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  SuggestedRepo(
    name: 'Hayase Extensions (18+)',
    format: SuggestedRepoFormat.hayase,
    kind: SuggestedRepoKind.anime,
    url: 'https://exten.pages.dev/hentai/index.json',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  // Echo music extensions (ronde 59): the owner's all-in-one
  // index, verified live 2026-12-15 (33 entries: 23 music,
  // 6 lyrics, 3 tracker, 1 misc; only music is offered).
  SuggestedRepo(
    name: 'Echo Extensions',
    format: SuggestedRepoFormat.echo,
    kind: SuggestedRepoKind.music,
    url:
        'https://raw.githubusercontent.com/itsmechinmoy/echo-extensions/main/echo_extensions.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
];

/// Suggestions for one format, optionally narrowed to one catalogue kind
/// (the Mangayomi add flow is per-type).
///
/// A Stremio entry declaring `adult: true` or
/// `configurationRequired: true` is filtered out here as a second
/// gate behind curation: no NSFW toggle covers Stremio, and a
/// configuration-required addon's working URL is a personal secret,
/// so neither may ever render as a one-tap suggestion.
List<SuggestedRepo> suggestedReposFor(
  SuggestedRepoFormat format, {
  SuggestedRepoKind? kind,
  List<SuggestedRepo> repos = kSuggestedRepos,
}) => [
  for (final repo in repos)
    if (repo.format == format &&
        (kind == null || repo.kind == kind) &&
        repo.adult != true &&
        repo.configurationRequired != true)
      repo,
];

/// Comparison key for "already added": mirror spellings canonicalise
/// first; Aniyomi/Mihon repos then compare by normalised base directory,
/// so a manually pasted `.../index.min.json` (or `index.json`/`index.pb`,
/// trailing slash) URL still matches the suggested base. Every other
/// format compares the canonical URL without a trailing slash.
String suggestedRepoUrlKey(SuggestedRepoFormat format, String url) {
  if (format == SuggestedRepoFormat.stremio) {
    // The manual install normalisation with the scheme forced to
    // https, so http/https/stremio:// spellings, a trailing
    // /manifest.json, slashes, and fragments key alike — while a
    // different host (mirror/www included), configuration segment,
    // path capitalisation, query, or non-default port stays a
    // different addon. No CDN-mirror mapping: that equivalence is
    // not claimed for Stremio hosts. This key is for data uniqueness
    // only; the tile compares urlDigests, never a stored URL.
    try {
      return normalizeStremioAddonUrl(url, allowHttp: true)
          .replace(scheme: 'https')
          .toString();
    } on StremioInstallException {
      return url.trim();
    }
  }
  if (format == SuggestedRepoFormat.cloudstream) {
    return cloudStreamRepoUrlKey(url);
  }
  if (format == SuggestedRepoFormat.nuvio) {
    return nuvioRepoUrlKey(url);
  }
  if (format == SuggestedRepoFormat.seanime) {
    return seanimeRepoUrlKey(url);
  }
  if (format == SuggestedRepoFormat.shosetsu) {
    return shosetsuRepoUrlKey(url);
  }
  if (format == SuggestedRepoFormat.hayase) {
    return hayaseRepoUrlKey(url);
  }
  if (format == SuggestedRepoFormat.echo) {
    return echoRepoUrlKey(url);
  }
  final canonical = canonicalRepoUrl(url);
  if (format == SuggestedRepoFormat.aniyomi ||
      format == SuggestedRepoFormat.mihon ||
      format == SuggestedRepoFormat.tsundoku ||
      format == SuggestedRepoFormat.kotatsu ||
      format == SuggestedRepoFormat.ireader) {
    // Ronde 54: the official IReader base spells the branch as
    // refs/heads/repov2; mirror spellings drop that segment.
    return AniyomiRepo.normalizeBase(
      canonical,
    ).replaceFirst('/refs/heads/', '/');
  }
  var key = canonical;
  while (key.endsWith('/')) {
    key = key.substring(0, key.length - 1);
  }
  return key;
}

/// Comparison key for CloudStream repositories, so every spelling of
/// the same repo.json compares equal — in the suggestion tile AND in
/// the manager's add path, which must agree or a variant spelling
/// stored by another profile (or by a mega-repo plugin) duplicates
/// the catalogue on tap:
///
/// * the paste wrappers `cloudstreamrepo://` / `https://cs.repo/?`
///   (via [normalizeCsRepoUrl], the same normalisation addRepo runs);
/// * CDN mirrors and `github.com/<owner>/<repo>/raw/...`
///   (via [canonicalRepoUrl]);
/// * `/refs/heads/<branch>/` vs the short `/<branch>/` GitHub raw
///   spelling (13 of the documented URLs use the long form);
/// * `http://` vs `https://`, host/owner/repo capitalisation, a
///   trailing slash, and query/fragment cache-busters;
/// * GitLab `/-/raw/` vs `/raw/` and Codeberg `raw/branch/` vs
///   `media/branch/` on the same host;
/// * one proven cross-forge mirror: the CakesTwix Codeberg repo.json
///   serves the identical pluginLists URL as the documented GitHub
///   one (verified by fetch, ronde 46), so the two spellings are the
///   same repository. No other cross-host equivalence is claimed.
String cloudStreamRepoUrlKey(String url) {
  final normalized = normalizeCsRepoUrl(url);
  final canonical = canonicalRepoUrl(normalized);
  final uri = Uri.tryParse(canonical);
  if (uri == null || uri.host.isEmpty) return canonical;
  final host = uri.host.toLowerCase();
  var segs = List<String>.of(uri.pathSegments);
  // Drop empty segments (leading/trailing/double slashes).
  segs.removeWhere((seg) => seg.isEmpty);
  if (host == 'codeberg.org' &&
      segs.length >= 2 &&
      segs[0].toLowerCase() == 'cakestwix' &&
      segs[1].toLowerCase() == 'cloudstream-extensions-uk') {
    return 'https://raw.githubusercontent.com/cakestwix/'
        'cloudstream-extensions-uk/master/repo.json';
  }
  if (host == 'raw.githubusercontent.com' && segs.length >= 3) {
    // Owner/repo are case-insensitive on GitHub; branch and path are not.
    segs[0] = segs[0].toLowerCase();
    segs[1] = segs[1].toLowerCase();
    if (segs.length >= 5 && segs[2] == 'refs' && segs[3] == 'heads') {
      segs.removeRange(2, 4);
    }
  } else if (host == 'github.com' && segs.length >= 2) {
    segs[0] = segs[0].toLowerCase();
    segs[1] = segs[1].toLowerCase();
  } else if (host == 'gitlab.com') {
    // <owner>/<repo>/-/raw/<branch>/<path> == <owner>/<repo>/raw/...
    final dash = segs.indexOf('-');
    if (dash >= 2 && dash + 1 < segs.length && segs[dash + 1] == 'raw') {
      segs.removeAt(dash);
    }
  } else if (host == 'codeberg.org' && segs.length >= 4) {
    // raw/branch/<branch>/<path> == media/branch/<branch>/<path>.
    if ((segs[2] == 'raw' || segs[2] == 'media') && segs[3] == 'branch') {
      segs[2] = 'raw';
    }
  }
  return 'https://$host/${segs.join('/')}';
}

/// Whether [repo] is already in the user's added list for its format, so
/// its tile can be marked Added instead of offering a duplicate. Callers
/// pass the ACTIVE profile's visible repos: a repo only another profile
/// added still offers Add, and tapping it claims it for this profile
/// through the normal add path without a second stored entry.
bool isSuggestedRepoAdded(
  SuggestedRepo repo,
  Iterable<String> addedUrlsForFormat,
) {
  final key = suggestedRepoUrlKey(repo.format, repo.url);
  return addedUrlsForFormat.any(
    (url) => suggestedRepoUrlKey(repo.format, url) == key,
  );
}

/// The stored spelling of the same repository as [url], if one is already
/// on the device — an exact match wins, otherwise the first stored URL
/// with the same [suggestedRepoUrlKey] (mirror CDN, index filename,
/// trailing slash). Null when this repo is not stored in any spelling.
String? equivalentStoredRepoUrl(
  SuggestedRepoFormat format,
  String url,
  Iterable<String> storedUrls,
) {
  final key = suggestedRepoUrlKey(format, url);
  String? equivalent;
  for (final stored in storedUrls) {
    if (stored == url) return stored;
    if (equivalent == null && suggestedRepoUrlKey(format, stored) == key) {
      equivalent = stored;
    }
  }
  return equivalent;
}

/// Add-repo persistence for the box-backed formats (Aniyomi/Mihon/
/// LNReader), equivalence-aware: when the same repository is already
/// stored in another spelling — typically added by another profile, so
/// the suggestion tile still offered Add — the stored spelling is
/// claimed for the active profile instead of storing a second entry for
/// the same catalogue. Exact-spelling behaviour is unchanged: already
/// visible is a no-op, stored-but-not-visible claims it, absent stores
/// [url] as given. Callers keep their locked-profile refusal.
Future<void> claimOrAddEquivalentRepoUrl({
  required SuggestedRepoFormat format,
  required String url,
  required Box<String> box,
  required ProfileSources? owners,
  required String namespace,
}) async {
  final stored = equivalentStoredRepoUrl(format, url, box.values);
  final existed = stored != null;
  final claimUrl = stored ?? url;
  if (existed &&
      (owners == null || owners.isVisible(namespace, claimUrl))) {
    return;
  }
  if (!existed) await box.add(url);
  await owners?.addOwner(namespace, claimUrl, alreadyOnDevice: existed);
}
