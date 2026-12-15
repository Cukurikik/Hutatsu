import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../aniyomi/aniyomi_extension_service.dart';
import '../aniyomi/aniyomi_repo.dart';
import '../aniyomi/aniyomi_update.dart';
import '../cache/index_cache.dart';
import '../dexgate/dex_trust.dart';
import '../di/injector.dart';
import '../ireader/ireader_extension_service.dart';
import '../ireader/ireader_manager.dart';
import '../kotatsu/kotatsu_extension_service.dart';
import '../kotatsu/kotatsu_manager.dart';
import '../kotatsu/kotatsu_update.dart';
import '../lnreader/lnreader_manager.dart';
import '../mangayomi/mangayomi_manager.dart';
import '../mihon/mihon_extension_service.dart';
import '../mihon/mihon_manager.dart';
import '../mihon/mihon_update.dart';
import '../nuvio/nuvio_manager.dart';
import '../platform/platform_info.dart';
import '../profiles/profile_sources.dart';
import '../provider/cloudstream_provider.dart';
import '../provider/provider_manager.dart';
import '../provider/provider_registry.dart';
import '../provider/provider_repo_registry.dart';
import '../seanime/seanime_manager.dart';
import '../shosetsu/shosetsu_manager.dart';
import '../hayase/hayase_manager.dart';
import '../echo/echo_manager.dart';
import '../stremio/stremio_manager.dart';
import '../tsundoku/tsundoku_extension_service.dart';
import '../tsundoku/tsundoku_manager.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../../l10n/l10n.dart';
import '../ui/global_messenger.dart';
import 'update_service.dart';

/// Background auto-updater for installed extensions across every
/// ecosystem (ronde 55: native JS, CloudStream, Aniyomi, Mihon,
/// Tsundoku, IReader, Mangayomi, LNReader, Nuvio, SeAnime and
/// Stremio manifest refresh; ronde 56 adds Shosetsu as the
/// twelfth; ronde 57 adds Kotatsu as the thirteenth; ronde 58
/// adds Hayase as the fourteenth; ronde 59 adds Echo index
/// refresh as the fifteenth).
/// Before ronde 55 only native JS,
/// CloudStream and Aniyomi updated in the background.
///
/// Rules, identical for every ecosystem:
/// * Only the ACTIVE profile's repos/extensions are fetched or
///   touched. Another profile's list is never fetched at boot.
/// * Only repos that actually carry an installed/active
///   extension are fetched; suggestion/directory entries are
///   never fetched in the background, and nothing new is ever
///   installed or switched on.
/// * JS ecosystems update only on a strictly newer version; a
///   same-version payload swap is never installed silently.
/// * DEX ecosystems go through the ronde-52 trust gate with
///   `claim: false, confirm: null`: signer/hash changes are
///   deferred to explicit confirmation in Sources, hard rejects
///   are not presented as confirmable, and the working version
///   stays installed either way.
/// * One repo/extension failing never cancels the rest; the
///   returned count is only what actually updated.
/// * A deferred DEX update is not re-downloaded or re-notified
///   while its identity + available code + index signer/hash
///   fingerprint is unchanged (hashed meta in the index cache,
///   no URL stored).
///
/// Every step is best-effort and wrapped so it can NEVER throw
/// or break startup. [shouldContinue] lets the caller stop the
/// run between ecosystems/extensions when the user turns the
/// auto-update toggle off mid-run.
class ExtensionAutoUpdater {
  ExtensionAutoUpdater._();

  static const Map<String, String> _dexRepoBoxes = {
    'aniyomi': 'aniyomi_repos',
    'mihon': 'mihon_repos',
    'tsundoku': 'tsundoku_repos',
    'ireader': 'ireader_repos',
    'kotatsu': 'kotatsu_repos',
  };
  static const String _lnrReposBox = 'lnreader_repos';

  /// Updates deferred by the DEX trust gate in the last run:
  /// they need explicit user verification in Sources and were
  /// NOT installed. Hard rejects are not counted here.
  static int deferredTrustCount = 0;

  static bool Function()? _shouldContinue;
  static bool get _go => _shouldContinue?.call() ?? true;

  static Future<int> run({
    PlatformInfo? platform,
    bool Function()? shouldContinue,
  }) async {
    deferredTrustCount = 0;
    _shouldContinue = shouldContinue;
    var updated = 0;
    try {
      final android = (platform ?? PlatformInfo.system()).isAndroid;
      if (_go) updated += await _updateNative();
      if (_go) updated += await _updateMangayomi();
      if (_go) updated += await _updateLnReader();
      if (_go) updated += await _updateNuvio();
      if (_go) updated += await _updateSeanime();
      if (_go) updated += await _updateShosetsu();
      if (_go) updated += await _updateHayase();
      if (_go) updated += await _updateEcho();
      if (_go) updated += await _updateStremio();
      if (android && _go) updated += await _updateCloudStream();
      if (android && _go) updated += await _updateAniyomi();
      if (android && _go) updated += await _updateMihon();
      if (android && _go) updated += await _updateTsundoku();
      if (android && _go) updated += await _updateIReader();
      if (android && _go) updated += await _updateKotatsu();
    } finally {
      _shouldContinue = null;
    }
    if (deferredTrustCount > 0) {
      final ctx = rootNavigatorKey.currentContext;
      if (ctx != null && ctx.mounted) {
        showGlobalSnack(ctx.l10n.dexTrustUpdateDeferred);
      }
    }
    return updated;
  }

  static ProfileSources? get _profiles =>
      sl.isRegistered<ProfileSources>() ? sl<ProfileSources>() : null;

  static List<String> _visibleRepoUrls(String box, String namespace) {
    if (!Hive.isBoxOpen(box)) return const [];
    final urls = Hive.box<String>(box).values
        .where((u) => u.trim().isNotEmpty)
        .toList();
    final p = _profiles;
    return p == null ? urls : p.ownedOf(namespace, urls);
  }

  // ---- native JS -------------------------------------------------

  static Future<int> _updateNative() async {
    if (!sl.isRegistered<ProviderReposRegistry>() ||
        !sl.isRegistered<ProviderRegistry>()) {
      return 0;
    }
    try {
      final repos = sl<ProviderReposRegistry>();
      final registry = sl<ProviderRegistry>();
      final installed = <String, ProviderRegistryEntry>{
        for (final e in registry.getAll())
          ProviderRegistry.providerKey(e.originRepoUrl, SourceId(e.name)): e,
      };
      if (installed.isEmpty) return 0;
      var count = 0;
      for (final tracked in repos.getAll()) {
        if (!_go) break;
        final hasInstalled = installed.keys.any(
          (k) => k.startsWith('${tracked.url}::'),
        );
        if (!hasInstalled) continue;
        ProviderRepo repo;
        try {
          repo = await repos.fetchAndCache(tracked.url, claim: false);
        } catch (_) {
          continue;
        }
        for (final source in repo.sources) {
          if (!_go) break;
          final entry = installed[ProviderRegistry.providerKey(
            RepoUrl(repo.url),
            SourceId(source.id),
          )];
          if (entry == null) continue;
          if (!isProviderVersionNewer(source.version, entry.version)) {
            continue;
          }
          try {
            await registry.install(
              sourceId: SourceId(source.id),
              fileUrl: DownloadUrl(repos.resolveFileUrl(repo, source)),
              logoUrl: ImageUrl(
                ProviderReposRegistry.resolveLogoUrl(repo, source) ?? '',
              ),
              repoUrl: RepoUrl(repo.url),
              displayName: source.name,
              version: source.version,
              force: true,
              claim: false,
            );
            count++;
          } catch (_) {
            /* keep the working version */
          }
        }
      }
      return count;
    } catch (_) {
      return 0;
    }
  }

  // ---- Mangayomi -------------------------------------------------

  static Future<int> _updateMangayomi() async {
    if (!sl.isRegistered<MangayomiManager>()) return 0;
    try {
      final mgr = sl<MangayomiManager>();
      final installedKeys = {for (final i in mgr.installed) i.source.key};
      if (installedKeys.isEmpty) return 0;
      var count = 0;
      for (final repo in mgr.repositories) {
        if (!_go) break;
        final known = mgr.catalogueFor(repo);
        final carriesInstalled =
            known.isEmpty ||
            known.any((s) => installedKeys.contains(s.key));
        if (!carriesInstalled) continue;
        try {
          await mgr.refreshRepository(repo);
        } catch (_) {
          continue;
        }
        for (final source in mgr.updates) {
          if (!_go) break;
          if ('${source.repository}' != '$repo') continue;
          try {
            await mgr.install(source, background: true);
            count++;
          } catch (_) {
            /* keep the working version */
          }
        }
      }
      return count;
    } catch (_) {
      return 0;
    }
  }

  // ---- LNReader --------------------------------------------------

  static Future<int> _updateLnReader() async {
    if (!sl.isRegistered<LnReaderManager>()) return 0;
    try {
      final mgr = sl<LnReaderManager>();
      final installed = {for (final m in mgr.installedMetas()) m.id: m};
      if (installed.isEmpty) return 0;
      final urls = _visibleRepoUrls(_lnrReposBox, ProfileSources.nsLnrRepo);
      var count = 0;
      for (final url in urls) {
        if (!_go) break;
        final known = mgr.catalogueFor(url);
        if (known.isNotEmpty &&
            !known.any((m) => installed.containsKey(m.id))) {
          continue;
        }
        try {
          final entries = await mgr.service.fetchIndex(ApiUrl(url));
          mgr.recordCatalogue(url, entries);
          for (final meta in entries) {
            if (!_go) break;
            final current = installed[meta.id];
            if (current == null) continue;
            if (UpdateService.compareVersions(meta.version, current.version) <=
                0) {
              continue;
            }
            try {
              await mgr.install(meta, background: true);
              installed[meta.id] = meta;
              count++;
            } catch (_) {
              /* keep the working version */
            }
          }
        } catch (_) {
          continue;
        }
      }
      return count;
    } catch (_) {
      return 0;
    }
  }

  // ---- Nuvio / SeAnime -------------------------------------------

  static Future<int> _updateNuvio() async {
    if (!sl.isRegistered<NuvioManager>()) return 0;
    try {
      final mgr = sl<NuvioManager>();
      var count = 0;
      for (final repo in mgr.repos) {
        if (!_go) break;
        if (!repo.scrapers.any(repo.isUserEnabled)) continue;
        count += await mgr.refreshRepo(
          repo.key,
          force: false,
          background: true,
        );
      }
      return count;
    } catch (_) {
      return 0;
    }
  }

  static Future<int> _updateSeanime() async {
    if (!sl.isRegistered<SeanimeManager>()) return 0;
    try {
      final mgr = sl<SeanimeManager>();
      var count = 0;
      for (final repo in mgr.repos) {
        if (!_go) break;
        if (!repo.extensions.any(repo.isUserEnabled)) continue;
        count += await mgr.refreshRepo(
          repo.key,
          force: false,
          background: true,
        );
      }
      return count;
    } catch (_) {
      return 0;
    }
  }

  static Future<int> _updateShosetsu() async {
    if (!sl.isRegistered<ShosetsuManager>()) return 0;
    try {
      final mgr = sl<ShosetsuManager>();
      var count = 0;
      for (final repo in mgr.repos) {
        if (!_go) break;
        if (!repo.scripts.any(repo.isUserEnabled)) continue;
        count += await mgr.refreshRepo(
          repo.key,
          force: false,
          background: true,
        );
      }
      return count;
    } catch (_) {
      return 0;
    }
  }

  static Future<int> _updateHayase() async {
    if (!sl.isRegistered<HayaseManager>()) return 0;
    try {
      final mgr = sl<HayaseManager>();
      var count = 0;
      for (final repo in mgr.repos) {
        if (!_go) break;
        if (!repo.extensions.any(repo.isUserEnabled)) continue;
        count += await mgr.refreshRepo(
          repo.key,
          force: false,
          background: true,
        );
      }
      return count;
    } catch (_) {
      return 0;
    }
  }

  /// Echo: refresh the index only. A new extension APK is
  /// never downloaded or installed in the background; updating
  /// one is explicit in Sources, through the DEX gate.
  static Future<int> _updateEcho() async {
    if (!sl.isRegistered<EchoManager>()) return 0;
    try {
      final mgr = sl<EchoManager>();
      var count = 0;
      for (final repo in mgr.repos) {
        if (!_go) break;
        if (!repo.extensions.any(repo.isUserEnabled)) continue;
        count += await mgr.refreshRepo(
          repo.key,
          force: false,
          background: true,
        );
      }
      return count;
    } catch (_) {
      return 0;
    }
  }

  // ---- Stremio ---------------------------------------------------

  static Future<int> _updateStremio() async {
    if (!sl.isRegistered<StremioManager>()) return 0;
    try {
      final mgr = sl<StremioManager>();
      var count = 0;
      for (final installation in mgr.installations) {
        if (!_go) break;
        if (installation.id == StremioManager.defaultMetadataId) continue;
        try {
          if (await mgr.refreshInstallation(installation.id)) count++;
        } catch (_) {
          /* keep the stored snapshot */
        }
      }
      return count;
    } catch (_) {
      return 0;
    }
  }

  // ---- CloudStream -----------------------------------------------

  static Future<int> _updateCloudStream() async {
    if (!sl.isRegistered<CloudStreamManager>()) return 0;
    try {
      final mgr = sl<CloudStreamManager>();
      final pendingBefore = mgr.pendingTrustConfirmations;
      var count = 0;
      for (final group in mgr.repoGroups) {
        if (!_go) break;
        if (group.url.isEmpty || group.sources.isEmpty) continue;
        try {
          count += await mgr.updateRepo(group.url);
        } catch (_) {
          /* skip this repo */
        }
      }
      // Only deferrals NEW in this run notify (ronde 55 fix):
      // a pending confirmation the user already knows about —
      // including one restored after a restart — must not
      // re-snackbar every day while nothing re-downloads.
      deferredTrustCount += newDeferredCount(
        pendingBefore,
        mgr.pendingTrustConfirmations,
      );
      return count;
    } catch (_) {
      return 0;
    }
  }

  // ---- DEX family ------------------------------------------------

  /// `ecosystem\0pkg\0<sha256 of the full identity>`: the
  /// prefix is what lets [_clearDeferred] actually clear one
  /// package's fingerprints (ronde 55 fix — it was a no-op, so
  /// a confirmed-then-downgraded update stayed silently
  /// skipped until the cap aged it out). The stored value
  /// still carries no URL; signer/hash stay hashed.
  static String _deferredFingerprint(
    String ecosystem,
    String pkg,
    int availableCode,
    ({IntegrityField signer, IntegrityField hash}) entry,
  ) {
    final digest = sha256
        .convert(
          utf8.encode(
            '$ecosystem\u0000$pkg\u0000$availableCode\u0000'
            '${entry.signer.value ?? (entry.signer.malformed ? 'malformed' : '')}'
            '\u0000${entry.hash.value ?? (entry.hash.malformed ? 'malformed' : '')}',
          ),
        )
        .toString();
    return '$ecosystem\u0000$pkg\u0000$digest';
  }

  static Set<String> _deferredSeen() {
    final meta = IndexCache.shared.getMeta('dex-deferred');
    return <String>{
      if (meta?['seen'] is List)
        for (final v in meta!['seen'] as List) '$v',
    };
  }

  /// True when this exact update was already deferred by the
  /// gate in an earlier run: do not re-download or re-notify.
  static bool _alreadyDeferred(String fingerprint) =>
      _deferredSeen().contains(fingerprint);

  /// Recorded ONLY after a deferrable gate refusal, so a
  /// transient download failure still retries next run and a
  /// successful install never blocks a future update.
  static Future<void> _recordDeferred(String fingerprint) async {
    final seen = _deferredSeen()..add(fingerprint);
    final trimmed = seen.toList();
    if (trimmed.length > 256) {
      trimmed.removeRange(0, trimmed.length - 256);
    }
    await IndexCache.shared.putMeta('dex-deferred', {'seen': trimmed});
  }

  static Future<void> _clearDeferred(
    String ecosystem,
    String pkg,
  ) async {
    // A successful install makes this package's old deferral
    // fingerprints meaningless: clear them by prefix so the
    // same update is not silently skipped after a later
    // manual downgrade. Legacy unprefixed fingerprints (pre-fix
    // format) cannot be attributed and age out via the cap.
    final prefix = '$ecosystem\u0000$pkg\u0000';
    final seen = _deferredSeen();
    final kept = seen.where((f) => !f.startsWith(prefix)).toList();
    if (kept.length == seen.length) return;
    await IndexCache.shared.putMeta('dex-deferred', {'seen': kept});
  }

  /// How many pending-trust updates in [after] were not already
  /// pending in [before] (same plugin + online version + URL).
  @visibleForTesting
  static int newDeferredCount(
    List<CsUpdate> before,
    List<CsUpdate> after,
  ) => after.where((u) => !before.any(u.sameUpdateAs)).length;

  @visibleForTesting
  static String deferredFingerprintForTest(
    String ecosystem,
    String pkg,
    int availableCode,
    AniyomiRepoEntry entry,
  ) => _deferredFingerprint(ecosystem, pkg, availableCode, (
    signer: entry.signingKey,
    hash: entry.apkHash,
  ));

  @visibleForTesting
  static Future<void> recordDeferredForTest(String fingerprint) =>
      _recordDeferred(fingerprint);

  @visibleForTesting
  static Future<void> clearDeferredForTest(
    String ecosystem,
    String pkg,
  ) => _clearDeferred(ecosystem, pkg);

  @visibleForTesting
  static bool alreadyDeferredForTest(String fingerprint) =>
      _alreadyDeferred(fingerprint);

  static Future<int> _updateDex<U>({
    required String ecosystem,
    required String repoNamespace,
    required bool Function(String pkg) owns,
    required Map<String, int> installedCodes,
    required Future<void> Function(List<String> urls) checkAll,
    required List<U> Function(String url) updatesFor,
    required String Function(U update) pkgOf,
    required int Function(U update) availableCodeOf,
    required ({IntegrityField signer, IntegrityField hash}) Function(
      U update,
    )
    entryOf,
    required Future<bool> Function(U update) install,
    required void Function(String pkg) clearUpdatesForPkg,
  }) async {
    try {
      final ownedInstalled = installedCodes.keys.where(owns).toSet();
      if (ownedInstalled.isEmpty) return 0;
      final urls = _visibleRepoUrls(
        _dexRepoBoxes[ecosystem]!,
        repoNamespace,
      );
      if (urls.isEmpty) return 0;
      await checkAll(urls);
      var count = 0;
      for (final url in urls) {
        if (!_go) break;
        for (final update in List<U>.from(updatesFor(url))) {
          if (!_go) break;
          final pkg = pkgOf(update);
          if (!ownedInstalled.contains(pkg)) continue;
          final fingerprint = _deferredFingerprint(
            ecosystem,
            pkg,
            availableCodeOf(update),
            entryOf(update),
          );
          if (_alreadyDeferred(fingerprint)) {
            // Same deferred update as a previous run: the index
            // check above was cached, and we neither download
            // the APK again nor notify again. It stays visible
            // in Sources via the manager's update list. But a
            // fingerprint is only recorded AFTER a deferrable
            // refusal below, so reaching here with a recorded
            // fingerprint means it really was deferred before.
            continue;
          }
          try {
            final ok = await install(update);
            if (ok) {
              clearUpdatesForPkg(pkg);
              await _clearDeferred(ecosystem, pkg);
              count++;
            }
          } on DexTrustRefused catch (e) {
            if (e.isDeferrable) {
              deferredTrustCount++;
              await _recordDeferred(fingerprint);
            }
            // Hard rejects are neither counted nor confirmable.
          } catch (_) {
            /* keep the working version */
          }
        }
      }
      return count;
    } catch (_) {
      return 0;
    }
  }

  static Future<int> _updateAniyomi() async {
    if (!sl.isRegistered<AniyomiManager>()) return 0;
    final mgr = sl<AniyomiManager>();
    final svc = AniyomiExtensionService();
    return _updateDex<AniyomiUpdate>(
      ecosystem: 'aniyomi',
      repoNamespace: ProfileSources.nsAniRepo,
      owns: mgr.owns,
      installedCodes: mgr.installedCodes,
      checkAll: (urls) =>
          mgr.checkAllUpdates(urls.map(RepoUrl.new).toList(), force: true),
      updatesFor: (url) => mgr.updatesFor(WebUrl(url)),
      pkgOf: (u) => u.pkg,
      availableCodeOf: (u) => u.availableCode,
      entryOf: (u) => (signer: u.entry.signingKey, hash: u.entry.apkHash),
      install: (u) async =>
          (await svc.installFromRepo(u.entry, manager: mgr, claim: false))
              .isNotEmpty,
      clearUpdatesForPkg: mgr.clearUpdatesForPkg,
    );
  }

  static Future<int> _updateMihon() async {
    if (!sl.isRegistered<MihonManager>()) return 0;
    final mgr = sl<MihonManager>();
    final svc = MihonExtensionService();
    return _updateDex<MihonUpdate>(
      ecosystem: 'mihon',
      repoNamespace: ProfileSources.nsMihonRepo,
      owns: mgr.owns,
      installedCodes: mgr.installedCodes,
      checkAll: (urls) =>
          mgr.checkAllUpdates(urls.map(RepoUrl.new).toList(), force: true),
      updatesFor: (url) => mgr.updatesFor(WebUrl(url)),
      pkgOf: (u) => u.pkg,
      availableCodeOf: (u) => u.availableCode,
      entryOf: (u) => (signer: u.entry.signingKey, hash: u.entry.apkHash),
      install: (u) async =>
          (await svc.installFromRepo(u.entry, manager: mgr, claim: false))
              .isNotEmpty,
      clearUpdatesForPkg: mgr.clearUpdatesForPkg,
    );
  }

  static Future<int> _updateTsundoku() async {
    if (!sl.isRegistered<TsundokuManager>()) return 0;
    final mgr = sl<TsundokuManager>();
    final svc = TsundokuExtensionService();
    return _updateDex<MihonUpdate>(
      ecosystem: 'tsundoku',
      repoNamespace: ProfileSources.nsTsundokuRepo,
      owns: mgr.owns,
      installedCodes: mgr.installedCodes,
      checkAll: (urls) =>
          mgr.checkAllUpdates(urls.map(RepoUrl.new).toList(), force: true),
      updatesFor: (url) => mgr.updatesFor(WebUrl(url)),
      pkgOf: (u) => u.pkg,
      availableCodeOf: (u) => u.availableCode,
      entryOf: (u) => (signer: u.entry.signingKey, hash: u.entry.apkHash),
      install: (u) async =>
          (await svc.installFromRepo(u.entry, manager: mgr, claim: false))
              .isNotEmpty,
      clearUpdatesForPkg: mgr.clearUpdatesForPkg,
    );
  }

  static Future<int> _updateIReader() async {
    if (!sl.isRegistered<IReaderManager>()) return 0;
    final mgr = sl<IReaderManager>();
    final svc = IReaderExtensionService();
    return _updateDex<MihonUpdate>(
      ecosystem: 'ireader',
      repoNamespace: ProfileSources.nsIReaderRepo,
      owns: mgr.owns,
      installedCodes: mgr.installedCodes,
      checkAll: (urls) =>
          mgr.checkAllUpdates(urls.map(RepoUrl.new).toList(), force: true),
      updatesFor: (url) => mgr.updatesFor(WebUrl(url)),
      pkgOf: (u) => u.pkg,
      availableCodeOf: (u) => u.availableCode,
      entryOf: (u) => (signer: u.entry.signingKey, hash: u.entry.apkHash),
      install: (u) async =>
          (await svc.installFromRepo(u.entry, manager: mgr, claim: false))
              .isNotEmpty,
      clearUpdatesForPkg: mgr.clearUpdatesForPkg,
    );
  }

  static Future<int> _updateKotatsu() async {
    if (!sl.isRegistered<KotatsuManager>()) return 0;
    final mgr = sl<KotatsuManager>();
    final svc = KotatsuExtensionService();
    return _updateDex<KotatsuUpdate>(
      ecosystem: 'kotatsu',
      repoNamespace: ProfileSources.nsKotatsuRepo,
      owns: mgr.owns,
      installedCodes: mgr.installedCodes,
      checkAll: (urls) =>
          mgr.checkAllUpdates(urls.map(RepoUrl.new).toList(), force: true),
      updatesFor: (url) => mgr.updatesFor(WebUrl(url)),
      pkgOf: (u) => u.artifactKey,
      availableCodeOf: (u) => u.availableCode,
      // No signingKey exists for a plugin JAR; the index hash
      // is consistency only, so a changed hash defers to
      // explicit confirmation in Sources (ronde 57).
      entryOf: (u) => (
        signer: const IntegrityField.absent(),
        hash: u.entry.sha256,
      ),
      install: (u) async =>
          (await svc.installFromRepo(u.entry, manager: mgr, claim: false))
              .isNotEmpty,
      clearUpdatesForPkg: mgr.clearUpdatesForArtifact,
    );
  }
}
