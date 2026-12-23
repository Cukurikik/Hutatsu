import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu_source_bridge/hutatsu_source_bridge.dart';

import '../aniyomi/aniyomi_extension_service.dart';
import '../locator/service_locator.dart' show sl;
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
        _stringList(data, 'jsRepoUrls');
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
        _stringList(data, 'csRepoUrls');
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
    final csPlugins = _list(data, 'csPlugins');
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
        _stringList(data, 'aniyomiRepoUrls');
    if (aniRepoUrls.isNotEmpty) {
      try {
        await _unionRepoUrls(_aniReposBoxName, aniRepoUrls);
      } catch (_) {
        failures.add('Aniyomi repos');
      }
    }

    // Aniyomi extensions (re-download from any tracked repo's index) -----------
    final aniPkgs =
        _stringList(data, 'aniyomiPkgs');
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
          ..._repoBoxValues(_aniReposBoxName),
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
        _stringList(data, 'mihonRepoUrls');
    if (mihonRepoUrls.isNotEmpty) {
      try {
        await _unionRepoUrls(_mihonReposBoxName, mihonRepoUrls);
      } catch (_) {
        failures.add('Mihon repos');
      }
    }

    // Mihon extensions (re-download from any tracked repo's index) ------------
    final mihonPkgs =
        _stringList(data, 'mihonPkgs');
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
          ..._repoBoxValues(_mihonReposBoxName),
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
        _stringList(data, 'tsundokuRepoUrls');
    if (tsundokuRepoUrls.isNotEmpty) {
      try {
        await _unionRepoUrls(_tsundokuReposBoxName, tsundokuRepoUrls);
      } catch (_) {
        failures.add('Tsundoku repos');
      }
    }
    final tsundokuPkgs =
        _stringList(data, 'tsundokuPkgs');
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
          ..._repoBoxValues(_tsundokuReposBoxName),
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
        _stringList(data, 'ireaderRepoUrls');
    if (ireaderRepoUrls.isNotEmpty) {
      try {
        await _unionRepoUrls(_ireaderReposBoxName, ireaderRepoUrls);
      } catch (_) {
        failures.add('IReader repos');
      }
    }
    final ireaderPkgs =
        _stringList(data, 'ireaderPkgs');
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
          ..._repoBoxValues(_ireaderReposBoxName),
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
        _stringList(data, 'kotatsuRepoUrls');
    if (kotatsuRepoUrls.isNotEmpty) {
      try {
        await _unionRepoUrls(_kotatsuReposBoxName, kotatsuRepoUrls);
      } catch (_) {
        failures.add('Kotatsu repos');
      }
    }
    final kotatsuArtifacts =
        _stringList(data, 'kotatsuArtifacts');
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
          ..._repoBoxValues(_kotatsuReposBoxName),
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
        _stringList(data, 'lnreaderRepoUrls');
    if (lnrRepoUrls.isNotEmpty) {
      try {
        await _unionRepoUrls(_lnrReposBoxName, lnrRepoUrls);
      } catch (_) {
        failures.add('LNReader repos');
      }
    }

    // LNReader novel plugins (re-download the JS source from any tracked
    // repo's index) ------------------------------------------------------------
    final lnreaderPkgs =
        _stringList(data, 'lnreaderPkgs');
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
          ..._repoBoxValues(_lnrReposBoxName),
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
      final repositoryUrls = _stringList(data, 'mangayomiRepoUrls');
      final sourceKeys = _stringList(data, 'mangayomiSourceKeys');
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
    final nuvioRepos = _list(data, 'nuvioRepos');
    if (nuvioRepos.isNotEmpty && sl.isRegistered<NuvioManager>()) {
      failures.addAll(
        await sl<NuvioManager>().restoreBackupEntries(nuvioRepos),
      );
    }

    // Seanime marketplaces: same shape as Nuvio above. An
    // extension that needs userConfig fails its restore-enable
    // honestly (values are not in the backup) and is reported.
    final seanimeRepos = _list(data, 'seanimeRepos');
    if (seanimeRepos.isNotEmpty && sl.isRegistered<SeanimeManager>()) {
      failures.addAll(
        await sl<SeanimeManager>().restoreBackupEntries(seanimeRepos),
      );
    }

    // Shosetsu repositories: same shape as Seanime above.
    // Lua re-downloads on restore-enable; settings values are
    // not in the backup.
    final shosetsuRepos = _list(data, 'shosetsuRepos');
    if (shosetsuRepos.isNotEmpty && sl.isRegistered<ShosetsuManager>()) {
      failures.addAll(
        await sl<ShosetsuManager>().restoreBackupEntries(shosetsuRepos),
      );
    }

    // Hayase indexes: same shape as Seanime above. Code
    // re-downloads on restore-enable; P2P consent is not in
    // the backup, so torrent playback still needs the warning
    // accepted on this device first.
    final hayaseRepos = _list(data, 'hayaseRepos');
    if (hayaseRepos.isNotEmpty && sl.isRegistered<HayaseManager>()) {
      failures.addAll(
        await sl<HayaseManager>().restoreBackupEntries(hayaseRepos),
      );
    }

    // Echo indexes: same shape as Hayase above. APKs
    // re-download on restore-enable through the DEX gate;
    // without a trust confirmation the enable fails honestly
    // and is reported, never silently trusted.
    final echoRepos = _list(data, 'echoRepos');
    if (echoRepos.isNotEmpty && sl.isRegistered<EchoManager>()) {
      failures.addAll(
        await sl<EchoManager>().restoreBackupEntries(echoRepos),
      );
    }

    // Installed providers (union: only add those not already present) ---------
    final providers = _list(data, 'providers');
    for (final raw in providers) {
      if (raw is! Map) continue;
      final j = Map<String, dynamic>.from(raw);
      final sourceId = j['name'] is String ? j['name'] as String : '';
      if (sourceId.isEmpty) continue;
      // Already installed for this profile (a source another profile has is
      // not skipped: installing it here just turns it on).
      if (_registry.getAll().any((e) => e.name == sourceId)) continue;
      // Siklus81 P0: field opsional bukan String (backup
      // rusak) cast lama throw di dalam try tercatat
      // failures walau name sah; guard is String seperti
      // name siklus80, default kosong/1.0.0.
      try {
        await _registry.install(
          sourceId: SourceId(sourceId),
          fileUrl: DownloadUrl(j['url'] is String ? j['url'] as String : ''),
          repoUrl: RepoUrl(
              j['originRepoUrl'] is String ? j['originRepoUrl'] as String : ''),
          displayName:
              j['displayName'] is String ? j['displayName'] as String : '',
          version: j['version'] is String ? j['version'] as String : '1.0.0',
          // Round-trips with toJson above; '' for a backup taken before the
          // field existed, which is just the letter tile as before.
          logoUrl: ImageUrl(
              j['logoUrl'] is String ? j['logoUrl'] as String : ''),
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
          // Siklus78 P0: box terbuka tipe beda (HiveError)
          // jangan abort seluruh merge; settings saja gagal
          // tercatat, keluarga lain utuh.
          // Siklus84 jarum83: Box<dynamic> bisa menampung
          // Map, tulis lewat tipe yang benar-benar terbuka;
          // tipe lain (Box<String> siklus78) tetap gagal
          // jujur tercatat.
          try {
            await Hive.box<Map>(_psBoxName).putAll(toWrite);
          } on HiveError {
            try {
              await Hive.box<dynamic>(_psBoxName).putAll(toWrite);
            } on HiveError {
              // Siklus107 jarum106: Box<Object> bisa menampung
              // Map; merge jangan tercatat gagal jujur palsu.
              // Tipe skalar/String/List tetap gagal tercatat.
              try {
                await Hive.box<Object>(_psBoxName).putAll(toWrite);
              } on HiveError {
                // Siklus113: Box<Object?> juga bisa menampung
                // Map; merge jangan tercatat gagal jujur palsu.
                // Tipe skalar/String/List tetap gagal tercatat.
                try {
                  await Hive.box<Object?>(_psBoxName).putAll(toWrite);
                } on HiveError {
                  failures.add('Provider settings');
                }
              }
            }
          }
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
  // Siklus77 P0: box yang sudah terbuka dengan tipe beda
  // (pola HiveError Detail provider_registry) membuat
  // Hive.box<T> throw dan seluruh build()/merge backup
  // gagal. Keluarga itu saja yang kosong, sisanya utuh.
  // Siklus79 P0: backup rusak/asing bisa membawa entri
  // non-string atau nilai bukan List; cast<String> lama
  // throw TypeError di luar try per-keluarga dan abort
  // SELURUH merge. Entri sah saja yang jalan (pola
  // whereType mangayomi), entri rusak dilewati.
  List<String> _stringList(Map<String, dynamic> data, String key) {
    final raw = data[key];
    if (raw is! List) return const [];
    return raw.whereType<String>().toList();
  }

  // Siklus80 P0: sisa pola siklus79 — cast `as List?`
  // csPlugins/mangayomi/nuvio/seanime/shosetsu/hayase/
  // echo/providers throw TypeError bila nilai backup
  // rusak bukan List dan abort SELURUH merge. Nilai
  // bukan List = keluarga itu kosong, sisanya utuh.
  List<dynamic> _list(Map<String, dynamic> data, String key) {
    final raw = data[key];
    return raw is List ? raw : const [];
  }

  T _safeRead<T>(T Function() read, T fallback) {
    try {
      return read();
    } on HiveError {
      return fallback;
    }
  }

  // Siklus82 P0 jarum81: box repos terbuka tipe beda
  // (Box<dynamic>, bukan Box<String>) membuat union repo
  // gagal dan _safeRead repoUrls senyap [] — repo lama
  // tidak dicari index-nya dan pkg tercatat gagal. Baca/
  // union lewat tipe yang benar-benar terbuka; nilai bukan
  // String di box dynamic dilewati, tipe lain tetap throw
  // jujur ke failures pemanggil.
  List<String> _repoBoxValues(String boxName) {
    if (!Hive.isBoxOpen(boxName)) return const [];
    // Siklus88 jarum87: box repos terbuka Box<List>/
    // Box<Map> sama akar Box<dynamic> siklus82 —
    // String/dynamic semua throw HiveError lalu
    // _safeRead senyap [] dan repo lama hilang dari
    // backup. Baca lewat tipe yang benar-benar
    // terbuka: List diratakan entri String-nya, Map
    // diambil url String-nya; entri rusak dilewati
    // fail-closed, tipe lain tetap throw HiveError.
    for (final read in <List<String> Function()>[
      () => Hive.box<String>(boxName).values.toList(),
      () => Hive.box<dynamic>(boxName)
          .values
          .whereType<String>()
          .toList(),
      () => [
            for (final v in Hive.box<List>(boxName).values)
              ...v.whereType<String>(),
          ],
      () => [
            for (final v in Hive.box<Map>(boxName).values)
              if (v['url'] is String) v['url'] as String,
          ],
      // Siklus96 jarum95: keluarga skalar Box<int>/Box<bool>/
      // Box<double>/Box<DateTime> sama akar installed
      // siklus87-90 — nilai skalar tidak bisa membawa url,
      // keys gaya installed yang membawanya. Key bukan url
      // dilewati fail-closed, jangan di-toString jadi url
      // palsu; tipe lain tetap throw HiveError.
      () => [
            for (final k in Hive.box<int>(boxName).keys)
              if (k is String && k.contains('://')) k,
          ],
      () => [
            for (final k in Hive.box<bool>(boxName).keys)
              if (k is String && k.contains('://')) k,
          ],
      () => [
            for (final k in Hive.box<double>(boxName).keys)
              if (k is String && k.contains('://')) k,
          ],
      () => [
            for (final k in Hive.box<DateTime>(boxName).keys)
              if (k is String && k.contains('://')) k,
          ],
      // Siklus105 jarum104: Box<num>/Box<Object> sama akar
      // installed siklus104 — keys url tetap terbaca lewat
      // tipe yang benar-benar terbuka; key bukan url
      // dilewati fail-closed, tipe lain tetap throw.
      () => [
            for (final k in Hive.box<num>(boxName).keys)
              if (k is String && k.contains('://')) k,
          ],
      () => [
            for (final k in Hive.box<Object>(boxName).keys)
              if (k is String && k.contains('://')) k,
          ],
      // Siklus115: Box<Object?> sama akar cs_repos
      // siklus114 — keys url tetap terbaca lewat tipe
      // yang benar-benar terbuka; key bukan url
      // dilewati fail-closed, tipe lain tetap throw.
      () => [
            for (final k in Hive.box<Object?>(boxName).keys)
              if (k is String && k.contains('://')) k,
          ],
    ]) {
      try {
        return read();
      } on HiveError {
        continue;
      }
    }
    throw HiveError('box $boxName terbuka tipe tak dikenal');
  }

  // Siklus83 P0 jarum82: box installed terbuka tipe beda
  // (Box<String> bukan Box<dynamic> service, atau
  // lnreader Box<dynamic> bukan Box<Map>) membuat
  // _read*Pkgs throw HiveError lalu _safeRead senyap [] —
  // pkg sudah terpasang dianggap hilang (dicari index +
  // installFromRepo ulang, yang juga Hive.box<dynamic> di
  // service) dan build() omit pkg. Baca keys lewat tipe
  // yang benar-benar terbuka; tipe lain tetap throw
  // HiveError ke _safeRead per-keluarga.
  List<String> _installedKeys(String boxName) {
    // Siklus86 jarum85: box installed terbuka Box<List>
    // membuat dynamic/String/Map semua throw HiveError
    // lalu _safeRead senyap [] — pkg terpasang hilang
    // dari backup walau keys terbaca. Keys tidak
    // bergantung tipe nilai; tipe lain tetap throw
    // HiveError ke _safeRead per-keluarga.
    // Siklus87 jarum86: keluarga berikutnya Box<int>/
    // Box<bool> sama akar — keys tetap terbaca lewat
    // tipe yang benar-benar terbuka.
    // Siklus89 jarum88: Box<double> sama akar int/bool
    // — keys (nama pkg) tidak bergantung tipe nilai,
    // baca lewat tipe yang benar-benar terbuka; tipe
    // lain tetap throw HiveError ke _safeRead.
    // Siklus90 jarum89: Box<DateTime> sama akar double
    // — keys tetap terbaca lewat tipe yang benar-benar
    // terbuka; tipe lain tetap throw HiveError.
    for (final keys in <Iterable<dynamic> Function()>[
      () => Hive.box<dynamic>(boxName).keys,
      () => Hive.box<String>(boxName).keys,
      () => Hive.box<Map>(boxName).keys,
      () => Hive.box<List>(boxName).keys,
      () => Hive.box<int>(boxName).keys,
      () => Hive.box<bool>(boxName).keys,
      () => Hive.box<double>(boxName).keys,
      () => Hive.box<DateTime>(boxName).keys,
      // Siklus104 jarum103: Box<num>/Box<Object> sama akar
      // provider_settings siklus103 — keys tetap terbaca
      // lewat tipe yang benar-benar terbuka; tipe lain
      // tetap throw HiveError ke _safeRead per-keluarga.
      () => Hive.box<num>(boxName).keys,
      () => Hive.box<Object>(boxName).keys,
      // Siklus116: Box<Object?> sama akar repo siklus115
      // — keys tetap terbaca lewat tipe yang benar-benar
      // terbuka; tipe lain tetap throw HiveError ke
      // _safeRead per-keluarga.
      () => Hive.box<Object?>(boxName).keys,
    ]) {
      try {
        return keys().map((k) => k.toString()).toList();
      } on HiveError {
        continue;
      }
    }
    throw HiveError('box $boxName terbuka tipe tak dikenal');
  }

  Future<void> _unionRepoUrls(String boxName, List<String> urls) async {
    if (!Hive.isBoxOpen(boxName)) {
      final box = await openBoxSafely<String>(boxName);
      for (final url in urls) {
        if (box.values.contains(url)) continue;
        await box.add(url);
      }
      return;
    }
    // Siklus88 jarum87: union ke box repos terbuka
    // Box<List>/Box<Map> sama akar baca di atas —
    // String/dynamic throw HiveError, restore mencatat
    // failure repos dan url baru tidak masuk. Tulis
    // lewat tipe yang benar-benar terbuka dalam bentuk
    // yang dibaca _repoBoxValues; tipe lain tetap
    // throw HiveError jujur ke failures pemanggil.
    final existing = _repoBoxValues(boxName).toSet();
    final missing = urls.where((u) => !existing.contains(u)).toList();
    if (missing.isEmpty) return;
    for (final write in <Future<void> Function()>[
      () async {
        final box = Hive.box<String>(boxName);
        for (final url in missing) {
          await box.add(url);
        }
      },
      () async {
        final box = Hive.box<dynamic>(boxName);
        for (final url in missing) {
          await box.add(url);
        }
      },
      () async {
        final box = Hive.box<List>(boxName);
        for (final url in missing) {
          await box.add([url]);
        }
      },
      () async {
        final box = Hive.box<Map>(boxName);
        for (final url in missing) {
          await box.add({'url': url});
        }
      },
      // Siklus96 jarum95: union ke box repos skalar tulis
      // url sebagai key (bentuk yang dibaca _repoBoxValues),
      // nilai sentinel per tipe; tipe lain tetap throw
      // HiveError jujur ke failures pemanggil.
      () async {
        final box = Hive.box<int>(boxName);
        for (final url in missing) {
          await box.put(url, 0);
        }
      },
      () async {
        final box = Hive.box<bool>(boxName);
        for (final url in missing) {
          await box.put(url, true);
        }
      },
      () async {
        final box = Hive.box<double>(boxName);
        for (final url in missing) {
          await box.put(url, 0);
        }
      },
      () async {
        final box = Hive.box<DateTime>(boxName);
        for (final url in missing) {
          await box.put(url, DateTime.fromMillisecondsSinceEpoch(0));
        }
      },
      // Siklus105 jarum104: union ke box repos num/Object
      // tulis url sebagai key (bentuk yang dibaca
      // _repoBoxValues), nilai sentinel per tipe.
      () async {
        final box = Hive.box<num>(boxName);
        for (final url in missing) {
          await box.put(url, 0);
        }
      },
      () async {
        final box = Hive.box<Object>(boxName);
        for (final url in missing) {
          await box.put(url, 0);
        }
      },
      // Siklus117: union ke box repos Box<Object?> tulis
      // url sebagai key (bentuk yang dibaca
      // _repoBoxValues siklus115), nilai sentinel.
      () async {
        final box = Hive.box<Object?>(boxName);
        for (final url in missing) {
          await box.put(url, 0);
        }
      },
    ]) {
      try {
        await write();
        return;
      } on HiveError {
        continue;
      }
    }
    throw HiveError('box $boxName terbuka tipe tak dikenal');
  }

  List<RepoUrl> _readCsRepoUrls() =>
      _safeRead(_readCsRepoUrlsRaw, const []);

  List<RepoUrl> _readCsRepoUrlsRaw() {
    if (!Hive.isBoxOpen(CloudStreamManager.boxName)) return const [];
    // Siklus85 jarum84: box cs_repos terbuka Box<List>
    // oleh jalur lain membuat Hive.box<dynamic> throw
    // HiveError lalu _safeRead senyap [] — csRepoUrls
    // hilang dari backup walau List repos terbaca.
    // Baca lewat tipe yang benar-benar terbuka; tipe
    // lain tetap throw HiveError ke _safeRead. Entri
    // url bukan String rusak dilewati, jangan
    // di-toString jadi RepoUrl palsu.
    // Siklus95 jarum94: keluarga berikutnya Box<Map>/
    // Box<String> sama akar Box<List> siklus85 — dynamic/List
    // throw HiveError, _safeRead senyap [], csRepoUrls hilang
    // walau nilai 'repos' terbaca ({'url': ...} di Box<Map>,
    // url String langsung di Box<String>). Baca lewat tipe
    // yang benar-benar terbuka; tipe lain tetap throw
    // HiveError ke _safeRead. Bentuk nilai rusak (url bukan
    // String, Map tanpa url, String kosong) dilewati
    // fail-closed, jangan di-toString jadi RepoUrl palsu.
    Object? raw;
    var found = false;
    for (final read in <Object? Function()>[
      () => Hive.box(CloudStreamManager.boxName).get(_csReposKey),
      () => Hive.box<List>(CloudStreamManager.boxName).get(_csReposKey),
      () => Hive.box<Map>(CloudStreamManager.boxName).get(_csReposKey),
      () => Hive.box<String>(CloudStreamManager.boxName).get(_csReposKey),
      // Siklus97 jarum96: keluarga skalar Box<int>/Box<bool>/
      // Box<double>/Box<DateTime> sama akar repo skalar
      // siklus96 — nilai skalar tidak bisa membawa url,
      // keys gaya installed yang membawanya. Key bukan url
      // dilewati fail-closed, jangan di-toString jadi url
      // palsu; tipe lain tetap throw HiveError.
      () => [
            for (final k in Hive.box<int>(CloudStreamManager.boxName).keys)
              if (k is String && k.contains('://')) {'url': k},
          ],
      () => [
            for (final k in Hive.box<bool>(CloudStreamManager.boxName).keys)
              if (k is String && k.contains('://')) {'url': k},
          ],
      () => [
            for (final k
                in Hive.box<double>(CloudStreamManager.boxName).keys)
              if (k is String && k.contains('://')) {'url': k},
          ],
      () => [
            for (final k
                in Hive.box<DateTime>(CloudStreamManager.boxName).keys)
              if (k is String && k.contains('://')) {'url': k},
          ],
      // Siklus105 jarum104: cs_repos Box<num>/Box<Object>
      // sama akar repo num/Object — keys url terbaca,
      // key bukan url dilewati fail-closed.
      () => [
            for (final k in Hive.box<num>(CloudStreamManager.boxName).keys)
              if (k is String && k.contains('://')) {'url': k},
          ],
      () => [
            for (final k in Hive.box<Object>(CloudStreamManager.boxName).keys)
              if (k is String && k.contains('://')) {'url': k},
          ],
      // Siklus114: cs_repos Box<Object?> sama akar
      // provider_settings siklus113 — nilai 'repos'
      // List/Map/String bentuk alami terbaca lewat tipe
      // yang benar-benar terbuka; entri rusak dilewati
      // fail-closed di bawah, tipe lain tetap throw.
      () => Hive.box<Object?>(CloudStreamManager.boxName).get(_csReposKey),
    ]) {
      try {
        raw = read();
        found = true;
        break;
      } on HiveError {
        continue;
      }
    }
    if (!found) {
      throw HiveError(
          'box ${CloudStreamManager.boxName} terbuka tipe tak dikenal');
    }
    final entries = switch (raw) {
      final List list => list,
      final Map map => [map],
      final String url => [
          {'url': url}
        ],
      _ => const [],
    };
    return [
      for (final r in entries)
        if (r is Map && r['url'] is String) RepoUrl(r['url'] as String),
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
      _safeRead(() => _readAniyomiRepoUrlsRaw(all: all), const []);

  List<RepoUrl> _readAniyomiRepoUrlsRaw({bool all = false}) =>
      Hive.isBoxOpen(_aniReposBoxName)
      ? _mine(
          all,
          ProfileSources.nsAniRepo,
          _repoBoxValues(_aniReposBoxName),
        ).map(RepoUrl.new).toList()
      : const [];

  /// Installed Aniyomi extension package names (empty when the box isn't open).
  List<String> _readAniyomiPkgs({bool all = false}) =>
      _safeRead(() => _readAniyomiPkgsRaw(all: all), const []);

  List<String> _readAniyomiPkgsRaw({bool all = false}) =>
      Hive.isBoxOpen(AniyomiExtensionService.installedBoxName)
      ? _mine(
          all,
          ProfileSources.nsAni,
          _installedKeys(AniyomiExtensionService.installedBoxName),
        )
      : const [];

  /// Tracked Mihon repo base URLs (empty when the box isn't open).
  List<RepoUrl> _readMihonRepoUrls({bool all = false}) =>
      _safeRead(() => _readMihonRepoUrlsRaw(all: all), const []);

  List<RepoUrl> _readMihonRepoUrlsRaw({bool all = false}) =>
      Hive.isBoxOpen(_mihonReposBoxName)
      ? _mine(
          all,
          ProfileSources.nsMihonRepo,
          _repoBoxValues(_mihonReposBoxName),
        ).map(RepoUrl.new).toList()
      : const [];

  /// Installed Mihon extension package names (empty when the box isn't open).
  List<String> _readMihonPkgs({bool all = false}) =>
      _safeRead(() => _readMihonPkgsRaw(all: all), const []);

  List<String> _readMihonPkgsRaw({bool all = false}) =>
      Hive.isBoxOpen(MihonExtensionService.installedBoxName)
      ? _mine(
          all,
          ProfileSources.nsMihon,
          _installedKeys(MihonExtensionService.installedBoxName),
        )
      : const [];

  List<RepoUrl> _readTsundokuRepoUrls({bool all = false}) =>
      _safeRead(() => _readTsundokuRepoUrlsRaw(all: all), const []);

  List<RepoUrl> _readTsundokuRepoUrlsRaw({bool all = false}) =>
      Hive.isBoxOpen(_tsundokuReposBoxName)
      ? _mine(
          all,
          ProfileSources.nsTsundokuRepo,
          _repoBoxValues(_tsundokuReposBoxName),
        ).map(RepoUrl.new).toList()
      : const [];

  List<String> _readTsundokuPkgs({bool all = false}) =>
      _safeRead(() => _readTsundokuPkgsRaw(all: all), const []);

  List<String> _readTsundokuPkgsRaw({bool all = false}) =>
      Hive.isBoxOpen(TsundokuExtensionService.installedBoxName)
      ? _mine(
          all,
          ProfileSources.nsTsundoku,
          _installedKeys(TsundokuExtensionService.installedBoxName),
        )
      : const [];

  /// Tracked LNReader repo index URLs (empty when the box isn't open).
  List<RepoUrl> _readIReaderRepoUrls({bool all = false}) =>
      _safeRead(() => _readIReaderRepoUrlsRaw(all: all), const []);

  List<RepoUrl> _readIReaderRepoUrlsRaw({bool all = false}) =>
      Hive.isBoxOpen(_ireaderReposBoxName)
      ? _mine(
          all,
          ProfileSources.nsIReaderRepo,
          _repoBoxValues(_ireaderReposBoxName),
        ).map(RepoUrl.new).toList()
      : const [];

  List<String> _readIReaderPkgs({bool all = false}) =>
      _safeRead(() => _readIReaderPkgsRaw(all: all), const []);

  List<String> _readIReaderPkgsRaw({bool all = false}) =>
      Hive.isBoxOpen(IReaderExtensionService.installedBoxName)
      ? _mine(
          all,
          ProfileSources.nsIReader,
          _installedKeys(IReaderExtensionService.installedBoxName),
        )
      : const [];

  List<RepoUrl> _readKotatsuRepoUrls({bool all = false}) =>
      _safeRead(() => _readKotatsuRepoUrlsRaw(all: all), const []);

  List<RepoUrl> _readKotatsuRepoUrlsRaw({bool all = false}) =>
      Hive.isBoxOpen(_kotatsuReposBoxName)
      ? _mine(
          all,
          ProfileSources.nsKotatsuRepo,
          _repoBoxValues(_kotatsuReposBoxName),
        ).map(RepoUrl.new).toList()
      : const [];

  List<String> _readKotatsuArtifacts({bool all = false}) =>
      _safeRead(() => _readKotatsuArtifactsRaw(all: all), const []);

  List<String> _readKotatsuArtifactsRaw({bool all = false}) =>
      Hive.isBoxOpen(KotatsuExtensionService.installedBoxName)
      ? _mine(
          all,
          ProfileSources.nsKotatsu,
          _installedKeys(KotatsuExtensionService.installedBoxName),
        )
      : const [];

  /// Tracked LNReader repo index URLs (empty when the box isn't open).
  List<RepoUrl> _readLnReaderRepoUrls({bool all = false}) =>
      _safeRead(() => _readLnReaderRepoUrlsRaw(all: all), const []);

  List<RepoUrl> _readLnReaderRepoUrlsRaw({bool all = false}) =>
      Hive.isBoxOpen(_lnrReposBoxName)
      ? _mine(
          all,
          ProfileSources.nsLnrRepo,
          _repoBoxValues(_lnrReposBoxName),
        ).map(RepoUrl.new).toList()
      : const [];

  /// Installed LNReader plugin ids (empty when the box isn't open).
  List<String> _readLnReaderPkgs({bool all = false}) =>
      _safeRead(() => _readLnReaderPkgsRaw(all: all), const []);

  List<String> _readLnReaderPkgsRaw({bool all = false}) =>
      Hive.isBoxOpen(LnReaderExtensionService.boxName)
      ? _mine(
          all,
          ProfileSources.nsLnr,
          _installedKeys(LnReaderExtensionService.boxName),
        )
      : const [];

  /// Reads the `provider_settings` Hive box as `{compositeKey: settingsMap}`.
  Map<String, dynamic> _readProviderSettings() =>
      _safeRead(_readProviderSettingsRaw, const {});

  Map<String, dynamic> _readProviderSettingsRaw() {
    if (!Hive.isBoxOpen(_psBoxName)) return const {};
    // Siklus84 jarum83: box terbuka Box<dynamic> bukan
    // Box<Map> membuat Hive.box<Map> throw lalu
    // _safeRead senyap {} — settings hilang dari backup
    // walau terbaca. Baca lewat tipe yang benar-benar
    // terbuka; nilai bukan Map di box dynamic dilewati,
    // tipe lain tetap throw HiveError ke _safeRead.
    for (final read in <Map<String, dynamic> Function()>[
      _readSettingsBox<Map>,
      _readSettingsBox<dynamic>,
      // Siklus98 jarum97: box provider_settings terbuka
      // Box<String>/Box<List> oleh jalur lain membuat
      // Map/dynamic throw HiveError lalu _safeRead senyap
      // {} — settings hilang dari backup walau terbaca
      // (nilai JSON map di Box<String>, List berisi Map
      // di Box<List>; bentuk defensif cs_repos siklus95).
      // Nilai rusak dilewati fail-closed lewat satu
      // definisi _settingsMap, jangan jadi settings palsu.
      // Merge tulis ke tipe itu tetap gagal jujur tercatat
      // (siklus78, tidak bisa menampung Map). Tipe lain
      // tetap throw HiveError ke _safeRead.
      _readSettingsBox<String>,
      _readSettingsBox<List>,
      // Siklus102 jarum101: box provider_settings terbuka
      // Box<int>/Box<bool>/Box<double>/Box<DateTime> oleh
      // jalur lain membuat Map/dynamic/String/List semua
      // throw HiveError lalu _safeRead senyap {} — settings
      // hilang dari backup walau terbaca. Nilai skalar
      // hanya bisa membawa settings lewat kunci composite
      // repoUrl::src::field; kunci bukan composite dan
      // nilai non-JSON dilewati fail-closed lewat satu
      // definisi _deepSettingsValue, jangan jadi settings
      // palsu. Merge tulis ke tipe itu tetap gagal jujur
      // tercatat (siklus78, tidak bisa menampung Map).
      _readSettingsScalarBox<int>,
      _readSettingsScalarBox<bool>,
      _readSettingsScalarBox<double>,
      _readSettingsScalarBox<DateTime>,
      // Siklus103 jarum102 (dedupe siklus106): box provider_settings terbuka
      // Box<num>/Box<Object> oleh jalur lain membuat semua
      // reader di atas throw HiveError lalu _safeRead senyap
      // {} — settings hilang dari backup walau terbaca.
      // Kunci composite saja, nilai lewat satu definisi
      // _deepSettingsValue fail-closed, jangan jadi palsu.
      // Merge tulis ke tipe itu tetap gagal jujur tercatat.
      _readSettingsScalarBox<num>,
      // Siklus107 jarum106: Box<Object> juga bisa membawa
      // nilai Map bentuk alami provider_settings; reader
      // composite skalar saja melewatinya senyap {}. Baca
      // kedua bentuk satu definisi gabungan, composite
      // skalar siklus103 tetap utuh, rusak fail-closed.
      _readSettingsScalarBox<Object>,
      // Siklus113: box provider_settings terbuka
      // Box<Object?> oleh jalur lain membuat semua reader
      // di atas throw HiveError lalu _safeRead senyap {}
      // settings hilang walau terbaca (pola settings_backup
      // siklus112). Bentuk Map alami + composite skalar
      // satu definisi gabungan, rusak fail-closed.
      _readSettingsScalarBox<Object?>,
    ]) {
      try {
        return read();
      } on HiveError {
        continue;
      }
    }
    throw HiveError('box $_psBoxName terbuka tipe tak dikenal');
  }

  Map<String, dynamic> _readSettingsBox<T>() {
    final box = Hive.box<T>(_psBoxName);
    final out = <String, dynamic>{};
    for (final k in box.keys) {
      final settings = _settingsMap(box.get(k));
      if (settings != null) out[k.toString()] = settings;
    }
    return out;
  }

  Map<String, dynamic> _readSettingsScalarBox<T>() {
    final box = Hive.box<T>(_psBoxName);
    // Siklus107 jarum106: Box<Object> juga membawa nilai
    // Map bentuk alami; gabung satu definisi di sini,
    // composite skalar siklus103 mengisi/menimpa field.
    final out = T == Object
        ? _readSettingsBox<Object>()
        : '$T' == 'Object?'
            ? _readSettingsBox<Object?>()
            : <String, dynamic>{};
    for (final k in box.keys) {
      if (k is! String) continue;
      final parts = k.split('::');
      if (parts.length < 3 || parts.any((part) => part.isEmpty)) continue;
      final (keep, value) = _deepSettingsValue(box.get(k));
      if (!keep) continue;
      final outer = parts.sublist(0, 2).join('::');
      final field = parts.sublist(2).join('::');
      final existing = out[outer];
      final settings = existing is Map<String, dynamic>
          ? existing
          : (out[outer] = <String, dynamic>{});
      settings[field] = value;
    }
    return out;
  }

  /// Satu definisi bentuk nilai settings yang sah: Map
  /// langsung, String JSON yang ter-decode jadi Map, atau
  /// List yang entri Map-nya digabung (entri bukan Map
  /// dilewati). Bentuk lain/rusak = null (fail-closed).
  Map<String, dynamic>? _settingsMap(Object? raw) {
    switch (raw) {
      case final Map map:
        return _stringKeyedMap(map);
      case final String text:
        try {
          final decoded = jsonDecode(text);
          return decoded is Map ? _stringKeyedMap(decoded) : null;
        } on FormatException {
          return null;
        }
      case final List list:
        final merged = <String, dynamic>{};
        for (final entry in list) {
          if (entry is Map) {
            merged.addAll(_stringKeyedMap(entry) ?? const {});
          }
        }
        return merged.isEmpty ? null : merged;
      default:
        return null;
    }
  }

  // Siklus99 jarum98: Map.from melempar TypeError (bukan
  // HiveError) untuk kunci non-String, lolos _safeRead dan
  // build() crash utuh. Satu definisi: hanya entri kunci
  // String yang sah, sisanya dilewati fail-closed; map
  // tanpa entri sah = null, nol settings palsu.
  Map<String, dynamic>? _stringKeyedMap(Map<dynamic, dynamic> map) {
    final out = <String, dynamic>{};
    for (final entry in map.entries) {
      final key = entry.key;
      if (key is! String) continue;
      // Siklus100 jarum99: nested Map/list-Map kunci
      // non-String lolos mentah lalu jsonEncode backup
      // melempar JsonUnsupportedObjectError. Sanitasi
      // rekursif satu definisi; nested tanpa entri sah
      // dilewati fail-closed, map kosong asli tetap {}.
      final (keep, value) = _deepSettingsValue(entry.value);
      if (keep) out[key] = value;
    }
    return out.isEmpty && map.isNotEmpty ? null : out;
  }

  (bool, Object?) _deepSettingsValue(Object? raw) {
    switch (raw) {
      case final Map map:
        final clean = _stringKeyedMap(map);
        return clean == null ? (false, null) : (true, clean);
      case final List list:
        final out = <dynamic>[];
        for (final entry in list) {
          final (keep, value) = _deepSettingsValue(entry);
          if (keep) out.add(value);
        }
        return (true, out);
      // Siklus101 jarum100: skalar non-JSON (DateTime Hive,
      // NaN/Infinity) lolos mentah lalu jsonEncode backup
      // melempar JsonUnsupportedObjectError. Hanya skalar
      // JSON finite yang sah; sisanya dilewati fail-closed.
      case null:
      case final String _:
      case final bool _:
        return (true, raw);
      case final num n:
        return n.isFinite ? (true, raw) : (false, null);
      default:
        return (false, null);
    }
  }
}
