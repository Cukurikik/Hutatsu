// ignore_for_file: close_sinks, cancel_subscriptions -- baseline F1: sink closed by owner/dispose path analyzer cannot see
/// Wiring host executor deklaratif Ekstensi Terkelola:
/// menyambungkan capability gate per hook (3.2) +
/// kuota runtime (3.3) + rencana immutable ke
/// eksekusi deklaratif terkuota di host produksi.
///
/// Urutan satu invokasi, fail-closed:
/// 1. host belum dispose, konteks profil SEGAR dibaca
///    ulang tiap invokasi (Kids/incognito/identitas/
///    toggle yang berubah sesudah rencana dibuat tetap
///    tertutup; penyedia konteks yang melempar =
///    konteks tidak tersedia, bukan lolos);
/// 2. capability gate 3.2 (identitas/Kids/incognito
///    paling dulu tanpa oracle, opt-in per profil,
///    manifest/URL/blacklist/kanonik, NSFW + konten
///    dewasa vs toggle 18+, hook+pendamping di
///    manifest DAN entry, pin `entrySha256` cocok
///    sebelum daftar hook entry dipercaya, consent
///    binding + persetujuan sensitif per hook);
/// 3. rencana divalidasi host: parameter datar bersih,
///    komunitas wajib pilihan eksplisit pengguna +
///    lewat masa karantina + label belum terverifikasi,
///    target fetch (bila ada) wajib hook pendamping
///    `networkFetch`, HTTPS kanonik persis, host PERSIS
///    host entry/artefak manifest (subdomain lain dan
///    port non-443 ditolak), tanpa query/path
///    kredensial, blacklist ditolak classifier fondasi;
/// 4. interpreter deklaratif host untuk hook wajib
///    terdaftar di registry interpreter (rencana
///    tanpa penafsir tidak mengonsumsi kuota);
///    deskriptor registry hanya memperketat rencana
///    (mode fetch, pendamping wajib, cap parameter,
///    opt-in dewasa per interpreter) dan registry
///    dibekukan saat host dibuat;
/// 5. kuota runtime 3.3 `acquire` (timeout/cap
///    respons/rate-limit/konkurensi/circuit breaker;
///    ekstensi hanya memperketat plafon host, komunitas
///    lebih ketat; fetch ter-proxy di-cap keras
///    2 MiB apa pun policy pemanggil);
/// 6. fetch GET ter-proxy lewat transport host yang
///    disuntik: host tidak pernah menambah header
///    kredensial atas nama ekstensi, redirect tidak
///    diikuti (3xx = gagal), 429 dihormati (tidak ada
///    retry otomatis, `retryAfter` dinyatakan jujur),
///    panjang terdeklarasi di atas cap ditolak sebelum
///    isi dibaca, chunk streaming dihitung lease,
///    deadline lease ditegakkan timer host;
/// 7. konteks segar + capability gate diperiksa ULANG
///    sesudah fetch dan sebelum hasil dinyatakan sukses
///    (flip ke Kids/incognito, toggle mati, atau
///    persetujuan dicabut di tengah jalan membuang byte
///    respons dan hasil interpreter); interpreter
///    deklaratif HOST menafsirkan rencana immutable +
///    byte respons; hasil/gagal dilaporkan ke lease
///    tepat sekali (sukses/failure/timeout/
///    respons-terlalu-besar/batal).
///
/// Yang TIDAK dilakukan modul ini: menjalankan kode
/// pihak ketiga arbitrer dalam bentuk apa pun
/// (QuickJS/DEX/native tahap 4 = gerbang owner, belum
/// disetujui), unduh/pasang ekstensi, network sendiri
/// (transport disuntik pemanggil produksi), atau
/// membuktikan provenance official/community (klaim
/// install manager/index, caveat fondasi). Status dan
/// hasil tidak pernah membawa judul, query, URL,
/// token, atau kredensial: hanya enum tertutup, hook,
/// hitungan, dan sisa tunggu.
library;

import 'dart:async';

import '../capability/hutatsu_plugin_capability_gate.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_url.dart';
import '../runtime_quota/hutatsu_plugin_runtime_quota.dart';
import 'hutatsu_plugin_interpreter_registry.dart';

/// Cap keras respons fetch ter-proxy host: 2 MiB.
const int hutatsuExecutorHostMaxFetchBytes = 2 * 1024 * 1024;

enum HutatsuExecutorHostDecision { succeeded, blocked, failed }

/// Alasan invokasi ditahan sebelum eksekusi.
enum HutatsuExecutorHostBlock {
  disposed,
  contextUnavailable,
  capabilityGate,
  invalidPlan,
  communityNotSelected,
  quarantined,
  unsupportedHook,
  quota,
}

/// Alasan eksekusi yang sudah lolos gate+kuota gagal.
enum HutatsuExecutorHostFailure {
  fetchFailed,
  upstreamRateLimited,
  upstreamStatus,
  responseTooLarge,
  timedOut,
  interpreterFailed,
  cancelled,
}

enum HutatsuExecutorHostState {
  idle,
  running,
  succeeded,
  failed,
  blocked,
  disposed,
}

/// Respons transport host. [body] adalah stream chunk
/// byte; host menghitungnya terhadap cap lease dan
/// membatalkan langganan begitu cap/deadline lewat.
class HutatsuExecutorHostFetchResponse {
  const HutatsuExecutorHostFetchResponse({
    required this.statusCode,
    required this.body,
    this.declaredLength,
    this.retryAfterSeconds,
  });

  final int statusCode;
  final Stream<List<int>> body;

  /// Panjang yang dinyatakan sumber (Content-Length),
  /// bila transport mengetahuinya.
  final int? declaredLength;

  /// Retry-After detik dari hulu (429), bila ada.
  final int? retryAfterSeconds;
}

/// Jenis galat transport tersanitasi. Tidak pernah
/// membawa URL, judul, query, token, header, atau
/// rincian galat asal: hanya enum tertutup ini.
enum HutatsuExecutorTransportErrorKind {
  invalidRequest,
  timedOut,
  cancelled,
  responseTooLarge,
  network,
}

/// Galat transport host yang aman ditampilkan/dicatat:
/// enum + pesan tetap, tanpa isi permintaan/respons.
class HutatsuExecutorTransportException implements Exception {
  const HutatsuExecutorTransportException(this.kind);

  final HutatsuExecutorTransportErrorKind kind;

  String get messageId => switch (kind) {
        HutatsuExecutorTransportErrorKind.invalidRequest =>
          'Permintaan ekstensi tidak sah.',
        HutatsuExecutorTransportErrorKind.timedOut =>
          'Pengambilan data ekstensi melewati batas waktu.',
        HutatsuExecutorTransportErrorKind.cancelled =>
          'Pengambilan data ekstensi dibatalkan.',
        HutatsuExecutorTransportErrorKind.responseTooLarge =>
          'Respons ekstensi melebihi batas ukuran.',
        HutatsuExecutorTransportErrorKind.network =>
          'Pengambilan data ekstensi gagal.',
      };

  @override
  String toString() =>
      'HutatsuExecutorTransportException($kind): $messageId';
}

/// Transport GET ter-proxy milik host. Kontrak:
/// hanya GET ke [url] persis, tanpa header kredensial
/// atas nama ekstensi, tanpa mengikuti redirect,
/// deadline TOTAL [timeout] ditegakkan transport
/// sendiri (header + body, bukan hanya host),
/// [abortSignal] selesai = batalkan permintaan yang
/// sedang berjalan sungguhan (timeout/dispose host),
/// dan tidak mengembalikan lebih dari
/// [maxResponseBytes] yang berguna (host tetap
/// menghitung chunk sendiri). Galat dilempar sebagai
/// [HutatsuExecutorTransportException] tersanitasi.
typedef HutatsuExecutorHostTransport
    = Future<HutatsuExecutorHostFetchResponse> Function(
  Uri url, {
  required Duration timeout,
  required int maxResponseBytes,
  required Future<void> abortSignal,
});

/// Yang diterima interpreter deklaratif host: rencana
/// immutable + byte respons terverifikasi cap (kosong
/// bila rencana tanpa fetch). Interpreter adalah kode
/// HOST terdaftar per hook, bukan kode ekstensi.
class HutatsuExecutorHostInvocation {
  HutatsuExecutorHostInvocation({
    required this.plan,
    required List<int> responseBytes,
  }) : responseBytes = List.unmodifiable(responseBytes);

  final HutatsuExecutorHostPlan plan;
  final List<int> responseBytes;
}

typedef HutatsuExecutorHostInterpreter<T> = FutureOr<T> Function(
  HutatsuExecutorHostInvocation invocation,
);

/// Rencana invokasi immutable dari seam/install
/// manager. Semua set/map disalin defensif: mutasi
/// asal sesudah rencana dibuat tidak mengubah yang
/// diverifikasi gate/kuota.
class HutatsuExecutorHostPlan {
  HutatsuExecutorHostPlan({
    required this.manifest,
    required this.hook,
    required Set<HutatsuPluginCapability> declaredEntryHooks,
    required this.entrySha256Pin,
    required this.entrySha256Actual,
    required this.enabledForProfile,
    required this.provenance,
    this.consentBinding,
    Set<HutatsuPluginCapability> companionHooks = const {},
    this.contentIsAdult = false,
    this.communityExplicitlySelected = false,
    this.quarantineUntilMs,
    this.fetchUrl,
    Map<String, Object> parameters = const {},
    this.quotaRequest = const HutatsuRuntimeQuotaRequest(),
  })  : declaredEntryHooks = Set.unmodifiable(declaredEntryHooks),
        companionHooks = Set.unmodifiable(companionHooks),
        parameters = Map.unmodifiable(parameters);

  final HutatsuPluginManifest manifest;
  final HutatsuPluginCapability hook;

  /// Hook entry deklaratif yang byte-nya menghasilkan
  /// [entrySha256Actual]; pin diperiksa gate sebelum
  /// daftar ini dipercaya.
  final Set<HutatsuPluginCapability> declaredEntryHooks;

  /// Pin `entrySha256` dari index/manifest terverifikasi
  /// (bukan hash byte yang baru diunduh, anti-TOFU).
  final String entrySha256Pin;
  final String entrySha256Actual;

  /// Opt-in eksplisit per profil; terpasang saja tidak
  /// cukup, pemanggil wajib false bila belum tercatat.
  final bool enabledForProfile;

  /// Resmi terkelola otomatis vs komunitas manual
  /// belum terverifikasi (klaim install manager).
  final HutatsuExtensionProvenance provenance;

  final HutatsuPluginConsentBinding? consentBinding;
  final Set<HutatsuPluginCapability> companionHooks;
  final bool contentIsAdult;

  /// Komunitas hanya jalan atas pilihan eksplisit
  /// pengguna; resmi terkelola tidak membutuhkannya.
  final bool communityExplicitlySelected;

  /// Akhir karantina komunitas dalam jam monotonik
  /// host yang sama dengan `nowMs` host (pemanggil
  /// mengonversi sisa karantina wall-clock install
  /// manager menjadi monotonik saat rencana dibuat;
  /// nilai yang sudah lewat = karantina selesai).
  /// Komunitas tanpa catatan karantina (null) ditahan
  /// fail-closed: tidak ada jalan pintas melewati
  /// karantina dengan menghilangkan catatannya.
  final int? quarantineUntilMs;

  /// Target fetch GET ter-proxy opsional. Bila ada,
  /// `networkFetch` wajib jadi pendamping rencana.
  final String? fetchUrl;

  /// Parameter datar string/int/bool untuk interpreter
  /// host; divalidasi ketat sebelum kuota.
  final Map<String, Object> parameters;

  /// Permintaan memperketat kuota dari entry; tidak
  /// pernah bisa melonggarkan plafon host.
  final HutatsuRuntimeQuotaRequest quotaRequest;

  bool get isCommunityUnverified =>
      provenance ==
      HutatsuExtensionProvenance.communityUnverified;
}

/// Hasil satu invokasi. Tidak membawa judul/query/URL/
/// token/kredensial; galat transport/interpreter
/// dinyatakan enum tertutup tanpa rincian asal.
class HutatsuExecutorHostResult<T> {
  const HutatsuExecutorHostResult._(
    this.decision, {
    this.value,
    this.block,
    this.failure,
    this.gateDecision,
    this.quotaDecision,
    this.retryAfterMs,
    this.bytesSeen = 0,
    this.unverifiedCommunityLabel = false,
  });

  final HutatsuExecutorHostDecision decision;
  final T? value;
  final HutatsuExecutorHostBlock? block;
  final HutatsuExecutorHostFailure? failure;
  final HutatsuPluginCapabilityGateDecision? gateDecision;
  final HutatsuRuntimeQuotaDecision? quotaDecision;

  /// Sisa tunggu rate-limit/circuit/karantina/429.
  final int? retryAfterMs;
  final int bytesSeen;

  /// True bila rencana komunitas: UI wajib menampilkan
  /// label belum terverifikasi.
  final bool unverifiedCommunityLabel;

  bool get succeeded =>
      decision == HutatsuExecutorHostDecision.succeeded;

  String get messageId => switch (decision) {
        HutatsuExecutorHostDecision.succeeded =>
          'Operasi ekstensi selesai.',
        HutatsuExecutorHostDecision.blocked => switch (block) {
            HutatsuExecutorHostBlock.disposed =>
              'Executor ekstensi sudah ditutup.',
            HutatsuExecutorHostBlock.contextUnavailable =>
              'Identitas profil belum termuat.',
            HutatsuExecutorHostBlock.capabilityGate =>
              'Operasi ekstensi tidak diizinkan untuk '
                  'profil ini.',
            HutatsuExecutorHostBlock.invalidPlan =>
              'Rencana operasi ekstensi tidak sah.',
            HutatsuExecutorHostBlock.communityNotSelected =>
              'Ekstensi komunitas belum dipilih pengguna.',
            HutatsuExecutorHostBlock.quarantined =>
              'Ekstensi komunitas masih dalam karantina.',
            HutatsuExecutorHostBlock.unsupportedHook =>
              'Operasi ekstensi belum didukung host.',
            HutatsuExecutorHostBlock.quota =>
              'Batas runtime ekstensi tercapai, coba lagi '
                  'nanti.',
            null => 'Operasi ekstensi ditahan.',
          },
        HutatsuExecutorHostDecision.failed => switch (failure) {
            HutatsuExecutorHostFailure.fetchFailed =>
              'Pengambilan data ekstensi gagal.',
            HutatsuExecutorHostFailure.upstreamRateLimited =>
              'Sumber ekstensi membatasi permintaan, coba '
                  'lagi nanti.',
            HutatsuExecutorHostFailure.upstreamStatus =>
              'Sumber ekstensi mengembalikan status gagal.',
            HutatsuExecutorHostFailure.responseTooLarge =>
              'Respons ekstensi melebihi batas ukuran.',
            HutatsuExecutorHostFailure.timedOut =>
              'Operasi ekstensi melewati batas waktu.',
            HutatsuExecutorHostFailure.interpreterFailed =>
              'Operasi ekstensi gagal ditafsirkan host.',
            HutatsuExecutorHostFailure.cancelled =>
              'Operasi ekstensi dibatalkan.',
            null => 'Operasi ekstensi gagal.',
          },
      };
}

/// Status jujur untuk UI: keadaan + hook terakhir +
/// hitungan saja, tanpa isi apa pun.
class HutatsuExecutorHostStatus {
  const HutatsuExecutorHostStatus({
    required this.state,
    required this.inFlight,
    required this.succeededCount,
    required this.failedCount,
    required this.blockedCount,
    this.lastHook,
    this.lastExtensionId,
  });

  final HutatsuExecutorHostState state;
  final int inFlight;
  final int succeededCount;
  final int failedCount;
  final int blockedCount;
  final HutatsuPluginCapability? lastHook;

  /// Id ekstensi terakhir (identifier katalog, bukan
  /// judul/query pengguna).
  final String? lastExtensionId;
}

class _Call {
  final Completer<void> cancelled = Completer<void>();

  /// Selesai saat dispose/timeout: membebaskan await
  /// chunk yang stream-nya macet tanpa pernah tutup,
  /// supaya run() tidak bocor pending selamanya.
  final Completer<void> aborted = Completer<void>();
  StreamSubscription<List<int>>? subscription;
  bool finished = false;

  void abort() {
    if (!aborted.isCompleted) aborted.complete();
  }
}

/// Host executor deklaratif satu proses. Satu host
/// melayani banyak ekstensi; konkurensi/rate-limit/
/// breaker per ekstensi ditegakkan penjaga kuota.
class HutatsuExecutorHost {
  /// Interpreter host diberikan lewat
  /// [interpreterRegistry] (jalur utama) ATAU peta
  /// [interpreters] lama (deskriptor kompatibilitas).
  /// Keduanya sekaligus adalah galat pemrogram host
  /// dan ditolak [ArgumentError]; keduanya kosong =
  /// semua hook `unsupportedHook`. Registry dibekukan
  /// di sini: permukaan interpreter tidak berubah
  /// selama host hidup.
  HutatsuExecutorHost({
    required HutatsuPluginGateContext Function() contextProvider,
    required HutatsuExecutorHostTransport transport,
    Map<HutatsuPluginCapability,
            HutatsuExecutorHostInterpreter<dynamic>>?
        interpreters,
    HutatsuInterpreterRegistry? interpreterRegistry,
    HutatsuRuntimeQuotaGuard? quotaGuard,
    this.policy = const HutatsuRuntimeQuotaPolicy(),
    int Function()? nowMs,
  })  : _contextProvider = contextProvider,
        _transport = transport,
        _registry = _resolveRegistry(
          interpreters,
          interpreterRegistry,
        ),
        _quota = quotaGuard ?? HutatsuRuntimeQuotaGuard(),
        _nowMs = nowMs ?? _defaultNowMs;

  static HutatsuInterpreterRegistry _resolveRegistry(
    Map<HutatsuPluginCapability,
            HutatsuExecutorHostInterpreter<dynamic>>?
        interpreters,
    HutatsuInterpreterRegistry? interpreterRegistry,
  ) {
    if (interpreters != null &&
        interpreterRegistry != null) {
      throw ArgumentError(
        'interpreters dan interpreterRegistry tidak '
        'boleh diberikan bersamaan',
      );
    }
    final registry = interpreterRegistry ??
        HutatsuInterpreterRegistry.fromInterpreters(
          interpreters ?? const {},
        );
    registry.freeze();
    return registry;
  }

  static final Stopwatch _clock = Stopwatch()..start();
  static int _defaultNowMs() => _clock.elapsedMilliseconds;

  final HutatsuPluginGateContext Function() _contextProvider;
  final HutatsuExecutorHostTransport _transport;
  final HutatsuInterpreterRegistry _registry;
  final HutatsuRuntimeQuotaGuard _quota;
  final int Function() _nowMs;

  /// Plafon policy host; fetch tetap di-cap 2 MiB.
  final HutatsuRuntimeQuotaPolicy policy;

  final Set<_Call> _calls = <_Call>{};
  final List<void Function(HutatsuExecutorHostStatus)>
      _listeners = [];
  bool _disposed = false;
  HutatsuExecutorHostState _state = HutatsuExecutorHostState.idle;
  HutatsuPluginCapability? _lastHook;
  String? _lastExtensionId;
  int _succeeded = 0;
  int _failed = 0;
  int _blocked = 0;

  bool get isDisposed => _disposed;

  HutatsuExecutorHostStatus get status =>
      HutatsuExecutorHostStatus(
        state: _disposed
            ? HutatsuExecutorHostState.disposed
            : _state,
        inFlight: _calls.length,
        succeededCount: _succeeded,
        failedCount: _failed,
        blockedCount: _blocked,
        lastHook: _lastHook,
        lastExtensionId: _lastExtensionId,
      );

  /// Status registry interpreter (hook terdaftar +
  /// beku) untuk UI/diagnostik, tanpa isi fungsi.
  HutatsuInterpreterRegistryStatus get interpreterStatus =>
      _registry.status;

  /// Jam monotonik host (ms). Pemanggil UI wajib
  /// memakai jam yang sama ini untuk mengonversi
  /// sisa karantina wall-clock dan sisa tunggu:
  /// jam monotonik lain yang asal mulainya beda
  /// bisa melepas karantina lebih dini.
  int nowMs() => _nowMs();

  /// Status kuota/breaker satu ekstensi untuk UI.
  HutatsuRuntimeQuotaStatus quotaStatus(String extensionId) =>
      _quota.status(extensionId, _nowMs());

  void addListener(
    void Function(HutatsuExecutorHostStatus) listener,
  ) {
    if (_disposed) return;
    _listeners.add(listener);
  }

  void removeListener(
    void Function(HutatsuExecutorHostStatus) listener,
  ) {
    _listeners.remove(listener);
  }

  void _notify() {
    final snapshot = status;
    for (final listener
        in List.of(_listeners)) {
      try {
        listener(snapshot);
      } catch (_) {
        // Listener UI yang melempar tidak menggagalkan
        // operasi host.
      }
    }
  }

  void _record(
    HutatsuExecutorHostState state,
    HutatsuExecutorHostPlan plan,
  ) {
    _state = state;
    _lastHook = plan.hook;
    _lastExtensionId =
        _idPattern.hasMatch(plan.manifest.id) &&
                !plan.manifest.id.contains('..')
            ? plan.manifest.id
            : null;
    switch (state) {
      case HutatsuExecutorHostState.succeeded:
        _succeeded++;
      case HutatsuExecutorHostState.failed:
        _failed++;
      case HutatsuExecutorHostState.blocked:
        _blocked++;
      case HutatsuExecutorHostState.idle:
      case HutatsuExecutorHostState.running:
      case HutatsuExecutorHostState.disposed:
        break;
    }
    _notify();
  }

  /// Tutup host: invokasi berjalan dibatalkan (hasil
  /// dibuang, lease selesai `cancelled`), invokasi
  /// baru ditahan. Idempoten.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final call in List.of(_calls)) {
      call.abort();
      if (!call.cancelled.isCompleted) {
        call.cancelled.complete();
      }
      unawaited(call.subscription?.cancel());
    }
    _listeners.clear();
  }

  static final RegExp _idPattern =
      RegExp(r'^[a-z0-9][a-z0-9._-]{2,127}$');
  static final RegExp _paramKey = RegExp(r'^[a-z][a-z0-9_]{0,63}$');
  static const Set<String> _forbiddenParamKeys = {
    'url',
    'host',
    'headers',
    'header',
    'method',
    'script',
    'code',
    'eval',
    'path',
    'file',
    'token',
    'password',
    'secret',
    'credential',
    'credentials',
    'authorization',
    'cookie',
    'apikey',
    'api_key',
    'session',
  };

  bool _parametersValid(Map<String, Object> parameters) {
    if (parameters.length > 16) return false;
    var total = 0;
    for (final entry in parameters.entries) {
      final key = entry.key;
      if (!_paramKey.hasMatch(key) ||
          _forbiddenParamKeys.contains(key)) {
        return false;
      }
      final value = entry.value;
      if (value is String) {
        if (value.length > 512) return false;
        total += value.length;
        for (var i = 0; i < value.length; i++) {
          final unit = value.codeUnitAt(i);
          if (unit >= 0xd800 && unit <= 0xdbff) {
            // High surrogate wajib berpasangan persis.
            if (i + 1 >= value.length) return false;
            final low = value.codeUnitAt(i + 1);
            if (low < 0xdc00 || low > 0xdfff) return false;
            i++;
            continue;
          }
          // Kontrol, bidi, zero-width, lone low surrogate.
          if (unit < 0x20 ||
              unit == 0x7f ||
              (unit >= 0x202a && unit <= 0x202e) ||
              (unit >= 0x2066 && unit <= 0x2069) ||
              unit == 0x200b ||
              unit == 0xfeff ||
              (unit >= 0xdc00 && unit <= 0xdfff)) {
            return false;
          }
        }
      } else if (value is int || value is bool) {
        total += 8;
      } else {
        return false;
      }
      if (total > 4096) return false;
    }
    return true;
  }

  /// Target fetch sah: HTTPS kanonik persis, host
  /// persis host entry/artefak manifest, port 443.
  Uri? _fetchTarget(HutatsuExecutorHostPlan plan) {
    final raw = plan.fetchUrl;
    if (raw == null) return null;
    if (!plan.companionHooks
        .contains(HutatsuPluginCapability.networkFetch)) {
      return null;
    }
    // Peran homepage: query non-kredensial boleh,
    // query/path kredensial + blacklist ditolak.
    final canonical = hutatsuPluginCanonicalHttpsUrl(
      raw,
      role: HutatsuPluginUrlRole.homepage,
    );
    if (canonical == null || canonical != raw.trim()) {
      return null;
    }
    final target = Uri.tryParse(canonical);
    if (target == null || target.scheme != 'https') {
      return null;
    }
    if (target.hasPort && target.port != 443) return null;
    final allowedHosts = <String>{
      Uri.parse(plan.manifest.entryUrl).host,
      Uri.parse(plan.manifest.artifactUrl).host,
    };
    if (!allowedHosts.contains(target.host)) return null;
    return target;
  }

  /// Deskriptor registry vs rencana: mode fetch,
  /// pendamping wajib, cap parameter, opt-in dewasa.
  bool _descriptorAllows(
    HutatsuInterpreterDescriptor descriptor,
    HutatsuExecutorHostPlan plan,
  ) {
    switch (descriptor.fetchMode) {
      case HutatsuInterpreterFetchMode.never:
        if (plan.fetchUrl != null) return false;
      case HutatsuInterpreterFetchMode.required:
        if (plan.fetchUrl == null) return false;
      case HutatsuInterpreterFetchMode.optional:
        break;
    }
    if (!plan.companionHooks
        .containsAll(descriptor.requiredCompanions)) {
      return false;
    }
    if (plan.parameters.length > descriptor.maxParameters) {
      return false;
    }
    if (plan.contentIsAdult &&
        !descriptor.allowsAdultContent) {
      return false;
    }
    return true;
  }

  /// Jalankan satu rencana immutable sampai selesai,
  /// ditahan, atau gagal jujur. Tidak pernah melempar
  /// untuk rencana/konteks/transport rusak.
  Future<HutatsuExecutorHostResult<T>> execute<T>(
    HutatsuExecutorHostPlan plan,
  ) async {
    HutatsuExecutorHostResult<T> blocked(
      HutatsuExecutorHostBlock block, {
      HutatsuPluginCapabilityGateDecision? gateDecision,
      HutatsuRuntimeQuotaDecision? quotaDecision,
      int? retryAfterMs,
    }) {
      _record(HutatsuExecutorHostState.blocked, plan);
      return HutatsuExecutorHostResult<T>._(
        HutatsuExecutorHostDecision.blocked,
        block: block,
        gateDecision: gateDecision,
        quotaDecision: quotaDecision,
        retryAfterMs: retryAfterMs,
        unverifiedCommunityLabel: plan.isCommunityUnverified,
      );
    }

    if (_disposed) {
      return blocked(HutatsuExecutorHostBlock.disposed);
    }

    final HutatsuPluginGateContext context;
    try {
      context = _contextProvider();
    } catch (_) {
      return blocked(
        HutatsuExecutorHostBlock.contextUnavailable,
      );
    }

    HutatsuPluginCapabilityGateResult gateFor(
      HutatsuPluginGateContext ctx,
    ) {
      return hutatsuPluginCapabilityGate(
        ctx,
        HutatsuPluginCapabilityGateRequest(
          manifest: plan.manifest,
          hook: plan.hook,
          declaredEntryHooks: plan.declaredEntryHooks,
          enabledForProfile: plan.enabledForProfile,
          consentBinding: plan.consentBinding,
          entrySha256Pin: plan.entrySha256Pin,
          entrySha256Actual: plan.entrySha256Actual,
          contentIsAdult: plan.contentIsAdult,
          companionHooks: plan.companionHooks,
        ),
      );
    }

    // 1. Capability gate sebelum apa pun ditafsirkan
    //    dan sebelum kuota dikonsumsi.
    final gate = gateFor(context);
    if (!gate.isAllowed) {
      return blocked(
        HutatsuExecutorHostBlock.capabilityGate,
        gateDecision: gate.decision,
      );
    }

    // 2. Rencana + provenance + karantina.
    if (!_parametersValid(plan.parameters)) {
      return blocked(HutatsuExecutorHostBlock.invalidPlan);
    }
    Uri? fetchTarget;
    if (plan.fetchUrl != null) {
      fetchTarget = _fetchTarget(plan);
      if (fetchTarget == null) {
        return blocked(HutatsuExecutorHostBlock.invalidPlan);
      }
    }
    final now = _nowMs();
    if (plan.isCommunityUnverified) {
      if (!plan.communityExplicitlySelected) {
        return blocked(
          HutatsuExecutorHostBlock.communityNotSelected,
        );
      }
      final until = plan.quarantineUntilMs;
      if (until == null) {
        // Tanpa catatan karantina tidak ada bukti masa
        // karantina lewat: tahan fail-closed.
        return blocked(HutatsuExecutorHostBlock.quarantined);
      }
      if (now < until) {
        return blocked(
          HutatsuExecutorHostBlock.quarantined,
          retryAfterMs: until - now,
        );
      }
    }

    // 3. Interpreter host wajib terdaftar sebelum
    //    kuota; deskriptor registry hanya
    //    memperketat rencana, tidak pernah
    //    melonggarkan gate yang sudah lolos.
    final descriptor = _registry.descriptorFor(plan.hook);
    final interpreter = _registry.interpreterFor(plan.hook);
    if (descriptor == null || interpreter == null) {
      return blocked(HutatsuExecutorHostBlock.unsupportedHook);
    }
    if (!_descriptorAllows(descriptor, plan)) {
      return blocked(HutatsuExecutorHostBlock.invalidPlan);
    }

    // 4. Kuota runtime; fetch di-cap keras 2 MiB.
    final effectivePolicy = fetchTarget == null
        ? policy
        : HutatsuRuntimeQuotaPolicy(
            timeoutMs: policy.timeoutMs,
            maxResponseBytes: policy.maxResponseBytes <
                    hutatsuExecutorHostMaxFetchBytes
                ? policy.maxResponseBytes
                : hutatsuExecutorHostMaxFetchBytes,
            maxCallsPerWindow: policy.maxCallsPerWindow,
            windowMs: policy.windowMs,
            maxConcurrent: policy.maxConcurrent,
            breakerFailureThreshold:
                policy.breakerFailureThreshold,
            breakerOpenMs: policy.breakerOpenMs,
          );
    final quota = _quota.acquire(
      extensionId: plan.manifest.id,
      hook: plan.hook,
      provenance: plan.provenance,
      context: HutatsuRuntimeQuotaContext(
        identityLoaded: context.identityLoaded,
        isKidsProfile: context.isKids,
        isIncognito: context.isIncognito,
        adultToggleEnabled: context.adultToggle18,
        manifestNsfw: plan.manifest.nsfw,
        adultContent: plan.contentIsAdult,
        enabledForProfile: plan.enabledForProfile,
      ),
      nowMs: now,
      policy: effectivePolicy,
      request: plan.quotaRequest,
    );
    if (!quota.allowed || quota.lease == null) {
      return blocked(
        HutatsuExecutorHostBlock.quota,
        quotaDecision: quota.decision,
        retryAfterMs: quota.retryAfterMs,
      );
    }
    final lease = quota.lease!;

    // 5. Eksekusi terkuota: fetch ter-proxy (bila ada)
    //    lalu interpreter host, deadline ditegakkan.
    final call = _Call();
    _calls.add(call);
    _record(HutatsuExecutorHostState.running, plan);

    var settled = false;
    HutatsuExecutorHostResult<T> failed(
      HutatsuExecutorHostFailure failure,
      HutatsuRuntimeQuotaOutcome outcome, {
      int? retryAfterMs,
    }) {
      // Pemenang race pertama yang mencatat; penyelesaian
      // terlambat (timeout/dispose) dibuang tanpa hitungan
      // atau status dobel. Lease sendiri tepat-sekali.
      if (settled) {
        return HutatsuExecutorHostResult<T>._(
          HutatsuExecutorHostDecision.failed,
          failure: failure,
          bytesSeen: lease.bytesSeen,
          unverifiedCommunityLabel:
              plan.isCommunityUnverified,
        );
      }
      settled = true;
      lease.complete(outcome, _nowMs());
      _record(HutatsuExecutorHostState.failed, plan);
      return HutatsuExecutorHostResult<T>._(
        HutatsuExecutorHostDecision.failed,
        failure: failure,
        retryAfterMs: retryAfterMs,
        bytesSeen: lease.bytesSeen,
        unverifiedCommunityLabel: plan.isCommunityUnverified,
      );
    }

    /// Periksa ulang konteks segar + gate sesudah
    /// fetch dan sebelum sukses dinyatakan. Null =
    /// masih diizinkan; selain itu hasil blocked yang
    /// membuang byte/hasil (lease selesai cancelled,
    /// bukan kegagalan breaker ekstensi).
    HutatsuExecutorHostResult<T>? freshGateBlock() {
      if (settled) {
        return HutatsuExecutorHostResult<T>._(
          HutatsuExecutorHostDecision.failed,
          failure: HutatsuExecutorHostFailure.cancelled,
          bytesSeen: lease.bytesSeen,
          unverifiedCommunityLabel:
              plan.isCommunityUnverified,
        );
      }
      final HutatsuPluginGateContext fresh;
      try {
        fresh = _contextProvider();
      } catch (_) {
        settled = true;
        lease.complete(
          HutatsuRuntimeQuotaOutcome.cancelled,
          _nowMs(),
        );
        _record(HutatsuExecutorHostState.blocked, plan);
        return HutatsuExecutorHostResult<T>._(
          HutatsuExecutorHostDecision.blocked,
          block: HutatsuExecutorHostBlock.contextUnavailable,
          bytesSeen: lease.bytesSeen,
          unverifiedCommunityLabel:
              plan.isCommunityUnverified,
        );
      }
      final regate = gateFor(fresh);
      if (regate.isAllowed) return null;
      settled = true;
      lease.complete(
        HutatsuRuntimeQuotaOutcome.cancelled,
        _nowMs(),
      );
      _record(HutatsuExecutorHostState.blocked, plan);
      return HutatsuExecutorHostResult<T>._(
        HutatsuExecutorHostDecision.blocked,
        block: HutatsuExecutorHostBlock.capabilityGate,
        gateDecision: regate.decision,
        bytesSeen: lease.bytesSeen,
        unverifiedCommunityLabel: plan.isCommunityUnverified,
      );
    }

    Future<HutatsuExecutorHostResult<T>> run() async {
      var responseBytes = const <int>[];
      if (fetchTarget != null) {
        final HutatsuExecutorHostFetchResponse response;
        try {
          response = await _transport(
            fetchTarget,
            timeout: Duration(
              milliseconds: lease.remainingMs(_nowMs()),
            ),
            maxResponseBytes: lease.maxResponseBytes,
            abortSignal: call.aborted.future,
          );
        } catch (error) {
          // Rincian galat transport bisa memuat URL/
          // query: tidak pernah diteruskan; hanya jenis
          // tersanitasi yang dipetakan jujur.
          if (error is HutatsuExecutorTransportException) {
            return switch (error.kind) {
              HutatsuExecutorTransportErrorKind
                    .responseTooLarge =>
                failed(
                  HutatsuExecutorHostFailure.responseTooLarge,
                  HutatsuRuntimeQuotaOutcome.responseTooLarge,
                ),
              HutatsuExecutorTransportErrorKind.timedOut =>
                failed(
                  HutatsuExecutorHostFailure.timedOut,
                  HutatsuRuntimeQuotaOutcome.timeout,
                ),
              HutatsuExecutorTransportErrorKind.cancelled =>
                failed(
                  HutatsuExecutorHostFailure.cancelled,
                  HutatsuRuntimeQuotaOutcome.cancelled,
                ),
              HutatsuExecutorTransportErrorKind.invalidRequest ||
              HutatsuExecutorTransportErrorKind.network =>
                failed(
                  HutatsuExecutorHostFailure.fetchFailed,
                  HutatsuRuntimeQuotaOutcome.failure,
                ),
            };
          }
          return failed(
            HutatsuExecutorHostFailure.fetchFailed,
            HutatsuRuntimeQuotaOutcome.failure,
          );
        }
        if (response.statusCode == 429) {
          unawaited(response.body.listen((_) {}).cancel());
          final seconds = response.retryAfterSeconds;
          return failed(
            HutatsuExecutorHostFailure.upstreamRateLimited,
            HutatsuRuntimeQuotaOutcome.failure,
            retryAfterMs: seconds == null
                ? null
                : (seconds < 0
                        ? 0
                        : seconds > 3600
                            ? 3600
                            : seconds) *
                    1000,
          );
        }
        if (response.statusCode != 200) {
          // Termasuk 3xx: redirect tidak diikuti host.
          unawaited(response.body.listen((_) {}).cancel());
          return failed(
            HutatsuExecutorHostFailure.upstreamStatus,
            HutatsuRuntimeQuotaOutcome.failure,
          );
        }
        if (!lease.acceptsDeclaredLength(
          response.declaredLength,
        )) {
          unawaited(response.body.listen((_) {}).cancel());
          return failed(
            HutatsuExecutorHostFailure.responseTooLarge,
            HutatsuRuntimeQuotaOutcome.responseTooLarge,
          );
        }
        final collected = <int>[];
        final done = Completer<HutatsuRuntimeQuotaChunk?>();
        call.subscription = response.body.listen(
          (chunk) {
            final verdict = lease.addChunk(
              chunk.length,
              _nowMs(),
            );
            if (verdict != HutatsuRuntimeQuotaChunk.ok) {
              if (!done.isCompleted) done.complete(verdict);
              unawaited(call.subscription?.cancel());
              return;
            }
            collected.addAll(chunk);
          },
          onError: (Object error) {
            if (!done.isCompleted) {
              done.complete(
                switch (error) {
                  HutatsuExecutorTransportException(
                    kind: HutatsuExecutorTransportErrorKind
                        .responseTooLarge,
                  ) =>
                    HutatsuRuntimeQuotaChunk.responseTooLarge,
                  HutatsuExecutorTransportException(
                    kind: HutatsuExecutorTransportErrorKind
                        .timedOut,
                  ) =>
                    HutatsuRuntimeQuotaChunk.timedOut,
                  _ => HutatsuRuntimeQuotaChunk.invalidChunk,
                },
              );
            }
          },
          onDone: () {
            if (!done.isCompleted) done.complete(null);
          },
          cancelOnError: true,
        );
        final chunkVerdict =
            await Future.any<HutatsuRuntimeQuotaChunk?>([
          done.future,
          // Dispose/timeout membebaskan await ini walau
          // stream macet tanpa tutup; pemenang race
          // utama sudah mencatat hasil akhirnya.
          call.aborted.future.then(
            (_) => HutatsuRuntimeQuotaChunk.invalidChunk,
          ),
        ]);
        if (chunkVerdict ==
            HutatsuRuntimeQuotaChunk.responseTooLarge) {
          return failed(
            HutatsuExecutorHostFailure.responseTooLarge,
            HutatsuRuntimeQuotaOutcome.responseTooLarge,
          );
        }
        if (chunkVerdict ==
            HutatsuRuntimeQuotaChunk.timedOut) {
          return failed(
            HutatsuExecutorHostFailure.timedOut,
            HutatsuRuntimeQuotaOutcome.timeout,
          );
        }
        if (chunkVerdict != null) {
          return failed(
            HutatsuExecutorHostFailure.fetchFailed,
            HutatsuRuntimeQuotaOutcome.failure,
          );
        }
        responseBytes = collected;
      }

      // Flip profil/persetujuan selama fetch: byte
      // respons tidak sampai ke interpreter.
      final afterFetch = freshGateBlock();
      if (afterFetch != null) return afterFetch;

      final dynamic value;
      try {
        value = await interpreter(
          HutatsuExecutorHostInvocation(
            plan: plan,
            responseBytes: responseBytes,
          ),
        );
      } catch (_) {
        return failed(
          HutatsuExecutorHostFailure.interpreterFailed,
          HutatsuRuntimeQuotaOutcome.failure,
        );
      }
      if (value is! T) {
        return failed(
          HutatsuExecutorHostFailure.interpreterFailed,
          HutatsuRuntimeQuotaOutcome.failure,
        );
      }
      // Flip selama interpreter berjalan: hasil
      // dibuang, tidak dinyatakan sukses ke profil
      // yang kini terlarang.
      final afterInterpret = freshGateBlock();
      if (afterInterpret != null) return afterInterpret;
      settled = true;
      lease.complete(
        HutatsuRuntimeQuotaOutcome.success,
        _nowMs(),
      );
      _record(HutatsuExecutorHostState.succeeded, plan);
      return HutatsuExecutorHostResult<T>._(
        HutatsuExecutorHostDecision.succeeded,
        value: value,
        bytesSeen: lease.bytesSeen,
        unverifiedCommunityLabel: plan.isCommunityUnverified,
      );
    }

    final timeoutCompleter =
        Completer<HutatsuExecutorHostResult<T>>();
    final timer = Timer(
      Duration(milliseconds: lease.remainingMs(_nowMs())),
      () {
        call.abort();
        unawaited(call.subscription?.cancel());
        if (!timeoutCompleter.isCompleted) {
          timeoutCompleter.complete(
            failed(
              HutatsuExecutorHostFailure.timedOut,
              HutatsuRuntimeQuotaOutcome.timeout,
            ),
          );
        }
      },
    );
    try {
      return await Future.any([
        run(),
        call.cancelled.future.then(
          (_) => failed(
            HutatsuExecutorHostFailure.cancelled,
            HutatsuRuntimeQuotaOutcome.cancelled,
          ),
        ),
        timeoutCompleter.future,
      ]);
    } finally {
      timer.cancel();
      call.finished = true;
      _calls.remove(call);
      if (!_disposed &&
          _state == HutatsuExecutorHostState.running &&
          _calls.isEmpty) {
        _state = HutatsuExecutorHostState.idle;
      }
      _notify();
    }
  }
}
