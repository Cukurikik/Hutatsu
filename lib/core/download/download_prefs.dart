import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../profiles/profile_scope.dart';
import 'metered_download.dart';
import 'smart_download.dart';

/// Whether a stored download path is a SAF content:// URI (vs a plain file
/// path). Used to route delete through UriUtils instead of dart:io File.
bool isUriPath(String path) => path.startsWith('content://');

/// What to tell the user their downloads are going to. Private storage has a
/// name of its own; without this the UI would name a folder the files never
/// reach.
String downloadDestinationLabel({
  required bool keepPrivate,
  required String? locationLabel,
  required String publicFallback,
}) =>
    keepPrivate ? 'Private (app storage)' : (locationLabel ?? publicFallback);

/// Persists the user's chosen download folder (a SAF tree URI) for MP4
/// downloads. Null = the default Downloads/Hutatsu location.
class DownloadPrefs {
  DownloadPrefs({
    ProfileId Function()? currentProfileId,
    String Function()? ownerId,
  }) : _currentProfileId = currentProfileId,
       _ownerId = ownerId;

  /// Smart-download rules are per profile (history/progress are per
  /// profile, so one profile's opt-in must never download or evict for
  /// another). Null in tests/tools that only use the global prefs.
  final ProfileId Function()? _currentProfileId;

  /// Account owner of the active profile, for opt-ins that must
  /// not cross accounts. Profile ids alone collide across
  /// accounts (every account has a `default` profile, and the
  /// default bucket is unscoped), so keying a background opt-in
  /// by profile alone let account B inherit account A's opt-in.
  /// Null/empty = identity not loaded: the opt-in reads OFF.
  final String Function()? _ownerId;

  static const String boxName = 'download_prefs';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  Box get _box => Hive.box(boxName);

  /// The picked SAF directory tree URI, or null for the default location.
  ResourceUri? get locationUri => ResourceUri.fromNullable(_box.get('locationUri') as String?);

  /// A short human name for the picked folder (for the settings subtitle).
  String? get locationLabel => _box.get('locationLabel') as String?;

  Future<void> setLocation(ResourceUri? uri, String? label) async {
    if (uri == null) {
      await _box.delete('locationUri');
      await _box.delete('locationLabel');
    } else {
      await _box.put('locationUri', uri);
      await _box.put('locationLabel', label);
    }
  }

  /// Keep finished video downloads in app-private storage instead of copying
  /// them to the public Downloads folder. Applies to NEW downloads only —
  /// files already downloaded stay where they are.
  ///
  /// Off by default: files in the private directory are invisible to every
  /// file manager and are deleted when the app is uninstalled.
  bool get keepPrivate =>
      _box.get('keepPrivate', defaultValue: false) as bool;

  Future<void> setKeepPrivate(bool value) => _box.put('keepPrivate', value);

  // ── Parallel downloads (CloudStream-style) ────────────────────────────────
  // Only the HLS path was serial (one episode at a time); MP4 already runs
  // concurrently via background_downloader. These govern the HLS worker pool.
  static const int parallelMin = 1;
  static const int parallelMax = 10;
  static const int connectionsMin = 1;
  static const int connectionsMax = 8;

  /// How many different episodes download at the same time. Default 3.
  int get parallelDownloads =>
      (_box.get('parallel') as int? ?? 3).clamp(parallelMin, parallelMax);

  Future<void> setParallelDownloads(int n) =>
      _box.put('parallel', n.clamp(parallelMin, parallelMax));

  /// How many segment connections a single HLS download uses. Default 4.
  int get connectionsPerDownload =>
      (_box.get('connections') as int? ?? 4).clamp(connectionsMin, connectionsMax);

  Future<void> setConnectionsPerDownload(int n) =>
      _box.put('connections', n.clamp(connectionsMin, connectionsMax));

  // ── Smart downloads (ronde 68), per profile ─────────────────────────────
  // Defaults are the safe ones: opt-in OFF, Wi-Fi-only ON, next 3, no cap,
  // delete-after-finished OFF. A guest/other profile never inherits these:
  // every key goes through profileScopedKey for the active profile.

  ProfileId get _profileId => _currentProfileId?.call() ?? kDefaultProfileId;

  String _smartKey(String name) => profileScopedKey(_profileId, 'smart:$name');

  SmartDownloadPrefs get smart {
    if (!Hive.isBoxOpen(boxName)) return const SmartDownloadPrefs();
    return SmartDownloadPrefs(
      enabled: _box.get(_smartKey('enabled'), defaultValue: false) as bool,
      count:
          (_box.get(_smartKey('count')) as int? ?? 3).clamp(
            SmartDownloadPrefs.countMin,
            SmartDownloadPrefs.countMax,
          ),
      wifiOnly: _box.get(_smartKey('wifiOnly'), defaultValue: true) as bool,
      capBytes: (_box.get(_smartKey('capBytes')) as int? ?? 0) < 0
          ? 0
          : (_box.get(_smartKey('capBytes')) as int? ?? 0),
      deleteFinished:
          _box.get(_smartKey('deleteFinished'), defaultValue: false) as bool,
    );
  }

  // ── iOS background tasks (ronde 74), per profile ─────────────────────
  // Opt-in defaults OFF: BGTaskScheduler windows are granted by iOS,
  // never guaranteed, and one profile's opt-in must never schedule
  // background work under another profile. Wi-Fi-only defaults ON
  // for the processing (download) task.

  /// Owner + profile scoped, always (even for `default`, whose
  /// profileScopedKey is the bare legacy key). The pre-fix
  /// profile-only key is deliberately NOT read back: inheriting
  /// it could hand one account's opt-in to another, so the
  /// opt-in fails closed and is re-asked once.
  String _bgKey(String name) {
    final owner = _ownerId?.call() ?? '';
    return hiveKey('bg2:$owner:$_profileId:$name');
  }

  bool get bgTasksEnabled =>
      Hive.isBoxOpen(boxName) &&
      (_ownerId?.call().isNotEmpty ?? false) &&
      (_box.get(_bgKey('enabled'), defaultValue: false) as bool);

  Future<void> setBgTasksEnabled(bool value) =>
      _box.put(_bgKey('enabled'), value);

  bool get bgWifiOnly =>
      !Hive.isBoxOpen(boxName) ||
      (_box.get(_bgKey('wifiOnly'), defaultValue: true) as bool);

  Future<void> setBgWifiOnly(bool value) =>
      _box.put(_bgKey('wifiOnly'), value);

  // ── Kebijakan metered/Wi-Fi unduhan manual (B8), per owner+profil ──
  // Bawaan aman: Wi-Fi-only, cap metered 100 MiB, jaringan unknown
  // tidak ditahan (platform tanpa sinyal). Kunci owner+profil seperti
  // bg tasks: id profil bertabrakan antar akun, dan identitas belum
  // termuat membaca bawaan aman, tidak mewarisi opt-in akun lain.
  String _meteredKey(String name) {
    final owner = _ownerId?.call() ?? '';
    return hiveKey('metered:$owner:$_profileId:$name');
  }

  MeteredDownloadPrefs get metered {
    if (!Hive.isBoxOpen(boxName) ||
        !(_ownerId?.call().isNotEmpty ?? false)) {
      return const MeteredDownloadPrefs();
    }
    return MeteredDownloadPrefs(
      mode: MeteredDownloadMode.fromName(
        _box.get(_meteredKey('mode')) as String?,
      ),
      meteredCapBytes:
          (_box.get(_meteredKey('capBytes')) as int?) ??
          MeteredDownloadPrefs.defaultMeteredCapBytes,
      holdOnUnknown:
          _box.get(_meteredKey('holdOnUnknown'), defaultValue: false)
              as bool,
    );
  }

  /// False bila identitas belum diketahui: kebijakan tidak ditulis
  /// ke scope yang belum terbukti pemiliknya.
  Future<bool> setMetered(MeteredDownloadPrefs value) async {
    if (!(_ownerId?.call().isNotEmpty ?? false)) return false;
    await _box.put(_meteredKey('mode'), value.mode.name);
    await _box.put(_meteredKey('capBytes'), value.clampedCapBytes);
    await _box.put(_meteredKey('holdOnUnknown'), value.holdOnUnknown);
    return true;
  }

  Future<void> setSmart(SmartDownloadPrefs value) async {
    await _box.put(_smartKey('enabled'), value.enabled);
    await _box.put(
      _smartKey('count'),
      value.count.clamp(
        SmartDownloadPrefs.countMin,
        SmartDownloadPrefs.countMax,
      ),
    );
    await _box.put(_smartKey('wifiOnly'), value.wifiOnly);
    await _box.put(_smartKey('capBytes'), value.clampedCapBytes);
    await _box.put(_smartKey('deleteFinished'), value.deleteFinished);
  }
}
