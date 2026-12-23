import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';

import '../dexgate/dex_install.dart';
import '../dexgate/dex_trust.dart';
import '../locator/service_locator.dart' show sl;
import '../aniyomi/aniyomi_source_info.dart' show normalizeAniyomiBaseUrl;
import '../hive/safe_box.dart';
import '../mihon/mihon_extension_service.dart' show githubMirrors;
import '../models/source_pref.dart';
import '../profiles/profile_sources.dart';
import '../provider/cf_solve_needed.dart';
import '../notify/global_messenger.dart';
import 'kotatsu_manager.dart';
import 'kotatsu_provider.dart';
import 'kotatsu_repo.dart';
import 'kotatsu_repo_url.dart';
import 'kotatsu_source_info.dart';
import 'kotatsu_update.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

export 'kotatsu_source_info.dart';

/// Dart side of the `hutatsu/kotatsu` channel (ronde 57):
/// classic plugin-JAR install behind the ronde-52 DEX gate,
/// boot verification, source listing with the NSFW union, and
/// per-source settings. One artifact = hundreds of sources;
/// ownership and pins are per artifact, enable/NSFW per source.
class KotatsuExtensionService {
  KotatsuExtensionService({
    Future<void> Function(WebUrl url, String savePath)? downloader,
    Directory? jarDirectory,
    DexTrustPinStore? pinStore,
  }) : _downloaderOverride = downloader,
       _jarDirectoryOverride = jarDirectory,
       _pinStoreOverride = pinStore;

  final Future<void> Function(WebUrl url, String savePath)?
  _downloaderOverride;
  final Directory? _jarDirectoryOverride;
  final DexTrustPinStore? _pinStoreOverride;

  static const MethodChannel _channel = MethodChannel('hutatsu/kotatsu');

  /// artifactKey -> JSON record {path,pkg,repoTag,version,code,name}
  static const String installedBoxName = 'kotatsu_installed';

  /// `<artifactKey>/<runtimeKey>` -> bool index NSFW label,
  /// sticky-OR, removed only on uninstall of the artifact.
  static const String nsfwBoxName = 'kotatsu_nsfw';

  static Future<Box<dynamic>?> _nsfwBox() async {
    try {
      return Hive.isBoxOpen(nsfwBoxName)
          ? Hive.box<dynamic>(nsfwBoxName)
          : await openBoxSafely<dynamic>(nsfwBoxName);
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? installedRecord(String artifactKey) {
    if (!Hive.isBoxOpen(installedBoxName)) return null;
    final raw = Hive.box<dynamic>(installedBoxName).get(artifactKey);
    if (raw is String) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in jsonDecode', context: 'kotatsu'); }
    }
    return null;
  }

  static List<String> installedArtifactKeys() {
    if (!Hive.isBoxOpen(installedBoxName)) return const [];
    return Hive.box<dynamic>(
      installedBoxName,
    ).keys.map((e) => '$e').toList();
  }

  /// Records index labels for every manga source of [entry],
  /// sticky-OR per source. Returns previous raw values for
  /// rollback when the load fails.
  static Future<Map<String, Object?>> _recordIndexNsfw(
    KotatsuRepoEntry entry,
  ) async {
    final box = await _nsfwBox();
    final previous = <String, Object?>{};
    if (box == null) return previous;
    for (final s in entry.sources) {
      if (s.novel) continue;
      final key = '${entry.artifactKey}/${s.runtimeKey}';
      final old = box.get(key);
      previous[key] = old;
      await box.put(key, s.nsfw || (old != null && old != false));
    }
    return previous;
  }

  static Future<void> _restoreIndexNsfw(
    Map<String, Object?> previous,
  ) async {
    final box = await _nsfwBox();
    if (box == null) return;
    for (final e in previous.entries) {
      if (e.value == null) {
        await box.delete(e.key);
      } else {
        await box.put(e.key, e.value);
      }
    }
  }

  /// Uninstalls one artifact: installed record, JAR (+.bak/.part),
  /// pin, quarantine, NSFW labels, enabled set. Other artifacts
  /// and other ecosystems are untouched. Never throws.
  static Future<String?> uninstall(
    String artifactKey, {
    Directory? kotatsuDir,
  }) async {
    String? jarPath;
    if (Hive.isBoxOpen(installedBoxName)) {
      jarPath = installedRecord(artifactKey)?['path'] as String?;
      await Hive.box<dynamic>(installedBoxName).delete(artifactKey);
    }
    if (jarPath == null) {
      try {
        final dir =
            kotatsuDir ??
            Directory(
              '${(await getApplicationSupportDirectory()).path}/kotatsu',
            );
        final f = File('${dir.path}/$artifactKey.jar');
        if (await f.exists()) jarPath = f.path;
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in f.exists', context: 'kotatsu'); }
    }
    String? failure;
    if (jarPath != null) {
      try {
        for (final candidate in [jarPath, '$jarPath.bak', '$jarPath.part']) {
          final f = File(candidate);
          if (await f.exists()) await f.delete();
        }
      } catch (e) {
        failure = '$e';
      }
    }
    await DexTrustPinStore.shared().removePin(kotatsuIdentity(artifactKey));
    DexQuarantine.remove(kotatsuIdentity(artifactKey));
    final nsfwBox = await _nsfwBox();
    if (nsfwBox != null) {
      final prefix = '$artifactKey/';
      for (final key in nsfwBox.keys.map((e) => '$e').toList()) {
        if (key.startsWith(prefix)) await nsfwBox.delete(key);
      }
    }
    await KotatsuManager.forgetEnabled(artifactKey);
    // Native registry + stale oat: the bridge drops the artifact
    // and its optimized-dex cache so an update/uninstall cannot
    // resurrect old code under the same file name.
    try {
      await _channel.invokeMethod<void>('uninstallExtension', {
        'artifactKey': artifactKey,
        // A real uninstall also drops per-source settings prefs;
        // rollback unregisters (below) must not, the old version
        // is about to run again with its settings intact.
        'clearSettings': true,
      });
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in invokeMethod uninstallExtension', context: 'kotatsu'); }
    return failure;
  }

  Future<void> installExtension(String jarPath, String artifactKey) async {
    await _channel.invokeMethod<void>('installExtension', {
      'jarPath': jarPath,
      'artifactKey': artifactKey,
    });
  }

  Future<void> loadInstalled(String dir, {List<String>? files}) async {
    await _channel.invokeMethod<void>('loadInstalled', {
      'dir': dir,
      'files': ?files,
    });
  }

  Future<List<String>> verifyInstalled(
    Directory dir, {
    DexTrustPinStore? pinStore,
  }) async {
    final verified = await verifyInstalledJarDir(
      dir: dir,
      store: pinStore ?? _pinStoreOverride ?? DexTrustPinStore.shared(),
    );
    return [for (final f in verified) f.path.split('/').last];
  }

  /// Drops the native registry entry for [artifactKey] without
  /// touching settings prefs. Rollback paths use this so code
  /// that was just rolled back cannot keep running in-process
  /// under the old provider's channel key (review R57 MEDIUM-3:
  /// one Kotatsu registry entry is hundreds of sources).
  static Future<void> _unregisterNative(String artifactKey) async {
    try {
      await _channel.invokeMethod<void>('uninstallExtension', {
        'artifactKey': artifactKey,
        'clearSettings': false,
      });
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in invokeMethod uninstallExtension', context: 'kotatsu'); }
  }

  /// Explicit acceptance of a quarantined JAR: pins it
  /// legacy/userConfirmed, writes the installed record and the
  /// profile ownership, and loads it. Without the record/owner
  /// (review R57 MEDIUM-1) a legacy artifact was loaded but
  /// invisible in Installed, impossible to enable/uninstall
  /// from the UI, missing from backup, and stuck at
  /// versionCode 0. Sources stay NSFW (no index label
  /// recorded) until an index install records explicit labels.
  /// A legacy code of 0 means "unknown", never a real version:
  /// the first repo install of the same bytes learns the real
  /// code through the gate instead of being refused forever.
  Future<List<KotatsuProvider>> acceptQuarantined(
    DexQuarantineEntry entry, {
    DexTrustPinStore? pinStore,
    KotatsuManager? manager,
    ProfileSources? profiles,
  }) async {
    if (!entry.identity.startsWith('kotatsu:') ||
        entry.reason == DexTrustReason.unreadable ||
        entry.hash.isEmpty) {
      return [];
    }
    // The identity is authoritative for the artifact key: the
    // native loader derives its verify identity from the key we
    // hand it, and a pkg ending in ".jar" must survive intact
    // (stripping ".jar" from the file name would mangle it).
    final rest = entry.identity.substring('kotatsu:'.length);
    final colon = rest.indexOf(':');
    final artifactKey = colon <= 0
        ? rest
        : '${rest.substring(0, colon)}@${rest.substring(colon + 1)}';
    final parsed = parseKotatsuArtifactKey(artifactKey);
    final store = pinStore ?? _pinStoreOverride ?? DexTrustPinStore.shared();
    final oldPin = await store.pinFor(entry.identity);
    final previousRecord = installedRecord(artifactKey);
    final pin = DexTrustPin(
      identity: entry.identity,
      hash: entry.hash,
      signers: const [],
      code: entry.code,
      origin:
          entry.reason == DexTrustReason.legacyUnpinned ||
              entry.reason == DexTrustReason.pinStoreCorrupt
          ? DexTrustOrigin.legacy
          : DexTrustOrigin.userConfirmed,
      pinnedAtMs: store.clock.now().millisecondsSinceEpoch,
    );
    await store.putPin(pin);
    try {
      // Record before listSources so version/code enrich the
      // providers, and so Installed/backup see the artifact.
      // An existing record keeps its version/name (a claim from
      // a repo upgrades those); only a missing/unknown code is
      // filled from the quarantine entry.
      if (Hive.isBoxOpen(installedBoxName)) {
        final previousCode =
            (previousRecord?['code'] as num?)?.toInt() ?? 0;
        await Hive.box<dynamic>(installedBoxName).put(
          artifactKey,
          jsonEncode({
            'path': entry.filePath,
            'pkg': parsed?.pkg ?? previousRecord?['pkg'] ?? artifactKey,
            'repoTag': parsed?.repoTag ?? previousRecord?['repoTag'] ?? '',
            'version': previousRecord?['version'] ?? '',
            'code': previousCode > 0 ? previousCode : entry.code,
            'name': previousRecord?['name'] ?? entry.displayName,
          }),
        );
      }
      await installExtension(entry.filePath, artifactKey);
      final providers = (await listSources())
          .where((s) => s.artifactKey == artifactKey)
          .map((s) => KotatsuProvider(info: s))
          .toList();
      if (providers.isEmpty) throw StateError('no sources');
      DexQuarantine.remove(entry.identity);
      final owners =
          profiles ??
          (sl.isRegistered<ProfileSources>()
              ? sl.get<ProfileSources>()
              : null);
      if (owners != null) {
        // The file was already on the device (legacy), so the
        // default profile keeps its fallback claim and the
        // accepting profile gains its own.
        await owners.addOwner(
          ProfileSources.nsKotatsu,
          artifactKey,
          alreadyOnDevice: true,
        );
      }
      final effectiveManager =
          manager ??
          (sl.isRegistered<KotatsuManager>()
              ? sl.get<KotatsuManager>()
              : null);
      effectiveManager?.registerAll(providers);
      return providers;
    } catch (e) {
      // Roll back registry, record and pin together: a failed
      // accept must not leave the new code registered native
      // while Dart believes nothing was accepted.
      await _unregisterNative(artifactKey);
      if (Hive.isBoxOpen(installedBoxName)) {
        if (previousRecord != null) {
          await Hive.box<dynamic>(
            installedBoxName,
          ).put(artifactKey, jsonEncode(previousRecord));
        } else {
          await Hive.box<dynamic>(installedBoxName).delete(artifactKey);
        }
      }
      if (oldPin != null) {
        await store.putPin(oldPin);
      } else {
        await store.removePin(entry.identity);
      }
      ErrorReporting.debug('acceptQuarantined failed', context: 'kotatsu');
      return [];
    }
  }

  /// All sources of all loaded artifacts. NOVEL and @Broken
  /// sources are filtered here (counted in logs only); NSFW is
  /// the fail-closed union of native content type and the
  /// sticky index label (absent label = NSFW).
  Future<List<KotatsuSourceInfo>> listSources() async {
    final raw = await _channel.invokeMethod<String>('listSources');
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final nsfwBox = await _nsfwBox();
      final out = <KotatsuSourceInfo>[];
      var novel = 0;
      var broken = 0;
      for (final e in list) {
        final map = Map<String, dynamic>.from(e as Map);
        final contentType = '${map['contentType'] ?? ''}';
        if (KotatsuRepo.isNovelType(contentType)) {
          novel++;
          continue;
        }
        if (map['broken'] == true) {
          broken++;
          continue;
        }
        final artifactKey = '${map['artifactKey'] ?? ''}';
        final runtimeKey = '${map['runtimeKey'] ?? ''}';
        if (artifactKey.isEmpty || runtimeKey.isEmpty) continue;
        final record = installedRecord(artifactKey);
        final nativeNsfw = map['nsfw'] != false;
        final indexNsfw =
            nsfwBox?.get('$artifactKey/$runtimeKey') != false;
        out.add(
          KotatsuSourceInfo(
            artifactKey: artifactKey,
            runtimeKey: runtimeKey,
            name: '${map['name'] ?? runtimeKey}',
            lang: '${map['lang'] ?? ''}',
            // Siklus73 RB2: one-definition normalisation; junk
            // non-string fail-closed to empty, never stringified
            // into a Referer/fallback URL. Entry kept, labelled
            // via hasUsableBaseUrl.
            baseUrl: normalizeAniyomiBaseUrl(
              map['baseUrl'] is String ? map['baseUrl'] as String : null,
            ),
            pkg:
                parseKotatsuArtifactKey(artifactKey)?.pkg ??
                '${map['pkg'] ?? ''}',
            nsfw: nativeNsfw || indexNsfw,
            contentType: contentType,
            broken: false,
            headers: map['headers'] is Map
                ? {
                    for (final h in (map['headers'] as Map).entries)
                      '${h.key}': '${h.value}',
                  }
                : const {},
            version: '${record?['version'] ?? ''}',
            versionCode: (record?['code'] as num?)?.toInt() ?? 0,
          ),
        );
      }
      if (novel > 0 || broken > 0) {
        ErrorReporting.debug(
          'filtered novel=$novel broken=$broken',
          context: 'kotatsu',
        );
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  Future<String?> getFilterList(String channelKey) async {
    try {
      return await _channel.invokeMethod<String>('getFilterList', {
        'sourceKey': channelKey,
      });
    } catch (_) {
      return null;
    }
  }

  Future<bool> hasSourceSettings(String channelKey) async {
    try {
      return await _channel.invokeMethod<bool>('hasSourceSettings', {
            'sourceKey': channelKey,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<List<SourcePref>?> readSourceSettings(String channelKey) async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>(
        'readSourceSettings',
        {'sourceKey': channelKey},
      );
      return SourcePref.listFrom(raw);
    } catch (_) {
      return null;
    }
  }

  Future<bool> writeSourceSetting(
    String channelKey,
    String key,
    Object? value,
  ) async {
    try {
      return await _channel.invokeMethod<bool>('writeSourceSetting', {
            'sourceKey': channelKey,
            'key': key,
            'value': value,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// The parser's public web page for a manga ref, or null when
  /// the ref carries none (opaque refs stay honest null).
  Future<String?> webUrl(String channelKey, {String? mangaRef}) async {
    if (mangaRef == null || mangaRef.isEmpty) return null;
    try {
      final result = await _channel.invokeMethod<String>('webUrl', {
        'sourceKey': channelKey,
        'url': mangaRef,
      });
      final u = result?.trim();
      if (u == null ||
          !(u.startsWith('http://') || u.startsWith('https://'))) {
        return null;
      }
      return u;
    } catch (_) {
      return null;
    }
  }

  static Future<void> solveCloudflare(WebUrl url) async {
    try {
      await _channel.invokeMethod<void>('solveCloudflare', {'url': url});
      final host = Uri.tryParse(url)?.host;
      if (host != null && host.isNotEmpty) CfSolveNeeded.clear(HostName(host));
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in invokeMethod solveCloudflare', context: 'kotatsu'); }
  }

  static Future<void> openSourceWebView(WebUrl url, {String? title}) async {
    try {
      await _channel.invokeMethod<void>('openSourceWebView', {
        'url': url,
        'title': title,
      });
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in invokeMethod openSourceWebView', context: 'kotatsu'); }
  }

  /// Downloads, gate-verifies and loads one plugin JAR.
  /// Throws [DexTrustRefused] when the gate refuses (including
  /// TOFU/update confirmation declined or absent); returns []
  /// on download/load failure with the old version restored.
  Future<List<KotatsuProvider>> installFromRepo(
    KotatsuRepoEntry entry, {
    Dio? dio,
    Directory? jarDirectory,
    Future<void> Function(WebUrl url, String savePath)? downloader,
    KotatsuManager? manager,
    bool claim = true,
    DexTrustConfirm? confirm,
    DexTrustPinStore? pinStore,
  }) {
    final identity = kotatsuIdentity(entry.artifactKey);
    return DexTrustLocks.run(identity, () async {
      final store =
          pinStore ?? _pinStoreOverride ?? DexTrustPinStore.shared();
      try {
        final owners = sl.isRegistered<ProfileSources>()
            ? sl.get<ProfileSources>()
            : null;
        final deviceHas = installedArtifactKeys().contains(
          entry.artifactKey,
        );
        if (claim && owners != null) {
          if (owners.isLocked) {
            showGlobalSnack("This profile uses the main profile's sources.");
            return <KotatsuProvider>[];
          }
          final mgr =
              manager ??
              (sl.isRegistered<KotatsuManager>()
                  ? sl.get<KotatsuManager>()
                  : null);
          if (deviceHas &&
              mgr != null &&
              !owners.isVisible(
                ProfileSources.nsKotatsu,
                entry.artifactKey,
              )) {
            final quarantined = DexQuarantine.entriesFor(
              DexEcosystem.kotatsu,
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
                ecosystem: DexEcosystem.kotatsu,
                displayName: entry.name,
                reason: quarantined.reason,
                oldCode: 0,
                newCode: quarantined.code,
                hash: quarantined.hash,
                signers: const [],
                permissions: const [],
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
            await _recordIndexNsfw(entry);
            // A legacy record learned through quarantine accept
            // carries code 0 / no version; claiming it from a
            // repo is where the real version lands, so update
            // checks stop offering the installed version forever.
            final claimedRecord = installedRecord(entry.artifactKey);
            if (Hive.isBoxOpen(installedBoxName)) {
              await Hive.box<dynamic>(installedBoxName).put(
                entry.artifactKey,
                jsonEncode({
                  'path': claimedRecord?['path'] ?? '',
                  'pkg': entry.pkg,
                  'repoTag': entry.repoTag,
                  'version': entry.version,
                  'code': entry.code,
                  'name': entry.name,
                }),
              );
            }
            await owners.addOwner(
              ProfileSources.nsKotatsu,
              entry.artifactKey,
              alreadyOnDevice: true,
            );
            // Re-register with the upgraded NSFW union.
            final refreshed = (await listSources())
                .where((s) => s.artifactKey == entry.artifactKey)
                .map((s) => KotatsuProvider(info: s))
                .toList();
            mgr.registerAll(refreshed);
            return refreshed;
          }
        }
        if (!entry.jarUrl.startsWith('https://')) {
          throw DexTrustRefused(
            DexTrustReason.unreadable,
            displayName: entry.name,
          );
        }
        final Directory jarDir;
        final effectiveDir = jarDirectory ?? _jarDirectoryOverride;
        if (effectiveDir != null) {
          jarDir = effectiveDir;
        } else {
          final support = await getApplicationSupportDirectory();
          jarDir = Directory('${support.path}/kotatsu');
        }
        await jarDir.create(recursive: true);
        final jarPath = '${jarDir.path}/${entry.artifactKey}.jar';
        final staging = File('$jarPath.part');
        if (await staging.exists()) {
          try {
            await staging.delete();
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in staging.delete', context: 'kotatsu'); }
        }
        try {
          final effectiveDownloader = downloader ?? _downloaderOverride;
          if (effectiveDownloader != null) {
            await effectiveDownloader(WebUrl(entry.jarUrl), staging.path);
          } else {
            await _downloadJar(
              dio ?? sl.get<Dio>(),
              WebUrl(entry.jarUrl),
              staging.path,
            );
          }
          final oldPin = await store.pinFor(identity);
          final pin = await verifyStagedJar(
            artifactKey: entry.artifactKey,
            displayName: entry.name,
            code: entry.code,
            indexHash: entry.sha256,
            staging: staging,
            store: store,
            confirm: confirm,
            repoLabel: Uri.tryParse(entry.jarUrl)?.host ?? '',
          );
          final backup = await swapStagedIntoPlace(staging, File(jarPath));
          await store.putPin(pin);
          final previousNsfw = await _recordIndexNsfw(entry);
          final previousRecord = installedRecord(entry.artifactKey);
          // Record before listSources so version/code enrich.
          if (Hive.isBoxOpen(installedBoxName)) {
            await Hive.box<dynamic>(installedBoxName).put(
              entry.artifactKey,
              jsonEncode({
                'path': jarPath,
                'pkg': entry.pkg,
                'repoTag': entry.repoTag,
                'version': entry.version,
                'code': entry.code,
                'name': entry.name,
              }),
            );
          }
          List<KotatsuProvider> providers;
          try {
            await installExtension(jarPath, entry.artifactKey);
            providers = (await listSources())
                .where((s) => s.artifactKey == entry.artifactKey)
                .map((s) => KotatsuProvider(info: s))
                .toList();
            if (providers.isEmpty) {
              throw StateError('plugin produced no manga sources');
            }
          } catch (e) {
            await restoreAfterFailedLoad(File(jarPath), backup);
            await _restoreIndexNsfw(previousNsfw);
            if (Hive.isBoxOpen(installedBoxName)) {
              if (previousRecord != null) {
                await Hive.box<dynamic>(
                  installedBoxName,
                ).put(entry.artifactKey, jsonEncode(previousRecord));
              } else {
                await Hive.box<dynamic>(
                  installedBoxName,
                ).delete(entry.artifactKey);
              }
            }
            if (oldPin != null) {
              await store.putPin(oldPin);
            } else {
              await store.removePin(identity);
            }
            // The native registry still holds the plugin that
            // was just rolled back (installExtension succeeded,
            // listSources then failed/emptied): drop it, or the
            // old Dart providers keep running the new code in
            // this process. Reload the restored old JAR when
            // there is one so its sources work again; a reload
            // failure leaves the registry empty and the next
            // boot loads the restored file+pin.
            await _unregisterNative(entry.artifactKey);
            if (backup != null) {
              try {
                await installExtension(jarPath, entry.artifactKey);
              } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in installExtension', context: 'kotatsu'); }
            }
            rethrow;
          }
          await discardBackup(backup);
          DexQuarantine.remove(identity);
          final effectiveManager =
              manager ??
              (sl.isRegistered<KotatsuManager>()
                  ? sl.get<KotatsuManager>()
                  : null);
          effectiveManager?.registerAll(providers);
          if (claim && owners != null) {
            await owners.addOwner(
              ProfileSources.nsKotatsu,
              entry.artifactKey,
              alreadyOnDevice: deviceHas,
            );
          }
          return providers;
        } finally {
          try {
            if (await staging.exists()) await staging.delete();
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in staging.exists', context: 'kotatsu'); }
        }
      } on DexTrustRefused {
        rethrow;
      } catch (e) {
        ErrorReporting.debug('installFromRepo failed: $e', context: 'kotatsu');
        return <KotatsuProvider>[];
      }
    });
  }

  Future<void> _downloadJar(Dio dio, WebUrl url, String savePath) async {
    final opts = Options(
      receiveTimeout: const Duration(minutes: 3),
      sendTimeout: const Duration(minutes: 3),
      connectTimeout: const Duration(seconds: 30),
    );
    final urls = <String>[url, ...githubMirrors(url)];
    Object? lastError;
    for (final u in urls) {
      try {
        await downloadDexFileCapped(dio, u, savePath, options: opts);
        return;
      } on DioException catch (e) {
        lastError = e;
      }
    }
    throw lastError ?? Exception('all download mirrors failed');
  }

  /// Read-only update check; fetch failures throw (ronde 55).
  Future<List<KotatsuUpdate>> checkRepoForUpdates(
    RepoUrl repoUrl,
    Map<String, int> installedCodes, {
    Future<List<KotatsuRepoEntry>> Function(RepoUrl url)? fetchIndex,
  }) async {
    final fetch = fetchIndex ?? KotatsuRepo.fetchIndex;
    final entries = await fetch(repoUrl);
    final out = <KotatsuUpdate>[];
    for (final e in entries) {
      final installed = installedCodes[e.artifactKey];
      if (installed != null && e.code > installed) {
        out.add(
          KotatsuUpdate(
            artifactKey: e.artifactKey,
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
