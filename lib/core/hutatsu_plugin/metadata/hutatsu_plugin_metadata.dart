/// Lapisan plugin metadata di atas fondasi plugin
/// Hutatsu: poster, rating, lirik, dan rekomendasi.
///
/// Dart murni: kontrak hook, registry, dan dispatcher.
/// Ini BUKAN eksekusi kode pihak ketiga, BUKAN seam UI,
/// dan TIDAK ada fetch network nyata di sini: hook
/// adalah callback Dart dalam proses yang didaftarkan
/// pemanggil tepercaya sesudah gate fondasi mengizinkan
/// aktivasi. Seam eksekusi nanti wajib membuktikan
/// provenance + hash entry/artefak (caveat fondasi)
/// sebelum menghubungkan kode plugin apa pun ke kontrak
/// ini, dan seam pengambil poster nanti wajib memeriksa
/// resolusi DNS/IP + isi gambar yang benar-benar
/// diterima (URL sah di sini bukan bukti isi aman).
///
/// Data yang menyeberang seam sengaja minimal: jenis
/// media, judul, tahun, artis, tag bahasa, genre benih,
/// dan batas jumlah rekomendasi. Tidak ada kredensial,
/// token, profil mentah, riwayat, atau identitas akun
/// di tipe mana pun di file ini, sehingga hook tidak
/// bisa memintanya lewat kontrak. Judul/artis hanya
/// menyeberang sesudah gate runtime lolos (identitas
/// termuat, bukan Kids, bukan incognito).
///
/// Semua hook metadata ditopang satu capability fondasi
/// [HutatsuPluginCapability.metadataProvide] — satu-
/// satunya capability khusus kind=metadata di enum
/// tertutup fondasi; capability universal sensitif
/// (mis. networkFetch) tetap butuh persetujuan eksplisit
/// per kemampuan lewat gate fondasi.
///
/// Fail-closed: hanya manifest kind=metadata yang lolos
/// gate fondasi yang bisa terdaftar, dan setiap
/// dispatch memeriksa ulang konteks runtime. Hasil hook
/// divalidasi ketat (poster HTTPS kanonik tanpa
/// user-info/host privat/blacklist/query kredensial,
/// rating dalam rentang, lirik terbatas ukuran,
/// rekomendasi daftar terbatas); hasil rusak dibuang
/// utuh untuk plugin itu, plugin lain tetap jalan.
/// Plugin tidak bisa menyalakan dirinya sendiri
/// melewati gate: registry yang memanggil gate, bukan
/// plugin.
library;

import 'dart:async';

import '../capability/hutatsu_plugin_capability_gate.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import '../hutatsu_plugin_url.dart';

/// Batas registry, input, dan hasil hook. Semua batas
/// ditegakkan fail-closed.
const int hutatsuMetadataPluginMaxPlugins = 32;
const int hutatsuMetadataPluginMinPriority = -100;
const int hutatsuMetadataPluginMaxPriority = 100;
const int hutatsuMetadataPluginMaxTitleLength = 200;
const int hutatsuMetadataPluginMaxArtistLength = 200;
const int hutatsuMetadataPluginMaxGenreLength = 40;
const int hutatsuMetadataPluginMaxGenres = 8;
const int hutatsuMetadataPluginMinYear = 1800;
const int hutatsuMetadataPluginMaxYear = 2100;
const int hutatsuMetadataPluginMaxPosterUrlLength = 2048;
const int hutatsuMetadataPluginMinPosterDimension = 16;
const int hutatsuMetadataPluginMaxPosterDimension = 8000;
const double hutatsuMetadataPluginMinRatingScore = 0;
const double hutatsuMetadataPluginMaxRatingScore = 10;
const int hutatsuMetadataPluginMaxVoteCount = 100000000;
const int hutatsuMetadataPluginMaxRatingSourceLength = 40;
const int hutatsuMetadataPluginMaxLyricsTextLength = 20000;
const int hutatsuMetadataPluginMaxLyricsLines = 500;
const int hutatsuMetadataPluginMaxLyricsLineLength = 500;

/// Durasi lagu terpanjang yang diterima permintaan
/// lirik (12 jam); lebih dari itu dianggap input rusak.
const int hutatsuMetadataPluginMaxLyricsDurationMs =
    12 * 60 * 60 * 1000;
const int hutatsuMetadataPluginMaxRecommendations = 50;
const int hutatsuMetadataPluginDefaultRecommendationLimit = 20;
const int hutatsuMetadataPluginMaxReasonLength = 200;
const Duration hutatsuMetadataPluginDefaultHookTimeout =
    Duration(milliseconds: 250);
const Duration hutatsuMetadataPluginMaxHookTimeout =
    Duration(seconds: 2);

enum HutatsuMetadataMediaKind {
  movie,
  series,
  anime,
  manga,
  novel,
  music,
}

enum HutatsuMetadataHookKind {
  poster,
  rating,
  lyrics,
  recommendations,
}

/// Alasan pendaftaran ditolak (fail-closed).
enum HutatsuMetadataRegisterReject {
  gateDenied,
  notMetadataKind,
  installActionNotActivation,
  noHooks,
  hookWithoutCapability,
  duplicatePluginId,
  registryFull,
  badPriority,
  badTimeout,
}

/// Alasan dispatch tidak menjalankan hook apa pun.
enum HutatsuMetadataDispatchBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  invalidInput,
}

enum HutatsuMetadataHookFailure {
  threw,
  timedOut,
  invalidResult,
}

class HutatsuMetadataHookDiagnostic {
  const HutatsuMetadataHookDiagnostic({
    required this.pluginId,
    required this.hook,
    required this.failure,
  });

  final String pluginId;
  final HutatsuMetadataHookKind hook;

  /// Hanya jenis kegagalan; pesan exception plugin tidak
  /// pernah disimpan/diteruskan (bisa memuat data
  /// sensitif dari plugin yang rusak).
  final HutatsuMetadataHookFailure failure;
}

/// Permintaan poster/rating: hanya jenis media, judul,
/// dan tahun opsional. Tanpa profil/riwayat/kredensial.
class HutatsuMetadataLookupRequest {
  const HutatsuMetadataLookupRequest({
    required this.kind,
    required this.title,
    this.year,
  });

  final HutatsuMetadataMediaKind kind;
  final String title;
  final int? year;
}

/// Hasil poster. [posterUrl] wajib HTTPS kanonik persis
/// (lihat validasi dispatcher): tanpa user-info, host
/// privat/blacklist, fragmen, port non-443, atau
/// field/path/query kredensial. [nsfw] eksplisit;
/// poster NSFW tidak diteruskan bila toggle 18+ mati.
class HutatsuMetadataPosterResult {
  const HutatsuMetadataPosterResult({
    required this.posterUrl,
    this.width,
    this.height,
    this.nsfw = false,
  });

  final String posterUrl;

  /// Dimensi piksel opsional; wajib berpasangan.
  final int? width;
  final int? height;
  final bool nsfw;
}

/// Hasil rating ternormalisasi skala 0..10.
class HutatsuMetadataRatingResult {
  const HutatsuMetadataRatingResult({
    required this.score,
    this.voteCount,
    this.sourceLabel,
  });

  /// Skor finite dalam rentang 0..10.
  final double score;
  final int? voteCount;

  /// Label sumber pendek, mis. nama layanan rating.
  /// Bukan tempat kredensial: nama berbentuk kredensial
  /// ditolak dispatcher.
  final String? sourceLabel;
}

/// Permintaan lirik: judul, artis, tag bahasa, dan
/// durasi opsional untuk memvalidasi baris sinkron.
class HutatsuMetadataLyricsRequest {
  const HutatsuMetadataLyricsRequest({
    required this.title,
    required this.artist,
    required this.languageTag,
    this.durationMs,
  });

  final String title;
  final String artist;

  /// Tag bahasa gaya BCP 47, mis. `id`, `en`, `zh-Hant`.
  final String languageTag;
  final int? durationMs;
}

/// Satu baris lirik sinkron.
class HutatsuMetadataLyricsLine {
  const HutatsuMetadataLyricsLine({
    required this.startMs,
    required this.text,
  });

  final int startMs;
  final String text;
}

/// Hasil lirik: teks polos terbatas dan/atau baris
/// sinkron terbatas. Minimal satu dari keduanya terisi.
class HutatsuMetadataLyricsResult {
  HutatsuMetadataLyricsResult({
    this.text = '',
    this.languageTag,
    List<HutatsuMetadataLyricsLine> syncedLines = const [],
  }) : syncedLines = List.unmodifiable(syncedLines);

  final String text;

  /// Bila terisi, subtag bahasa utamanya wajib sama
  /// dengan permintaan (plugin tidak diam-diam
  /// mengembalikan bahasa lain).
  final String? languageTag;
  final List<HutatsuMetadataLyricsLine> syncedLines;
}

/// Permintaan rekomendasi dari satu judul benih.
/// Genre adalah label pendek dari aplikasi, bukan
/// profil mentah/riwayat pengguna.
class HutatsuMetadataRecommendationsRequest {
  HutatsuMetadataRecommendationsRequest({
    required this.kind,
    required this.seedTitle,
    this.seedYear,
    List<String> genres = const [],
    this.limit = hutatsuMetadataPluginDefaultRecommendationLimit,
  }) : genres = List.unmodifiable(genres);

  final HutatsuMetadataMediaKind kind;
  final String seedTitle;
  final int? seedYear;
  final List<String> genres;

  /// Jumlah maksimum item yang diminta (1..50).
  final int limit;
}

/// Satu item rekomendasi. [nsfw] eksplisit; item NSFW
/// disaring dispatcher bila toggle 18+ mati.
class HutatsuMetadataRecommendationItem {
  const HutatsuMetadataRecommendationItem({
    required this.title,
    this.year,
    this.posterUrl,
    this.ratingScore,
    this.reason,
    this.nsfw = false,
  });

  final String title;
  final int? year;
  final String? posterUrl;

  /// Skor finite dalam rentang 0..10 bila terisi.
  final double? ratingScore;

  /// Alasan rekomendasi pendek yang bisa ditampilkan.
  final String? reason;
  final bool nsfw;
}

class HutatsuMetadataRecommendationsResult {
  HutatsuMetadataRecommendationsResult(
    List<HutatsuMetadataRecommendationItem> items,
  ) : items = List.unmodifiable(items);

  final List<HutatsuMetadataRecommendationItem> items;
}

typedef HutatsuMetadataPosterHook
    = FutureOr<HutatsuMetadataPosterResult?> Function(
  HutatsuMetadataLookupRequest request,
);
typedef HutatsuMetadataRatingHook
    = FutureOr<HutatsuMetadataRatingResult?> Function(
  HutatsuMetadataLookupRequest request,
);
typedef HutatsuMetadataLyricsHook
    = FutureOr<HutatsuMetadataLyricsResult?> Function(
  HutatsuMetadataLyricsRequest request,
);
typedef HutatsuMetadataRecommendationsHook
    = FutureOr<HutatsuMetadataRecommendationsResult?> Function(
  HutatsuMetadataRecommendationsRequest request,
);

/// Kumpulan hook satu plugin metadata. Hook apa pun
/// wajib ditopang capability manifest
/// [HutatsuPluginCapability.metadataProvide].
class HutatsuMetadataPluginHooks {
  const HutatsuMetadataPluginHooks({
    this.poster,
    this.rating,
    this.lyrics,
    this.recommendations,
  });

  final HutatsuMetadataPosterHook? poster;
  final HutatsuMetadataRatingHook? rating;
  final HutatsuMetadataLyricsHook? lyrics;
  final HutatsuMetadataRecommendationsHook? recommendations;

  bool get isEmpty =>
      poster == null &&
      rating == null &&
      lyrics == null &&
      recommendations == null;
}

class HutatsuMetadataRegisterResult {
  const HutatsuMetadataRegisterResult.ok()
      : reject = null,
        gateDecision = null;
  const HutatsuMetadataRegisterResult.rejected(
    this.reject, {
    this.gateDecision,
  });

  final HutatsuMetadataRegisterReject? reject;

  /// Keputusan gate fondasi bila [reject] adalah
  /// [HutatsuMetadataRegisterReject.gateDenied].
  final HutatsuPluginGateDecision? gateDecision;
  bool get isOk => reject == null;
}

class _Registration {
  const _Registration({
    required this.manifest,
    required this.hooks,
    required this.priority,
    required this.timeout,
    required this.consentBinding,
  });

  final HutatsuPluginManifest manifest;
  final HutatsuMetadataPluginHooks hooks;
  final int priority;
  final Duration timeout;

  /// Binding persetujuan saat pendaftaran, dicek
  /// ulang capability gate tiap dispatch.
  final HutatsuPluginConsentBinding? consentBinding;
}

/// Hasil dispatch satu jenis hook: nilai pemenang
/// deterministik (atau null), blokir runtime bila ada,
/// dan diagnostik kegagalan per plugin.
class HutatsuMetadataDispatchResult<T> {
  HutatsuMetadataDispatchResult({
    required this.value,
    required this.block,
    required List<HutatsuMetadataHookDiagnostic> diagnostics,
    required List<String> contributingPluginIds,
  })  : diagnostics = List.unmodifiable(diagnostics),
        contributingPluginIds =
            List.unmodifiable(contributingPluginIds);

  final T? value;
  final HutatsuMetadataDispatchBlock? block;
  final List<HutatsuMetadataHookDiagnostic> diagnostics;

  /// Plugin yang hasilnya dipakai (satu pemenang).
  final List<String> contributingPluginIds;
  bool get isBlocked => block != null;
}

/// Registry plugin metadata. Urutan hook deterministik:
/// prioritas menaik (lebih kecil jalan dulu), seri
/// dipecah id plugin leksikografis — urutan pendaftaran
/// tidak memengaruhi hasil. Hasil sah pertama menurut
/// prioritas menang utuh; hasil antarplugin tidak
/// dicampur.
class HutatsuMetadataPluginRegistry {
  final Map<String, _Registration> _byId = {};

  int get length => _byId.length;

  List<String> get pluginIds {
    final ordered = _ordered();
    return List.unmodifiable(
      ordered.map((r) => r.manifest.id),
    );
  }

  bool unregister(String pluginId) => _byId.remove(pluginId) != null;

  void clear() => _byId.clear();

  /// Daftarkan plugin sesudah gate fondasi mengizinkan.
  ///
  /// [gateRequest] wajib aksi activate (index resmi/
  /// komunitas) atau sideload (manual, dengan
  /// peringatan + persetujuan + hash eksplisit); aksi
  /// install ditolak karena terpasang bukan berarti
  /// aktif. Gate dipanggil di sini dari [context] dan
  /// [gateRequest] yang sama, jadi hasil gate tidak
  /// bisa dipalsukan pemanggil/plugin.
  HutatsuMetadataRegisterResult register({
    required HutatsuPluginGateContext context,
    required HutatsuPluginGateRequest gateRequest,
    required HutatsuMetadataPluginHooks hooks,
    int priority = 0,
    Duration timeout = hutatsuMetadataPluginDefaultHookTimeout,
  }) {
    final manifest = gateRequest.manifest;
    if (manifest.kind != HutatsuPluginKind.metadata) {
      return const HutatsuMetadataRegisterResult.rejected(
        HutatsuMetadataRegisterReject.notMetadataKind,
      );
    }
    if (gateRequest.action == HutatsuPluginGateAction.install) {
      return const HutatsuMetadataRegisterResult.rejected(
        HutatsuMetadataRegisterReject.installActionNotActivation,
      );
    }
    if (hooks.isEmpty) {
      return const HutatsuMetadataRegisterResult.rejected(
        HutatsuMetadataRegisterReject.noHooks,
      );
    }
    if (priority < hutatsuMetadataPluginMinPriority ||
        priority > hutatsuMetadataPluginMaxPriority) {
      return const HutatsuMetadataRegisterResult.rejected(
        HutatsuMetadataRegisterReject.badPriority,
      );
    }
    if (timeout <= Duration.zero ||
        timeout > hutatsuMetadataPluginMaxHookTimeout) {
      return const HutatsuMetadataRegisterResult.rejected(
        HutatsuMetadataRegisterReject.badTimeout,
      );
    }
    if (!manifest.capabilities
        .contains(HutatsuPluginCapability.metadataProvide)) {
      return const HutatsuMetadataRegisterResult.rejected(
        HutatsuMetadataRegisterReject.hookWithoutCapability,
      );
    }
    if (_byId.containsKey(manifest.id)) {
      return const HutatsuMetadataRegisterResult.rejected(
        HutatsuMetadataRegisterReject.duplicatePluginId,
      );
    }
    if (_byId.length >= hutatsuMetadataPluginMaxPlugins) {
      return const HutatsuMetadataRegisterResult.rejected(
        HutatsuMetadataRegisterReject.registryFull,
      );
    }
    final gate = hutatsuPluginGate(context, gateRequest);
    if (!gate.isAllowed) {
      return HutatsuMetadataRegisterResult.rejected(
        HutatsuMetadataRegisterReject.gateDenied,
        gateDecision: gate.decision,
      );
    }
    _byId[manifest.id] = _Registration(
      manifest: manifest,
      hooks: hooks,
      priority: priority,
      timeout: timeout,
      consentBinding: gateRequest.consentBinding,
    );
    return const HutatsuMetadataRegisterResult.ok();
  }

  List<_Registration> _ordered() {
    final list = _byId.values.toList()
      ..sort((a, b) {
        final byPriority = a.priority.compareTo(b.priority);
        if (byPriority != 0) return byPriority;
        return a.manifest.id.compareTo(b.manifest.id);
      });
    return list;
  }

  /// Konteks dicek ulang tiap dispatch sehingga pindah
  /// ke Kids/incognito atau identitas lepas langsung
  /// memblokir semua hook tanpa memanggilnya
  /// (fail-closed, termasuk judul tidak menyeberang).
  HutatsuMetadataDispatchBlock? _runtimeBlock(
    HutatsuPluginGateContext context,
  ) {
    if (!context.identityLoaded) {
      return HutatsuMetadataDispatchBlock.identityNotLoaded;
    }
    if (context.isKids) {
      return HutatsuMetadataDispatchBlock.kidsProfile;
    }
    if (context.isIncognito) {
      return HutatsuMetadataDispatchBlock.incognito;
    }
    return null;
  }

  bool _activeInContext(
    _Registration registration,
    HutatsuPluginGateContext context,
  ) {
    // Hook yang mencabut plugin (termasuk dirinya) di
    // tengah dispatch menghentikan plugin itu pada
    // giliran berikutnya dalam dispatch yang sama.
    if (!identical(_byId[registration.manifest.id], registration)) {
      return false;
    }
    // Capability gate per hook tahap 3.2 dicek ulang
    // tiap dispatch: konteks terkini, manifest/URL/
    // blacklist/kanonik, NSFW vs toggle 18+, binding
    // persetujuan tersimpan, dan persetujuan sensitif.
    // Callback dalam proses tidak bisa dibuktikan
    // hanya memakai satu kemampuan, jadi cakupannya
    // wholeManifest (pencabutan kemampuan sensitif
    // mana pun mematikan plugin, perilaku lama).
    // Registry callback tidak memuat entry deklaratif,
    // jadi pin entry tidak dituntut di jalur ini dan
    // hook terdeklarasi adalah kemampuan manifest
    // yang sudah lolos gate pendaftaran.
    return hutatsuPluginCapabilityGate(
      context,
      HutatsuPluginCapabilityGateRequest(
        manifest: registration.manifest,
        hook: HutatsuPluginCapability.metadataProvide,
        declaredEntryHooks:
            registration.manifest.capabilities.toSet(),
        enabledForProfile: true,
        consentBinding: registration.consentBinding,
        requireEntryPin: false,
        approvalScope:
            HutatsuPluginApprovalScope.wholeManifest,
      ),
    ).isAllowed;
  }

  Future<HutatsuMetadataDispatchResult<HutatsuMetadataPosterResult>>
      dispatchPoster(
    HutatsuPluginGateContext context,
    HutatsuMetadataLookupRequest request,
  ) {
    return _dispatch<HutatsuMetadataPosterResult>(
      context: context,
      kind: HutatsuMetadataHookKind.poster,
      inputValid: _validLookupRequest(request),
      invokeOf: (hooks) =>
          hooks.poster == null ? null : () => hooks.poster!(request),
      validate: _validPosterResult,
      // Poster NSFW tanpa toggle 18+ tidak diteruskan;
      // plugin berikutnya tetap boleh menang.
      usable: (result) =>
          result.nsfw && !context.adultToggle18 ? null : result,
    );
  }

  Future<HutatsuMetadataDispatchResult<HutatsuMetadataRatingResult>>
      dispatchRating(
    HutatsuPluginGateContext context,
    HutatsuMetadataLookupRequest request,
  ) {
    return _dispatch<HutatsuMetadataRatingResult>(
      context: context,
      kind: HutatsuMetadataHookKind.rating,
      inputValid: _validLookupRequest(request),
      invokeOf: (hooks) =>
          hooks.rating == null ? null : () => hooks.rating!(request),
      validate: _validRatingResult,
      usable: (result) => result,
    );
  }

  Future<HutatsuMetadataDispatchResult<HutatsuMetadataLyricsResult>>
      dispatchLyrics(
    HutatsuPluginGateContext context,
    HutatsuMetadataLyricsRequest request,
  ) {
    return _dispatch<HutatsuMetadataLyricsResult>(
      context: context,
      kind: HutatsuMetadataHookKind.lyrics,
      inputValid: _validLyricsRequest(request),
      invokeOf: (hooks) =>
          hooks.lyrics == null ? null : () => hooks.lyrics!(request),
      validate: (result) => _validLyricsResult(result, request),
      // Lirik kosong berarti "tidak ditemukan" dari
      // plugin ini; plugin berikutnya tetap jalan.
      usable: (result) => result.text.isEmpty &&
              result.syncedLines.isEmpty
          ? null
          : result,
    );
  }

  Future<
      HutatsuMetadataDispatchResult<
          HutatsuMetadataRecommendationsResult>> dispatchRecommendations(
    HutatsuPluginGateContext context,
    HutatsuMetadataRecommendationsRequest request,
  ) {
    return _dispatch<HutatsuMetadataRecommendationsResult>(
      context: context,
      kind: HutatsuMetadataHookKind.recommendations,
      inputValid: _validRecommendationsRequest(request),
      invokeOf: (hooks) => hooks.recommendations == null
          ? null
          : () => hooks.recommendations!(request),
      validate: (result) =>
          _validRecommendationsResult(result, request),
      usable: (result) {
        // Item NSFW disaring bila toggle 18+ mati;
        // sisanya tetap sah. Semua tersaring/kosong
        // berarti plugin ini tidak menyumbang apa pun.
        final kept = context.adultToggle18
            ? result.items
            : result.items.where((item) => !item.nsfw).toList();
        if (kept.isEmpty) return null;
        return HutatsuMetadataRecommendationsResult(kept);
      },
    );
  }

  Future<HutatsuMetadataDispatchResult<T>> _dispatch<T>({
    required HutatsuPluginGateContext context,
    required HutatsuMetadataHookKind kind,
    required bool inputValid,
    required FutureOr<T?> Function()? Function(
      HutatsuMetadataPluginHooks hooks,
    ) invokeOf,
    required bool Function(T result) validate,
    required T? Function(T result) usable,
  }) async {
    final block = _runtimeBlock(context) ??
        (inputValid
            ? null
            : HutatsuMetadataDispatchBlock.invalidInput);
    if (block != null) {
      return HutatsuMetadataDispatchResult(
        value: null,
        block: block,
        diagnostics: const [],
        contributingPluginIds: const [],
      );
    }
    final diagnostics = <HutatsuMetadataHookDiagnostic>[];
    for (final registration in _ordered()) {
      final invoke = invokeOf(registration.hooks);
      if (invoke == null ||
          !_activeInContext(registration, context)) {
        continue;
      }
      final outcome = await _runHook<T>(
        registration,
        kind,
        invoke,
        diagnostics,
      );
      if (outcome == null) continue;
      if (!validate(outcome)) {
        diagnostics.add(
          HutatsuMetadataHookDiagnostic(
            pluginId: registration.manifest.id,
            hook: kind,
            failure: HutatsuMetadataHookFailure.invalidResult,
          ),
        );
        continue;
      }
      final kept = usable(outcome);
      if (kept == null) continue;
      // Hasil sah pertama menurut prioritas menang utuh.
      return HutatsuMetadataDispatchResult(
        value: kept,
        block: null,
        diagnostics: diagnostics,
        contributingPluginIds: [registration.manifest.id],
      );
    }
    return HutatsuMetadataDispatchResult(
      value: null,
      block: null,
      diagnostics: diagnostics,
      contributingPluginIds: const [],
    );
  }

  /// Jalankan satu hook dengan isolasi error + timeout:
  /// plugin yang throw/timeout tidak menjatuhkan
  /// pemanggil dan tidak menghalangi plugin berikutnya.
  /// CAVEAT: timeout hanya menahan hook async; hook
  /// sinkron yang memblokir isolate tidak bisa
  /// dihentikan dari sini — seam eksekusi kode pihak
  /// ketiga nanti wajib mengisolasi plugin (mis.
  /// isolate/proses terpisah) sebelum menghubungkannya
  /// ke kontrak ini.
  Future<T?> _runHook<T>(
    _Registration registration,
    HutatsuMetadataHookKind kind,
    FutureOr<T?> Function() invoke,
    List<HutatsuMetadataHookDiagnostic> diagnostics,
  ) async {
    try {
      return await Future<T?>.sync(invoke).timeout(
        registration.timeout,
      );
    } on TimeoutException {
      diagnostics.add(
        HutatsuMetadataHookDiagnostic(
          pluginId: registration.manifest.id,
          hook: kind,
          failure: HutatsuMetadataHookFailure.timedOut,
        ),
      );
      return null;
    } catch (_) {
      diagnostics.add(
        HutatsuMetadataHookDiagnostic(
          pluginId: registration.manifest.id,
          hook: kind,
          failure: HutatsuMetadataHookFailure.threw,
        ),
      );
      return null;
    }
  }
}

bool _validYear(int? year) =>
    year == null ||
    (year >= hutatsuMetadataPluginMinYear &&
        year <= hutatsuMetadataPluginMaxYear);

final RegExp _languageTagPattern =
    RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$');

bool _validLanguageTag(String tag) =>
    tag.length <= 35 && _languageTagPattern.hasMatch(tag);

bool _validLookupRequest(HutatsuMetadataLookupRequest request) {
  return _cleanSingleLine(
        request.title,
        hutatsuMetadataPluginMaxTitleLength,
      ) &&
      _validYear(request.year);
}

bool _validLyricsRequest(HutatsuMetadataLyricsRequest request) {
  if (!_cleanSingleLine(
    request.title,
    hutatsuMetadataPluginMaxTitleLength,
  )) {
    return false;
  }
  if (!_cleanSingleLine(
    request.artist,
    hutatsuMetadataPluginMaxArtistLength,
  )) {
    return false;
  }
  if (!_validLanguageTag(request.languageTag)) return false;
  final durationMs = request.durationMs;
  return durationMs == null ||
      (durationMs > 0 &&
          durationMs <= hutatsuMetadataPluginMaxLyricsDurationMs);
}

bool _validRecommendationsRequest(
  HutatsuMetadataRecommendationsRequest request,
) {
  if (!_cleanSingleLine(
    request.seedTitle,
    hutatsuMetadataPluginMaxTitleLength,
  )) {
    return false;
  }
  if (!_validYear(request.seedYear)) return false;
  if (request.limit < 1 ||
      request.limit > hutatsuMetadataPluginMaxRecommendations) {
    return false;
  }
  if (request.genres.length > hutatsuMetadataPluginMaxGenres) {
    return false;
  }
  final seen = <String>{};
  for (final genre in request.genres) {
    if (!_cleanSingleLine(
      genre,
      hutatsuMetadataPluginMaxGenreLength,
    )) {
      return false;
    }
    // Genre adalah label, bukan tempat kredensial.
    if (hutatsuPluginIsCredentialName(genre)) return false;
    if (!seen.add(genre.toLowerCase())) return false;
  }
  return true;
}

/// Ekstensi gambar raster yang diterima untuk poster.
/// SVG/HTML/ekstensi tak dikenal ditolak: poster
/// adalah gambar tampil, bukan dokumen yang bisa
/// membawa skrip. Ini lapisan pertahanan saja — seam
/// pengambil nanti tetap wajib memeriksa isi yang
/// benar-benar diterima.
const Set<String> _posterExtensions = {
  'jpg',
  'jpeg',
  'png',
  'webp',
  'avif',
  'gif',
};

/// Poster URL sah hanya bila HTTPS kanonik persis
/// menurut klasifikasi fondasi peran tautan tampil
/// (query non-kredensial seperti `?w=500` boleh, query/
/// path kredensial termasuk camelCase dan encoding
/// berlapis ditolak, user-info/fragmen/host privat/
/// blacklist ditolak), tanpa port eksplisit (443
/// eksplisit pun bukan bentuk kanonik), tanpa pemisah
/// matrix `;`, menunjuk sumber daya gambar raster.
bool _validPosterUrl(String url) {
  if (url.isEmpty ||
      url.length > hutatsuMetadataPluginMaxPosterUrlLength) {
    return false;
  }
  if (url != url.trim() || url.contains(';')) return false;
  final canonical = hutatsuPluginCanonicalHttpsUrl(
    url,
    role: HutatsuPluginUrlRole.homepage,
  );
  if (canonical == null || canonical != url) return false;
  final parsed = Uri.parse(url);
  if (parsed.hasPort || parsed.userInfo.isNotEmpty) return false;
  if (parsed.hasFragment) return false;
  // Query kosong (`...jpg?`) dan pemisah query rusak
  // bukan bentuk kanonik yang diterima.
  if (url.contains('?') &&
      (parsed.query.isEmpty ||
          parsed.query.startsWith('&') ||
          parsed.query.endsWith('&') ||
          parsed.query.contains('&&'))) {
    return false;
  }
  final path = parsed.path;
  // Segmen kosong (`//`) ditolak: bukan bentuk kanonik
  // yang perlu diterima dan bisa ditafsir ulang seam
  // pengambil sebagai protocol-relative.
  if (path.isEmpty ||
      path == '/' ||
      path.endsWith('/') ||
      path.contains('//')) {
    return false;
  }
  final dot = path.lastIndexOf('.');
  if (dot < 0 || dot == path.length - 1) return false;
  final extension = path.substring(dot + 1).toLowerCase();
  return _posterExtensions.contains(extension);
}

/// Validasi URL poster yang sama dengan dispatcher,
/// dibuka untuk planner poster deklaratif supaya kandidat
/// artwork host dinilai dengan aturan persis sama (HTTPS
/// kanonik, raster, tanpa kredensial/host privat).
bool hutatsuMetadataIsValidPosterUrl(String url) =>
    _validPosterUrl(url);

bool _validPosterResult(HutatsuMetadataPosterResult result) {
  if (!_validPosterUrl(result.posterUrl)) return false;
  final width = result.width;
  final height = result.height;
  if ((width == null) != (height == null)) return false;
  if (width != null &&
      (width < hutatsuMetadataPluginMinPosterDimension ||
          width > hutatsuMetadataPluginMaxPosterDimension ||
          height! < hutatsuMetadataPluginMinPosterDimension ||
          height > hutatsuMetadataPluginMaxPosterDimension)) {
    return false;
  }
  return true;
}

bool _validRatingScore(double score) =>
    score.isFinite &&
    score >= hutatsuMetadataPluginMinRatingScore &&
    score <= hutatsuMetadataPluginMaxRatingScore;

bool _validRatingResult(HutatsuMetadataRatingResult result) {
  if (!_validRatingScore(result.score)) return false;
  final voteCount = result.voteCount;
  if (voteCount != null &&
      (voteCount < 0 ||
          voteCount > hutatsuMetadataPluginMaxVoteCount)) {
    return false;
  }
  final sourceLabel = result.sourceLabel;
  if (sourceLabel != null) {
    if (!_cleanSingleLine(
      sourceLabel,
      hutatsuMetadataPluginMaxRatingSourceLength,
    )) {
      return false;
    }
    if (hutatsuPluginIsCredentialName(sourceLabel)) return false;
    // Label sumber tidak boleh mengaku resmi Hutatsu.
    if (hutatsuPluginClaimsHutatsuOfficial(sourceLabel)) {
      return false;
    }
  }
  return true;
}

bool _validLyricsResult(
  HutatsuMetadataLyricsResult result,
  HutatsuMetadataLyricsRequest request,
) {
  final languageTag = result.languageTag;
  if (languageTag != null) {
    if (!_validLanguageTag(languageTag)) return false;
    final requestedPrimary =
        request.languageTag.split('-').first.toLowerCase();
    final resultPrimary =
        languageTag.split('-').first.toLowerCase();
    if (requestedPrimary != resultPrimary) return false;
  }
  final text = result.text;
  if (text.isNotEmpty) {
    if (text.length > hutatsuMetadataPluginMaxLyricsTextLength) {
      return false;
    }
    // Teks hanya spasi/baris kosong bukan lirik.
    if (text.trim().isEmpty || text != text.trim()) return false;
    if (!_cleanText(text, allowNewline: true)) return false;
    final lines = text.split('\n');
    if (lines.length > hutatsuMetadataPluginMaxLyricsLines) {
      return false;
    }
    for (final line in lines) {
      if (line.length > hutatsuMetadataPluginMaxLyricsLineLength) {
        return false;
      }
    }
  }
  final synced = result.syncedLines;
  if (synced.length > hutatsuMetadataPluginMaxLyricsLines) {
    return false;
  }
  var previousStart = -1;
  var syncedTextLength = 0;
  for (final line in synced) {
    if (line.startMs < 0 ||
        line.startMs > hutatsuMetadataPluginMaxLyricsDurationMs ||
        line.startMs <= previousStart) {
      return false;
    }
    final durationMs = request.durationMs;
    if (durationMs != null && line.startMs >= durationMs) {
      return false;
    }
    if (!_cleanSingleLine(
      line.text,
      hutatsuMetadataPluginMaxLyricsLineLength,
    )) {
      return false;
    }
    syncedTextLength += line.text.length;
    if (syncedTextLength >
        hutatsuMetadataPluginMaxLyricsTextLength) {
      return false;
    }
    previousStart = line.startMs;
  }
  return true;
}

String _normalizedTitle(String title) =>
    title.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

bool _validRecommendationsResult(
  HutatsuMetadataRecommendationsResult result,
  HutatsuMetadataRecommendationsRequest request,
) {
  if (result.items.length > request.limit) return false;
  final seed = _normalizedTitle(request.seedTitle);
  final seen = <String>{};
  for (final item in result.items) {
    if (!_cleanSingleLine(
      item.title,
      hutatsuMetadataPluginMaxTitleLength,
    )) {
      return false;
    }
    if (!_validYear(item.year)) return false;
    final posterUrl = item.posterUrl;
    if (posterUrl != null && !_validPosterUrl(posterUrl)) {
      return false;
    }
    final ratingScore = item.ratingScore;
    if (ratingScore != null && !_validRatingScore(ratingScore)) {
      return false;
    }
    final reason = item.reason;
    if (reason != null &&
        (!_cleanSingleLine(
              reason,
              hutatsuMetadataPluginMaxReasonLength,
            ) ||
            hutatsuPluginClaimsHutatsuOfficial(reason))) {
      return false;
    }
    final normalized = _normalizedTitle(item.title);
    // Judul benih bukan rekomendasi untuk dirinya.
    if (normalized == seed &&
        (item.year == null ||
            request.seedYear == null ||
            item.year == request.seedYear)) {
      return false;
    }
    if (!seen.add('$normalized|${item.year}')) return false;
  }
  return true;
}

/// Teks satu baris bersih: tidak kosong, tanpa spasi
/// tepi, dalam batas, tanpa kontrol/bidi/invisible/
/// karakter tag/lone surrogate.
bool _cleanSingleLine(String text, int maxLength) {
  if (text.isEmpty || text.length > maxLength) return false;
  if (text != text.trim()) return false;
  return _cleanText(text, allowNewline: false);
}

/// Tolak kontrol, bidi, invisible/format, karakter
/// tag, dan lone surrogate (sejalan penolakan nama
/// manifest fondasi dan cue player) agar plugin tidak
/// menyuntik teks menyesatkan ke permukaan metadata
/// nanti. Baris baru hanya sah bila [allowNewline].
bool _cleanText(String text, {required bool allowNewline}) {
  for (final rune in text.runes) {
    // Karakter tag tak terlihat dan variation selector
    // suplemen (sejalan fondasi).
    if ((rune >= 0xe0000 && rune <= 0xe007f) ||
        (rune >= 0xe0100 && rune <= 0xe01ef)) {
      return false;
    }
  }
  for (final unit in text.codeUnits) {
    // Kontrol C0/C1; baris baru hanya bila diizinkan.
    if ((unit < 0x20 && !(allowNewline && unit == 0x0a)) ||
        (unit >= 0x7f && unit <= 0x9f)) {
      return false;
    }
    if (unit >= 0x202a && unit <= 0x202e) return false;
    if (unit >= 0x2066 && unit <= 0x2069) return false;
    // Invisible/format sejalan daftar fondasi, kecuali
    // ZWNJ/ZWJ (200C/200D, dibutuhkan aksara
    // Persia/Arab dan emoji gabungan) dan VS16 (FE0F,
    // presentasi emoji) yang sah di judul/lirik.
    if (unit == 0x00ad ||
        unit == 0x034f ||
        unit == 0x061c ||
        unit == 0x115f ||
        unit == 0x1160 ||
        (unit >= 0x180b && unit <= 0x180e) ||
        unit == 0x200b ||
        unit == 0x200e ||
        unit == 0x200f ||
        unit == 0x2028 ||
        unit == 0x2029 ||
        (unit >= 0x2060 && unit <= 0x2064) ||
        (unit >= 0x206a && unit <= 0x206f) ||
        unit == 0x2800 ||
        unit == 0x3164 ||
        unit == 0xfeff ||
        (unit >= 0xfe00 && unit <= 0xfe0e) ||
        unit == 0xffa0 ||
        (unit >= 0xfff9 && unit <= 0xfffb)) {
      return false;
    }
  }
  // Lone surrogate: pasangan sah D800-DBFF + DC00-DFFF.
  final units = text.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xd800 && unit <= 0xdbff) {
      if (i + 1 >= units.length ||
          units[i + 1] < 0xdc00 ||
          units[i + 1] > 0xdfff) {
        return false;
      }
      i++;
    } else if (unit >= 0xdc00 && unit <= 0xdfff) {
      return false;
    }
  }
  return true;
}
