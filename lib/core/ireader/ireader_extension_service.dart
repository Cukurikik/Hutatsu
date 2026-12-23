import 'dart:convert';
import 'dart:io';

import '../hive/safe_box.dart';
import '../profiles/profile_sources.dart';
import '../notify/global_messenger.dart';
import '../locator/service_locator.dart';
import '../dexgate/dex_install.dart';
import '../platform/platform_info.dart';
import '../dexgate/dex_trust.dart';
import '../models/source_pref.dart';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';

import '../aniyomi/aniyomi_repo.dart';
import '../provider/cf_solve_needed.dart';
import 'ireader_manager.dart';
import 'ireader_provider.dart';
import '../mihon/mihon_extension_service.dart' show githubMirrors;
import 'ireader_repo.dart';
import 'ireader_source_info.dart';
import 'ireader_update.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

export 'ireader_source_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Dart-side wrapper around the `hutatsu/ireader` [MethodChannel].
///
/// Structural twin of `AniyomiExtensionService`
/// (`lib/core/aniyomi/aniyomi_extension_service.dart`) — deliberately
/// duplicated rather than shared (spec Decision 3). Covers 6 of the 13
/// methods `IReaderBridge.attach()` exposes: `installExtension`,
/// `loadInstalled`, `listSources`, `getFilterList`, `hasSourceSettings`,
/// `openSourceSettings`. The other 7 (`getPopular`, `getLatest`, `search`,
/// `getDetails`, `getChapters`, `getPages`, `getImage`) are per-source data
/// calls that belong to `IReaderProvider` (`ireader_provider.dart`) — out of
/// scope here. All methods below are thin channel invocations; no caching or
/// business logic lives here.
///
/// [AniyomiRepoEntry] (`lib/core/aniyomi/aniyomi_repo.dart`) is reused
/// UNMODIFIED as the entry type, but the index is read by [IReaderRepo], not
/// `AniyomiRepo`: IReader repos publish `index.json` in a different shape (see
/// `ireader_repo.dart`).
class IReaderExtensionService {
  /// Optional install seams, used when [installFromRepo] is called
  /// without its per-call overrides. Production constructions pass
  /// none; backup restore goes through the service it was given, so
  /// a test can hand restore a service whose download succeeds and
  /// prove the TOFU refusal — not a network failure — is what
  /// records the failure (ronde 54 LOW-1).
  IReaderExtensionService({
    Future<void> Function(WebUrl url, String savePath)? downloader,
    Directory? apkDirectory,
    DexTrustPinStore? pinStore,
    ApkTrustInfoFetcher? trustInfoFetcher,
  }) : _downloaderOverride = downloader,
       _apkDirectoryOverride = apkDirectory,
       _pinStoreOverride = pinStore,
       _trustInfoFetcherOverride = trustInfoFetcher;

  final Future<void> Function(WebUrl url, String savePath)?
  _downloaderOverride;
  final Directory? _apkDirectoryOverride;
  final DexTrustPinStore? _pinStoreOverride;
  final ApkTrustInfoFetcher? _trustInfoFetcherOverride;

  static const MethodChannel _channel = MethodChannel('hutatsu/ireader');

  /// Hive box name used to persist installed pkg → apk-path entries so they
  /// can be reloaded on a cold start without re-downloading. Deliberately
  /// separate from `AniyomiExtensionService.installedBoxName`
  /// (`'aniyomi_installed'`) so the two extension families never collide.
  static const String installedBoxName = 'ireader_installed';

  /// Hive box of index NSFW labels, pkg -> bool, recorded at install
  /// time. The manifest flag alone is not the whole signal: an index
  /// that declares `nsfw: true` for an APK whose manifest says false
  /// must stay NSFW on every surface and across restarts, so the
  /// index label is persisted beside the install and [listSources]
  /// ORs the two (ronde 54 MEDIUM-2). A separate box, because the
  /// installed box's keys are read as package names by backup and
  /// the repo tab.
  static const String nsfwBoxName = 'ireader_nsfw';

  static Future<Box<dynamic>?> _nsfwBox() async {
    try {
      return Hive.isBoxOpen(nsfwBoxName)
          ? Hive.box<dynamic>(nsfwBoxName)
          : await openBoxSafely<dynamic>(nsfwBoxName);
    } catch (_) {
      return null;
    }
  }

  /// Records the index NSFW label for [pkg], sticky-OR: once any
  /// index has flagged the package, a later clean label does not
  /// clear it — only uninstall does. Returns the previous raw value
  /// so a failed load can roll the record back.
  static Future<Object?> _recordIndexNsfw(String pkg, bool nsfw) async {
    final box = await _nsfwBox();
    if (box == null) return null;
    final previous = box.get(pkg);
    // A stored true/malformed label is sticky; absent records this
    // index's label as-is (entry.nsfw is already fail-closed).
    await box.put(pkg, nsfw || (previous != null && previous != false));
    return previous;
  }

  static Future<void> _restoreIndexNsfw(String pkg, Object? previous) async {
    final box = await _nsfwBox();
    if (box == null) return;
    if (previous == null) {
      await box.delete(pkg);
    } else {
      await box.put(pkg, previous);
    }
  }

  /// Uninstalls [pkg]: drops its installed-box entry, then deletes the APK
  /// from disk.
  ///
  /// Order matters. The native `loadInstalled` walks the ireader directory and
  /// loads *every* `*.apk` it finds — it never consults the box — so an APK
  /// left on disk comes back on the next cold start and the source reappears
  /// as if the uninstall had failed. Deleting the box entry first means a
  /// process death between the two steps leaves an orphaned APK (reloadable,
  /// visible, retryable) rather than an entry pointing at a missing file
  /// (invisible in the list, with no tile left to uninstall from).
  ///
  /// Returns null on success, or a short human-readable reason on failure.
  /// Never throws: a failed uninstall must still leave the source list
  /// consistent, and the caller reports the reason to the user.
  static Future<String?> uninstall(String pkg, {Directory? ireaderDir}) async {
    String? apkPath;
    if (Hive.isBoxOpen(installedBoxName)) {
      final box = Hive.box<dynamic>(installedBoxName);
      apkPath = box.get(pkg) as String?;
      await box.delete(pkg);
    }
    // The box is only a convenience cache of the path, and it has been seen
    // empty for extensions that are demonstrably still installed and loading
    // (Hive boxes here get quarantined and reset on read errors). The APK name
    // is derived from the pkg at install time, so fall back to it rather than
    // reporting failure and leaving the file to resurrect the source.
    apkPath ??= await _conventionalApkPath(pkg, ireaderDir);
    String? failure;
    if (apkPath == null) {
      ErrorReporting.debug('uninstall $pkg: no apk found for pkg', context: 'ireader');
      failure = 'apk not found';
    } else {
      try {
        for (final candidate in [apkPath, '$apkPath.bak', '$apkPath.part']) {
          final f = File(candidate);
          if (await f.exists()) await f.delete();
        }
      } catch (e) {
        ErrorReporting.debug('uninstall $pkg: deleting $apkPath failed: $e', context: 'ireader');
        failure = '$e';
      }
    }
    // The pin goes even when the APK is already gone or undeletable
    // (R52 review MEDIUM-1): a stale pin makes the explicit uninstall
    // reset path a dead end, and a surviving file without a pin is
    // quarantined at boot instead of resurrecting silently.
    await DexTrustPinStore.shared().removePin(
      dexIdentity(DexEcosystem.ireader, pkg),
    );
    DexQuarantine.remove(dexIdentity(DexEcosystem.ireader, pkg));
    // The index NSFW label goes with the extension: a later clean
    // install of the same package starts from its own labels.
    final nsfwBox = await _nsfwBox();
    await nsfwBox?.delete(pkg);
    return failure;
  }

  /// `<appSupport>/ireader/<pkg>.apk` — the same path [installFromRepo] writes,
  /// or null when no such file exists.
  static Future<String?> _conventionalApkPath(
    String pkg,
    Directory? ireaderDir,
  ) async {
    try {
      final dir = ireaderDir ??
          Directory('${(await getApplicationSupportDirectory()).path}/ireader');
      final f = File('${dir.path}/$pkg.apk');
      return await f.exists() ? f.path : null;
    } catch (_) {
      return null;
    }
  }

  /// Loads and registers a single extension APK located at [apkPath].
  ///
  /// Throws a [PlatformException] with code `"LOAD"` when the APK is not a
  /// valid IReader novel extension or the lib version is out of range.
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
      ecosystem: DexEcosystem.ireader,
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
  Future<List<IReaderProvider>> acceptQuarantined(
    DexQuarantineEntry entry, {
    DexTrustPinStore? pinStore,
    IReaderManager? manager,
  }) async {
    // Defence in depth (ronde 54): only this ecosystem's identities
    // may be accepted here, whatever the caller hands over.
    if (!entry.identity.startsWith('ireader:') ||
        entry.reason == DexTrustReason.unreadable ||
        entry.hash.isEmpty) {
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
          .map((s) => IReaderProvider(info: s))
          .toList();
      if (providers.isEmpty) throw StateError('no sources');
      DexQuarantine.remove(entry.identity);
      final effectiveManager = manager ??
          (sl.isRegistered<IReaderManager>()
              ? sl.get<IReaderManager>()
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
        context: 'ireader',
      );
      return [];
    }
  }


  /// Returns all currently registered sources as a list of [IReaderSourceInfo].
  ///
  /// The native bridge serialises the list as a JSON string; this method
  /// deserialises it. Returns an empty list on any decoding failure.
  Future<List<IReaderSourceInfo>> listSources() async {
    final raw = await _channel.invokeMethod<String>('listSources');
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final nsfwBox = await _nsfwBox();
      return list.map((e) {
        final map = Map<String, dynamic>.from(e as Map);
        // Effective NSFW is the OR of every signal, fail-closed:
        // the manifest flag (only an explicit false is clean —
        // absent/malformed counts as NSFW) and the index label
        // recorded at install (absent/malformed likewise: a legacy
        // or quarantined install with no recorded index label is
        // NSFW until an index install records one). Every gating
        // surface reads info.nsfw, so the union lands here once.
        final manifestNsfw = map['nsfw'] != false;
        final indexNsfw = nsfwBox?.get(map['pkg']) != false;
        map['nsfw'] = manifestNsfw || indexNsfw;
        return IReaderSourceInfo.fromJson(map);
      }).toList();
    } catch (_) {
      return [];
    }
  }

  /// Returns the source's filter-list schema JSON (see `IReaderFilters`), or
  /// null when the source has no filters or any channel error occurs.
  Future<String?> getFilterList(SourceNumericId sourceId) async {
    try {
      return await _channel.invokeMethod<String>('getFilterList', {
        'sourceId': sourceId,
      });
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// The source's own web page for a chapter (or the novel, when
  /// [chapterUrl] is null) — asked of the extension instead of derived.
  ///
  /// Null when the source can't answer, so callers keep their existing
  /// baseUrl + url join as the fallback and nothing regresses if this fails.
  ///
  /// Worth the round trip because the stored url is not always the page: a
  /// source whose real slugs carry a rotating hash keeps a stable key instead
  /// and overrides the URL methods to build the real one. Joining by hand
  /// gives a 404 there.
  Future<String?> webUrl(
    SourceNumericId sourceId, {
    ShowUrl? novelUrl,
    ChapterUrl? chapterUrl,
  }) async {
    if ((novelUrl == null || novelUrl.isEmpty) &&
        (chapterUrl == null || chapterUrl.isEmpty)) {
      return null;
    }
    try {
      final result = await _channel.invokeMethod<String>('webUrl', {
        'sourceId': sourceId,
        'novelUrl': novelUrl,
        'chapterUrl': chapterUrl,
      });
      final u = result?.trim();
      // Only an http(s) page is useful to a browser, and this string comes
      // from a third-party extension — the same rule joinChapterUrl applies.
      if (u == null || !(u.startsWith('http://') || u.startsWith('https://'))) {
        return null;
      }
      return u;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Returns true when the native source with [sourceId] implements
  /// ConfigurableSource and has settings to show.
  ///
  /// Returns false on any channel error (source not found, not configurable).
  Future<bool> hasSourceSettings(SourceNumericId sourceId) async {
    try {
      final result = await _channel.invokeMethod<bool>('hasSourceSettings', {
        'sourceId': sourceId,
      });
      return result ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Launches the native IReaderSettingsActivity for the source with [sourceId].
  ///
  /// No-op (returns without error) when the source has no settings.
  Future<void> openSourceSettings(SourceNumericId sourceId) async {
    try {
      await _channel.invokeMethod<void>('openSourceSettings', {
        'sourceId': sourceId,
      });
    } on PlatformException catch (e) {
      ErrorReporting.debug('openSourceSettings($sourceId) failed: $e', context: 'ireader');
    }
  }

  /// Opens the native visible WebView (SourceWebViewActivity) so the user can
  /// complete a Cloudflare challenge for [url]. The `cf_clearance` cookie it
  /// captures is shared with the IReader OkHttp client, so the source loads
  /// afterwards. Best-effort — a missing channel (non-Android) is a silent no-op.
  ///
  /// Also drops [url]'s host from [CfSolveNeeded] on the way out. Without that
  /// the latch set when the challenge was first seen never lifts, and the
  /// resolver and matcher keep skipping the very source the user just solved —
  /// the WebView passes, the cookie lands, and nothing ever gets to use it.
  /// (The JS-provider path clears its own in `_solveCfImpl`; this is the same
  /// thing for the native ecosystems, which all come through here.)
  ///
  /// The native call resolves when the screen CLOSES, not on a verified
  /// clearance, so this also clears when the user simply backed out. That is
  /// self-correcting: the next request hits the challenge and re-flags it.
  static Future<void> solveCloudflare(WebUrl url) async {
    try {
      await _channel.invokeMethod<void>('solveCloudflare', {'url': url});
      final host = Uri.tryParse(url)?.host;
      if (host != null && host.isNotEmpty) CfSolveNeeded.clear(HostName(host));
    } on PlatformException catch (e) {
      ErrorReporting.debug('solveCloudflare failed: $e', context: 'ireader');
    } on MissingPluginException {
      // Non-Android host — no native solver.
    }
  }

  /// Opens the native WebView on [url] and leaves it open.
  ///
  /// The Cloudflare solver shares this screen but dismisses itself the moment a
  /// clearance lands, which is exactly wrong for a sign-in — so this asks for
  /// the mode that waits for the user instead. Returns as soon as the screen is
  /// launched; nothing waits on the login finishing.
  static Future<void> openSourceWebView(WebUrl url, {String? title}) async {
    try {
      await _channel.invokeMethod<void>('openSourceWebView', {
        'url': url,
        'title': title,
      });
    } on PlatformException catch (e) {
      ErrorReporting.debug('openSourceWebView failed: $e', context: 'ireader');
    } on MissingPluginException {
      // Non-Android host — no native WebView.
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
      ErrorReporting.debug('readSourceSettings($sourceId) failed: $e', context: 'ireader');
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
      ErrorReporting.debug('writeSourceSetting($key) failed: $e', context: 'ireader');
      return false;
    }
  }

  /// Downloads the extension APK from [entry.apkUrl], installs it, then
  /// builds a [IReaderProvider] for every new source in the package.
  ///
  /// Steps:
  /// 1. Download the APK to `<app-support>/ireader/<pkg>.apk` (or
  ///    [apkDirectory] when supplied, which is useful in tests).
  /// 2. Call [installExtension] over the native channel.
  /// 3. Call [listSources] and filter to sources whose [IReaderSourceInfo.pkg]
  ///    matches [entry.pkg].
  /// 4. Persist `pkg → apk path` in the `'ireader_installed'` Hive box so
  ///    [loadInstalled] can restore sources on the next cold start.
  /// 5. Register each new provider in the optional [manager] (falls back to
  ///    `GetIt.instance<IReaderManager>()` when the type is registered there).
  ///
  /// Returns `[]` on download/load failure and logs the error. Throws
  /// [DexTrustRefused] when the DEX trust gate refuses the file or the
  /// user declines its confirmation — the old version stays installed.
  ///
  /// [downloader] lets callers (and tests) substitute the download step without
  /// a real network connection. When omitted the method calls `sl<Dio>().download`.
  Future<List<IReaderProvider>> installFromRepo(
    AniyomiRepoEntry entry, {
    Dio? dio,
    Directory? apkDirectory,
    Future<void> Function(WebUrl url, String savePath)? downloader,
    IReaderManager? manager,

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
    final identity = dexIdentity(DexEcosystem.ireader, entry.pkg);
    return DexTrustLocks.run(identity, () async {
      final store =
          pinStore ?? _pinStoreOverride ?? DexTrustPinStore.shared();
      try {
        // Type gate (ronde 54): only IReader-shaped packages with
        // a supported libVersion install here. Wasu meta-adapters
        // are novelextension-shaped and install through the
        // Tsundoku path instead (owner decision 14 Dec 2026).
        if (!IReaderRepo.isInstallableEntry(entry)) {
          throw DexTrustRefused(
            DexTrustReason.unreadable,
            displayName: entry.name,
          );
        }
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
            return <IReaderProvider>[];
          }
          final mgr =
              manager ??
              (sl.isRegistered<IReaderManager>()
                  ? sl.get<IReaderManager>()
                  : null);
          if (deviceHas &&
              mgr != null &&
              !owners.isVisible(ProfileSources.nsIReader, entry.pkg)) {
            // Already on the device for another profile: turning it on
            // here needs no download — but a quarantined (unverified)
            // file must not slip in through the claim path.
            final quarantined = DexQuarantine.entriesFor(
              DexEcosystem.ireader,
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
                ecosystem: DexEcosystem.ireader,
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
            // This index's NSFW label joins the union too, and any
            // already-registered provider is re-registered with the
            // upgraded flag so surfaces gate on it immediately.
            await _recordIndexNsfw(entry.pkg, entry.nsfw);
            if (entry.nsfw) {
              mgr.registerAll([
                for (final p in mgr.allInstalled
                    .whereType<IReaderProvider>()
                    .where((p) => p.pkg == entry.pkg && !p.info.nsfw))
                  IReaderProvider(info: p.info.withNsfw(true)),
              ]);
            }
            await owners.addOwner(
              ProfileSources.nsIReader,
              entry.pkg,
              alreadyOnDevice: true,
            );
            return mgr.allInstalled
                .whereType<IReaderProvider>()
                .where((p) => p.pkg == entry.pkg)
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
        final effectiveApkDirectory = apkDirectory ?? _apkDirectoryOverride;
        if (effectiveApkDirectory != null) {
          apkDir = effectiveApkDirectory;
        } else {
          final support = await getApplicationSupportDirectory();
          apkDir = Directory('${support.path}/ireader');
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
          final effectiveDownloader = downloader ?? _downloaderOverride;
          if (effectiveDownloader != null) {
            await effectiveDownloader(WebUrl(entry.apkUrl), staging.path);
          } else {
            final effectiveDio = dio ?? sl.get<Dio>();
            await _downloadApk(effectiveDio, WebUrl(entry.apkUrl), staging.path);
          }

          // 3. Trust gate: hash + signer vs index/pin, TOFU confirmation.
          final oldPin = await store.pinFor(identity);
          final pin = await verifyStagedApk(
            ecosystem: DexEcosystem.ireader,
            pkg: entry.pkg,
            displayName: entry.name,
            entryCode: entry.code,
            signingKey: entry.signingKey,
            apkHash: entry.apkHash,
            staging: staging,
            store: store,
            confirm: confirm,
            trustInfoFetcher:
                trustInfoFetcher ?? _trustInfoFetcherOverride ?? apkTrustInfo,
            requireTrustInfo: PlatformInfo.system().isAndroid,
            repoLabel: Uri.tryParse(entry.apkUrl)?.host ?? '',
          );

          // 4. Swap into place, record the pin (the native loader gate
          // reads it), then load. A failed load restores file and pin.
          final backup = await swapStagedIntoPlace(staging, File(apkPath));
          await store.putPin(pin);
          // Record the index NSFW label before listSources ORs it
          // with the manifest flag; rolled back with file and pin
          // when the load fails.
          final previousNsfw = await _recordIndexNsfw(entry.pkg, entry.nsfw);
          List<IReaderProvider> providers;
          try {
            await installExtension(apkPath);
            providers = (await listSources())
                .where((s) => s.pkg == entry.pkg)
                .map((s) => IReaderProvider(info: s))
                .toList();
            if (providers.isEmpty) {
              throw StateError('extension produced no sources');
            }
          } catch (e) {
            await restoreAfterFailedLoad(File(apkPath), backup);
            await _restoreIndexNsfw(entry.pkg, previousNsfw);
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
              (sl.isRegistered<IReaderManager>()
                  ? sl.get<IReaderManager>()
                  : null);
          effectiveManager?.registerAll(providers);
          if (claim && owners != null) {
            await owners.addOwner(
              ProfileSources.nsIReader,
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
        ErrorReporting.debug('installFromRepo(${entry.pkg}) failed: $e\n$st', context: 'ireader');
        return <IReaderProvider>[];
      }
    });
  }

  /// Extension APKs are multi-MB, but the shared Dio is tuned for small API
  /// calls (8s receiveTimeout) — the #1 cause of "No source loaded" on the
  /// anime side was that timeout firing mid-download on slow connections (the
  /// tiny repo index still loads, so the list looks fine). Give the download a
  /// generous timeout, and if the direct raw.githubusercontent.com fetch fails
  /// (ISP blocks / rate limits), retry via a GitHub-raw mirror.
  static const Duration _apkDownloadTimeout = Duration(minutes: 3);

  /// The shared Dio connects in 8s, which is right for browsing — a search
  /// fans out across every source, so a host that won't answer should be
  /// dropped fast. It's wrong for an install: that's one deliberate tap the
  /// user is waiting on, and a repo whose APKs live off-site (Keiyoushi now
  /// redirects to GitHub Releases) makes the phone establish TWO connections,
  /// each rolling that dice on a weak signal.
  static const Duration _apkConnectTimeout = Duration(seconds: 30);

  Future<void> _downloadApk(Dio dio, WebUrl url, String savePath) async {
    final opts = Options(
      receiveTimeout: _apkDownloadTimeout,
      sendTimeout: _apkDownloadTimeout,
      connectTimeout: _apkConnectTimeout,
    );
    // Try the direct URL first, then every GitHub-raw mirror in turn. Some
    // phones/ISPs block raw.githubusercontent.com but can reach the CDNs/proxies,
    // and any single mirror can be missing a file, so we fall through the
    // whole list — same rationale as the anime download path.
    final urls = <String>[url, ...githubMirrors(url)];
    Object? lastError;
    for (final u in urls) {
      try {
        await downloadDexFileCapped(dio, u, savePath, options: opts);
        return; // first success wins
      } on DioException catch (e) {
        lastError = e;
        ErrorReporting.debug(
          '[ireader] download mirror failed '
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
  Future<List<IReaderUpdate>> checkRepoForUpdates(
    RepoUrl repoUrl,
    Map<String, int> installedCodes, {
    Future<List<AniyomiRepoEntry>> Function(RepoUrl url)? fetchIndex,
  }) async {
    final fetch = fetchIndex ?? IReaderRepo.fetchIndex;
    final entries = await fetch(repoUrl);
    final out = <IReaderUpdate>[];
    for (final e in entries) {
      final installed = installedCodes[e.pkg];
      if (installed != null && e.code > installed) {
        out.add(
          IReaderUpdate(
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

