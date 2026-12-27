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
final Uri cloudflareExtIndexUrl = Uri.parse(
  'https://hutatsu-ext.njirlah.workers.dev/index.json',
);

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

  // ------------------------------------------------------------------
  // Metadata tampil bersih, turunan murni dari data index yang ada
  // (key/source/origin/ext). Index live 7491 paket tidak membawa
  // nama/ikon/bahasa/tipe eksplisit: 3498 key berprefix hash 8 hex
  // (`00e6ad63-aniyomi-es.azanimex-v16.6.apk`) dan sebagian `source`
  // adalah URL mentah (jsdelivr/raw.githubusercontent). Permukaan
  // katalog tidak boleh menampilkan keduanya mentah; yang tidak
  // bisa diturunkan dinyatakan jujur, tidak dikarang.
  // ------------------------------------------------------------------

  /// Nama berkas tanpa prefix hash katalog dan tanpa ekstensi,
  /// mis. `aniyomi-es.azanimex-v16.6`.
  String get baseName {
    var name = key.split('/').last;
    try {
      name = Uri.decodeComponent(name);
    } on ArgumentError {
      // Key ber-% literal dari index live: tampilkan apa adanya.
    }
    name = name.replaceFirst(RegExp(r'^[0-9a-f]{8}-'), '');
    if (ext.isNotEmpty && name.toLowerCase().endsWith('.$ext')) {
      name = name.substring(0, name.length - ext.length - 1);
    }
    return name;
  }

  /// Pola ekosistem dari nama berkas: (label tipe konten, label
  /// ekosistem, kode bahasa, sisa nama sumber).
  ({String type, String ecosystem, String? lang, String rest}) get _shape {
    final base = baseName;
    final aniyomi = RegExp(
      r'^aniyomi-([a-z]{2,3}|all)\.(.+)$',
    ).firstMatch(base);
    if (aniyomi != null) {
      return (
        type: 'Anime',
        ecosystem: 'Aniyomi',
        lang: aniyomi.group(1),
        rest: aniyomi.group(2)!,
      );
    }
    final tachiyomi = RegExp(
      r'^tachiyomi-([a-z]{2,3}|all)\.(.+)$',
    ).firstMatch(base);
    if (tachiyomi != null) {
      return (
        type: 'Manga',
        ecosystem: 'Mihon',
        lang: tachiyomi.group(1),
        rest: tachiyomi.group(2)!,
      );
    }
    final ireader = RegExp(r'^ireader-([a-z]{2,3})-(.+)$').firstMatch(base);
    if (ireader != null) {
      return (
        type: 'Novel & manga',
        ecosystem: 'IReader',
        lang: ireader.group(1),
        rest: ireader.group(2)!,
      );
    }
    if (ext == 'aix') {
      final aidoku = RegExp(r'^([a-z]{2,3})\.(.+)$').firstMatch(base);
      return (
        type: 'Manga',
        ecosystem: 'Aidoku',
        lang: aidoku?.group(1),
        rest: aidoku?.group(2) ?? base,
      );
    }
    if (source == 'lnreader' || origin.host.contains('lnreader')) {
      return (
        type: 'Novel',
        ecosystem: 'LNReader',
        lang: _lnReaderLang,
        rest: base,
      );
    }
    if (ext == 'cs3') {
      return (
        type: 'Film & serial',
        ecosystem: 'CloudStream',
        lang: null,
        rest: base,
      );
    }
    if ((source ?? '').toLowerCase().contains('seanime') || ext == 'ts') {
      final isManga = origin.path.toLowerCase().contains('/manga');
      return (
        type: isManga ? 'Manga' : 'Anime',
        ecosystem: 'Seanime',
        lang: null,
        rest: base,
      );
    }
    return (
      type: switch (ext) {
        'png' || 'jpg' || 'jpeg' || 'webp' => 'Ikon',
        'apk' => 'Paket Android',
        'js' => 'Plugin JS',
        'lua' => 'Plugin Lua',
        'jar' => 'Plugin Java',
        'dart' => 'Plugin Dart',
        'json' || 'pb' || 'sha256' => 'Data index',
        _ => 'Paket',
      },
      ecosystem: switch (source) {
        'owner-providers' => 'Provider Hutatsu',
        _ => 'Katalog Hutatsu',
      },
      lang: null,
      rest: base,
    );
  }

  /// Bahasa plugin LNReader dari segmen path origin
  /// (`.../plugins/english/readfrom.js`); null bila tidak tercatat.
  String? get _lnReaderLang {
    const bySegment = <String, String>{
      'english': 'en',
      'indonesian': 'id',
      'korean': 'ko',
      'japanese': 'ja',
      'chinese': 'zh',
      'spanish': 'es',
      'portuguese': 'pt',
      'french': 'fr',
      'arabic': 'ar',
      'russian': 'ru',
      'turkish': 'tr',
      'vietnamese': 'vi',
      'thai': 'th',
    };
    for (final segment in origin.pathSegments) {
      final lang = bySegment[segment.toLowerCase()];
      if (lang != null) return lang;
    }
    return null;
  }

  /// Versi dari suffix `-v16.6` nama berkas; null bila tidak ada.
  String? get versionLabel {
    final match = RegExp(r'-v(\d+(?:\.\d+)*)$').firstMatch(_shape.rest);
    return match == null ? null : 'v${match.group(1)}';
  }

  /// Nama tampil bersih: tanpa hash, tanpa prefix ekosistem/bahasa,
  /// tanpa suffix versi/ekstensi. Nama generik (`provider.ts`,
  /// `main.js`) diambil dari segmen folder origin supaya tidak ada
  /// ratusan baris bernama sama persis.
  String get displayName {
    var rest = _shape.rest.replaceFirst(RegExp(r'-v\d+(?:\.\d+)*$'), '');
    const generic = <String>{
      'provider',
      'main',
      'index',
      'package',
      'payload',
      'code',
      'manifest',
      'plugin',
      'echo',
    };
    if (generic.contains(rest.toLowerCase())) {
      const noise = <String>{
        'raw',
        'branch',
        'main',
        'master',
        'src',
        'plugins',
        'plugin',
        'releases',
        'download',
        'builds',
        'repo',
        'apk',
        'sources',
        'dist',
        '.dist',
        '.js',
        'refs',
        'heads',
      };
      final fileName = origin.pathSegments.lastOrNull ?? '';
      final segments = origin.pathSegments
          .where(
            (s) =>
                s.isNotEmpty &&
                s != fileName &&
                !noise.contains(s.toLowerCase()) &&
                !generic.contains(s.toLowerCase()),
          )
          .toList();
      if (segments.isNotEmpty) rest = segments.last;
    }
    return _prettify(rest);
  }

  static String _prettify(String raw) {
    var text = raw
        .replaceAll('[', ' (')
        .replaceAll(']', ')')
        .replaceAll(RegExp(r'[._\-]+'), ' ')
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (m) => '${m.group(1)} ${m.group(2)}',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (text.isEmpty) return 'Paket tanpa nama';
    return text[0].toUpperCase() + text.substring(1);
  }

  /// Tipe konten + ekosistem, mis. `Anime · Aniyomi`.
  String get typeLabel => '${_shape.type} · ${_shape.ecosystem}';

  /// Label bahasa Indonesia dari kode bahasa nama berkas/origin;
  /// null bila index tidak mencatat bahasa (tidak dikarang).
  String? get languageLabel {
    final lang = _shape.lang;
    if (lang == null) return null;
    const names = <String, String>{
      'all': 'Semua bahasa',
      'en': 'Inggris',
      'id': 'Indonesia',
      'ja': 'Jepang',
      'jp': 'Jepang',
      'ko': 'Korea',
      'zh': 'Tionghoa',
      'pt': 'Portugis',
      'es': 'Spanyol',
      'fr': 'Prancis',
      'de': 'Jerman',
      'it': 'Italia',
      'ar': 'Arab',
      'ru': 'Rusia',
      'tr': 'Turki',
      'vi': 'Vietnam',
      'th': 'Thai',
      'bn': 'Bengali',
      'hi': 'Hindi',
      'uk': 'Ukraina',
      'nl': 'Belanda',
      'pl': 'Polandia',
    };
    return names[lang] ?? lang.toUpperCase();
  }

  /// Label sumber bersih. `source` URL mentah (jsdelivr/raw GitHub)
  /// diringkas jadi `pemilik/repo`; URL tidak pernah tampil mentah.
  String get sourceLabel {
    final raw = source;
    if (raw == null || raw.trim().isEmpty) return 'Tanpa label sumber';
    const known = <String, String>{
      'keiyoushi': 'Keiyoushi',
      'awerkori': 'Awerkori',
      'miyomi': 'Miyomi',
      'lnreader': 'LNReader',
      'aidoku': 'Aidoku',
      'novelsourcery': 'NovelSourcery',
      'cloudstream-extra': 'CloudStream Extra',
      'owner-providers': 'Provider Hutatsu',
    };
    final pretty = known[raw.toLowerCase()];
    if (pretty != null) return pretty;
    final uri = Uri.tryParse(raw);
    if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
      final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      // cdn.jsdelivr.net/gh/<pemilik>/<repo>@<ref>/...
      if (uri.host == 'cdn.jsdelivr.net' &&
          segments.length >= 3 &&
          segments.first == 'gh') {
        return '${segments[1]}/${segments[2].split('@').first}';
      }
      // raw.githubusercontent.com/<pemilik>/<repo>/... dan github.com/...
      if ((uri.host == 'raw.githubusercontent.com' ||
              uri.host == 'github.com') &&
          segments.length >= 2) {
        return '${segments[0]}/${segments[1]}';
      }
      return uri.host;
    }
    return raw;
  }

  /// True bila paket bisa dipasang langsung dari katalog lewat jalur
  /// install existing: plugin CloudStream `.cs3` (internalName =
  /// nama berkas, URL R2 https, sha256 index sebagai integrity).
  /// APK Aniyomi/Mihon/IReader butuh pkg+code+nsfw yang tidak ada di
  /// index dan plugin JS LNReader butuh site/version — menebaknya
  /// bisa salah kunci, jadi paket lain label jujur, bukan karangan.
  bool get installableFromCatalog => ext == 'cs3';

  /// internalName CloudStream dari nama berkas (tanpa hash/versi).
  String get csInternalName =>
      baseName.replaceFirst(RegExp(r'-v\d+(?:\.\d+)*$'), '');

  /// Versi integer CloudStream dari suffix `-v37`; 0 bila tidak ada.
  int get csVersion {
    final match = RegExp(r'-v(\d+)$').firstMatch(baseName);
    return match == null ? 0 : int.parse(match.group(1)!);
  }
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
    String Function(CloudflareExtPackage) keyOf,
  ) {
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
        .where(
          (pkg) =>
              (source == null || pkg.source == source) &&
              (!sourceMissing || pkg.source == null) &&
              (ext == null || pkg.ext == ext) &&
              (batch == null || pkg.batch == batch) &&
              (needle == null ||
                  needle.isEmpty ||
                  pkg.key.toLowerCase().contains(needle) ||
                  pkg.displayName.toLowerCase().contains(needle) ||
                  pkg.sourceLabel.toLowerCase().contains(needle) ||
                  pkg.typeLabel.toLowerCase().contains(needle) ||
                  (pkg.languageLabel ?? '').toLowerCase().contains(needle)),
        )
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
    HutatsuExtHashVerdict.mismatch => CloudflareExtPackageVerdict.hashMismatch,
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

Map<String, Object?> _asObject(
  Object? value,
  CloudflareExtIndexReject reason,
  String where,
) {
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
  Map<String, Object?> object,
  Set<String> allowed,
  String where,
) {
  for (final field in object.keys) {
    if (!allowed.contains(field)) {
      _reject(
        CloudflareExtIndexReject.unknownField,
        '$where: field tak dikenal "$field"',
      );
    }
  }
  for (final field in allowed) {
    if (!object.containsKey(field)) {
      _reject(
        CloudflareExtIndexReject.missingField,
        '$where: field wajib "$field" hilang',
      );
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
    _reject(
      CloudflareExtIndexReject.tooLarge,
      'index ${jsonText.length} char melebihi batas $_maxIndexChars',
    );
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(jsonText);
  } on FormatException catch (e) {
    _reject(CloudflareExtIndexReject.malformedJson, e.message);
  }
  final root = _asObject(
    decoded,
    CloudflareExtIndexReject.notAnObject,
    'index',
  );
  _checkFields(root, _indexFields, 'index');

  final schemaVersion = root['schemaVersion'];
  if (schemaVersion is! int) {
    _reject(
      CloudflareExtIndexReject.wrongType,
      'index: schemaVersion bukan int',
    );
  }
  if (schemaVersion != cloudflareExtIndexSchemaVersion) {
    _reject(
      CloudflareExtIndexReject.unsupportedSchemaVersion,
      'index: schemaVersion $schemaVersion tidak dipahami',
    );
  }

  final generatedAtText = _asString(
    root['generatedAt'],
    CloudflareExtIndexReject.badGeneratedAt,
    'index.generatedAt',
  );
  if (!_timezoneSuffix.hasMatch(generatedAtText)) {
    _reject(
      CloudflareExtIndexReject.badGeneratedAt,
      'index: generatedAt tanpa zona waktu eksplisit',
    );
  }
  final generatedAt = DateTime.tryParse(generatedAtText);
  if (generatedAt == null) {
    _reject(
      CloudflareExtIndexReject.badGeneratedAt,
      'index: generatedAt tidak terbaca "$generatedAtText"',
    );
  }

  final count = root['count'];
  final uniqueHashes = root['uniqueHashes'];
  if (count is! int || count < 0) {
    _reject(CloudflareExtIndexReject.wrongType, 'index: count bukan int >= 0');
  }
  if (uniqueHashes is! int || uniqueHashes < 0) {
    _reject(
      CloudflareExtIndexReject.wrongType,
      'index: uniqueHashes bukan int >= 0',
    );
  }

  final rawPackages = root['packages'];
  if (rawPackages is! List) {
    _reject(
      CloudflareExtIndexReject.packagesNotAList,
      'index: "packages" bukan list',
    );
  }
  if (rawPackages.length > _maxPackages) {
    _reject(
      CloudflareExtIndexReject.tooLarge,
      'index: ${rawPackages.length} paket melebihi batas $_maxPackages',
    );
  }
  if (count != rawPackages.length) {
    _reject(
      CloudflareExtIndexReject.countMismatch,
      'index: count $count != ${rawPackages.length} paket',
    );
  }

  final packages = <CloudflareExtPackage>[];
  final seenKeys = <String>{};
  final seenHashes = <String>{};
  for (var i = 0; i < rawPackages.length; i++) {
    final where = 'packages[$i]';
    final entry = _asObject(
      rawPackages[i],
      CloudflareExtIndexReject.packageNotAnObject,
      where,
    );
    _checkFields(entry, _packageFields, where);

    final key = _asString(
      entry['key'],
      CloudflareExtIndexReject.badKey,
      '$where.key',
    );
    if (key.length > 512 ||
        !key.startsWith('packages/') ||
        key.endsWith('/') ||
        key.contains('\\') ||
        _controlChars.hasMatch(key) ||
        key.split('/').any((seg) => seg.isEmpty || seg == '.' || seg == '..')) {
      _reject(
        CloudflareExtIndexReject.badKey,
        '$where: key tidak valid "$key"',
      );
    }
    if (!seenKeys.add(key)) {
      _reject(
        CloudflareExtIndexReject.duplicateKey,
        '$where: key duplikat "$key"',
      );
    }

    final urlText = _asString(
      entry['url'],
      CloudflareExtIndexReject.badUrl,
      '$where.url',
    );
    final url = Uri.tryParse(urlText);
    if (url == null ||
        url.scheme != 'https' ||
        url.host != cloudflareExtIndexHost ||
        url.userInfo.isNotEmpty ||
        url.hasFragment ||
        url.hasQuery ||
        !_urlPathMatchesKey(url, key)) {
      _reject(
        CloudflareExtIndexReject.badUrl,
        '$where: url wajib https://$cloudflareExtIndexHost/$key',
      );
    }

    final sha256 = _asString(
      entry['sha256'],
      CloudflareExtIndexReject.badSha256,
      '$where.sha256',
    );
    if (!_sha256Pattern.hasMatch(sha256)) {
      _reject(
        CloudflareExtIndexReject.badSha256,
        '$where: sha256 bukan 64 hex huruf kecil',
      );
    }
    seenHashes.add(sha256);

    final bytes = entry['bytes'];
    if (bytes is! int || bytes <= 0 || bytes > _maxPackageBytes) {
      _reject(
        CloudflareExtIndexReject.badBytes,
        '$where: bytes wajib int 1..$_maxPackageBytes',
      );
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
      _reject(
        CloudflareExtIndexReject.badSource,
        '$where: source wajib null atau string non-kosong',
      );
    }

    final originText = _asString(
      entry['origin'],
      CloudflareExtIndexReject.badOrigin,
      '$where.origin',
    );
    final origin = Uri.tryParse(originText);
    if (origin == null ||
        (origin.scheme != 'https' && origin.scheme != 'http') ||
        origin.host.isEmpty ||
        origin.userInfo.isNotEmpty) {
      _reject(
        CloudflareExtIndexReject.badOrigin,
        '$where: origin wajib URL http(s) ber-host tanpa user-info',
      );
    }

    final batch = _asString(
      entry['batch'],
      CloudflareExtIndexReject.badBatch,
      '$where.batch',
    );
    if (batch.length > 32 || !_batchPattern.hasMatch(batch)) {
      _reject(CloudflareExtIndexReject.badBatch, '$where: batch tidak valid');
    }

    final ext = _asString(
      entry['ext'],
      CloudflareExtIndexReject.badExt,
      '$where.ext',
    );
    if (ext.isNotEmpty &&
        (!_extPattern.hasMatch(ext) || !key.toLowerCase().endsWith('.$ext'))) {
      _reject(
        CloudflareExtIndexReject.badExt,
        '$where: ext "$ext" tidak cocok suffix key',
      );
    }

    packages.add(
      CloudflareExtPackage(
        key: key,
        url: url,
        sha256: sha256,
        bytes: bytes,
        source: source,
        origin: origin,
        batch: batch,
        ext: ext,
      ),
    );
  }

  if (uniqueHashes != seenHashes.length) {
    _reject(
      CloudflareExtIndexReject.uniqueHashesMismatch,
      'index: uniqueHashes $uniqueHashes != ${seenHashes.length} hash unik',
    );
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
