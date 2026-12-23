/// Impor backup aplikasi lain dengan pratinjau sebelum terapkan
/// (Audit Skills A1).
///
/// Alur wajib dua tahap:
/// 1. [ForeignBackupImporter.preview] — parse + sanitasi + hitung,
///    NOL penulisan. Hasilnya daftar entri bersih yang bisa
///    ditampilkan ke pengguna apa adanya.
/// 2. [ForeignBackupImporter.apply] — hanya jalan bila sidik jari
///    pratinjau yang dikonfirmasi pengguna cocok persis dan gate
///    profil diperiksa ulang saat itu juga. Gate yang berubah
///    di antara pratinjau dan terapkan (incognito, identitas
///    hilang, tamu) menolak penerapan.
///
/// Hanya ID TMDB/MAL/Kitsu yang diterima (lihat
/// catalog_id_mapping.dart). Entri yang hanya membawa ID katalog
/// lain dihitung sebagai tidak didukung dan dilewati — tidak
/// ditebak padanannya. Kredensial apa pun di file asing (token,
/// password, cookie, dsb.) tidak pernah disalin ke pratinjau.
///
/// Penerapan tidak pernah menimpa atau menghapus: sink menjawab
/// "sudah ada" dan entri itu dihitung, bukan diganti.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../metadata/catalog_id_mapping.dart';

/// Status tontonan/bacaan hasil normalisasi allowlist.
enum ForeignEntryStatus { watching, completed, planned, paused, dropped }

/// Satu entri bersih siap impor. Hanya field ini yang boleh keluar
/// dari parser; field asing lain dibuang di pintu masuk.
class ForeignBackupEntry {
  ForeignBackupEntry({
    required this.title,
    required this.refs,
    this.year,
    this.mediaType = CatalogMediaType.unknown,
    this.adultStatus = CatalogAdultStatus.unknown,
    this.status,
    this.progress,
    this.rating,
  });

  final String title;

  /// Minimal satu referensi TMDB/MAL/Kitsu yang valid.
  final Set<CatalogRef> refs;
  final int? year;
  final CatalogMediaType mediaType;
  final CatalogAdultStatus adultStatus;
  final ForeignEntryStatus? status;

  /// Episode/chapter terakhir, 0..100000.
  final int? progress;

  /// Skor pengguna skala 0–10.
  final double? rating;

  /// Kunci dedupe: referensi terurut, bukan judul (judul sama
  /// untuk karya berbeda tidak boleh saling menelan).
  String get dedupeKey {
    final keys = refs.map((r) => r.key).toList()..sort();
    return keys.join('|');
  }

  CatalogIdentity toIdentity() => CatalogIdentity(
    title: title,
    year: year,
    mediaType: mediaType,
    adultStatus: adultStatus,
    refs: refs,
  );

  Map<String, Object?> toSanitizedJson() => {
    'title': title,
    'refs': (refs.map((r) => r.key).toList()..sort()),
    'year': year,
    'mediaType': mediaType.name,
    'adultStatus': adultStatus.name,
    'status': status?.name,
    'progress': progress,
    'rating': rating,
  };
}

/// Hasil pratinjau: entri bersih + hitungan jujur semua yang
/// dilewati beserta alasannya. Belum ada yang ditulis ke mana pun.
class ForeignBackupPreview {
  ForeignBackupPreview({
    required this.entries,
    required this.totalSeen,
    required this.duplicates,
    required this.invalid,
    required this.unsupportedCatalog,
    required this.blockedByGate,
  }) : fingerprint = _fingerprintOf(entries);

  final List<ForeignBackupEntry> entries;

  /// Total entri mentah yang terlihat di file.
  final int totalSeen;

  /// Entri dengan referensi sama seperti entri sebelumnya.
  final int duplicates;

  /// Entri rusak: tanpa judul, tanpa ID valid, tipe salah, dsb.
  final int invalid;

  /// Entri yang hanya punya ID katalog tidak didukung.
  final int unsupportedCatalog;

  /// Entri yang gate profil saat pratinjau menolak
  /// (identitas belum termuat/incognito).
  final int blockedByGate;

  /// Sidik jari isi pratinjau. Konfirmasi pengguna terikat ke
  /// sidik jari ini: file/pratinjau yang berubah sesudah
  /// ditampilkan tidak bisa diterapkan dengan konfirmasi lama.
  final String fingerprint;

  static String _fingerprintOf(List<ForeignBackupEntry> entries) {
    final canonical = jsonEncode([
      for (final e in entries) e.toSanitizedJson(),
    ]);
    return sha256.convert(utf8.encode(canonical)).toString();
  }
}

/// Laporan penerapan.
class ForeignImportReport {
  const ForeignImportReport({
    required this.added,
    required this.alreadyPresent,
    required this.refusedByGate,
    required this.rejected,
    this.rejectionReason,
  });

  final int added;
  final int alreadyPresent;

  /// Entri yang gate saat terapkan menolak (gate berubah).
  final int refusedByGate;

  /// True bila seluruh penerapan ditolak sebelum menulis apa pun
  /// (sidik jari tidak cocok / gate tertutup total).
  final bool rejected;
  final String? rejectionReason;
}

/// Tujuan penulisan entri impor. Implementasi nyata menulis ke
/// perpustakaan profil aktif; kontraknya: tambah-saja, tidak
/// menimpa, tidak menghapus. Mengembalikan false bila entri dengan
/// referensi yang sama sudah ada.
abstract interface class ForeignImportSink {
  Future<bool> add(ForeignBackupEntry entry);
}

class ForeignBackupImporter {
  const ForeignBackupImporter();

  /// Batas keras ukuran: file asing yang lebih besar ditolak
  /// utuh, bukan dipotong diam-diam.
  static const int maxEntries = 5000;
  static const int maxTitleLength = 300;

  static const List<String> _listKeys = [
    'entries',
    'items',
    'library',
    'favorites',
    'favourites',
    'watchlist',
    'history',
    'list',
  ];

  /// Kunci ID katalog yang tidak didukung. Kehadirannya tanpa ID
  /// yang didukung membuat entri dihitung tidak didukung.
  static const List<String> _unsupportedIdKeys = [
    'anilistId',
    'anilist_id',
    'anilist',
    'mangabakaId',
    'mangabaka_id',
    'mangabaka',
    'bangumiId',
    'bangumi_id',
    'simklId',
    'simkl_id',
    'traktId',
    'trakt_id',
    'imdbId',
    'imdb_id',
    'imdb',
  ];

  /// Parse [decoded] (hasil jsonDecode file asing) menjadi
  /// pratinjau. Melempar [FormatException] untuk bentuk tingkat
  /// atas yang tidak dikenal atau melebihi batas — menolak utuh
  /// lebih jujur daripada mengimpor sebagian diam-diam.
  ForeignBackupPreview preview(
    Object? decoded, {
    required CatalogGateContext gate,
  }) {
    final rawList = _extractList(decoded);
    if (rawList.length > maxEntries) {
      throw FormatException(
        'Backup berisi ${rawList.length} entri, melebihi batas '
        '$maxEntries; impor ditolak utuh.',
      );
    }

    final entries = <ForeignBackupEntry>[];
    var duplicates = 0;
    var invalid = 0;
    var unsupported = 0;
    var blocked = 0;

    for (final raw in rawList) {
      if (raw is! Map) {
        invalid++;
        continue;
      }
      final map = <String, Object?>{};
      for (final e in raw.entries) {
        if (e.key is String) map[e.key as String] = e.value;
      }

      final refs = <CatalogRef>{};
      void addRef(CatalogKind kind, List<String> keys) {
        for (final key in keys) {
          final ref = CatalogRef.tryParse(kind, map[key]);
          if (ref != null) {
            refs.add(ref);
            return;
          }
        }
      }

      addRef(CatalogKind.tmdb, const ['tmdbId', 'tmdb_id', 'tmdb']);
      addRef(CatalogKind.mal, const [
        'malId',
        'mal_id',
        'myAnimeListId',
        'myanimelist_id',
      ]);
      addRef(CatalogKind.kitsu, const ['kitsuId', 'kitsu_id', 'kitsu']);

      if (refs.isEmpty) {
        final hasUnsupported = _unsupportedIdKeys.any(
          (k) => map[k] != null && '${map[k]}'.trim().isNotEmpty,
        );
        if (hasUnsupported) {
          unsupported++;
        } else {
          invalid++;
        }
        continue;
      }

      final title = _cleanTitle(map['title'] ?? map['name']);
      if (title == null) {
        invalid++;
        continue;
      }

      final entry = ForeignBackupEntry(
        title: title,
        refs: refs,
        year: _cleanYear(map['year'] ?? map['releaseYear']),
        mediaType: _cleanMediaType(map['type'] ?? map['kind']),
        adultStatus: _cleanAdultStatus(map),
        status: _cleanStatus(map['status']),
        progress: _cleanProgress(
          map['progress'] ?? map['episodesWatched'] ?? map['chaptersRead'],
        ),
        rating: _cleanRating(map['rating'] ?? map['score']),
      );

      // Dedupe sebelum gate: duplikat dengan status dewasa lebih
      // ketat harus menang atas salinan "aman" karya yang sama,
      // termasuk bila salinan ketat itu sendiri terblokir gate.
      final existingIdx = entries.indexWhere(
        (e) => e.dedupeKey == entry.dedupeKey,
      );
      if (existingIdx >= 0) {
        duplicates++;
        if (_adultStrictness(entry.adultStatus) >
            _adultStrictness(entries[existingIdx].adultStatus)) {
          final old = entries[existingIdx];
          entries[existingIdx] = ForeignBackupEntry(
            title: old.title,
            refs: old.refs,
            year: old.year,
            mediaType: old.mediaType,
            adultStatus: entry.adultStatus,
            status: old.status,
            progress: old.progress,
            rating: old.rating,
          );
        }
        continue;
      }
      entries.add(entry);
    }

    final allowed = <ForeignBackupEntry>[];
    for (final entry in entries) {
      if (gate.blockReason == null) {
        allowed.add(entry);
      } else {
        blocked++;
      }
    }

    return ForeignBackupPreview(
      entries: List.unmodifiable(allowed),
      totalSeen: rawList.length,
      duplicates: duplicates,
      invalid: invalid,
      unsupportedCatalog: unsupported,
      blockedByGate: blocked,
    );
  }

  /// Terapkan [preview] ke [sink].
  ///
  /// [confirmedFingerprint] wajib sama persis dengan sidik jari
  /// pratinjau yang ditampilkan ke pengguna. Gate diperiksa ulang
  /// di sini: identitas belum termuat atau incognito menolak
  /// seluruh penerapan sebelum menulis.
  Future<ForeignImportReport> apply(
    ForeignBackupPreview preview, {
    required String confirmedFingerprint,
    required CatalogGateContext gate,
    required ForeignImportSink sink,
  }) async {
    if (confirmedFingerprint != preview.fingerprint) {
      return const ForeignImportReport(
        added: 0,
        alreadyPresent: 0,
        refusedByGate: 0,
        rejected: true,
        rejectionReason:
            'Pratinjau berubah sejak ditampilkan; tampilkan ulang '
            'sebelum menerapkan.',
      );
    }
    if (!gate.identityLoaded || gate.isIncognito) {
      return const ForeignImportReport(
        added: 0,
        alreadyPresent: 0,
        refusedByGate: 0,
        rejected: true,
        rejectionReason: 'Gate profil tertutup; impor tidak diterapkan.',
      );
    }

    var added = 0;
    var alreadyPresent = 0;
    var refused = 0;
    for (final entry in preview.entries) {
      // Gate sudah terbukti terbuka di atas; status dewasa entri
      // tidak menolak apa pun (gate umur dicabut siklus94).
      if (gate.blockReason != null) {
        refused++;
        continue;
      }
      final wasAdded = await sink.add(entry);
      if (wasAdded) {
        added++;
      } else {
        alreadyPresent++;
      }
    }
    return ForeignImportReport(
      added: added,
      alreadyPresent: alreadyPresent,
      refusedByGate: refused,
      rejected: false,
    );
  }

  List<Object?> _extractList(Object? decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map) {
      for (final key in _listKeys) {
        final value = decoded[key];
        if (value is List) return value;
      }
    }
    throw const FormatException(
      'Format backup tidak dikenal: tidak ada daftar entri.',
    );
  }

  String? _cleanTitle(Object? raw) {
    if (raw is! String) return null;
    // Buang karakter kontrol; judul adalah teks tampilan, bukan
    // markup atau perintah.
    final cleaned = raw
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty || cleaned.length > maxTitleLength) return null;
    return cleaned;
  }

  static int _adultStrictness(CatalogAdultStatus s) => switch (s) {
    CatalogAdultStatus.safe => 0,
    CatalogAdultStatus.unknown => 1,
    CatalogAdultStatus.adult => 2,
  };

  int? _cleanYear(Object? raw) {
    // Terima 2020, "2020", dan tanggal ISO "2020-01-31".
    final year = raw is int
        ? raw
        : raw is String &&
              RegExp(r'^\d{4}(-\d{2}-\d{2})?$').hasMatch(raw.trim())
        ? int.tryParse(raw.trim().substring(0, 4))
        : null;
    if (year == null || year < 1900 || year > 2100) return null;
    return year;
  }

  CatalogMediaType _cleanMediaType(Object? raw) {
    if (raw is! String) return CatalogMediaType.unknown;
    return switch (raw.trim().toLowerCase()) {
      'movie' || 'film' => CatalogMediaType.movie,
      'tv' || 'series' || 'show' => CatalogMediaType.series,
      'anime' => CatalogMediaType.anime,
      'manga' || 'novel' || 'light_novel' => CatalogMediaType.manga,
      _ => CatalogMediaType.unknown,
    };
  }

  CatalogAdultStatus _cleanAdultStatus(Map<String, Object?> map) {
    final adult = map['adult'] ?? map['isAdult'] ?? map['nsfw'];
    if (adult == true) return CatalogAdultStatus.adult;
    if (adult == false) return CatalogAdultStatus.safe;
    final rating = map['ageRating'] ?? map['contentRating'];
    if (rating is String) {
      final r = rating.trim().toUpperCase();
      if (r == 'R18' || r == '18+' || r == 'ADULT' || r == 'NC-17') {
        return CatalogAdultStatus.adult;
      }
      if (r == 'G' || r == 'PG' || r == 'EVERYONE' || r == 'ALL') {
        return CatalogAdultStatus.safe;
      }
    }
    // Tidak ada bukti aman = tidak diketahui (metadata saja,
    // tidak memblokir impor).
    return CatalogAdultStatus.unknown;
  }

  ForeignEntryStatus? _cleanStatus(Object? raw) {
    if (raw is! String) return null;
    return switch (raw.trim().toLowerCase().replaceAll('-', '_')) {
      'watching' || 'reading' || 'current' => ForeignEntryStatus.watching,
      'completed' || 'finished' || 'watched' => ForeignEntryStatus.completed,
      'planned' ||
      'plan_to_watch' ||
      'plan_to_read' ||
      'wishlist' => ForeignEntryStatus.planned,
      'paused' || 'on_hold' || 'hold' => ForeignEntryStatus.paused,
      'dropped' || 'abandoned' => ForeignEntryStatus.dropped,
      _ => null,
    };
  }

  int? _cleanProgress(Object? raw) {
    final value = raw is int
        ? raw
        : raw is String
        ? int.tryParse(raw.trim())
        : null;
    if (value == null || value < 0 || value > 100000) return null;
    return value;
  }

  double? _cleanRating(Object? raw) {
    final value = raw is num
        ? raw.toDouble()
        : raw is String
        ? double.tryParse(raw.trim())
        : null;
    if (value == null || !value.isFinite || value < 0) return null;
    if (value <= 10) return value;
    // Skala 0–100 dari aplikasi lain dinormalisasi ke 0–10.
    if (value <= 100) return value / 10;
    return null;
  }
}
