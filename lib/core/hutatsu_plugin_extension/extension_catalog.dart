/// Katalog deklaratif plugin ekstensi Hutatsu — entry terpin
/// `entrySha256`, prepare dua fase, perencana katalog host.
///
/// Entry adalah dokumen JSON deklaratif (bukan kode): plugin
/// menyatakan kategori/sortir/bahasa katalog situsnya, host yang
/// menyusun rencana permintaan katalog immutable. Nol network, nol
/// eksekusi kode pihak ketiga di modul ini; rencana hanya
/// deskriptor yang nanti dieksekusi jalur fetch tepercaya host
/// sesudah gate runtime yang sama.
///
/// Ikatan kepercayaan berlapis, semua fail-closed:
/// 1. byte entry diverifikasi SHA-256 sendiri terhadap pin
///    `entrySha256` eksplisit (prepare fase install DAN load —
///    entry berubah sesudah install ditolak);
/// 2. entry ketat: field tak dikenal/kredensial/kunci duplikat/
///    BOM/ukuran berlebih ditolak, runtime wajib `declarative`;
/// 3. entry terikat manifest persis: id, version, siteId, nsfw
///    sama; hooks ⊆ capability manifest dan wajib memuat
///    `catalog`; kategori katalog = kategori situs manifest;
/// 4. gate manifest (identitas/Kids/incognito/NSFW/persetujuan/
///    sideload/hash artefak) dievaluasi ulang saat prepare dan
///    konteks profil dievaluasi ulang saat perencanaan — flip
///    gate di tengah membatalkan rencana.
library;

import 'dart:convert';

import '../hutatsu_ext/hutatsu_ext_artifact.dart';
import 'extension_gate.dart';
import 'extension_manifest.dart';
import 'extension_validation.dart';

/// Batas ukuran entry katalog JSON (byte).
const int hutatsuExtPluginCatalogEntryMaxBytes = 64 * 1024;

/// Batas halaman katalog yang boleh direncanakan host.
const int hutatsuExtPluginCatalogMaxPage = 1000;

/// Batas panjang query pencarian katalog (karakter).
const int hutatsuExtPluginCatalogMaxQueryLength = 120;

/// Sortir katalog yang boleh dideklarasikan plugin (enum tertutup;
/// plugin tidak bisa mengarang sortir bebas).
enum HutatsuExtPluginCatalogSort {
  latest,
  popular,
  rating,
  titleAsc,
  titleDesc,
}

/// Alasan penolakan prepare/perencanaan katalog.
enum HutatsuExtPluginCatalogReject {
  entryTooLarge,
  entryHashMalformed,
  entryHashMismatch,
  entryMalformed,
  entryBindingMismatch,
  hookNotDeclared,
  gateDenied,
  categoryNotDeclared,
  sortNotDeclared,
  pageOutOfRange,
  queryNotAllowed,
  queryInvalid,
}

/// Entry katalog deklaratif yang sudah divalidasi ketat dan
/// terikat manifest. Immutable; list tidak bisa dimutasi pemanggil.
class HutatsuExtPluginCatalogEntry {
  HutatsuExtPluginCatalogEntry({
    required this.id,
    required this.version,
    required this.siteId,
    required this.nsfw,
    required List<HutatsuExtPluginCapability> hooks,
    required this.category,
    required List<HutatsuExtPluginCatalogSort> sorts,
    required List<String> languages,
    required this.pageSize,
  })  : hooks = List<HutatsuExtPluginCapability>.unmodifiable(hooks),
        sorts = List<HutatsuExtPluginCatalogSort>.unmodifiable(sorts),
        languages = List<String>.unmodifiable(languages);

  final String id;
  final String version;
  final String siteId;
  final bool nsfw;
  final List<HutatsuExtPluginCapability> hooks;
  final HutatsuExtPluginCategory category;
  final List<HutatsuExtPluginCatalogSort> sorts;
  final List<String> languages;

  /// Item per halaman yang dideklarasikan (1–100).
  final int pageSize;

  bool get supportsSearch =>
      hooks.contains(HutatsuExtPluginCapability.search);
}

/// Hasil prepare: entry siap direncanakan, atau alasan penolakan.
class HutatsuExtPluginCatalogPrepared {
  const HutatsuExtPluginCatalogPrepared._({
    this.entry,
    this.reject,
    this.gateReason,
  });

  final HutatsuExtPluginCatalogEntry? entry;
  final HutatsuExtPluginCatalogReject? reject;

  /// Alasan gate manifest bila [reject] adalah gateDenied.
  final HutatsuExtPluginGateReason? gateReason;

  bool get ok => entry != null;
}

/// Rencana permintaan katalog immutable untuk host. Bukan hasil
/// fetch: host yang mengeksekusi lewat jalur tepercaya dan
/// memvalidasi output seperti registry hook.
class HutatsuExtPluginCatalogPlan {
  const HutatsuExtPluginCatalogPlan({
    required this.pluginId,
    required this.siteId,
    required this.baseUrl,
    required this.capability,
    required this.category,
    required this.sort,
    required this.page,
    required this.pageSize,
    required this.language,
    required this.query,
  });

  final String pluginId;
  final String siteId;

  /// Base URL utama situs manifest (https kanonik terverifikasi).
  final Uri baseUrl;

  /// `catalog` untuk jelajah, `search` bila query diberikan.
  final HutatsuExtPluginCapability capability;
  final HutatsuExtPluginCategory category;
  final HutatsuExtPluginCatalogSort sort;

  /// 1-based, ≤ [hutatsuExtPluginCatalogMaxPage].
  final int page;
  final int pageSize;

  /// Bahasa katalog terpilih dari deklarasi entry.
  final String language;

  /// Query ternormalisasi (trim + spasi tunggal) atau null.
  final String? query;
}

/// Hasil perencanaan: rencana, atau alasan penolakan.
class HutatsuExtPluginCatalogPlanResult {
  const HutatsuExtPluginCatalogPlanResult._({this.plan, this.reject});

  final HutatsuExtPluginCatalogPlan? plan;
  final HutatsuExtPluginCatalogReject? reject;

  bool get ok => plan != null;
}

const Set<String> _entryFields = <String>{
  'schemaVersion',
  'id',
  'version',
  'kind',
  'runtime',
  'hooks',
  'catalog',
};

const Set<String> _catalogFields = <String>{
  'siteId',
  'category',
  'sorts',
  'languages',
  'pageSize',
  'nsfw',
};

final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');
final RegExp _languagePattern = RegExp(r'^[a-z]{2,3}(-[A-Z]{2})?$');

/// Prepare entry katalog dua fase. Panggil saat install DAN saat
/// load dengan byte entry persis + pin [entrySha256] dari index/
/// sideload tepercaya; byte berubah di antara keduanya ditolak.
///
/// Gate manifest dievaluasi mode activate (persetujuan capability
/// + hash artefak wajib) — entry katalog tidak pernah disiapkan
/// untuk plugin yang belum lolos aktivasi.
HutatsuExtPluginCatalogPrepared prepareHutatsuExtPluginCatalog({
  required HutatsuExtPluginManifest manifest,
  required List<int> entryBytes,
  required String entrySha256,
  required HutatsuExtPluginGateContext context,
  required HutatsuExtPluginSource source,
  HutatsuExtPluginConsent? consent,
  List<int>? artifactBytes,
}) {
  try {
    return _prepare(
      manifest: manifest,
      entryBytes: entryBytes,
      entrySha256: entrySha256,
      context: context,
      source: source,
      consent: consent,
      artifactBytes: artifactBytes,
    );
  } catch (_) {
    return const HutatsuExtPluginCatalogPrepared._(
      reject: HutatsuExtPluginCatalogReject.entryMalformed,
    );
  }
}

HutatsuExtPluginCatalogPrepared _prepare({
  required HutatsuExtPluginManifest manifest,
  required List<int> entryBytes,
  required String entrySha256,
  required HutatsuExtPluginGateContext context,
  required HutatsuExtPluginSource source,
  HutatsuExtPluginConsent? consent,
  List<int>? artifactBytes,
}) {
  HutatsuExtPluginCatalogPrepared deny(
    HutatsuExtPluginCatalogReject reject, [
    HutatsuExtPluginGateReason? gateReason,
  ]) =>
      HutatsuExtPluginCatalogPrepared._(reject: reject, gateReason: gateReason);

  if (entryBytes.length > hutatsuExtPluginCatalogEntryMaxBytes) {
    return deny(HutatsuExtPluginCatalogReject.entryTooLarge);
  }
  if (!_sha256Pattern.hasMatch(entrySha256)) {
    return deny(HutatsuExtPluginCatalogReject.entryHashMalformed);
  }
  // BOM ditolak eksplisit: utf8.decode longgar menerimanya dan
  // byte BOM mengubah arti dokumen tanpa mengubah hash pin lain.
  if (entryBytes.length >= 3 &&
      entryBytes[0] == 0xEF &&
      entryBytes[1] == 0xBB &&
      entryBytes[2] == 0xBF) {
    return deny(HutatsuExtPluginCatalogReject.entryMalformed);
  }
  final hashVerdict = verifyHutatsuExtArtifactHash(entryBytes, entrySha256);
  if (hashVerdict != HutatsuExtHashVerdict.match) {
    return deny(HutatsuExtPluginCatalogReject.entryHashMismatch);
  }

  final gate = evaluateHutatsuExtPluginGate(
    HutatsuExtPluginGateRequest(
      mode: HutatsuExtPluginGateMode.activate,
      manifest: manifest,
      context: context,
      source: source,
      consent: consent,
      artifactBytes: artifactBytes,
    ),
  );
  if (!gate.allowed) {
    return deny(HutatsuExtPluginCatalogReject.gateDenied, gate.reason);
  }

  final String text;
  try {
    text = utf8.decode(entryBytes);
  } on FormatException {
    return deny(HutatsuExtPluginCatalogReject.entryMalformed);
  }
  if (hutatsuExtPluginJsonHasDuplicateKeys(text)) {
    return deny(HutatsuExtPluginCatalogReject.entryMalformed);
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    return deny(HutatsuExtPluginCatalogReject.entryMalformed);
  }
  final entry = _parseEntry(decoded);
  if (entry == null) {
    return deny(HutatsuExtPluginCatalogReject.entryMalformed);
  }

  // Ikatan ke manifest persis: entry plugin lain / versi lain /
  // situs lain / flag NSFW berbeda tidak boleh menumpang.
  if (entry.id != manifest.id ||
      entry.version != manifest.version ||
      entry.siteId != manifest.site.siteId ||
      entry.nsfw != manifest.nsfw ||
      entry.category != manifest.site.category) {
    return deny(HutatsuExtPluginCatalogReject.entryBindingMismatch);
  }
  for (final hook in entry.hooks) {
    if (!manifest.hasCapability(hook)) {
      return deny(HutatsuExtPluginCatalogReject.hookNotDeclared);
    }
  }
  if (!entry.hooks.contains(HutatsuExtPluginCapability.catalog)) {
    return deny(HutatsuExtPluginCatalogReject.hookNotDeclared);
  }
  return HutatsuExtPluginCatalogPrepared._(entry: entry);
}

HutatsuExtPluginCatalogEntry? _parseEntry(Object? decoded) {
  if (decoded is! Map<String, Object?>) return null;
  if (!_fieldsExact(decoded, _entryFields)) return null;
  if (decoded['schemaVersion'] != hutatsuExtPluginSchemaVersion) {
    return null;
  }
  if (decoded['kind'] != 'extension') return null;
  if (decoded['runtime'] != 'declarative') return null;
  final id = decoded['id'];
  final version = decoded['version'];
  if (id is! String || !hutatsuExtPluginTextClean(id, maxLength: 80)) {
    return null;
  }
  if (version is! String || !hutatsuExtPluginIsSemver(version)) {
    return null;
  }
  final hooks = _parseHooks(decoded['hooks']);
  if (hooks == null) return null;
  final catalog = decoded['catalog'];
  if (catalog is! Map<String, Object?>) return null;
  if (!_fieldsExact(catalog, _catalogFields)) return null;
  final siteId = catalog['siteId'];
  if (siteId is! String ||
      !hutatsuExtPluginTextClean(siteId, maxLength: 80)) {
    return null;
  }
  final categoryName = catalog['category'];
  final category = _enumByName(HutatsuExtPluginCategory.values, categoryName);
  if (category == null) return null;
  final sorts = _parseSorts(catalog['sorts']);
  if (sorts == null) return null;
  final languages = _parseLanguages(catalog['languages']);
  if (languages == null) return null;
  final pageSize = catalog['pageSize'];
  if (pageSize is! int || pageSize < 1 || pageSize > 100) return null;
  final nsfw = catalog['nsfw'];
  if (nsfw is! bool) return null;
  return HutatsuExtPluginCatalogEntry(
    id: id,
    version: version,
    siteId: siteId,
    nsfw: nsfw,
    hooks: hooks,
    category: category,
    sorts: sorts,
    languages: languages,
    pageSize: pageSize,
  );
}

T? _enumByName<T extends Enum>(List<T> values, Object? name) {
  if (name is! String) return null;
  for (final value in values) {
    if (value.name == name) return value;
  }
  return null;
}

bool _fieldsExact(Map<String, Object?> object, Set<String> allowed) {
  for (final key in object.keys) {
    if (!allowed.contains(key)) return false;
    if (hutatsuExtPluginFieldIsCredential(key)) return false;
  }
  return object.length == allowed.length;
}

List<HutatsuExtPluginCapability>? _parseHooks(Object? value) {
  if (value is! List<Object?> || value.isEmpty || value.length > 6) {
    return null;
  }
  final hooks = <HutatsuExtPluginCapability>[];
  for (final item in value) {
    if (item is! String) return null;
    final hook = _enumByName(HutatsuExtPluginCapability.values, item);
    if (hook == null || hooks.contains(hook)) return null;
    hooks.add(hook);
  }
  return hooks;
}

List<HutatsuExtPluginCatalogSort>? _parseSorts(Object? value) {
  if (value is! List<Object?> || value.isEmpty || value.length > 5) {
    return null;
  }
  final sorts = <HutatsuExtPluginCatalogSort>[];
  for (final item in value) {
    if (item is! String) return null;
    final sort = _enumByName(HutatsuExtPluginCatalogSort.values, item);
    if (sort == null || sorts.contains(sort)) return null;
    sorts.add(sort);
  }
  return sorts;
}

List<String>? _parseLanguages(Object? value) {
  if (value is! List<Object?> || value.isEmpty || value.length > 8) {
    return null;
  }
  final languages = <String>[];
  for (final item in value) {
    if (item is! String || !_languagePattern.hasMatch(item)) return null;
    if (languages.contains(item)) return null;
    languages.add(item);
  }
  return languages;
}

/// Susun rencana katalog dari entry ter-prepare. Konteks profil
/// dievaluasi ULANG di sini: Kids/incognito/identitas belum
/// termuat/NSFW tanpa toggle membatalkan rencana walau prepare
/// tadi lolos (flip gate di tengah tidak menghasilkan rencana).
HutatsuExtPluginCatalogPlanResult planHutatsuExtPluginCatalog({
  required HutatsuExtPluginManifest manifest,
  required HutatsuExtPluginCatalogEntry entry,
  required HutatsuExtPluginGateContext context,
  HutatsuExtPluginCatalogSort? sort,
  String? language,
  int page = 1,
  String? query,
}) {
  HutatsuExtPluginCatalogPlanResult deny(
    HutatsuExtPluginCatalogReject reject,
  ) =>
      HutatsuExtPluginCatalogPlanResult._(reject: reject);

  try {
    if (!context.identityLoaded || context.isKids || context.incognito) {
      return deny(HutatsuExtPluginCatalogReject.gateDenied);
    }
    if (entry.nsfw && !context.adultToggleEnabled) {
      return deny(HutatsuExtPluginCatalogReject.gateDenied);
    }
    // Entry harus tetap terikat manifest yang sama saat
    // perencanaan; entry hasil prepare plugin lain ditolak.
    if (entry.id != manifest.id ||
        entry.version != manifest.version ||
        entry.siteId != manifest.site.siteId ||
        entry.nsfw != manifest.nsfw ||
        entry.category != manifest.site.category ||
        manifest.site.baseUrls.isEmpty) {
      return deny(HutatsuExtPluginCatalogReject.entryBindingMismatch);
    }
    final chosenSort = sort ?? entry.sorts.first;
    if (!entry.sorts.contains(chosenSort)) {
      return deny(HutatsuExtPluginCatalogReject.sortNotDeclared);
    }
    final chosenLanguage = language ?? entry.languages.first;
    if (!entry.languages.contains(chosenLanguage)) {
      return deny(HutatsuExtPluginCatalogReject.categoryNotDeclared);
    }
    if (page < 1 || page > hutatsuExtPluginCatalogMaxPage) {
      return deny(HutatsuExtPluginCatalogReject.pageOutOfRange);
    }
    String? normalizedQuery;
    var capability = HutatsuExtPluginCapability.catalog;
    if (query != null) {
      if (!entry.supportsSearch ||
          !manifest.hasCapability(HutatsuExtPluginCapability.search)) {
        return deny(HutatsuExtPluginCatalogReject.queryNotAllowed);
      }
      normalizedQuery = query.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (normalizedQuery.isEmpty ||
          normalizedQuery.length > hutatsuExtPluginCatalogMaxQueryLength ||
          !hutatsuExtPluginTextClean(
            normalizedQuery,
            maxLength: hutatsuExtPluginCatalogMaxQueryLength,
          )) {
        return deny(HutatsuExtPluginCatalogReject.queryInvalid);
      }
      capability = HutatsuExtPluginCapability.search;
    }
    return HutatsuExtPluginCatalogPlanResult._(
      plan: HutatsuExtPluginCatalogPlan(
        pluginId: manifest.id,
        siteId: manifest.site.siteId,
        baseUrl: manifest.site.baseUrls.first,
        capability: capability,
        category: entry.category,
        sort: chosenSort,
        page: page,
        pageSize: entry.pageSize,
        language: chosenLanguage,
        query: normalizedQuery,
      ),
    );
  } catch (_) {
    return deny(HutatsuExtPluginCatalogReject.entryMalformed);
  }
}
