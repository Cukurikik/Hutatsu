import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/local_library/local_book_validator.dart';

/// Builder ZIP minimal untuk fixture: stored/deflate, flag/mode bisa
/// dipatch untuk kasus jahat (enkripsi, symlink) yang encoder biasa
/// tidak mau buat.
class _Entry {
  _Entry(
    this.name,
    this.data, {
    this.deflate = false,
    this.flags = 0,
    this.unixMode = 0x81a4, // reguler 0644
    this.declaredUncompressed,
    this.crcOverride,
  });

  final String name;
  final List<int> data;
  final bool deflate;
  final int flags;
  final int unixMode;
  final int versionMadeBy = (3 << 8) | 20;

  /// Bohongi ukuran tak-terkompresi di header (uji cap metadata).
  final int? declaredUncompressed;
  final int? crcOverride;
}

int _crc32(List<int> data) {
  var crc = 0xffffffff;
  for (final byte in data) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
    }
  }
  return crc ^ 0xffffffff;
}

Uint8List _zip(List<_Entry> entries) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  void u16(BytesBuilder b, int v) =>
      b.add([v & 0xff, (v >> 8) & 0xff]);
  void u32(BytesBuilder b, int v) => b.add([
    v & 0xff,
    (v >> 8) & 0xff,
    (v >> 16) & 0xff,
    (v >> 24) & 0xff,
  ]);

  for (final entry in entries) {
    final nameBytes = utf8.encode(entry.name);
    final stored = entry.deflate
        ? ZLibEncoder(raw: true).convert(entry.data)
        : entry.data;
    final method = entry.deflate ? 8 : 0;
    final crc = entry.crcOverride ?? _crc32(entry.data);
    final uncompressed = entry.declaredUncompressed ?? entry.data.length;
    final localOffset = out.length;
    u32(out, 0x04034b50);
    u16(out, 20);
    u16(out, entry.flags);
    u16(out, method);
    u16(out, 0);
    u16(out, 0x21);
    u32(out, crc);
    u32(out, stored.length);
    u32(out, uncompressed);
    u16(out, nameBytes.length);
    u16(out, 0);
    out.add(nameBytes);
    out.add(stored);

    u32(central, 0x02014b50);
    u16(central, entry.versionMadeBy);
    u16(central, 20);
    u16(central, entry.flags);
    u16(central, method);
    u16(central, 0);
    u16(central, 0x21);
    u32(central, crc);
    u32(central, stored.length);
    u32(central, uncompressed);
    u16(central, nameBytes.length);
    u16(central, 0); // extra
    u16(central, 0); // comment
    u16(central, 0); // disk
    u16(central, 0); // internal attrs
    u32(central, entry.unixMode << 16);
    u32(central, localOffset);
    central.add(nameBytes);
  }
  final cdOffset = out.length;
  final cd = central.takeBytes();
  out.add(cd);
  u32(out, 0x06054b50);
  u16(out, 0);
  u16(out, 0);
  u16(out, entries.length);
  u16(out, entries.length);
  u32(out, cd.length);
  u32(out, cdOffset);
  u16(out, 0);
  return out.takeBytes();
}

Uint8List _validEpub() => _zip([
  _Entry('mimetype', utf8.encode('application/epub+zip')),
  _Entry(
    'META-INF/container.xml',
    utf8.encode('<container/>'),
    deflate: true,
  ),
  _Entry('OEBPS/content.opf', utf8.encode('<package/>'), deflate: true),
  _Entry(
    'OEBPS/ch1.xhtml',
    utf8.encode('<html><body>halo</body></html>'),
    deflate: true,
  ),
]);

Uint8List _validCbz() => _zip([
  _Entry('001.jpg', List.filled(2048, 0x11)),
  _Entry('002.png', List.filled(2048, 0x22)),
  _Entry('ComicInfo.xml', utf8.encode('<ComicInfo/>'), deflate: true),
]);

Uint8List _validPdf() => Uint8List.fromList(
  latin1.encode(
    '%PDF-1.7\n1 0 obj<</Type/Catalog>>endobj\n'
    'trailer<</Root 1 0 R>>\n%%EOF\n',
  ),
);

void main() {
  group('valid', () {
    test('EPUB jujur lolos', () {
      final result = validateLocalBook(_validEpub(), 'buku.epub');
      expect(result.valid, isTrue, reason: '${result.reason}');
      expect(result.kind, LocalBookKind.epub);
      expect(result.entryCount, 4);
    });

    test('CBZ jujur lolos dengan hitungan halaman gambar', () {
      final result = validateLocalBook(_validCbz(), 'komik.cbz');
      expect(result.valid, isTrue, reason: '${result.reason}');
      expect(result.imageEntryCount, 2);
    });

    test('PDF jujur lolos', () {
      final result = validateLocalBook(_validPdf(), 'dokumen.pdf');
      expect(result.valid, isTrue, reason: '${result.reason}');
      expect(result.kind, LocalBookKind.pdf);
    });
  });

  group('zip-bomb dan cap', () {
    test('rasio kompresi bom ditolak', () {
      // 4 MiB nol terkompresi jadi beberapa KiB: rasio >> 100.
      final bomb = _zip([
        _Entry('001.jpg', List.filled(4 * 1024 * 1024, 0), deflate: true),
      ]);
      final result = validateLocalBook(bomb, 'bom.cbz');
      expect(result.valid, isFalse);
      expect(result.reason, LocalBookRejectReason.compressionRatioTooHigh);
    });

    test('terlalu banyak entri ditolak dari EOCD', () {
      final many = _zip([
        for (var i = 0; i < 6; i++) _Entry('p$i.jpg', [1, 2, 3]),
      ]);
      final result = validateLocalBook(
        many,
        'banyak.cbz',
        limits: const LocalBookLimits(maxEntries: 5),
      );
      expect(result.reason, LocalBookRejectReason.tooManyEntries);
    });

    test('total tak-terkompresi melewati cap ditolak', () {
      final big = _zip([
        _Entry('a.jpg', [1], declaredUncompressed: 600),
        _Entry('b.jpg', [1], declaredUncompressed: 600),
      ]);
      final result = validateLocalBook(
        big,
        'besar.cbz',
        limits: const LocalBookLimits(maxTotalUncompressedBytes: 1000),
      );
      expect(
        result.reason,
        LocalBookRejectReason.totalUncompressedTooLarge,
      );
    });

    test('entri tunggal melewati cap ditolak', () {
      final big = _zip([
        _Entry('a.jpg', [1], declaredUncompressed: 2000),
      ]);
      final result = validateLocalBook(
        big,
        'besar.cbz',
        limits: const LocalBookLimits(maxEntryUncompressedBytes: 1000),
      );
      expect(result.reason, LocalBookRejectReason.entryTooLarge);
    });

    test('berkas melewati cap ukuran ditolak sebelum parsing', () {
      final result = validateLocalBook(
        _validCbz(),
        'komik.cbz',
        limits: const LocalBookLimits(maxFileBytes: 16),
      );
      expect(result.reason, LocalBookRejectReason.fileTooLarge);
    });
  });

  group('path dan entri berbahaya', () {
    for (final badName in [
      '../evil.jpg',
      'a/../../evil.jpg',
      '/absolut/evil.jpg',
      r'C:\evil.jpg',
      r'a\evil.jpg',
      './evil.jpg',
      'a//evil.jpg',
    ]) {
      test('traversal "$badName" ditolak', () {
        final zip = _zip([_Entry(badName, [1, 2, 3])]);
        final result = validateLocalBook(zip, 'jahat.cbz');
        expect(result.valid, isFalse);
        expect(result.reason, LocalBookRejectReason.unsafeEntryPath);
      });
    }

    test('symlink unix ditolak', () {
      final zip = _zip([
        _Entry('tautan.jpg', utf8.encode('/etc/passwd'), unixMode: 0xa1ff),
      ]);
      final result = validateLocalBook(zip, 'tautan.cbz');
      expect(result.reason, LocalBookRejectReason.linkOrSpecialEntry);
    });

    test('entri terenkripsi ditolak', () {
      final zip = _zip([_Entry('001.jpg', [1, 2, 3], flags: 0x0001)]);
      final result = validateLocalBook(zip, 'terkunci.cbz');
      expect(result.reason, LocalBookRejectReason.encryptedEntry);
    });

    test('arsip bersarang ditolak', () {
      final zip = _zip([
        _Entry('001.jpg', [1, 2, 3]),
        _Entry('dalam.zip', [0x50, 0x4b, 0x03, 0x04]),
      ]);
      final result = validateLocalBook(zip, 'bersarang.cbz');
      expect(result.reason, LocalBookRejectReason.nestedArchive);
    });

    test('executable di dalam CBZ ditolak', () {
      final zip = _zip([
        _Entry('001.jpg', [1, 2, 3]),
        _Entry('jalan.exe', [0x4d, 0x5a]),
      ]);
      final result = validateLocalBook(zip, 'exe.cbz');
      expect(result.reason, LocalBookRejectReason.executableEntry);
    });

    test('nama entri duplikat ditolak', () {
      final zip = _zip([
        _Entry('001.jpg', [1]),
        _Entry('001.jpg', [2]),
      ]);
      final result = validateLocalBook(zip, 'duplikat.cbz');
      expect(result.reason, LocalBookRejectReason.duplicateEntry);
    });

    test('CBZ tanpa gambar ditolak', () {
      final zip = _zip([_Entry('catatan.txt', utf8.encode('halo'))]);
      final result = validateLocalBook(zip, 'kosong.cbz');
      expect(result.reason, LocalBookRejectReason.missingRequiredEntry);
    });

    test('EPUB tanpa mimetype jujur ditolak', () {
      final zip = _zip([
        _Entry('META-INF/container.xml', utf8.encode('<container/>')),
        _Entry('content.opf', utf8.encode('<package/>')),
      ]);
      final result = validateLocalBook(zip, 'palsu.epub');
      expect(result.reason, LocalBookRejectReason.missingRequiredEntry);
    });
  });

  group('ketidakjujuran jenis', () {
    test('ZIP diganti nama .pdf ditolak', () {
      final result = validateLocalBook(_validCbz(), 'komik.pdf');
      expect(result.reason, LocalBookRejectReason.kindMismatch);
    });

    test('PDF diganti nama .cbz ditolak', () {
      final result = validateLocalBook(_validPdf(), 'dokumen.cbz');
      expect(result.reason, LocalBookRejectReason.kindMismatch);
    });

    test('ekstensi tidak didukung ditolak', () {
      final result = validateLocalBook(_validCbz(), 'komik.rar');
      expect(result.reason, LocalBookRejectReason.unsupportedKind);
    });

    test('PDF tanpa EOF ditolak', () {
      final bytes = Uint8List.fromList(
        latin1.encode('%PDF-1.7\nisi tanpa akhir yang cukup panjang.....'),
      );
      final result = validateLocalBook(bytes, 'rusak.pdf');
      expect(result.reason, LocalBookRejectReason.malformedPdf);
    });

    test('PDF terenkripsi ditolak', () {
      final bytes = Uint8List.fromList(
        latin1.encode(
          '%PDF-1.7\ntrailer<</Root 1 0 R/Encrypt 2 0 R>>\n%%EOF\n',
        ),
      );
      final result = validateLocalBook(bytes, 'terkunci.pdf');
      expect(result.reason, LocalBookRejectReason.encryptedPdf);
    });

    test('header bohong: hasil deflate melebihi deklarasi ditolak', () {
      final zip = _zip([
        _Entry(
          '001.jpg',
          List.filled(100000, 0),
          deflate: true,
          declaredUncompressed: 10,
        ),
      ]);
      final result = validateLocalBook(zip, 'bohong.cbz');
      expect(result.reason, LocalBookRejectReason.malformedArchive);
    });

    test('CRC tidak cocok ditolak', () {
      final zip = _zip([
        _Entry('001.jpg', [1, 2, 3], crcOverride: 0xdeadbeef),
      ]);
      final result = validateLocalBook(zip, 'rusak.cbz');
      expect(result.reason, LocalBookRejectReason.malformedArchive);
    });

    test('stored dengan ukuran bohong ditolak', () {
      final zip = _zip([
        _Entry('001.jpg', [1, 2, 3], declaredUncompressed: 999),
      ]);
      final result = validateLocalBook(zip, 'bohong.cbz');
      expect(result.reason, LocalBookRejectReason.malformedArchive);
    });

    test('arsip terpotong ditolak', () {
      final full = _validCbz();
      final truncated = Uint8List.sublistView(full, 0, full.length - 30);
      final result = validateLocalBook(truncated, 'terpotong.cbz');
      expect(result.valid, isFalse);
    });
  });
}
