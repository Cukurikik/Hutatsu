import 'package:hive/hive.dart';

import '../aniyomi/aniyomi_extension_service.dart';
import '../aniyomi/aniyomi_update.dart';
import '../dexgate/dex_trust.dart';
import '../di/injector.dart';
import '../platform/platform_info.dart';
import '../provider/cloudstream_provider.dart';
import '../provider/provider_manager.dart';
import '../provider/provider_registry.dart';
import '../provider/provider_repo_registry.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../../l10n/l10n.dart';
import '../ui/global_messenger.dart';

/// Background auto-updater for installed extensions across all three ecosystems
/// (Zangetsu JS, CloudStream `.cs3`, Aniyomi). Reuses each ecosystem's existing
/// update path — the same code the Sources screen's "Update" buttons call.
///
/// Every step is best-effort and wrapped so it can NEVER throw or break startup:
/// a source that fails to update simply keeps its working version. Returns the
/// total number of extensions actually updated.
class ExtensionAutoUpdater {
  ExtensionAutoUpdater._();

  // The Aniyomi repo-URL box (defined in features/sources/aniyomi_repo_tab.dart
  // as kAniyomiReposBoxName). Hardcoded here to avoid a core→features import.
  static const String _aniyomiReposBox = 'aniyomi_repos';

  /// Updates deferred by the DEX trust gate in the last run: they need
  /// explicit user verification in Sources and were NOT installed.
  static int deferredTrustCount = 0;

  static Future<int> run({PlatformInfo? platform}) async {
    deferredTrustCount = 0;
    var updated = 0;
    updated += await _updateHutatsu();
    // CloudStream + Aniyomi are Android-only; their managers aren't registered
    // elsewhere, so guard on registration rather than platform.
    updated += await _updateCloudStream(platform: platform);
    updated += await _updateAniyomi(platform: platform);
    if (deferredTrustCount > 0) {
      // One honest deferred notice, never a dialog from the background.
      final ctx = rootNavigatorKey.currentContext;
      if (ctx != null && ctx.mounted) showGlobalSnack(ctx.l10n.dexTrustUpdateDeferred);
    }
    return updated;
  }

  /// JS providers: re-fetch each tracked repo's manifest, then force-reinstall
  /// only the installed sources whose version went up. Mirrors
  /// SourcesBloc._onRepoUpdated, minus the UI.
  static Future<int> _updateHutatsu() async {
    if (!sl.isRegistered<ProviderReposRegistry>() ||
        !sl.isRegistered<ProviderRegistry>()) {
      return 0;
    }
    try {
      final repos = sl<ProviderReposRegistry>();
      final registry = sl<ProviderRegistry>();
      var count = 0;
      for (final tracked in repos.getAllRaw()) {
        ProviderRepo repo;
        try {
          repo = await repos.fetchAndCache(tracked.url, claim: false);
        } catch (_) {
          continue; // repo unreachable → leave its sources as-is
        }
        final installed = <String, ProviderRegistryEntry>{
          for (final e in registry.getAllInstalled())
            ProviderRegistry.providerKey(e.originRepoUrl, SourceId(e.name)): e,
        };
        for (final source in repo.sources) {
          final entry =
              installed[ProviderRegistry.providerKey(RepoUrl(repo.url), SourceId(source.id))];
          if (entry == null) continue;
          if (!isProviderVersionNewer(source.version, entry.version)) continue;
          try {
            await registry.install(
              sourceId: SourceId(source.id),
              fileUrl: DownloadUrl(repos.resolveFileUrl(repo, source)),
              logoUrl: ImageUrl(ProviderReposRegistry.resolveLogoUrl(repo, source) ?? ''),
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

  /// CloudStream: updateRepo() re-fetches + reinstalls only changed plugins and
  /// returns how many it updated.
  static Future<int> _updateCloudStream({PlatformInfo? platform}) async {
    if (!((platform ?? PlatformInfo.system()).isAndroid) ||
        !sl.isRegistered<CloudStreamManager>()) {
      return 0;
    }
    try {
      final mgr = sl<CloudStreamManager>();
      final urls = <String>{
        for (final g in mgr.repoGroups)
          if (g.url.isNotEmpty) g.url,
      };
      var count = 0;
      for (final url in urls) {
        try {
          count += await mgr.updateRepo(WebUrl(url));
        } catch (_) {
          /* skip this repo */
        }
      }
      // Hash-changed .cs3 updates are deferred by the gate, not installed.
      deferredTrustCount += mgr.pendingTrustConfirmations.length;
      return count;
    } catch (_) {
      return 0;
    }
  }

  /// Aniyomi: detect updates across its repos, then install each via the same
  /// installFromRepo() the Sources screen uses.
  static Future<int> _updateAniyomi({PlatformInfo? platform}) async {
    if (!((platform ?? PlatformInfo.system()).isAndroid) || !sl.isRegistered<AniyomiManager>()) {
      return 0;
    }
    try {
      final repoUrls = Hive.isBoxOpen(_aniyomiReposBox)
          ? Hive.box<String>(_aniyomiReposBox).values.toList()
          : const <String>[];
      if (repoUrls.isEmpty) return 0;
      final mgr = sl<AniyomiManager>();
      await mgr.checkAllUpdates((repoUrls).map(RepoUrl.new).toList(), force: true);
      final svc = AniyomiExtensionService();
      var count = 0;
      for (final url in repoUrls) {
        for (final update in List<AniyomiUpdate>.from(mgr.updatesFor(WebUrl(url)))) {
          try {
            final res = await svc.installFromRepo(
              update.entry,
              manager: mgr,
              claim: false,
            );
            if (res.isNotEmpty) {
              mgr.clearUpdatesForPkg(update.pkg);
              count++;
            }
          } on DexTrustRefused {
            // Signer changed / unverifiable: keep the working version and
            // defer to explicit user verification in Sources.
            deferredTrustCount++;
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
}
