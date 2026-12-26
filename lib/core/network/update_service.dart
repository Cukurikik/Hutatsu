import 'dart:async';
import 'dart:io';
import 'package:hutatsu/core/hive/safe_box.dart';

import 'package:crypto/crypto.dart' show sha256;
import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:hive/hive.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../logging/error_reporting.dart';
import '../platform/platform_info.dart';

/// AY75: honest outcome of handing an APK to the system installer.
/// Permission denied, no installer app, a missing file and a generic
/// launch failure are different user problems and must not collapse
/// into one bool/message.
enum ApkInstallOutcome {
  launched,
  permissionDenied,
  installerUnavailable,
  fileMissing,
  failed;

  bool get isLaunched => this == ApkInstallOutcome.launched;
}

/// A newer release found on GitHub (or the Codeberg backup).
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.apkUrl,
    required this.assetName,
    required this.apkSize,
    this.apkSha256,
    this.isPrerelease = false,
  }) : assert(apkSize >= 0, 'apkSize is a byte count, 0 when unknown');

  /// Normalised version, e.g. "1.3.0".
  final String version;

  /// Release notes (the GitHub release body).
  final String notes;

  /// Direct download URL of the chosen .apk asset.
  final DownloadUrl apkUrl;

  /// File name of the chosen asset (shown while downloading).
  final String assetName;

  /// Expected byte size of the asset (from the GitHub API), used to verify the
  /// download completed intact. 0 when unknown.
  final int apkSize;

  /// Expected SHA-256 (lowercase hex) of the APK asset, from the GitHub
  /// release asset `digest` field. Null when the release predates asset
  /// digests; the download then falls back to the size check only. When
  /// present, a mismatch fails closed before the installer ever sees it.
  final String? apkSha256;

  /// True when the chosen release is a GitHub pre-release (beta).
  final bool isPrerelease;
}

/// In-app updater: checks the public GitHub Releases of the app repo, compares
/// the latest tag to the running build, downloads the matching APK and hands it
/// to the Android package installer. The repo is public, so no token is needed.
///
/// Hutatsu fork: checks THIS repo (Cukurikik/Hutatsu). Pointing it at upstream
/// would silently "update" Hutatsu installs back to Hutatsu.
class UpdateService {
  static const String _repo = 'Cukurikik/Hutatsu';
  // GitHub only for the Hutatsu fork. Upstream kept a Codeberg mirror
  // (VIP-Potato/Hutatsu) as a fallback — removed here, because falling back
  // to it would "update" Hutatsu installs to upstream Hutatsu releases.
  // Add a Hutatsu Codeberg mirror here only once one exists.
  static const List<WebUrl> _latestUrls = [
    WebUrl('https://api.github.com/repos/$_repo/releases/latest'),
  ];
  static const List<WebUrl> _releasesUrls = [
    WebUrl('https://api.github.com/repos/$_repo/releases?per_page=10'),
  ];
  static const String _boxName = 'updates';
  static const String _skipKey = 'skippedVersion';
  static const String _betaKey = 'betaOptIn';

  UpdateService({
    Dio? dio,
    PlatformInfo? platform,
    this.downloadStallTimeout = const Duration(seconds: 60),
    Future<bool> Function()? installPermissionRequester,
    Future<bool> Function(File apk)? installerOpener,
  }) : _dio = dio ?? NetworkClientProfile.unbounded.create(),
       _platform = platform ?? PlatformInfo.system(),
       _installPermissionRequester = installPermissionRequester,
       _installerOpener = installerOpener;

  final Dio _dio;
  final PlatformInfo _platform;

  /// How long the APK download may receive no bytes before it is
  /// cancelled as stalled (P0 RB4 isi ulang 12).
  final Duration downloadStallTimeout;

  /// Test seams for [installApk]: the install-packages
  /// permission request and the system-installer hand-off.
  final Future<bool> Function()? _installPermissionRequester;
  final Future<bool> Function(File apk)? _installerOpener;

  /// Query GitHub for the latest release. Returns an [UpdateInfo] when it is
  /// newer than the installed version (and, when [respectSkip] is true, not the
  /// version the user chose to skip). Returns null on no-update or any error —
  /// callers must treat null as "nothing to do" (never throws).
  Future<UpdateInfo?> checkForUpdate({bool respectSkip = false}) async {
    try {
      return await checkForUpdateStrict(respectSkip: respectSkip);
    } catch (_) {
      return null;
    }
  }

  /// Same check, but failures throw instead of reading as "no update".
  /// Manual checks use this so an unreachable GitHub is reported as a
  /// failure, never as "you are on the latest version" (P0 RB4 isi 12).
  Future<UpdateInfo?> checkForUpdateStrict({bool respectSkip = false}) async {
    final beta = await betaOptIn();
    final release = beta
        ? await _newestBetaRelease()
        : await _latestStableRelease();
    if (release == null) return null;

    final rawTag = ((release['tag_name'] as String?) ?? '').trim();
    if (rawTag.isEmpty) return null;
    final version = rawTag.startsWith('v') ? rawTag.substring(1) : rawTag;

    final pkg = await PackageInfo.fromPlatform();
    if (compareVersions(version, pkg.version) <= 0) return null;
    if (respectSkip && await _skippedVersion() == version) return null;

    final apk = pickApk(
      (release['assets'] as List?) ?? const [],
      await _deviceAbis(),
    );
    if (apk == null) return null;

    return UpdateInfo(
      version: version,
      notes: ((release['body'] as String?) ?? '').trim(),
      apkUrl: DownloadUrl(apk.$2),
      assetName: apk.$1,
      apkSize: apk.$3,
      apkSha256: apk.$4,
      isPrerelease: release['prerelease'] == true,
    );
  }

  /// GET the first URL that answers; later ones are only tried if it throws.
  @visibleForTesting
  Future<T?> getFirst<T>(List<WebUrl> urls) async {
    Object? last;
    for (final url in urls) {
      try {
        final res = await _dio.get<T>(
          url,
          options: Options(
            headers: const {'Accept': 'application/vnd.github+json'},
            receiveTimeout: const Duration(seconds: 12),
            sendTimeout: const Duration(seconds: 12),
          ),
        );
        return res.data;
      } catch (e) {
        last = e;
      }
    }
    throw last!;
  }

  /// Latest **stable** release — GitHub's /releases/latest excludes
  /// pre-releases, so this is the toggle-off behaviour (unchanged from before).
  Future<Map<String, dynamic>?> _latestStableRelease() async {
    return getFirst<Map<String, dynamic>>(_latestUrls);
  }

  /// Newest release **including pre-releases** — the toggle-on behaviour.
  /// Scans the recent releases list and returns the highest version by
  /// [compareVersions]; skips drafts.
  Future<Map<String, dynamic>?> _newestBetaRelease() async {
    final list = await getFirst<List<dynamic>>(_releasesUrls);
    if (list == null || list.isEmpty) return null;
    Map<String, dynamic>? best;
    var bestVer = '';
    for (final item in list) {
      if (item is! Map) continue;
      final m = item.cast<String, dynamic>();
      if (m['draft'] == true) continue;
      final tag = ((m['tag_name'] as String?) ?? '').trim();
      if (tag.isEmpty) continue;
      final v = tag.startsWith('v') ? tag.substring(1) : tag;
      if (best == null || compareVersions(v, bestVer) > 0) {
        best = m;
        bestVer = v;
      }
    }
    return best;
  }

  /// The installed version string (e.g. "1.2.0"), for display.
  Future<String> currentVersion() async {
    try {
      return (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      return '';
    }
  }

  /// Download the APK to the cache dir, reporting 0..1 progress. Throws on
  /// failure so the dialog can surface an error.
  Future<File> downloadApk(
    WebUrl url, {
    int expectedSize = 0,
    String? expectedSha256,
    void Function(double progress)? onProgress,
  }) async {
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/hutatsu-update.apk';
    final file = File(path);
    if (await file.exists()) await file.delete(); // drop any stale partial
    // Stall watchdog (P0 RB4 isi ulang 12): Dio's receiveTimeout only
    // bounds waiting for response headers, not a body that stops
    // mid-download, and this client is unbounded -- a stalled APK
    // download left the update dialog busy forever (a forced update
    // was trapped). Cancel when no bytes arrive for
    // [downloadStallTimeout]; the throw lands in the dialog's existing
    // download-failed + Retry path.
    final cancel = CancelToken();
    Timer? watchdog;
    void armWatchdog() {
      watchdog?.cancel();
      watchdog = Timer(downloadStallTimeout, () {
        if (!cancel.isCancelled) cancel.cancel('download stalled');
      });
    }

    armWatchdog();
    try {
      await _dio.download(
        url,
        path,
        cancelToken: cancel,
        options: Options(
          connectTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 20),
        ),
        onReceiveProgress: (received, total) {
          armWatchdog();
          if (total > 0) onProgress?.call(received / total);
        },
      );
    } finally {
      watchdog?.cancel();
    }
    // Integrity guard: a truncated/corrupt download would otherwise be handed to
    // the installer and rejected as "package appears to be invalid". Fail loudly
    // instead so the user just retries the download.
    if (expectedSize > 0) {
      final actual = await file.length();
      if (actual != expectedSize) {
        await file.delete();
        throw Exception(
          'Download incomplete ($actual/$expectedSize bytes) — please retry.',
        );
      }
    }
    // Checksum guard: when the release asset carries a SHA-256 digest,
    // verify the downloaded bytes against it and fail closed on mismatch.
    // (Signer continuity needs no code here: the Android installer itself
    // refuses to update an installed app with a differently-signed APK.)
    if (expectedSha256 != null && expectedSha256.isNotEmpty) {
      final digest = await sha256.bind(file.openRead()).first;
      if (digest.toString() != expectedSha256.toLowerCase()) {
        await file.delete();
        throw Exception(
          'Download checksum mismatch — please retry.',
        );
      }
    }
    return file;
  }

  /// Map an installer-open result to the honest outcome (AY75).
  @visibleForTesting
  static ApkInstallOutcome apkInstallOutcomeForResult(ResultType type) =>
      switch (type) {
        ResultType.done => ApkInstallOutcome.launched,
        ResultType.permissionDenied => ApkInstallOutcome.permissionDenied,
        ResultType.noAppToOpen => ApkInstallOutcome.installerUnavailable,
        ResultType.fileNotFound => ApkInstallOutcome.fileMissing,
        ResultType.error => ApkInstallOutcome.failed,
      };

  /// Hand the APK to the system installer. Requests the "install unknown apps"
  /// permission first. The outcome distinguishes permission denied from
  /// the installer being unavailable, the file missing, or launch failing;
  /// installer-stage errors are reported, never thrown as download errors.
  Future<ApkInstallOutcome> installApk(File apk) async {
    try {
      if (_platform.isAndroid) {
        if (_installPermissionRequester != null) {
          if (!await _installPermissionRequester()) {
            return ApkInstallOutcome.permissionDenied;
          }
        } else {
          final status = await Permission.requestInstallPackages.request();
          if (!status.isGranted) return ApkInstallOutcome.permissionDenied;
        }
      }
      if (_installerOpener != null) {
        return await _installerOpener(apk)
            ? ApkInstallOutcome.launched
            : ApkInstallOutcome.failed;
      }
      final res = await OpenFilex.open(
        apk.path,
        type: 'application/vnd.android.package-archive',
      );
      return apkInstallOutcomeForResult(res.type);
    } catch (e, st) {
      ErrorReporting.logError('installApk failed: $e', st, context: 'update');
      return ApkInstallOutcome.failed;
    }
  }

  /// Remember a version the user chose to skip (so auto-check won't re-prompt).
  /// Zero-write when the box is foreign-typed/unavailable.
  Future<void> skipVersion(String version) async {
    await (await _boxOrNull())?.put(_skipKey, version);
  }

  Future<String?> _skippedVersion() async {
    final value = (await _boxOrNull())?.get(_skipKey);
    return value is String ? value : null;
  }

  /// Whether the user opted into pre-release (beta) updates. Defaults to
  /// false, including a foreign-typed box or a wrong-typed stored value.
  Future<bool> betaOptIn() async =>
      (await _boxOrNull())?.get(_betaKey) == true;

  /// Persist the beta opt-in choice. Zero-write when the box is
  /// foreign-typed/unavailable.
  Future<void> setBetaOptIn(bool value) async =>
      (await _boxOrNull())?.put(_betaKey, value);

  /// The updates box, or null when already open with a foreign value
  /// type. Plain `Hive.box` throws on a foreign type; only
  /// dynamic/Object?/Object boxes are safe to touch. A closed box is
  /// opened as before; an open failure fails closed on null.
  Future<Box?> _boxOrNull() async {
    if (!Hive.isBoxOpen(_boxName)) {
      try {
        return await openBoxSafely(_boxName);
      } catch (_) {
        return null;
      }
    }
    for (final open in <Box Function()>[
      () => Hive.box<dynamic>(_boxName),
      () => Hive.box<Object?>(_boxName),
      () => Hive.box<Object>(_boxName),
    ]) {
      try {
        return open();
      } catch (_) {}
    }
    return null;
  }

  /// This device's supported ABIs, best-first (e.g. ["arm64-v8a","armeabi-v7a"]).
  /// Empty on non-Android or any error — pickApk then falls back to
  /// the arm64-v8a split APK (the common phone/TV ABI).
  Future<List<String>> _deviceAbis() async {
    try {
      if (!_platform.isAndroid) return const [];
      final info = await DeviceInfoPlugin().androidInfo;
      return info.supportedAbis;
    } catch (_) {
      return const [];
    }
  }

  /// Pick the asset to download. Releases ship one split APK per ABI
  /// (no universal APK), so prefer the APK matching THIS device in the
  /// device's own ABI-preference order — a smaller package downloads
  /// faster, truncates less, and installs more reliably (a partial or
  /// oversized APK is what surfaces as "package appears to be
  /// invalid"). Unknown ABI falls back to arm64-v8a, then armeabi-v7a,
  /// then x86_64, then any .apk. Returns (name, url, size, digest)
  /// or null.
  /// Parse a GitHub asset `digest` value (`sha256:<hex>`) into lowercase
  /// hex, or null when absent/malformed (older releases carry no digest).
  @visibleForTesting
  static String? parseAssetDigest(Object? digest) {
    if (digest is! String) return null;
    final match = RegExp(r'^sha256:([0-9a-fA-F]{64})$').firstMatch(digest.trim());
    return match?.group(1)?.toLowerCase();
  }

  @visibleForTesting
  (String, String, int, String?)? pickApk(List assets, List<String> abis) {
    final apks = <(String, String, int, String?)>[];
    for (final a in assets) {
      if (a is! Map) continue;
      final name = (a['name'] as String?) ?? '';
      final url = (a['browser_download_url'] as String?) ?? '';
      final size = (a['size'] as num?)?.toInt() ?? 0;
      if (name.toLowerCase().endsWith('.apk') && url.isNotEmpty) {
        apks.add((name, url, size, parseAssetDigest(a['digest'])));
      }
    }
    if (apks.isEmpty) return null;
    (String, String, int, String?)? withFrag(String frag) {
      for (final x in apks) {
        if (x.$1.toLowerCase().contains(frag.toLowerCase())) return x;
      }
      return null;
    }

    for (final abi in abis) {
      final match = withFrag(abi);
      if (match != null) return match;
    }
    return withFrag('arm64-v8a') ??
        withFrag('armeabi-v7a') ??
        withFrag('x86_64') ??
        apks.first;
  }

  /// Compare two version strings with semver pre-release ordering.
  /// Returns <0 if [a] < [b], 0 if equal, >0 if [a] > [b].
  /// A leading "v" is ignored. Rules: higher numeric core wins; on an equal
  /// core a final build (no "-label") outranks a pre-release ("-betaN"); two
  /// pre-releases are ordered by the label's trailing integer (beta2 > beta1).
  static int compareVersions(String a, String b) {
    final pa = _parseVersion(a);
    final pb = _parseVersion(b);
    final len = pa.core.length > pb.core.length
        ? pa.core.length
        : pb.core.length;
    for (var i = 0; i < len; i++) {
      final x = i < pa.core.length ? pa.core[i] : 0;
      final y = i < pb.core.length ? pb.core[i] : 0;
      if (x != y) return x < y ? -1 : 1;
    }
    // Cores equal → a final (pre == null) is greater than any pre-release.
    if (pa.pre == null && pb.pre == null) return 0;
    if (pa.pre == null) return 1;
    if (pb.pre == null) return -1;
    if (pa.pre != pb.pre) return pa.pre! < pb.pre! ? -1 : 1;
    return 0;
  }

  /// "v1.9.2-beta3" → (core: [1,9,2], pre: 3). No label → pre == null. A label
  /// without digits ("beta") → pre == 0.
  static ({List<int> core, int? pre}) _parseVersion(String raw) {
    var s = raw.trim();
    if (s.startsWith('v') || s.startsWith('V')) s = s.substring(1);
    final dash = s.indexOf('-');
    final corePart = dash >= 0 ? s.substring(0, dash) : s;
    final label = dash >= 0 ? s.substring(dash + 1) : null;
    final core = corePart
        .split('.')
        .map((e) => int.tryParse(e.trim()) ?? 0)
        .toList();
    int? pre;
    if (label != null) {
      final m = RegExp(r'(\d+)').firstMatch(label);
      pre = m != null ? int.parse(m.group(1)!) : 0;
    }
    return (core: core, pre: pre);
  }
}
