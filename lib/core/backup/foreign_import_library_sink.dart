/// Sink nyata impor backup aplikasi lain (lanjutan A1): entri bersih
/// hasil pratinjau disimpan tambah-saja ke box Hive sendiri yang
/// ter-scope per profil, menunggu pencocokan katalog. Tidak pernah
/// menimpa/menghapus entri yang sudah ada, tidak menulis ke profil
/// lain, dan profil tamu ditolak. Baca ulang juga ter-gate:
/// Kids/incognito/identitas belum termuat melihat daftar kosong,
/// entri dewasa/tidak diketahui tidak pernah bocor ke profil yang
/// gate-nya menolak.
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

  Future<Box<Map>> _box() async => Hive.isBoxOpen(boxName)
      ? Hive.box<Map>(boxName)
      : Hive.openBox<Map>(boxName);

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
      final statusName = value['adultStatus'];
      final status = CatalogAdultStatus.values.firstWhere(
        (s) => s.name == statusName,
        orElse: () => CatalogAdultStatus.unknown,
      );
      if (!gate.allows(status)) continue;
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

/// Bangun gate katalog dari keadaan profil saat ini. Semua nilai
/// yang tidak diketahui jatuh ke tertutup: identitas belum termuat,
/// tamu, incognito, dan toggle 18+ mati memblokir sesuai.
/// Tanpa gate umur (owner menghapusnya total 20 Des): profil
/// apa pun yang termuat diperlakukan sama; field isKids pada
/// CatalogGateContext bersama selalu false dari jalur backup.
/// [CatalogGateContext]. Tamu diperlakukan sebagai identitas yang
/// belum termuat (tertutup total): sink memang menolak menulis ke
/// bucket tamu, jadi pratinjau tidak boleh menjanjikan entri aman
/// yang pasti gagal diterapkan.
///
/// Toggle 18+ adalah dua opt-in eksplisit yang sudah ada di
/// Privacy, bukan pref baru: katalog dewasa
/// (`PlaybackPrefs.adultMetadata`, judul 18+ dari katalog
/// metadata) dan sumber NSFW (`PlaybackPrefs.nsfwSources`).
/// Salah satu menyala dihitung opt-in dewasa, sama seperti gate
/// judul dewasa di Detail (galeri/unduhan). Toggle khusus sumber
/// Aniyomi tidak dihitung: itu soal daftar sumber satu ekosistem,
/// bukan judul katalog. Keduanya bawaan mati; pemanggil membaca
/// ulang nilainya segar saat pratinjau DAN saat terapkan, jadi
/// toggle yang dimatikan di tengah menolak entri dewasa/tidak
/// diketahui pada penerapan.
CatalogGateContext catalogGateForProfile({
  required bool identityLoaded,
  required bool isIncognito,
  bool isGuest = false,
  bool adultCatalogueToggle = false,
  bool nsfwSourcesToggle = false,
}) => CatalogGateContext(
  identityLoaded: identityLoaded && !isGuest,
  isKids: false,
  isIncognito: isIncognito,
  adultToggle18: adultCatalogueToggle || nsfwSourcesToggle,
);
