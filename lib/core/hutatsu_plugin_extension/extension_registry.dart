/// Registry + kontrak hook plugin ekstensi situs.
///
/// Hook adalah callback Dart dalam proses dari pemanggil tepercaya:
/// modul ini TIDAK mengunduh, TIDAK menjalankan kode pihak ketiga,
/// dan TIDAK melakukan network. Yang dijaga di sini:
///
/// * terpasang != aktif — install hanya mencatat, dispatch hanya
///   untuk plugin aktif sesudah gate activate/sideload lolos;
/// * maks 32 plugin, id duplikat ditolak, prioritas -100..100,
///   timeout hook <= 2 detik;
/// * input hook minimal: tanpa kredensial/profil/riwayat; query
///   pencarian hanya diteruskan sesudah gate runtime lolos
///   (Kids/incognito memblokir sebelum hook dipanggil);
/// * output hook divalidasi ketat fail-closed: judul bersih, URL
///   https kanonik se-host situs (sumber/subtitle boleh host embed
///   terdeklarasi), cap jumlah/panjang, item nsfw disaring saat
///   toggle 18+ mati, duplikat URL menolak seluruh hasil plugin itu;
/// * determinisme: prioritas tertinggi dulu, lalu id menaik; hasil
///   sah pertama menang utuh; error/timeout/output tidak sah
///   terisolasi per plugin dan dicatat sebagai diagnostik jenis
///   saja (tanpa isi error/query/URL).
library;

import 'dart:async';

import 'extension_gate.dart';
import 'extension_manifest.dart';
import 'extension_validation.dart';

/// Batas jumlah plugin terpasang.
const int hutatsuExtPluginRegistryMaxPlugins = 32;

/// Rentang prioritas.
const int hutatsuExtPluginMinPriority = -100;
const int hutatsuExtPluginMaxPriority = 100;

/// Timeout hook maksimum.
const Duration hutatsuExtPluginMaxHookTimeout = Duration(seconds: 2);

/// Cap output hook.
const int hutatsuExtPluginMaxItems = 100;
const int hutatsuExtPluginMaxEpisodes = 500;
const int hutatsuExtPluginMaxSources = 32;
const int hutatsuExtPluginMaxSubtitles = 32;
const int hutatsuExtPluginMaxQueryLength = 120;
const int hutatsuExtPluginMaxPage = 1000;

/// Input katalog: hanya nomor halaman.
class HutatsuExtPluginCatalogInput {
  const HutatsuExtPluginCatalogInput({required this.page});
  final int page;
}

/// Input pencarian: query pengguna + halaman. Query hanya sampai
/// ke hook sesudah gate runtime lolos.
class HutatsuExtPluginSearchInput {
  const HutatsuExtPluginSearchInput({required this.query, required this.page});
  final String query;
  final int page;
}

/// Input detail/episode/sumber/subtitle: URL target se-host situs.
class HutatsuExtPluginUrlInput {
  const HutatsuExtPluginUrlInput({required this.url});
  final Uri url;
}

/// Satu item katalog/pencarian dari hook.
class HutatsuExtPluginItem {
  const HutatsuExtPluginItem({
    required this.title,
    required this.url,
    this.coverUrl,
    this.nsfw = false,
    this.year,
  });

  final String title;
  final Uri url;
  final Uri? coverUrl;
  final bool nsfw;
  final int? year;
}

/// Detail konten dari hook.
class HutatsuExtPluginDetail {
  const HutatsuExtPluginDetail({
    required this.title,
    required this.url,
    this.coverUrl,
    this.description,
    this.genres = const <String>[],
    this.nsfw = false,
    this.year,
  });

  final String title;
  final Uri url;
  final Uri? coverUrl;
  final String? description;
  final List<String> genres;
  final bool nsfw;
  final int? year;
}

/// Satu episode dari hook.
class HutatsuExtPluginEpisode {
  const HutatsuExtPluginEpisode({
    required this.title,
    required this.url,
    this.number,
    this.nsfw = false,
  });

  final String title;
  final Uri url;
  final int? number;
  final bool nsfw;
}

/// Jenis sumber putar.
enum HutatsuExtPluginSourceKind { embed, directHls, directStream }

/// Satu sumber putar dari hook.
class HutatsuExtPluginSourceItem {
  const HutatsuExtPluginSourceItem({
    required this.label,
    required this.url,
    required this.kind,
    this.nsfw = false,
  });

  final String label;
  final Uri url;
  final HutatsuExtPluginSourceKind kind;
  final bool nsfw;
}

/// Satu subtitle dari hook.
class HutatsuExtPluginSubtitle {
  const HutatsuExtPluginSubtitle({
    required this.label,
    required this.language,
    required this.url,
  });

  final String label;
  final String language;
  final Uri url;
}

typedef HutatsuExtPluginCatalogHook = FutureOr<List<HutatsuExtPluginItem>>
    Function(HutatsuExtPluginCatalogInput input);
typedef HutatsuExtPluginSearchHook = FutureOr<List<HutatsuExtPluginItem>>
    Function(HutatsuExtPluginSearchInput input);
typedef HutatsuExtPluginDetailHook = FutureOr<HutatsuExtPluginDetail?>
    Function(HutatsuExtPluginUrlInput input);
typedef HutatsuExtPluginEpisodesHook = FutureOr<List<HutatsuExtPluginEpisode>>
    Function(HutatsuExtPluginUrlInput input);
typedef HutatsuExtPluginSourcesHook
    = FutureOr<List<HutatsuExtPluginSourceItem>> Function(
        HutatsuExtPluginUrlInput input);
typedef HutatsuExtPluginSubtitlesHook
    = FutureOr<List<HutatsuExtPluginSubtitle>> Function(
        HutatsuExtPluginUrlInput input);

/// Kumpulan hook satu plugin. Hook hanya boleh ada untuk capability
/// yang dideklarasikan manifest, dan wajib ada untuk semuanya.
class HutatsuExtPluginHooks {
  const HutatsuExtPluginHooks({
    this.catalog,
    this.search,
    this.detail,
    this.episodes,
    this.sources,
    this.subtitles,
  });

  final HutatsuExtPluginCatalogHook? catalog;
  final HutatsuExtPluginSearchHook? search;
  final HutatsuExtPluginDetailHook? detail;
  final HutatsuExtPluginEpisodesHook? episodes;
  final HutatsuExtPluginSourcesHook? sources;
  final HutatsuExtPluginSubtitlesHook? subtitles;

  bool has(HutatsuExtPluginCapability capability) => switch (capability) {
        HutatsuExtPluginCapability.catalog => catalog != null,
        HutatsuExtPluginCapability.search => search != null,
        HutatsuExtPluginCapability.detail => detail != null,
        HutatsuExtPluginCapability.episodes => episodes != null,
        HutatsuExtPluginCapability.sources => sources != null,
        HutatsuExtPluginCapability.subtitles => subtitles != null,
      };

  /// True bila hook persis cocok capability manifest: tidak kurang,
  /// tidak lebih.
  bool matchesManifest(HutatsuExtPluginManifest manifest) {
    for (final capability in HutatsuExtPluginCapability.values) {
      if (has(capability) != manifest.hasCapability(capability)) {
        return false;
      }
    }
    return true;
  }
}

/// Jenis diagnostik dispatch — jenis saja, tanpa isi sensitif.
enum HutatsuExtPluginDiagnosticKind {
  gateBlocked,
  siteMismatch,
  invalidOutput,
  hookError,
  hookTimeout,
  notActive,
}

/// Satu diagnostik dispatch.
class HutatsuExtPluginDiagnostic {
  const HutatsuExtPluginDiagnostic(this.pluginId, this.kind);
  final String pluginId;
  final HutatsuExtPluginDiagnosticKind kind;
}

/// Hasil dispatch: nilai sah pertama yang menang, atau null.
class HutatsuExtPluginDispatchResult<T> {
  const HutatsuExtPluginDispatchResult({
    required this.pluginId,
    required this.value,
    required this.diagnostics,
  });

  /// Plugin pemenang; null bila tidak ada hasil sah.
  final String? pluginId;

  /// Nilai tervalidasi (item nsfw sudah disaring bila perlu).
  final T? value;

  final List<HutatsuExtPluginDiagnostic> diagnostics;

  bool get hasValue => pluginId != null;
}

/// Alasan operasi registry ditolak.
enum HutatsuExtPluginRegistryReject {
  gateDenied,
  duplicateId,
  registryFull,
  badPriority,
  badTimeout,
  hooksMismatch,
  notInstalled,
  alreadyActive,
}

/// Hasil operasi registry.
class HutatsuExtPluginRegistryResult {
  const HutatsuExtPluginRegistryResult({
    required this.ok,
    this.reject,
    this.gateDecision,
  });

  final bool ok;
  final HutatsuExtPluginRegistryReject? reject;
  final HutatsuExtPluginGateDecision? gateDecision;
}

class _Entry {
  _Entry({
    required this.manifest,
    required this.hooks,
    required this.priority,
    required this.timeout,
    required this.source,
  });

  final HutatsuExtPluginManifest manifest;
  final HutatsuExtPluginHooks hooks;
  final int priority;
  final Duration timeout;
  final HutatsuExtPluginSource source;
  bool active = false;
  HutatsuExtPluginConsent? consent;

  /// Naik tiap activate/deactivate: hasil dispatch dari generasi
  /// lama batal walau entry yang sama diaktifkan lagi di tengah
  /// dispatch (deactivate+reactivate tidak menghidupkan hasil lama).
  int generation = 0;
}

/// Salin list dengan cap SELAMA iterasi: list kustom yang
/// `length`-nya berbohong (1) tapi iteratornya 150 tidak bisa
/// melewati cap, dan iterator tak berujung berhenti di cap+1.
/// Kelebihan dipertahankan satu elemen agar validator menolaknya
/// sebagai terlalu banyak, bukan diam-diam dipotong jadi sah.
List<T> _cappedSnapshot<T>(List<T> source, int cap) {
  final result = <T>[];
  for (final element in source) {
    result.add(element);
    if (result.length > cap) break;
  }
  return List<T>.unmodifiable(result);
}

/// Snapshot URI: string dibaca SEKALI lalu di-parse ulang dan
/// wajib roundtrip persis, jadi objek Uri subclass/implements
/// yang host/toString-nya berubah sesudah validasi (mis. baseUrl
/// mengaku film.example saat install lalu berbalik evil.example
/// sesudah activate) tidak pernah disimpan/diteruskan: yang
/// dipakai selalu Uri polos hasil parse string pertama itu.
/// Null bila string tidak roundtrip persis (bentuk non-kanonik
/// yang dinormalisasi Uri, atau toString bukan URL sah).
Uri? _snapshotUri(Uri url) {
  final text = url.toString();
  final parsed = Uri.tryParse(text);
  if (parsed == null || parsed.toString() != text) return null;
  return parsed;
}

/// Snapshot manifest dengan list tak termutasi: registry tidak
/// menyimpan referensi list pemanggil, jadi hook/pemanggil yang
/// memutasi list aslinya (baseUrls/embedHosts/capabilities)
/// sesudah install tidak bisa memperluas kepercayaan. Tiap field
/// dibaca SEKALI (subclass getter berubah tidak ikut), list
/// disalin dengan cap iterasi (baseUrls maks 4, embedHosts maks 8,
/// capabilities maks 6 menurut validator manifest).
///
/// Tiap Uri manifest (baseUrls, entryUrl, artifactUrl) di-
/// snapshot lewat [_snapshotUri]: objek Uri jahat yang host-nya
/// berbalik sesudah activate tidak bisa memperluas host situs
/// yang dipercaya, dan sidik jari/consent terikat string yang
/// sama persis dengan yang divalidasi gate. Null bila ada Uri
/// yang tidak roundtrip persis: install/sideload menolaknya.
HutatsuExtPluginManifest? _snapshotManifest(
  HutatsuExtPluginManifest manifest,
) {
  final site = manifest.site;
  final siteId = site.siteId;
  final rawBaseUrls = _cappedSnapshot<Uri>(site.baseUrls, 4);
  final baseUrls = <Uri>[];
  for (final rawBaseUrl in rawBaseUrls) {
    final baseUrl = _snapshotUri(rawBaseUrl);
    if (baseUrl == null) return null;
    baseUrls.add(baseUrl);
  }
  final embedHosts = _cappedSnapshot<String>(site.embedHosts, 8);
  final language = site.language;
  final category = site.category;
  final mechanism = site.mechanism;
  final subtitleMode = site.subtitleMode;
  final schemaVersion = manifest.schemaVersion;
  final kind = manifest.kind;
  final id = manifest.id;
  final name = manifest.name;
  final author = manifest.author;
  final version = manifest.version;
  final minAppVersion = manifest.minAppVersion;
  final capabilities =
      _cappedSnapshot<HutatsuExtPluginCapability>(manifest.capabilities, 6);
  final entryUrl = _snapshotUri(manifest.entryUrl);
  if (entryUrl == null) return null;
  final artifactUrl = _snapshotUri(manifest.artifactUrl);
  if (artifactUrl == null) return null;
  final sha256 = manifest.sha256;
  final nsfw = manifest.nsfw;
  return HutatsuExtPluginManifest(
    schemaVersion: schemaVersion,
    kind: kind,
    id: id,
    name: name,
    author: author,
    version: version,
    minAppVersion: minAppVersion,
    site: HutatsuExtPluginSite(
      siteId: siteId,
      baseUrls: List<Uri>.unmodifiable(baseUrls),
      embedHosts: embedHosts,
      language: language,
      category: category,
      mechanism: mechanism,
      subtitleMode: subtitleMode,
    ),
    capabilities: capabilities,
    entryUrl: entryUrl,
    artifactUrl: artifactUrl,
    sha256: sha256,
    nsfw: nsfw,
  );
}

/// Snapshot hook: tiap callback dibaca sekali saat install/
/// sideload, subclass getter yang menukar hook sesudahnya tidak
/// berpengaruh.
HutatsuExtPluginHooks _snapshotHooks(HutatsuExtPluginHooks hooks) {
  final catalog = hooks.catalog;
  final search = hooks.search;
  final detail = hooks.detail;
  final episodes = hooks.episodes;
  final sources = hooks.sources;
  final subtitles = hooks.subtitles;
  return HutatsuExtPluginHooks(
    catalog: catalog,
    search: search,
    detail: detail,
    episodes: episodes,
    sources: sources,
    subtitles: subtitles,
  );
}

/// Snapshot persetujuan: field dibaca sekali, yang disimpan dan
/// dievaluasi gate adalah salinan polos ini.
HutatsuExtPluginConsent? _snapshotConsent(
  HutatsuExtPluginConsent? consent,
) {
  if (consent == null) return null;
  final fingerprint = consent.manifestFingerprint;
  final sensitive = consent.sensitiveCapabilitiesApproved;
  final warning = consent.sideloadWarningAcknowledged;
  final hashAck = consent.artifactHashAcknowledged;
  return HutatsuExtPluginConsent(
    manifestFingerprint: fingerprint,
    sensitiveCapabilitiesApproved: sensitive,
    sideloadWarningAcknowledged: warning,
    artifactHashAcknowledged: hashAck,
  );
}

/// Snapshot konteks gate: field dibaca sekali agar gate runtime
/// dan saring nsfw memakai nilai yang sama (getter subclass yang
/// berubah di tengah dispatch tidak bisa meloloskan nsfw/Kids).
HutatsuExtPluginGateContext _snapshotContext(
  HutatsuExtPluginGateContext context,
) {
  final identityLoaded = context.identityLoaded;
  final isKids = context.isKids;
  final incognito = context.incognito;
  final adultToggleEnabled = context.adultToggleEnabled;
  final appVersion = context.appVersion;
  return HutatsuExtPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    incognito: incognito,
    adultToggleEnabled: adultToggleEnabled,
    appVersion: appVersion,
  );
}

/// Registry plugin ekstensi.
class HutatsuExtPluginRegistry {
  final Map<String, _Entry> _entries = <String, _Entry>{};

  int get installedCount => _entries.length;

  bool isInstalled(String pluginId) => _entries.containsKey(pluginId);

  bool isActive(String pluginId) => _entries[pluginId]?.active ?? false;

  List<String> get installedIds =>
      List<String>.unmodifiable(_entries.keys.toList()..sort());

  /// Pasang plugin dalam keadaan TIDAK aktif. Gate install tetap
  /// dievaluasi (identitas/Kids/incognito/manifest/URL/blacklist/
  /// nsfw/byte artefak diverifikasi sendiri); persetujuan
  /// capability dituntut saat activate — kecuali sumber sideload,
  /// yang menuntut persetujuan penuh + peringatan + pengakuan
  /// hash sejak install ([consent]).
  HutatsuExtPluginRegistryResult install({
    required HutatsuExtPluginManifest manifest,
    required HutatsuExtPluginHooks hooks,
    required HutatsuExtPluginGateContext context,
    required HutatsuExtPluginSource source,
    required List<int>? artifactBytes,
    HutatsuExtPluginConsent? consent,
    int priority = 0,
    Duration timeout = hutatsuExtPluginMaxHookTimeout,
  }) {
    final HutatsuExtPluginManifest snapshot;
    final HutatsuExtPluginHooks hooksSnapshot;
    final HutatsuExtPluginGateContext contextSnapshot;
    final HutatsuExtPluginConsent? consentSnapshot;
    try {
      final manifestSnapshot = _snapshotManifest(manifest);
      if (manifestSnapshot == null) {
        // Uri manifest tidak roundtrip persis: tolak fail-closed.
        return const HutatsuExtPluginRegistryResult(
            ok: false, reject: HutatsuExtPluginRegistryReject.gateDenied);
      }
      snapshot = manifestSnapshot;
      hooksSnapshot = _snapshotHooks(hooks);
      contextSnapshot = _snapshotContext(context);
      consentSnapshot = _snapshotConsent(consent);
    } catch (_) {
      // Getter/list manifest-hook yang melempar = tolak fail-closed,
      // bukan exception keluar install.
      return const HutatsuExtPluginRegistryResult(
          ok: false, reject: HutatsuExtPluginRegistryReject.gateDenied);
    }
    final shape = _checkShape(snapshot, hooksSnapshot, priority, timeout);
    if (shape != null) return shape;
    final decision = evaluateHutatsuExtPluginGate(
      HutatsuExtPluginGateRequest(
        mode: HutatsuExtPluginGateMode.install,
        manifest: snapshot,
        context: contextSnapshot,
        source: source,
        consent: consentSnapshot,
        artifactBytes: artifactBytes,
      ),
    );
    if (!decision.allowed) {
      return HutatsuExtPluginRegistryResult(
        ok: false,
        reject: HutatsuExtPluginRegistryReject.gateDenied,
        gateDecision: decision,
      );
    }
    _entries[snapshot.id] = _Entry(
      manifest: snapshot,
      hooks: hooksSnapshot,
      priority: priority,
      timeout: timeout,
      source: source,
    );
    return const HutatsuExtPluginRegistryResult(ok: true);
  }

  /// Aktifkan plugin terpasang dengan persetujuan eksplisit.
  HutatsuExtPluginRegistryResult activate({
    required String pluginId,
    required HutatsuExtPluginGateContext context,
    required HutatsuExtPluginConsent? consent,
    required List<int>? artifactBytes,
  }) {
    final entry = _entries[pluginId];
    if (entry == null) {
      return const HutatsuExtPluginRegistryResult(
          ok: false, reject: HutatsuExtPluginRegistryReject.notInstalled);
    }
    if (entry.active) {
      return const HutatsuExtPluginRegistryResult(
          ok: false, reject: HutatsuExtPluginRegistryReject.alreadyActive);
    }
    final HutatsuExtPluginGateContext contextSnapshot;
    final HutatsuExtPluginConsent? consentSnapshot;
    try {
      contextSnapshot = _snapshotContext(context);
      consentSnapshot = _snapshotConsent(consent);
    } catch (_) {
      return const HutatsuExtPluginRegistryResult(
          ok: false, reject: HutatsuExtPluginRegistryReject.gateDenied);
    }
    final decision = evaluateHutatsuExtPluginGate(
      HutatsuExtPluginGateRequest(
        mode: HutatsuExtPluginGateMode.activate,
        manifest: entry.manifest,
        context: contextSnapshot,
        source: entry.source,
        consent: consentSnapshot,
        artifactBytes: artifactBytes,
      ),
    );
    if (!decision.allowed) {
      return HutatsuExtPluginRegistryResult(
        ok: false,
        reject: HutatsuExtPluginRegistryReject.gateDenied,
        gateDecision: decision,
      );
    }
    entry.active = true;
    entry.consent = consentSnapshot;
    entry.generation++;
    return const HutatsuExtPluginRegistryResult(ok: true);
  }

  /// Sideload: pasang + aktifkan sekaligus, wajib peringatan +
  /// persetujuan capability + pengakuan hash eksplisit.
  HutatsuExtPluginRegistryResult sideload({
    required HutatsuExtPluginManifest manifest,
    required HutatsuExtPluginHooks hooks,
    required HutatsuExtPluginGateContext context,
    required HutatsuExtPluginConsent? consent,
    required List<int>? artifactBytes,
    int priority = 0,
    Duration timeout = hutatsuExtPluginMaxHookTimeout,
  }) {
    final HutatsuExtPluginManifest snapshot;
    final HutatsuExtPluginHooks hooksSnapshot;
    final HutatsuExtPluginGateContext contextSnapshot;
    final HutatsuExtPluginConsent? consentSnapshot;
    try {
      final manifestSnapshot = _snapshotManifest(manifest);
      if (manifestSnapshot == null) {
        // Uri manifest tidak roundtrip persis: tolak fail-closed.
        return const HutatsuExtPluginRegistryResult(
            ok: false, reject: HutatsuExtPluginRegistryReject.gateDenied);
      }
      snapshot = manifestSnapshot;
      hooksSnapshot = _snapshotHooks(hooks);
      contextSnapshot = _snapshotContext(context);
      consentSnapshot = _snapshotConsent(consent);
    } catch (_) {
      return const HutatsuExtPluginRegistryResult(
          ok: false, reject: HutatsuExtPluginRegistryReject.gateDenied);
    }
    final shape = _checkShape(snapshot, hooksSnapshot, priority, timeout);
    if (shape != null) return shape;
    final decision = evaluateHutatsuExtPluginGate(
      HutatsuExtPluginGateRequest(
        mode: HutatsuExtPluginGateMode.sideload,
        manifest: snapshot,
        context: contextSnapshot,
        source: HutatsuExtPluginSource.sideload,
        consent: consentSnapshot,
        artifactBytes: artifactBytes,
      ),
    );
    if (!decision.allowed) {
      return HutatsuExtPluginRegistryResult(
        ok: false,
        reject: HutatsuExtPluginRegistryReject.gateDenied,
        gateDecision: decision,
      );
    }
    final entry = _Entry(
      manifest: snapshot,
      hooks: hooksSnapshot,
      priority: priority,
      timeout: timeout,
      source: HutatsuExtPluginSource.sideload,
    )
      ..active = true
      ..consent = consentSnapshot;
    _entries[snapshot.id] = entry;
    return const HutatsuExtPluginRegistryResult(ok: true);
  }

  /// Nonaktifkan plugin (tetap terpasang, tidak bisa dispatch).
  bool deactivate(String pluginId) {
    final entry = _entries[pluginId];
    if (entry == null || !entry.active) return false;
    entry.active = false;
    entry.consent = null;
    entry.generation++;
    return true;
  }

  /// Copot plugin sepenuhnya.
  bool uninstall(String pluginId) => _entries.remove(pluginId) != null;

  HutatsuExtPluginRegistryResult? _checkShape(
    HutatsuExtPluginManifest manifest,
    HutatsuExtPluginHooks hooks,
    int priority,
    Duration timeout,
  ) {
    if (_entries.containsKey(manifest.id)) {
      return const HutatsuExtPluginRegistryResult(
          ok: false, reject: HutatsuExtPluginRegistryReject.duplicateId);
    }
    if (_entries.length >= hutatsuExtPluginRegistryMaxPlugins) {
      return const HutatsuExtPluginRegistryResult(
          ok: false, reject: HutatsuExtPluginRegistryReject.registryFull);
    }
    if (priority < hutatsuExtPluginMinPriority ||
        priority > hutatsuExtPluginMaxPriority) {
      return const HutatsuExtPluginRegistryResult(
          ok: false, reject: HutatsuExtPluginRegistryReject.badPriority);
    }
    if (timeout <= Duration.zero ||
        timeout > hutatsuExtPluginMaxHookTimeout) {
      return const HutatsuExtPluginRegistryResult(
          ok: false, reject: HutatsuExtPluginRegistryReject.badTimeout);
    }
    if (!hooks.matchesManifest(manifest)) {
      return const HutatsuExtPluginRegistryResult(
          ok: false, reject: HutatsuExtPluginRegistryReject.hooksMismatch);
    }
    return null;
  }

  List<_Entry> _orderedActive() {
    final active = _entries.values.where((e) => e.active).toList()
      ..sort((a, b) {
        final byPriority = b.priority.compareTo(a.priority);
        if (byPriority != 0) return byPriority;
        return a.manifest.id.compareTo(b.manifest.id);
      });
    return active;
  }

  Future<HutatsuExtPluginDispatchResult<T>> _dispatch<T>({
    required HutatsuExtPluginCapability capability,
    required HutatsuExtPluginGateContext context,
    Uri? targetUrl,
    required FutureOr<Object?> Function(_Entry entry, Uri? target) invoke,
    required T? Function(
        _Entry entry, Object? raw, HutatsuExtPluginGateContext context)
        validate,
  }) async {
    final diagnostics = <HutatsuExtPluginDiagnostic>[];
    // Konteks dibaca sekali: gate dan validasi output memakai
    // snapshot yang sama. Getter yang melempar = tidak ada hasil.
    final HutatsuExtPluginGateContext contextSnapshot;
    // Target URL di-snapshot seperti Uri manifest/output: gate
    // runtime dan input hook memakai Uri polos yang sama persis,
    // jadi objek Uri jahat yang host-nya berbalik sesudah gate
    // tidak bisa menyelundupkan host lain ke hook. Snapshot
    // null (tidak roundtrip) = tidak ada hook dipanggil.
    final Uri? targetSnapshot;
    try {
      contextSnapshot = _snapshotContext(context);
      targetSnapshot = targetUrl == null ? null : _snapshotUri(targetUrl);
    } catch (_) {
      return HutatsuExtPluginDispatchResult<T>(
        pluginId: null,
        value: null,
        diagnostics: diagnostics,
      );
    }
    if (targetUrl != null && targetSnapshot == null) {
      return HutatsuExtPluginDispatchResult<T>(
        pluginId: null,
        value: null,
        diagnostics: diagnostics,
      );
    }
    // Entry hanya boleh di-dispatch bila MASIH entry yang sama
    // terdaftar, aktif, dan generasinya sama seperti saat giliran
    // dispatch-nya dimulai: hook plugin lain (atau dirinya) bisa
    // uninstall/deactivate di tengah dispatch, dan deactivate+
    // reactivate entry yang sama TIDAK menghidupkan hasil lama.
    bool stillDispatchable(_Entry entry, int generation) =>
        identical(_entries[entry.manifest.id], entry) &&
        entry.active &&
        entry.generation == generation;
    for (final entry in _orderedActive()) {
      if (!entry.manifest.hasCapability(capability)) continue;
      final generation = entry.generation;
      if (!stillDispatchable(entry, generation)) {
        diagnostics.add(HutatsuExtPluginDiagnostic(entry.manifest.id,
            HutatsuExtPluginDiagnosticKind.notActive));
        continue;
      }
      final decision = evaluateHutatsuExtPluginGate(
        HutatsuExtPluginGateRequest(
          mode: HutatsuExtPluginGateMode.runtime,
          manifest: entry.manifest,
          context: contextSnapshot,
          source: entry.source,
          consent: entry.consent,
          capability: capability,
          targetUrl: targetSnapshot,
        ),
      );
      if (!decision.allowed) {
        diagnostics.add(HutatsuExtPluginDiagnostic(
          entry.manifest.id,
          decision.reason == HutatsuExtPluginGateReason.siteMismatch
              ? HutatsuExtPluginDiagnosticKind.siteMismatch
              : HutatsuExtPluginDiagnosticKind.gateBlocked,
        ));
        continue;
      }
      if (!stillDispatchable(entry, generation)) {
        diagnostics.add(HutatsuExtPluginDiagnostic(entry.manifest.id,
            HutatsuExtPluginDiagnosticKind.notActive));
        continue;
      }
      Object? raw;
      try {
        raw = await Future<Object?>.sync(() => invoke(entry, targetSnapshot))
            .timeout(entry.timeout);
      } on TimeoutException {
        diagnostics.add(HutatsuExtPluginDiagnostic(entry.manifest.id,
            HutatsuExtPluginDiagnosticKind.hookTimeout));
        continue;
      } catch (_) {
        diagnostics.add(HutatsuExtPluginDiagnostic(entry.manifest.id,
            HutatsuExtPluginDiagnosticKind.hookError));
        continue;
      }
      // Sesudah await: uninstall/deactivate (termasuk deactivate+
      // reactivate generasi baru) selama hook berjalan membatalkan
      // hasilnya, walau outputnya sah.
      if (!stillDispatchable(entry, generation)) {
        diagnostics.add(HutatsuExtPluginDiagnostic(entry.manifest.id,
            HutatsuExtPluginDiagnosticKind.notActive));
        continue;
      }
      // Validasi di dalam try: list kustom yang iteratornya
      // melempar, getter subclass yang melempar, dsb menjadi
      // diagnostik invalidOutput — exception tidak keluar dispatch.
      T? value;
      try {
        value = validate(entry, raw, contextSnapshot);
      } catch (_) {
        diagnostics.add(HutatsuExtPluginDiagnostic(
          entry.manifest.id,
          stillDispatchable(entry, generation)
              ? HutatsuExtPluginDiagnosticKind.invalidOutput
              : HutatsuExtPluginDiagnosticKind.notActive,
        ));
        continue;
      }
      // Getter/iterator output bisa deactivate+reactivate selama
      // validasi: hasil generasi lama tetap batal.
      if (!stillDispatchable(entry, generation)) {
        diagnostics.add(HutatsuExtPluginDiagnostic(entry.manifest.id,
            HutatsuExtPluginDiagnosticKind.notActive));
        continue;
      }
      if (value == null) {
        diagnostics.add(HutatsuExtPluginDiagnostic(entry.manifest.id,
            HutatsuExtPluginDiagnosticKind.invalidOutput));
        continue;
      }
      return HutatsuExtPluginDispatchResult<T>(
        pluginId: entry.manifest.id,
        value: value,
        diagnostics: List<HutatsuExtPluginDiagnostic>.unmodifiable(
            diagnostics),
      );
    }
    return HutatsuExtPluginDispatchResult<T>(
      pluginId: null,
      value: null,
      diagnostics:
          List<HutatsuExtPluginDiagnostic>.unmodifiable(diagnostics),
    );
  }

  bool _pageValid(int page) => page >= 1 && page <= hutatsuExtPluginMaxPage;

  /// Dispatch katalog. Halaman tidak valid = tidak ada hook dipanggil.
  Future<HutatsuExtPluginDispatchResult<List<HutatsuExtPluginItem>>>
      dispatchCatalog(
    HutatsuExtPluginGateContext context, {
    required int page,
  }) {
    if (!_pageValid(page)) {
      return Future.value(const HutatsuExtPluginDispatchResult(
          pluginId: null, value: null, diagnostics: []));
    }
    return _dispatch<List<HutatsuExtPluginItem>>(
      capability: HutatsuExtPluginCapability.catalog,
      context: context,
      invoke: (entry, _) =>
          entry.hooks.catalog!(HutatsuExtPluginCatalogInput(page: page)),
      validate: (entry, raw, ctx) => _validateItems(entry, raw, ctx),
    );
  }

  /// Dispatch pencarian. Query divalidasi sebelum hook mana pun;
  /// gate runtime per plugin tetap dicek sebelum query diteruskan.
  Future<HutatsuExtPluginDispatchResult<List<HutatsuExtPluginItem>>>
      dispatchSearch(
    HutatsuExtPluginGateContext context, {
    required String query,
    required int page,
  }) {
    if (!_pageValid(page) ||
        !hutatsuExtPluginTextClean(query,
            maxLength: hutatsuExtPluginMaxQueryLength)) {
      return Future.value(const HutatsuExtPluginDispatchResult(
          pluginId: null, value: null, diagnostics: []));
    }
    return _dispatch<List<HutatsuExtPluginItem>>(
      capability: HutatsuExtPluginCapability.search,
      context: context,
      invoke: (entry, _) => entry.hooks
          .search!(HutatsuExtPluginSearchInput(query: query, page: page)),
      validate: (entry, raw, ctx) => _validateItems(entry, raw, ctx),
    );
  }

  /// Dispatch detail untuk [url] se-host situs plugin.
  Future<HutatsuExtPluginDispatchResult<HutatsuExtPluginDetail>>
      dispatchDetail(
    HutatsuExtPluginGateContext context, {
    required Uri url,
  }) {
    return _dispatch<HutatsuExtPluginDetail>(
      capability: HutatsuExtPluginCapability.detail,
      context: context,
      targetUrl: url,
      invoke: (entry, target) =>
          entry.hooks.detail!(HutatsuExtPluginUrlInput(url: target!)),
      validate: (entry, raw, ctx) => _validateDetail(entry, raw, ctx),
    );
  }

  /// Dispatch daftar episode untuk [url].
  Future<HutatsuExtPluginDispatchResult<List<HutatsuExtPluginEpisode>>>
      dispatchEpisodes(
    HutatsuExtPluginGateContext context, {
    required Uri url,
  }) {
    return _dispatch<List<HutatsuExtPluginEpisode>>(
      capability: HutatsuExtPluginCapability.episodes,
      context: context,
      targetUrl: url,
      invoke: (entry, target) =>
          entry.hooks.episodes!(HutatsuExtPluginUrlInput(url: target!)),
      validate: (entry, raw, ctx) => _validateEpisodes(entry, raw, ctx),
    );
  }

  /// Dispatch sumber putar untuk URL episode [url].
  Future<HutatsuExtPluginDispatchResult<List<HutatsuExtPluginSourceItem>>>
      dispatchSources(
    HutatsuExtPluginGateContext context, {
    required Uri url,
  }) {
    return _dispatch<List<HutatsuExtPluginSourceItem>>(
      capability: HutatsuExtPluginCapability.sources,
      context: context,
      targetUrl: url,
      invoke: (entry, target) =>
          entry.hooks.sources!(HutatsuExtPluginUrlInput(url: target!)),
      validate: (entry, raw, ctx) => _validateSources(entry, raw, ctx),
    );
  }

  /// Dispatch subtitle untuk URL episode [url].
  Future<HutatsuExtPluginDispatchResult<List<HutatsuExtPluginSubtitle>>>
      dispatchSubtitles(
    HutatsuExtPluginGateContext context, {
    required Uri url,
  }) {
    return _dispatch<List<HutatsuExtPluginSubtitle>>(
      capability: HutatsuExtPluginCapability.subtitles,
      context: context,
      targetUrl: url,
      invoke: (entry, target) =>
          entry.hooks.subtitles!(HutatsuExtPluginUrlInput(url: target!)),
      validate: (entry, raw, ctx) => _validateSubtitles(entry, raw),
    );
  }

  bool _siteUrlOk(_Entry entry, Uri url) =>
      hutatsuExtPluginUrlProblem(url) == null &&
      entry.manifest.site.isSiteHost(url.host);

  bool _sourceUrlOk(_Entry entry, Uri url) =>
      hutatsuExtPluginUrlProblem(url) == null &&
      entry.manifest.site.isAllowedSourceHost(url.host);

  bool _yearOk(int? year) => year == null || (year >= 1900 && year <= 2100);

  // Semua validator output: tiap field objek dibaca SEKALI ke
  // variabel lokal, divalidasi dari lokal itu, dan hasil adalah
  // objek polos baru (snapshot) — subclass getter yang berubah
  // sesudah validasi (judul bidi, URL jahat ber-token, nsfw
  // berbalik) tidak mengubah hasil. Cap ditegakkan SELAMA iterasi
  // (length list kustom tidak dipercaya), iterator/getter yang
  // melempar ditangkap _dispatch sebagai invalidOutput.

  List<HutatsuExtPluginItem>? _validateItems(
    _Entry entry,
    Object? raw,
    HutatsuExtPluginGateContext context,
  ) {
    if (raw is! List<HutatsuExtPluginItem>) return null;
    final adult = context.adultToggleEnabled;
    final seen = <String>{};
    final result = <HutatsuExtPluginItem>[];
    var count = 0;
    for (final item in raw) {
      count++;
      if (count > hutatsuExtPluginMaxItems) return null;
      final title = item.title;
      final rawUrl = item.url;
      final rawCover = item.coverUrl;
      final nsfw = item.nsfw;
      final year = item.year;
      if (!hutatsuExtPluginTextClean(title,
          maxLength: hutatsuExtPluginMaxTitleLength)) {
        return null;
      }
      final url = _snapshotUri(rawUrl);
      if (url == null || !_siteUrlOk(entry, url)) return null;
      Uri? cover;
      if (rawCover != null) {
        cover = _snapshotUri(rawCover);
        if (cover == null || !_sourceUrlOk(entry, cover)) return null;
      }
      if (!_yearOk(year)) return null;
      if (!seen.add(url.toString())) return null;
      if (nsfw && !adult) continue;
      result.add(HutatsuExtPluginItem(
        title: title,
        url: url,
        coverUrl: cover,
        nsfw: nsfw,
        year: year,
      ));
    }
    return List<HutatsuExtPluginItem>.unmodifiable(result);
  }

  HutatsuExtPluginDetail? _validateDetail(
    _Entry entry,
    Object? raw,
    HutatsuExtPluginGateContext context,
  ) {
    if (raw == null) return null;
    if (raw is! HutatsuExtPluginDetail) return null;
    final adult = context.adultToggleEnabled;
    final title = raw.title;
    final rawUrl = raw.url;
    final rawCover = raw.coverUrl;
    final description = raw.description;
    final rawGenres = raw.genres;
    final nsfw = raw.nsfw;
    final year = raw.year;
    if (!hutatsuExtPluginTextClean(title,
        maxLength: hutatsuExtPluginMaxTitleLength)) {
      return null;
    }
    final url = _snapshotUri(rawUrl);
    if (url == null || !_siteUrlOk(entry, url)) return null;
    Uri? cover;
    if (rawCover != null) {
      cover = _snapshotUri(rawCover);
      if (cover == null || !_sourceUrlOk(entry, cover)) return null;
    }
    if (description != null &&
        !hutatsuExtPluginTextClean(description, maxLength: 2000)) {
      return null;
    }
    // Genres disalin dengan cap selama iterasi (length list
    // kustom tidak dipercaya), tiap genre divalidasi dari salinan.
    final genres = <String>[];
    for (final genre in rawGenres) {
      genres.add(genre);
      if (genres.length > 16) return null;
      if (!hutatsuExtPluginTextClean(genre, maxLength: 40)) return null;
    }
    if (!_yearOk(year)) return null;
    if (nsfw && !adult) return null;
    return HutatsuExtPluginDetail(
      title: title,
      url: url,
      coverUrl: cover,
      description: description,
      genres: List<String>.unmodifiable(genres),
      nsfw: nsfw,
      year: year,
    );
  }

  List<HutatsuExtPluginEpisode>? _validateEpisodes(
    _Entry entry,
    Object? raw,
    HutatsuExtPluginGateContext context,
  ) {
    if (raw is! List<HutatsuExtPluginEpisode>) return null;
    final adult = context.adultToggleEnabled;
    final seen = <String>{};
    final result = <HutatsuExtPluginEpisode>[];
    var count = 0;
    for (final episode in raw) {
      count++;
      if (count > hutatsuExtPluginMaxEpisodes) return null;
      final title = episode.title;
      final rawUrl = episode.url;
      final number = episode.number;
      final nsfw = episode.nsfw;
      if (!hutatsuExtPluginTextClean(title,
          maxLength: hutatsuExtPluginMaxTitleLength)) {
        return null;
      }
      final url = _snapshotUri(rawUrl);
      if (url == null || !_siteUrlOk(entry, url)) return null;
      if (number != null && (number < 0 || number > 100000)) return null;
      if (!seen.add(url.toString())) return null;
      if (nsfw && !adult) continue;
      result.add(HutatsuExtPluginEpisode(
        title: title,
        url: url,
        number: number,
        nsfw: nsfw,
      ));
    }
    return List<HutatsuExtPluginEpisode>.unmodifiable(result);
  }

  List<HutatsuExtPluginSourceItem>? _validateSources(
    _Entry entry,
    Object? raw,
    HutatsuExtPluginGateContext context,
  ) {
    if (raw is! List<HutatsuExtPluginSourceItem>) return null;
    final adult = context.adultToggleEnabled;
    final seen = <String>{};
    final result = <HutatsuExtPluginSourceItem>[];
    var count = 0;
    for (final source in raw) {
      count++;
      if (count > hutatsuExtPluginMaxSources) return null;
      final label = source.label;
      final rawUrl = source.url;
      final kind = source.kind;
      final nsfw = source.nsfw;
      if (!hutatsuExtPluginTextClean(label, maxLength: 80)) {
        return null;
      }
      final url = _snapshotUri(rawUrl);
      if (url == null || !_sourceUrlOk(entry, url)) return null;
      if (!seen.add(url.toString())) return null;
      if (nsfw && !adult) continue;
      result.add(HutatsuExtPluginSourceItem(
        label: label,
        url: url,
        kind: kind,
        nsfw: nsfw,
      ));
    }
    return List<HutatsuExtPluginSourceItem>.unmodifiable(result);
  }

  List<HutatsuExtPluginSubtitle>? _validateSubtitles(
    _Entry entry,
    Object? raw,
  ) {
    if (raw is! List<HutatsuExtPluginSubtitle>) return null;
    final seen = <String>{};
    final result = <HutatsuExtPluginSubtitle>[];
    var count = 0;
    for (final subtitle in raw) {
      count++;
      if (count > hutatsuExtPluginMaxSubtitles) return null;
      final label = subtitle.label;
      final language = subtitle.language;
      final rawUrl = subtitle.url;
      if (!hutatsuExtPluginTextClean(label, maxLength: 80)) {
        return null;
      }
      if (!RegExp(r'^[a-z]{2,3}(-[A-Z]{2})?$').hasMatch(language)) {
        return null;
      }
      final url = _snapshotUri(rawUrl);
      if (url == null || !_sourceUrlOk(entry, url)) return null;
      if (!seen.add(url.toString())) return null;
      result.add(HutatsuExtPluginSubtitle(
        label: label,
        language: language,
        url: url,
      ));
    }
    return List<HutatsuExtPluginSubtitle>.unmodifiable(result);
  }
}
