/// Penyimpanan perpustakaan lokal: impor EPUB/CBZ/PDF terikat profil.
///
/// Aturan yang dikunci di sini (mengikuti pola gate impor lokal yang
/// sudah ada, mis. danmaku):
///
/// - Fail-closed: gate identitas harus termuat, profil bukan Anak
///   (berkas lokal tidak punya rating konten yang bisa dipercaya),
///   incognito mati (impor tidak persist saat incognito). Default
///   [LocalLibraryGate] semuanya tertutup.
/// - Terikat identitas: direktori per `ownerKey:profileId` di-hash,
///   jadi profil `default` akun A tidak pernah membaca perpustakaan
///   profil `default` akun B, dan id mentah tidak muncul di path.
/// - Validasi dulu, tulis kemudian: berkas jahat/rusak ditolak
///   validator anti zip-bomb sebelum satu byte pun ditulis; penulisan
///   lewat berkas sementara + rename, indeks diperbarui atomik, dan
///   kegagalan di tengah jalan membersihkan sisa parsial.
/// - Dedupe per isi (SHA-256): impor ulang berkas sama mengembalikan
///   entri lama tanpa salinan kedua.
/// - Nol jaringan, nol log: nama/judul/path berkas tidak pernah
///   di-log; nama tampil hanya hidup di indeks lokal profil itu.
///
/// UI layar perpustakaan adalah wilayah settings/reader; seam
/// produksi (picker + gate segar) ada di
/// `lib/features/reader/local_library_import.dart` dan store ini
/// terdaftar di DI sebagai lazy singleton.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../profiles/profile_scope.dart' show stripUnsafeProfileChars;
import 'local_book_validator.dart';

/// Snapshot gate identitas untuk satu operasi perpustakaan lokal.
/// Default fail-closed: pemanggil produksi mengisi dari store profil
/// + incognito yang segar tiap operasi.
class LocalLibraryGate {
  const LocalLibraryGate({
    this.identityLoaded = false,
    this.ownerKey = '',
    this.profileId = '',
    this.isKidsProfile = true,
    this.incognito = true,
  });

  final bool identityLoaded;

  /// Kunci pemilik akun (bukan nama tampil); digabung [profileId]
  /// lalu di-hash untuk nama direktori.
  final String ownerKey;
  final String profileId;
  final bool isKidsProfile;
  final bool incognito;

  bool get _identityBound =>
      identityLoaded && ownerKey.isNotEmpty && profileId.isNotEmpty;

  /// Impor/mutasi: identitas termuat + bukan Anak + incognito mati.
  bool get canImport => _identityBound && !isKidsProfile && !incognito;

  /// Membaca daftar tidak memersist apa pun, jadi incognito boleh;
  /// Anak tetap tertutup (impornya pun tertutup).
  bool get canList => _identityBound && !isKidsProfile;

  bool sameIdentity(LocalLibraryGate other) =>
      identityLoaded &&
      other.identityLoaded &&
      ownerKey == other.ownerKey &&
      profileId == other.profileId;
}

/// Satu buku lokal yang sudah terimpor untuk satu profil.
class LocalBookEntry {
  const LocalBookEntry({
    required this.id,
    required this.kind,
    required this.displayName,
    required this.fileBytes,
    required this.entryCount,
    required this.imageEntryCount,
    required this.importedAtEpochMs,
  });

  /// SHA-256 isi berkas (hex) — juga nama berkas di disk + ekstensi.
  final String id;
  final LocalBookKind kind;

  /// Nama berkas asal yang sudah dibersihkan, hanya untuk tampil.
  final String displayName;
  final int fileBytes;
  final int entryCount;
  final int imageEntryCount;
  final int importedAtEpochMs;

  String get storedFileName => '$id.${kind.extension}';

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.extension,
    'displayName': displayName,
    'fileBytes': fileBytes,
    'entryCount': entryCount,
    'imageEntryCount': imageEntryCount,
    'importedAtEpochMs': importedAtEpochMs,
  };

  /// Null bila baris indeks rusak/dimanipulasi — baris seperti itu
  /// tidak pernah dipercaya (id harus hex SHA-256 persis supaya
  /// tidak bisa menunjuk keluar direktori profil).
  static LocalBookEntry? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final kindName = raw['kind'];
    final displayName = raw['displayName'];
    final fileBytes = raw['fileBytes'];
    final entryCount = raw['entryCount'];
    final imageEntryCount = raw['imageEntryCount'];
    final importedAt = raw['importedAtEpochMs'];
    if (id is! String || !_sha256Hex.hasMatch(id)) return null;
    final kind = switch (kindName) {
      'epub' => LocalBookKind.epub,
      'cbz' => LocalBookKind.cbz,
      'pdf' => LocalBookKind.pdf,
      _ => null,
    };
    if (kind == null) return null;
    if (displayName is! String ||
        fileBytes is! int ||
        entryCount is! int ||
        imageEntryCount is! int ||
        importedAt is! int) {
      return null;
    }
    if (fileBytes < 0 || entryCount < 0 || imageEntryCount < 0) return null;
    return LocalBookEntry(
      id: id,
      kind: kind,
      displayName: _sanitizeDisplayName(displayName),
      fileBytes: fileBytes,
      entryCount: entryCount,
      imageEntryCount: imageEntryCount,
      importedAtEpochMs: importedAt,
    );
  }
}

final RegExp _sha256Hex = RegExp(r'^[0-9a-f]{64}$');

String _sanitizeDisplayName(String raw) {
  final base = raw.split('/').last.split(r'\').last;
  var cleaned = stripUnsafeProfileChars(base).trim();
  if (cleaned.isEmpty) cleaned = 'Berkas lokal';
  if (cleaned.length > 120) cleaned = cleaned.substring(0, 120);
  return cleaned;
}

/// Hasil impor: [entry] terisi bila sukses (termasuk dedupe),
/// [reason] terisi bila ditolak. [alreadyPresent] menandai dedupe.
class LocalBookImportResult {
  const LocalBookImportResult.success(this.entry, {this.alreadyPresent = false})
    : reason = null;

  const LocalBookImportResult.rejected(this.reason)
    : entry = null,
      alreadyPresent = false;

  final LocalBookEntry? entry;
  final LocalBookRejectReason? reason;
  final bool alreadyPresent;

  bool get ok => entry != null;
}

class LocalLibraryStore {
  LocalLibraryStore({
    required Future<Directory> Function() rootResolver,
    LocalBookLimits limits = const LocalBookLimits(),
    DateTime Function()? clock,
  }) : _rootResolver = rootResolver,
       _limits = limits,
       _clock = clock ?? DateTime.now;

  /// Produksi: `<dokumen aplikasi>/local_library/`.
  factory LocalLibraryStore.production() => LocalLibraryStore(
    rootResolver: () async {
      final docs = await getApplicationDocumentsDirectory();
      return Directory('${docs.path}/local_library');
    },
  );

  final Future<Directory> Function() _rootResolver;
  final LocalBookLimits _limits;
  final DateTime Function() _clock;
  final Random _random = Random.secure();

  /// Serialisasi mutasi: dua impor bersamaan tidak boleh saling
  /// menimpa indeks profil yang sama.
  Future<void> _mutationTail = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _mutationTail.then((_) => action());
    _mutationTail = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<Directory> _profileDir(LocalLibraryGate gate) async {
    final root = await _rootResolver();
    final bucket = sha256
        .convert(utf8.encode('${gate.ownerKey}:${gate.profileId}'))
        .toString()
        .substring(0, 32);
    return Directory('${root.path}/$bucket');
  }

  /// Impor berkas di [sourcePath] untuk identitas [gate].
  ///
  /// [gateStillOpen] (opsional) dicek ulang tepat sebelum commit
  /// rename: bila identitas berganti / gate menutup selagi berkas
  /// dibaca+divalidasi, impor dibuang tanpa sisa. Pemanggil produksi
  /// mengisinya dengan snapshot gate segar.
  Future<LocalBookImportResult> importFile(
    String sourcePath,
    LocalLibraryGate gate, {
    bool Function()? gateStillOpen,
  }) => _serialized(
    () => _importFile(sourcePath, gate, gateStillOpen: gateStillOpen),
  );

  Future<LocalBookImportResult> _importFile(
    String sourcePath,
    LocalLibraryGate gate, {
    bool Function()? gateStillOpen,
  }) async {
    if (!gate.canImport) {
      return const LocalBookImportResult.rejected(
        LocalBookRejectReason.gateClosed,
      );
    }
    final source = File(sourcePath);
    final int sourceBytes;
    try {
      sourceBytes = await source.length();
    } catch (_) {
      return const LocalBookImportResult.rejected(
        LocalBookRejectReason.unreadableSource,
      );
    }
    // Cap ukuran sebelum membaca isi ke memori.
    if (sourceBytes > _limits.maxFileBytes) {
      return const LocalBookImportResult.rejected(
        LocalBookRejectReason.fileTooLarge,
      );
    }
    final Uint8List bytes;
    try {
      bytes = await source.readAsBytes();
    } catch (_) {
      return const LocalBookImportResult.rejected(
        LocalBookRejectReason.unreadableSource,
      );
    }
    if (bytes.length != sourceBytes) {
      // Berkas berubah selagi dibaca: jangan percaya hasilnya.
      return const LocalBookImportResult.rejected(
        LocalBookRejectReason.unreadableSource,
      );
    }
    final displayName = _sanitizeDisplayName(sourcePath);
    // Validator memakai nama asli (ekstensi nama sangat panjang
    // tidak boleh terpotong sanitasi tampilan).
    final validation = validateLocalBook(
      bytes,
      sourcePath.split('/').last.split(r'\').last,
      limits: _limits,
    );
    if (!validation.valid) {
      return LocalBookImportResult.rejected(validation.reason!);
    }
    final kind = validation.kind!;
    final id = sha256.convert(bytes).toString();

    final dir = await _profileDir(gate);
    final index = await _readIndex(dir);
    if (index == null) {
      return const LocalBookImportResult.rejected(
        LocalBookRejectReason.corruptLibraryIndex,
      );
    }
    final existing = index.where((e) => e.id == id).firstOrNull;
    if (existing != null &&
        await File('${dir.path}/${existing.storedFileName}').exists()) {
      return LocalBookImportResult.success(existing, alreadyPresent: true);
    }

    final entry = LocalBookEntry(
      id: id,
      kind: kind,
      displayName: displayName,
      fileBytes: bytes.length,
      entryCount: validation.entryCount,
      imageEntryCount: validation.imageEntryCount,
      importedAtEpochMs: _clock().millisecondsSinceEpoch,
    );
    final target = File('${dir.path}/${entry.storedFileName}');
    File? temp;
    var committed = false;
    try {
      await dir.create(recursive: true);
      temp = File('${dir.path}/.tmp-${_random.nextInt(1 << 32)}');
      await temp.writeAsBytes(bytes, flush: true);
      // Commit point: gate harus masih terbuka untuk identitas sama.
      if (gateStillOpen != null && !gateStillOpen()) {
        return const LocalBookImportResult.rejected(
          LocalBookRejectReason.gateClosed,
        );
      }
      await temp.rename(target.path);
      committed = true;
      temp = null;
      final next = [
        for (final e in index)
          if (e.id != id) e,
        entry,
      ];
      if (!await _writeIndex(dir, next)) {
        // Indeks gagal: buku tanpa indeks adalah sisa parsial.
        await _deleteQuietly(target);
        committed = false;
        return const LocalBookImportResult.rejected(
          LocalBookRejectReason.storageFailure,
        );
      }
      return LocalBookImportResult.success(entry);
    } catch (_) {
      if (committed) await _deleteQuietly(target);
      return const LocalBookImportResult.rejected(
        LocalBookRejectReason.storageFailure,
      );
    } finally {
      if (temp != null) await _deleteQuietly(temp);
    }
  }

  /// Daftar buku profil [gate], terbaru dulu. Gate tertutup atau
  /// indeks rusak menghasilkan daftar kosong (fail-closed, tanpa
  /// membocorkan keberadaan perpustakaan profil lain).
  Future<List<LocalBookEntry>> listBooks(LocalLibraryGate gate) async {
    if (!gate.canList) return const [];
    final dir = await _profileDir(gate);
    final index = await _readIndex(dir);
    if (index == null) return const [];
    final sorted = [...index]
      ..sort((a, b) => b.importedAtEpochMs.compareTo(a.importedAtEpochMs));
    return sorted;
  }

  /// Path berkas tersimpan untuk [entry] milik [gate], atau null bila
  /// gate tertutup. Reader membuka path ini (CBZ lewat skema `cbz:`
  /// yang sudah ada); path tidak pernah di-log di sini.
  Future<String?> storedPathFor(
    LocalBookEntry entry,
    LocalLibraryGate gate,
  ) async {
    if (!gate.canList) return null;
    final dir = await _profileDir(gate);
    final file = File('${dir.path}/${entry.storedFileName}');
    return await file.exists() ? file.path : null;
  }

  /// Hapus satu buku + baris indeksnya. Mutasi: gate impor penuh.
  Future<bool> removeBook(String id, LocalLibraryGate gate) =>
      _serialized(() => _removeBook(id, gate));

  Future<bool> _removeBook(String id, LocalLibraryGate gate) async {
    if (!gate.canImport || !_sha256Hex.hasMatch(id)) return false;
    final dir = await _profileDir(gate);
    final index = await _readIndex(dir);
    if (index == null) return false;
    final entry = index.where((e) => e.id == id).firstOrNull;
    if (entry == null) return false;
    final next = [
      for (final e in index)
        if (e.id != id) e,
    ];
    if (!await _writeIndex(dir, next)) return false;
    await _deleteQuietly(File('${dir.path}/${entry.storedFileName}'));
    return true;
  }

  /// Profil dihapus: seluruh perpustakaan lokalnya ikut hilang,
  /// bucket tidak boleh bangkit lagi untuk profil baru ber-id sama.
  /// Dipanggil dari hook penghapusan profil di DI; tanpa gate karena
  /// pemanggilnya adalah jalur penghapusan identitas itu sendiri.
  Future<void> forgetProfile(String ownerKey, String profileId) =>
      _serialized(() => _forgetProfile(ownerKey, profileId));

  Future<void> _forgetProfile(String ownerKey, String profileId) async {
    if (ownerKey.isEmpty || profileId.isEmpty) return;
    final dir = await _profileDir(
      LocalLibraryGate(
        identityLoaded: true,
        ownerKey: ownerKey,
        profileId: profileId,
        isKidsProfile: false,
        incognito: false,
      ),
    );
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // Best-effort seperti forgetProfile store lain.
    }
  }

  /// Indeks profil: daftar kosong bila belum ada; null bila berkas
  /// indeks ada tapi rusak (fail-closed — jangan timpa diam-diam).
  Future<List<LocalBookEntry>?> _readIndex(Directory dir) async {
    final file = File('${dir.path}/index.json');
    if (!await file.exists()) return const [];
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map || decoded['version'] != 1) return null;
      final rawBooks = decoded['books'];
      if (rawBooks is! List) return null;
      final entries = <LocalBookEntry>[];
      for (final raw in rawBooks) {
        final entry = LocalBookEntry.tryFromJson(raw);
        if (entry == null) return null;
        entries.add(entry);
      }
      return entries;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _writeIndex(
    Directory dir,
    List<LocalBookEntry> entries,
  ) async {
    File? temp;
    try {
      await dir.create(recursive: true);
      temp = File('${dir.path}/.index-${_random.nextInt(1 << 32)}.tmp');
      await temp.writeAsString(
        jsonEncode({
          'version': 1,
          'books': [for (final e in entries) e.toJson()],
        }),
        flush: true,
      );
      await temp.rename('${dir.path}/index.json');
      temp = null;
      return true;
    } catch (_) {
      return false;
    } finally {
      if (temp != null) await _deleteQuietly(temp);
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best-effort cleanup; kegagalan hapus tidak mengubah verdict.
    }
  }
}
