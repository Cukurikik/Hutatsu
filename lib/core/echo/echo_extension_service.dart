import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../dexgate/dex_install.dart';
import '../dexgate/dex_trust.dart';
import '../network/bounded_stream.dart';
import '../network/public_https_url.dart';
import 'echo_catalog.dart';
import 'echo_index.dart';
import 'echo_lyrics.dart';
import 'echo_repo_url.dart';
import 'echo_track.dart';

/// Native bridge + install pipeline for Echo music extensions
/// (ronde 59). Extensions are Android DEX APKs (`.eapk`):
/// downloaded only on explicit install/enable, verified by
/// the ronde-52 DEX gate (explicit TOFU first install, every
/// hash change confirmed, boot quarantine), and loaded by the
/// native bridge only after the pin mirror check. No login is
/// ever performed and no Hutatsu credential is handed to an
/// extension; the bridge receives only the artifact key, the
/// search query the user typed, and the extension's own track
/// payload.
class EchoExtensionService {
  EchoExtensionService({
    Dio? dio,
    Future<void> Function(String url, String savePath)? downloader,
    Directory? apkDirectory,
    DexTrustPinStore? pinStore,
    Future<Object?> Function(String method, Map<String, Object?> args)?
    channelOverride,
  }) : _dio = dio,
       _downloaderOverride = downloader,
       _apkDirectoryOverride = apkDirectory,
       _pinStoreOverride = pinStore,
       _channelOverride = channelOverride;

  final Dio? _dio;
  final Future<void> Function(String url, String savePath)?
  _downloaderOverride;
  final Directory? _apkDirectoryOverride;
  final DexTrustPinStore? _pinStoreOverride;
  final Future<Object?> Function(String method, Map<String, Object?> args)?
  _channelOverride;

  static const MethodChannel _channel = MethodChannel('zangetsu/echo');
  static const Duration callTimeout = Duration(seconds: 30);
  static const int maxReleaseBytes = 1024 * 1024;

  Future<Object?> _invoke(String method, Map<String, Object?> args) {
    final override = _channelOverride;
    if (override != null) return override(method, args);
    return _channel.invokeMethod<Object?>(method, args);
  }

  Future<ApkTrustInfo?> apkTrustInfo(String apkPath) async {
    try {
      final raw = await _invoke('apkTrustInfo', {'path': apkPath});
      return ApkTrustInfo.fromChannel(raw);
    } catch (_) {
      return null;
    }
  }

  Future<Directory> _apkDir() async {
    final override = _apkDirectoryOverride;
    if (override != null) return override;
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}/echo');
  }

  /// Resolves an index `updateUrl` to a downloadable asset.
  /// Only the GitHub shape the Echo host supports is accepted:
  /// `https://api.github.com/repos/<owner>/<repo>/...` →
  /// `releases/latest` → first asset whose name ends in `apk`
  /// (`.eapk` included), `.eapk` preferred. The release
  /// `digest` (`sha256:...`), when present, is returned as a
  /// consistency hash for the gate. Anything else — GitLab
  /// update URLs included — is refused honestly.
  Future<({String url, IntegrityField digest, String tag})> resolveAsset(
    String updateUrl,
  ) async {
    final uri = Uri.tryParse(updateUrl.trim());
    final match = RegExp(
      r'^https://api\.github\.com/repos/([^/]+)/([^/]+)(?:/.*)?$',
    ).firstMatch(updateUrl.trim());
    if (uri == null || !isPublicHttpsUrl(uri) || match == null) {
      throw const EchoFormatException(
        'This extension does not publish through GitHub '
        'releases, so Hutatsu cannot install it.',
      );
    }
    final latest =
        'https://api.github.com/repos/${match[1]}/${match[2]}'
        '/releases/latest';
    final body = await _fetchBounded(latest, maxReleaseBytes);
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      throw const EchoFormatException(
        'The extension release could not be read.',
      );
    }
    if (decoded is! Map || decoded['assets'] is! List) {
      throw const EchoFormatException(
        'The extension release could not be read.',
      );
    }
    final assets = [
      for (final a in decoded['assets'] as List)
        if (a is Map) a,
    ];
    Map<dynamic, dynamic>? pick(bool Function(String name) test) {
      for (final a in assets) {
        final name = '${a['name'] ?? ''}'.toLowerCase();
        if (test(name)) return a;
      }
      return null;
    }

    final asset =
        pick((n) => n.endsWith('.eapk')) ?? pick((n) => n.endsWith('apk'));
    if (asset == null) {
      throw const EchoFormatException(
        'The latest release has no Echo extension file.',
      );
    }
    final url = '${asset['browser_download_url'] ?? ''}';
    final assetUri = Uri.tryParse(url);
    if (assetUri == null || !isPublicHttpsUrl(assetUri)) {
      throw const EchoFormatException(
        'The extension download URL is not public https.',
      );
    }
    final digestRaw = asset['digest'];
    final digest = digestRaw is String && digestRaw.startsWith('sha256:')
        ? IntegrityField.parse(digestRaw.substring('sha256:'.length))
        : const IntegrityField.absent();
    return (
      url: url,
      digest: digest,
      tag: '${decoded['tag_name'] ?? ''}',
    );
  }

  Future<String> _fetchBounded(String url, int maxBytes) async {
    final dio = _dio;
    if (dio == null) {
      throw const EchoFormatException('The request failed.');
    }
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    var uri = Uri.tryParse(url);
    for (var hop = 0; ; hop++) {
      if (uri == null || !isPublicHttpsUrl(uri)) {
        throw const EchoFormatException(
          'Only public https URLs can be added.',
        );
      }
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw const EchoFormatException('The request timed out.');
      }
      final cancel = CancelToken();
      final Response<ResponseBody> response;
      try {
        response = await dio
            .get<ResponseBody>(
              uri.toString(),
              cancelToken: cancel,
              options: Options(
                responseType: ResponseType.stream,
                followRedirects: false,
                validateStatus: (_) => true,
                receiveTimeout: remaining,
                sendTimeout: remaining,
                headers: const {'Accept': 'application/vnd.github+json'},
                extra: const {'hutatsu.echoExtension': true},
              ),
            )
            .timeout(
              remaining,
              onTimeout: () {
                cancel.cancel();
                throw TimeoutException('echo fetch');
              },
            );
      } on TimeoutException {
        throw const EchoFormatException('The request timed out.');
      } catch (_) {
        throw const EchoFormatException('The request failed.');
      }
      final status = response.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        final location = response.headers.value('location');
        cancel.cancel();
        await cancelStream(response.data?.stream);
        if (location == null || hop >= 3) {
          throw const EchoFormatException('Too many redirects.');
        }
        uri = uri.resolve(location);
        continue;
      }
      if (status == 429) {
        cancel.cancel();
        await cancelStream(response.data?.stream);
        throw const EchoFormatException(
          'The host is rate-limiting requests. Try again later.',
        );
      }
      if (status != 200) {
        cancel.cancel();
        await cancelStream(response.data?.stream);
        throw EchoFormatException('The host answered HTTP $status.');
      }
      try {
        final bytes = await readStreamBounded(
          response.data!.stream,
          maxBytes: maxBytes,
          deadline: deadline,
          onAbandon: cancel.cancel,
        );
        return utf8.decode(bytes, allowMalformed: true);
      } on BoundedStreamException catch (e) {
        throw EchoFormatException(
          e.failure == BoundedStreamFailure.tooLarge
              ? 'That file is too large.'
              : 'The request timed out.',
        );
      }
    }
  }

  /// Downloads, gate-verifies and registers one extension.
  /// Returns the installed record to persist. On any failure
  /// the previously installed file and pin are restored, so a
  /// broken update never destroys a working extension.
  Future<Map<String, dynamic>> install({
    required String repoTag,
    required EchoExtensionInfo extension,
    DexTrustConfirm? confirm,
  }) {
    final artifactKey = echoArtifactKey(repoTag, extension.id);
    return DexTrustLocks.run(echoIdentity(artifactKey), () async {
      final asset = await resolveAsset(extension.updateUrl);
      final dir = await _apkDir();
      await dir.create(recursive: true);
      final apkPath = '${dir.path}/$artifactKey.apk';
      final staging = File('$apkPath.part');
      if (await staging.exists()) {
        try {
          await staging.delete();
        } catch (_) {}
      }
      final store = _pinStoreOverride ?? DexTrustPinStore.shared();
      try {
        final downloader = _downloaderOverride;
        if (downloader != null) {
          await downloader(asset.url, staging.path);
        } else {
          final dio = _dio;
          if (dio == null) {
            throw const EchoFormatException('The request failed.');
          }
          await downloadDexFileCapped(
            dio,
            asset.url,
            staging.path,
            options: Options(
              receiveTimeout: const Duration(minutes: 3),
              sendTimeout: const Duration(minutes: 3),
              connectTimeout: const Duration(seconds: 30),
              extra: const {'hutatsu.echoExtension': true},
            ),
          );
        }
        final oldPin = await store.pinFor(echoIdentity(artifactKey));
        final pin = await verifyStagedEchoApk(
          artifactKey: artifactKey,
          displayName: extension.name,
          code: 0,
          indexHash: asset.digest,
          staging: staging,
          store: store,
          confirm: confirm,
          trustInfoFetcher: apkTrustInfo,
          repoLabel: Uri.tryParse(asset.url)?.host ?? '',
        );
        final backup = await swapStagedIntoPlace(staging, File(apkPath));
        await store.putPin(pin);
        Map<String, dynamic> record;
        try {
          final raw = await _invoke('install', {
            'artifactKey': artifactKey,
            'path': apkPath,
            'expectedId': extension.id,
            'expectedType': extension.type,
          }).timeout(callTimeout);
          if (raw is! Map) {
            throw const EchoFormatException(
              'The extension could not be loaded.',
            );
          }
          record = {
            'path': apkPath,
            'version': '${raw['version'] ?? asset.tag}',
            'code': pin.code,
            'className': '${raw['className'] ?? ''}',
            'name': '${raw['name'] ?? extension.name}',
            'author': '${raw['author'] ?? ''}',
            'hasSearch': raw['hasSearch'] == true,
            'hasTrack': raw['hasTrack'] == true,
            'hasHomeFeed': raw['hasHomeFeed'] == true,
            'hasRadio': raw['hasRadio'] == true,
            'hasAlbum': raw['hasAlbum'] == true,
            'hasArtist': raw['hasArtist'] == true,
            'hasPlaylist': raw['hasPlaylist'] == true,
            'hasLyrics': raw['hasLyrics'] == true,
            'needsLogin': raw['needsLogin'] == true,
          };
          final capable = extension.isLyrics
              ? record['hasLyrics'] == true
              : record['hasSearch'] == true &&
                    record['hasTrack'] == true;
          if (!capable) {
            throw const EchoFormatException(
              'This extension does not support the surface '
              'Hutatsu needs, so it cannot be used.',
            );
          }
        } catch (e) {
          await restoreAfterFailedLoad(File(apkPath), backup);
          if (oldPin != null) {
            await store.putPin(oldPin);
          } else {
            await store.removePin(echoIdentity(artifactKey));
          }
          await _unregister(artifactKey, clearSettings: false);
          if (backup != null) {
            try {
              await _invoke('install', {
                'artifactKey': artifactKey,
                'path': apkPath,
                'expectedId': extension.id,
            'expectedType': extension.type,
              }).timeout(callTimeout);
            } catch (_) {}
          }
          rethrow;
        }
        await discardBackup(backup);
        DexQuarantine.remove(echoIdentity(artifactKey));
        return record;
      } finally {
        try {
          if (await staging.exists()) await staging.delete();
        } catch (_) {}
      }
    });
  }

  /// Drops the native registry entry. [clearSettings] is true
  /// only for a real uninstall: a rollback unregister must keep
  /// per-extension settings for the restored old version
  /// (R59 review MEDIUM-4, Kotatsu pattern).
  Future<void> _unregister(
    String artifactKey, {
    required bool clearSettings,
  }) async {
    try {
      await _invoke('unregister', {
        'artifactKey': artifactKey,
        'clearSettings': clearSettings,
      });
    } catch (_) {}
  }

  /// Per-profile trust consent for an already-installed
  /// extension (R59 review HIGH-2): another profile claiming
  /// the repo does not inherit the installing profile's TOFU.
  /// The dialog shows the pinned hash/signers; declining or a
  /// missing confirm callback refuses, and a missing pin
  /// fails closed.
  Future<void> confirmInstalledTrust({
    required String artifactKey,
    required String displayName,
    required DexTrustConfirm? confirm,
  }) async {
    final store = _pinStoreOverride ?? DexTrustPinStore.shared();
    final pin = await store.pinFor(echoIdentity(artifactKey));
    if (pin == null) {
      throw DexTrustRefused(
        DexTrustReason.legacyUnpinned,
        displayName: displayName,
      );
    }
    final challenge = DexTrustChallenge(
      identity: echoIdentity(artifactKey),
      ecosystem: DexEcosystem.echo,
      displayName: displayName,
      reason: DexTrustReason.firstInstall,
      oldCode: 0,
      newCode: pin.code,
      hash: pin.hash,
      signers: pin.signers,
      permissions: const [],
    );
    final accepted = confirm != null && await confirm(challenge);
    if (!accepted) {
      throw DexTrustRefused(
        DexTrustReason.firstInstall,
        displayName: displayName,
      );
    }
  }

  /// Loads an already-installed, gate-verified extension into
  /// the native registry (boot / first use). The native side
  /// re-checks the pin mirror before any classloader exists.
  /// Returns the bridge capability map, or null when the
  /// extension could not be loaded.
  Future<Map<String, dynamic>?> loadInstalled(
    String artifactKey,
    String path,
    String id, {
    String type = 'music',
  }) {
    // Serialised with install/accept/uninstall for the same
    // artifact (R59 review MEDIUM-3): a load must not race a
    // pin swap or an uninstall of the file it is loading.
    return DexTrustLocks.run(echoIdentity(artifactKey), () async {
      try {
        final raw = await _invoke('install', {
          'artifactKey': artifactKey,
          'path': path,
          'expectedId': id,
          'expectedType': type,
        }).timeout(callTimeout);
        return raw is Map
            ? {
                for (final e in raw.entries)
                  if (e.key is String) e.key as String: e.value,
              }
            : null;
      } catch (_) {
        return null;
      }
    });
  }

  /// Boot verification of the installed directory: unverified
  /// or changed files are quarantined, never loaded.
  Future<List<File>> verifyInstalled() async {
    final dir = await _apkDir();
    return verifyInstalledEchoDir(
      dir: dir,
      store: _pinStoreOverride ?? DexTrustPinStore.shared(),
      trustInfoFetcher: apkTrustInfo,
    );
  }

  /// Explicit acceptance of a quarantined Echo APK (ronde
  /// 59): pins the quarantined hash/signers as
  /// user-confirmed (legacy when it was never pinned), loads
  /// it through the native mirror check, and returns the
  /// installed record. Any failure rolls the pin back and
  /// unregisters, so a failed accept trusts nothing.
  Future<Map<String, dynamic>> acceptQuarantined(
    DexQuarantineEntry entry, {
    required String artifactKey,
    required String expectedId,
    String expectedType = 'music',
  }) {
    // Same per-artifact lock as install (R59 review
    // MEDIUM-3): accept vs install/uninstall must not race
    // the pin.
    return DexTrustLocks.run(entry.identity, () async {
      return _acceptQuarantinedLocked(
        entry,
        artifactKey: artifactKey,
        expectedId: expectedId,
        expectedType: expectedType,
      );
    });
  }

  Future<Map<String, dynamic>> _acceptQuarantinedLocked(
    DexQuarantineEntry entry, {
    required String artifactKey,
    required String expectedId,
    String expectedType = 'music',
  }) async {
    if (entry.ecosystem != DexEcosystem.echo ||
        entry.reason == DexTrustReason.unreadable ||
        entry.hash.isEmpty) {
      throw const EchoFormatException(
        'This extension cannot be verified.',
      );
    }
    final store = _pinStoreOverride ?? DexTrustPinStore.shared();
    final oldPin = await store.pinFor(entry.identity);
    await store.putPin(
      DexTrustPin(
        identity: entry.identity,
        hash: entry.hash,
        signers: entry.signers,
        code: entry.code,
        origin:
            entry.reason == DexTrustReason.legacyUnpinned ||
                entry.reason == DexTrustReason.pinStoreCorrupt
            ? DexTrustOrigin.legacy
            : DexTrustOrigin.userConfirmed,
        pinnedAtMs: store.clock.now().millisecondsSinceEpoch,
      ),
    );
    try {
      final raw = await _invoke('install', {
        'artifactKey': artifactKey,
        'path': entry.filePath,
        'expectedId': expectedId,
        'expectedType': expectedType,
      }).timeout(callTimeout);
      final capable = expectedType == 'lyrics'
          ? raw is Map && raw['hasLyrics'] == true
          : raw is Map &&
                raw['hasSearch'] == true &&
                raw['hasTrack'] == true;
      if (!capable) {
        throw const EchoFormatException(
          'This extension does not support the surface '
          'Hutatsu needs, so it cannot be used.',
        );
      }
      DexQuarantine.remove(entry.identity);
      return {
        'path': entry.filePath,
        'version': '${raw['version'] ?? ''}',
        'code': entry.code,
        'className': '${raw['className'] ?? ''}',
        'name': '${raw['name'] ?? expectedId}',
        'author': '${raw['author'] ?? ''}',
        'hasSearch': raw['hasSearch'] == true,
        'hasTrack': raw['hasTrack'] == true,
        'hasHomeFeed': raw['hasHomeFeed'] == true,
        'hasRadio': raw['hasRadio'] == true,
        'hasAlbum': raw['hasAlbum'] == true,
        'hasArtist': raw['hasArtist'] == true,
        'hasPlaylist': raw['hasPlaylist'] == true,
        'hasLyrics': raw['hasLyrics'] == true,
        'needsLogin': raw['needsLogin'] == true,
      };
    } catch (e) {
      await _unregister(artifactKey, clearSettings: false);
      if (oldPin != null) {
        await store.putPin(oldPin);
      } else {
        await store.removePin(entry.identity);
      }
      rethrow;
    }
  }

  Future<void> uninstall(String artifactKey, String? path) {
    // Same per-artifact lock as install/accept (R59 review
    // MEDIUM-3). A real uninstall clears per-extension
    // settings; rollback unregisters do not.
    return DexTrustLocks.run(echoIdentity(artifactKey), () async {
      await _unregister(artifactKey, clearSettings: true);
      final store = _pinStoreOverride ?? DexTrustPinStore.shared();
      await store.removePin(echoIdentity(artifactKey));
      DexQuarantine.remove(echoIdentity(artifactKey));
      if (path != null && path.isNotEmpty) {
        try {
          final file = File(path);
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
    });
  }

  /// Searches one loaded extension. Errors are isolated to
  /// this extension and surface as [EchoFormatException] with
  /// a generic message — the query and any URL stay out of
  /// logs and messages.
  Future<List<EchoTrack>> search(String artifactKey, String query) async {
    final Object? raw;
    try {
      raw = await _invoke('search', {
        'artifactKey': artifactKey,
        'query': query,
      }).timeout(callTimeout);
    } on TimeoutException {
      throw const EchoFormatException('The extension timed out.');
    } catch (_) {
      throw const EchoFormatException('The extension search failed.');
    }
    return mapEchoTracks(raw, extensionKey: artifactKey);
  }

  /// Resolves a track to validated streams via
  /// `loadTrack` → `loadStreamableMedia` on the native side.
  Future<List<EchoStream>> resolveStreams(EchoTrack track) async {
    final Object? raw;
    try {
      raw = await _invoke('resolve', {
        'artifactKey': track.extensionKey,
        'track': track.trackJson,
        // Binding: the bridge decodes the payload and refuses
        // it when its id or explicit flag contradicts the
        // track Dart gated on.
        'trackId': track.id,
        'isExplicit': track.isExplicit,
      }).timeout(callTimeout);
    } on TimeoutException {
      throw const EchoFormatException('The extension timed out.');
    } catch (_) {
      throw const EchoFormatException(
        'The track could not be resolved. It may need an '
        'account login, which Hutatsu does not perform.',
      );
    }
    final streams = mapEchoStreams(raw);
    if (streams.isEmpty) {
      throw const EchoFormatException(
        'No playable stream was returned. It may need an '
        'account login, which Hutatsu does not perform.',
      );
    }
    return streams;
  }

  /// First page of one loaded extension's home feed
  /// (pilihan 18). Returns the raw bridge payload, or null
  /// when the extension has no HomeFeedClient — LibraryFeed
  /// is deliberately never asked for (it needs an account
  /// login Hutatsu does not perform). Mapping and gating
  /// happen in the manager/catalog mapper.
  Future<Object?> homeFeed(String artifactKey) async {
    final Object? raw;
    try {
      raw = await _invoke('homeFeed', {
        'artifactKey': artifactKey,
      }).timeout(callTimeout);
    } on TimeoutException {
      throw const EchoFormatException('The extension timed out.');
    } catch (_) {
      throw const EchoFormatException('The extension catalog failed.');
    }
    if (raw is Map && raw['supported'] == false) return null;
    return raw;
  }

  /// Opens one catalog entity (album/artist/playlist/radio)
  /// in its owning extension. The payload is bound to the
  /// entity id + explicit label before it crosses the
  /// channel, and the bridge re-checks the decoded entity
  /// against the same binding.
  Future<Object?> catalogDetail(EchoCatalogEntity entity) =>
      _catalogCall('catalogDetail', entity);

  /// Starts radio from a seed entity (track/album/artist/
  /// playlist) in its owning extension.
  Future<Object?> radio(EchoCatalogEntity seed) =>
      _catalogCall('radio', seed);

  Future<Object?> _catalogCall(String method, EchoCatalogEntity entity) async {
    if (bindEchoPayload(
          entity.payload,
          id: entity.id,
          explicit: switch (entity.explicitState) {
            EchoExplicitState.explicit => true,
            EchoExplicitState.clean => false,
            EchoExplicitState.unknown => null,
          },
        ) ==
        null) {
      throw const EchoFormatException('The extension catalog failed.');
    }
    final Object? raw;
    try {
      raw = await _invoke(method, {
        'artifactKey': entity.extensionKey,
        'kind': entity.kind.name,
        'entityId': entity.id,
        'isExplicit': entity.isExplicit,
        'payload': entity.payload,
      }).timeout(callTimeout);
    } on TimeoutException {
      throw const EchoFormatException('The extension timed out.');
    } catch (_) {
      throw const EchoFormatException('The extension catalog failed.');
    }
    if (raw is Map && raw['supported'] == false) return null;
    return raw;
  }

  /// Fetches synchronised lyrics for [track] from one loaded
  /// lyrics extension (ronde 77). The track payload crosses
  /// to a second extension only here, on explicit user tap
  /// in the UI; no credentials exist to hand over.
  Future<EchoLyrics?> lyrics(String artifactKey, EchoTrack track) async {
    final Object? raw;
    try {
      raw = await _invoke('lyrics', {
        'artifactKey': artifactKey,
        'clientId': track.extensionKey.split('@').last,
        'track': track.trackJson,
      }).timeout(callTimeout);
    } on TimeoutException {
      throw const EchoFormatException('The extension timed out.');
    } catch (_) {
      throw const EchoFormatException('The lyrics request failed.');
    }
    return mapEchoLyrics(raw);
  }
}
