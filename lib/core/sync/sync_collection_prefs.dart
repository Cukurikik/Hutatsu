import 'package:hive/hive.dart';

import 'sync_types.dart';

/// Per-collection sync opt-in/opt-out (B3 UI ronde, Helium).
///
/// Existing collections have always synced for a signed-in account,
/// so the default stays ON (grandfathered): only an explicit user
/// opt-out is persisted. Turning a collection off stops this device
/// from sending new mutations for it (enforced in `SyncEngine`);
/// data already on the server stays there until the user runs the
/// explicit delete-from-server flow. Inbound pull is not filtered:
/// the pull cursor is global across collections, and hiding a
/// collection from the remotes' effective view would make stores
/// treat a full snapshot as empty and wipe seeded local rows.
///
/// `viewer_profiles` (identity, lease-gated) and `backups`
/// (explicit-action only) are deliberately not user-toggleable;
/// their deletion flows live elsewhere.
const List<String> kUserSyncCollections = [
  'mylist',
  'history',
  'reading_history',
  'categories',
  'series_groups',
  'subscriptions',
  'notifications',
];

bool isUserSyncCollection(String collection) =>
    kUserSyncCollections.contains(collection);

/// Human label for a user-toggleable collection. Unknown names fall
/// back to the raw collection name rather than inventing a label.
String syncCollectionLabel(String collection) => switch (collection) {
  'mylist' => 'My List',
  'history' => 'Watch history',
  'reading_history' => 'Reading history',
  'categories' => 'Categories',
  'series_groups' => 'Series groups',
  'subscriptions' => 'Subscriptions',
  'notifications' => 'Notifications',
  _ => collection,
};

/// Account-scoped opt-out flags persisted in the existing
/// `library_sync_meta` Hive box (no new box, so backup coverage
/// classification is unchanged). Reads are synchronous for the
/// engine callback; a missing/unopened box or a corrupt value
/// reads as enabled, matching pre-opt-out behaviour instead of
/// silently stopping all sync.
class SyncCollectionPrefs {
  SyncCollectionPrefs({
    required Object? Function(String key) read,
    required Future<void> Function(String key, Object? value) write,
  }) : _read = read,
       _write = write;

  /// Production prefs over the shared sync-meta box. DI opens the
  /// box before constructing the engine so the callback can read.
  // Siklus197: library_sync_meta bersama bisa sudah terbuka
  // Box<dynamic>/Box<Object?>/Box<Object> oleh jalur lain,
  // atau tipe asing (Box<int>/skalar) - Hive.box polos throw
  // HiveError dan abort baca/tulis opt-out. Baca/tulis lewat
  // tipe yang benar-benar terbuka; tipe asing fail-closed
  // (default enabled, tulis no-op, box asing utuh
  // zero-write); tertutup dibuka lagi seperti semula.

  factory SyncCollectionPrefs.hive() => SyncCollectionPrefs(
    read: (key) => _hiveBox()?.get(key),
    write: (key, value) async {
      if (!Hive.isBoxOpen(boxName)) {
        await Hive.openBox<dynamic>(boxName);
      }
      final box = _hiveBox();
      if (box == null) {
        // jarum139: the shared box is open under a foreign type.
        // Never write into it, and never let an opt-out look
        // persisted when it was not.
        throw const SyncException('sync_unavailable');
      }
      if (value == null) {
        await box.delete(key);
      } else {
        await box.put(key, value);
      }
    },
  );

  /// jarum139: `library_sync_meta` is shared, so it may already be
  /// open as a typed box. A plain `Hive.box(boxName)` then throws
  /// HiveError, aborting the engine's synchronous read instead of
  /// the documented corrupt-reads-enabled. Only the untyped /
  /// Object spellings can hold our bool flags; any other open type
  /// reads as absent and refuses writes (see hive()).
  static Box<dynamic>? _hiveBox() {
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

  static const String boxName = 'library_sync_meta';

  final Object? Function(String key) _read;
  final Future<void> Function(String key, Object? value) _write;

  static String keyFor(String userId, String collection) =>
      'sync_collection_opt_out:v1:${userId.length}:$userId:$collection';

  /// True when [collection] may sync for [userId]. Non-toggleable
  /// collections and a missing account always read enabled; the
  /// engine gate still decides whether sync may run at all.
  bool isEnabled(String? userId, String collection) {
    if (userId == null || userId.isEmpty) return true;
    if (!isUserSyncCollection(collection)) return true;
    return _read(keyFor(userId, collection)) != true;
  }

  bool isOptedOut(String? userId, String collection) =>
      !isEnabled(userId, collection);

  /// Persist an explicit opt-in/opt-out. Opting back in removes the
  /// flag so the grandfathered default applies again. Throws
  /// [ArgumentError] for collections that are not user-toggleable
  /// (including names outside [kSyncCollections]).
  Future<void> setEnabled(
    String userId,
    String collection, {
    required bool enabled,
  }) async {
    if (userId.isEmpty) {
      throw ArgumentError.value(userId, 'userId', 'must not be empty');
    }
    if (!isUserSyncCollection(collection)) {
      throw ArgumentError.value(
        collection,
        'collection',
        'not a user-toggleable sync collection',
      );
    }
    await _write(keyFor(userId, collection), enabled ? null : true);
  }
}


