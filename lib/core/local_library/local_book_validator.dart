/// Validator perpustakaan lokal EPUB/CBZ/PDF — anti zip-bomb, fail-closed.
///
/// Berkas lokal adalah input tidak tepercaya: user bisa saja mengimpor
/// berkas yang dibuat pihak lain. Karena itu validator ini TIDAK pernah
/// mendekompresi isi arsip. Untuk EPUB/CBZ ia hanya membaca End Of
/// Central Directory + central directory ZIP (metadata: nama, flag,
/// metode, ukuran terkompresi/tak-terkompresi, atribut eksternal) lalu
/// mencocokkannya dengan local header tiap entri. Semua cap dicek dari
/// metadata itu sebelum satu byte pun diekstrak oleh pembaca mana pun:
///
/// - cap ukuran berkas, jumlah entri, total tak-terkompresi, per entri;
/// - rasio kompresi per entri + total (zip-bomb klasik);
/// - path traversal (`..`, absolut, drive `C:`, backslash, NUL/kontrol);
/// - symlink/entri khusus (mode unix di atribut eksternal), entri
///   terenkripsi, arsip bersarang, executable/native, nama duplikat;
/// - metode kompresi selain stored/deflate, multi-disk, ZIP64 EOCD
///   (tidak perlu di bawah cap ukuran berkas), local header yang tidak
///   cocok dengan central directory, rentang data yang tumpang tindih.
///
/// PDF dicek magic `%PDF-x.y` di offset 0, `%%EOF` di ekor, cap ukuran,
/// dan ditolak bila terenkripsi (`/Encrypt` di trailer).
///
/// Metadata saja bisa berbohong: sesudah semua cap metadata lolos,
/// tiap stream deflate diverifikasi dengan dekompresi terbounded
/// (berhenti begitu hasil melewati ukuran yang dinyatakan) dan CRC32
/// dicocokkan, jadi ukuran hasil ekstraksi nanti tidak bisa melebihi
/// yang sudah dicap di sini. Hasil dekompresi tidak disimpan.
///
/// Hasil penolakan hanya membawa kode alasan stabil — tidak pernah nama
/// berkas, judul, atau path, supaya aman ditampilkan/di-log pemanggil.
/// Modul ini murni: tanpa IO, tanpa jaringan, tanpa log.
library;

import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:typed_data';

/// Jenis berkas perpustakaan lokal yang diterima.
enum LocalBookKind { epub, cbz, pdf }

extension LocalBookKindExt on LocalBookKind {
  String get extension => switch (this) {
    LocalBookKind.epub => 'epub',
    LocalBookKind.cbz => 'cbz',
    LocalBookKind.pdf => 'pdf',
  };

  bool get isArchive => this != LocalBookKind.pdf;
}

/// Kode alasan penolakan yang stabil (aman untuk UI/log, tanpa path).
enum LocalBookRejectReason {
  unsupportedKind,
  kindMismatch,
  fileTooLarge,
  fileTooSmall,
  malformedArchive,
  tooManyEntries,
  totalUncompressedTooLarge,
  entryTooLarge,
  compressionRatioTooHigh,
  unsafeEntryPath,
  duplicateEntry,
  linkOrSpecialEntry,
  encryptedEntry,
  nestedArchive,
  executableEntry,
  unsupportedCompression,
  missingRequiredEntry,
  unexpectedEntryType,
  encryptedPdf,
  malformedPdf,
  gateClosed,
  unreadableSource,
  corruptLibraryIndex,
  storageFailure,
}

/// Cap validator. Nilai produksi konservatif untuk ponsel; test boleh
/// mengecilkan lewat konstruktor supaya fixture tetap kecil.
class LocalBookLimits {
  const LocalBookLimits({
    this.maxFileBytes = 256 * 1024 * 1024,
    this.maxEntries = 10000,
    this.maxTotalUncompressedBytes = 1024 * 1024 * 1024,
    this.maxEntryUncompressedBytes = 256 * 1024 * 1024,
    this.maxCompressionRatio = 100,
    this.ratioFloorBytes = 1024 * 1024,
    this.maxEntryNameBytes = 512,
    this.maxEntryDepth = 32,
  });

  final int maxFileBytes;
  final int maxEntries;
  final int maxTotalUncompressedBytes;
  final int maxEntryUncompressedBytes;

  /// Rasio tak-terkompresi:terkompresi maksimum. Teks EPUB jujur
  /// ~3–5x, gambar CBZ ~1x; zip-bomb klasik ratusan–ribuan x.
  final int maxCompressionRatio;

  /// Rasio hanya ditegakkan di atas ukuran ini supaya entri kecil yang
  /// memang sangat kompresibel (mis. XML berulang) tidak ditolak palsu;
  /// cap total tetap mengikat bom dari banyak entri kecil.
  final int ratioFloorBytes;
  final int maxEntryNameBytes;
  final int maxEntryDepth;
}

/// Hasil validasi: [valid] true berarti berkas boleh disimpan/dibaca.
class LocalBookValidation {
  const LocalBookValidation.valid({
    required this.kind,
    required this.fileBytes,
    this.entryCount = 0,
    this.totalUncompressedBytes = 0,
    this.imageEntryCount = 0,
  }) : valid = true,
       reason = null;

  const LocalBookValidation.rejected(this.reason)
    : valid = false,
      kind = null,
      fileBytes = 0,
      entryCount = 0,
      totalUncompressedBytes = 0,
      imageEntryCount = 0;

  final bool valid;
  final LocalBookKind? kind;
  final LocalBookRejectReason? reason;
  final int fileBytes;
  final int entryCount;
  final int totalUncompressedBytes;

  /// Jumlah entri gambar (CBZ) — perkiraan jumlah halaman.
  final int imageEntryCount;
}

const Set<String> _nestedArchiveExtensions = {
  'zip', 'cbz', 'epub', 'rar', '7z', 'tar', 'gz', 'tgz', 'bz2', 'xz',
  'zst', 'jar', 'war', 'ear', 'cab', 'iso', 'dmg', 'img',
};

const Set<String> _executableExtensions = {
  'exe', 'dll', 'so', 'dylib', 'dex', 'apk', 'aab', 'com', 'bat', 'cmd',
  'sh', 'ps1', 'msi', 'elf', 'bin', 'run', 'appimage',
};

const Set<String> _imageExtensions = {
  'jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'avif', 'jxl', 'tif',
  'tiff',
};

/// Entri non-gambar yang masih wajar di dalam CBZ jujur.
bool _cbzMetadataAllowed(String lowerName) {
  final base = lowerName.split('/').last;
  if (base == '.ds_store' ||
      base == 'thumbs.db' ||
      base == 'desktop.ini' ||
      base == 'comicinfo.xml') {
    return true;
  }
  final ext = _extensionOf(base);
  return ext == 'xml' || ext == 'txt' || ext == 'json' || ext == 'nfo';
}

String _extensionOf(String name) {
  final dot = name.lastIndexOf('.');
  if (dot <= 0 || dot == name.length - 1) return '';
  return name.substring(dot + 1).toLowerCase();
}

/// Jenis dari nama berkas pilihan user, atau null bila ekstensi tidak
/// didukung. Ekstensi saja tidak dipercaya — magic bytes tetap dicek.
LocalBookKind? localBookKindForName(String fileName) {
  switch (_extensionOf(fileName.split('/').last.split(r'\').last)) {
    case 'epub':
      return LocalBookKind.epub;
    case 'cbz':
      return LocalBookKind.cbz;
    case 'pdf':
      return LocalBookKind.pdf;
    default:
      return null;
  }
}

/// Validasi [bytes] sebagai berkas bernama [fileName]. Tidak
/// mendekompresi apa pun; aman dipanggil atas berkas jahat.
LocalBookValidation validateLocalBook(
  Uint8List bytes,
  String fileName, {
  LocalBookLimits limits = const LocalBookLimits(),
}) {
  final kind = localBookKindForName(fileName);
  if (kind == null) {
    return const LocalBookValidation.rejected(
      LocalBookRejectReason.unsupportedKind,
    );
  }
  if (bytes.length > limits.maxFileBytes) {
    return const LocalBookValidation.rejected(
      LocalBookRejectReason.fileTooLarge,
    );
  }
  if (kind == LocalBookKind.pdf) return _validatePdf(bytes, limits);
  return _validateZipBook(bytes, kind, limits);
}

LocalBookValidation _validatePdf(Uint8List bytes, LocalBookLimits limits) {
  // Header jujur di offset 0: "%PDF-" + digit '.' digit. PDF dengan
  // sampah di depan header ditolak — pembaca lain mungkin toleran,
  // impor lokal fail-closed.
  if (bytes.length < 32) {
    return const LocalBookValidation.rejected(
      LocalBookRejectReason.fileTooSmall,
    );
  }
  const magic = [0x25, 0x50, 0x44, 0x46, 0x2d]; // %PDF-
  for (var i = 0; i < magic.length; i++) {
    if (bytes[i] != magic[i]) {
      return const LocalBookValidation.rejected(
        LocalBookRejectReason.kindMismatch,
      );
    }
  }
  bool isDigit(int b) => b >= 0x30 && b <= 0x39;
  if (!isDigit(bytes[5]) || bytes[6] != 0x2e || !isDigit(bytes[7])) {
    return const LocalBookValidation.rejected(
      LocalBookRejectReason.malformedPdf,
    );
  }
  // %%EOF harus ada di 1024 byte terakhir dan hanya diikuti whitespace.
  final tailStart = bytes.length > 1024 ? bytes.length - 1024 : 0;
  final tail = latin1.decode(bytes.sublist(tailStart));
  final eofAt = tail.lastIndexOf('%%EOF');
  if (eofAt < 0 || tail.substring(eofAt + 5).trim().isNotEmpty) {
    return const LocalBookValidation.rejected(
      LocalBookRejectReason.malformedPdf,
    );
  }
  // Trailer terenkripsi: /Encrypt di 64 KiB terakhir. Isi stream
  // terkompresi praktis tidak memuat literal ini; false positive
  // berarti penolakan jujur, bukan celah.
  final trailerStart = bytes.length > 65536 ? bytes.length - 65536 : 0;
  final trailer = latin1.decode(bytes.sublist(trailerStart));
  if (trailer.contains('/Encrypt')) {
    return const LocalBookValidation.rejected(
      LocalBookRejectReason.encryptedPdf,
    );
  }
  return LocalBookValidation.valid(
    kind: LocalBookKind.pdf,
    fileBytes: bytes.length,
  );
}

class _CdEntry {
  _CdEntry({
    required this.name,
    required this.nameBytes,
    required this.flags,
    required this.method,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.externalAttrs,
    required this.versionMadeBy,
    required this.localOffset,
    required this.dataStart,
    required this.crc32,
  });

  final String name;
  final Uint8List nameBytes;
  final int flags;
  final int method;
  final int compressedSize;
  final int uncompressedSize;
  final int externalAttrs;
  final int versionMadeBy;
  final int localOffset;
  final int dataStart;
  final int crc32;

  bool get isDirectory => name.endsWith('/');
  int get dataEnd => dataStart + compressedSize;
}

LocalBookValidation _reject(LocalBookRejectReason reason) =>
    LocalBookValidation.rejected(reason);

LocalBookValidation _validateZipBook(
  Uint8List bytes,
  LocalBookKind kind,
  LocalBookLimits limits,
) {
  const malformed = LocalBookRejectReason.malformedArchive;
  if (bytes.length < 22) {
    return _reject(LocalBookRejectReason.fileTooSmall);
  }
  // Magic lokal pertama harus di offset 0 (tanpa stub self-extracting /
  // sampah awalan): PK\x03\x04.
  if (bytes[0] != 0x50 || bytes[1] != 0x4b || bytes[2] != 0x03 ||
      bytes[3] != 0x04) {
    return _reject(LocalBookRejectReason.kindMismatch);
  }
  final data = ByteData.sublistView(bytes);
  int u16(int at) => data.getUint16(at, Endian.little);
  int u32(int at) => data.getUint32(at, Endian.little);

  // --- End Of Central Directory ---
  final searchStart = bytes.length > 22 + 65535
      ? bytes.length - 22 - 65535
      : 0;
  var eocd = -1;
  for (var i = bytes.length - 22; i >= searchStart; i--) {
    if (u32(i) == 0x06054b50 && i + 22 + u16(i + 20) == bytes.length) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) return _reject(malformed);
  final diskNumber = u16(eocd + 4);
  final cdDisk = u16(eocd + 6);
  final entriesThisDisk = u16(eocd + 8);
  final totalEntries = u16(eocd + 10);
  final cdSize = u32(eocd + 12);
  final cdOffset = u32(eocd + 16);
  if (diskNumber != 0 || cdDisk != 0 || entriesThisDisk != totalEntries) {
    return _reject(malformed); // multi-disk tidak didukung
  }
  // Sentinel ZIP64 di EOCD: di bawah cap ukuran berkas ini tidak
  // pernah perlu; tolak jujur daripada menafsirkan struktur lain.
  if (totalEntries == 0xffff ||
      cdSize == 0xffffffff ||
      cdOffset == 0xffffffff) {
    return _reject(malformed);
  }
  if (totalEntries == 0) return _reject(malformed);
  if (totalEntries > limits.maxEntries) {
    return _reject(LocalBookRejectReason.tooManyEntries);
  }
  if (cdOffset > eocd || cdSize > eocd - cdOffset) return _reject(malformed);
  // Central directory harus tepat sebelum EOCD (tanpa sisipan asing;
  // ZIP64 locator akan muncul di sini dan ikut tertolak).
  if (cdOffset + cdSize != eocd) return _reject(malformed);

  // --- Central directory ---
  final entries = <_CdEntry>[];
  final seenNames = <String>{};
  var totalUncompressed = 0;
  var totalCompressed = 0;
  var imageCount = 0;
  var pos = cdOffset;
  for (var n = 0; n < totalEntries; n++) {
    if (pos + 46 > eocd || u32(pos) != 0x02014b50) return _reject(malformed);
    final versionMadeBy = u16(pos + 4);
    final flags = u16(pos + 8);
    final crc32 = u32(pos + 16);
    final method = u16(pos + 10);
    var compressedSize = u32(pos + 20);
    var uncompressedSize = u32(pos + 24);
    final nameLen = u16(pos + 28);
    final extraLen = u16(pos + 30);
    final commentLen = u16(pos + 32);
    final diskStart = u16(pos + 34);
    final externalAttrs = u32(pos + 38);
    var localOffset = u32(pos + 42);
    final nameStart = pos + 46;
    final extraStart = nameStart + nameLen;
    final entryEnd = extraStart + extraLen + commentLen;
    if (entryEnd > eocd) return _reject(malformed);
    if (diskStart != 0) return _reject(malformed);
    if (nameLen == 0 || nameLen > limits.maxEntryNameBytes) {
      return _reject(LocalBookRejectReason.unsafeEntryPath);
    }
    final nameBytes = Uint8List.sublistView(bytes, nameStart, extraStart);
    // ZIP64 extra (0x0001): ukuran/offset 64-bit hanya untuk field
    // yang sentinel 0xffffffff, berurutan uncompressed, compressed,
    // local offset, disk.
    if (uncompressedSize == 0xffffffff ||
        compressedSize == 0xffffffff ||
        localOffset == 0xffffffff) {
      final zip64 = _zip64Extra(
        bytes,
        extraStart,
        extraLen,
        needUncompressed: uncompressedSize == 0xffffffff,
        needCompressed: compressedSize == 0xffffffff,
        needLocalOffset: localOffset == 0xffffffff,
      );
      if (zip64 == null) return _reject(malformed);
      uncompressedSize = zip64.$1 ?? uncompressedSize;
      compressedSize = zip64.$2 ?? compressedSize;
      localOffset = zip64.$3 ?? localOffset;
    }

    // Nama CP437 lama: latin1 mempertahankan byte ASCII persis,
    // jadi cek traversal di bawah tetap eksak.
    final name = _decodeEntryName(nameBytes);

    // Enkripsi: bit 0 (tradisional) / bit 6 (kuat).
    if (flags & 0x0001 != 0 || flags & 0x0040 != 0) {
      return _reject(LocalBookRejectReason.encryptedEntry);
    }
    if (method != 0 && method != 8) {
      return _reject(LocalBookRejectReason.unsupportedCompression);
    }
    // Symlink / entri khusus unix: tipe file di mode atribut eksternal.
    // ZIP tidak punya hardlink; tipe selain reguler/direktori ditolak.
    if (versionMadeBy >> 8 == 3) {
      final type = (externalAttrs >> 16) & 0xf000;
      if (type != 0 && type != 0x8000 && type != 0x4000) {
        return _reject(LocalBookRejectReason.linkOrSpecialEntry);
      }
    }
    final pathReason = _unsafePathReason(name, limits);
    if (pathReason != null) return _reject(pathReason);
    if (!seenNames.add(name)) {
      return _reject(LocalBookRejectReason.duplicateEntry);
    }

    final isDirectory = name.endsWith('/');
    if (isDirectory && (uncompressedSize != 0 || compressedSize != 0)) {
      return _reject(malformed);
    }
    if (!isDirectory) {
      final ext = _extensionOf(name);
      if (_nestedArchiveExtensions.contains(ext)) {
        return _reject(LocalBookRejectReason.nestedArchive);
      }
      if (_executableExtensions.contains(ext)) {
        return _reject(LocalBookRejectReason.executableEntry);
      }
      if (_imageExtensions.contains(ext)) imageCount++;
    }

    if (uncompressedSize > limits.maxEntryUncompressedBytes) {
      return _reject(LocalBookRejectReason.entryTooLarge);
    }
    if (uncompressedSize > limits.ratioFloorBytes &&
        (compressedSize == 0 ||
            uncompressedSize ~/ compressedSize >
                limits.maxCompressionRatio)) {
      return _reject(LocalBookRejectReason.compressionRatioTooHigh);
    }
    totalUncompressed += uncompressedSize;
    totalCompressed += compressedSize;
    if (totalUncompressed > limits.maxTotalUncompressedBytes) {
      return _reject(LocalBookRejectReason.totalUncompressedTooLarge);
    }

    // --- Local header harus cocok dengan central directory ---
    if (localOffset + 30 > cdOffset || u32(localOffset) != 0x04034b50) {
      return _reject(malformed);
    }
    final localFlags = u16(localOffset + 6);
    final localMethod = u16(localOffset + 8);
    final localNameLen = u16(localOffset + 26);
    final localExtraLen = u16(localOffset + 28);
    final dataStart = localOffset + 30 + localNameLen + localExtraLen;
    if (localFlags != flags || localMethod != method) {
      return _reject(malformed);
    }
    if (localNameLen != nameLen || dataStart > cdOffset) {
      return _reject(malformed);
    }
    for (var i = 0; i < nameLen; i++) {
      if (bytes[localOffset + 30 + i] != nameBytes[i]) {
        return _reject(malformed);
      }
    }
    if (compressedSize > cdOffset - dataStart) return _reject(malformed);

    entries.add(
      _CdEntry(
        name: name,
        nameBytes: nameBytes,
        flags: flags,
        method: method,
        compressedSize: compressedSize,
        uncompressedSize: uncompressedSize,
        externalAttrs: externalAttrs,
        versionMadeBy: versionMadeBy,
        localOffset: localOffset,
        dataStart: dataStart,
        crc32: crc32,
      ),
    );
    pos = entryEnd;
  }
  if (pos != eocd) return _reject(malformed);

  // Rentang local header+data tidak boleh tumpang tindih (entri
  // berbagi data = trik menyembunyikan isi dari cap).
  final ranges = entries
      .map((e) => (e.localOffset, e.dataEnd))
      .toList()
    ..sort((a, b) => a.$1.compareTo(b.$1));
  for (var i = 1; i < ranges.length; i++) {
    if (ranges[i].$1 < ranges[i - 1].$2) return _reject(malformed);
  }
  if (ranges.first.$1 != 0) return _reject(malformed);

  if (totalUncompressed > limits.ratioFloorBytes &&
      (totalCompressed == 0 ||
          totalUncompressed ~/ totalCompressed >
              limits.maxCompressionRatio)) {
    return _reject(LocalBookRejectReason.compressionRatioTooHigh);
  }

  // --- Syarat khusus jenis ---
  if (kind == LocalBookKind.epub) {
    final reason = _epubReason(bytes, entries);
    if (reason != null) return _reject(reason);
  } else {
    if (imageCount == 0) {
      return _reject(LocalBookRejectReason.missingRequiredEntry);
    }
    for (final entry in entries) {
      if (entry.isDirectory) continue;
      final ext = _extensionOf(entry.name);
      if (!_imageExtensions.contains(ext) &&
          !_cbzMetadataAllowed(entry.name.toLowerCase())) {
        return _reject(LocalBookRejectReason.unexpectedEntryType);
      }
    }
  }

  // Metadata bisa berbohong soal hasil dekompresi: verifikasi tiap
  // stream secara terbounded + CRC sebelum dinyatakan valid.
  for (final entry in entries) {
    if (entry.isDirectory) continue;
    if (!_verifyEntryStream(bytes, entry)) return _reject(malformed);
  }

  return LocalBookValidation.valid(
    kind: kind,
    fileBytes: bytes.length,
    entryCount: entries.length,
    totalUncompressedBytes: totalUncompressed,
    imageEntryCount: imageCount,
  );
}

LocalBookRejectReason? _epubReason(Uint8List bytes, List<_CdEntry> entries) {
  // Spesifikasi EPUB: entri pertama `mimetype`, stored, isi persis
  // `application/epub+zip`.
  final first = entries.first;
  if (first.name != 'mimetype' || first.method != 0 ||
      first.localOffset != 0) {
    return LocalBookRejectReason.missingRequiredEntry;
  }
  const expected = 'application/epub+zip';
  if (first.uncompressedSize != expected.length ||
      first.compressedSize != expected.length) {
    return LocalBookRejectReason.missingRequiredEntry;
  }
  final content = latin1.decode(
    bytes.sublist(first.dataStart, first.dataEnd),
  );
  if (content != expected) {
    return LocalBookRejectReason.missingRequiredEntry;
  }
  final names = entries.map((e) => e.name).toSet();
  if (!names.contains('META-INF/container.xml')) {
    return LocalBookRejectReason.missingRequiredEntry;
  }
  if (!entries.any((e) => _extensionOf(e.name) == 'opf')) {
    return LocalBookRejectReason.missingRequiredEntry;
  }
  return null;
}

LocalBookRejectReason? _unsafePathReason(
  String name,
  LocalBookLimits limits,
) {
  const unsafe = LocalBookRejectReason.unsafeEntryPath;
  if (name.isEmpty) return unsafe;
  // Backslash, absolut, drive Windows, NUL/kontrol/bidi.
  if (name.contains(r'\') || name.startsWith('/')) return unsafe;
  if (name.length >= 2 &&
      name.codeUnitAt(1) == 0x3a && // ':'
      _isAsciiLetter(name.codeUnitAt(0))) {
    return unsafe;
  }
  for (final rune in name.runes) {
    if (rune < 0x20 ||
        (rune >= 0x7f && rune <= 0x9f) ||
        rune == 0x061c ||
        rune == 0x200e ||
        rune == 0x200f ||
        (rune >= 0x202a && rune <= 0x202e) ||
        (rune >= 0x2066 && rune <= 0x2069) ||
        rune == 0xfeff) {
      return unsafe;
    }
  }
  final segments = name.split('/');
  if (segments.length > limits.maxEntryDepth) return unsafe;
  for (var i = 0; i < segments.length; i++) {
    final segment = segments[i];
    if (segment == '..' || segment == '.') return unsafe;
    // Segmen kosong hanya boleh sebagai penutup direktori.
    if (segment.isEmpty && i != segments.length - 1) return unsafe;
  }
  return null;
}

bool _isAsciiLetter(int c) =>
    (c >= 0x41 && c <= 0x5a) || (c >= 0x61 && c <= 0x7a);

/// Baca extra field ZIP64 (0x0001) dari rentang extra central
/// directory. Mengembalikan (uncompressed, compressed, localOffset)
/// untuk field yang diminta, atau null bila strukturnya rusak.
(int?, int?, int?)? _zip64Extra(
  Uint8List bytes,
  int extraStart,
  int extraLen, {
  required bool needUncompressed,
  required bool needCompressed,
  required bool needLocalOffset,
}) {
  final data = ByteData.sublistView(bytes);
  var pos = extraStart;
  final end = extraStart + extraLen;
  while (pos + 4 <= end) {
    final id = data.getUint16(pos, Endian.little);
    final size = data.getUint16(pos + 2, Endian.little);
    final body = pos + 4;
    if (body + size > end) return null;
    if (id == 0x0001) {
      var at = body;
      int? read64(bool needed) {
        if (!needed) return null;
        if (at + 8 > body + size) return -1;
        final value = data.getUint64(at, Endian.little);
        at += 8;
        return value;
      }

      final uncompressed = read64(needUncompressed);
      final compressed = read64(needCompressed);
      final localOffset = read64(needLocalOffset);
      if (uncompressed == -1 || compressed == -1 || localOffset == -1) {
        return null;
      }
      // Nilai 64-bit di atas cap berkas tidak masuk akal; biarkan cap
      // ukuran/ratio yang menolaknya dengan alasan yang tepat.
      return (uncompressed, compressed, localOffset);
    }
    pos = body + size;
  }
  return null;
}

String _decodeEntryName(Uint8List nameBytes) {
  try {
    return utf8.decode(nameBytes);
  } on FormatException {
    return latin1.decode(nameBytes);
  }
}

/// Dekompresi terbounded satu entri: hasil tidak disimpan, hanya
/// dihitung + CRC32. Berhenti (false) begitu hasil melewati ukuran
/// yang dinyatakan di central directory, stream rusak, atau CRC
/// tidak cocok. Stored wajib ukuran sama persis.
bool _verifyEntryStream(Uint8List bytes, _CdEntry entry) {
  final data = Uint8List.sublistView(bytes, entry.dataStart, entry.dataEnd);
  var crc = 0xffffffff;
  var produced = 0;
  bool consume(List<int> chunk) {
    produced += chunk.length;
    if (produced > entry.uncompressedSize) return false;
    for (final byte in chunk) {
      crc = _crcTable[(crc ^ byte) & 0xff] ^ (crc >> 8);
    }
    return true;
  }

  if (entry.method == 0) {
    if (entry.compressedSize != entry.uncompressedSize) return false;
    if (!consume(data)) return false;
  } else {
    var overflow = false;
    final sink = _CountingSink((chunk) {
      if (!overflow && !consume(chunk)) overflow = true;
    });
    try {
      final conversion = ZLibDecoder(raw: true).startChunkedConversion(sink);
      conversion.add(data);
      conversion.close();
    } catch (_) {
      return false;
    }
    if (overflow) return false;
  }
  return produced == entry.uncompressedSize &&
      (crc ^ 0xffffffff) == entry.crc32;
}

class _CountingSink implements Sink<List<int>> {
  _CountingSink(this._onChunk);

  final void Function(List<int> chunk) _onChunk;

  @override
  void add(List<int> chunk) => _onChunk(chunk);

  @override
  void close() {}
}

final List<int> _crcTable = () {
  final table = List<int>.filled(256, 0);
  for (var i = 0; i < 256; i++) {
    var c = i;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xedb88320 ^ (c >> 1) : c >> 1;
    }
    table[i] = c;
  }
  return table;
}();
