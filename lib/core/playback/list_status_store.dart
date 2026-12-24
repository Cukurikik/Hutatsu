import 'package:flutter/foundation.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hive/hive.dart';

import '../models/media_item.dart';
import '../models/watch_status.dart';
import '../profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Local, device-side status for every title in My List, keyed by
/// `sourceId::id`. Deliberately a SEPARATE box from [MyListStore] (which clears
/// + repopulates on Appwrite login) so a cloud pull never wipes statuses. For
/// anime the authoritative copy lives on AniList; this is the local mirror that
/// also covers movies and offline use.
class ListStatusStore {
  ListStatusStore({String? Function()? currentProfileId})
    : _currentProfileId = currentProfileId;

  final String? Function()? _currentProfileId;
  ProfileId get _profileId => ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);

  static const String boxName = 'list_status';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }


  /// Bumped on every change so My List can rebuild.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  String keyOf(MediaItem m) =>
      profileScopedKey(_profileId, hiveKey('${m.sourceId}::${m.id}'));

  // Siklus84 RB2 lime: junk fail-closed. Cast `as String?` dulu
  // crash TypeError pada junk non-string di box (korup/penulis
  // asing/backup-transfer), nol guard box tertutup crash
  // HiveError, dan setStatusRaw menyimpan nama junk apa pun.
  // Baca: box tertutup/junk/nama unknown -> null. Tulis: box
  // tertutup -> inert (revision tidak naik, tidak ada yang
  // berubah). Preseden search_history siklus83.
  // Siklus93 RB2 lime: box terbuka tipe asing fail-closed.
  // Hive.box polos crash HiveError saat box sudah terbuka
  // sebagai tipe lain; baca null, tulis/hapus inert revision
  // tidak naik, box asing utuh. Box tertutup tetap null
  // tanpa reopen, persis perilaku siklus84.
  Box? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box(boxName);
    } on HiveError {
      return null;
    }
  }

  WatchStatus? _read(String key) {
    final box = _boxOrNull;
    if (box == null) return null;
    final raw = box.get(key);
    return raw is String ? watchStatusFromName(raw) : null;
  }

  WatchStatus? statusOf(MediaItem m) => _read(keyOf(m));

  WatchStatus? statusOfKey(String key) => _read(key);

  Future<void> setStatus(MediaItem m, WatchStatus status) async {
    final box = _boxOrNull;
    if (box == null) return;
    await box.put(keyOf(m), status.name);
    revision.value++;
  }

  Future<void> setStatusKey(String key, WatchStatus status) async {
    final box = _boxOrNull;
    if (box == null) return;
    await box.put(key, status.name);
    revision.value++;
  }

  Future<void> remove(MediaItem m) async {
    final box = _boxOrNull;
    if (box == null) return;
    await box.delete(keyOf(m));
    revision.value++;
  }

  /// Hydrate the local mirror from a persisted status name (used when a cloud
  /// pull carries a status). Does NOT bump [revision] — the pull triggers a
  /// single My List refresh once it finishes, so per-item bumps would just
  /// churn. A null name clears the entry.
  Future<void> setStatusRaw(String key, String? name) async {
    final box = _boxOrNull;
    if (box == null) return;
    // Hanya nama WatchStatus sah yang disimpan (padding
    // dinormalisasi ke nama kanonik); null/unknown/blank
    // menghapus entri, persis semantik null, supaya junk
    // cloud pull tidak ikut box backup/transfer.
    final status = name == null ? null : watchStatusFromName(name.trim());
    if (status == null) {
      await box.delete(key);
    } else {
      await box.put(key, status.name);
    }
  }
}
