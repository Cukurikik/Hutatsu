import 'package:hive/hive.dart';

import '../profiles/profile_scope.dart';
import 'encrypted_backup.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Codec that dumps and restores the plain preference Hive boxes.
///
/// Excluded intentionally:
///   - `discord`           — may hold the RPC auth token
///   - `provider_settings` — belongs to the Sources bundle
///   - `auth_cache`        — authentication token cache
///   - `*_cache`           — transient caches, not user preferences
///   - `genre_catalog`     — AniList's genre list, re-fetched on demand
///   - `download_prefs`    — holds the download LOCATION, which on a custom
///                           folder is a device-specific SAF `content://` URI.
///                           Restoring it onto another phone points downloads
///                           at a folder that does not exist and cannot be
///                           written. Add only with per-key handling.
///   - `pinned_sources`, `subscriptions` — reference source ids the restoring
///                           device may not have installed
///   - `zmode_matches`     — same reason: it is nothing but source ids
///                           (which source plays each metadata title)
///
/// Every box here must be OPENED DURING BOOTSTRAP. [_boxFor] returns null for a
/// closed box and [build] skips it silently, so a lazily-opened box would look
/// backed up and quietly save nothing.
class SettingsBackup {
  SettingsBackup({ProfileId Function()? currentProfileId})
    : _currentProfileId = currentProfileId;

  final ProfileId Function()? _currentProfileId;
  ProfileId get _profileId => _currentProfileId?.call() ?? kDefaultProfileId;

  static const List<String> boxNames = [
    'playback_prefs', // player, subtitle style, DNS, speed, etc.
    'app_prefs', // active source + app-level prefs
    'search_prefs', // search source inclusion prefs
    'title_prefs', // per-title remembered quality
    // Added 2026-08-29 — these are plain user settings that were simply never
    // added as the features landed, so a restore silently lost them.
    'reader_prefs', // manga/novel reader defaults + tap zones
    'theme_prefs', // accent colour, Material You
    'nav_prefs', // which tabs the bottom bar shows, and their order
    'search_view_prefs', // search layout (grid vs rows)
    'ui_prefs', // list sort / reveal animation
    'tracker_switch_prefs', // last-selected list view
    'privacy_prefs', // incognito
    'novel_lang_prefs', // novel language filter
    'torrent_prefs', // torrent settings
    'locale_prefs', // app language override
    'zmode_prefs', // Hutatsu Mode toggle + stream kind
    'source_domain_overrides', // per-source domain the user set by hand
    'zmode_source', // which source plays each kind in Hutatsu Mode
    'metadata_provider', // AniList vs MAL for anime metadata
    'app_font_prefs', // the UI font
    'home_rows_prefs', // per-profile per-layout home row order + visibility
    'streaming_prefs', // streaming-service region + pinned service rows
    'data_saver_prefs', // T8 global Data Saver switch (device-level)
    'zmode_source_order', // Source Priority: which source Auto Resolve tries first
    'viewer_profiles', // per-account profile names and Kids-mode preference
    'remote_prefs', // phone remote: show button names or icons only
    'saved_searches', // audit B9: profile-scoped saved searches (user data)
    'search_filter_presets', // AY31: per-profile named filter presets
    'accessibility_prefs', // UX18 font scale + high contrast
  ];

  /// Returns a map of `{boxName: {key: value, ...}}` for every open box.
  /// Closed boxes are silently skipped.
  ///
  /// `title_prefs` rows are per-profile: only the active profile's rows
  /// are exported, so a backup file never carries another profile's
  /// remembered titles (legacy unprefixed rows belong to the default
  /// profile and export only while it is active).
  Map<String, dynamic> build() {
    final out = <String, dynamic>{};
    for (final name in boxNames) {
      final box = _boxFor(name);
      if (box == null) continue;
      final entries = (box.toMap() as Map).entries.where(
        (e) =>
            (name != 'title_prefs' && name != 'search_filter_presets') ||
            profileOwnsKey(e.key, _profileId),
      );
      out[name] = Map<String, dynamic>.fromEntries(
        entries.map((e) => MapEntry(e.key.toString(), e.value)),
      );
    }
    // AY18: one secret policy for every backup flavour — a
    // secret-shaped preference key (token/secret/password/…) never
    // leaves the device, plain/cloud backups included, not only the
    // encrypted/portable exports that already stripped them.
    return EncryptedBackup.stripCredentialFields(out).$1;
  }

  /// Overwrites each box with the entries from [data].
  /// Box names outside the [boxNames] allowlist are refused: a
  /// crafted backup must not write excluded boxes (tokens, caches,
  /// the per-profile statistics ledger) just because they happen to
  /// be open. Secret-shaped keys inside an allowed box are refused
  /// too (AY18, same policy as export). Returns how many entries
  /// were refused — foreign-box entries plus secret-shaped keys —
  /// so the caller can tell the user instead of skipping silently.
  /// Closed allowlisted boxes are skipped uncounted (nothing was
  /// refused; the box simply is not open on this device).
  /// Never calls `clear()` — only per-key `put`.
  Future<int> merge(Map<String, dynamic> data) async {
    final (cleaned, secretKeys) = EncryptedBackup.stripCredentialFields(data);
    var rejected = secretKeys;
    for (final entry in cleaned.entries) {
      if (!boxNames.contains(entry.key)) {
        final kv = entry.value;
        rejected += kv is Map ? kv.length : 1;
        continue;
      }
      final kv = entry.value;
      if (kv is! Map) continue;
      final box = _boxFor(entry.key);
      if (box == null) continue;
      // Per-key put (not putAll): a Box<Map> rejects a Map<String,dynamic> whose
      // static value type isn't Map, whereas put() checks each value at runtime.
      for (final e in kv.entries) {
        // Imported title_prefs land only in the active profile's bucket:
        // a crafted or stale backup must not resurrect a purged profile's
        // rows or plant legacy rows into the default profile while
        // another profile is restoring.
        if (entry.key == 'title_prefs' &&
            !profileOwnsKey(e.key, _profileId)) {
          continue;
        }
        try {
          await box.put(e.key, e.value);
        } catch (_) {
          /* mistyped entry for this box type: fail closed per entry */
        }
      }
    }
    return rejected;
  }

  /// The already-open box for [name] regardless of the type it was opened with:
  /// some prefs boxes are `Box<Map>` (e.g. `title_prefs`), some `Box<String>`
  /// (e.g. `source_domain_overrides`), others `Box<dynamic>`/`Box<Object?>`/`Box<Object>`, and a mismatched
  /// `Hive.box<E>(name)` throws. Null when the box isn't open (or is an
  /// unexpected type) — a listed box that lands here saves NOTHING while still
  /// looking backed up, which is why every type in [boxNames] needs a case.
  dynamic _boxFor(String name) {
    if (!Hive.isBoxOpen(name)) return null;
    // Siklus91 jarum90: prefs box terbuka Box<bool>/Box<int>/
    // Box<double>/Box<List>/Box<DateTime> oleh jalur lain sama
    // akar Map/String/dynamic — tanpa kasusnya _boxFor null
    // lalu build/merge senyap melewatkan box itu dan prefs
    // hilang dari backup. Satu definisi daftar tipe yang
    // benar-benar terbuka; tipe lain tetap null jujur.
    for (final open in <dynamic Function()>[
      () => Hive.box<Map>(name),
      () => Hive.box<String>(name),
      () => Hive.box(name),
      () => Hive.box<bool>(name),
      () => Hive.box<int>(name),
      () => Hive.box<double>(name),
      () => Hive.box<List>(name),
      () => Hive.box<DateTime>(name),
      // Siklus110 jarum109: prefs box terbuka Box<Object> oleh
      // jalur lain sama akar siklus107-109 — tanpa kasusnya
      // _boxFor null lalu build/merge senyap melewatkan box
      // settings itu dan prefs hilang dari backup.
      () => Hive.box<Object>(name),
      // Siklus111 jarum110: prefs box terbuka Box<num> oleh
      // jalur lain sama akar siklus110 — tanpa kasusnya
      // _boxFor null lalu build/merge senyap melewatkan box
      // settings itu dan prefs hilang dari backup.
      () => Hive.box<num>(name),
      // Siklus112: prefs box terbuka Box<Object?> oleh jalur
      // lain sama akar siklus111 — tanpa kasusnya _boxFor null
      // lalu build/merge senyap melewatkan box settings itu
      // dan prefs hilang dari backup.
      () => Hive.box<Object?>(name),
    ]) {
      try {
        return open();
      } catch (_) {
        /* not this box type */
      }
    }
    try {
      return Hive.box<Object?>(name);
    } catch (_) {
      /* not a Box<Object?> either */
    }
    try {
      return Hive.box<Object>(name);
    } catch (_) {
      /* not a Box<Object> either */
    }
    return null;
  }
}
