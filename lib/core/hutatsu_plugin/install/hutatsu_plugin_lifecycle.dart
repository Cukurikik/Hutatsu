/// Siklus hidup ekstensi terkelola tahap 2.3: uninstall
/// bersih, data per-ekstensi terisolasi, ekspor/impor
/// daftar ekstensi.
///
/// Aturan keras:
/// - data hanya bisa dibaca/ditulis ekstensi yang sedang
///   aktif untuk profil pemanggil (status manager
///   `enabled`); namespace diturunkan dari pasangan
///   (pluginId, profileKey) sehingga ekstensi/profil lain
///   tidak bisa menjangkau data tetangga, dan kunci data
///   tidak pernah menjadi jalur berkas;
/// - uninstall bersih hanya menghapus data sesudah record
///   benar-benar terhapus manager; profil Kids tidak bisa
///   menghapus/melihat data ekstensi NSFW, identitas belum
///   termuat tidak menghapus apa pun;
/// - ekspor daftar tidak memuat byte artefak/entry, kunci
///   profil, persetujuan kemampuan, atau kredensial apa
///   pun; entri NSFW hanya ikut bila toggle 18+ menyala;
/// - impor daftar TIDAK PERNAH memasang/mengaktifkan apa
///   pun: hasilnya rencana klasifikasi saja. Entri
///   komunitas/sideload wajib berlabel belum terverifikasi
///   dan tetap butuh unduh/pasang manual pengguna lewat
///   jalur install/sideload biasa; entri resmi per-situs
///   pun hanya rencana, pemasangan otomatis resmi tetap
///   lewat index terverifikasi + consent binding, bukan
///   dari berkas impor;
/// - Kids/incognito/identitas belum termuat fail-closed
///   untuk ekspor, impor, baca, dan tulis data.
///
/// Nol network, nol kredensial, nol kode pihak ketiga.
library;

import 'dart:convert';

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import 'hutatsu_plugin_install_manager.dart';

const int hutatsuPluginDataMaxKeysPerNamespace = 64;
const int hutatsuPluginDataMaxValueBytes = 16 * 1024;
const int hutatsuPluginDataMaxTotalBytes = 1024 * 1024;
const int hutatsuPluginDataMaxNamespaces = 128 * 64;
const int hutatsuPluginDataStateMaxBytes = 2 * 1024 * 1024;
const int hutatsuPluginDataStateSchemaVersion = 1;
const int hutatsuPluginListSchemaVersion = 1;
const int hutatsuPluginListMaxBytes = 256 * 1024;
const int hutatsuPluginListMaxEntries = 128;

final RegExp _dataKeyPattern = RegExp(
  r'^[A-Za-z][A-Za-z0-9._-]{0,63}$',
);

bool hutatsuPluginIsValidDataKey(String key) =>
    _dataKeyPattern.hasMatch(key) &&
    !hutatsuPluginIsCredentialName(key);

/// Kunci penyimpanan opak untuk namespace satu ekstensi
/// pada satu profil. Hash membuat pluginId/profileKey
/// apa pun tidak bisa menjadi traversal jalur atau
/// menabrak namespace lain lewat pemisah buatan.
String hutatsuPluginDataNamespaceKey(
  String pluginId,
  String profileKey,
) {
  final digest = hutatsuPluginSha256Hex(
    utf8.encode('hutatsu-plugin-data\x00$pluginId\x00$profileKey'),
  );
  return 'plugin-data-$digest';
}

enum HutatsuPluginDataDecision {
  ok,
  notInstalled,
  notEnabled,
  blocked,
  invalidKey,
  valueTooLarge,
  capacityExceeded,
}

class HutatsuPluginDataResult {
  const HutatsuPluginDataResult(this.decision, {this.value});

  final HutatsuPluginDataDecision decision;
  final String? value;
  bool get isOk => decision == HutatsuPluginDataDecision.ok;
}

/// Penyimpanan data terisolasi per (ekstensi, profil).
/// Semua akses melewati status manager: hanya ekstensi
/// aktif untuk profil itu, dalam konteks yang tidak
/// terblokir, yang boleh membaca/menulis datanya.
class HutatsuPluginDataStore {
  HutatsuPluginDataStore() : _namespaces = {};

  /// namespaceKey -> (dataKey -> value)
  final Map<String, Map<String, String>> _namespaces;

  /// Indeks namespaceKey -> (pluginId, profileKey) agar
  /// uninstall bisa menghapus semua profil satu ekstensi
  /// tanpa menebak dari hash.
  final Map<String, ({String pluginId, String profileKey})>
  _owners = {};

  int get namespaceCount => _namespaces.length;

  int get totalBytes {
    var total = 0;
    for (final namespace in _namespaces.values) {
      for (final entry in namespace.entries) {
        total += utf8.encode(entry.key).length +
            utf8.encode(entry.value).length;
      }
    }
    return total;
  }

  HutatsuPluginDataDecision _gate(
    HutatsuManagedInstallManager manager,
    HutatsuPluginGateContext context,
    String pluginId,
    String profileKey,
  ) {
    final status = manager.status(context, pluginId, profileKey);
    return switch (status) {
      HutatsuPluginInstallStatus.enabled =>
        HutatsuPluginDataDecision.ok,
      HutatsuPluginInstallStatus.notInstalled =>
        HutatsuPluginDataDecision.notInstalled,
      HutatsuPluginInstallStatus.installedDisabled =>
        HutatsuPluginDataDecision.notEnabled,
      HutatsuPluginInstallStatus.enabledButBlocked =>
        HutatsuPluginDataDecision.blocked,
    };
  }

  HutatsuPluginDataResult read(
    HutatsuManagedInstallManager manager,
    HutatsuPluginGateContext context,
    String pluginId,
    String profileKey,
    String key,
  ) {
    if (!hutatsuPluginIsValidDataKey(key)) {
      return const HutatsuPluginDataResult(
        HutatsuPluginDataDecision.invalidKey,
      );
    }
    final gate = _gate(manager, context, pluginId, profileKey);
    if (gate != HutatsuPluginDataDecision.ok) {
      return HutatsuPluginDataResult(gate);
    }
    final namespace =
        _namespaces[hutatsuPluginDataNamespaceKey(
          pluginId,
          profileKey,
        )];
    return HutatsuPluginDataResult(
      HutatsuPluginDataDecision.ok,
      value: namespace?[key],
    );
  }

  HutatsuPluginDataResult write(
    HutatsuManagedInstallManager manager,
    HutatsuPluginGateContext context,
    String pluginId,
    String profileKey,
    String key,
    String value,
  ) {
    if (!hutatsuPluginIsValidDataKey(key)) {
      return const HutatsuPluginDataResult(
        HutatsuPluginDataDecision.invalidKey,
      );
    }
    final valueBytes = utf8.encode(value).length;
    if (valueBytes > hutatsuPluginDataMaxValueBytes) {
      return const HutatsuPluginDataResult(
        HutatsuPluginDataDecision.valueTooLarge,
      );
    }
    if (_hasForbiddenControl(value)) {
      return const HutatsuPluginDataResult(
        HutatsuPluginDataDecision.invalidKey,
      );
    }
    final gate = _gate(manager, context, pluginId, profileKey);
    if (gate != HutatsuPluginDataDecision.ok) {
      return HutatsuPluginDataResult(gate);
    }
    final namespaceKey = hutatsuPluginDataNamespaceKey(
      pluginId,
      profileKey,
    );
    final existing = _namespaces[namespaceKey];
    if (existing == null &&
        _namespaces.length >= hutatsuPluginDataMaxNamespaces) {
      return const HutatsuPluginDataResult(
        HutatsuPluginDataDecision.capacityExceeded,
      );
    }
    if (existing != null &&
        !existing.containsKey(key) &&
        existing.length >= hutatsuPluginDataMaxKeysPerNamespace) {
      return const HutatsuPluginDataResult(
        HutatsuPluginDataDecision.capacityExceeded,
      );
    }
    final replacedBytes = existing?[key] == null
        ? 0
        : utf8.encode(key).length +
              utf8.encode(existing![key]!).length;
    final addedBytes = utf8.encode(key).length + valueBytes;
    if (totalBytes - replacedBytes + addedBytes >
        hutatsuPluginDataMaxTotalBytes) {
      return const HutatsuPluginDataResult(
        HutatsuPluginDataDecision.capacityExceeded,
      );
    }
    final namespace = _namespaces.putIfAbsent(
      namespaceKey,
      () => <String, String>{},
    );
    _owners[namespaceKey] = (
      pluginId: pluginId,
      profileKey: profileKey,
    );
    namespace[key] = value;
    return const HutatsuPluginDataResult(
      HutatsuPluginDataDecision.ok,
    );
  }

  /// Hapus satu kunci milik sendiri. Arah aman: boleh
  /// walau ekstensi nonaktif, asal identitas termuat dan
  /// record ada (NSFW tersembunyi dari Kids).
  HutatsuPluginDataDecision deleteKey(
    HutatsuManagedInstallManager manager,
    HutatsuPluginGateContext context,
    String pluginId,
    String profileKey,
    String key,
  ) {
    if (!hutatsuPluginIsValidDataKey(key)) {
      return HutatsuPluginDataDecision.invalidKey;
    }
    if (!context.identityLoaded) {
      return HutatsuPluginDataDecision.blocked;
    }
    final record = manager.recordFor(pluginId);
    if (record == null ||
        (context.isKids && record.manifest.nsfw)) {
      return HutatsuPluginDataDecision.notInstalled;
    }
    final namespaceKey = hutatsuPluginDataNamespaceKey(
      pluginId,
      profileKey,
    );
    final namespace = _namespaces[namespaceKey];
    if (namespace == null) return HutatsuPluginDataDecision.ok;
    namespace.remove(key);
    if (namespace.isEmpty) {
      _namespaces.remove(namespaceKey);
      _owners.remove(namespaceKey);
    }
    return HutatsuPluginDataDecision.ok;
  }

  /// Hapus seluruh data satu ekstensi di semua profil.
  /// Hanya dipanggil sesudah uninstall record berhasil
  /// atau untuk yatim yang record-nya sudah tidak ada;
  /// mengembalikan jumlah namespace yang dibersihkan.
  int purgePlugin(String pluginId) {
    final doomed = [
      for (final entry in _owners.entries)
        if (entry.value.pluginId == pluginId) entry.key,
    ];
    for (final namespaceKey in doomed) {
      _namespaces.remove(namespaceKey);
      _owners.remove(namespaceKey);
    }
    return doomed.length;
  }

  /// Bersihkan data yatim: namespace yang ekstensinya
  /// tidak lagi terpasang. Butuh identitas termuat;
  /// Kids/incognito tidak memicu pembersihan (fail-closed,
  /// tidak ada penghapusan atas nama profil terbatas).
  int? purgeOrphans(
    HutatsuManagedInstallManager manager,
    HutatsuPluginGateContext context,
  ) {
    if (!context.identityLoaded ||
        context.isKids ||
        context.isIncognito) {
      return null;
    }
    final installed = {
      for (final record in manager.records) record.pluginId,
    };
    final orphanIds = {
      for (final owner in _owners.values)
        if (!installed.contains(owner.pluginId)) owner.pluginId,
    };
    var purged = 0;
    for (final pluginId in orphanIds) {
      purged += purgePlugin(pluginId);
    }
    return purged;
  }

  bool hasDataFor(String pluginId) =>
      _owners.values.any((owner) => owner.pluginId == pluginId);

  /// Serialisasi device-local ketat (di luar backup).
  String? encodeState() {
    final namespaces = <Map<String, Object?>>[];
    final keys = _namespaces.keys.toList()..sort();
    for (final namespaceKey in keys) {
      final owner = _owners[namespaceKey];
      if (owner == null) return null;
      final entries = _namespaces[namespaceKey]!;
      final dataKeys = entries.keys.toList()..sort();
      namespaces.add(<String, Object?>{
        'pluginId': owner.pluginId,
        'profile': owner.profileKey,
        'entries': [
          for (final key in dataKeys)
            <String, Object?>{'name': key, 'value': entries[key]},
        ],
      });
    }
    final raw = jsonEncode(<String, Object?>{
      'schemaVersion': hutatsuPluginDataStateSchemaVersion,
      'namespaces': namespaces,
    });
    if (utf8.encode(raw).length >
        hutatsuPluginDataStateMaxBytes) {
      return null;
    }
    return raw;
  }

  /// Parse state ketat: dokumen rusak apa pun = null,
  /// tidak pernah setengah dimuat. Namespace wajib cocok
  /// hash turunannya dan tidak boleh ganda.
  static HutatsuPluginDataStore? decodeState(String raw) {
    if (raw.length > hutatsuPluginDataStateMaxBytes ||
        utf8.encode(raw).length >
            hutatsuPluginDataStateMaxBytes) {
      return null;
    }
    if (hutatsuPluginScanJsonKeys(raw) !=
        HutatsuPluginJsonKeyScan.ok) {
      return null;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic> ||
        hutatsuPluginHasCredentialField(decoded)) {
      return null;
    }
    if (decoded.keys.length != 2 ||
        decoded['schemaVersion'] !=
            hutatsuPluginDataStateSchemaVersion) {
      return null;
    }
    final namespacesRaw = decoded['namespaces'];
    if (namespacesRaw is! List ||
        namespacesRaw.length >
            hutatsuPluginDataMaxNamespaces) {
      return null;
    }
    final store = HutatsuPluginDataStore();
    var total = 0;
    for (final rawNamespace in namespacesRaw) {
      if (rawNamespace is! Map<String, dynamic> ||
          rawNamespace.keys.length != 3) {
        return null;
      }
      final pluginId = rawNamespace['pluginId'];
      final profileKey = rawNamespace['profile'];
      final entriesRaw = rawNamespace['entries'];
      if (pluginId is! String ||
          pluginId.isEmpty ||
          pluginId.length > 128 ||
          profileKey is! String ||
          !hutatsuPluginIsValidProfileKey(profileKey) ||
          entriesRaw is! List ||
          entriesRaw.isEmpty ||
          entriesRaw.length >
              hutatsuPluginDataMaxKeysPerNamespace) {
        return null;
      }
      final namespaceKey = hutatsuPluginDataNamespaceKey(
        pluginId,
        profileKey,
      );
      if (store._namespaces.containsKey(namespaceKey)) {
        return null;
      }
      final entries = <String, String>{};
      for (final rawEntry in entriesRaw) {
        if (rawEntry is! Map<String, dynamic> ||
            rawEntry.keys.length != 2) {
          return null;
        }
        final key = rawEntry['name'];
        final value = rawEntry['value'];
        if (key is! String ||
            !hutatsuPluginIsValidDataKey(key) ||
            value is! String ||
            utf8.encode(value).length >
                hutatsuPluginDataMaxValueBytes ||
            _hasForbiddenControl(value) ||
            entries.containsKey(key)) {
          return null;
        }
        total += utf8.encode(key).length +
            utf8.encode(value).length;
        if (total > hutatsuPluginDataMaxTotalBytes) {
          return null;
        }
        entries[key] = value;
      }
      store._namespaces[namespaceKey] = entries;
      store._owners[namespaceKey] = (
        pluginId: pluginId,
        profileKey: profileKey,
      );
    }
    return store;
  }

  static bool _hasForbiddenControl(String value) {
    for (final unit in value.codeUnits) {
      if (unit < 0x20 && unit != 0x09 && unit != 0x0A) {
        return true;
      }
      if (unit == 0x7F ||
          (unit >= 0x202A && unit <= 0x202E) ||
          (unit >= 0x2066 && unit <= 0x2069) ||
          unit == 0x200B ||
          unit == 0xFEFF) {
        return true;
      }
    }
    return false;
  }
}

enum HutatsuPluginCleanUninstallDecision {
  uninstalledClean,
  notInstalled,
  identityNotLoaded,
  hiddenForKids,
}

class HutatsuPluginCleanUninstallResult {
  const HutatsuPluginCleanUninstallResult(
    this.decision, {
    this.purgedNamespaces = 0,
  });

  final HutatsuPluginCleanUninstallDecision decision;
  final int purgedNamespaces;
  bool get isClean =>
      decision ==
      HutatsuPluginCleanUninstallDecision.uninstalledClean;
}

/// Uninstall bersih: record dihapus manager dulu; data
/// semua profil hanya dibersihkan bila record benar-benar
/// terhapus. Gagal/hidden = data tidak disentuh.
HutatsuPluginCleanUninstallResult hutatsuPluginUninstallClean(
  HutatsuManagedInstallManager manager,
  HutatsuPluginDataStore dataStore,
  HutatsuPluginGateContext context,
  String pluginId,
) {
  final decision = manager.uninstall(context, pluginId);
  return switch (decision) {
    HutatsuPluginUninstallDecision.uninstalled =>
      HutatsuPluginCleanUninstallResult(
        HutatsuPluginCleanUninstallDecision.uninstalledClean,
        purgedNamespaces: dataStore.purgePlugin(pluginId),
      ),
    HutatsuPluginUninstallDecision.notInstalled =>
      const HutatsuPluginCleanUninstallResult(
        HutatsuPluginCleanUninstallDecision.notInstalled,
      ),
    HutatsuPluginUninstallDecision.identityNotLoaded =>
      const HutatsuPluginCleanUninstallResult(
        HutatsuPluginCleanUninstallDecision.identityNotLoaded,
      ),
    HutatsuPluginUninstallDecision.hiddenForKids =>
      const HutatsuPluginCleanUninstallResult(
        HutatsuPluginCleanUninstallDecision.hiddenForKids,
      ),
  };
}

enum HutatsuPluginListExportDecision {
  exported,
  identityNotLoaded,
  kidsProfile,
  incognito,
}

class HutatsuPluginListExportResult {
  const HutatsuPluginListExportResult(
    this.decision, {
    this.document,
    this.entryCount = 0,
    this.excludedNsfwCount = 0,
    this.excludedInvalidCount = 0,
  });

  final HutatsuPluginListExportDecision decision;
  final String? document;
  final int entryCount;

  /// Entri NSFW yang sengaja tidak ikut karena toggle
  /// 18+ mati; dilaporkan jujur, bukan hilang diam-diam.
  final int excludedNsfwCount;
  final int excludedInvalidCount;
  bool get isExported =>
      decision == HutatsuPluginListExportDecision.exported;
}

/// Ekspor daftar ekstensi terpasang. Tanpa byte, tanpa
/// kunci profil, tanpa persetujuan, tanpa kredensial.
/// Komunitas/sideload selalu berlabel belum terverifikasi.
HutatsuPluginListExportResult hutatsuPluginExportList(
  HutatsuManagedInstallManager manager,
  HutatsuPluginGateContext context,
) {
  if (!context.identityLoaded) {
    return const HutatsuPluginListExportResult(
      HutatsuPluginListExportDecision.identityNotLoaded,
    );
  }
  if (context.isKids) {
    return const HutatsuPluginListExportResult(
      HutatsuPluginListExportDecision.kidsProfile,
    );
  }
  if (context.isIncognito) {
    return const HutatsuPluginListExportResult(
      HutatsuPluginListExportDecision.incognito,
    );
  }
  final entries = <Map<String, Object?>>[];
  var excludedNsfw = 0;
  var excludedInvalid = 0;
  final records = [...manager.records]
    ..sort((a, b) => a.pluginId.compareTo(b.pluginId));
  for (final record in records) {
    final manifest = record.manifest;
    if (hutatsuPluginValidateManifestStructure(manifest) !=
            null ||
        !hutatsuPluginIsSha256(record.entrySha256)) {
      excludedInvalid++;
      continue;
    }
    if (manifest.nsfw && !context.adultToggle18) {
      excludedNsfw++;
      continue;
    }
    entries.add(<String, Object?>{
      'manifest': <String, Object?>{
        'schemaVersion': manifest.schemaVersion,
        'id': manifest.id,
        'name': manifest.name,
        'version': manifest.version,
        'kind': manifest.kind.name,
        'capabilities': [
          for (final c in manifest.capabilities) c.wireName,
        ],
        'entry': manifest.entryUrl,
        'artifact': manifest.artifactUrl,
        'sha256': manifest.sha256,
        'entrySha256': manifest.entrySha256,
        'nsfw': manifest.nsfw,
        'minAppVersion': manifest.minAppVersion,
        if (manifest.author != null) 'author': manifest.author,
        if (manifest.homepageUrl != null)
          'homepage': manifest.homepageUrl,
      },
      'source': record.source.name,
      'entrySha256': record.entrySha256,
      'unverified':
          record.source != HutatsuPluginSource.officialIndex,
    });
  }
  final document = jsonEncode(<String, Object?>{
    'schemaVersion': hutatsuPluginListSchemaVersion,
    'kind': 'hutatsu-extension-list',
    'entries': entries,
  });
  return HutatsuPluginListExportResult(
    HutatsuPluginListExportDecision.exported,
    document: document,
    entryCount: entries.length,
    excludedNsfwCount: excludedNsfw,
    excludedInvalidCount: excludedInvalid,
  );
}

enum HutatsuPluginListImportEntryDecision {
  /// Sudah terpasang versi+hash sama persis.
  alreadyInstalledSame,

  /// Terpasang versi/hash beda: jalur update 2.2/manual,
  /// impor tidak menimpa.
  alreadyInstalledDifferent,

  /// Belum terpasang resmi: hanya rencana; pasang lewat
  /// index resmi terverifikasi + consent, bukan impor.
  requiresOfficialInstall,

  /// Belum terpasang komunitas: pengguna unduh/pasang
  /// sendiri, label belum terverifikasi.
  requiresManualInstallUnverified,

  /// Sideload: wajib jalur sideload penuh.
  requiresSideloadFlow,

  /// NSFW tanpa toggle 18+: terblokir.
  blockedNsfw,
}

class HutatsuPluginListImportEntry {
  const HutatsuPluginListImportEntry({
    required this.manifest,
    required this.source,
    required this.entrySha256,
    required this.unverified,
    required this.decision,
  });

  final HutatsuPluginManifest manifest;
  final HutatsuPluginSource source;
  final String entrySha256;

  /// True untuk semua non-resmi; UI wajib menampilkan
  /// label belum terverifikasi.
  final bool unverified;
  final HutatsuPluginListImportEntryDecision decision;
}

enum HutatsuPluginListImportDecision {
  planned,
  identityNotLoaded,
  kidsProfile,
  incognito,
  documentInvalid,
}

class HutatsuPluginListImportResult {
  const HutatsuPluginListImportResult(
    this.decision, {
    this.entries = const [],
  });

  final HutatsuPluginListImportDecision decision;

  /// Rencana saja: tidak ada entri yang terpasang atau
  /// aktif sebagai akibat impor.
  final List<HutatsuPluginListImportEntry> entries;
  bool get isPlanned =>
      decision == HutatsuPluginListImportDecision.planned;
}

/// Impor daftar ekstensi sebagai rencana klasifikasi.
/// Dokumen ketat: field tertutup, kunci ganda/kredensial
/// ditolak, manifest kanonik persis hasil parser, label
/// belum terverifikasi wajib konsisten dengan sumber,
/// id ganda ditolak. Tidak memasang apa pun.
HutatsuPluginListImportResult hutatsuPluginImportList(
  HutatsuManagedInstallManager manager,
  HutatsuPluginGateContext context,
  String raw,
) {
  HutatsuPluginListImportResult reject(
    HutatsuPluginListImportDecision decision,
  ) => HutatsuPluginListImportResult(decision);
  if (!context.identityLoaded) {
    return reject(
      HutatsuPluginListImportDecision.identityNotLoaded,
    );
  }
  if (context.isKids) {
    return reject(HutatsuPluginListImportDecision.kidsProfile);
  }
  if (context.isIncognito) {
    return reject(HutatsuPluginListImportDecision.incognito);
  }
  final invalid = reject(
    HutatsuPluginListImportDecision.documentInvalid,
  );
  if (raw.length > hutatsuPluginListMaxBytes ||
      utf8.encode(raw).length > hutatsuPluginListMaxBytes) {
    return invalid;
  }
  if (hutatsuPluginScanJsonKeys(raw) !=
      HutatsuPluginJsonKeyScan.ok) {
    return invalid;
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return invalid;
  }
  if (decoded is! Map<String, dynamic> ||
      hutatsuPluginHasCredentialField(decoded)) {
    return invalid;
  }
  if (decoded.keys.length != 3 ||
      decoded['schemaVersion'] !=
          hutatsuPluginListSchemaVersion ||
      decoded['kind'] != 'hutatsu-extension-list') {
    return invalid;
  }
  final entriesRaw = decoded['entries'];
  if (entriesRaw is! List ||
      entriesRaw.length > hutatsuPluginListMaxEntries) {
    return invalid;
  }
  final entries = <HutatsuPluginListImportEntry>[];
  final seenIds = <String>{};
  for (final rawEntry in entriesRaw) {
    if (rawEntry is! Map<String, dynamic> ||
        rawEntry.keys.length != 4) {
      return invalid;
    }
    final manifestRaw = rawEntry['manifest'];
    if (manifestRaw is! Map<String, dynamic>) return invalid;
    final manifest =
        hutatsuPluginManifestFromMap(manifestRaw).manifest;
    if (manifest == null ||
        manifest.entryUrl != manifestRaw['entry'] ||
        manifest.artifactUrl != manifestRaw['artifact'] ||
        manifest.homepageUrl != manifestRaw['homepage']) {
      return invalid;
    }
    if (!seenIds.add(manifest.id)) return invalid;
    HutatsuPluginSource? source;
    for (final candidate in HutatsuPluginSource.values) {
      if (candidate.name == rawEntry['source']) {
        source = candidate;
      }
    }
    final entrySha256 = rawEntry['entrySha256'];
    final unverified = rawEntry['unverified'];
    if (source == null ||
        entrySha256 is! String ||
        !hutatsuPluginIsSha256(entrySha256) ||
        unverified is! bool) {
      return invalid;
    }
    // Label wajib konsisten: hanya resmi yang terverifikasi.
    final expectedUnverified =
        source != HutatsuPluginSource.officialIndex;
    if (unverified != expectedUnverified) return invalid;

    final installed = manager.recordFor(manifest.id);
    final HutatsuPluginListImportEntryDecision decision;
    if (manifest.nsfw && !context.adultToggle18) {
      decision = HutatsuPluginListImportEntryDecision.blockedNsfw;
    } else if (installed != null) {
      final same =
          installed.manifest.version == manifest.version &&
          installed.manifest.sha256 == manifest.sha256 &&
          installed.entrySha256 == entrySha256 &&
          installed.source == source;
      decision = same
          ? HutatsuPluginListImportEntryDecision
                .alreadyInstalledSame
          : HutatsuPluginListImportEntryDecision
                .alreadyInstalledDifferent;
    } else if (source == HutatsuPluginSource.manualSideload) {
      decision = HutatsuPluginListImportEntryDecision
          .requiresSideloadFlow;
    } else if (unverified) {
      decision = HutatsuPluginListImportEntryDecision
          .requiresManualInstallUnverified;
    } else {
      decision = HutatsuPluginListImportEntryDecision
          .requiresOfficialInstall;
    }
    entries.add(
      HutatsuPluginListImportEntry(
        manifest: manifest,
        source: source,
        entrySha256: entrySha256,
        unverified: unverified,
        decision: decision,
      ),
    );
  }
  return HutatsuPluginListImportResult(
    HutatsuPluginListImportDecision.planned,
    entries: List<HutatsuPluginListImportEntry>.unmodifiable(
      entries,
    ),
  );
}
