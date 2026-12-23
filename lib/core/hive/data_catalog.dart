/// AY72: katalog skema data pribadi di kode.
///
/// Satu peta resmi per koleksi/box: pemilik, kunci identitas,
/// ikut sync/ekspor/backup/LAN atau tidak, retensi, versi
/// skema, cascade hapus, kelas data. Policy murni: katalog
/// tidak membuka box dan tidak menulis apa pun. Koleksi
/// rahasia tidak pernah sync/ekspor/backup/LAN — validator
/// menolak katalog yang melanggar, jadi fitur baru tidak
/// bisa diam-diam membawa rahasia keluar perangkat.
/// Katalog bawaan hanya memuat entri yang flag-nya
/// terverifikasi di kode saat ini; enumerasi box penuh
/// memakai [unregisteredDataCollections] terhadap daftar
/// box yang ditemukan pemanggil (registry AY16 bila sudah
/// mendarat), bukan daftar karangan di sini.
enum DataOwner { account, profile, device }

enum DataClass { normal, sensitive, secret }

class DataCollectionEntry {
  const DataCollectionEntry({
    required this.name,
    required this.owner,
    required this.identityKey,
    required this.sync,
    required this.export,
    required this.backup,
    required this.lan,
    required this.retentionDays,
    required this.schemaVersion,
    required this.cascadeDelete,
    required this.dataClass,
  });

  final String name;
  final DataOwner owner;

  /// Kunci identitas pemilik (mis. profileId/accountId/device).
  final String identityKey;
  final bool sync;
  final bool export;
  final bool backup;
  final bool lan;

  /// Hari retensi; -1 = sampai pemilik menghapus.
  final int retentionDays;
  final int schemaVersion;

  /// Ikut terhapus saat pemilik (profil/akun) dihapus.
  final bool cascadeDelete;
  final DataClass dataClass;
}

/// Entri terverifikasi di head AY71: saved_links lokal
/// per-profil tanpa sync (saved_links_store.dart), stamp
/// versi penyimpanan global (storage_version.dart).
const List<DataCollectionEntry> hutatsuDataCatalog = [
  DataCollectionEntry(
    name: 'saved_links',
    owner: DataOwner.profile,
    identityKey: 'profileId',
    sync: false,
    export: false,
    backup: false,
    lan: false,
    retentionDays: -1,
    schemaVersion: 1,
    cascadeDelete: true,
    dataClass: DataClass.sensitive,
  ),
  DataCollectionEntry(
    name: 'hutatsu_meta',
    owner: DataOwner.device,
    identityKey: 'device',
    sync: false,
    export: false,
    backup: false,
    lan: false,
    retentionDays: -1,
    schemaVersion: 1,
    cascadeDelete: false,
    dataClass: DataClass.normal,
  ),
];

/// Kesalahan katalog; kosong = sah.
List<String> validateDataCatalog(List<DataCollectionEntry> entries) {
  final errors = <String>[];
  final seen = <String>{};
  for (final e in entries) {
    if (e.name.isEmpty) errors.add('nama koleksi kosong');
    if (!seen.add(e.name)) errors.add('koleksi duplikat: ${e.name}');
    if (e.identityKey.isEmpty) {
      errors.add('${e.name}: kunci identitas kosong');
    }
    if (e.schemaVersion < 1) {
      errors.add('${e.name}: versi skema ${e.schemaVersion}');
    }
    if (e.retentionDays == 0 || e.retentionDays < -1) {
      errors.add('${e.name}: retensi ${e.retentionDays}');
    }
    if (e.dataClass == DataClass.secret &&
        (e.sync || e.export || e.backup || e.lan)) {
      errors.add('${e.name}: rahasia tidak boleh keluar perangkat');
    }
    if (e.owner != DataOwner.device && !e.cascadeDelete) {
      errors.add('${e.name}: data pemilik wajib cascade hapus');
    }
  }
  return errors;
}

/// Nama koleksi/box yang ditemukan di kode tetapi belum
/// terdaftar di katalog — box baru wajib daftar atau merah.
List<String> unregisteredDataCollections(
  Set<String> discovered,
  List<DataCollectionEntry> catalog,
) {
  final known = {for (final e in catalog) e.name};
  return discovered.difference(known).toList()..sort();
}
