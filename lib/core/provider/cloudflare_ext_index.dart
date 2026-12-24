/// Katalog paket Hutatsu dari index Cloudflare (R2 + Worker GET-only).
///
/// Index publik `index.json` memuat paket extension/provider yang sudah
/// diunduh+diverifikasi hash-nya di sandbox eksternal. File ini HANYA
/// mengambil, mem-parse fail-closed, mengelompokkan/menyaring katalog,
/// dan memverifikasi SHA-256 byte paket terhadap index.
///
/// KEAMANAN: index ini bertanda tangan Ed25519 dan kunci
/// publiknya di-pin di aplikasi
/// (`cloudflare_ext_index_signature.dart`). Status percaya
/// BUKAN konstanta: ia hasil verifikasi runtime atas byte
/// index persis, dicatat di
/// [CloudflareExtIndex.signatureVerified]. Parse teks saja
/// ([parseCloudflareExtIndex] / [fetchCloudflareExtIndex])
/// selalu menghasilkan `signatureVerified == false`; hanya
/// jalur terverifikasi yang boleh menandainya true. Hasil
/// parse tetap TIDAK PERNAH cukup untuk auto-install/
/// auto-eksekusi paket: jalur pasang tetap jalur terverifikasi
/// existing (gate + pin Ed25519 existing tidak dilonggarkan
/// oleh file ini).
///
/// FAIL-CLOSED: schemaVersion tak dikenal, field tak dikenal/hilang,
/// tipe salah, count/uniqueHashes tak cocok, sha256 bukan hex64 huruf
/// kecil, bytes bukan int positif, url bukan https di host index
/// dengan path persis key, key traversal/duplikat — seluruh index
/// ditolak dengan [CloudflareExtIndexException], bukan dibuang
/// sebagian diam-diam dan bukan crash tak terstruktur.
library;

import 'dart:convert';

import '../hutatsu_ext/hutatsu_ext_artifact.dart';

/// URL index katalog paket Hutatsu di Cloudflare.
final Uri cloudflareExtIndexUrl =
    Uri.parse('https://hutatsu-ext.njirlah.workers.dev/index.json');

/// Host satu-satunya yang boleh melayani index + paket katalog ini.
const String cloudflareExtIndexHost = 'hutatsu-ext.njirlah.workers.dev';

/// Satu-satunya versi skema index Cloudflare yang dipahami parser ini.
const int cloudflareExtIndexSchemaVersion = 1;


/// Label tampil katalog ini.
const String cloudflareExtIndexLabel = 'Hutatsu';

/// Alasan penolakan index, untuk pesan UI/log yang jujur.
enum CloudflareExtIndexReject {
  malformedJson,
  notAnObject,
  unknownField,
  missingField,
  wrongType,
  unsupportedSchemaVersion,
  badGeneratedAt,
  packagesNotAList,
  packageNotAnObject,
  countMismatch,
  uniqueHashesMismatch,
  badKey,
  duplicateKey,
  badUrl,
  badSha256,
  badBytes,
  badSource,
  badOrigin,
  badBatch,
  badExt,
  tooLarge,
}

/// Penolakan index dengan alasan terstruktur.
class CloudflareExtIndexException implements Exception {
  const CloudflareExtIndexException(this.reason, this.detail);

  final CloudflareExtIndexReject reason;
  final String detail;

  @override
  String toString() => 'CloudflareExtIndexException(${reason.name}: $detail)';
}

/// Satu paket di katalog index Cloudflare.
class CloudflareExtPackage {
  const CloudflareExtPackage({
    required this.key,
    required this.url,
    required this.sha256,
    required this.bytes,
    required this.source,
    required this.origin,
    required this.batch,
    required this.ext,
  });

  /// Kunci objek R2, selalu diawali `packages/`.
  final String key;

  /// URL https paket di host index, path persis `/<key>`.
  final Uri url;

  /// SHA-256 paket, 64 hex huruf kecil.
  final String sha256;

  /// Ukuran paket dalam byte, int positif.
  final int bytes;

  /// Sumber katalog asal; null bila index tidak mencatatnya
  /// (mis. seluruh batch5), tidak dikarang.
  final String? source;

  /// URL asal paket sebelum dicerminkan ke R2.
  final Uri origin;

  /// Batch pengambilan, mis. `batch1`.
  final String batch;

  /// Ekstensi file huruf kecil tanpa titik; '' bila tanpa ekstensi.
  final String ext;
}

/// Index Cloudflare yang sudah lolos validasi penuh.
class CloudflareExtIndex {
  const CloudflareExtIndex({
    required this.schemaVersion,
    required this.generatedAt,
    required this.count,
    required this.uniqueHashes,
    required this.packages,
    this.signatureVerified = false,
  });

  final int schemaVersion;
  final DateTime generatedAt;
  final int count;
  final int uniqueHashes;
  final List<CloudflareExtPackage> packages;

  /// True hanya bila byte index persis lolos verifikasi
  /// tanda tangan Ed25519 terhadap pin kunci publik aplikasi
  /// (jalur `fetchVerifiedCloudflareExtCatalog`). Parse teks
  /// saja selalu false.
  final bool signatureVerified;

  /// Salinan bertanda terverifikasi; hanya jalur verifikasi
  /// tanda tangan yang boleh memanggil ini sesudah verdict
  /// sah atas byte index persis.
  CloudflareExtIndex withSignatureVerified() {
    return CloudflareExtIndex(
      schemaVersion: schemaVersion,
      generatedAt: generatedAt,
      count: count,
      uniqueHashes: uniqueHashes,
      packages: packages,
      signatureVerified: true,
    );
  }

  CloudflareExtPackage? packageByKey(String key) {
    for (final pkg in packages) {
      if (pkg.key == key) return pkg;
    }
    return null;
  }

  /// Kelompok per source; source null di kunci kosong `''`.
  Map<String, List<CloudflareExtPackage>> groupBySource() =>
      _groupBy((pkg) => pkg.source ?? '');

  /// Kelompok per ekstensi file; tanpa ekstensi di kunci `''`.
  Map<String, List<CloudflareExtPackage>> groupByExt() =>
      _groupBy((pkg) => pkg.ext);

  Map<String, List<CloudflareExtPackage>> _groupBy(
      String Function(CloudflareExtPackage) keyOf) {
    final groups = <String, List<CloudflareExtPackage>>{};
    for (final pkg in packages) {
      groups.putIfAbsent(keyOf(pkg), () => <CloudflareExtPackage>[]).add(pkg);
    }
    return groups;
  }

  /// Saring paket; kriteria null berarti tidak menyaring sisi
  /// itu. [query] dicocokkan case-insensitive ke key + source;
  /// [sourceMissing] true hanya paket tanpa source tercatat.
  List<CloudflareExtPackage> filter({
    String? source,
    String? ext,
    String? batch,
    String? query,
    bool sourceMissing = false,
  }) {
    final needle = query?.trim().toLowerCase();
    return packages
        .where((pkg) =>
            (source == null || pkg.source == source) &&
            (!sourceMissing || pkg.source == null) &&
            (ext == null || pkg.ext == ext) &&
            (batch == null || pkg.batch == batch) &&
            (needle == null ||
                needle.isEmpty ||
                pkg.key.toLowerCase().contains(needle) ||
                (pkg.source ?? '').toLowerCase().contains(needle)))
        .toList(growable: false);
  }
}

/// Hasil verifikasi byte paket terhadap entri index.
enum CloudflareExtPackageVerdict {
  match,
  hashMismatch,
  sizeMismatch,
  malformedExpected,
}

/// Verifikasi [bytes] paket terhadap ukuran + SHA-256 di [pkg].
/// Paket hanya sah untuk jalur terverifikasi existing bila hasilnya
/// [CloudflareExtPackageVerdict.match]; itu pun bukan izin
/// auto-install dari katalog ini.
CloudflareExtPackageVerdict verifyCloudflareExtPackageBytes(
  CloudflareExtPackage pkg,
  List<int> bytes,
) {
  if (bytes.length != pkg.bytes) {
    return CloudflareExtPackageVerdict.sizeMismatch;
  }
  return switch (verifyHutatsuExtArtifactHash(bytes, pkg.sha256)) {
    HutatsuExtHashVerdict.match => CloudflareExtPackageVerdict.match,
    HutatsuExtHashVerdict.mismatch =>
      CloudflareExtPackageVerdict.hashMismatch,
    HutatsuExtHashVerdict.malformedExpected =>
      CloudflareExtPackageVerdict.malformedExpected,
  };
}

/// Pengambil teks index; pemanggil menyuntik transport existing
/// aplikasi (file ini tidak membuka koneksi sendiri).
typedef CloudflareExtIndexFetcher = Future<String> Function(Uri url);

/// Ambil + parse index Cloudflare TANPA verifikasi tanda
/// tangan (hasil selalu `signatureVerified == false`). UI
/// katalog wajib memakai jalur terverifikasi
/// `fetchVerifiedCloudflareExtCatalog`. URL di luar https
/// host index ditolak SEBELUM fetch; isi yang rusak ditolak
/// parser fail-closed.
Future<CloudflareExtIndex> fetchCloudflareExtIndex({
  required CloudflareExtIndexFetcher fetcher,
  Uri? url,
}) async {
  final target = url ?? cloudflareExtIndexUrl;
  if (target.scheme != 'https' ||
      target.host != cloudflareExtIndexHost ||
      target.userInfo.isNotEmpty ||
      target.hasFragment) {
    throw CloudflareExtIndexException(
      CloudflareExtIndexReject.badUrl,
      'URL index wajib https di $cloudflareExtIndexHost: $target',
    );
  }
  final text = await fetcher(target);
  return parseCloudflareExtIndex(text);
}

const Set<String> _indexFields = <String>{
  'schemaVersion',
  'generatedAt',
  'count',
  'uniqueHashes',
  'packages',
};

const Set<String> _packageFields = <String>{
  'key',
  'url',
  'sha256',
  'bytes',
  'source',
  'origin',
  'batch',
  'ext',
};

/// Batas ukuran teks index (live ~5 MB) dan jumlah paket.
const int _maxIndexChars = 32 * 1024 * 1024;
const int _maxPackages = 100000;
const int _maxPackageBytes = 2 * 1024 * 1024 * 1024;

final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');
final RegExp _batchPattern = RegExp(r'^[a-z0-9][a-z0-9_-]*$');
final RegExp _extPattern = RegExp(r'^[a-z0-9]{1,16}$');
final RegExp _timezoneSuffix = RegExp(r'(Z|[+-]\d{2}:?\d{2})$');
final RegExp _controlChars = RegExp(r'[\x00-\x1f\x7f]');

Never _reject(CloudflareExtIndexReject reason, String detail) =>
    throw CloudflareExtIndexException(reason, detail);

Map<String, Object?> _asObject(Object? value, CloudflareExtIndexReject reason,
    String where) {
  if (value is! Map) _reject(reason, '$where: bukan objek JSON');
  final result = <String, Object?>{};
  for (final entry in value.entries) {
    final key = entry.key;
    if (key is! String) _reject(reason, '$where: kunci bukan string');
    result[key] = entry.value;
  }
  return result;
}

void _checkFields(
    Map<String, Object?> object, Set<String> allowed, String where) {
  for (final field in object.keys) {
    if (!allowed.contains(field)) {
      _reject(CloudflareExtIndexReject.unknownField,
          '$where: field tak dikenal "$field"');
    }
  }
  for (final field in allowed) {
    if (!object.containsKey(field)) {
      _reject(CloudflareExtIndexReject.missingField,
          '$where: field wajib "$field" hilang');
    }
  }
}

String _asString(Object? value, CloudflareExtIndexReject reason, String where) {
  if (value is! String) _reject(reason, '$where: bukan string');
  return value;
}

/// Parse + validasi penuh teks index Cloudflare. Melempar
/// [CloudflareExtIndexException] pada pelanggaran apa pun.
CloudflareExtIndex parseCloudflareExtIndex(String jsonText) {
  if (jsonText.length > _maxIndexChars) {
    _reject(CloudflareExtIndexReject.tooLarge,
        'index ${jsonText.length} char melebihi batas $_maxIndexChars');
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(jsonText);
  } on FormatException catch (e) {
    _reject(CloudflareExtIndexReject.malformedJson, e.message);
  }
  final root =
      _asObject(decoded, CloudflareExtIndexReject.notAnObject, 'index');
  _checkFields(root, _indexFields, 'index');

  final schemaVersion = root['schemaVersion'];
  if (schemaVersion is! int) {
    _reject(CloudflareExtIndexReject.wrongType,
        'index: schemaVersion bukan int');
  }
  if (schemaVersion != cloudflareExtIndexSchemaVersion) {
    _reject(CloudflareExtIndexReject.unsupportedSchemaVersion,
        'index: schemaVersion $schemaVersion tidak dipahami');
  }

  final generatedAtText = _asString(root['generatedAt'],
      CloudflareExtIndexReject.badGeneratedAt, 'index.generatedAt');
  if (!_timezoneSuffix.hasMatch(generatedAtText)) {
    _reject(CloudflareExtIndexReject.badGeneratedAt,
        'index: generatedAt tanpa zona waktu eksplisit');
  }
  final generatedAt = DateTime.tryParse(generatedAtText);
  if (generatedAt == null) {
    _reject(CloudflareExtIndexReject.badGeneratedAt,
        'index: generatedAt tidak terbaca "$generatedAtText"');
  }

  final count = root['count'];
  final uniqueHashes = root['uniqueHashes'];
  if (count is! int || count < 0) {
    _reject(
        CloudflareExtIndexReject.wrongType, 'index: count bukan int >= 0');
  }
  if (uniqueHashes is! int || uniqueHashes < 0) {
    _reject(CloudflareExtIndexReject.wrongType,
        'index: uniqueHashes bukan int >= 0');
  }

  final rawPackages = root['packages'];
  if (rawPackages is! List) {
    _reject(CloudflareExtIndexReject.packagesNotAList,
        'index: "packages" bukan list');
  }
  if (rawPackages.length > _maxPackages) {
    _reject(CloudflareExtIndexReject.tooLarge,
        'index: ${rawPackages.length} paket melebihi batas $_maxPackages');
  }
  if (count != rawPackages.length) {
    _reject(CloudflareExtIndexReject.countMismatch,
        'index: count $count != ${rawPackages.length} paket');
  }

  final packages = <CloudflareExtPackage>[];
  final seenKeys = <String>{};
  final seenHashes = <String>{};
  for (var i = 0; i < rawPackages.length; i++) {
    final where = 'packages[$i]';
    final entry = _asObject(
        rawPackages[i], CloudflareExtIndexReject.packageNotAnObject, where);
    _checkFields(entry, _packageFields, where);

    final key =
        _asString(entry['key'], CloudflareExtIndexReject.badKey, '$where.key');
    if (key.length > 512 ||
        !key.startsWith('packages/') ||
        key.endsWith('/') ||
        key.contains('\\') ||
        _controlChars.hasMatch(key) ||
        key.split('/').any((seg) => seg.isEmpty || seg == '.' || seg == '..')) {
      _reject(CloudflareExtIndexReject.badKey, '$where: key tidak valid "$key"');
    }
    if (!seenKeys.add(key)) {
      _reject(
          CloudflareExtIndexReject.duplicateKey, '$where: key duplikat "$key"');
    }

    final urlText =
        _asString(entry['url'], CloudflareExtIndexReject.badUrl, '$where.url');
    final url = Uri.tryParse(urlText);
    if (url == null ||
        url.scheme != 'https' ||
        url.host != cloudflareExtIndexHost ||
        url.userInfo.isNotEmpty ||
        url.hasFragment ||
        url.hasQuery ||
        !_urlPathMatchesKey(url, key)) {
      _reject(CloudflareExtIndexReject.badUrl,
          '$where: url wajib https://$cloudflareExtIndexHost/$key');
    }

    final sha256 = _asString(
        entry['sha256'], CloudflareExtIndexReject.badSha256, '$where.sha256');
    if (!_sha256Pattern.hasMatch(sha256)) {
      _reject(CloudflareExtIndexReject.badSha256,
          '$where: sha256 bukan 64 hex huruf kecil');
    }
    seenHashes.add(sha256);

    final bytes = entry['bytes'];
    if (bytes is! int || bytes <= 0 || bytes > _maxPackageBytes) {
      _reject(CloudflareExtIndexReject.badBytes,
          '$where: bytes wajib int 1..$_maxPackageBytes');
    }

    final rawSource = entry['source'];
    final String? source;
    if (rawSource == null) {
      source = null;
    } else if (rawSource is String &&
        rawSource.isNotEmpty &&
        rawSource.length <= 256 &&
        !_controlChars.hasMatch(rawSource)) {
      source = rawSource;
    } else {
      _reject(CloudflareExtIndexReject.badSource,
          '$where: source wajib null atau string non-kosong');
    }

    final originText = _asString(
        entry['origin'], CloudflareExtIndexReject.badOrigin, '$where.origin');
    final origin = Uri.tryParse(originText);
    if (origin == null ||
        (origin.scheme != 'https' && origin.scheme != 'http') ||
        origin.host.isEmpty ||
        origin.userInfo.isNotEmpty) {
      _reject(CloudflareExtIndexReject.badOrigin,
          '$where: origin wajib URL http(s) ber-host tanpa user-info');
    }

    final batch = _asString(
        entry['batch'], CloudflareExtIndexReject.badBatch, '$where.batch');
    if (batch.length > 32 || !_batchPattern.hasMatch(batch)) {
      _reject(
          CloudflareExtIndexReject.badBatch, '$where: batch tidak valid');
    }

    final ext =
        _asString(entry['ext'], CloudflareExtIndexReject.badExt, '$where.ext');
    if (ext.isNotEmpty &&
        (!_extPattern.hasMatch(ext) ||
            !key.toLowerCase().endsWith('.$ext'))) {
      _reject(CloudflareExtIndexReject.badExt,
          '$where: ext "$ext" tidak cocok suffix key');
    }

    packages.add(CloudflareExtPackage(
      key: key,
      url: url,
      sha256: sha256,
      bytes: bytes,
      source: source,
      origin: origin,
      batch: batch,
      ext: ext,
    ));
  }

  if (uniqueHashes != seenHashes.length) {
    _reject(CloudflareExtIndexReject.uniqueHashesMismatch,
        'index: uniqueHashes $uniqueHashes != ${seenHashes.length} hash unik');
  }

  return CloudflareExtIndex(
    schemaVersion: schemaVersion,
    generatedAt: generatedAt,
    count: count,
    uniqueHashes: uniqueHashes,
    packages: List<CloudflareExtPackage>.unmodifiable(packages),
  );
}

/// Path URL harus persis key: bentuk mentah (key ber-spasi atau
/// ber-`%20` literal dari index live), bentuk ter-encode, atau
/// bentuk ter-decode-nya. Selain itu tolak.
bool _urlPathMatchesKey(Uri uri, String key) {
  final expected = '/$key';
  if (uri.path == expected || uri.path == Uri.encodeFull(expected)) {
    return true;
  }
  try {
    return Uri.decodeComponent(uri.path) == expected;
  } on ArgumentError {
    return false;
  }
}
