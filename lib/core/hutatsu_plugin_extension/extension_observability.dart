/// Telemetri lokal kegagalan ekstensi + laporan health — tahap 8.1.
///
/// Batas keras privasi (fail-closed, bukan sekadar konvensi):
/// - HANYA lokal: modul ini tidak punya network, tidak mengirim
///   apa pun ke mana pun, dan tidak ada jalur egress baru.
///   Serialisasi adalah teks untuk penyimpanan device-local host
///   (di luar backup/sync — kewajiban host saat merge).
/// - NOL teks bebas: API pencatatan hanya menerima enum tertutup
///   + id plugin tervalidasi pola. Judul, query, URL, pesan galat,
///   token, dan kredensial tidak punya field untuk masuk.
///   Id yang tidak cocok pola / mirip kredensial / plugin NSFW
///   diredaksi menjadi bucket agregat tanpa id — tidak disimpan.
/// - Kids / incognito / identitas belum termuat: pencatatan,
///   laporan, serialisasi, dan parse semuanya ditolak/ditahan.
///   Plugin NSFW tanpa toggle 18+ tidak dicatat sama sekali;
///   dengan toggle pun hanya agregat teredaksi.
/// - Waktu dibucket per jam (menit/detik tidak disimpan),
///   retensi maksimum 14 hari, cap 512 event dan 64 plugin
///   berbeda — event tertua terbuang, plugin berlebih teredaksi.
/// - Health jujur: tanpa data, sampel < 3, atau data basi
///   (> 7 hari) statusnya `unknown`, tidak pernah diklaim
///   sehat/rusak dari bukti yang tidak cukup.
library;

import 'dart:convert';

import 'extension_gate.dart';
import 'extension_manifest.dart';
import 'extension_registry.dart';
import 'extension_validation.dart';

/// Cap event tersimpan (ring: tertua terbuang lebih dulu).
const int hutatsuExtPluginTelemetryMaxEvents = 512;

/// Cap plugin berbeda yang boleh punya bucket bernama.
const int hutatsuExtPluginTelemetryMaxPlugins = 64;

/// Retensi maksimum event.
const Duration hutatsuExtPluginTelemetryMaxRetention = Duration(days: 14);

/// Data health lebih tua dari ini dinyatakan basi -> unknown.
const Duration hutatsuExtPluginHealthStaleAfter = Duration(days: 7);

/// Sampel minimum sebelum status selain unknown boleh dinyatakan.
const int hutatsuExtPluginHealthMinSamples = 3;

/// Cap byte teks serialisasi yang boleh di-parse.
const int hutatsuExtPluginTelemetryMaxSerializedBytes = 256 * 1024;

final RegExp _pluginIdPattern = RegExp(r'^[a-z0-9][a-z0-9._-]{1,79}$');

/// Hasil satu operasi ekstensi yang dicatat.
enum HutatsuExtPluginTelemetryOutcome { success, failure, blocked }

/// Fase operasi (enum tertutup, selaras gate/dispatch/katalog).
enum HutatsuExtPluginTelemetryPhase {
  install,
  activate,
  sideload,
  runtime,
  dispatch,
  catalogPlan,
  indexParse,
  manifestParse,
  healthCheck,
}

/// Jenis kegagalan (enum tertutup; `none` hanya untuk success).
enum HutatsuExtPluginFailureKind {
  none,
  gateBlocked,
  hookError,
  hookTimeout,
  invalidOutput,
  siteMismatch,
  notActive,
  manifestInvalid,
  indexInvalid,
  catalogRejected,
  rateLimited,
  httpBlocked,
  httpClientError,
  httpServerError,
  networkError,
  unknown,
}

/// Hasil upaya mencatat satu event.
enum HutatsuExtPluginTelemetryRecordResult {
  recorded,
  recordedRedacted,
  droppedIdentityNotLoaded,
  droppedKids,
  droppedIncognito,
  droppedNsfwToggleOff,
  droppedInvalidCombination,
  droppedStale,
  droppedFuture,
}

/// Status health satu plugin / keseluruhan.
enum HutatsuExtPluginHealthStatus {
  unknown,
  healthy,
  degraded,
  failing,
  blocked,
}

/// Keyakinan status health berdasarkan jumlah sampel segar.
enum HutatsuExtPluginHealthConfidence { none, low, medium, high }

/// Satu event telemetri. Hanya dibuat ledger/parse tervalidasi.
class HutatsuExtPluginTelemetryEvent {
  const HutatsuExtPluginTelemetryEvent._({
    required this.pluginId,
    required this.category,
    required this.capability,
    required this.phase,
    required this.outcome,
    required this.failureKind,
    required this.gateReason,
    required this.hourEpoch,
  });

  /// Id plugin tervalidasi, atau null = bucket teredaksi
  /// (NSFW / id tidak layak / plugin berlebih di atas cap).
  final String? pluginId;
  final HutatsuExtPluginCategory category;
  final HutatsuExtPluginCapability? capability;
  final HutatsuExtPluginTelemetryPhase phase;
  final HutatsuExtPluginTelemetryOutcome outcome;
  final HutatsuExtPluginFailureKind failureKind;
  final HutatsuExtPluginGateReason? gateReason;

  /// Jam epoch UTC (floor). Menit/detik tidak pernah disimpan.
  final int hourEpoch;

  bool get redacted => pluginId == null;

  @override
  bool operator ==(Object other) =>
      other is HutatsuExtPluginTelemetryEvent &&
      other.pluginId == pluginId &&
      other.category == category &&
      other.capability == capability &&
      other.phase == phase &&
      other.outcome == outcome &&
      other.failureKind == failureKind &&
      other.gateReason == gateReason &&
      other.hourEpoch == hourEpoch;

  @override
  int get hashCode => Object.hash(pluginId, category, capability, phase,
      outcome, failureKind, gateReason, hourEpoch);
}

/// Agregat health satu plugin (atau bucket teredaksi).
class HutatsuExtPluginHealthEntry {
  const HutatsuExtPluginHealthEntry({
    required this.pluginId,
    required this.status,
    required this.confidence,
    required this.total,
    required this.successes,
    required this.failures,
    required this.blocked,
    required this.lastHourEpoch,
    required this.lastFailureKind,
    required this.byFailureKind,
  });

  /// Null hanya untuk bucket teredaksi.
  final String? pluginId;
  final HutatsuExtPluginHealthStatus status;
  final HutatsuExtPluginHealthConfidence confidence;
  final int total;
  final int successes;
  final int failures;
  final int blocked;

  /// Jam epoch event terakhir, null bila tidak ada data.
  final int? lastHourEpoch;

  /// Jenis kegagalan terakhir (bukan `none`), null bila belum ada.
  final HutatsuExtPluginFailureKind? lastFailureKind;

  /// Hitungan per jenis kegagalan (tanpa `none`), tak bisa dimutasi.
  final Map<HutatsuExtPluginFailureKind, int> byFailureKind;

  /// Rasio gagal+blocked; null bila total 0 (tidak dikarang 0/1).
  double? get failureRate =>
      total == 0 ? null : (failures + blocked) / total;
}

/// Laporan health lokal. Bila [suppressed], tidak ada data apa pun
/// yang dibocorkan (Kids/incognito/identitas belum termuat).
class HutatsuExtPluginHealthReport {
  const HutatsuExtPluginHealthReport({
    required this.suppressed,
    required this.generatedHourEpoch,
    required this.overallStatus,
    required this.totalEvents,
    required this.entries,
    required this.redactedEntry,
  });

  final bool suppressed;
  final int generatedHourEpoch;

  /// Status terburuk di antara bucket bersampel cukup & segar;
  /// `unknown` bila tidak ada bucket yang layak dinilai.
  final HutatsuExtPluginHealthStatus overallStatus;
  final int totalEvents;

  /// Entri per plugin bernama, terurut id; tak bisa dimutasi.
  final List<HutatsuExtPluginHealthEntry> entries;

  /// Bucket teredaksi (NSFW/id tak layak/berlebih), null bila kosong.
  final HutatsuExtPluginHealthEntry? redactedEntry;
}

int _hourEpochOf(DateTime instant) =>
    instant.toUtc().millisecondsSinceEpoch ~/ Duration.millisecondsPerHour;

bool _contextSuppressed(HutatsuExtPluginGateContext context) =>
    !context.identityLoaded || context.isKids || context.incognito;

bool _combinationValid(
  HutatsuExtPluginTelemetryOutcome outcome,
  HutatsuExtPluginFailureKind kind,
  HutatsuExtPluginGateReason? gateReason,
) {
  if (gateReason == HutatsuExtPluginGateReason.allowed) return false;
  if (gateReason != null &&
      kind != HutatsuExtPluginFailureKind.gateBlocked) {
    return false;
  }
  switch (outcome) {
    case HutatsuExtPluginTelemetryOutcome.success:
      return kind == HutatsuExtPluginFailureKind.none && gateReason == null;
    case HutatsuExtPluginTelemetryOutcome.blocked:
      return kind == HutatsuExtPluginFailureKind.gateBlocked ||
          kind == HutatsuExtPluginFailureKind.httpBlocked ||
          kind == HutatsuExtPluginFailureKind.rateLimited;
    case HutatsuExtPluginTelemetryOutcome.failure:
      return kind != HutatsuExtPluginFailureKind.none &&
          kind != HutatsuExtPluginFailureKind.gateBlocked;
  }
}

/// Id layak disimpan apa adanya, atau null untuk diredaksi.
/// Id mirip kredensial tidak pernah disimpan walau cocok pola.
String? _storablePluginId(String pluginId) {
  if (!_pluginIdPattern.hasMatch(pluginId)) return null;
  if (hutatsuExtPluginFieldIsCredential(pluginId)) return null;
  return pluginId;
}

/// Ledger telemetri lokal ekstensi. Satu instance per profil
/// dewasa; host wajib [clear] saat ganti profil / masuk Kids /
/// incognito, dan menyimpan serialisasi hanya device-local
/// di luar backup/sync.
class HutatsuExtPluginTelemetryLedger {
  HutatsuExtPluginTelemetryLedger({
    int maxEvents = hutatsuExtPluginTelemetryMaxEvents,
    int maxPlugins = hutatsuExtPluginTelemetryMaxPlugins,
    Duration retention = hutatsuExtPluginTelemetryMaxRetention,
  })  : _maxEvents = maxEvents,
        _maxPlugins = maxPlugins,
        _retention = retention {
    if (maxEvents < 1 || maxEvents > hutatsuExtPluginTelemetryMaxEvents) {
      throw ArgumentError.value(maxEvents, 'maxEvents');
    }
    if (maxPlugins < 1 || maxPlugins > hutatsuExtPluginTelemetryMaxPlugins) {
      throw ArgumentError.value(maxPlugins, 'maxPlugins');
    }
    if (retention < const Duration(hours: 1) ||
        retention > hutatsuExtPluginTelemetryMaxRetention) {
      throw ArgumentError.value(retention, 'retention');
    }
  }

  final int _maxEvents;
  final int _maxPlugins;
  final Duration _retention;
  final List<HutatsuExtPluginTelemetryEvent> _events =
      <HutatsuExtPluginTelemetryEvent>[];

  /// Salinan event tak bisa dimutasi pemanggil.
  List<HutatsuExtPluginTelemetryEvent> get events =>
      List<HutatsuExtPluginTelemetryEvent>.unmodifiable(_events);

  int get length => _events.length;

  void clear() => _events.clear();

  /// Hapus event satu plugin bernama (bucket teredaksi tidak
  /// bisa ditarget per plugin — gunakan [clear]).
  void clearForPlugin(String pluginId) {
    final storable = _storablePluginId(pluginId);
    if (storable == null) return;
    _events.removeWhere((event) => event.pluginId == storable);
  }

  void _prune(DateTime now) {
    final cutoffHour = _hourEpochOf(now.subtract(_retention));
    _events.removeWhere((event) => event.hourEpoch < cutoffHour);
  }

  /// Catat satu hasil operasi. Tidak menerima teks bebas apa pun.
  HutatsuExtPluginTelemetryRecordResult record({
    required HutatsuExtPluginGateContext context,
    required String pluginId,
    required HutatsuExtPluginCategory category,
    required HutatsuExtPluginTelemetryPhase phase,
    required HutatsuExtPluginTelemetryOutcome outcome,
    required HutatsuExtPluginFailureKind failureKind,
    HutatsuExtPluginCapability? capability,
    HutatsuExtPluginGateReason? gateReason,
    bool nsfw = false,
    DateTime? at,
    DateTime? now,
  }) {
    if (!context.identityLoaded) {
      return HutatsuExtPluginTelemetryRecordResult.droppedIdentityNotLoaded;
    }
    if (context.isKids) {
      return HutatsuExtPluginTelemetryRecordResult.droppedKids;
    }
    if (context.incognito) {
      return HutatsuExtPluginTelemetryRecordResult.droppedIncognito;
    }
    if (nsfw && !context.adultToggleEnabled) {
      return HutatsuExtPluginTelemetryRecordResult.droppedNsfwToggleOff;
    }
    if (!_combinationValid(outcome, failureKind, gateReason)) {
      return HutatsuExtPluginTelemetryRecordResult.droppedInvalidCombination;
    }
    final nowUtc = (now ?? DateTime.now()).toUtc();
    final atUtc = (at ?? nowUtc).toUtc();
    if (atUtc.isAfter(nowUtc.add(const Duration(minutes: 5)))) {
      return HutatsuExtPluginTelemetryRecordResult.droppedFuture;
    }
    if (atUtc.isBefore(nowUtc.subtract(_retention))) {
      return HutatsuExtPluginTelemetryRecordResult.droppedStale;
    }
    _prune(nowUtc);

    String? storedId = nsfw ? null : _storablePluginId(pluginId);
    if (storedId != null) {
      final known = <String>{
        for (final event in _events)
          if (event.pluginId != null) event.pluginId!,
      };
      if (!known.contains(storedId) && known.length >= _maxPlugins) {
        storedId = null;
      }
    }
    _events.add(HutatsuExtPluginTelemetryEvent._(
      pluginId: storedId,
      category: category,
      capability: capability,
      phase: phase,
      outcome: outcome,
      failureKind: failureKind,
      gateReason: gateReason,
      hourEpoch: _hourEpochOf(atUtc),
    ));
    while (_events.length > _maxEvents) {
      var oldestIndex = 0;
      for (var i = 1; i < _events.length; i++) {
        if (_events[i].hourEpoch < _events[oldestIndex].hourEpoch) {
          oldestIndex = i;
        }
      }
      _events.removeAt(oldestIndex);
    }
    return storedId == null
        ? HutatsuExtPluginTelemetryRecordResult.recordedRedacted
        : HutatsuExtPluginTelemetryRecordResult.recorded;
  }

  /// Catat keputusan gate dari manifest (id/kategori/nsfw saja;
  /// nama/judul/URL manifest tidak pernah ikut).
  HutatsuExtPluginTelemetryRecordResult recordGateDecision({
    required HutatsuExtPluginGateContext context,
    required HutatsuExtPluginManifest manifest,
    required HutatsuExtPluginGateMode mode,
    required HutatsuExtPluginGateDecision decision,
    HutatsuExtPluginCapability? capability,
    DateTime? at,
    DateTime? now,
  }) {
    final phase = switch (mode) {
      HutatsuExtPluginGateMode.install =>
        HutatsuExtPluginTelemetryPhase.install,
      HutatsuExtPluginGateMode.activate =>
        HutatsuExtPluginTelemetryPhase.activate,
      HutatsuExtPluginGateMode.sideload =>
        HutatsuExtPluginTelemetryPhase.sideload,
      HutatsuExtPluginGateMode.runtime =>
        HutatsuExtPluginTelemetryPhase.runtime,
    };
    if (decision.allowed &&
        decision.reason == HutatsuExtPluginGateReason.allowed) {
      return record(
        context: context,
        pluginId: manifest.id,
        category: manifest.site.category,
        phase: phase,
        outcome: HutatsuExtPluginTelemetryOutcome.success,
        failureKind: HutatsuExtPluginFailureKind.none,
        capability: capability,
        nsfw: manifest.nsfw,
        at: at,
        now: now,
      );
    }
    return record(
      context: context,
      pluginId: manifest.id,
      category: manifest.site.category,
      phase: phase,
      outcome: HutatsuExtPluginTelemetryOutcome.blocked,
      failureKind: HutatsuExtPluginFailureKind.gateBlocked,
      capability: capability,
      gateReason: decision.reason,
      nsfw: manifest.nsfw,
      at: at,
      now: now,
    );
  }

  /// Catat diagnostik dispatch registry (jenis saja, tanpa isi).
  HutatsuExtPluginTelemetryRecordResult recordDiagnostic({
    required HutatsuExtPluginGateContext context,
    required HutatsuExtPluginManifest manifest,
    required HutatsuExtPluginDiagnostic diagnostic,
    HutatsuExtPluginCapability? capability,
    DateTime? at,
    DateTime? now,
  }) {
    // Diagnostik plugin lain tidak boleh dicatat atas nama
    // manifest ini.
    if (diagnostic.pluginId != manifest.id) {
      return HutatsuExtPluginTelemetryRecordResult.droppedInvalidCombination;
    }
    final (outcome, kind) = switch (diagnostic.kind) {
      HutatsuExtPluginDiagnosticKind.gateBlocked => (
          HutatsuExtPluginTelemetryOutcome.blocked,
          HutatsuExtPluginFailureKind.gateBlocked
        ),
      HutatsuExtPluginDiagnosticKind.siteMismatch => (
          HutatsuExtPluginTelemetryOutcome.failure,
          HutatsuExtPluginFailureKind.siteMismatch
        ),
      HutatsuExtPluginDiagnosticKind.invalidOutput => (
          HutatsuExtPluginTelemetryOutcome.failure,
          HutatsuExtPluginFailureKind.invalidOutput
        ),
      HutatsuExtPluginDiagnosticKind.hookError => (
          HutatsuExtPluginTelemetryOutcome.failure,
          HutatsuExtPluginFailureKind.hookError
        ),
      HutatsuExtPluginDiagnosticKind.hookTimeout => (
          HutatsuExtPluginTelemetryOutcome.failure,
          HutatsuExtPluginFailureKind.hookTimeout
        ),
      HutatsuExtPluginDiagnosticKind.notActive => (
          HutatsuExtPluginTelemetryOutcome.failure,
          HutatsuExtPluginFailureKind.notActive
        ),
    };
    return record(
      context: context,
      pluginId: manifest.id,
      category: manifest.site.category,
      phase: HutatsuExtPluginTelemetryPhase.dispatch,
      outcome: outcome,
      failureKind: kind,
      capability: capability,
      nsfw: manifest.nsfw,
      at: at,
      now: now,
    );
  }

  HutatsuExtPluginHealthEntry _entryFor(
    String? pluginId,
    List<HutatsuExtPluginTelemetryEvent> bucket,
    DateTime nowUtc,
  ) {
    var successes = 0;
    var failures = 0;
    var blocked = 0;
    int? lastHour;
    HutatsuExtPluginFailureKind? lastFailureKind;
    var lastFailureHour = -1;
    final byKind = <HutatsuExtPluginFailureKind, int>{};
    for (final event in bucket) {
      switch (event.outcome) {
        case HutatsuExtPluginTelemetryOutcome.success:
          successes++;
        case HutatsuExtPluginTelemetryOutcome.failure:
          failures++;
        case HutatsuExtPluginTelemetryOutcome.blocked:
          blocked++;
      }
      if (lastHour == null || event.hourEpoch > lastHour) {
        lastHour = event.hourEpoch;
      }
      if (event.failureKind != HutatsuExtPluginFailureKind.none) {
        byKind[event.failureKind] = (byKind[event.failureKind] ?? 0) + 1;
        if (event.hourEpoch >= lastFailureHour) {
          lastFailureHour = event.hourEpoch;
          lastFailureKind = event.failureKind;
        }
      }
    }
    final total = bucket.length;
    final staleCutoffHour =
        _hourEpochOf(nowUtc.subtract(hutatsuExtPluginHealthStaleAfter));
    final fresh = lastHour != null && lastHour >= staleCutoffHour;
    var status = HutatsuExtPluginHealthStatus.unknown;
    var confidence = HutatsuExtPluginHealthConfidence.none;
    if (total >= hutatsuExtPluginHealthMinSamples && fresh) {
      confidence = total >= 20
          ? HutatsuExtPluginHealthConfidence.high
          : total >= 8
              ? HutatsuExtPluginHealthConfidence.medium
              : HutatsuExtPluginHealthConfidence.low;
      final badRate = (failures + blocked) / total;
      if (blocked / total >= 0.5) {
        status = HutatsuExtPluginHealthStatus.blocked;
      } else if (badRate >= 0.8) {
        status = HutatsuExtPluginHealthStatus.failing;
      } else if (badRate >= 0.34) {
        status = HutatsuExtPluginHealthStatus.degraded;
      } else {
        status = HutatsuExtPluginHealthStatus.healthy;
      }
    } else if (total > 0 && fresh) {
      confidence = HutatsuExtPluginHealthConfidence.low;
    }
    return HutatsuExtPluginHealthEntry(
      pluginId: pluginId,
      status: status,
      confidence: confidence,
      total: total,
      successes: successes,
      failures: failures,
      blocked: blocked,
      lastHourEpoch: lastHour,
      lastFailureKind: lastFailureKind,
      byFailureKind:
          Map<HutatsuExtPluginFailureKind, int>.unmodifiable(byKind),
    );
  }

  /// Laporan health lokal. [knownPluginIds] yang tidak punya
  /// event tetap tampil `unknown` total 0 — tidak dikarang sehat.
  /// Id tak layak di daftar dikenal diabaikan, tidak diecho.
  HutatsuExtPluginHealthReport report({
    required HutatsuExtPluginGateContext context,
    Iterable<String> knownPluginIds = const <String>[],
    DateTime? now,
  }) {
    final nowUtc = (now ?? DateTime.now()).toUtc();
    if (_contextSuppressed(context)) {
      return HutatsuExtPluginHealthReport(
        suppressed: true,
        generatedHourEpoch: _hourEpochOf(nowUtc),
        overallStatus: HutatsuExtPluginHealthStatus.unknown,
        totalEvents: 0,
        entries: const <HutatsuExtPluginHealthEntry>[],
        redactedEntry: null,
      );
    }
    _prune(nowUtc);
    final buckets = <String, List<HutatsuExtPluginTelemetryEvent>>{};
    final redactedBucket = <HutatsuExtPluginTelemetryEvent>[];
    for (final event in _events) {
      final id = event.pluginId;
      if (id == null) {
        redactedBucket.add(event);
      } else {
        buckets.putIfAbsent(id, () => <HutatsuExtPluginTelemetryEvent>[])
            .add(event);
      }
    }
    final known = <String>{};
    var scanned = 0;
    for (final raw in knownPluginIds) {
      if (++scanned > hutatsuExtPluginTelemetryMaxEvents) break;
      if (buckets.length + known.length >= _maxPlugins &&
          !buckets.containsKey(raw)) {
        continue;
      }
      final storable = _storablePluginId(raw);
      if (storable != null) known.add(storable);
    }
    final ids = <String>{...buckets.keys, ...known}.toList()..sort();
    final entries = <HutatsuExtPluginHealthEntry>[
      for (final id in ids)
        _entryFor(
            id, buckets[id] ?? const <HutatsuExtPluginTelemetryEvent>[],
            nowUtc),
    ];
    final redactedEntry = redactedBucket.isEmpty
        ? null
        : _entryFor(null, redactedBucket, nowUtc);

    var overall = HutatsuExtPluginHealthStatus.unknown;
    const severity = <HutatsuExtPluginHealthStatus, int>{
      HutatsuExtPluginHealthStatus.unknown: 0,
      HutatsuExtPluginHealthStatus.healthy: 1,
      HutatsuExtPluginHealthStatus.degraded: 2,
      HutatsuExtPluginHealthStatus.blocked: 3,
      HutatsuExtPluginHealthStatus.failing: 4,
    };
    for (final entry in <HutatsuExtPluginHealthEntry>[
      ...entries,
      ?redactedEntry,
    ]) {
      if (entry.status != HutatsuExtPluginHealthStatus.unknown &&
          severity[entry.status]! > severity[overall]!) {
        overall = entry.status;
      }
    }
    return HutatsuExtPluginHealthReport(
      suppressed: false,
      generatedHourEpoch: _hourEpochOf(nowUtc),
      overallStatus: overall,
      totalEvents: _events.length,
      entries: List<HutatsuExtPluginHealthEntry>.unmodifiable(entries),
      redactedEntry: redactedEntry,
    );
  }

  /// Serialisasi device-local. Null bila konteks tertekan
  /// (Kids/incognito/identitas) — tidak ada ekspor diam-diam.
  String? serialize({
    required HutatsuExtPluginGateContext context,
    DateTime? now,
  }) {
    if (_contextSuppressed(context)) return null;
    final nowUtc = (now ?? DateTime.now()).toUtc();
    _prune(nowUtc);
    return jsonEncode(<String, Object?>{
      'schemaVersion': 1,
      'events': <Map<String, Object?>>[
        for (final event in _events)
          <String, Object?>{
            'pluginId': event.pluginId,
            'category': event.category.name,
            'capability': event.capability?.name,
            'phase': event.phase.name,
            'outcome': event.outcome.name,
            'failureKind': event.failureKind.name,
            'gateReason': event.gateReason?.name,
            'hourEpoch': event.hourEpoch,
          },
      ],
    });
  }

  /// Parse serialisasi ketat: field tertutup, kunci duplikat /
  /// kredensial / tak dikenal, enum asing, tipe salah, event
  /// basi/masa depan, atau cap berlebih -> null utuh, tidak
  /// pernah setengah dimuat. Konteks tertekan -> null.
  static HutatsuExtPluginTelemetryLedger? parse(
    String text, {
    required HutatsuExtPluginGateContext context,
    DateTime? now,
    int maxEvents = hutatsuExtPluginTelemetryMaxEvents,
    int maxPlugins = hutatsuExtPluginTelemetryMaxPlugins,
    Duration retention = hutatsuExtPluginTelemetryMaxRetention,
  }) {
    if (_contextSuppressed(context)) return null;
    if (text.startsWith('\uFEFF')) return null;
    if (utf8.encode(text).length >
        hutatsuExtPluginTelemetryMaxSerializedBytes) {
      return null;
    }
    if (hutatsuExtPluginJsonHasDuplicateKeys(text)) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, Object?>) return null;
    if (decoded.length != 2 ||
        !decoded.containsKey('schemaVersion') ||
        !decoded.containsKey('events')) {
      return null;
    }
    if (decoded['schemaVersion'] != 1) return null;
    final rawEvents = decoded['events'];
    if (rawEvents is! List<Object?>) return null;

    final HutatsuExtPluginTelemetryLedger ledger;
    try {
      ledger = HutatsuExtPluginTelemetryLedger(
        maxEvents: maxEvents,
        maxPlugins: maxPlugins,
        retention: retention,
      );
    } on ArgumentError {
      return null;
    }
    if (rawEvents.length > ledger._maxEvents) return null;

    final nowUtc = (now ?? DateTime.now()).toUtc();
    final cutoffHour = _hourEpochOf(nowUtc.subtract(ledger._retention));
    final maxHour = _hourEpochOf(nowUtc) + 1;
    const eventFields = <String>{
      'pluginId',
      'category',
      'capability',
      'phase',
      'outcome',
      'failureKind',
      'gateReason',
      'hourEpoch',
    };
    final distinctPlugins = <String>{};
    for (final raw in rawEvents) {
      if (raw is! Map<String, Object?>) return null;
      if (raw.length != eventFields.length ||
          !raw.keys.every(eventFields.contains)) {
        return null;
      }
      final rawId = raw['pluginId'];
      final String? pluginId;
      if (rawId == null) {
        pluginId = null;
      } else if (rawId is String && _storablePluginId(rawId) == rawId) {
        pluginId = rawId;
        distinctPlugins.add(rawId);
        if (distinctPlugins.length > ledger._maxPlugins) return null;
      } else {
        return null;
      }
      final category = _enumByName(
          HutatsuExtPluginCategory.values, raw['category']);
      final phase = _enumByName(
          HutatsuExtPluginTelemetryPhase.values, raw['phase']);
      final outcome = _enumByName(
          HutatsuExtPluginTelemetryOutcome.values, raw['outcome']);
      final failureKind =
          _enumByName(HutatsuExtPluginFailureKind.values, raw['failureKind']);
      final capability = raw['capability'] == null
          ? null
          : _enumByName(
              HutatsuExtPluginCapability.values, raw['capability']);
      if (raw['capability'] != null && capability == null) return null;
      final gateReason = raw['gateReason'] == null
          ? null
          : _enumByName(HutatsuExtPluginGateReason.values, raw['gateReason']);
      if (raw['gateReason'] != null && gateReason == null) return null;
      final hourEpoch = raw['hourEpoch'];
      if (category == null ||
          phase == null ||
          outcome == null ||
          failureKind == null ||
          hourEpoch is! int ||
          hourEpoch < cutoffHour ||
          hourEpoch > maxHour ||
          !_combinationValid(outcome, failureKind, gateReason)) {
        return null;
      }
      ledger._events.add(HutatsuExtPluginTelemetryEvent._(
        pluginId: pluginId,
        category: category,
        capability: capability,
        phase: phase,
        outcome: outcome,
        failureKind: failureKind,
        gateReason: gateReason,
        hourEpoch: hourEpoch,
      ));
    }
    return ledger;
  }
}

T? _enumByName<T extends Enum>(List<T> values, Object? raw) {
  if (raw is! String) return null;
  for (final value in values) {
    if (value.name == raw) return value;
  }
  return null;
}

/// Petakan status HTTP ke jenis kegagalan tertutup. Kode mentah
/// tidak disimpan; 429/403 dibedakan selaras health repo 1.3.
HutatsuExtPluginFailureKind hutatsuExtPluginFailureKindForHttpStatus(
    int statusCode) {
  if (statusCode == 429) return HutatsuExtPluginFailureKind.rateLimited;
  if (statusCode == 401 || statusCode == 403 || statusCode == 451) {
    return HutatsuExtPluginFailureKind.httpBlocked;
  }
  if (statusCode >= 400 && statusCode < 500) {
    return HutatsuExtPluginFailureKind.httpClientError;
  }
  if (statusCode >= 500 && statusCode < 600) {
    return HutatsuExtPluginFailureKind.httpServerError;
  }
  return HutatsuExtPluginFailureKind.unknown;
}
