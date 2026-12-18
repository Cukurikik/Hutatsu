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
}

/// Snapshot manifest dengan list tak termutasi: registry tidak
/// menyimpan referensi list pemanggil, jadi hook/pemanggil yang
/// memutasi list aslinya (baseUrls/embedHosts/capabilities)
/// sesudah install tidak bisa memperluas kepercayaan.
HutatsuExtPluginManifest _snapshotManifest(
  HutatsuExtPluginManifest manifest,
) {
  return HutatsuExtPluginManifest(
    schemaVersion: manifest.schemaVersion,
    kind: manifest.kind,
    id: manifest.id,
    name: manifest.name,
    author: manifest.author,
    version: manifest.version,
    minAppVersion: manifest.minAppVersion,
    site: HutatsuExtPluginSite(
      siteId: manifest.site.siteId,
      baseUrls: List<Uri>.unmodifiable(manifest.site.baseUrls),
      embedHosts: List<String>.unmodifiable(manifest.site.embedHosts),
      language: manifest.site.language,
      category: manifest.site.category,
      mechanism: manifest.site.mechanism,
      subtitleMode: manifest.site.subtitleMode,
    ),
    capabilities: List<HutatsuExtPluginCapability>.unmodifiable(
        manifest.capabilities),
    entryUrl: manifest.entryUrl,
    artifactUrl: manifest.artifactUrl,
    sha256: manifest.sha256,
    nsfw: manifest.nsfw,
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
    final snapshot = _snapshotManifest(manifest);
    final shape = _checkShape(snapshot, hooks, priority, timeout);
    if (shape != null) return shape;
    final decision = evaluateHutatsuExtPluginGate(
      HutatsuExtPluginGateRequest(
        mode: HutatsuExtPluginGateMode.install,
        manifest: snapshot,
        context: context,
        source: source,
        consent: consent,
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
      hooks: hooks,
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
    final decision = evaluateHutatsuExtPluginGate(
      HutatsuExtPluginGateRequest(
        mode: HutatsuExtPluginGateMode.activate,
        manifest: entry.manifest,
        context: context,
        source: entry.source,
        consent: consent,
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
    entry.consent = consent;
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
    final snapshot = _snapshotManifest(manifest);
    final shape = _checkShape(snapshot, hooks, priority, timeout);
    if (shape != null) return shape;
    final decision = evaluateHutatsuExtPluginGate(
      HutatsuExtPluginGateRequest(
        mode: HutatsuExtPluginGateMode.sideload,
        manifest: snapshot,
        context: context,
        source: HutatsuExtPluginSource.sideload,
        consent: consent,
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
      hooks: hooks,
      priority: priority,
      timeout: timeout,
      source: HutatsuExtPluginSource.sideload,
    )
      ..active = true
      ..consent = consent;
    _entries[snapshot.id] = entry;
    return const HutatsuExtPluginRegistryResult(ok: true);
  }

  /// Nonaktifkan plugin (tetap terpasang, tidak bisa dispatch).
  bool deactivate(String pluginId) {
    final entry = _entries[pluginId];
    if (entry == null || !entry.active) return false;
    entry.active = false;
    entry.consent = null;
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
    required FutureOr<Object?> Function(_Entry entry) invoke,
    required T? Function(_Entry entry, Object? raw) validate,
  }) async {
    final diagnostics = <HutatsuExtPluginDiagnostic>[];
    // Entry hanya boleh di-dispatch bila MASIH entry yang sama
    // terdaftar dan aktif: hook plugin lain (atau dirinya) bisa
    // uninstall/deactivate di tengah dispatch.
    bool stillDispatchable(_Entry entry) =>
        identical(_entries[entry.manifest.id], entry) && entry.active;
    for (final entry in _orderedActive()) {
      if (!entry.manifest.hasCapability(capability)) continue;
      if (!stillDispatchable(entry)) {
        diagnostics.add(HutatsuExtPluginDiagnostic(entry.manifest.id,
            HutatsuExtPluginDiagnosticKind.notActive));
        continue;
      }
      final decision = evaluateHutatsuExtPluginGate(
        HutatsuExtPluginGateRequest(
          mode: HutatsuExtPluginGateMode.runtime,
          manifest: entry.manifest,
          context: context,
          source: entry.source,
          consent: entry.consent,
          capability: capability,
          targetUrl: targetUrl,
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
      Object? raw;
      try {
        raw = await Future<Object?>.sync(() => invoke(entry))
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
      // Sesudah await: uninstall/deactivate selama hook berjalan
      // membatalkan hasilnya, walau outputnya sah.
      if (!stillDispatchable(entry)) {
        diagnostics.add(HutatsuExtPluginDiagnostic(entry.manifest.id,
            HutatsuExtPluginDiagnosticKind.notActive));
        continue;
      }
      final value = validate(entry, raw);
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
      invoke: (entry) =>
          entry.hooks.catalog!(HutatsuExtPluginCatalogInput(page: page)),
      validate: (entry, raw) => _validateItems(entry, raw, context),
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
      invoke: (entry) => entry.hooks
          .search!(HutatsuExtPluginSearchInput(query: query, page: page)),
      validate: (entry, raw) => _validateItems(entry, raw, context),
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
      invoke: (entry) =>
          entry.hooks.detail!(HutatsuExtPluginUrlInput(url: url)),
      validate: (entry, raw) => _validateDetail(entry, raw, context),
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
      invoke: (entry) =>
          entry.hooks.episodes!(HutatsuExtPluginUrlInput(url: url)),
      validate: (entry, raw) => _validateEpisodes(entry, raw, context),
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
      invoke: (entry) =>
          entry.hooks.sources!(HutatsuExtPluginUrlInput(url: url)),
      validate: (entry, raw) => _validateSources(entry, raw, context),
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
      invoke: (entry) =>
          entry.hooks.subtitles!(HutatsuExtPluginUrlInput(url: url)),
      validate: (entry, raw) => _validateSubtitles(entry, raw),
    );
  }

  bool _siteUrlOk(_Entry entry, Uri url) =>
      hutatsuExtPluginUrlProblem(url) == null &&
      entry.manifest.site.isSiteHost(url.host);

  bool _sourceUrlOk(_Entry entry, Uri url) =>
      hutatsuExtPluginUrlProblem(url) == null &&
      entry.manifest.site.isAllowedSourceHost(url.host);

  bool _yearOk(int? year) => year == null || (year >= 1900 && year <= 2100);

  List<HutatsuExtPluginItem>? _validateItems(
    _Entry entry,
    Object? raw,
    HutatsuExtPluginGateContext context,
  ) {
    if (raw is! List<HutatsuExtPluginItem>) return null;
    if (raw.length > hutatsuExtPluginMaxItems) return null;
    final seen = <String>{};
    final result = <HutatsuExtPluginItem>[];
    for (final item in raw) {
      if (!hutatsuExtPluginTextClean(item.title,
          maxLength: hutatsuExtPluginMaxTitleLength)) {
        return null;
      }
      if (!_siteUrlOk(entry, item.url)) return null;
      final cover = item.coverUrl;
      if (cover != null && !_sourceUrlOk(entry, cover)) return null;
      if (!_yearOk(item.year)) return null;
      if (!seen.add(item.url.toString())) return null;
      if (item.nsfw && !context.adultToggleEnabled) continue;
      result.add(item);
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
    if (!hutatsuExtPluginTextClean(raw.title,
        maxLength: hutatsuExtPluginMaxTitleLength)) {
      return null;
    }
    if (!_siteUrlOk(entry, raw.url)) return null;
    final cover = raw.coverUrl;
    if (cover != null && !_sourceUrlOk(entry, cover)) return null;
    final description = raw.description;
    if (description != null &&
        !hutatsuExtPluginTextClean(description, maxLength: 2000)) {
      return null;
    }
    // Snapshot genres sebelum validasi: objek asli hook tidak
    // diteruskan, mutasi sesudahnya tidak mengubah hasil.
    final genres = List<String>.unmodifiable(raw.genres);
    if (genres.length > 16) return null;
    for (final genre in genres) {
      if (!hutatsuExtPluginTextClean(genre, maxLength: 40)) return null;
    }
    if (!_yearOk(raw.year)) return null;
    if (raw.nsfw && !context.adultToggleEnabled) return null;
    return HutatsuExtPluginDetail(
      title: raw.title,
      url: raw.url,
      coverUrl: raw.coverUrl,
      description: raw.description,
      genres: genres,
      nsfw: raw.nsfw,
      year: raw.year,
    );
  }

  List<HutatsuExtPluginEpisode>? _validateEpisodes(
    _Entry entry,
    Object? raw,
    HutatsuExtPluginGateContext context,
  ) {
    if (raw is! List<HutatsuExtPluginEpisode>) return null;
    if (raw.length > hutatsuExtPluginMaxEpisodes) return null;
    final seen = <String>{};
    final result = <HutatsuExtPluginEpisode>[];
    for (final episode in raw) {
      if (!hutatsuExtPluginTextClean(episode.title,
          maxLength: hutatsuExtPluginMaxTitleLength)) {
        return null;
      }
      if (!_siteUrlOk(entry, episode.url)) return null;
      final number = episode.number;
      if (number != null && (number < 0 || number > 100000)) return null;
      if (!seen.add(episode.url.toString())) return null;
      if (episode.nsfw && !context.adultToggleEnabled) continue;
      result.add(episode);
    }
    return List<HutatsuExtPluginEpisode>.unmodifiable(result);
  }

  List<HutatsuExtPluginSourceItem>? _validateSources(
    _Entry entry,
    Object? raw,
    HutatsuExtPluginGateContext context,
  ) {
    if (raw is! List<HutatsuExtPluginSourceItem>) return null;
    if (raw.length > hutatsuExtPluginMaxSources) return null;
    final seen = <String>{};
    final result = <HutatsuExtPluginSourceItem>[];
    for (final source in raw) {
      if (!hutatsuExtPluginTextClean(source.label, maxLength: 80)) {
        return null;
      }
      if (!_sourceUrlOk(entry, source.url)) return null;
      if (!seen.add(source.url.toString())) return null;
      if (source.nsfw && !context.adultToggleEnabled) continue;
      result.add(source);
    }
    return List<HutatsuExtPluginSourceItem>.unmodifiable(result);
  }

  List<HutatsuExtPluginSubtitle>? _validateSubtitles(
    _Entry entry,
    Object? raw,
  ) {
    if (raw is! List<HutatsuExtPluginSubtitle>) return null;
    if (raw.length > hutatsuExtPluginMaxSubtitles) return null;
    final seen = <String>{};
    for (final subtitle in raw) {
      if (!hutatsuExtPluginTextClean(subtitle.label, maxLength: 80)) {
        return null;
      }
      if (!RegExp(r'^[a-z]{2,3}(-[A-Z]{2})?$')
          .hasMatch(subtitle.language)) {
        return null;
      }
      if (!_sourceUrlOk(entry, subtitle.url)) return null;
      if (!seen.add(subtitle.url.toString())) return null;
    }
    return List<HutatsuExtPluginSubtitle>.unmodifiable(raw);
  }
}
