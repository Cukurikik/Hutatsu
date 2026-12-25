import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../profiles/profile_scope.dart';
import 'metered_download.dart';
import 'metered_download_policy.dart';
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

  /// The box, or null when it is closed or already open as a
  /// foreign typed box. A plain `Hive.box(boxName)` then throws
  /// HiveError, aborting every getter/setter below despite the
  /// fail-safe defaults documented on them; only the
  /// dynamic/Object?/Object spellings are read or written, and a
  /// foreign/closed box is left untouched (fail-closed: safe
  /// defaults on read, zero-write on write).
  Box<dynamic>? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box<dynamic>(boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(boxName);
    } on HiveError {
      return null;
    }
  }

  Object? _get(String key) => _boxOrNull?.get(key);

  /// The picked SAF directory tree URI, or null for the default location.
  ResourceUri? get locationUri {
    final v = _get('locationUri');
    return ResourceUri.fromNullable(v is String ? v : null);
  }

  /// A short human name for the picked folder (for the settings subtitle).
  String? get locationLabel {
    final v = _get('locationLabel');
    return v is String ? v : null;
  }

  Future<void> setLocation(ResourceUri? uri, String? label) async {
    final box = _boxOrNull;
    if (box == null) return;
    if (uri == null) {
      await box.delete('locationUri');
      await box.delete('locationLabel');
    } else {
      await box.put('locationUri', uri);
      await box.put('locationLabel', label);
    }
  }

  /// Keep finished video downloads in app-private storage instead of copying
  /// them to the public Downloads folder. Applies to NEW downloads only —
  /// files already downloaded stay where they are.
  ///
  /// Off by default: files in the private directory are invisible to every
  /// file manager and are deleted when the app is uninstalled.
  bool get keepPrivate => _get('keepPrivate') == true;

  Future<void> setKeepPrivate(bool value) async {
    await _boxOrNull?.put('keepPrivate', value);
  }

  // ── Parallel downloads (CloudStream-style) ────────────────────────────────
  // Only the HLS path was serial (one episode at a time); MP4 already runs
  // concurrently via background_downloader. These govern the HLS worker pool.
  static const int parallelMin = 1;
  static const int parallelMax = 10;
  static const int connectionsMin = 1;
  static const int connectionsMax = 8;

  /// How many different episodes download at the same time. Default 3.
  int get parallelDownloads {
    final v = _get('parallel');
    return (v is int ? v : 3).clamp(parallelMin, parallelMax);
  }

  Future<void> setParallelDownloads(int n) async {
    await _boxOrNull?.put('parallel', n.clamp(parallelMin, parallelMax));
  }

  /// How many segment connections a single HLS download uses. Default 4.
  int get connectionsPerDownload {
    final v = _get('connections');
    return (v is int ? v : 4).clamp(connectionsMin, connectionsMax);
  }

  Future<void> setConnectionsPerDownload(int n) async {
    await _boxOrNull?.put(
      'connections',
      n.clamp(connectionsMin, connectionsMax),
    );
  }

  // ── Smart downloads (ronde 68), per profile ─────────────────────────────
  // Defaults are the safe ones: opt-in OFF, Wi-Fi-only ON, next 3, no cap,
  // delete-after-finished OFF. A guest/other profile never inherits these:
  // every key goes through profileScopedKey for the active profile.

  ProfileId get _profileId => _currentProfileId?.call() ?? kDefaultProfileId;

  String _smartKey(String name) => profileScopedKey(_profileId, 'smart:$name');

  /// Stored smart-pref readers that fail safe on a corrupt box: a
  /// value of the wrong type (double/String from a bad write or a
  /// hand-edited backup) reads as the safe default and never
  /// crashes. For byte limits the value reads 0 BUT flagged
  /// corrupt: a corrupt budget/cap must hold smart starts
  /// explicitly, never silently become "no limit" (fail-open).
  /// Setting a real value (or off) in settings rewrites the key
  /// and clears the flag.
  bool _storedBool(String key, {required bool fallback}) {
    final v = _get(key);
    return v is bool ? v : fallback;
  }

  int? _storedInt(String key) {
    final v = _get(key);
    return v is int ? v : null;
  }

  ({int bytes, bool corrupt}) _storedBytes(String key) {
    final raw = _get(key);
    if (raw == null) return (bytes: 0, corrupt: false);
    if (raw is int && raw >= 0) return (bytes: raw, corrupt: false);
    // Present but unreadable (wrong type or negative): corrupt.
    return (bytes: 0, corrupt: true);
  }

  SmartDownloadPrefs get smart {
    if (_boxOrNull == null) return const SmartDownloadPrefs();
    final cap = _storedBytes(_smartKey('capBytes'));
    final budget = _storedBytes(_smartKey('budgetBytes'));
    return SmartDownloadPrefs(
      enabled: _storedBool(_smartKey('enabled'), fallback: false),
      count: (_storedInt(_smartKey('count')) ?? 3).clamp(
        SmartDownloadPrefs.countMin,
        SmartDownloadPrefs.countMax,
      ),
      wifiOnly: _storedBool(_smartKey('wifiOnly'), fallback: true),
      capBytes: cap.bytes,
      capCorrupt: cap.corrupt,
      // Total-storage budget (v2): per profile like the other smart
      // rules, 0 = no budget. Usage counts every download on the
      // device; the budget only holds this profile's smart starts.
      budgetBytes: budget.bytes,
      budgetCorrupt: budget.corrupt,
      deleteFinished: _storedBool(
        _smartKey('deleteFinished'),
        fallback: false,
      ),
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
      (_ownerId?.call().isNotEmpty ?? false) &&
      _get(_bgKey('enabled')) == true;

  Future<void> setBgTasksEnabled(bool value) async {
    await _boxOrNull?.put(_bgKey('enabled'), value);
  }

  bool get bgWifiOnly => _get(_bgKey('wifiOnly')) != false;

  Future<void> setBgWifiOnly(bool value) async {
    await _boxOrNull?.put(_bgKey('wifiOnly'), value);
  }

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
    if (_boxOrNull == null || !(_ownerId?.call().isNotEmpty ?? false)) {
      return const MeteredDownloadPrefs();
    }
    final mode = _get(_meteredKey('mode'));
    final cap = _get(_meteredKey('capBytes'));
    return MeteredDownloadPrefs(
      mode: MeteredDownloadMode.fromName(mode is String ? mode : null),
      meteredCapBytes:
          cap is int ? cap : MeteredDownloadPrefs.defaultMeteredCapBytes,
      holdOnUnknown: _get(_meteredKey('holdOnUnknown')) == true,
    );
  }

  /// False bila identitas belum diketahui: kebijakan tidak ditulis
  /// ke scope yang belum terbukti pemiliknya.
  Future<bool> setMetered(MeteredDownloadPrefs value) async {
    if (!(_ownerId?.call().isNotEmpty ?? false)) return false;
    final box = _boxOrNull;
    if (box == null) return false;
    await box.put(_meteredKey('mode'), value.mode.name);
    await box.put(_meteredKey('capBytes'), value.clampedCapBytes);
    await box.put(_meteredKey('holdOnUnknown'), value.holdOnUnknown);
    // B8 unify (wave10): dialog policy mirrors guard mode.
    await box.put(
      _meteredPolicyKey(),
      switch (value.mode) {
        MeteredDownloadMode.wifiOnly => MeteredPolicy.wifiOnly,
        MeteredDownloadMode.cappedMetered => MeteredPolicy.warn,
        MeteredDownloadMode.allowMetered => MeteredPolicy.allow,
      }.name,
    );
    return true;
  }
  // ── Metered policy (B8), per owner + profile ────────────────────────
  // Governs manual starts/resume on metered/roaming/unknown networks.
  // Owner+profile scoped like the bg opt-in: profile ids collide across
  // accounts, and one account's "allow" must never spend another
  // account's data. Identity not loaded reads [MeteredPolicy.warn]
  // (fail-safe: ask, never silently allow).

  String _meteredPolicyKey() {
    final owner = _ownerId?.call() ?? '';
    return hiveKey('metered:$owner:$_profileId:policy');
  }

  MeteredPolicy get meteredPolicy {
    if (_boxOrNull == null) return MeteredPolicy.warn;
    if (!(_ownerId?.call().isNotEmpty ?? false)) return MeteredPolicy.warn;
    final v = _get(_meteredPolicyKey());
    return MeteredPolicy.fromName(v is String ? v : null);
  }

  Future<void> setMeteredPolicy(MeteredPolicy value) async {
    final box = _boxOrNull;
    if (box == null) return;
    await box.put(_meteredPolicyKey(), value.name);
    // B8 unify (wave10): guard mode mirrors dialog policy, so a
    // confirmed dialog is never silently deferred by the queue.
    await box.put(
      _meteredKey('mode'),
      switch (value) {
        MeteredPolicy.wifiOnly => MeteredDownloadMode.wifiOnly,
        MeteredPolicy.warn => MeteredDownloadMode.cappedMetered,
        MeteredPolicy.allow => MeteredDownloadMode.allowMetered,
      }.name,
    );
  }

  /// Profile purge: drop this profile's stored policy so a re-created
  /// profile with the same id starts from the safe default.
  Future<void> clearMeteredPolicy() async {
    await _boxOrNull?.delete(_meteredPolicyKey());
  }

  Future<void> setSmart(SmartDownloadPrefs value) async {
    final box = _boxOrNull;
    if (box == null) return;
    await box.put(_smartKey('enabled'), value.enabled);
    await box.put(
      _smartKey('count'),
      value.count.clamp(
        SmartDownloadPrefs.countMin,
        SmartDownloadPrefs.countMax,
      ),
    );
    await box.put(_smartKey('wifiOnly'), value.wifiOnly);
    // A corrupt stored limit is left untouched until the user
    // explicitly sets that limit (the settings steppers clear the
    // flag): rewriting it as 0 on an unrelated toggle would
    // silently turn the corrupt limit into "no limit".
    if (!value.capCorrupt) {
      await box.put(_smartKey('capBytes'), value.clampedCapBytes);
    }
    if (!value.budgetCorrupt) {
      await box.put(_smartKey('budgetBytes'), value.clampedBudgetBytes);
    }
    await box.put(_smartKey('deleteFinished'), value.deleteFinished);
  }
}

