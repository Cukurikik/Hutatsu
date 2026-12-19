import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/local_library/local_book_validator.dart';
import 'package:hutatsu/core/local_library/local_library_store.dart';

/// ZIP stored-only minimal untuk fixture store.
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

Uint8List _storedZip(Map<String, List<int>> entries) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  void u16(BytesBuilder b, int v) => b.add([v & 0xff, (v >> 8) & 0xff]);
  void u32(BytesBuilder b, int v) => b.add([
    v & 0xff,
    (v >> 8) & 0xff,
    (v >> 16) & 0xff,
    (v >> 24) & 0xff,
  ]);
  entries.forEach((name, data) {
    final nameBytes = utf8.encode(name);
    final localOffset = out.length;
    u32(out, 0x04034b50);
    u16(out, 20);
    u16(out, 0);
    u16(out, 0);
    u16(out, 0);
    u16(out, 0x21);
    u32(out, _crc32(data));
    u32(out, data.length);
    u32(out, data.length);
    u16(out, nameBytes.length);
    u16(out, 0);
    out.add(nameBytes);
    out.add(data);
    u32(central, 0x02014b50);
    u16(central, (3 << 8) | 20);
    u16(central, 20);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0x21);
    u32(central, _crc32(data));
    u32(central, data.length);
    u32(central, data.length);
    u16(central, nameBytes.length);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u32(central, 0x81a4 << 16);
    u32(central, localOffset);
    central.add(nameBytes);
  });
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

Uint8List _cbzBytes() => _storedZip({
  '001.jpg': List.filled(512, 0x11),
  '002.jpg': List.filled(512, 0x22),
});

const _gate = LocalLibraryGate(
  identityLoaded: true,
  ownerKey: 'akun-a',
  profileId: 'default',
  isKidsProfile: false,
  incognito: false,
);

void main() {
  late Directory root;
  late Directory inbox;
  late LocalLibraryStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('local_library_root');
    inbox = await Directory.systemTemp.createTemp('local_library_inbox');
    store = LocalLibraryStore(rootResolver: () async => root);
  });

  tearDown(() async {
    await root.delete(recursive: true);
    await inbox.delete(recursive: true);
  });

  Future<File> writeSource(String name, List<int> bytes) async {
    final file = File('${inbox.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<List<FileSystemEntity>> allStored() async {
    if (!await root.exists()) return const [];
    return root.list(recursive: true).toList();
  }

  test('impor CBZ valid persist + terdaftar di indeks profil', () async {
    final source = await writeSource('Komik Saya.cbz', _cbzBytes());
    final result = await store.importFile(source.path, _gate);
    expect(result.ok, isTrue, reason: '${result.reason}');
    expect(result.entry!.kind, LocalBookKind.cbz);
    expect(result.entry!.imageEntryCount, 2);
    expect(result.entry!.displayName, 'Komik Saya.cbz');

    final listed = await store.listBooks(_gate);
    expect(listed, hasLength(1));
    expect(listed.single.id, result.entry!.id);
    final storedPath = await store.storedPathFor(listed.single, _gate);
    expect(storedPath, isNotNull);
    expect(await File(storedPath!).readAsBytes(), _cbzBytes());
  });

  test('impor ulang isi sama dedupe tanpa salinan kedua', () async {
    final a = await writeSource('satu.cbz', _cbzBytes());
    final b = await writeSource('dua.cbz', _cbzBytes());
    final first = await store.importFile(a.path, _gate);
    final second = await store.importFile(b.path, _gate);
    expect(first.ok, isTrue);
    expect(second.ok, isTrue);
    expect(second.alreadyPresent, isTrue);
    expect(second.entry!.id, first.entry!.id);
    expect(await store.listBooks(_gate), hasLength(1));
    final books = (await allStored())
        .whereType<File>()
        .where((f) => f.path.endsWith('.cbz'));
    expect(books, hasLength(1));
  });

  test('berkas jahat ditolak tanpa sisa parsial apa pun', () async {
    final evil = _storedZip({'../evil.jpg': [1, 2, 3]});
    final source = await writeSource('jahat.cbz', evil);
    final result = await store.importFile(source.path, _gate);
    expect(result.ok, isFalse);
    expect(result.reason, LocalBookRejectReason.unsafeEntryPath);
    expect(await allStored(), isEmpty);
    expect(await store.listBooks(_gate), isEmpty);
  });

  test('gate Anak tertutup: impor ditolak, tidak persist', () async {
    final source = await writeSource('komik.cbz', _cbzBytes());
    const kids = LocalLibraryGate(
      identityLoaded: true,
      ownerKey: 'akun-a',
      profileId: 'anak',
      isKidsProfile: true,
      incognito: false,
    );
    final result = await store.importFile(source.path, kids);
    expect(result.reason, LocalBookRejectReason.gateClosed);
    expect(await allStored(), isEmpty);
    expect(await store.listBooks(kids), isEmpty);
  });

  test('incognito: impor tidak persist', () async {
    final source = await writeSource('komik.cbz', _cbzBytes());
    const incognito = LocalLibraryGate(
      identityLoaded: true,
      ownerKey: 'akun-a',
      profileId: 'default',
      isKidsProfile: false,
      incognito: true,
    );
    final result = await store.importFile(source.path, incognito);
    expect(result.reason, LocalBookRejectReason.gateClosed);
    expect(await allStored(), isEmpty);
  });

  test('gate default fail-closed', () async {
    final source = await writeSource('komik.cbz', _cbzBytes());
    final result = await store.importFile(
      source.path,
      const LocalLibraryGate(),
    );
    expect(result.reason, LocalBookRejectReason.gateClosed);
    expect(await allStored(), isEmpty);
  });

  test('isolasi profil: akun lain tidak melihat perpustakaan ini',
      () async {
    final source = await writeSource('komik.cbz', _cbzBytes());
    await store.importFile(source.path, _gate);
    const otherAccount = LocalLibraryGate(
      identityLoaded: true,
      ownerKey: 'akun-b',
      profileId: 'default',
      isKidsProfile: false,
      incognito: false,
    );
    const otherProfile = LocalLibraryGate(
      identityLoaded: true,
      ownerKey: 'akun-a',
      profileId: 'profil-2',
      isKidsProfile: false,
      incognito: false,
    );
    expect(await store.listBooks(otherAccount), isEmpty);
    expect(await store.listBooks(otherProfile), isEmpty);
    expect(await store.listBooks(_gate), hasLength(1));
  });

  test('gate menutup sebelum commit membuang impor tanpa sisa', () async {
    final source = await writeSource('komik.cbz', _cbzBytes());
    final result = await store.importFile(
      source.path,
      _gate,
      gateStillOpen: () => false,
    );
    expect(result.reason, LocalBookRejectReason.gateClosed);
    final files = (await allStored()).whereType<File>();
    expect(files, isEmpty);
    expect(await store.listBooks(_gate), isEmpty);
  });

  test('hapus buku membersihkan berkas + indeks', () async {
    final source = await writeSource('komik.cbz', _cbzBytes());
    final imported = await store.importFile(source.path, _gate);
    expect(imported.ok, isTrue);
    expect(await store.removeBook(imported.entry!.id, _gate), isTrue);
    expect(await store.listBooks(_gate), isEmpty);
    final books = (await allStored())
        .whereType<File>()
        .where((f) => f.path.endsWith('.cbz'));
    expect(books, isEmpty);
  });

  test('indeks rusak fail-closed: impor ditolak, indeks tidak ditimpa',
      () async {
    final source = await writeSource('komik.cbz', _cbzBytes());
    await store.importFile(source.path, _gate);
    final indexFile = (await allStored())
        .whereType<File>()
        .firstWhere((f) => f.path.endsWith('index.json'));
    await indexFile.writeAsString('{"version":1,"books":[{"id":"../x"}]}');
    final other = await writeSource(
      'lain.cbz',
      _storedZip({'001.jpg': List.filled(64, 0x33)}),
    );
    final result = await store.importFile(other.path, _gate);
    expect(result.reason, LocalBookRejectReason.corruptLibraryIndex);
    expect(
      await indexFile.readAsString(),
      '{"version":1,"books":[{"id":"../x"}]}',
    );
    expect(await store.listBooks(_gate), isEmpty);
  });

  test('forgetProfile menghapus perpustakaan profil itu saja', () async {
    final source = await writeSource('komik.cbz', _cbzBytes());
    await store.importFile(source.path, _gate);
    await store.forgetProfile('akun-a', 'default');
    expect(await store.listBooks(_gate), isEmpty);
    final files = (await allStored()).whereType<File>();
    expect(files, isEmpty);
  });

  test('sumber tidak ada ditolak jujur', () async {
    final result = await store.importFile('${inbox.path}/tidak-ada.cbz', _gate);
    expect(result.reason, LocalBookRejectReason.unreadableSource);
  });
}
