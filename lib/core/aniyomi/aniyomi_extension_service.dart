import 'dart:convert';
import 'dart:io';

import '../profiles/profile_sources.dart';
import '../notify/global_messenger.dart';
import '../locator/service_locator.dart' show sl;

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';

import '../dexgate/dex_install.dart';
import '../platform/platform_info.dart';
import '../dexgate/dex_trust.dart';
import '../models/source_pref.dart';
import 'aniyomi_manager.dart' show AniyomiManager;
import 'aniyomi_provider.dart';
import 'aniyomi_repo.dart';
import 'aniyomi_source_info.dart';
import 'aniyomi_update.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

export 'aniyomi_source_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Dart-side wrapper around the `hutatsu/aniyomi` [MethodChannel].
///
/// Mirrors the three methods exposed by `AniyomiBridge.attach()` on the
/// Android side. All methods are thin channel invocations; no caching or
/// business logic lives here.
class AniyomiExtensionService {
  static const MethodChannel _channel = MethodChannel('hutatsu/aniyomi');

  /// Hive box name used to persist installed pkg → apk-path entries so they
  /// can be reloaded on a cold start without re-downloading.
  static const String installedBoxName = 'aniyomi_installed';

  /// Loads and registers a single extension APK located at [apkPath].
  ///
  /// Throws a [PlatformException] with code `"LOAD"` when the APK is not a
  /// valid Aniyomi anime extension or the lib version is out of range.
  Future<void> installExtension(String apkPath) async {
    await _channel.invokeMethod<void>('installExtension', {'apkPath': apkPath});
  }

  /// Loads every `*.apk` found in [dir] and registers them. When [files]
  /// is given (boot trust verification), only those file names load;
  /// quarantined/foreign files stay unloaded.
  Future<void> loadInstalled(String dir, {List<String>? files}) async {
    await _channel.invokeMethod<void>('loadInstalled', {
      'dir': dir,
      'files': ?files,
    });
  }

  /// Signer fingerprints + permissions of an APK, read natively without
  /// executing it. Null when the archive cannot be parsed.
  Future<ApkTrustInfo?> apkTrustInfo(String apkPath) async {
    try {
      final raw = await _channel.invokeMethod<Object?>('apkTrustInfo', {
        'apkPath': apkPath,
      });
      return ApkTrustInfo.fromChannel(raw);
    } catch (_) {
      return null;
    }
  }

  /// Boot trust verification for the installed directory: returns the
  /// file names that may load, quarantines the rest for the sources UI.
  Future<List<String>> verifyInstalled(
    Directory dir, {
    DexTrustPinStore? pinStore,
    ApkTrustInfoFetcher? trustInfoFetcher,
  }) async {
    final verified = await verifyInstalledApkDir(
      ecosystem: DexEcosystem.aniyomi,
      dir: dir,
      store: pinStore ?? DexTrustPinStore.shared(),
      trustInfoFetcher: trustInfoFetcher ?? apkTrustInfo,
      requireTrustInfo: PlatformInfo.system().isAndroid,
    );
    return [for (final f in verified) f.path.split('/').last];
  }

  /// Explicit per-extension acceptance of a quarantined legacy/mismatched
  /// file: pins it as legacy-origin and loads it. Returns its providers,
  /// or [] when the load fails (pin rolled back, still quarantined).
  Future<List<AniyomiProvider>> acceptQuarantined(
    DexQuarantineEntry entry, {
    DexTrustPinStore? pinStore,
    AniyomiManager? manager,
  }) async {
    // Unreadable is a hard reject: never pin it, not even briefly before
    // a load attempt rolls back (R52 review MEDIUM-3).
    if (entry.reason == DexTrustReason.unreadable || entry.hash.isEmpty) {
      return [];
    }
    final store = pinStore ?? DexTrustPinStore.shared();
    final oldPin = await store.pinFor(entry.identity);
    final pin = DexTrustPin(
      identity: entry.identity,
      hash: entry.hash,
      signers: entry.signers,
      code: entry.code,
      origin: entry.reason == DexTrustReason.legacyUnpinned ||
              entry.reason == DexTrustReason.pinStoreCorrupt
          ? DexTrustOrigin.legacy
          : DexTrustOrigin.userConfirmed,
      pinnedAtMs: store.clock.now().millisecondsSinceEpoch,
    );
    await store.putPin(pin);
    try {
      await installExtension(entry.filePath);
      final pkg = entry.identity.split(':').last;
      final providers = (await listSources())
          .where((s) => s.pkg == pkg)
          .map((s) => AniyomiProvider(info: s))
          .toList();
      if (providers.isEmpty) throw StateError('no sources');
      DexQuarantine.remove(entry.identity);
      final effectiveManager = manager ??
          (sl.isRegistered<AniyomiManager>()
              ? sl.get<AniyomiManager>()
              : null);
      effectiveManager?.registerAll(providers);
      return providers;
    } catch (e) {
      if (oldPin != null) {
        await store.putPin(oldPin);
      } else {
        await store.removePin(entry.identity);
      }
      ErrorReporting.debug(
        'acceptQuarantined failed',
        context: 'aniyomi',
      );
      return [];
    }
  }

  /// Uninstalls [pkg] completely: installed-box entry, APK file, and its
  /// trust pin. (The repo tab used to leave the APK behind, so the
  /// extension resurrected at boot.) Callers handle profile ownership:
  /// only call this when no profile keeps the extension.
  static Future<void> uninstallExtension(
    String pkg, {
    Directory? apkDirectory,
    DexTrustPinStore? pinStore,
  }) async {
    String? apkPath;
    if (Hive.isBoxOpen(installedBoxName)) {
      final box = Hive.box<dynamic>(installedBoxName);
      apkPath = box.get(pkg) as String?;
      await box.delete(pkg);
    }
    // The box is only a cache of the path and has been seen empty for
    // extensions still on disk: fall back to the conventional install
    // path (the real UI callers pass no directory) so the APK and its
    // .bak cannot resurrect at boot (R52 review HIGH-1/MEDIUM-1).
    final paths = <String>{?apkPath};
    if (isSafeDexIdentityPart(pkg)) {
      Directory? dir = apkDirectory;
      if (dir == null) {
        try {
          final support = await getApplicationSupportDirectory();
          dir = Directory('${support.path}/aniyomi');
        } catch (_) {
          dir = null;
        }
      }
      if (dir != null) paths.add('${dir.path}/$pkg.apk');
    }
    for (final path in paths) {
      for (final candidate in [path, '$path.bak', '$path.part']) {
        try {
          final f = File(candidate);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
    await (pinStore ?? DexTrustPinStore.shared()).removePin(
      dexIdentity(DexEcosystem.aniyomi, pkg),
    );
    DexQuarantine.remove(dexIdentity(DexEcosystem.aniyomi, pkg));
  }

  /// Returns all currently registered sources as a list of [AniyomiSourceInfo].
  ///
  /// The native bridge serialises the list as a JSON string; this method
  /// deserialises it. Returns an empty list on any decoding failure.
  Future<List<AniyomiSourceInfo>> listSources() async {
    final raw = await _channel.invokeMethod<String>('listSources');
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => AniyomiSourceInfo.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Returns the source's filter-list schema JSON (see [AniyomiFilters]), or
  /// null when the source has no filters or any channel error occurs.
  Future<String?> getFilterList(SourceNumericId sourceId) async {
    try {
      return await _channel.invokeMethod<String>(
        'getFilterList',
        {'sourceId': sourceId},
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Returns true when the native source with [sourceId] implements
  /// ConfigurableAnimeSource and has settings to show.
  ///
  /// Returns false on any channel error (source not found, not configurable).
  Future<bool> hasSourceSettings(SourceNumericId sourceId) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'hasSourceSettings',
        {'sourceId': sourceId},
      );
      return result ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Launches the native AniyomiSettingsActivity for the source with [sourceId].
  ///
  /// No-op (returns without error) when the source has no settings.
  Future<void> openSourceSettings(SourceNumericId sourceId) async {
    try {
      await _channel.invokeMethod<void>('openSourceSettings', {'sourceId': sourceId});
    } on PlatformException catch (e) {
      ErrorReporting.debug('openSourceSettings($sourceId) failed: $e', context: 'aniyomi');
    }
  }

  /// The source's own settings as data, so the app can draw them itself.
  ///
  /// Empty when the source has none. Never throws: a source that blows up while
  /// declaring its settings returns null, and the caller falls back to the
  /// native screen ([openSourceSettings]) rather than showing an empty page for
  /// a source that does have settings.
  Future<List<SourcePref>?> readSourceSettings(SourceNumericId sourceId) async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>(
        'readSourceSettings',
        {'sourceId': sourceId},
      );
      return SourcePref.listFrom(raw);
    } catch (e) {
      ErrorReporting.debug('readSourceSettings($sourceId) failed: $e', context: 'aniyomi');
      return null;
    }
  }

  /// Apply one setting. False when the source refused it or the key is gone.
  ///
  /// The write runs through the source's own change listener on the native
  /// side, so a source that reacts to a setting — a domain switcher, a language
  /// toggle — reacts exactly as it would on its own screen.
  Future<bool> writeSourceSetting(
    SourceNumericId sourceId,
    String key,
    Object? value,
  ) async {
    try {
      final ok = await _channel.invokeMethod<bool>('writeSourceSetting', {
        'sourceId': sourceId,
        'key': key,
        'value': value,
      });
      return ok ?? false;
    } catch (e) {
      ErrorReporting.debug('writeSourceSetting($key) failed: $e', context: 'aniyomi');
      return false;
    }
  }

  /// Downloads the extension APK from [entry.apkUrl], installs it, then
  /// builds an [AniyomiProvider] for every new source in the package.
  ///
  /// Steps:
  /// 1. Download the APK to `<app-support>/aniyomi/<pkg>.apk` (or
  ///    [apkDirectory] when supplied, which is useful in tests).
  /// 2. Call [installExtension] over the native channel.
  /// 3. Call [listSources] and filter to sources whose [AniyomiSourceInfo.pkg]
  ///    matches [entry.pkg].
  /// 4. Persist `pkg → apk path` in the `'aniyomi_installed'` Hive box so
  ///    [loadInstalled] can restore providers on the next cold start.
  /// 5. Register each new provider in the optional [manager] (falls back to
  ///    `GetIt.instance<AniyomiManager>()` when the type is registered there).
  ///
  /// Returns `[]` on download/load failure and logs the error. Throws
  /// [DexTrustRefused] when the DEX trust gate refuses the file or the
  /// user declines its confirmation — the old version stays installed.
  ///
  /// [downloader] lets callers (and tests) substitute the download step without
  /// a real network connection. When omitted the method calls `sl<Dio>().download`.
  Future<List<AniyomiProvider>> installFromRepo(
    AniyomiRepoEntry entry, {
    Dio? dio,
    Directory? apkDirectory,
    Future<void> Function(WebUrl url, String savePath)? downloader,
    AniyomiManager? manager,

    /// Add it to the active profile's list. Updates of an extension someone
    /// already has pass false, so they can't hand it to the wrong profile.
    bool claim = true,

    /// DEX trust gate (ronde 52): explicit user confirmation for TOFU /
    /// signer-change / unsigned-update challenges. Null (auto-update,
    /// backup restore) means such installs are refused, never silent.
    DexTrustConfirm? confirm,
    DexTrustPinStore? pinStore,
    ApkTrustInfoFetcher? trustInfoFetcher,
  }) {
    final identity = dexIdentity(DexEcosystem.aniyomi, entry.pkg);
    return DexTrustLocks.run(identity, () async {
      final store = pinStore ?? DexTrustPinStore.shared();
      try {
        // Profiles: the APK is installed once for the whole device.
        final owners = sl.isRegistered<ProfileSources>()
            ? sl.get<ProfileSources>()
            : null;
        final deviceHas =
            Hive.isBoxOpen(installedBoxName) &&
            Hive.box<dynamic>(installedBoxName).containsKey(entry.pkg);
        if (claim && owners != null) {
          if (owners.isLocked) {
            showGlobalSnack("This profile uses the main profile's sources.");
            return <AniyomiProvider>[];
          }
          final mgr =
              manager ??
              (sl.isRegistered<AniyomiManager>()
                  ? sl.get<AniyomiManager>()
                  : null);
          if (deviceHas &&
              mgr != null &&
              !owners.isVisible(ProfileSources.nsAni, entry.pkg)) {
            // Already on the device for another profile: turning it on
            // here needs no download — but a quarantined (unverified)
            // file must not slip in through the claim path.
            final quarantined = DexQuarantine.entriesFor(
              DexEcosystem.aniyomi,
            ).where((e) => e.identity == identity).firstOrNull;
            if (quarantined != null) {
              if (quarantined.reason == DexTrustReason.unreadable) {
                throw DexTrustRefused(
                  quarantined.reason,
                  displayName: entry.name,
                );
              }
              final challenge = DexTrustChallenge(
                identity: identity,
                ecosystem: DexEcosystem.aniyomi,
                displayName: entry.name,
                reason: quarantined.reason,
                oldCode: 0,
                newCode: quarantined.code,
                hash: quarantined.hash,
                signers: quarantined.signers,
                permissions: quarantined.permissions,
              );
              if (confirm == null || !await confirm(challenge)) {
                throw DexTrustRefused(
                  quarantined.reason,
                  displayName: entry.name,
                );
              }
              final providers = await acceptQuarantined(
                quarantined,
                pinStore: store,
                manager: mgr,
              );
              if (providers.isEmpty) return providers;
            }
            await owners.addOwner(
              ProfileSources.nsAni,
              entry.pkg,
              alreadyOnDevice: true,
            );
            return mgr.allInstalled
                .whereType<AniyomiProvider>()
                .where((p) => p.info.pkg == entry.pkg)
                .toList();
          }
        }
        if (!entry.apkUrl.startsWith('https://')) {
          // DEX code is never fetched over plaintext.
          throw DexTrustRefused(
            DexTrustReason.unreadable,
            displayName: entry.name,
          );
        }
        // 1. Resolve the APK save directory.
        final Directory apkDir;
        if (apkDirectory != null) {
          apkDir = apkDirectory;
        } else {
          final support = await getApplicationSupportDirectory();
          apkDir = Directory('${support.path}/aniyomi');
        }
        await apkDir.create(recursive: true);
        final apkPath = '${apkDir.path}/${entry.pkg}.apk';
        final staging = File('$apkPath.part');
        if (await staging.exists()) {
          try {
            await staging.delete();
          } catch (_) {}
        }

        try {
          // 2. Download to staging — the installed file stays untouched
          // until the new one is verified (and confirmed, when needed).
          if (downloader != null) {
            await downloader(WebUrl(entry.apkUrl), staging.path);
          } else {
            final effectiveDio = dio ?? sl.get<Dio>();
            await _downloadApk(effectiveDio, WebUrl(entry.apkUrl), staging.path);
          }

          // 3. Trust gate: hash + signer vs index/pin, TOFU confirmation.
          final oldPin = await store.pinFor(identity);
          final pin = await verifyStagedApk(
            ecosystem: DexEcosystem.aniyomi,
            pkg: entry.pkg,
            displayName: entry.name,
            entryCode: entry.code,
            signingKey: entry.signingKey,
            apkHash: entry.apkHash,
            staging: staging,
            store: store,
            confirm: confirm,
            trustInfoFetcher: trustInfoFetcher ?? apkTrustInfo,
            requireTrustInfo: PlatformInfo.system().isAndroid,
            repoLabel: Uri.tryParse(entry.apkUrl)?.host ?? '',
          );

          // 4. Swap into place, record the pin (the native loader gate
          // reads it), then load. A failed load restores file and pin.
          final backup = await swapStagedIntoPlace(staging, File(apkPath));
          await store.putPin(pin);
          List<AniyomiProvider> providers;
          try {
            await installExtension(apkPath);
            providers = (await listSources())
                .where((s) => s.pkg == entry.pkg)
                .map((s) => AniyomiProvider(info: s))
                .toList();
            if (providers.isEmpty) {
              throw StateError('extension produced no sources');
            }
          } catch (e) {
            await restoreAfterFailedLoad(File(apkPath), backup);
            if (oldPin != null) {
              await store.putPin(oldPin);
            } else {
              await store.removePin(identity);
            }
            rethrow;
          }
          await discardBackup(backup);
          DexQuarantine.remove(identity);

          // 5. Persist pkg → apk path so loadInstalled can restore on
          // next boot, register providers, and claim for the profile.
          if (Hive.isBoxOpen(installedBoxName)) {
            await Hive.box<dynamic>(installedBoxName).put(entry.pkg, apkPath);
          }
          final effectiveManager = manager ??
              (sl.isRegistered<AniyomiManager>()
                  ? sl.get<AniyomiManager>()
                  : null);
          effectiveManager?.registerAll(providers);
          if (claim && owners != null) {
            await owners.addOwner(
              ProfileSources.nsAni,
              entry.pkg,
              alreadyOnDevice: deviceHas,
            );
          }
          return providers;
        } finally {
          try {
            if (await staging.exists()) await staging.delete();
          } catch (_) {}
        }
      } on DexTrustRefused {
        rethrow;
      } catch (e, st) {
        ErrorReporting.debug('installFromRepo(${entry.pkg}) failed: $e\n$st', context: 'aniyomi');
        return <AniyomiProvider>[];
      }
    });
  }

  /// Extension APKs are multi-MB, but the shared Dio is tuned for small API
  /// calls (8s receiveTimeout) — the #1 cause of "No source loaded" was that
  /// timeout firing mid-download on slow connections (the tiny repo index
  /// still loads, so the list looks fine). Give the download a generous
  /// timeout, and if the direct raw.githubusercontent.com fetch fails (ISP
  /// blocks / rate limits), retry via the jsDelivr GitHub CDN mirror.
  static const Duration _apkDownloadTimeout = Duration(minutes: 3);

  /// Same reasoning as the transfer timeout above, for the CONNECT phase: 8s
  /// suits a search fanning out across sources, not one install the user is
  /// sat waiting on — and a mirror retry means several connections to make.
  static const Duration _apkConnectTimeout = Duration(seconds: 30);

  Future<void> _downloadApk(Dio dio, WebUrl url, String savePath) async {
    final opts = Options(
      receiveTimeout: _apkDownloadTimeout,
      sendTimeout: _apkDownloadTimeout,
      connectTimeout: _apkConnectTimeout,
    );
    // Try the direct URL first, then every GitHub-raw mirror in turn. Some
    // phones/ISPs block raw.githubusercontent.com but can reach the CDNs/proxies
    // (confirmed: OnePlus/Android 16 blocks GitHub raw, reaches jsDelivr), and
    // any single mirror can be missing a file (jsDelivr 404'd a salmanbappi apk
    // that exists on GitHub), so we fall through the whole list.
    final urls = <String>[url, ...githubMirrors(url)];
    Object? lastError;
    for (final u in urls) {
      try {
        await downloadDexFileCapped(dio, u, savePath, options: opts);
        return; // first success wins
      } on DioException catch (e) {
        lastError = e;
        ErrorReporting.debug(
          '[aniyomi] download mirror failed '
          '(${e.response?.statusCode ?? e.type}): $u',
        );
      }
    }
    throw lastError ?? Exception('all download mirrors failed');
  }

  /// Read-only check: fetches [repoUrl]'s index and returns updates for every
  /// installed package whose repo `code` is newer than [installedCodes]. Never
  /// throws — a failed fetch degrades to an empty list. Does NOT download APKs.
  /// Ronde 55: fetch failures THROW. Returning [] here made a
  /// dead repo indistinguishable from "up to date" in every
  /// manager/UI above; managers catch, keep their previous
  /// update list, and mark the check unknown. No repo URL is
  /// logged (user data; ronde 50 lesson).
  Future<List<AniyomiUpdate>> checkRepoForUpdates(
    RepoUrl repoUrl,
    Map<String, int> installedCodes, {
    Future<List<AniyomiRepoEntry>> Function(RepoUrl url)? fetchIndex,
  }) async {
    final fetch = fetchIndex ?? AniyomiRepo.fetchIndex;
    final entries = await fetch(repoUrl);
    final out = <AniyomiUpdate>[];
    for (final e in entries) {
      final installed = installedCodes[e.pkg];
      if (installed != null && e.code > installed) {
        out.add(
          AniyomiUpdate(
            pkg: e.pkg,
            name: e.name,
            installedCode: installed,
            availableCode: e.code,
            availableVersion: e.version,
            entry: e,
          ),
        );
      }
    }
    return out;
  }
}

/// Rewrites a `raw.githubusercontent.com` URL to its jsDelivr CDN equivalent,
/// which is often reachable where GitHub raw is ISP-blocked or rate-limited.
/// Returns null for non-GitHub-raw URLs (nothing to mirror).
///
/// `raw.githubusercontent.com/<owner>/<repo>/<ref>/<path…>`
///   → `cdn.jsdelivr.net/gh/<owner>/<repo>@<ref>/<path…>`
String? jsdelivrMirror(WebUrl url) {
  final u = Uri.tryParse(url);
  if (u == null || u.host != 'raw.githubusercontent.com') return null;
  final segs = u.pathSegments;
  if (segs.length < 4) return null;
  final owner = segs[0];
  final repo = segs[1];
  final ref = segs[2];
  final path = segs.sublist(3).join('/');
  return 'https://cdn.jsdelivr.net/gh/$owner/$repo@$ref/$path';
}

/// GitHub-raw download mirrors, tried in order after the direct fetch fails
/// (some phones/ISPs block raw.githubusercontent.com but reach these). Returns
/// an empty list for non-GitHub-raw URLs. jsDelivr is a CDN mirror (can lag or
/// miss files); gh-proxy and statically proxy the LIVE raw URL 1:1, so they
/// serve anything GitHub raw has — the reliable fallback when jsDelivr 404s.
List<String> githubMirrors(WebUrl url) {
  final u = Uri.tryParse(url);
  if (u == null || u.host != 'raw.githubusercontent.com') return const [];
  final segs = u.pathSegments;
  if (segs.length < 4) return const [];
  final owner = segs[0];
  final repo = segs[1];
  final ref = segs[2];
  final path = segs.sublist(3).join('/');
  return [
    'https://cdn.jsdelivr.net/gh/$owner/$repo@$ref/$path',
    'https://gh-proxy.com/$url',
    'https://cdn.statically.io/gh/$owner/$repo/$ref/$path',
  ];
}
