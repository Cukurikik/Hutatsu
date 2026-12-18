/// Lapisan plugin player di atas fondasi plugin Hutatsu.
///
/// Dart murni: kontrak hook, registry, dan dispatcher
/// subtitle / skip intro-credits / equalizer. Ini BUKAN
/// eksekusi kode pihak ketiga dan BUKAN seam UI/native:
/// hook di sini adalah callback Dart dalam proses yang
/// didaftarkan pemanggil tepercaya sesudah gate fondasi
/// mengizinkan aktivasi. Seam eksekusi nanti wajib
/// membuktikan provenance + hash entry/artefak (caveat
/// fondasi) sebelum menghubungkan kode plugin apa pun
/// ke kontrak ini.
///
/// Data yang menyeberang seam sengaja minimal: posisi,
/// durasi, bahasa subtitle, satu cue subtitle yang
/// sedang ditransformasi, dan parameter EQ. Tidak ada
/// judul, URL media, kredensial, token, atau profil
/// mentah di tipe mana pun di file ini, sehingga hook
/// tidak bisa memintanya lewat kontrak.
///
/// Fail-closed: hanya manifest kind=player yang lolos
/// gate fondasi (identitas termuat, bukan Kids, bukan
/// incognito, NSFW butuh toggle 18+, capability sensitif
/// disetujui per kemampuan terikat manifest persis,
/// sideload butuh peringatan + persetujuan + hash) yang
/// bisa terdaftar, dan setiap dispatch memeriksa ulang
/// konteks runtime. Plugin tidak bisa menyalakan
/// dirinya sendiri melewati gate: registry yang
/// memanggil gate, bukan plugin.
library;

import 'dart:async';

import '../capability/hutatsu_plugin_capability_gate.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';

/// Batas registry dan hasil hook. Semua batas ditegakkan
/// fail-closed: hasil yang melanggar dibuang utuh untuk
/// plugin itu, plugin lain tetap jalan.
const int hutatsuPlayerPluginMaxPlugins = 32;
const int hutatsuPlayerPluginMinPriority = -100;
const int hutatsuPlayerPluginMaxPriority = 100;
const int hutatsuPlayerPluginMaxSubtitleCues = 32;
const int hutatsuPlayerPluginMaxCueTextLength = 500;
const int hutatsuPlayerPluginMaxSkipSegments = 8;

/// Segmen skip terpanjang yang diterima (10 menit);
/// segmen lebih panjang dianggap hasil rusak/serakah.
const int hutatsuPlayerPluginMaxSkipSegmentMs = 10 * 60 * 1000;
const int hutatsuPlayerPluginEqBandCount = 10;
const double hutatsuPlayerPluginEqMinGainDb = -12;
const double hutatsuPlayerPluginEqMaxGainDb = 12;
const double hutatsuPlayerPluginEqMaxPreampDb = 6;
const Duration hutatsuPlayerPluginDefaultHookTimeout =
    Duration(milliseconds: 250);
const Duration hutatsuPlayerPluginMaxHookTimeout =
    Duration(seconds: 2);

enum HutatsuPlayerSkipKind { intro, recap, credits }

enum HutatsuPlayerHookKind { subtitle, skipSegments, equalizer }

/// Alasan pendaftaran ditolak (fail-closed).
enum HutatsuPlayerRegisterReject {
  gateDenied,
  notPlayerKind,
  installActionNotActivation,
  noHooks,
  hookWithoutCapability,
  duplicatePluginId,
  registryFull,
  badPriority,
  badTimeout,
}

/// Alasan dispatch tidak menjalankan hook apa pun.
enum HutatsuPlayerDispatchBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  invalidInput,
}

enum HutatsuPlayerHookFailure {
  threw,
  timedOut,
  invalidResult,
}

class HutatsuPlayerHookDiagnostic {
  const HutatsuPlayerHookDiagnostic({
    required this.pluginId,
    required this.hook,
    required this.failure,
  });

  final String pluginId;
  final HutatsuPlayerHookKind hook;

  /// Hanya jenis kegagalan; pesan exception plugin tidak
  /// pernah disimpan/diteruskan (bisa memuat data
  /// sensitif dari plugin yang rusak).
  final HutatsuPlayerHookFailure failure;
}

/// Satu cue subtitle. Teks dibatasi dan ditolak bila
/// memuat kontrol/bidi/invisible/lone surrogate.
class HutatsuPlayerSubtitleCue {
  const HutatsuPlayerSubtitleCue({
    required this.startMs,
    required this.endMs,
    required this.text,
  });

  final int startMs;
  final int endMs;
  final String text;
}

/// Permintaan subtitle: hanya waktu, bahasa, dan cue
/// yang sedang ditransformasi (boleh null untuk
/// penyedia subtitle). Tanpa judul/URL/profil.
class HutatsuPlayerSubtitleRequest {
  const HutatsuPlayerSubtitleRequest({
    required this.positionMs,
    required this.durationMs,
    required this.languageTag,
    this.currentCue,
  });

  final int positionMs;
  final int durationMs;

  /// Tag bahasa gaya BCP 47, mis. `id`, `en`, `zh-Hant`.
  final String languageTag;
  final HutatsuPlayerSubtitleCue? currentCue;
}

class HutatsuPlayerSubtitleResult {
  HutatsuPlayerSubtitleResult(List<HutatsuPlayerSubtitleCue> cues)
      : cues = List.unmodifiable(cues);

  final List<HutatsuPlayerSubtitleCue> cues;
}

/// Permintaan segmen skip: hanya posisi dan durasi.
class HutatsuPlayerSkipRequest {
  const HutatsuPlayerSkipRequest({
    required this.positionMs,
    required this.durationMs,
  });

  final int positionMs;
  final int durationMs;
}

class HutatsuPlayerSkipSegment {
  const HutatsuPlayerSkipSegment({
    required this.kind,
    required this.startMs,
    required this.endMs,
  });

  final HutatsuPlayerSkipKind kind;
  final int startMs;
  final int endMs;
}

class HutatsuPlayerSkipResult {
  HutatsuPlayerSkipResult(List<HutatsuPlayerSkipSegment> segments)
      : segments = List.unmodifiable(segments);

  final List<HutatsuPlayerSkipSegment> segments;
}

/// Permintaan EQ: hanya gain band saat ini (10 band,
/// dB). Tanpa identitas media/profil.
class HutatsuPlayerEqRequest {
  HutatsuPlayerEqRequest(List<double> currentBandGainsDb)
      : currentBandGainsDb =
            List.unmodifiable(currentBandGainsDb);

  final List<double> currentBandGainsDb;
}

class HutatsuPlayerEqResult {
  HutatsuPlayerEqResult({
    required List<double> bandGainsDb,
    required this.preampDb,
  }) : bandGainsDb = List.unmodifiable(bandGainsDb);

  final List<double> bandGainsDb;
  final double preampDb;
}

typedef HutatsuPlayerSubtitleHook
    = FutureOr<HutatsuPlayerSubtitleResult?> Function(
  HutatsuPlayerSubtitleRequest request,
);
typedef HutatsuPlayerSkipHook
    = FutureOr<HutatsuPlayerSkipResult?> Function(
  HutatsuPlayerSkipRequest request,
);
typedef HutatsuPlayerEqHook
    = FutureOr<HutatsuPlayerEqResult?> Function(
  HutatsuPlayerEqRequest request,
);

/// Kumpulan hook satu plugin player. Hook yang ada
/// wajib ditopang capability manifest: subtitle butuh
/// [HutatsuPluginCapability.subtitleProvide]; skip dan
/// EQ butuh [HutatsuPluginCapability.playbackProvide].
class HutatsuPlayerPluginHooks {
  const HutatsuPlayerPluginHooks({
    this.subtitle,
    this.skipSegments,
    this.equalizer,
  });

  final HutatsuPlayerSubtitleHook? subtitle;
  final HutatsuPlayerSkipHook? skipSegments;
  final HutatsuPlayerEqHook? equalizer;

  bool get isEmpty =>
      subtitle == null && skipSegments == null && equalizer == null;
}

class HutatsuPlayerRegisterResult {
  const HutatsuPlayerRegisterResult.ok()
      : reject = null,
        gateDecision = null;
  const HutatsuPlayerRegisterResult.rejected(
    this.reject, {
    this.gateDecision,
  });

  final HutatsuPlayerRegisterReject? reject;

  /// Keputusan gate fondasi bila [reject] adalah
  /// [HutatsuPlayerRegisterReject.gateDenied].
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
  final HutatsuPlayerPluginHooks hooks;
  final int priority;
  final Duration timeout;

  /// Binding persetujuan saat pendaftaran, dicek
  /// ulang capability gate tiap dispatch.
  final HutatsuPluginConsentBinding? consentBinding;
}

/// Hasil dispatch satu jenis hook: nilai pemenang
/// deterministik (atau null), blokir runtime bila ada,
/// dan diagnostik kegagalan per plugin.
class HutatsuPlayerDispatchResult<T> {
  HutatsuPlayerDispatchResult({
    required this.value,
    required this.block,
    required List<HutatsuPlayerHookDiagnostic> diagnostics,
    required List<String> contributingPluginIds,
  })  : diagnostics = List.unmodifiable(diagnostics),
        contributingPluginIds =
            List.unmodifiable(contributingPluginIds);

  final T? value;
  final HutatsuPlayerDispatchBlock? block;
  final List<HutatsuPlayerHookDiagnostic> diagnostics;

  /// Plugin yang hasilnya dipakai, urutan prioritas.
  final List<String> contributingPluginIds;
  bool get isBlocked => block != null;
}

/// Registry plugin player. Urutan hook deterministik:
/// prioritas menaik (lebih kecil jalan dulu), seri
/// dipecah id plugin leksikografis — urutan pendaftaran
/// tidak memengaruhi hasil.
class HutatsuPlayerPluginRegistry {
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
  HutatsuPlayerRegisterResult register({
    required HutatsuPluginGateContext context,
    required HutatsuPluginGateRequest gateRequest,
    required HutatsuPlayerPluginHooks hooks,
    int priority = 0,
    Duration timeout = hutatsuPlayerPluginDefaultHookTimeout,
  }) {
    final manifest = gateRequest.manifest;
    if (manifest.kind != HutatsuPluginKind.player) {
      return const HutatsuPlayerRegisterResult.rejected(
        HutatsuPlayerRegisterReject.notPlayerKind,
      );
    }
    if (gateRequest.action == HutatsuPluginGateAction.install) {
      return const HutatsuPlayerRegisterResult.rejected(
        HutatsuPlayerRegisterReject.installActionNotActivation,
      );
    }
    if (hooks.isEmpty) {
      return const HutatsuPlayerRegisterResult.rejected(
        HutatsuPlayerRegisterReject.noHooks,
      );
    }
    if (priority < hutatsuPlayerPluginMinPriority ||
        priority > hutatsuPlayerPluginMaxPriority) {
      return const HutatsuPlayerRegisterResult.rejected(
        HutatsuPlayerRegisterReject.badPriority,
      );
    }
    if (timeout <= Duration.zero ||
        timeout > hutatsuPlayerPluginMaxHookTimeout) {
      return const HutatsuPlayerRegisterResult.rejected(
        HutatsuPlayerRegisterReject.badTimeout,
      );
    }
    final capabilities = manifest.capabilities.toSet();
    if (hooks.subtitle != null &&
        !capabilities
            .contains(HutatsuPluginCapability.subtitleProvide)) {
      return const HutatsuPlayerRegisterResult.rejected(
        HutatsuPlayerRegisterReject.hookWithoutCapability,
      );
    }
    if ((hooks.skipSegments != null || hooks.equalizer != null) &&
        !capabilities
            .contains(HutatsuPluginCapability.playbackProvide)) {
      return const HutatsuPlayerRegisterResult.rejected(
        HutatsuPlayerRegisterReject.hookWithoutCapability,
      );
    }
    if (_byId.containsKey(manifest.id)) {
      return const HutatsuPlayerRegisterResult.rejected(
        HutatsuPlayerRegisterReject.duplicatePluginId,
      );
    }
    if (_byId.length >= hutatsuPlayerPluginMaxPlugins) {
      return const HutatsuPlayerRegisterResult.rejected(
        HutatsuPlayerRegisterReject.registryFull,
      );
    }
    final gate = hutatsuPluginGate(context, gateRequest);
    if (!gate.isAllowed) {
      return HutatsuPlayerRegisterResult.rejected(
        HutatsuPlayerRegisterReject.gateDenied,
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
    return const HutatsuPlayerRegisterResult.ok();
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

  /// Plugin yang boleh jalan pada konteks runtime ini:
  /// konteks dicek ulang tiap dispatch sehingga pindah
  /// ke Kids/incognito, identitas lepas, toggle 18+
  /// mati, atau persetujuan sensitif dicabut langsung
  /// mematikan plugin terkait (fail-closed).
  HutatsuPlayerDispatchBlock? _runtimeBlock(
    HutatsuPluginGateContext context,
  ) {
    if (!context.identityLoaded) {
      return HutatsuPlayerDispatchBlock.identityNotLoaded;
    }
    if (context.isKids) {
      return HutatsuPlayerDispatchBlock.kidsProfile;
    }
    if (context.isIncognito) {
      return HutatsuPlayerDispatchBlock.incognito;
    }
    return null;
  }

  bool _activeInContext(
    _Registration registration,
    HutatsuPluginGateContext context,
    HutatsuPluginCapability hook,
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
        hook: hook,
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

  Future<HutatsuPlayerDispatchResult<HutatsuPlayerSubtitleResult>>
      dispatchSubtitle(
    HutatsuPluginGateContext context,
    HutatsuPlayerSubtitleRequest request,
  ) async {
    final block = _runtimeBlock(context) ??
        (_validSubtitleRequest(request)
            ? null
            : HutatsuPlayerDispatchBlock.invalidInput);
    if (block != null) {
      return HutatsuPlayerDispatchResult(
        value: null,
        block: block,
        diagnostics: const [],
        contributingPluginIds: const [],
      );
    }
    final diagnostics = <HutatsuPlayerHookDiagnostic>[];
    for (final registration in _ordered()) {
      final hook = registration.hooks.subtitle;
      if (hook == null ||
          !_activeInContext(
            registration,
            context,
            HutatsuPluginCapability.subtitleProvide,
          )) {
        continue;
      }
      final outcome = await _runHook<HutatsuPlayerSubtitleResult>(
        registration,
        HutatsuPlayerHookKind.subtitle,
        () => hook(request),
        diagnostics,
      );
      if (outcome == null) continue;
      if (!_validSubtitleResult(outcome, request.durationMs)) {
        diagnostics.add(
          HutatsuPlayerHookDiagnostic(
            pluginId: registration.manifest.id,
            hook: HutatsuPlayerHookKind.subtitle,
            failure: HutatsuPlayerHookFailure.invalidResult,
          ),
        );
        continue;
      }
      if (outcome.cues.isEmpty) continue;
      // Hasil sah pertama menurut prioritas menang utuh;
      // cue dari plugin berbeda tidak dicampur.
      return HutatsuPlayerDispatchResult(
        value: outcome,
        block: null,
        diagnostics: diagnostics,
        contributingPluginIds: [registration.manifest.id],
      );
    }
    return HutatsuPlayerDispatchResult(
      value: null,
      block: null,
      diagnostics: diagnostics,
      contributingPluginIds: const [],
    );
  }

  Future<HutatsuPlayerDispatchResult<HutatsuPlayerSkipResult>>
      dispatchSkipSegments(
    HutatsuPluginGateContext context,
    HutatsuPlayerSkipRequest request,
  ) async {
    final block = _runtimeBlock(context) ??
        (_validTimeline(request.positionMs, request.durationMs)
            ? null
            : HutatsuPlayerDispatchBlock.invalidInput);
    if (block != null) {
      return HutatsuPlayerDispatchResult(
        value: null,
        block: block,
        diagnostics: const [],
        contributingPluginIds: const [],
      );
    }
    final diagnostics = <HutatsuPlayerHookDiagnostic>[];
    final accepted = <HutatsuPlayerSkipSegment>[];
    final contributors = <String>[];
    for (final registration in _ordered()) {
      final hook = registration.hooks.skipSegments;
      if (hook == null ||
          !_activeInContext(
            registration,
            context,
            HutatsuPluginCapability.playbackProvide,
          )) {
        continue;
      }
      final outcome = await _runHook<HutatsuPlayerSkipResult>(
        registration,
        HutatsuPlayerHookKind.skipSegments,
        () => hook(request),
        diagnostics,
      );
      if (outcome == null) continue;
      if (!_validSkipResult(outcome, request.durationMs)) {
        diagnostics.add(
          HutatsuPlayerHookDiagnostic(
            pluginId: registration.manifest.id,
            hook: HutatsuPlayerHookKind.skipSegments,
            failure: HutatsuPlayerHookFailure.invalidResult,
          ),
        );
        continue;
      }
      var contributed = false;
      for (final segment in outcome.segments) {
        final overlaps = accepted.any(
          (kept) =>
              segment.startMs < kept.endMs &&
              kept.startMs < segment.endMs,
        );
        if (overlaps) continue;
        if (accepted.length >= hutatsuPlayerPluginMaxSkipSegments) {
          break;
        }
        accepted.add(segment);
        contributed = true;
      }
      if (contributed) contributors.add(registration.manifest.id);
    }
    accepted.sort((a, b) {
      final byStart = a.startMs.compareTo(b.startMs);
      if (byStart != 0) return byStart;
      final byEnd = a.endMs.compareTo(b.endMs);
      if (byEnd != 0) return byEnd;
      return a.kind.name.compareTo(b.kind.name);
    });
    return HutatsuPlayerDispatchResult(
      value: accepted.isEmpty
          ? null
          : HutatsuPlayerSkipResult(accepted),
      block: null,
      diagnostics: diagnostics,
      contributingPluginIds: contributors,
    );
  }

  Future<HutatsuPlayerDispatchResult<HutatsuPlayerEqResult>>
      dispatchEqualizer(
    HutatsuPluginGateContext context,
    HutatsuPlayerEqRequest request,
  ) async {
    final block = _runtimeBlock(context) ??
        (_validEqGains(request.currentBandGainsDb)
            ? null
            : HutatsuPlayerDispatchBlock.invalidInput);
    if (block != null) {
      return HutatsuPlayerDispatchResult(
        value: null,
        block: block,
        diagnostics: const [],
        contributingPluginIds: const [],
      );
    }
    final diagnostics = <HutatsuPlayerHookDiagnostic>[];
    for (final registration in _ordered()) {
      final hook = registration.hooks.equalizer;
      if (hook == null ||
          !_activeInContext(
            registration,
            context,
            HutatsuPluginCapability.playbackProvide,
          )) {
        continue;
      }
      final outcome = await _runHook<HutatsuPlayerEqResult>(
        registration,
        HutatsuPlayerHookKind.equalizer,
        () => hook(request),
        diagnostics,
      );
      if (outcome == null) continue;
      if (!_validEqResult(outcome)) {
        diagnostics.add(
          HutatsuPlayerHookDiagnostic(
            pluginId: registration.manifest.id,
            hook: HutatsuPlayerHookKind.equalizer,
            failure: HutatsuPlayerHookFailure.invalidResult,
          ),
        );
        continue;
      }
      return HutatsuPlayerDispatchResult(
        value: outcome,
        block: null,
        diagnostics: diagnostics,
        contributingPluginIds: [registration.manifest.id],
      );
    }
    return HutatsuPlayerDispatchResult(
      value: null,
      block: null,
      diagnostics: diagnostics,
      contributingPluginIds: const [],
    );
  }

  /// Jalankan satu hook dengan isolasi error + timeout:
  /// plugin yang throw/timeout tidak menjatuhkan player
  /// dan tidak menghalangi plugin berikutnya. CAVEAT:
  /// timeout hanya menahan hook async; hook sinkron
  /// yang memblokir isolate tidak bisa dihentikan dari
  /// sini — seam eksekusi kode pihak ketiga nanti wajib
  /// mengisolasi plugin (mis. isolate/proses terpisah)
  /// sebelum menghubungkannya ke kontrak ini.
  Future<T?> _runHook<T>(
    _Registration registration,
    HutatsuPlayerHookKind kind,
    FutureOr<T?> Function() invoke,
    List<HutatsuPlayerHookDiagnostic> diagnostics,
  ) async {
    try {
      return await Future<T?>.sync(invoke).timeout(
        registration.timeout,
      );
    } on TimeoutException {
      diagnostics.add(
        HutatsuPlayerHookDiagnostic(
          pluginId: registration.manifest.id,
          hook: kind,
          failure: HutatsuPlayerHookFailure.timedOut,
        ),
      );
      return null;
    } catch (_) {
      diagnostics.add(
        HutatsuPlayerHookDiagnostic(
          pluginId: registration.manifest.id,
          hook: kind,
          failure: HutatsuPlayerHookFailure.threw,
        ),
      );
      return null;
    }
  }
}

bool _validTimeline(int positionMs, int durationMs) =>
    durationMs > 0 && positionMs >= 0 && positionMs <= durationMs;

final RegExp _languageTagPattern =
    RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$');

bool _validSubtitleRequest(HutatsuPlayerSubtitleRequest request) {
  if (!_validTimeline(request.positionMs, request.durationMs)) {
    return false;
  }
  if (request.languageTag.length > 35 ||
      !_languageTagPattern.hasMatch(request.languageTag)) {
    return false;
  }
  final cue = request.currentCue;
  if (cue != null && !_validCue(cue, request.durationMs)) {
    return false;
  }
  return true;
}

bool _validCue(HutatsuPlayerSubtitleCue cue, int durationMs) {
  if (cue.startMs < 0 ||
      cue.endMs <= cue.startMs ||
      cue.endMs > durationMs) {
    return false;
  }
  if (cue.text.isEmpty ||
      cue.text.length > hutatsuPlayerPluginMaxCueTextLength) {
    return false;
  }
  return _cleanCueText(cue.text);
}

/// Tolak kontrol, bidi, invisible/format, dan lone
/// surrogate di teks cue (sejalan penolakan nama
/// manifest fondasi) agar plugin tidak menyuntik teks
/// menyesatkan ke permukaan subtitle nanti.
bool _cleanCueText(String text) {
  for (final rune in text.runes) {
    // Karakter tag tak terlihat (E0000-E007F).
    if (rune >= 0xe0000 && rune <= 0xe007f) return false;
  }
  for (final unit in text.codeUnits) {
    // Baris baru sah di cue multi-baris; kontrol lain
    // (termasuk CR/tab) ditolak.
    if ((unit < 0x20 && unit != 0x0a) || unit == 0x7f) {
      return false;
    }
    if (unit >= 0x202a && unit <= 0x202e) return false;
    if (unit >= 0x2066 && unit <= 0x2069) return false;
    // ZWNJ/ZWJ (200C/200D) sah: dibutuhkan aksara
    // Persia/Arab dan emoji gabungan.
    if (unit == 0x200b ||
        unit == 0xfeff ||
        unit == 0x00ad ||
        unit == 0x180e ||
        unit == 0x2060 ||
        unit == 0xfff9 ||
        unit == 0xfffa ||
        unit == 0xfffb) {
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

bool _validSubtitleResult(
  HutatsuPlayerSubtitleResult result,
  int durationMs,
) {
  if (result.cues.length > hutatsuPlayerPluginMaxSubtitleCues) {
    return false;
  }
  var previousEnd = 0;
  for (final cue in result.cues) {
    if (!_validCue(cue, durationMs)) return false;
    // Wajib urut dan tidak tumpang tindih.
    if (cue.startMs < previousEnd) return false;
    previousEnd = cue.endMs;
  }
  return true;
}

bool _validSkipResult(
  HutatsuPlayerSkipResult result,
  int durationMs,
) {
  if (result.segments.length > hutatsuPlayerPluginMaxSkipSegments) {
    return false;
  }
  var previousEnd = 0;
  for (final segment in result.segments) {
    if (segment.startMs < 0 ||
        segment.endMs <= segment.startMs ||
        segment.endMs > durationMs ||
        segment.endMs - segment.startMs >
            hutatsuPlayerPluginMaxSkipSegmentMs) {
      return false;
    }
    if (segment.startMs < previousEnd) return false;
    previousEnd = segment.endMs;
  }
  return true;
}

bool _validEqGains(List<double> gains) {
  if (gains.length != hutatsuPlayerPluginEqBandCount) return false;
  for (final gain in gains) {
    if (!gain.isFinite ||
        gain < hutatsuPlayerPluginEqMinGainDb ||
        gain > hutatsuPlayerPluginEqMaxGainDb) {
      return false;
    }
  }
  return true;
}

bool _validEqResult(HutatsuPlayerEqResult result) {
  if (!_validEqGains(result.bandGainsDb)) return false;
  final preamp = result.preampDb;
  return preamp.isFinite &&
      preamp >= hutatsuPlayerPluginEqMinGainDb &&
      preamp <= hutatsuPlayerPluginEqMaxPreampDb;
}
