import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu_source_bridge/hutatsu_source_bridge.dart';

import '../aniyomi/aniyomi_extension_service.dart';
import '../di/injector.dart' show sl;
import '../profiles/profile_sources.dart';
import '../profiles/viewer_profile.dart';
import '../aniyomi/aniyomi_repo.dart';
import '../lnreader/lnreader_extension_service.dart';
import '../lnreader/lnreader_manager.dart';
import '../mangayomi/mangayomi_manager.dart';
import '../nuvio/nuvio_manager.dart';
import '../seanime/seanime_manager.dart';
import '../shosetsu/shosetsu_manager.dart';
import '../hayase/hayase_manager.dart';
import '../echo/echo_manager.dart';
import '../mihon/mihon_extension_service.dart';
import '../mihon/mihon_repo.dart';
import '../tsundoku/tsundoku_extension_service.dart';
import '../tsundoku/tsundoku_repo.dart';
import '../ireader/ireader_extension_service.dart';
import '../ireader/ireader_repo.dart';
import '../kotatsu/kotatsu_extension_service.dart';
import '../kotatsu/kotatsu_repo.dart';
import '../provider/cloudstream_provider.dart';
import '../provider/provider_registry.dart';
import '../provider/provider_repo_registry.dart';
import 'package:hutatsu/core/null_if_empty.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../logging/error_reporting.dart';

/// Codec that backs up and restores provider repos, installed providers, and
/// per-source settings.
///
/// Restore is union-only — existing repos and providers are never removed,
/// only missing ones are added.
///
/// Inject the dependencies so unit tests can supply fakes without any
/// Hive/network/platform involvement:
///   [_repos]   — JS provider repo registry
///   [_registry]— installed provider registry
///   [_cs]      — CloudStream manager (null on non-Android or in tests)
///   [_ani]     — Aniyomi extension service (null on non-Android or in tests)
///   [_fetchAniyomiIndex] — Aniyomi repo index fetcher (overridable in tests)
///   [_mihon]   — Mihon (manga) extension service (null on non-Android or in tests)
///   [_fetchMihonIndex] — Mihon repo index fetcher (overridable in tests)
///   [_lnr]     — LNReader (novel) extension service (null in tests that
///                don't need novel-source restore; safe on every platform)
class SourcesBackup {
  const SourcesBackup(
    this._repos,
    this._registry,
    this._cs, {
    AniyomiExtensionService? aniyomi,
    Future<List<AniyomiRepoEntry>> Function(RepoUrl repoBaseUrl)?
    fetchAniyomiIndex,
    MihonExtensionService? mihon,
    Future<List<AniyomiRepoEntry>> Function(RepoUrl repoBaseUrl)?
    fetchMihonIndex,
    TsundokuExtensionService? tsundoku,
    Future<List<AniyomiRepoEntry>> Function(RepoUrl repoBaseUrl)?
    fetchTsundokuIndex,
    IReaderExtensionService? ireader,
    Future<List<AniyomiRepoEntry>> Function(RepoUrl repoBaseUrl)?
    fetchIReaderIndex,
    KotatsuExtensionService? kotatsu,
    Future<List<KotatsuRepoEntry>> Function(RepoUrl repoBaseUrl)?
    fetchKotatsuIndex,
    LnReaderExtensionService? lnreader,
    MangayomiManager? mangayomi,
  }) : _ani = aniyomi,
       _fetchAniyomiIndex = fetchAniyomiIndex ?? AniyomiRepo.fetchIndex,
       _mihon = mihon,
       _fetchMihonIndex = fetchMihonIndex ?? MihonRepo.fetchIndex,
       _tsundoku = tsundoku,
       _fetchTsundokuIndex = fetchTsundokuIndex ?? TsundokuRepo.fetchIndex,
       _ireader = ireader,
       _fetchIReaderIndex = fetchIReaderIndex ?? IReaderRepo.fetchIndex,
       _kotatsu = kotatsu,
       _fetchKotatsuIndex = fetchKotatsuIndex ?? KotatsuRepo.fetchIndex,
       _lnr = lnreader,
       _mangayomi = mangayomi;

  final ProviderReposRegistry _repos;
  final ProviderRegistry _registry;

  /// Null on non-Android platforms or in tests that don't need CS restore.
  final CloudStreamManager? _cs;

  /// Null on non-Android platforms or in tests that don't need Aniyomi restore.
  final AniyomiExtensionService? _ani;

  final Future<List<AniyomiRepoEntry>> Function(RepoUrl repoBaseUrl)
  _fetchAniyomiIndex;

  /// Null on non-Android platforms or in tests that don't need Mihon restore.
  final MihonExtensionService? _mihon;

  final Future<List<AniyomiRepoEntry>> Function(RepoUrl repoBaseUrl)
  _fetchMihonIndex;

  final TsundokuExtensionService? _tsundoku;

  final Future<List<AniyomiRepoEntry>> Function(RepoUrl repoBaseUrl)
  _fetchTsundokuIndex;

  final IReaderExtensionService? _ireader;

  final Future<List<AniyomiRepoEntry>> Function(RepoUrl repoBaseUrl)
  _fetchIReaderIndex;

  final KotatsuExtensionService? _kotatsu;

  final Future<List<KotatsuRepoEntry>> Function(RepoUrl repoBaseUrl)
  _fetchKotatsuIndex;

  /// Null in tests that don't need LNReader restore.
  final LnReaderExtensionService? _lnr;

  final MangayomiManager? _mangayomi;

  static const String _psBoxName = 'provider_settings';

  // The Hive key under which CloudStreamManager persists its repo list.
  // Matches the private `_reposKey` constant in CloudStreamManager.
  static const String _csReposKey = 'repos';

  // The Hive box of tracked Aniyomi repo base URLs (Box<String>, list-style).
  // Matches `kAniyomiReposBoxName` in the sources UI.
  static const String _aniReposBoxName = 'aniyomi_repos';

  // The Hive box of tracked Mihon repo base URLs (Box<String>, list-style).
  // Matches `kMihonReposBoxName` in `lib/features/sources/mihon_repo_tab.dart`.
  // Hardcoded here rather than imported, same reason as `_aniReposBoxName`
  // above (avoids a core → features import).
  static const String _mihonReposBoxName = 'mihon_repos';
  static const String _tsundokuReposBoxName = 'tsundoku_repos';
  static const String _ireaderReposBoxName = 'ireader_repos';
  static const String _kotatsuReposBoxName = 'kotatsu_repos';

  // The Hive box of tracked LNReader (novel) repo index URLs (Box<String>,
  // list-style). Matches `kLnReaderReposBoxName` in
  // `lib/features/sources/lnreader_sources_screen.dart`. Hardcoded here
  // rather than imported, same reason as `_aniReposBoxName` above.
  static const String _lnrReposBoxName = 'lnreader_repos';

  // ── build ──────────────────────────────────────────────────────────────────

  /// Dumps current state into a serialisable [Map].
  ///
  /// Keys:
  /// - `jsRepoUrls` — list of JS provider repo manifest URLs.
  /// - `csRepoUrls` — list of CloudStream repo URLs (from the `cs_repos` box).
  /// - `csPlugins`  — installed CloudStream plugins as `{internalName, repoUrl}`.
  /// - `providers`  — every installed provider entry serialised via `toJson`.
  /// - `aniyomiRepoUrls` — tracked Aniyomi repo base URLs.
  /// - `aniyomiPkgs` — installed Aniyomi extension package names.
  /// - `mihonRepoUrls` — tracked Mihon (manga) repo base URLs.
  /// - `mihonPkgs` — installed Mihon extension package names.
  /// - `lnreaderRepoUrls` — tracked LNReader (novel) repo index URLs.
  /// - `lnreaderPkgs` — installed LNReader (novel) plugin ids.
  /// - `mangayomiRepoUrls` — tracked Mangayomi repository URLs.
  /// - `mangayomiSourceKeys` — installed Mangayomi source identities.
  /// - `nuvioRepos` — Nuvio plugin repositories as
  ///   `{url, enabledScrapers}`; scraper code is re-downloaded on
  ///   restore, never embedded in the backup.
  /// - `seanimeRepos` — Seanime marketplaces as
  ///   `{url, enabledExtensions}`; extension code re-downloads
  ///   on restore and userConfig values (possible cookies/
  ///   tokens) are never embedded.
  /// - `shosetsuRepos` — Shosetsu repositories as
  ///   `{url, enabledExtensions, enabledByProfile}`; extension
  ///   and library Lua re-download on restore and settings
  ///   values are never embedded.
  /// - `hayaseRepos` — Hayase indexes as
  ///   `{url, enabledExtensions, enabledByProfile}`; extension
  ///   code re-downloads on restore and P2P consent is never
  ///   embedded (it is per profile, per device).
  /// - `echoRepos` — Echo indexes as
  ///   `{url, enabledExtensions, enabledByProfile}`; extension
  ///   APKs re-download through the DEX gate on restore and
  ///   trust pins/settings are never embedded.
  /// - `settings`   — contents of the `provider_settings` Hive box, or `{}`.
  Map<String, dynamic> build() => {
    // The whole device, not one profile's view: the lists below say who has
    // what, and a profile with its own list needs its sources in here too.
    'jsRepoUrls': _repos.getAllRaw().map((r) => r.url).toList(),
    'csRepoUrls': _readCsRepoUrls(),
    'csPlugins': _installedCsPlugins(),
    'providers': _registry.getAllInstalled().map((e) => e.toJson()).toList(),
    'aniyomiRepoUrls': _readAniyomiRepoUrls(all: true),
    'aniyomiPkgs': _readAniyomiPkgs(all: true),
    'mihonRepoUrls': _readMihonRepoUrls(all: true),
    'mihonPkgs': _readMihonPkgs(all: true),
    // Tsundoku: repo URLs + package names only. Trust pins/hashes are
    // device-local and never enter a backup (ronde 52/53).
    'tsundokuRepoUrls': _readTsundokuRepoUrls(all: true),
    'tsundokuPkgs': _readTsundokuPkgs(all: true),
    // IReader: repo URLs + package names only, never pins (ronde 54).
    'ireaderRepoUrls': _readIReaderRepoUrls(all: true),
    'ireaderPkgs': _readIReaderPkgs(all: true),
    // Kotatsu: repo URLs + artifact keys only, never pins,
    // enabled sets or NSFW labels (ronde 57).
    'kotatsuRepoUrls': _readKotatsuRepoUrls(all: true),
    'kotatsuArtifacts': _readKotatsuArtifacts(all: true),
    'lnreaderRepoUrls': _readLnReaderRepoUrls(all: true),
    'lnreaderPkgs': _readLnReaderPkgs(all: true),
    'mangayomiRepoUrls':
        _mangayomi?.allRepositories.map((url) => url.toString()).toList() ??
        const <String>[],
    'mangayomiSourceKeys':
        _mangayomi?.allInstalled.map((item) => item.source.key).toList() ??
        const <String>[],
    'nuvioRepos': [
      if (sl.isRegistered<NuvioManager>())
        ...sl<NuvioManager>().backupEntries(),
    ],
    'seanimeRepos': [
      if (sl.isRegistered<SeanimeManager>())
        ...sl<SeanimeManager>().backupEntries(),
    ],
    'shosetsuRepos': [
      if (sl.isRegistered<ShosetsuManager>())
        ...sl<ShosetsuManager>().backupEntries(),
    ],
    'hayaseRepos': [
      if (sl.isRegistered<HayaseManager>())
        ...sl<HayaseManager>().backupEntries(),
    ],
    'echoRepos': [
      if (sl.isRegistered<EchoManager>())
        ...sl<EchoManager>().backupEntries(),
    ],
    'settings': _readProviderSettings(),
    // Which profiles keep their own list, and who owns what. Ids only.
    if (sl.isRegistered<ProfileSources>())
      'profileSources': sl<ProfileSources>().exportLists(),
  };

  // ── merge ──────────────────────────────────────────────────────────────────

  /// Restores from [data] using union semantics — never removes anything.
  ///
  /// Each item is wrapped in an independent try/catch so one broken entry
  /// does not abort the rest. Returns a list of human-readable failure
  /// strings (empty on full success).
  Future<List<String>> merge(Map<String, dynamic> data) async {
    // Restoring adds sources to the active profile's list. A profile on the main
    // profile's list has none of its own — it would change the main profile's.
    final profiles = sl.isRegistered<ProfileSources>()
        ? sl<ProfileSources>()
        : null;
    if (profiles != null && profiles.isLocked) {
      return [SourcesLockedException.message];
    }
    final lists = data['profileSources'];
    if (profiles == null || lists is! Map) {
      // An older backup, with no per-profile lists: what it holds goes to the
      // active profile, as it always did.
      return _mergeSources(data);
    }
    // A newer backup carries every profile's lists. Install the sources without
    // handing them to whoever is restoring, then apply the lists themselves.
    final failures = await profiles.restoring(() => _mergeSources(data));
    try {
      // AY23: foreign profile records are counted and quarantined,
      // never silently unioned; the count reaches the user so
      // activation stays an explicit (pin re-verified) choice.
      final known = sl.isRegistered<ViewerProfileStore>()
          ? {
              for (final profile in sl<ViewerProfileStore>().profiles)
                profile.id.value,
            }
          : null;
      final report = await profiles.importLists(
        lists,
        knownProfileIds: known,
      );
      if (report.hasForeign) {
        failures.add(
          'Profile source lists: ${report.foreignRecords} record(s) '
          'for ${report.foreignProfileIds.length} foreign profile(s) '
          'skipped',
        );
      }
    } catch (_) {
      failures.add('Profile source lists');
    }
    return failures;
  }

  Future<List<String>> _mergeSources(Map<String, dynamic> data) async {
    final failures = <String>[];

    // JS provider repos -------------------------------------------------------
    final jsRepoUrls =
        (data['jsRepoUrls'] as List?)?.cast<String>() ?? const <String>[];
    final existingJsUrls = _repos.getAll().map((r) => r.url).toSet();
    for (final url in jsRepoUrls) {
      if (existingJsUrls.contains(url)) continue; // already present — skip
      try {
        await _repos.fetchAndCache(WebUrl(url));
      } catch (_) {
        failures.add('Provider repo: $url');
      }
    }

    // CloudStream repos -------------------------------------------------------
    final csRepoUrls =
        (data['csRepoUrls'] as List?)?.cast<String>() ?? const <String>[];
    for (final url in csRepoUrls) {
      if (_cs == null) continue; // non-Android or test with null _cs — skip
      if (_cs.hasRepo(WebUrl(url))) continue; // already added — skip
      try {
        await _cs.addRepo(WebUrl(url));
      } catch (_) {
        failures.add('CloudStream repo: $url');
      }
    }

    // CloudStream plugins (after repos, so the catalogs exist) ----------------
    final csPlugins = (data['csPlugins'] as List?) ?? const [];
    for (final raw in csPlugins) {
      if (_cs == null) break;
      if (raw is! Map) continue;
      final internalName = (raw['internalName'] ?? '').toString();
      final repoUrl = (raw['repoUrl'] ?? '').toString();
      if (internalName.isEmpty) continue;
      if (_cs.isPluginInstalled(
        internalName,
        repoUrl: RepoUrl.fromNullable(repoUrl.nullIfEmpty),
      )) {
        continue; // already installed — skip
      }
      try {
        // Find the plugin's meta in its repo's catalog, then install it.
        final group = _cs.repoGroups.firstWhere((g) => g.url == repoUrl);
        final meta = group.catalog.firstWhere(
          (m) => m.internalName == internalName,
        );
        await _cs.installPlugin(meta, repoUrl: RepoUrl(repoUrl));
      } catch (_) {
        failures.add('CloudStream plugin: $internalName');
      }
    }

    // Aniyomi repos (union into the Box<String> list) --------------------------
    final aniRepoUrls =
        (data['aniyomiRepoUrls'] as List?)?.cast<String>() ?? const <String>[];
    if (aniRepoUrls.isNotEmpty) {
      try {
        final box = Hive.isBoxOpen(_aniReposBoxName)
            ? Hive.box<String>(_aniReposBoxName)
            : await openBoxSafely<String>(_aniReposBoxName);
        for (final url in aniRepoUrls) {
          if (box.values.contains(url)) continue;
          await box.add(url);
        }
      } catch (_) {
        failures.add('Aniyomi repos');
      }
    }

    // Aniyomi extensions (re-download from any tracked repo's index) -----------
    final aniPkgs =
        (data['aniyomiPkgs'] as List?)?.cast<String>() ?? const <String>[];
    if (aniPkgs.isNotEmpty && _ani != null) {
      // installFromRepo persists pkg → apk path only when this box is open.
      if (!Hive.isBoxOpen(AniyomiExtensionService.installedBoxName)) {
        try {
          await openBoxSafely<dynamic>(
            AniyomiExtensionService.installedBoxName,
          );
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in openBoxSafely', context: 'sources-backup'); }
      }
      final installedPkgs = _readAniyomiPkgs().toSet();
      final missing = aniPkgs.where((p) => !installedPkgs.contains(p)).toList();
      if (missing.isNotEmpty) {
        // Fetch each tracked repo's index once, then look pkgs up locally.
        final repoUrls = <String>{
          ...aniRepoUrls,
          if (Hive.isBoxOpen(_aniReposBoxName))
            ...Hive.box<String>(_aniReposBoxName).values,
        };
        final entriesByPkg = <String, AniyomiRepoEntry>{};
        for (final url in repoUrls) {
          try {
            for (final e in await _fetchAniyomiIndex(RepoUrl(url))) {
              entriesByPkg.putIfAbsent(e.pkg, () => e);
            }
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _fetchAniyomiIndex', context: 'sources-backup'); } // fetchIndex never throws, but stay defensive
        }
        for (final pkg in missing) {
          final entry = entriesByPkg[pkg];
          if (entry == null) {
            failures.add('Aniyomi extension: $pkg');
            continue;
          }
          // Ronde 52: installFromRepo can throw DexTrustRefused; a
          // restored extension without index proof is NOT silently
          // trusted — it is recorded as a failure to verify manually.
          try {
            final providers = await _ani.installFromRepo(entry);
            if (providers.isEmpty) {
              failures.add('Aniyomi extension: ${entry.name}');
            }
          } catch (_) {
            failures.add('Aniyomi extension: ${entry.name}');
          }
        }
      }
    }

    // Mihon repos (union into the Box<String> list) ---------------------------
    final mihonRepoUrls =
        (data['mihonRepoUrls'] as List?)?.cast<String>() ?? const <String>[];
    if (mihonRepoUrls.isNotEmpty) {
      try {
        final box = Hive.isBoxOpen(_mihonReposBoxName)
            ? Hive.box<String>(_mihonReposBoxName)
            : await openBoxSafely<String>(_mihonReposBoxName);
        for (final url in mihonRepoUrls) {
          if (box.values.contains(url)) continue;
          await box.add(url);
        }
      } catch (_) {
        failures.add('Mihon repos');
      }
    }

    // Mihon extensions (re-download from any tracked repo's index) ------------
    final mihonPkgs =
        (data['mihonPkgs'] as List?)?.cast<String>() ?? const <String>[];
    if (mihonPkgs.isNotEmpty && _mihon != null) {
      // installFromRepo persists pkg → apk path only when this box is open.
      if (!Hive.isBoxOpen(MihonExtensionService.installedBoxName)) {
        try {
          await openBoxSafely<dynamic>(MihonExtensionService.installedBoxName);
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in openBoxSafely', context: 'sources-backup'); }
      }
      final installedPkgs = _readMihonPkgs().toSet();
      final missing = mihonPkgs
          .where((p) => !installedPkgs.contains(p))
          .toList();
      if (missing.isNotEmpty) {
        // Fetch each tracked repo's index once, then look pkgs up locally.
        final repoUrls = <String>{
          ...mihonRepoUrls,
          if (Hive.isBoxOpen(_mihonReposBoxName))
            ...Hive.box<String>(_mihonReposBoxName).values,
        };
        final entriesByPkg = <String, AniyomiRepoEntry>{};
        for (final url in repoUrls) {
          try {
            for (final e in await _fetchMihonIndex(RepoUrl(url))) {
              entriesByPkg.putIfAbsent(e.pkg, () => e);
            }
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _fetchMihonIndex', context: 'sources-backup'); } // fetchIndex never throws, but stay defensive
        }
        for (final pkg in missing) {
          final entry = entriesByPkg[pkg];
          if (entry == null) {
            failures.add('Mihon extension: $pkg');
            continue;
          }
          try {
            final providers = await _mihon.installFromRepo(entry);
            if (providers.isEmpty) {
              failures.add('Mihon extension: ${entry.name}');
            }
          } catch (_) {
            failures.add('Mihon extension: ${entry.name}');
          }
        }
      }
    }

    // Tsundoku repos + extensions (ronde 53). Restore installs with
    // NO confirm callback: indexVerified entries pass silently, TOFU
    // entries are refused by the gate and recorded as failures for
    // manual verification — trust is never imported from a backup.
    final tsundokuRepoUrls =
        (data['tsundokuRepoUrls'] as List?)?.cast<String>() ??
        const <String>[];
    if (tsundokuRepoUrls.isNotEmpty) {
      try {
        final box = Hive.isBoxOpen(_tsundokuReposBoxName)
            ? Hive.box<String>(_tsundokuReposBoxName)
            : await openBoxSafely<String>(_tsundokuReposBoxName);
        for (final url in tsundokuRepoUrls) {
          if (box.values.contains(url)) continue;
          await box.add(url);
        }
      } catch (_) {
        failures.add('Tsundoku repos');
      }
    }
    final tsundokuPkgs =
        (data['tsundokuPkgs'] as List?)?.cast<String>() ?? const <String>[];
    if (tsundokuPkgs.isNotEmpty && _tsundoku != null) {
      if (!Hive.isBoxOpen(TsundokuExtensionService.installedBoxName)) {
        try {
          await openBoxSafely<dynamic>(
            TsundokuExtensionService.installedBoxName,
          );
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in openBoxSafely', context: 'sources-backup'); }
      }
      final installedPkgs = _readTsundokuPkgs().toSet();
      final missing = tsundokuPkgs
          .where((p) => !installedPkgs.contains(p))
          .toList();
      if (missing.isNotEmpty) {
        final repoUrls = <String>{
          ...tsundokuRepoUrls,
          if (Hive.isBoxOpen(_tsundokuReposBoxName))
            ...Hive.box<String>(_tsundokuReposBoxName).values,
        };
        final entriesByPkg = <String, AniyomiRepoEntry>{};
        for (final url in repoUrls) {
          try {
            for (final e in await _fetchTsundokuIndex(RepoUrl(url))) {
              entriesByPkg.putIfAbsent(e.pkg, () => e);
            }
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _fetchTsundokuIndex', context: 'sources-backup'); }
        }
        for (final pkg in missing) {
          final entry = entriesByPkg[pkg];
          if (entry == null) {
            failures.add('Tsundoku extension: $pkg');
            continue;
          }
          try {
            final providers = await _tsundoku.installFromRepo(entry);
            if (providers.isEmpty) {
              failures.add('Tsundoku extension: ${entry.name}');
            }
          } catch (_) {
            failures.add('Tsundoku extension: ${entry.name}');
          }
        }
      }
    }

    // IReader repos + extensions (ronde 54). Restore installs with
    // NO confirm callback: indexVerified entries pass silently, TOFU
    // entries are refused by the gate and recorded as failures for
    // manual verification — trust is never imported from a backup.
    final ireaderRepoUrls =
        (data['ireaderRepoUrls'] as List?)?.cast<String>() ??
        const <String>[];
    if (ireaderRepoUrls.isNotEmpty) {
      try {
        final box = Hive.isBoxOpen(_ireaderReposBoxName)
            ? Hive.box<String>(_ireaderReposBoxName)
            : await openBoxSafely<String>(_ireaderReposBoxName);
        for (final url in ireaderRepoUrls) {
          if (box.values.contains(url)) continue;
          await box.add(url);
        }
      } catch (_) {
        failures.add('IReader repos');
      }
    }
    final ireaderPkgs =
        (data['ireaderPkgs'] as List?)?.cast<String>() ?? const <String>[];
    if (ireaderPkgs.isNotEmpty && _ireader != null) {
      if (!Hive.isBoxOpen(IReaderExtensionService.installedBoxName)) {
        try {
          await openBoxSafely<dynamic>(
            IReaderExtensionService.installedBoxName,
          );
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in openBoxSafely', context: 'sources-backup'); }
      }
      final installedPkgs = _readIReaderPkgs().toSet();
      final missing = ireaderPkgs
          .where((p) => !installedPkgs.contains(p))
          .toList();
      if (missing.isNotEmpty) {
        final repoUrls = <String>{
          ...ireaderRepoUrls,
          if (Hive.isBoxOpen(_ireaderReposBoxName))
            ...Hive.box<String>(_ireaderReposBoxName).values,
        };
        final entriesByPkg = <String, AniyomiRepoEntry>{};
        for (final url in repoUrls) {
          try {
            for (final e in await _fetchIReaderIndex(RepoUrl(url))) {
              entriesByPkg.putIfAbsent(e.pkg, () => e);
            }
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _fetchIReaderIndex', context: 'sources-backup'); }
        }
        for (final pkg in missing) {
          final entry = entriesByPkg[pkg];
          if (entry == null) {
            failures.add('IReader extension: $pkg');
            continue;
          }
          try {
            final providers = await _ireader.installFromRepo(entry);
            if (providers.isEmpty) {
              failures.add('IReader extension: ${entry.name}');
            }
          } catch (_) {
            failures.add('IReader extension: ${entry.name}');
          }
        }
      }
    }

    // Kotatsu repos + artifacts (ronde 57). Restore installs
    // with NO confirm callback: a first install is explicit
    // TOFU, so the gate refuses it here and it is recorded as
    // a failure for manual verification — trust is never
    // imported from a backup, and no source is enabled.
    final kotatsuRepoUrls =
        (data['kotatsuRepoUrls'] as List?)?.cast<String>() ??
        const <String>[];
    if (kotatsuRepoUrls.isNotEmpty) {
      try {
        final box = Hive.isBoxOpen(_kotatsuReposBoxName)
            ? Hive.box<String>(_kotatsuReposBoxName)
            : await openBoxSafely<String>(_kotatsuReposBoxName);
        for (final url in kotatsuRepoUrls) {
          if (box.values.contains(url)) continue;
          await box.add(url);
        }
      } catch (_) {
        failures.add('Kotatsu repos');
      }
    }
    final kotatsuArtifacts =
        (data['kotatsuArtifacts'] as List?)?.cast<String>() ??
        const <String>[];
    if (kotatsuArtifacts.isNotEmpty && _kotatsu != null) {
      if (!Hive.isBoxOpen(KotatsuExtensionService.installedBoxName)) {
        try {
          await openBoxSafely<dynamic>(
            KotatsuExtensionService.installedBoxName,
          );
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in openBoxSafely', context: 'sources-backup'); }
      }
      final installed = _readKotatsuArtifacts().toSet();
      final missing = kotatsuArtifacts
          .where((a) => !installed.contains(a))
          .toList();
      if (missing.isNotEmpty) {
        final repoUrls = <String>{
          ...kotatsuRepoUrls,
          if (Hive.isBoxOpen(_kotatsuReposBoxName))
            ...Hive.box<String>(_kotatsuReposBoxName).values,
        };
        final entriesByArtifact = <String, KotatsuRepoEntry>{};
        for (final url in repoUrls) {
          try {
            for (final e in await _fetchKotatsuIndex(RepoUrl(url))) {
              entriesByArtifact.putIfAbsent(e.artifactKey, () => e);
            }
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _fetchKotatsuIndex', context: 'sources-backup'); }
        }
        for (final artifact in missing) {
          final entry = entriesByArtifact[artifact];
          if (entry == null) {
            failures.add('Kotatsu extension: $artifact');
            continue;
          }
          try {
            final providers = await _kotatsu.installFromRepo(entry);
            if (providers.isEmpty) {
              failures.add('Kotatsu extension: ${entry.name}');
            }
          } catch (_) {
            failures.add('Kotatsu extension: ${entry.name}');
          }
        }
      }
    }

    // LNReader repos (union into the Box<String> list) ------------------------
    final lnrRepoUrls =
        (data['lnreaderRepoUrls'] as List?)?.cast<String>() ?? const <String>[];
    if (lnrRepoUrls.isNotEmpty) {
      try {
        final box = Hive.isBoxOpen(_lnrReposBoxName)
            ? Hive.box<String>(_lnrReposBoxName)
            : await openBoxSafely<String>(_lnrReposBoxName);
        for (final url in lnrRepoUrls) {
          if (box.values.contains(url)) continue;
          await box.add(url);
        }
      } catch (_) {
        failures.add('LNReader repos');
      }
    }

    // LNReader novel plugins (re-download the JS source from any tracked
    // repo's index) ------------------------------------------------------------
    final lnreaderPkgs =
        (data['lnreaderPkgs'] as List?)?.cast<String>() ?? const <String>[];
    if (lnreaderPkgs.isNotEmpty && _lnr != null) {
      final installedIds = _readLnReaderPkgs().toSet();
      final missing = lnreaderPkgs
          .where((id) => !installedIds.contains(id))
          .toList();
      if (missing.isNotEmpty) {
        // Fetch each tracked repo's index once, then look ids up locally.
        // Dedupes by id (putIfAbsent = first repo wins) so an id present in
        // two repos doesn't matter here either.
        final repoUrls = <String>{
          ...lnrRepoUrls,
          if (Hive.isBoxOpen(_lnrReposBoxName))
            ...Hive.box<String>(_lnrReposBoxName).values,
        };
        final entriesById = <String, LnReaderPluginMeta>{};
        for (final url in repoUrls) {
          try {
            for (final m in await _lnr.fetchIndex(ApiUrl(url))) {
              entriesById.putIfAbsent(m.id, () => m);
            }
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _lnr.fetchIndex', context: 'sources-backup'); } // fetchIndex may throw on a dead/unreachable repo
        }
        for (final id in missing) {
          final meta = entriesById[id];
          if (meta == null) {
            failures.add('Novel source: $id');
            continue;
          }
          try {
            // Through the manager so the active profile gets it (and one already
            // on the device is just switched on, with no download).
            if (sl.isRegistered<LnReaderManager>()) {
              await sl<LnReaderManager>().install(meta);
            } else {
              await _lnr.install(meta);
            }
          } catch (_) {
            failures.add('Novel source: ${meta.name}');
          }
        }
      }
    }

    // Save only repository URLs and stable identities; restore re-downloads
    // code from the repository instead of embedding extension scripts.
    final mg = _mangayomi;
    if (mg != null) {
      final repositoryUrls =
          (data['mangayomiRepoUrls'] as List?)?.whereType<String>() ??
          const <String>[];
      final sourceKeys =
          (data['mangayomiSourceKeys'] as List?)?.whereType<String>() ??
          const <String>[];
      final wantedSources = sourceKeys
          .where((key) => mg.sourceFor(SourceId(key)) == null)
          .toSet();
      final available = <String, MangayomiSource>{};
      final handledUrls = <Uri>{};

      for (final rawUrl in repositoryUrls) {
        final url = Uri.tryParse(rawUrl);
        if (url == null ||
            url.scheme != 'https' ||
            url.host.isEmpty ||
            url.userInfo.isNotEmpty ||
            url.hasQuery ||
            url.hasFragment) {
          failures.add('Mangayomi repository: $rawUrl');
          continue;
        }
        if (!handledUrls.add(url)) continue;
        try {
          final sources = mg.repositories.contains(url)
              ? wantedSources.isEmpty
                    ? const <MangayomiSource>[]
                    : await mg.refreshRepository(url)
              : await mg.addRepository(url);
          for (final source in sources) {
            available[source.key] = source;
          }
        } catch (_) {
          failures.add('Mangayomi repository: $rawUrl');
        }
      }

      for (final key in wantedSources) {
        final source = available[key];
        if (source == null) {
          failures.add('Mangayomi source: $key');
          continue;
        }
        try {
          await mg.install(source);
        } catch (_) {
          failures.add('Mangayomi source: ${source.name}');
        }
      }
    }

    // Nuvio plugin repositories: re-add by manifest URL (the same
    // add path as a manual paste), then re-enable the scrapers the
    // backup had on. Code re-downloads on enable; nothing is
    // embedded in the backup.
    final nuvioRepos = (data['nuvioRepos'] as List?) ?? const [];
    if (nuvioRepos.isNotEmpty && sl.isRegistered<NuvioManager>()) {
      failures.addAll(
        await sl<NuvioManager>().restoreBackupEntries(nuvioRepos),
      );
    }

    // Seanime marketplaces: same shape as Nuvio above. An
    // extension that needs userConfig fails its restore-enable
    // honestly (values are not in the backup) and is reported.
    final seanimeRepos = (data['seanimeRepos'] as List?) ?? const [];
    if (seanimeRepos.isNotEmpty && sl.isRegistered<SeanimeManager>()) {
      failures.addAll(
        await sl<SeanimeManager>().restoreBackupEntries(seanimeRepos),
      );
    }

    // Shosetsu repositories: same shape as Seanime above.
    // Lua re-downloads on restore-enable; settings values are
    // not in the backup.
    final shosetsuRepos = (data['shosetsuRepos'] as List?) ?? const [];
    if (shosetsuRepos.isNotEmpty && sl.isRegistered<ShosetsuManager>()) {
      failures.addAll(
        await sl<ShosetsuManager>().restoreBackupEntries(shosetsuRepos),
      );
    }

    // Hayase indexes: same shape as Seanime above. Code
    // re-downloads on restore-enable; P2P consent is not in
    // the backup, so torrent playback still needs the warning
    // accepted on this device first.
    final hayaseRepos = (data['hayaseRepos'] as List?) ?? const [];
    if (hayaseRepos.isNotEmpty && sl.isRegistered<HayaseManager>()) {
      failures.addAll(
        await sl<HayaseManager>().restoreBackupEntries(hayaseRepos),
      );
    }

    // Echo indexes: same shape as Hayase above. APKs
    // re-download on restore-enable through the DEX gate;
    // without a trust confirmation the enable fails honestly
    // and is reported, never silently trusted.
    final echoRepos = (data['echoRepos'] as List?) ?? const [];
    if (echoRepos.isNotEmpty && sl.isRegistered<EchoManager>()) {
      failures.addAll(
        await sl<EchoManager>().restoreBackupEntries(echoRepos),
      );
    }

    // Installed providers (union: only add those not already present) ---------
    final providers = (data['providers'] as List?) ?? const [];
    for (final raw in providers) {
      if (raw is! Map) continue;
      final j = Map<String, dynamic>.from(raw);
      final sourceId = (j['name'] as String?) ?? '';
      if (sourceId.isEmpty) continue;
      // Already installed for this profile (a source another profile has is
      // not skipped: installing it here just turns it on).
      if (_registry.getAll().any((e) => e.name == sourceId)) continue;
      try {
        await _registry.install(
          sourceId: SourceId(sourceId),
          fileUrl: DownloadUrl((j['url'] as String?) ?? ''),
          repoUrl: RepoUrl((j['originRepoUrl'] as String?) ?? ''),
          displayName: (j['displayName'] as String?) ?? '',
          version: (j['version'] as String?) ?? '1.0.0',
          // Round-trips with toJson above; '' for a backup taken before the
          // field existed, which is just the letter tile as before.
          logoUrl: ImageUrl((j['logoUrl'] as String?) ?? ''),
        );
      } catch (_) {
        failures.add('Provider: $sourceId');
      }
    }

    // Per-source settings (putAll = union, never clears existing rows) --------
    if (Hive.isBoxOpen(_psBoxName)) {
      final settings = data['settings'];
      if (settings is Map) {
        final toWrite = <String, Map<String, dynamic>>{};
        for (final e in settings.entries) {
          if (e.value is Map) {
            toWrite[e.key.toString()] = Map<String, dynamic>.from(
              e.value as Map,
            );
          }
        }
        if (toWrite.isNotEmpty) {
          await Hive.box<Map>(_psBoxName).putAll(toWrite);
        }
      }
    }

    return failures;
  }

  // ── private helpers ────────────────────────────────────────────────────────

  /// Reads CloudStream repo URLs directly from the persisted `cs_repos` box.
  ///
  /// CloudStreamManager stores its `_repos` list under the `'repos'` key as a
  /// `List<Map>`, each map containing a `'url'` entry. Reading the box directly
  /// (rather than going through the manager) keeps the backup codec independent
  /// of Android platform availability.
  List<RepoUrl> _readCsRepoUrls() {
    if (!Hive.isBoxOpen(CloudStreamManager.boxName)) return const [];
    final raw = Hive.box(CloudStreamManager.boxName).get(_csReposKey);
    if (raw is! List) return const [];
    return [
      for (final r in raw)
        if (r is Map) RepoUrl((r['url'] ?? '').toString()),
    ].where((u) => u.isNotEmpty).toList();
  }

  /// Every installed CloudStream plugin as `{internalName, repoUrl}`, resolved
  /// by checking each repo catalog entry against the live install state.
  List<Map<String, String>> _installedCsPlugins() {
    final cs = _cs;
    if (cs == null) return const [];
    return [
      for (final g in cs.repoGroupsAll)
        for (final m in g.catalog)
          if (cs.isPluginInstalled(
            m.internalName,
            repoUrl: RepoUrl(g.url),
            anyProfile: true,
          ))
            {'internalName': m.internalName, 'repoUrl': g.url},
    ];
  }

  /// What the ACTIVE profile has, or everything on the device when [all] (a
  /// backup of the whole device). Restore uses the profile's own view to decide
  /// what is missing for the profile restoring. Without profiles (tests)
  /// everything counts.
  List<String> _mine(bool all, String ns, List<String> list) =>
      all || !sl.isRegistered<ProfileSources>()
      ? list
      : sl<ProfileSources>().ownedOf(ns, list);

  /// Tracked Aniyomi repo base URLs (empty when the box isn't open).
  List<RepoUrl> _readAniyomiRepoUrls({bool all = false}) =>
      Hive.isBoxOpen(_aniReposBoxName)
      ? _mine(
          all,
          ProfileSources.nsAniRepo,
          Hive.box<String>(_aniReposBoxName).values.toList(),
        ).map(RepoUrl.new).toList()
      : const [];

  /// Installed Aniyomi extension package names (empty when the box isn't open).
  List<String> _readAniyomiPkgs({bool all = false}) =>
      Hive.isBoxOpen(AniyomiExtensionService.installedBoxName)
      ? _mine(
          all,
          ProfileSources.nsAni,
          Hive.box<dynamic>(
            AniyomiExtensionService.installedBoxName,
          ).keys.map((k) => k.toString()).toList(),
        )
      : const [];

  /// Tracked Mihon repo base URLs (empty when the box isn't open).
  List<RepoUrl> _readMihonRepoUrls({bool all = false}) =>
      Hive.isBoxOpen(_mihonReposBoxName)
      ? _mine(
          all,
          ProfileSources.nsMihonRepo,
          Hive.box<String>(_mihonReposBoxName).values.toList(),
        ).map(RepoUrl.new).toList()
      : const [];

  /// Installed Mihon extension package names (empty when the box isn't open).
  List<String> _readMihonPkgs({bool all = false}) =>
      Hive.isBoxOpen(MihonExtensionService.installedBoxName)
      ? _mine(
          all,
          ProfileSources.nsMihon,
          Hive.box<dynamic>(
            MihonExtensionService.installedBoxName,
          ).keys.map((k) => k.toString()).toList(),
        )
      : const [];

  List<RepoUrl> _readTsundokuRepoUrls({bool all = false}) =>
      Hive.isBoxOpen(_tsundokuReposBoxName)
      ? _mine(
          all,
          ProfileSources.nsTsundokuRepo,
          Hive.box<String>(_tsundokuReposBoxName).values.toList(),
        ).map(RepoUrl.new).toList()
      : const [];

  List<String> _readTsundokuPkgs({bool all = false}) =>
      Hive.isBoxOpen(TsundokuExtensionService.installedBoxName)
      ? _mine(
          all,
          ProfileSources.nsTsundoku,
          Hive.box<dynamic>(
            TsundokuExtensionService.installedBoxName,
          ).keys.map((k) => k.toString()).toList(),
        )
      : const [];

  /// Tracked LNReader repo index URLs (empty when the box isn't open).
  List<RepoUrl> _readIReaderRepoUrls({bool all = false}) =>
      Hive.isBoxOpen(_ireaderReposBoxName)
      ? _mine(
          all,
          ProfileSources.nsIReaderRepo,
          Hive.box<String>(_ireaderReposBoxName).values.toList(),
        ).map(RepoUrl.new).toList()
      : const [];

  List<String> _readIReaderPkgs({bool all = false}) =>
      Hive.isBoxOpen(IReaderExtensionService.installedBoxName)
      ? _mine(
          all,
          ProfileSources.nsIReader,
          Hive.box<dynamic>(
            IReaderExtensionService.installedBoxName,
          ).keys.map((k) => k.toString()).toList(),
        )
      : const [];

  List<RepoUrl> _readKotatsuRepoUrls({bool all = false}) =>
      Hive.isBoxOpen(_kotatsuReposBoxName)
      ? _mine(
          all,
          ProfileSources.nsKotatsuRepo,
          Hive.box<String>(_kotatsuReposBoxName).values.toList(),
        ).map(RepoUrl.new).toList()
      : const [];

  List<String> _readKotatsuArtifacts({bool all = false}) =>
      Hive.isBoxOpen(KotatsuExtensionService.installedBoxName)
      ? _mine(
          all,
          ProfileSources.nsKotatsu,
          Hive.box<dynamic>(
            KotatsuExtensionService.installedBoxName,
          ).keys.map((k) => k.toString()).toList(),
        )
      : const [];

  /// Tracked LNReader repo index URLs (empty when the box isn't open).
  List<RepoUrl> _readLnReaderRepoUrls({bool all = false}) =>
      Hive.isBoxOpen(_lnrReposBoxName)
      ? _mine(
          all,
          ProfileSources.nsLnrRepo,
          Hive.box<String>(_lnrReposBoxName).values.toList(),
        ).map(RepoUrl.new).toList()
      : const [];

  /// Installed LNReader plugin ids (empty when the box isn't open).
  List<String> _readLnReaderPkgs({bool all = false}) =>
      Hive.isBoxOpen(LnReaderExtensionService.boxName)
      ? _mine(
          all,
          ProfileSources.nsLnr,
          Hive.box<Map>(
            LnReaderExtensionService.boxName,
          ).keys.map((k) => k.toString()).toList(),
        )
      : const [];

  /// Reads the `provider_settings` Hive box as `{compositeKey: settingsMap}`.
  Map<String, dynamic> _readProviderSettings() {
    if (!Hive.isBoxOpen(_psBoxName)) return const {};
    final box = Hive.box<Map>(_psBoxName);
    return {
      for (final k in box.keys)
        k.toString(): Map<String, dynamic>.from(box.get(k) ?? const {}),
    };
  }
}
