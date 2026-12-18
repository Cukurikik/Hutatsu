/// Entry plugin deklaratif yang ketat, fail-closed.
///
/// Entry adalah DOKUMEN DATA, bukan kode: runtime wajib
/// persis `declarative`, field tertutup, kunci duplikat
/// dan field kredensial ditolak di kedalaman mana pun.
/// Runtime lain (dart/js/native/dll.) ditolak — seam
/// eksekusi tidak menjalankan kode pihak ketiga arbitrer.
/// Identitas entry (id/versi/jenis) wajib sama persis
/// manifest dan hooks wajib subset kemampuan manifest;
/// keduanya diperiksa seam eksekusi terhadap manifest
/// yang hash entry-nya sudah terverifikasi.
library;

import 'dart:convert';

import 'cast/hutatsu_plugin_cast.dart';
import 'extension/hutatsu_plugin_extension_catalog.dart';
import 'metadata/hutatsu_plugin_poster.dart';
import 'metadata/hutatsu_plugin_rating.dart';
import 'profile_security/hutatsu_plugin_profile_security.dart';
import 'hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_operations.dart';
import 'hutatsu_plugin_strict_json.dart';

/// Batas ukuran byte entry deklaratif.
const int hutatsuPluginEntryMaxBytes = 1024 * 1024;
const int hutatsuPluginEntrySchemaVersion = 1;
const int hutatsuPluginEntryMaxProvides = 16;
const String hutatsuPluginEntryDeclarativeRuntime = 'declarative';

class HutatsuPluginEntry {
  HutatsuPluginEntry({
    required this.schemaVersion,
    required this.id,
    required this.version,
    required this.kind,
    required List<HutatsuPluginCapability> hooks,
    Map<String, bool> provides = const {},
    Map<HutatsuPluginOperationKind, HutatsuPluginOperationSpec>
        operations = const {},
    this.castProfile,
    this.lockPolicy,
    this.posterProfile,
    this.ratingProfile,
    this.extensionCatalogProfile,
  })  : hooks = List.unmodifiable(hooks),
        provides = Map.unmodifiable(provides),
        operations = Map.unmodifiable(operations);

  final int schemaVersion;
  final String id;
  final String version;
  final HutatsuPluginKind kind;

  /// Kemampuan yang benar-benar dideklarasikan entry;
  /// host hanya boleh memanggil hook di daftar ini.
  final List<HutatsuPluginCapability> hooks;

  /// Deklarasi fitur boolean (mis. poster/rating/lirik);
  /// data saja, tidak pernah dieksekusi.
  final Map<String, bool> provides;

  /// Operasi deklaratif search/detail/episodes (Tahap
  /// 3.1); kosong berarti entry lama tanpa operasi dan
  /// executor menolak operasi apa pun fail-closed.
  final Map<HutatsuPluginOperationKind, HutatsuPluginOperationSpec>
      operations;

  /// Profil target cast deklaratif (kind=cast saja);
  /// null untuk jenis lain. Discovery perangkat nyata
  /// tetap milik host, bukan plugin.
  final HutatsuPluginCastProfile? castProfile;

  /// Kebijakan kunci pengetat deklaratif
  /// (kind=profileSecurity saja); null untuk jenis lain.
  /// Prompt PIN/biometrik tetap milik aplikasi.
  final HutatsuPluginLockPolicy? lockPolicy;

  /// Profil poster/artwork deklaratif (kind=metadata
  /// saja, opsional); null berarti entry metadata lama
  /// tanpa deklarasi artwork dan planner poster menolak
  /// fail-closed.
  final HutatsuPluginPosterProfile? posterProfile;

  /// Profil rating deklaratif (kind=metadata saja,
  /// opsional, boleh bersama profil poster); null
  /// berarti entry metadata tanpa deklarasi rating dan
  /// planner rating menolak fail-closed.
  final HutatsuPluginRatingProfile? ratingProfile;

  /// Profil katalog ekstensi deklaratif (kind=extension
  /// saja, opsional); null berarti entry ekstensi tanpa
  /// deklarasi sumber katalog dan planner katalog
  /// menolak fail-closed.
  final HutatsuPluginExtCatalogProfile? extensionCatalogProfile;
}

enum HutatsuPluginEntryReject {
  tooLarge,
  notUtf8,
  notJsonObject,
  duplicateKey,
  credentialField,
  unknownField,
  missingField,
  badSchemaVersion,
  badId,
  badVersion,
  badKind,
  runtimeNotDeclarative,
  badHooks,
  emptyHooks,
  tooManyHooks,
  duplicateHook,
  unknownHook,
  credentialHook,
  badProvides,
  badOperations,
  badCast,
  badLockPolicy,
  badPoster,
  badRating,
  badExtensionCatalog,
  identityMismatch,
  hookNotInManifest,
}

class HutatsuPluginEntryResult {
  const HutatsuPluginEntryResult.ok(this.entry) : reject = null;
  const HutatsuPluginEntryResult.rejected(this.reject) : entry = null;

  final HutatsuPluginEntry? entry;
  final HutatsuPluginEntryReject? reject;
  bool get isOk => entry != null;
}

const Set<String> _entryFields = {
  'schemaVersion',
  'id',
  'version',
  'kind',
  'runtime',
  'hooks',
  'provides',
  'operations',
  'cast',
  'lockPolicy',
  'poster',
  'rating',
  'extensionCatalog',
};

const Set<String> _requiredEntryFields = {
  'schemaVersion',
  'id',
  'version',
  'kind',
  'runtime',
  'hooks',
};

final RegExp _providesKeyPattern = RegExp(r'^[a-z][a-zA-Z0-9]{0,31}$');

/// Parser entry dari byte mentah yang SUDAH lolos
/// verifikasi hash terhadap `entrySha256` manifest
/// (seam eksekusi menjamin urutan itu; parser ini tidak
/// mengklaim hash apa pun).
HutatsuPluginEntryResult hutatsuPluginParseEntry(List<int> bytes) {
  HutatsuPluginEntryResult rejected(HutatsuPluginEntryReject reject) =>
      HutatsuPluginEntryResult.rejected(reject);

  if (bytes.length > hutatsuPluginEntryMaxBytes) {
    return rejected(HutatsuPluginEntryReject.tooLarge);
  }
  String raw;
  try {
    raw = utf8.decode(bytes);
  } on FormatException {
    return rejected(HutatsuPluginEntryReject.notUtf8);
  }
  final keyScan = hutatsuPluginScanJsonKeys(raw);
  if (keyScan == HutatsuPluginJsonKeyScan.duplicate) {
    return rejected(HutatsuPluginEntryReject.duplicateKey);
  }
  if (keyScan == HutatsuPluginJsonKeyScan.malformed) {
    return rejected(HutatsuPluginEntryReject.notJsonObject);
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return rejected(HutatsuPluginEntryReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return rejected(HutatsuPluginEntryReject.notJsonObject);
  }
  final map = decoded;
  if (hutatsuPluginHasCredentialField(map)) {
    return rejected(HutatsuPluginEntryReject.credentialField);
  }
  for (final key in map.keys) {
    if (!_entryFields.contains(key)) {
      return rejected(HutatsuPluginEntryReject.unknownField);
    }
  }
  for (final key in _requiredEntryFields) {
    if (!map.containsKey(key)) {
      return rejected(HutatsuPluginEntryReject.missingField);
    }
  }
  final schemaVersion = map['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion != hutatsuPluginEntrySchemaVersion) {
    return rejected(HutatsuPluginEntryReject.badSchemaVersion);
  }
  final id = map['id'];
  if (id is! String || !hutatsuPluginIsValidId(id)) {
    return rejected(HutatsuPluginEntryReject.badId);
  }
  final version = map['version'];
  if (version is! String || !hutatsuPluginIsSemver(version)) {
    return rejected(HutatsuPluginEntryReject.badVersion);
  }
  final kindRaw = map['kind'];
  final kind = kindRaw is String ? hutatsuPluginKindFromWire(kindRaw) : null;
  if (kind == null) {
    return rejected(HutatsuPluginEntryReject.badKind);
  }
  // Hanya deklaratif: nilai runtime lain apa pun berarti
  // kode arbitrer, yang seam ini tidak jalankan.
  if (map['runtime'] != hutatsuPluginEntryDeclarativeRuntime) {
    return rejected(HutatsuPluginEntryReject.runtimeNotDeclarative);
  }
  final hooksRaw = map['hooks'];
  if (hooksRaw is! List) {
    return rejected(HutatsuPluginEntryReject.badHooks);
  }
  if (hooksRaw.isEmpty) {
    return rejected(HutatsuPluginEntryReject.emptyHooks);
  }
  if (hooksRaw.length > hutatsuPluginMaxCapabilities) {
    return rejected(HutatsuPluginEntryReject.tooManyHooks);
  }
  final hooks = <HutatsuPluginCapability>[];
  final seenHooks = <HutatsuPluginCapability>{};
  for (final rawHook in hooksRaw) {
    if (rawHook is! String) {
      return rejected(HutatsuPluginEntryReject.badHooks);
    }
    if (hutatsuPluginIsCredentialName(rawHook) ||
        rawHook.toLowerCase().contains('profile')) {
      return rejected(HutatsuPluginEntryReject.credentialHook);
    }
    final hook = hutatsuPluginCapabilityFromWire(rawHook);
    if (hook == null) {
      return rejected(HutatsuPluginEntryReject.unknownHook);
    }
    if (!seenHooks.add(hook)) {
      return rejected(HutatsuPluginEntryReject.duplicateHook);
    }
    hooks.add(hook);
  }
  final provides = <String, bool>{};
  if (map.containsKey('provides')) {
    final providesRaw = map['provides'];
    if (providesRaw is! Map<String, dynamic> ||
        providesRaw.length > hutatsuPluginEntryMaxProvides) {
      return rejected(HutatsuPluginEntryReject.badProvides);
    }
    for (final entry in providesRaw.entries) {
      if (!_providesKeyPattern.hasMatch(entry.key) ||
          hutatsuPluginIsCredentialName(entry.key) ||
          entry.value is! bool) {
        return rejected(HutatsuPluginEntryReject.badProvides);
      }
      provides[entry.key] = entry.value as bool;
    }
  }
  var operations =
      const <HutatsuPluginOperationKind, HutatsuPluginOperationSpec>{};
  if (map.containsKey('operations')) {
    // Operasi katalog/pencarian hanya untuk jenis
    // extension; hook wajibnya diperiksa parser operasi.
    if (kind != HutatsuPluginKind.extension) {
      return rejected(HutatsuPluginEntryReject.badOperations);
    }
    final parsed = hutatsuPluginParseOperations(
      map['operations'],
      hooks,
    );
    if (parsed == null) {
      return rejected(HutatsuPluginEntryReject.badOperations);
    }
    operations = parsed;
  }
  HutatsuPluginCastProfile? castProfile;
  if (map.containsKey('cast')) {
    // Profil cast hanya untuk kind=cast; parser profil
    // mewajibkan hook castProvide terdeklarasi.
    if (kind != HutatsuPluginKind.cast) {
      return rejected(HutatsuPluginEntryReject.badCast);
    }
    castProfile = hutatsuPluginParseCastProfile(map['cast'], hooks);
    if (castProfile == null) {
      return rejected(HutatsuPluginEntryReject.badCast);
    }
  } else if (kind == HutatsuPluginKind.cast) {
    // Plugin cast tanpa profil target tidak punya irisan
    // nyata; tolak fail-closed, bukan rencana kosong.
    return rejected(HutatsuPluginEntryReject.badCast);
  }
  if (kind == HutatsuPluginKind.profileSecurity &&
      (hooks.length != 1 || provides.isNotEmpty)) {
    // Plugin keamanan profil hanya boleh menyatakan
    // kebijakan pengetat: hook ekstra (network/notifikasi
    // dll.) dan provides bebas ditolak supaya tidak ada
    // permukaan phishing prompt kunci dari plugin ini.
    return rejected(HutatsuPluginEntryReject.badLockPolicy);
  }
  HutatsuPluginLockPolicy? lockPolicy;
  if (map.containsKey('lockPolicy')) {
    // Kebijakan kunci hanya untuk kind=profileSecurity;
    // parser kebijakan mewajibkan hook lockPolicyProvide
    // dan hanya menerima pengetatan.
    if (kind != HutatsuPluginKind.profileSecurity) {
      return rejected(HutatsuPluginEntryReject.badLockPolicy);
    }
    lockPolicy = hutatsuPluginParseLockPolicy(map['lockPolicy'], hooks);
    if (lockPolicy == null) {
      return rejected(HutatsuPluginEntryReject.badLockPolicy);
    }
  } else if (kind == HutatsuPluginKind.profileSecurity) {
    // Plugin keamanan profil tanpa kebijakan tidak punya
    // irisan nyata; tolak fail-closed.
    return rejected(HutatsuPluginEntryReject.badLockPolicy);
  }
  HutatsuPluginPosterProfile? posterProfile;
  if (map.containsKey('poster')) {
    // Profil poster hanya untuk kind=metadata; parser
    // profil mewajibkan hook tunggal metadataProvide
    // (hook ekstra network/notifikasi/unduhan ditolak).
    if (kind != HutatsuPluginKind.metadata) {
      return rejected(HutatsuPluginEntryReject.badPoster);
    }
    posterProfile = hutatsuPluginParsePosterProfile(map['poster'], hooks);
    if (posterProfile == null) {
      return rejected(HutatsuPluginEntryReject.badPoster);
    }
  }
  HutatsuPluginRatingProfile? ratingProfile;
  if (map.containsKey('rating')) {
    // Profil rating hanya untuk kind=metadata; parser
    // profil mewajibkan hook tunggal metadataProvide
    // (hook ekstra network/notifikasi/unduhan ditolak).
    if (kind != HutatsuPluginKind.metadata) {
      return rejected(HutatsuPluginEntryReject.badRating);
    }
    ratingProfile = hutatsuPluginParseRatingProfile(map['rating'], hooks);
    if (ratingProfile == null) {
      return rejected(HutatsuPluginEntryReject.badRating);
    }
  }
  HutatsuPluginExtCatalogProfile? extensionCatalogProfile;
  if (map.containsKey('extensionCatalog')) {
    // Profil katalog ekstensi hanya untuk
    // kind=extension; parser profil mewajibkan hook
    // catalogProvide dan menolak hook unduhan/
    // notifikasi/storage.
    if (kind != HutatsuPluginKind.extension) {
      return rejected(
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
    }
    extensionCatalogProfile = hutatsuPluginParseExtCatalogProfile(
      map['extensionCatalog'],
      hooks,
    );
    if (extensionCatalogProfile == null) {
      return rejected(
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
    }
    // Provides tidak boleh menyangkal katalog yang
    // dinyatakan profil (kontradiksi).
    if (provides['extensionCatalog'] == false) {
      return rejected(
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
    }
  } else if (provides['extensionCatalog'] == true) {
    // Klaim provides katalog tanpa profil sumber adalah
    // klaim fitur tanpa deklarasi; tolak fail-closed.
    return rejected(HutatsuPluginEntryReject.badExtensionCatalog);
  }
  if (posterProfile != null || ratingProfile != null) {
    // Provides tidak boleh mengklaim fitur yang tidak
    // dinyatakan profil (jenis artwork poster dan/atau
    // rating), dan tidak boleh menyatakan false untuk
    // fitur yang dinyatakan (kontradiksi).
    final declared = <String>{
      if (posterProfile != null)
        ...posterProfile.declaredKinds
            .map((artworkKind) => artworkKind.wireName),
      if (ratingProfile != null) 'rating',
    };
    for (final provide in provides.entries) {
      if (!declared.contains(provide.key) || !provide.value) {
        // Reject menunjuk profil yang diklaim: kunci
        // jenis artwork ke poster, kunci lain ke rating
        // bila profil rating ada.
        final isArtworkKey =
            hutatsuPluginArtworkKindFromWire(provide.key) != null;
        return rejected(
          posterProfile != null && (isArtworkKey || ratingProfile == null)
              ? HutatsuPluginEntryReject.badPoster
              : HutatsuPluginEntryReject.badRating,
        );
      }
    }
  }
  return HutatsuPluginEntryResult.ok(
    HutatsuPluginEntry(
      schemaVersion: schemaVersion,
      id: id,
      version: version,
      kind: kind,
      hooks: hooks,
      provides: provides,
      operations: operations,
      castProfile: castProfile,
      lockPolicy: lockPolicy,
      posterProfile: posterProfile,
      ratingProfile: ratingProfile,
      extensionCatalogProfile: extensionCatalogProfile,
    ),
  );
}

/// Ikatan identitas entry ke manifest: id, versi, dan
/// jenis wajib sama persis, dan setiap hook wajib subset
/// kemampuan manifest (entry tidak bisa meminta kemampuan
/// yang tidak disetujui di manifest). Null berarti lolos.
HutatsuPluginEntryReject? hutatsuPluginEntryManifestReject(
  HutatsuPluginEntry entry,
  HutatsuPluginManifest manifest,
) {
  if (entry.id != manifest.id ||
      entry.version != manifest.version ||
      entry.kind != manifest.kind) {
    return HutatsuPluginEntryReject.identityMismatch;
  }
  final capabilities = manifest.capabilities.toSet();
  for (final hook in entry.hooks) {
    if (!capabilities.contains(hook)) {
      return HutatsuPluginEntryReject.hookNotInManifest;
    }
  }
  return null;
}

String hutatsuPluginEntryRejectMessage(HutatsuPluginEntryReject reject) {
  return switch (reject) {
    HutatsuPluginEntryReject.tooLarge =>
      'Entry plugin terlalu besar, ditolak.',
    HutatsuPluginEntryReject.notUtf8 =>
      'Entry plugin bukan UTF-8 yang sah, ditolak.',
    HutatsuPluginEntryReject.notJsonObject =>
      'Entry plugin bukan objek JSON yang sah, ditolak.',
    HutatsuPluginEntryReject.duplicateKey =>
      'Entry plugin memuat kunci duplikat, ditolak.',
    HutatsuPluginEntryReject.credentialField =>
      'Plugin tidak boleh membawa field kredensial, ditolak.',
    HutatsuPluginEntryReject.unknownField =>
      'Entry plugin memuat field tak dikenal, ditolak.',
    HutatsuPluginEntryReject.missingField =>
      'Entry plugin kekurangan field wajib, ditolak.',
    HutatsuPluginEntryReject.badSchemaVersion =>
      'Versi skema entry plugin tidak didukung, ditolak.',
    HutatsuPluginEntryReject.badId => 'Id entry plugin tidak sah, ditolak.',
    HutatsuPluginEntryReject.badVersion =>
      'Versi entry plugin bukan semver yang sah, ditolak.',
    HutatsuPluginEntryReject.badKind =>
      'Jenis entry plugin tidak dikenal, ditolak.',
    HutatsuPluginEntryReject.runtimeNotDeclarative =>
      'Runtime plugin bukan deklaratif; kode pihak ketiga '
          'tidak dijalankan, ditolak.',
    HutatsuPluginEntryReject.badHooks =>
      'Daftar hook entry plugin tidak sah, ditolak.',
    HutatsuPluginEntryReject.emptyHooks =>
      'Entry plugin wajib menyatakan minimal satu hook, ditolak.',
    HutatsuPluginEntryReject.tooManyHooks =>
      'Hook entry plugin terlalu banyak, ditolak.',
    HutatsuPluginEntryReject.duplicateHook =>
      'Hook entry plugin duplikat, ditolak.',
    HutatsuPluginEntryReject.unknownHook =>
      'Hook entry plugin tidak dikenal, ditolak.',
    HutatsuPluginEntryReject.credentialHook =>
      'Plugin tidak boleh mengakses kredensial atau profil, ditolak.',
    HutatsuPluginEntryReject.badProvides =>
      'Deklarasi provides entry plugin tidak sah, ditolak.',
    HutatsuPluginEntryReject.badOperations =>
      'Operasi deklaratif entry plugin tidak sah, ditolak.',
    HutatsuPluginEntryReject.badCast =>
      'Profil cast deklaratif entry plugin tidak sah, ditolak.',
    HutatsuPluginEntryReject.badLockPolicy =>
      'Kebijakan kunci deklaratif entry plugin tidak sah, ditolak.',
    HutatsuPluginEntryReject.badPoster =>
      'Profil poster deklaratif entry plugin tidak sah, ditolak.',
    HutatsuPluginEntryReject.badRating =>
      'Profil rating deklaratif entry plugin tidak sah, ditolak.',
    HutatsuPluginEntryReject.badExtensionCatalog =>
      'Profil katalog ekstensi deklaratif entry plugin '
          'tidak sah, ditolak.',
    HutatsuPluginEntryReject.identityMismatch =>
      'Identitas entry plugin tidak sama dengan manifest, ditolak.',
    HutatsuPluginEntryReject.hookNotInManifest =>
      'Hook entry plugin di luar kemampuan manifest, ditolak.',
  };
}
