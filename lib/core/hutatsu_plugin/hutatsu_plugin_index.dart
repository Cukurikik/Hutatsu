/// Parser + validator index plugin, fail-closed pola
/// index hutatsu_ext_a: batas 1 MiB / 512 entri,
/// `generatedAt` ketat berzona waktu dan tidak jauh di
/// masa depan (juga tidak basi), kunci duplikat dan field
/// kredensial ditolak di kedalaman mana pun, id duplikat
/// ditolak, dan setiap entri adalah manifest plugin utuh
/// yang lolos validasi manifest ketat yang sama
/// (termasuk blacklist animeindo.cloud/myanimeku.com).
library;

import 'dart:convert';

import 'hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_strict_json.dart';

enum HutatsuPluginIndexReject {
  tooLarge,
  notJsonObject,
  duplicateKey,
  credentialField,
  unknownField,
  missingField,
  badSchemaVersion,
  badGeneratedAt,
  generatedAtTooFarFuture,
  generatedAtStale,
  emptyPlugins,
  tooManyPlugins,
  badPluginEntry,
  duplicateId,
  duplicateArtifact,
  badManifest,
}

class HutatsuPluginIndex {
  HutatsuPluginIndex({
    required this.generatedAt,
    required List<HutatsuPluginManifest> plugins,
  }) : plugins = List.unmodifiable(plugins);

  final DateTime generatedAt;

  /// Salinan defensif tak bisa diubah: mutasi list asal
  /// sesudah konstruksi tidak mengubah index ini.
  final List<HutatsuPluginManifest> plugins;
}

class HutatsuPluginIndexResult {
  const HutatsuPluginIndexResult.ok(this.index)
      : reject = null,
        manifestReject = null;
  const HutatsuPluginIndexResult.rejected(
    this.reject, {
    this.manifestReject,
  }) : index = null;

  final HutatsuPluginIndex? index;
  final HutatsuPluginIndexReject? reject;

  /// Rincian penolakan manifest bila [reject] adalah
  /// [HutatsuPluginIndexReject.badManifest].
  final HutatsuPluginManifestReject? manifestReject;
  bool get isOk => index != null;
}

const int hutatsuPluginIndexMaxBytes = 1024 * 1024;
const int hutatsuPluginIndexMaxPlugins = 512;
const int hutatsuPluginIndexSchemaVersion = 1;

/// Schema index yang diterima: v1 live lama dan v2 resmi
/// baru (entrySha256 terpin per manifest).
const Set<int> hutatsuPluginIndexSchemaVersions = {1, 2};

/// Freshness index: generatedAt tidak boleh lebih tua
/// dari ini dan tidak boleh lebih dari 24 jam di masa
/// depan, sama dengan index hutatsu_ext_a.
const Duration hutatsuPluginIndexMaxAge = Duration(days: 30);

/// Umur maksimum index bawaan aplikasi (asset di dalam
/// paket bertanda tangan aplikasi): lebih panjang dari
/// index jaringan/cache karena asset hanya segar saat
/// aplikasi diperbarui, dan ia hanya disajikan sebagai
/// pilihan terakhir sesudah origin + cache gagal. Batas
/// masa depan, blacklist, field kredensial, dan validasi
/// manifest tetap sama ketatnya; asset kosong tetap
/// ditolak (tidak ada katalog karangan).
const Duration hutatsuPluginIndexBundledMaxAge =
    Duration(days: 180);
const Duration hutatsuPluginIndexMaxFutureSkew = Duration(hours: 24);

const Set<String> _indexFields = {'schemaVersion', 'generatedAt', 'plugins'};

HutatsuPluginIndexResult hutatsuPluginParseIndex(
  String raw, {
  DateTime? now,

  /// Perpanjangan umur maksimum khusus index bawaan;
  /// nilai di bawah [hutatsuPluginIndexMaxAge] diabaikan
  /// (parameter ini tidak bisa memperketat/melonggarkan
  /// index jaringan atau cache).
  Duration? maxAge,
}) {
  HutatsuPluginIndexResult rejected(HutatsuPluginIndexReject reject) =>
      HutatsuPluginIndexResult.rejected(reject);

  if (raw.length > hutatsuPluginIndexMaxBytes ||
      utf8.encode(raw).length > hutatsuPluginIndexMaxBytes) {
    return rejected(HutatsuPluginIndexReject.tooLarge);
  }
  final keyScan = hutatsuPluginScanJsonKeys(raw);
  if (keyScan == HutatsuPluginJsonKeyScan.duplicate) {
    return rejected(HutatsuPluginIndexReject.duplicateKey);
  }
  if (keyScan == HutatsuPluginJsonKeyScan.malformed) {
    return rejected(HutatsuPluginIndexReject.notJsonObject);
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return rejected(HutatsuPluginIndexReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return rejected(HutatsuPluginIndexReject.notJsonObject);
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return rejected(HutatsuPluginIndexReject.credentialField);
  }
  for (final key in decoded.keys) {
    if (!_indexFields.contains(key)) {
      return rejected(HutatsuPluginIndexReject.unknownField);
    }
  }
  for (final key in _indexFields) {
    if (!decoded.containsKey(key)) {
      return rejected(HutatsuPluginIndexReject.missingField);
    }
  }
  if (decoded['schemaVersion'] is! int ||
      !hutatsuPluginIndexSchemaVersions
          .contains(decoded['schemaVersion'])) {
    return rejected(HutatsuPluginIndexReject.badSchemaVersion);
  }
  final generatedRaw = decoded['generatedAt'];
  if (generatedRaw is! String) {
    return rejected(HutatsuPluginIndexReject.badGeneratedAt);
  }
  final generatedAt = hutatsuPluginParseStrictDateTime(generatedRaw);
  if (generatedAt == null) {
    return rejected(HutatsuPluginIndexReject.badGeneratedAt);
  }
  final reference = now ?? DateTime.now();
  if (generatedAt.isAfter(reference.add(hutatsuPluginIndexMaxFutureSkew))) {
    return rejected(HutatsuPluginIndexReject.generatedAtTooFarFuture);
  }
  // Dijepit dua arah: hanya perpanjangan bawaan,
  // tidak pernah melebihi umur maksimum asset.
  final effectiveMaxAge = maxAge == null
      ? hutatsuPluginIndexMaxAge
      : maxAge < hutatsuPluginIndexMaxAge
      ? hutatsuPluginIndexMaxAge
      : maxAge > hutatsuPluginIndexBundledMaxAge
      ? hutatsuPluginIndexBundledMaxAge
      : maxAge;
  if (generatedAt.isBefore(reference.subtract(effectiveMaxAge))) {
    return rejected(HutatsuPluginIndexReject.generatedAtStale);
  }
  final rawPlugins = decoded['plugins'];
  if (rawPlugins is! List) {
    return rejected(HutatsuPluginIndexReject.badPluginEntry);
  }
  if (rawPlugins.isEmpty) {
    return rejected(HutatsuPluginIndexReject.emptyPlugins);
  }
  if (rawPlugins.length > hutatsuPluginIndexMaxPlugins) {
    return rejected(HutatsuPluginIndexReject.tooManyPlugins);
  }
  final plugins = <HutatsuPluginManifest>[];
  final seenIds = <String>{};
  // Identitas artefak juga unik: dua id berbeda yang
  // menunjuk entry/artefak/hash yang sama adalah
  // penyamaran/confusion (persetujuan untuk satu id
  // terbaca berlaku bagi byte id lain), ditolak.
  final seenEntries = <String>{};
  final seenArtifacts = <String>{};
  final seenHashes = <String>{};
  for (final rawPlugin in rawPlugins) {
    if (rawPlugin is! Map<String, dynamic>) {
      return rejected(HutatsuPluginIndexReject.badPluginEntry);
    }
    final result = hutatsuPluginManifestFromMap(rawPlugin);
    final manifest = result.manifest;
    if (manifest == null) {
      return HutatsuPluginIndexResult.rejected(
        HutatsuPluginIndexReject.badManifest,
        manifestReject: result.reject,
      );
    }
    if (!seenIds.add(manifest.id)) {
      return rejected(HutatsuPluginIndexReject.duplicateId);
    }
    if (!seenEntries.add(manifest.entryUrl) ||
        !seenArtifacts.add(manifest.artifactUrl) ||
        !seenHashes.add(manifest.sha256)) {
      return rejected(HutatsuPluginIndexReject.duplicateArtifact);
    }
    plugins.add(manifest);
  }
  return HutatsuPluginIndexResult.ok(
    HutatsuPluginIndex(
      generatedAt: generatedAt,
      plugins: plugins,
    ),
  );
}

String hutatsuPluginIndexRejectMessage(HutatsuPluginIndexReject reject) {
  return switch (reject) {
    HutatsuPluginIndexReject.tooLarge =>
      'Index plugin terlalu besar, ditolak.',
    HutatsuPluginIndexReject.notJsonObject =>
      'Index plugin bukan objek JSON yang sah, ditolak.',
    HutatsuPluginIndexReject.duplicateKey =>
      'Index plugin memuat kunci duplikat, ditolak.',
    HutatsuPluginIndexReject.credentialField =>
      'Index plugin tidak boleh membawa field kredensial, ditolak.',
    HutatsuPluginIndexReject.unknownField =>
      'Index plugin memuat field tak dikenal, ditolak.',
    HutatsuPluginIndexReject.missingField =>
      'Index plugin kekurangan field wajib, ditolak.',
    HutatsuPluginIndexReject.badSchemaVersion =>
      'Versi skema index plugin tidak didukung, ditolak.',
    HutatsuPluginIndexReject.badGeneratedAt =>
      'Waktu index plugin tidak sah atau tanpa zona waktu, ditolak.',
    HutatsuPluginIndexReject.generatedAtTooFarFuture =>
      'Waktu index plugin terlalu jauh di masa depan, ditolak.',
    HutatsuPluginIndexReject.generatedAtStale =>
      'Index plugin sudah basi, ditolak.',
    HutatsuPluginIndexReject.emptyPlugins =>
      'Index plugin kosong, ditolak.',
    HutatsuPluginIndexReject.tooManyPlugins =>
      'Index plugin memuat terlalu banyak plugin, ditolak.',
    HutatsuPluginIndexReject.badPluginEntry =>
      'Entri index plugin tidak sah, ditolak.',
    HutatsuPluginIndexReject.duplicateId =>
      'Index plugin memuat id duplikat, ditolak.',
    HutatsuPluginIndexReject.duplicateArtifact =>
      'Index plugin memuat entry/artefak/hash duplikat '
          'antar-id, ditolak.',
    HutatsuPluginIndexReject.badManifest =>
      'Manifest plugin di index tidak sah, ditolak.',
  };
}
