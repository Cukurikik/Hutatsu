/// Sink nyata impor backup aplikasi lain (lanjutan A1): entri bersih
/// hasil pratinjau disimpan tambah-saja ke box Hive sendiri yang
/// ter-scope per profil, menunggu pencocokan katalog. Tidak pernah
/// menimpa/menghapus entri yang sudah ada, tidak menulis ke profil
/// lain, dan profil tamu ditolak. Baca ulang juga ter-gate:
/// incognito/identitas belum termuat melihat daftar kosong.
library;

import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../metadata/catalog_id_mapping.dart';
import 'foreign_backup_import.dart';

class ForeignImportLibrarySink implements ForeignImportSink {
  ForeignImportLibrarySink({
    required ProfileId Function() currentProfileId,
    DateTime Function()? now,
  }) : _currentProfileId = currentProfileId,
       _now = now ?? DateTime.now;

  final ProfileId Function() _currentProfileId;
  final DateTime Function() _now;
  Future<void> _tail = Future.value();

  static const String boxName = 'foreign_import_library';
  static const String _entryPrefix = 'entry:';

  // Siklus130: box bisa sudah terbuka Box<dynamic>/
  // Box<Object?>/Box<Object> oleh jalur lain, atau
  // tipe asing (Box<String>/List/skalar) — Hive.box<Map>
  // throw HiveError dan abort add/list/purge sink
  // (pola siklus118-129). Baca/tulis lewat tipe yang
  // benar-benar terbuka; tipe asing fail-closed
  // (add false, list kosong, purge 0, box utuh).
  Future<_SinkBox> _box() async {
    if (!Hive.isBoxOpen(boxName)) {
      return _SinkBox.of(await Hive.openBox<Map>(boxName));
    }
    for (final open in <_SinkBox Function()>[
      () => _SinkBox.of(Hive.box<Map>(boxName)),
      () => _SinkBox.of(Hive.box<dynamic>(boxName)),
      () => _SinkBox.of(Hive.box<Object?>(boxName)),
      () => _SinkBox.of(Hive.box<Object>(boxName)),
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    return const _SinkBox.unavailable();
  }

  String _keyFor(ProfileId profileId, ForeignBackupEntry entry) =>
      profileScopedKey(profileId, '$_entryPrefix${hiveKey(entry.dedupeKey)}');

  bool _isOwnKey(ProfileId profileId, Object? key) {
    if (key is! String) return false;
    if (profileId == kDefaultProfileId) {
      return key.startsWith(_entryPrefix);
    }
    return key.startsWith(profileScopePrefix(profileId));
  }

  Set<String> _refsOf(Map<dynamic, dynamic> value) {
    final refs = value['refs'];
    if (refs is! List) return const {};
    return {for (final r in refs) if (r is String) r};
  }

  /// Tambah-saja. False bila profil tamu, atau entri berbagi
  /// referensi katalog apa pun dengan yang sudah tersimpan di
  /// profil aktif (dedup lintas file, bukan hanya dalam satu file).
  @override
  Future<bool> add(ForeignBackupEntry entry) {
    // Serialisasi: dua add bersamaan dengan referensi sama tidak
    // boleh sama-sama lolos scan dedup lalu saling menimpa.
    final run = _tail.then((_) => _add(entry));
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<bool> _add(ForeignBackupEntry entry) async {
    final profileId = _currentProfileId();
    if (profileId == kGuestProfileId) return false;
    final box = await _box();
    if (!box.available) return false;
    final entryRefs = entry.refs.map((r) => r.key).toSet();
    for (final key in box.keys) {
      if (!_isOwnKey(profileId, key)) continue;
      final value = box.get(key);
      if (value != null && _refsOf(value).any(entryRefs.contains)) {
        return false;
      }
    }
    final key = _keyFor(profileId, entry);
    if (box.containsKey(key)) return false;
    await box.put(key, <String, Object?>{
      ...entry.toSanitizedJson(),
      'importedAt': _now().toUtc().toIso8601String(),
    });
    return true;
  }

  /// Entri tersimpan profil aktif yang lolos [gate] saat ini juga.
  /// Gate tertutup total (identitas/incognito) = daftar kosong.
  Future<List<Map<String, Object?>>> listForActiveProfile({
    required CatalogGateContext gate,
  }) async {
    if (!gate.identityLoaded || gate.isIncognito) return const [];
    final profileId = _currentProfileId();
    if (profileId == kGuestProfileId) return const [];
    final box = await _box();
    final out = <Map<String, Object?>>[];
    for (final key in box.keys) {
      if (!_isOwnKey(profileId, key)) continue;
      final value = box.get(key);
      if (value == null) continue;
      // Status dewasa tersimpan adalah metadata saja; gate yang
      // terbuka di atas menampilkan semua entri profil ini.
      out.add(Map<String, Object?>.from(value));
    }
    out.sort(
      (a, b) => '${a['title']}'.toLowerCase().compareTo(
        '${b['title']}'.toLowerCase(),
      ),
    );
    return List.unmodifiable(out);
  }

  /// Hapus seluruh entri impor milik [profileId] saja (purge profil).
  /// Mengembalikan jumlah yang terhapus; profil lain tidak tersentuh.
  Future<int> purgeProfile(ProfileId profileId) async {
    if (profileId == kGuestProfileId) return 0;
    final box = await _box();
    final keys = [
      for (final key in box.keys)
        if (_isOwnKey(profileId, key)) key,
    ];
    await box.deleteAll(keys);
    return keys.length;
  }
}

/// Adapter box sink: satu definisi akses untuk tipe
/// terbuka apa pun; nilai bukan Map dilewati
/// fail-closed oleh pemanggil lewat [get] null.
class _SinkBox {
  const _SinkBox._(
    this.available,
    this._keys,
    this._get,
    this._contains,
    this._put,
    this._deleteAll,
  );

  const _SinkBox.unavailable()
    : available = false,
      _keys = null,
      _get = null,
      _contains = null,
      _put = null,
      _deleteAll = null;

  static _SinkBox of<T>(Box<T> box) => _SinkBox._(
    true,
    () => box.keys,
    (key) => box.get(key),
    box.containsKey,
    (key, value) => box.put(key, value as T),
    (keys) => box.deleteAll(keys),
  );

  final bool available;
  final Iterable<dynamic> Function()? _keys;
  final Object? Function(String key)? _get;
  final bool Function(String key)? _contains;
  final Future<void> Function(String key, Map<String, Object?> value)? _put;
  final Future<void> Function(List<dynamic> keys)? _deleteAll;

  Iterable<dynamic> get keys => _keys?.call() ?? const [];
  Map<dynamic, dynamic>? get(String key) {
    final value = _get?.call(key);
    return value is Map ? value : null;
  }

  bool containsKey(String key) => _contains?.call(key) ?? false;
  Future<void> put(String key, Map<String, Object?> value) async =>
      _put?.call(key, value);
  Future<void> deleteAll(List<dynamic> keys) async =>
      _deleteAll?.call(keys);
}

/// Bangun gate katalog dari keadaan profil saat ini. Siklus93:
/// gate umur dicabut dari jalur impor ini — entri dewasa/tidak
/// diketahui tidak lagi diblokir profil atau toggle apa pun.
/// Yang tetap fail-closed hanya identitas belum termuat, tamu,
/// dan incognito. Tamu diperlakukan sebagai identitas yang
/// belum termuat (tertutup total): sink memang menolak menulis
/// ke bucket tamu, jadi pratinjau tidak boleh menjanjikan entri
/// yang pasti gagal diterapkan. Siklus94: fondasi
/// CatalogGateContext sendiri nol field gate umur.
CatalogGateContext catalogGateForProfile({
  required bool identityLoaded,
  required bool isIncognito,
  bool isGuest = false,
}) => CatalogGateContext(
  identityLoaded: identityLoaded && !isGuest,
  isIncognito: isIncognito,
);
