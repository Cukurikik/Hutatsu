/// Tool pipeline penerbit katalog komunitas Hutatsu.
///
/// Menghasilkan keenam file endpoint
/// `ext-index/community/<slug>.json` + manifest hash
/// dari input pipeline, deterministik, nol jaringan,
/// tanpa deploy. Unggah ke origin publik adalah langkah
/// pipeline terpisah di luar tool ini.
///
/// Pemakaian:
///   dart run tool/community_catalog_publish.dart \
///     --input pipeline.json --out build/ext-index
///   dart run tool/community_catalog_publish.dart \
///     --generated-at 2026-12-19T03:00:00Z \
///     --out build/ext-index
///   dart run tool/community_catalog_publish.dart \
///     --input pipeline.json --dry-run
///   dart run tool/community_catalog_publish.dart \
///     --verify build/ext-index
///
/// - `--input`: JSON pipeline {schemaVersion:1,
///   generatedAt, catalogs:{ekosistem:[entri]}}.
///   Ekosistem tak disebut = entries kosong jujur.
/// - `--generated-at`: bootstrap kosong jujur keenam
///   katalog tanpa file input. generatedAt selalu
///   eksplisit; tool tidak pernah membaca jam untuk
///   isi katalog.
/// - `--dry-run`: validasi + cetak manifest hash,
///   nol file ditulis.
/// - `--verify DIR`: periksa keenam file + manifest
///   hash di DIR (dir berisi ext-index/community/…)
///   terhadap kontrak dan hash-nya.
/// - Tanpa `--dry-run`, penulisan atomik per file
///   (tulis temp di direktori tujuan lalu rename),
///   manifest hash ditulis terakhir supaya terbit yang
///   terputus terdeteksi verify, bukan seolah utuh.
///   Target symlink ditolak, tidak diikuti.
///
/// Pipeline wajib memasok generatedAt segar: pembaca
/// aplikasi menolak katalog basi >30 hari atau masa
/// depan >24 jam secara jujur, dan tool sengaja tidak
/// memeriksa jam supaya dry-run reproduksibel.
///
/// Kode keluar: 0 sah, 1 validasi/IO gagal, 2 pemakaian
/// salah. Keluaran hanya path/hash/hitungan; isi entri
/// dan nilai kredensial tidak pernah dicetak.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:hutatsu/core/hutatsu_plugin/community/hutatsu_plugin_community_catalog_publish.dart';
import 'package:hutatsu/core/hutatsu_plugin/community/hutatsu_plugin_community_hub_seam.dart';

const String _usage =
    'Pemakaian: community_catalog_publish '
    '(--input <file> | --generated-at <ISO>) '
    '(--out <dir> | --dry-run) | --verify <dir>';

Future<void> main(List<String> args) async {
  exitCode = await run(args);
}

Future<int> run(List<String> args) async {
  String? inputPath;
  String? generatedAt;
  String? outDir;
  String? verifyDir;
  var dryRun = false;
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    String? next() => i + 1 < args.length ? args[++i] : null;
    switch (arg) {
      case '--input':
        inputPath = next();
        if (inputPath == null) return _usageError();
      case '--generated-at':
        generatedAt = next();
        if (generatedAt == null) return _usageError();
      case '--out':
        outDir = next();
        if (outDir == null) return _usageError();
      case '--verify':
        verifyDir = next();
        if (verifyDir == null) return _usageError();
      case '--dry-run':
        dryRun = true;
      default:
        return _usageError();
    }
  }
  try {
    if (verifyDir != null) {
      if (inputPath != null ||
          generatedAt != null ||
          outDir != null ||
          dryRun) {
        return _usageError();
      }
      return await _verify(verifyDir);
    }
    if ((inputPath == null) == (generatedAt == null)) {
      return _usageError();
    }
    if (!dryRun && outDir == null) return _usageError();
    if (dryRun && outDir != null) return _usageError();
    final result = inputPath != null
        ? hutatsuCommunityCatalogPublishFromJson(
            await _readInput(inputPath),
          )
        : hutatsuCommunityCatalogPublishEmpty(generatedAt!);
    if (dryRun) {
      stdout.writeln(
        'dry-run sah: generatedAt=${result.generatedAt} '
        'entri=${result.totalEntries} nol file ditulis',
      );
      stdout.write(utf8.decode(result.manifestBytes));
      return 0;
    }
    await _writeAtomically(outDir!, result);
    for (final file in result.files) {
      stdout.writeln(
        '${file.path} sha256=${file.sha256Hex} '
        'bytes=${file.bytes.length} '
        'entries=${file.entryCount}',
      );
    }
    stdout.writeln(
      '$hutatsuCommunityCatalogPublishManifestPath '
      'sha256=${result.manifestSha256Hex} '
      'bytes=${result.manifestBytes.length}',
    );
    return 0;
  } on HutatsuCommunityCatalogPublishException catch (e) {
    stderr.writeln('ditolak: ${e.message}');
    return 1;
  } on FileSystemException catch (e) {
    stderr.writeln('IO gagal: ${e.message}');
    return 1;
  }
}

int _usageError() {
  stderr.writeln(_usage);
  return 2;
}

Future<String> _readInput(String path) async {
  final file = File(path);
  final length = await file.length();
  if (length >
      hutatsuCommunityCatalogPublishMaxInputBytes) {
    throw const HutatsuCommunityCatalogPublishException(
      'Input pipeline melebihi cap byte.',
    );
  }
  return file.readAsString();
}

/// Tulis keenam katalog lalu manifest hash, atomik per
/// file: byte masuk file temp di direktori tujuan yang
/// sama (rename se-filesystem), di-flush, lalu rename
/// menimpa target. Target symlink ditolak supaya
/// pipeline tidak menulis menembus tautan.
Future<void> _writeAtomically(
  String outDir,
  HutatsuCommunityCatalogPublishResult result,
) async {
  final writes = <(String, List<int>)>[
    for (final file in result.files) (file.path, file.bytes),
    (
      hutatsuCommunityCatalogPublishManifestPath,
      result.manifestBytes,
    ),
  ];
  for (final (relative, bytes) in writes) {
    final target = File('$outDir/$relative');
    // Komponen direktori di bawah outDir yang sudah ada
    // tidak boleh symlink: menulis tidak menembus tautan.
    var component = outDir;
    for (final part in relative.split('/')) {
      component = '$component/$part';
      if (await FileSystemEntity.isLink(component)) {
        throw HutatsuCommunityCatalogPublishException(
          'Target $relative melewati symlink; ditolak.',
        );
      }
    }
    await target.parent.create(recursive: true);
    final temp = File(
      '${target.path}.tmp-$pid-'
      '${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(target.path);
    } catch (_) {
      try {
        await temp.delete();
      } catch (_) {
        // Kegagalan utama yang dilaporkan.
      }
      rethrow;
    }
  }
}

/// Verify direktori hasil terbit: manifest hash wajib
/// persis keenam file, hash/byte/hitungan cocok, dan
/// tiap katalog lolos validator terbit yang sama.
Future<int> _verify(String dir) async {
  final manifestFile = File(
    '$dir/$hutatsuCommunityCatalogPublishManifestPath',
  );
  final rawManifest = await manifestFile.readAsString();
  final Object? decoded;
  try {
    decoded = jsonDecode(rawManifest);
  } on FormatException {
    stderr.writeln('verify gagal: manifest bukan JSON.');
    return 1;
  }
  if (decoded is! Map<String, dynamic> ||
      decoded.length != 3 ||
      decoded['schemaVersion'] !=
          hutatsuCommunityCatalogPublishSchemaVersion ||
      decoded['generatedAt'] is! String ||
      decoded['files'] is! List) {
    stderr.writeln('verify gagal: manifest rusak.');
    return 1;
  }
  final manifestGeneratedAt =
      decoded['generatedAt'] as String;
  final listed = <String, Map<String, dynamic>>{};
  for (final raw in decoded['files'] as List) {
    if (raw is! Map<String, dynamic> ||
        raw.length != 5 ||
        raw['path'] is! String) {
      stderr.writeln('verify gagal: baris manifest rusak.');
      return 1;
    }
    if (listed.containsKey(raw['path'])) {
      stderr.writeln('verify gagal: path manifest duplikat.');
      return 1;
    }
    listed[raw['path'] as String] = raw;
  }
  if (listed.length !=
      HutatsuCommunityEcosystem.values.length) {
    stderr.writeln(
      'verify gagal: manifest wajib tepat enam file.',
    );
    return 1;
  }
  final seenIds = <String>{};
  for (final ecosystem in HutatsuCommunityEcosystem.values) {
    final path = hutatsuCommunityCatalogPublishPath(
      ecosystem,
    );
    final row = listed[path];
    if (row == null || row['ecosystem'] != ecosystem.name) {
      stderr.writeln('verify gagal: $path tidak terdaftar.');
      return 1;
    }
    final file = File('$dir/$path');
    if (await FileSystemEntity.isLink(file.path)) {
      stderr.writeln('verify gagal: $path symlink.');
      return 1;
    }
    final bytes = await file.readAsBytes();
    if (bytes.length != row['bytes'] ||
        sha256.convert(bytes).toString() != row['sha256']) {
      stderr.writeln('verify gagal: hash $path tidak cocok.');
      return 1;
    }
    final rawCatalog = utf8.decode(bytes);
    final count = hutatsuCommunityCatalogValidatePublished(
      rawCatalog,
      ecosystem: ecosystem,
    );
    final catalog =
        jsonDecode(rawCatalog) as Map<String, dynamic>;
    if (catalog['generatedAt'] != manifestGeneratedAt) {
      stderr.writeln(
        'verify gagal: generatedAt $path tidak sama '
        'dengan manifest.',
      );
      return 1;
    }
    for (final rawEntry in catalog['entries'] as List) {
      final id =
          ((rawEntry as Map)['manifest'] as Map)['id']
              as String;
      if (!seenIds.add(id)) {
        stderr.writeln(
          'verify gagal: id duplikat lintas ekosistem.',
        );
        return 1;
      }
    }
    if (count != row['entries']) {
      stderr.writeln(
        'verify gagal: hitungan $path tidak cocok.',
      );
      return 1;
    }
    stdout.writeln('$path sah entries=$count');
  }
  stdout.writeln('verify sah: keenam katalog utuh');
  return 0;
}
