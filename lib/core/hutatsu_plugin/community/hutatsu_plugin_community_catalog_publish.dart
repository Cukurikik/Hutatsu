/// Penerbit endpoint katalog komunitas Ekstensi Terkelola.
///
/// Sisi pipeline dari kontrak yang dibaca
/// `HutatsuCommunityCatalogSource`: menghasilkan tepat
/// enam file `ext-index/community/<slug>.json` (satu per
/// ekosistem) plus manifest hash, secara deterministik
/// dan tanpa jaringan. Modul ini murni (tanpa dart:io,
/// tanpa Flutter) supaya tool pipeline dan test memakai
/// validator yang sama persis; penulisan atomik ada di
/// `tool/community_catalog_publish.dart`.
///
/// Aturan terbit fail-closed, lebih ketat dari pembaca:
/// - `generatedAt` wajib eksplisit dari input pipeline,
///   tidak pernah diambil dari jam diam-diam, dan
///   dinormalisasi ke UTC kanonik supaya input yang
///   sama selalu menghasilkan byte yang sama;
/// - ekosistem asing, field asing/kredensial, kunci
///   JSON duplikat, id duplikat (di dalam maupun lintas
///   ekosistem), pin entry rusak, dan manifest yang
///   ditolak parser manifest ketat = seluruh terbit
///   gagal, nol file parsial seolah utuh;
/// - hanya entri yang lolos gerbang seam yang boleh
///   terbit: penandatangan konsisten dengan sidik jari,
///   pindai dasar lolos, dan NSFW terdeklarasi konsisten
///   dengan manifest. Entri belum terdeklarasi NSFW,
///   penandatangan berubah/belum diperiksa/hilang, atau
///   pindai belum lolos ditolak untuk diterbitkan,
///   bukan diterbitkan lalu ditahan diam-diam;
/// - ekosistem tanpa entri terverifikasi pipeline
///   menghasilkan `entries: []` kosong jujur. Nol entri
///   karangan: keenam file selalu ada karena pembaca
///   menolak katalog gabungan parsial;
/// - entri disortir id, field manifest urutan tetap,
///   kemampuan disortir, JSON indentasi tetap + newline
///   akhir: byte keluaran hanya fungsi input.
///
/// Komunitas tetap berlabel belum terverifikasi di
/// aplikasi; menerbitkan katalog tidak pernah memasang
/// apa pun dan tidak menjalankan kode arbitrer. Gate
/// Kids/incognito di aplikasi tidak berubah.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import 'hutatsu_plugin_community_hub_seam.dart';

/// Versi skema input pipeline dan katalog terbit.
const int hutatsuCommunityCatalogPublishSchemaVersion = 1;

/// Cap entri per ekosistem, sama dengan cap pembaca.
const int hutatsuCommunityCatalogPublishMaxEntries = 500;

/// Cap byte satu file katalog, sama dengan cap pembaca.
const int hutatsuCommunityCatalogPublishMaxBytes =
    1024 * 1024;

/// Cap byte input pipeline (enam katalog penuh).
const int hutatsuCommunityCatalogPublishMaxInputBytes =
    8 * 1024 * 1024;

/// Karantina terpanjang sesudah generatedAt yang masih
/// masuk akal diterbitkan (katalog basi sesudah 30 hari).
const Duration hutatsuCommunityCatalogPublishMaxQuarantine =
    Duration(days: 30);

/// Slug file per ekosistem. Wajib sama persis dengan
/// `hutatsuCommunityCatalogSlug` sisi pembaca; test
/// mengunci kesamaan itu supaya penerbit dan pembaca
/// tidak bisa bergeser diam-diam.
const Map<HutatsuCommunityEcosystem, String>
hutatsuCommunityCatalogPublishSlugs = {
  HutatsuCommunityEcosystem.aniyomiMihon: 'aniyomi-mihon',
  HutatsuCommunityEcosystem.cloudStream: 'cloudstream',
  HutatsuCommunityEcosystem.lnReaderShosetsu:
      'lnreader-shosetsu',
  HutatsuCommunityEcosystem.hayase: 'hayase',
  HutatsuCommunityEcosystem.shiru: 'shiru',
  HutatsuCommunityEcosystem.other: 'other',
};

/// Path relatif file katalog satu ekosistem di origin.
String hutatsuCommunityCatalogPublishPath(
  HutatsuCommunityEcosystem ecosystem,
) =>
    'ext-index/community/'
    '${hutatsuCommunityCatalogPublishSlugs[ecosystem]}.json';

/// Path relatif manifest hash keenam file katalog.
const String hutatsuCommunityCatalogPublishManifestPath =
    'ext-index/community/manifest.json';

/// Kegagalan validasi terbit. Pesan tidak pernah
/// memuat nilai field kredensial dari input.
class HutatsuCommunityCatalogPublishException
    implements Exception {
  const HutatsuCommunityCatalogPublishException(
    this.message,
  );
  final String message;
  @override
  String toString() => message;
}

/// Satu file hasil terbit: path, byte persis, hash.
class HutatsuCommunityCatalogPublishedFile {
  const HutatsuCommunityCatalogPublishedFile({
    required this.path,
    required this.ecosystem,
    required this.bytes,
    required this.sha256Hex,
    required this.entryCount,
  });

  final String path;
  final HutatsuCommunityEcosystem ecosystem;
  final List<int> bytes;
  final String sha256Hex;
  final int entryCount;
}

/// Hasil terbit utuh: keenam katalog + manifest hash.
class HutatsuCommunityCatalogPublishResult {
  const HutatsuCommunityCatalogPublishResult({
    required this.generatedAt,
    required this.files,
    required this.manifestBytes,
    required this.manifestSha256Hex,
  });

  /// generatedAt kanonik UTC yang tertulis di semua file.
  final String generatedAt;

  /// Tepat enam file, urutan ekosistem enum.
  final List<HutatsuCommunityCatalogPublishedFile> files;

  final List<int> manifestBytes;
  final String manifestSha256Hex;

  int get totalEntries =>
      files.fold(0, (sum, file) => sum + file.entryCount);
}

Never _fail(String message) {
  throw HutatsuCommunityCatalogPublishException(message);
}

final RegExp _pinPattern = RegExp(r'^[0-9a-f]{64}$');

/// Format UTC kanonik: detik, pecahan hanya bila ada
/// (trailing zero dibuang), akhiran Z.
String hutatsuCommunityCatalogCanonicalUtc(DateTime value) {
  final utc = value.toUtc();
  String two(int part) => part.toString().padLeft(2, '0');
  final base =
      '${utc.year.toString().padLeft(4, '0')}-'
      '${two(utc.month)}-${two(utc.day)}T'
      '${two(utc.hour)}:${two(utc.minute)}:'
      '${two(utc.second)}';
  final micros = utc.millisecond * 1000 + utc.microsecond;
  if (micros == 0) return '${base}Z';
  final fraction = micros
      .toString()
      .padLeft(6, '0')
      .replaceAll(RegExp(r'0+$'), '');
  return '$base.${fraction}Z';
}

DateTime _parseGeneratedAt(Object? raw) {
  if (raw is! String) {
    _fail('generatedAt wajib string eksplisit dari input.');
  }
  final parsed = hutatsuPluginParseStrictDateTime(raw);
  if (parsed == null) {
    _fail(
      'generatedAt wajib tanggal ketat berzona waktu.',
    );
  }
  return parsed;
}

T? _enumByName<T extends Enum>(List<T> values, Object? raw) {
  if (raw is! String) return null;
  for (final value in values) {
    if (value.name == raw) return value;
  }
  return null;
}

Map<String, Object?> _manifestMap(
  HutatsuPluginManifest manifest,
) {
  final capabilities =
      manifest.capabilities.map((c) => c.wireName).toList()
        ..sort();
  return <String, Object?>{
    'schemaVersion': manifest.schemaVersion,
    'id': manifest.id,
    'name': manifest.name,
    'version': manifest.version,
    'kind': manifest.kind.name,
    'capabilities': capabilities,
    'entry': manifest.entryUrl,
    'artifact': manifest.artifactUrl,
    'sha256': manifest.sha256,
    'entrySha256': manifest.entrySha256,
    'nsfw': manifest.nsfw,
    'minAppVersion': manifest.minAppVersion,
    if (manifest.author != null) 'author': manifest.author,
    if (manifest.homepageUrl != null)
      'homepage': manifest.homepageUrl,
  };
}

/// Validasi satu entri input dan bentuk peta kanoniknya.
/// [seenIds] lintas ekosistem: id sama di dua ekosistem
/// tetap duplikat dan ditolak.
Map<String, Object?> _entryMap(
  Object? rawEntry, {
  required HutatsuCommunityEcosystem ecosystem,
  required DateTime generatedAt,
  required Set<String> seenIds,
}) {
  final where = 'katalog ${ecosystem.name}';
  if (rawEntry is! Map<String, dynamic>) {
    _fail('Entri $where wajib objek.');
  }
  const fields = {
    'manifest',
    'entrySha256Pin',
    'signerStatus',
    'signerFingerprint',
    'scanStatus',
    'nsfwDeclaration',
    'quarantineUntil',
  };
  const required = {
    'manifest',
    'entrySha256Pin',
    'signerStatus',
    'scanStatus',
    'nsfwDeclaration',
  };
  for (final key in rawEntry.keys) {
    if (!fields.contains(key)) {
      _fail('Field asing pada entri $where ditolak.');
    }
  }
  for (final key in required) {
    if (!rawEntry.containsKey(key)) {
      _fail('Field wajib entri $where hilang.');
    }
  }
  // Pin entry sah bukan kredensial; field lain dipindai.
  final credentialScan = Map<String, dynamic>.of(rawEntry)
    ..remove('entrySha256Pin');
  if (hutatsuPluginHasCredentialField(credentialScan)) {
    _fail('Field kredensial pada entri $where ditolak.');
  }
  final rawManifest = rawEntry['manifest'];
  if (rawManifest is! Map<String, dynamic>) {
    _fail('Manifest entri $where wajib objek.');
  }
  final manifest =
      hutatsuPluginManifestFromMap(rawManifest).manifest;
  if (manifest == null) {
    _fail('Manifest entri $where ditolak parser ketat.');
  }
  if (!seenIds.add(manifest.id)) {
    _fail('Id duplikat ${manifest.id} ditolak.');
  }
  final pin = rawEntry['entrySha256Pin'];
  if (pin is! String || !_pinPattern.hasMatch(pin)) {
    _fail('Pin entry ${manifest.id} rusak.');
  }
  if (pin != manifest.entrySha256) {
    _fail(
      'Pin entry ${manifest.id} tidak sama dengan '
      'entrySha256 manifest; ditolak.',
    );
  }
  final signerStatus = _enumByName(
    HutatsuCommunitySignerStatus.values,
    rawEntry['signerStatus'],
  );
  final scanStatus = _enumByName(
    HutatsuCommunityScanStatus.values,
    rawEntry['scanStatus'],
  );
  final nsfwDeclaration = _enumByName(
    HutatsuCommunityNsfwDeclaration.values,
    rawEntry['nsfwDeclaration'],
  );
  if (signerStatus == null ||
      scanStatus == null ||
      nsfwDeclaration == null) {
    _fail('Status entri ${manifest.id} asing.');
  }
  // Gerbang terbit: hanya entri yang boleh ditawarkan
  // seam. Sisanya ditolak di pipeline, bukan diterbitkan.
  if (signerStatus !=
      HutatsuCommunitySignerStatus.consistent) {
    _fail(
      'Penandatangan ${manifest.id} belum konsisten; '
      'tidak diterbitkan.',
    );
  }
  final fingerprint = rawEntry['signerFingerprint'];
  if (fingerprint is! String ||
      fingerprint.isEmpty ||
      fingerprint.length > 128 ||
      fingerprint.trim() != fingerprint ||
      fingerprint.contains(RegExp(r'\s'))) {
    _fail(
      'Sidik jari penandatangan ${manifest.id} wajib sah.',
    );
  }
  if (scanStatus != HutatsuCommunityScanStatus.passed) {
    _fail(
      'Pindai ${manifest.id} belum lolos; '
      'tidak diterbitkan.',
    );
  }
  if (nsfwDeclaration ==
      HutatsuCommunityNsfwDeclaration.undeclared) {
    _fail(
      'NSFW ${manifest.id} belum terdeklarasi; '
      'tidak diterbitkan.',
    );
  }
  final declaredAdult =
      nsfwDeclaration ==
      HutatsuCommunityNsfwDeclaration.declaredAdult;
  if (declaredAdult != manifest.nsfw) {
    _fail(
      'Deklarasi NSFW ${manifest.id} tidak konsisten '
      'dengan manifest.',
    );
  }
  String? quarantineCanonical;
  final quarantineRaw = rawEntry['quarantineUntil'];
  if (quarantineRaw != null) {
    if (quarantineRaw is! String) {
      _fail('Karantina ${manifest.id} rusak.');
    }
    final quarantine =
        hutatsuPluginParseStrictDateTime(quarantineRaw);
    if (quarantine == null) {
      _fail('Karantina ${manifest.id} rusak.');
    }
    if (quarantine.isAfter(
      generatedAt.add(
        hutatsuCommunityCatalogPublishMaxQuarantine,
      ),
    )) {
      _fail('Karantina ${manifest.id} terlalu jauh.');
    }
    quarantineCanonical =
        hutatsuCommunityCatalogCanonicalUtc(quarantine);
  }
  return <String, Object?>{
    'manifest': _manifestMap(manifest),
    'entrySha256Pin': pin,
    'signerStatus': signerStatus.name,
    'signerFingerprint': fingerprint,
    'scanStatus': scanStatus.name,
    'nsfwDeclaration': nsfwDeclaration.name,
    'quarantineUntil': ?quarantineCanonical,
  };
}

List<int> _encode(Object? value) {
  final text = const JsonEncoder.withIndent('  ')
      .convert(value);
  return utf8.encode('$text\n');
}

/// Bangun keenam katalog + manifest hash dari input
/// pipeline mentah:
///
///     {
///       "schemaVersion": 1,
///       "generatedAt": "2026-12-19T03:00:00Z",
///       "catalogs": {
///         "cloudStream": [ <entri kontrak katalog> ]
///       }
///     }
///
/// Ekosistem yang tidak disebut = kosong jujur.
/// Melempar [HutatsuCommunityCatalogPublishException]
/// untuk input apa pun yang tidak boleh terbit; tidak
/// ada hasil parsial.
HutatsuCommunityCatalogPublishResult
hutatsuCommunityCatalogPublishFromJson(String rawInput) {
  if (utf8.encode(rawInput).length >
      hutatsuCommunityCatalogPublishMaxInputBytes) {
    _fail('Input pipeline melebihi cap byte.');
  }
  if (hutatsuPluginScanJsonKeys(rawInput) !=
      HutatsuPluginJsonKeyScan.ok) {
    _fail('Input pipeline bukan JSON ketat.');
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(rawInput);
  } on FormatException {
    _fail('Input pipeline bukan JSON sah.');
  }
  if (decoded is! Map<String, dynamic>) {
    _fail('Input pipeline wajib objek.');
  }
  const topFields = {
    'schemaVersion',
    'generatedAt',
    'catalogs',
  };
  for (final key in decoded.keys) {
    if (!topFields.contains(key)) {
      _fail('Field asing pada input pipeline ditolak.');
    }
  }
  if (decoded['schemaVersion'] !=
      hutatsuCommunityCatalogPublishSchemaVersion) {
    _fail('schemaVersion input pipeline asing.');
  }
  final generatedAt = _parseGeneratedAt(
    decoded['generatedAt'],
  );
  final generatedCanonical =
      hutatsuCommunityCatalogCanonicalUtc(generatedAt);
  final rawCatalogs = decoded['catalogs'];
  final catalogs = <HutatsuCommunityEcosystem, List<Object?>>{};
  if (rawCatalogs != null) {
    if (rawCatalogs is! Map<String, dynamic>) {
      _fail('catalogs wajib objek per ekosistem.');
    }
    for (final entry in rawCatalogs.entries) {
      final ecosystem = _enumByName(
        HutatsuCommunityEcosystem.values,
        entry.key,
      );
      if (ecosystem == null) {
        _fail('Ekosistem asing pada input ditolak.');
      }
      final list = entry.value;
      if (list is! List) {
        _fail(
          'Katalog ${ecosystem.name} wajib daftar entri.',
        );
      }
      if (list.length >
          hutatsuCommunityCatalogPublishMaxEntries) {
        _fail(
          'Katalog ${ecosystem.name} melebihi cap entri.',
        );
      }
      catalogs[ecosystem] = list;
    }
  }
  final seenIds = <String>{};
  final files = <HutatsuCommunityCatalogPublishedFile>[];
  for (final ecosystem in HutatsuCommunityEcosystem.values) {
    final rawEntries =
        catalogs[ecosystem] ?? const <Object?>[];
    final entries = <Map<String, Object?>>[
      for (final rawEntry in rawEntries)
        _entryMap(
          rawEntry,
          ecosystem: ecosystem,
          generatedAt: generatedAt,
          seenIds: seenIds,
        ),
    ];
    entries.sort((a, b) {
      final aId =
          (a['manifest'] as Map<String, Object?>)['id']
              as String;
      final bId =
          (b['manifest'] as Map<String, Object?>)['id']
              as String;
      return aId.compareTo(bId);
    });
    final bytes = _encode(<String, Object?>{
      'schemaVersion':
          hutatsuCommunityCatalogPublishSchemaVersion,
      'ecosystem': ecosystem.name,
      'generatedAt': generatedCanonical,
      'entries': entries,
    });
    if (bytes.length >
        hutatsuCommunityCatalogPublishMaxBytes) {
      _fail(
        'Katalog ${ecosystem.name} melebihi cap byte '
        'pembaca.',
      );
    }
    files.add(
      HutatsuCommunityCatalogPublishedFile(
        path: hutatsuCommunityCatalogPublishPath(ecosystem),
        ecosystem: ecosystem,
        bytes: List.unmodifiable(bytes),
        sha256Hex: sha256.convert(bytes).toString(),
        entryCount: entries.length,
      ),
    );
  }
  final manifestBytes = _encode(<String, Object?>{
    'schemaVersion':
        hutatsuCommunityCatalogPublishSchemaVersion,
    'generatedAt': generatedCanonical,
    'files': <Map<String, Object?>>[
      for (final file in files)
        <String, Object?>{
          'path': file.path,
          'ecosystem': file.ecosystem.name,
          'sha256': file.sha256Hex,
          'bytes': file.bytes.length,
          'entries': file.entryCount,
        },
    ],
  });
  return HutatsuCommunityCatalogPublishResult(
    generatedAt: generatedCanonical,
    files: List.unmodifiable(files),
    manifestBytes: List.unmodifiable(manifestBytes),
    manifestSha256Hex:
        sha256.convert(manifestBytes).toString(),
  );
}

/// Input kosong jujur untuk bootstrap pipeline: keenam
/// katalog `entries: []` pada [generatedAt] eksplisit.
HutatsuCommunityCatalogPublishResult
hutatsuCommunityCatalogPublishEmpty(String generatedAt) {
  return hutatsuCommunityCatalogPublishFromJson(
    jsonEncode(<String, Object?>{
      'schemaVersion':
          hutatsuCommunityCatalogPublishSchemaVersion,
      'generatedAt': generatedAt,
      'catalogs': <String, Object?>{},
    }),
  );
}

/// Validasi satu file katalog terbit apa adanya (untuk
/// mode verify tool): kontrak persis, ekosistem persis,
/// dan gerbang terbit yang sama. Mengembalikan jumlah
/// entri; melempar bila tidak boleh terbit.
int hutatsuCommunityCatalogValidatePublished(
  String rawCatalog, {
  required HutatsuCommunityEcosystem ecosystem,
}) {
  if (utf8.encode(rawCatalog).length >
      hutatsuCommunityCatalogPublishMaxBytes) {
    _fail('Katalog ${ecosystem.name} melebihi cap byte.');
  }
  if (hutatsuPluginScanJsonKeys(rawCatalog) !=
      HutatsuPluginJsonKeyScan.ok) {
    _fail('Katalog ${ecosystem.name} bukan JSON ketat.');
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(rawCatalog);
  } on FormatException {
    _fail('Katalog ${ecosystem.name} bukan JSON sah.');
  }
  if (decoded is! Map<String, dynamic>) {
    _fail('Katalog ${ecosystem.name} wajib objek.');
  }
  const fields = {
    'schemaVersion',
    'ecosystem',
    'generatedAt',
    'entries',
  };
  if (decoded.length != fields.length ||
      !decoded.keys.every(fields.contains)) {
    _fail('Field katalog ${ecosystem.name} tidak persis.');
  }
  if (decoded['schemaVersion'] !=
      hutatsuCommunityCatalogPublishSchemaVersion) {
    _fail('schemaVersion katalog ${ecosystem.name} asing.');
  }
  if (decoded['ecosystem'] != ecosystem.name) {
    _fail('Ekosistem katalog tidak persis file-nya.');
  }
  final generatedAt = _parseGeneratedAt(
    decoded['generatedAt'],
  );
  if (decoded['generatedAt'] !=
      hutatsuCommunityCatalogCanonicalUtc(generatedAt)) {
    _fail(
      'generatedAt katalog ${ecosystem.name} '
      'tidak kanonik.',
    );
  }
  final rawEntries = decoded['entries'];
  if (rawEntries is! List ||
      rawEntries.length >
          hutatsuCommunityCatalogPublishMaxEntries) {
    _fail('Entri katalog ${ecosystem.name} rusak.');
  }
  final seenIds = <String>{};
  final ids = <String>[];
  for (final rawEntry in rawEntries) {
    final entry = _entryMap(
      rawEntry,
      ecosystem: ecosystem,
      generatedAt: generatedAt,
      seenIds: seenIds,
    );
    ids.add(
      (entry['manifest'] as Map<String, Object?>)['id']
          as String,
    );
  }
  final sorted = List<String>.of(ids)..sort();
  for (var i = 0; i < ids.length; i++) {
    if (ids[i] != sorted[i]) {
      _fail(
        'Entri katalog ${ecosystem.name} tidak tersortir.',
      );
    }
  }
  return ids.length;
}
