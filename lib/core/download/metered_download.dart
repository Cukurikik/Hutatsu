import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../offline/offline_e2e.dart';
import 'chapter_download.dart';
import 'download_record.dart';
import 'smart_download.dart';

/// Unduh pintar sadar koneksi metered/Wi-Fi + laporan siap offline
/// (Audit Skills B8), di atas mesin unduhan yang sudah ada.
///
/// Aturan jujur yang dijaga modul ini:
/// * Unduhan manual pada koneksi metered DITUNDA (antre persisten per
///   scope) kecuali pengguna memberi override eksplisit untuk unduhan
///   itu, mode pengguna memang mengizinkan metered, atau ukuran
///   terbukti masuk cap per koneksi. Tunda bukan gagal: antre lanjut
///   otomatis begitu jaringan terbukti unmetered (Wi-Fi/ethernet).
/// * Jaringan `unknown` (platform tanpa sinyal metered) TIDAK dianggap
///   metered untuk unduhan manual — menahan di sana berarti unduhan
///   tidak pernah jalan di platform itu. Keputusan tetap berlabel
///   [MeteredDecisionReason.allowedUnknownNetwork] supaya tidak
///   diklaim sebagai "terbukti Wi-Fi". Pengguna bisa memilih ketat
///   lewat [MeteredDownloadPrefs.holdOnUnknown]. Unduhan smart tetap
///   memakai aturan lamanya sendiri (unknown = ditahan).
/// * Gerbang fail-closed: identitas belum diketahui tidak pernah
///   memulai unduhan; konten dewasa tidak pernah diantre untuk scope
///   Kids; override metered ditolak di scope Kids; antre incognito
///   sesi-saja dan tidak pernah dipersist.
/// * Registry tunda memakai namespace scope `metered:` di store
///   offline B17 yang sama, jadi purge antre tidak menghapus cache
///   katalog dan sebaliknya.
/// * Registry tunda tidak menyimpan URL, token, judul, atau id mentah:
///   hanya hash SHA-256 id record + jenis + perkiraan ukuran. Id
///   chapter mengandung URL, jadi id mentah tidak boleh masuk sini.
/// * Laporan siap offline menghitung hanya yang terbukti ada: record
///   selesai yang berkasnya hilang bukan "siap", ukuran tak diketahui
///   tidak dihitung 0 byte, dan item tunda/aktif/gagal dilaporkan
///   terpisah — bukan digabung jadi klaim siap.

/// Mode kebijakan metered pilihan pengguna, per profil.
enum MeteredDownloadMode {
  /// Tunda semua unduhan manual saat metered (bawaan).
  wifiOnly,

  /// Izinkan saat metered hanya bila ukuran terbukti masuk cap
  /// kumulatif per koneksi; ukuran tak diketahui ditunda.
  cappedMetered,

  /// Izinkan unduhan manual di koneksi apa pun yang ada.
  allowMetered;

  static MeteredDownloadMode fromName(String? name) =>
      MeteredDownloadMode.values.firstWhere(
        (m) => m.name == name,
        orElse: () => MeteredDownloadMode.wifiOnly,
      );
}

/// Kebijakan metered satu profil. Snapshot immutable; penyimpanan di
/// `DownloadPrefs` (owner+profil), keputusan murni di
/// [MeteredDownloadPolicy].
class MeteredDownloadPrefs {
  const MeteredDownloadPrefs({
    this.mode = MeteredDownloadMode.wifiOnly,
    this.meteredCapBytes = defaultMeteredCapBytes,
    this.holdOnUnknown = false,
  });

  final MeteredDownloadMode mode;

  /// Cap kumulatif byte yang boleh dimulai pada satu koneksi metered
  /// (mode [MeteredDownloadMode.cappedMetered]). 0 = tidak ada yang
  /// boleh mulai saat metered lewat jalur cap.
  final int meteredCapBytes;

  /// Tahan juga saat jaringan tidak terbukti apa-apa (ketat, seperti
  /// unduhan smart). Bawaan mati supaya platform tanpa sinyal metered
  /// tetap bisa mengunduh manual.
  final bool holdOnUnknown;

  static const int defaultMeteredCapBytes = 100 * 1024 * 1024;

  int get clampedCapBytes => meteredCapBytes < 0 ? 0 : meteredCapBytes;

  MeteredDownloadPrefs copyWith({
    MeteredDownloadMode? mode,
    int? meteredCapBytes,
    bool? holdOnUnknown,
  }) => MeteredDownloadPrefs(
    mode: mode ?? this.mode,
    meteredCapBytes: meteredCapBytes ?? this.meteredCapBytes,
    holdOnUnknown: holdOnUnknown ?? this.holdOnUnknown,
  );
}

enum MeteredDecisionReason {
  allowedUnmetered,
  allowedUnknownNetwork,
  allowedMeteredMode,
  allowedMeteredCap,
  allowedExplicitOverride,
  deferredMetered,
  deferredOverCap,
  deferredUnknownSize,
  deferredNoNetwork,
  deferredUnknownNetwork,
  deferredIdentityUnknown,
  blockedKidsAdult,
  deferredKidsOverrideDenied,
}

class MeteredDecision {
  const MeteredDecision(this.reason);

  final MeteredDecisionReason reason;

  bool get allowed => switch (reason) {
    MeteredDecisionReason.allowedUnmetered ||
    MeteredDecisionReason.allowedUnknownNetwork ||
    MeteredDecisionReason.allowedMeteredMode ||
    MeteredDecisionReason.allowedMeteredCap ||
    MeteredDecisionReason.allowedExplicitOverride => true,
    _ => false,
  };

  /// Ditolak permanen untuk scope ini (bukan ditunda): jangan antre.
  bool get blocked => reason == MeteredDecisionReason.blockedKidsAdult;

  bool get deferred => !allowed && !blocked;
}

/// Keputusan murni: nilai masuk, keputusan keluar, tanpa IO.
abstract final class MeteredDownloadPolicy {
  static MeteredDecision decide({
    required OfflineScope scope,
    required NetworkGateState network,
    required MeteredDownloadPrefs prefs,
    int? estimatedBytes,
    int meteredBytesUsedThisConnection = 0,
    bool explicitOverride = false,
    bool isAdultContent = false,
  }) {
    if (scope.isKids && isAdultContent) {
      return const MeteredDecision(MeteredDecisionReason.blockedKidsAdult);
    }
    if (!scope.gateOpen) {
      return const MeteredDecision(
        MeteredDecisionReason.deferredIdentityUnknown,
      );
    }
    // Override adalah keputusan orang dewasa untuk unduhan ini saja;
    // di scope Kids override tidak berlaku sama sekali.
    final override = explicitOverride && !scope.isKids;
    switch (network) {
      case NetworkGateState.wifi:
        return const MeteredDecision(
          MeteredDecisionReason.allowedUnmetered,
        );
      case NetworkGateState.none:
        // Override tidak menciptakan jaringan.
        return const MeteredDecision(
          MeteredDecisionReason.deferredNoNetwork,
        );
      case NetworkGateState.unknown:
        if (override) {
          return const MeteredDecision(
            MeteredDecisionReason.allowedExplicitOverride,
          );
        }
        return MeteredDecision(
          prefs.holdOnUnknown
              ? MeteredDecisionReason.deferredUnknownNetwork
              : MeteredDecisionReason.allowedUnknownNetwork,
        );
      case NetworkGateState.metered:
        if (override) {
          return const MeteredDecision(
            MeteredDecisionReason.allowedExplicitOverride,
          );
        }
        if (explicitOverride && scope.isKids) {
          return const MeteredDecision(
            MeteredDecisionReason.deferredKidsOverrideDenied,
          );
        }
        switch (prefs.mode) {
          case MeteredDownloadMode.allowMetered:
            return const MeteredDecision(
              MeteredDecisionReason.allowedMeteredMode,
            );
          case MeteredDownloadMode.wifiOnly:
            return const MeteredDecision(
              MeteredDecisionReason.deferredMetered,
            );
          case MeteredDownloadMode.cappedMetered:
            final size = estimatedBytes;
            if (size == null || size <= 0) {
              // Ukuran tak terbukti tidak pernah dianggap masuk cap.
              return const MeteredDecision(
                MeteredDecisionReason.deferredUnknownSize,
              );
            }
            final used = meteredBytesUsedThisConnection < 0
                ? 0
                : meteredBytesUsedThisConnection;
            return MeteredDecision(
              used + size <= prefs.clampedCapBytes
                  ? MeteredDecisionReason.allowedMeteredCap
                  : MeteredDecisionReason.deferredOverCap,
            );
        }
    }
  }
}

enum DeferredDownloadKind { video, chapter }

/// Satu unduhan yang ditunda kebijakan metered. [recordHash] adalah
/// SHA-256 id record — cukup untuk mencocokkan record saat resume,
/// tanpa menyimpan id mentah (id chapter mengandung URL).
class DeferredDownload {
  const DeferredDownload({
    required this.recordHash,
    required this.kind,
    required this.deferredAtMs,
    this.estimatedBytes,
  });

  final String recordHash;
  final DeferredDownloadKind kind;
  final int deferredAtMs;
  final int? estimatedBytes;

  static String hashOf(String recordId) =>
      sha256.convert(utf8.encode(recordId)).toString();

  Map<String, Object?> toJson() => {
    'h': recordHash,
    'k': kind.name,
    'at': deferredAtMs,
    'est': estimatedBytes,
  };

  static DeferredDownload? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final hash = raw['h'];
    final at = raw['at'];
    final kind = DeferredDownloadKind.values
        .where((k) => k.name == raw['k'])
        .firstOrNull;
    if (hash is! String || hash.isEmpty || at is! int || kind == null) {
      return null;
    }
    final est = raw['est'];
    return DeferredDownload(
      recordHash: hash,
      kind: kind,
      deferredAtMs: at,
      estimatedBytes: est is int && est > 0 ? est : null,
    );
  }
}

/// Callback resume milik mesin unduhan: menerima hash yang boleh
/// lanjut, mengembalikan hash yang benar-benar dilanjutkan (record
/// yang sudah dibatalkan/dihapus tidak dikembalikan, dan entrinya
/// dibuang dari antre).
typedef MeteredResumeCallback =
    Future<Set<String>> Function(Set<String> recordHashes);

/// Penjaga kebijakan metered: keputusan + antre tunda per scope +
/// lanjut otomatis saat jaringan mengizinkan. Mesin unduhan tetap
/// milik `DownloadManager`/`ChapterDownloader`; penjaga ini hanya
/// memutuskan mulai/tunda dan memanggil callback resume mereka.
class MeteredDownloadGuard {
  MeteredDownloadGuard({
    required NetworkGate networkGate,
    required OfflineScope Function() scope,
    required MeteredDownloadPrefs Function() prefs,
    required OfflineKvStore store,
    DateTime Function()? now,
    this.watchInterval = const Duration(seconds: 30),
  }) : _networkGate = networkGate,
       _scope = scope,
       _prefs = prefs,
       _store = store,
       _now = now ?? DateTime.now;

  final NetworkGate _networkGate;
  final OfflineScope Function() _scope;
  final MeteredDownloadPrefs Function() _prefs;
  final OfflineKvStore _store;
  final DateTime Function() _now;

  /// Jeda cek jaringan selama ada antre tunda scope aktif. Nol/negatif
  /// mematikan timer (tes memakai [checkNow] manual).
  final Duration watchInterval;

  final Map<DeferredDownloadKind, MeteredResumeCallback> _resumers = {};

  // Antre persisten per scopeKey yang sudah dimuat sesi ini.
  final Map<String, List<DeferredDownload>> _persisted = {};
  // Antre incognito: sesi saja, terikat scope persis.
  final Map<OfflineScope, List<DeferredDownload>> _session = {};

  Timer? _timer;
  bool _checking = false;
  NetworkGateState? _lastNetwork;
  int _meteredBytesUsed = 0;
  String? _meteredScopeKey;

  OfflineScope get currentScope => _scope();

  void registerResumer(
    DeferredDownloadKind kind,
    MeteredResumeCallback callback,
  ) {
    _resumers[kind] = callback;
  }

  /// Byte yang sudah diizinkan mulai pada koneksi metered berjalan
  /// untuk scope aktif (cap per koneksi). Reset saat jaringan
  /// teramati meninggalkan metered atau scope berganti.
  int get meteredBytesUsedThisConnection =>
      _meteredScopeKey == currentScope.scopeKey ? _meteredBytesUsed : 0;

  Future<MeteredDecision> decide({
    int? estimatedBytes,
    bool explicitOverride = false,
    bool isAdultContent = false,
  }) async {
    final network = await _networkGate.state();
    _observeNetwork(network);
    final decision = MeteredDownloadPolicy.decide(
      scope: currentScope,
      network: network,
      prefs: _prefs(),
      estimatedBytes: estimatedBytes,
      meteredBytesUsedThisConnection: meteredBytesUsedThisConnection,
      explicitOverride: explicitOverride,
      isAdultContent: isAdultContent,
    );
    if (decision.allowed &&
        network == NetworkGateState.metered &&
        estimatedBytes != null &&
        estimatedBytes > 0) {
      _meteredScopeKey = currentScope.scopeKey;
      _meteredBytesUsed = meteredBytesUsedThisConnection + estimatedBytes;
    }
    return decision;
  }

  void _observeNetwork(NetworkGateState network) {
    if (_lastNetwork == NetworkGateState.metered &&
        network != NetworkGateState.metered) {
      _meteredBytesUsed = 0;
      _meteredScopeKey = null;
    }
    _lastNetwork = network;
  }

  Future<List<DeferredDownload>> _loadPersisted(String scopeKey) async {
    final cached = _persisted[scopeKey];
    if (cached != null) return cached;
    Map<String, String> raw;
    try {
      raw = await _store.readAll('metered:$scopeKey');
    } catch (_) {
      // Store rusak tidak boleh menjatuhkan jalur unduhan; antre
      // sesi ini tetap jalan dari memori.
      return _persisted[scopeKey] = [];
    }
    final entries = <DeferredDownload>[];
    for (final value in raw.values) {
      try {
        final entry = DeferredDownload.fromJson(jsonDecode(value));
        if (entry != null) entries.add(entry);
      } catch (_) {
        // Entri rusak dibuang diam-diam: antre tunda tidak boleh
        // menjatuhkan jalur unduhan.
      }
    }
    entries.sort((a, b) => a.deferredAtMs.compareTo(b.deferredAtMs));
    return _persisted[scopeKey] = entries;
  }

  Future<List<DeferredDownload>> _entriesFor(OfflineScope scope) async {
    if (scope.incognito) return _session[scope] ??= [];
    return _loadPersisted(scope.scopeKey);
  }

  /// Antre tunda scope aktif (untuk laporan/UI). Identitas belum
  /// diketahui tidak membaca antre siapa pun.
  Future<List<DeferredDownload>> deferredForCurrentScope() async {
    final scope = currentScope;
    if (!scope.gateOpen) return const [];
    return List.unmodifiable(await _entriesFor(scope));
  }

  /// Catat unduhan yang ditunda. Dedupe per hash+jenis; incognito
  /// tidak menyentuh store.
  Future<void> defer({
    required String recordId,
    required DeferredDownloadKind kind,
    int? estimatedBytes,
  }) async {
    final scope = currentScope;
    if (!scope.gateOpen) return;
    final hash = DeferredDownload.hashOf(recordId);
    final entries = await _entriesFor(scope);
    if (entries.any((e) => e.recordHash == hash && e.kind == kind)) {
      _startWatching();
      return;
    }
    final entry = DeferredDownload(
      recordHash: hash,
      kind: kind,
      deferredAtMs: _now().millisecondsSinceEpoch,
      estimatedBytes: estimatedBytes != null && estimatedBytes > 0
          ? estimatedBytes
          : null,
    );
    entries.add(entry);
    if (!scope.incognito) {
      try {
        await _store.write(
          'metered:${scope.scopeKey}',
          '${kind.name}:$hash',
          jsonEncode(entry.toJson()),
        );
      } catch (_) {
        // Gagal persist: entri tetap antre sesi ini, flag record
        // mendaftarkannya ulang sesudah restart.
      }
    }
    _startWatching();
  }

  /// Lupakan satu antre (dibatalkan/dihapus pengguna, atau sudah
  /// dimulai lewat jalur lain).
  Future<void> forget(String recordId, DeferredDownloadKind kind) async {
    final scope = currentScope;
    if (!scope.gateOpen) return;
    final hash = DeferredDownload.hashOf(recordId);
    final entries = await _entriesFor(scope);
    entries.removeWhere((e) => e.recordHash == hash && e.kind == kind);
    if (!scope.incognito) {
      try {
        await _store.delete(
          'metered:${scope.scopeKey}',
          '${kind.name}:$hash',
        );
      } catch (_) {
        // Entri basi dibuang saat resume: record-nya sudah tidak ada.
      }
    }
  }

  /// Purge antre tunda satu profil/scope. Hanya registry tunda —
  /// berkas unduhan yang sudah selesai bukan urusan purge ini dan
  /// tidak disentuh. Mengembalikan jumlah entri yang dibuang.
  Future<int> purgeScope(OfflineScope scope) async {
    var removed = 0;
    final session = _session.remove(scope);
    if (session != null) removed += session.length;
    if (!scope.incognito && scope.gateOpen) {
      final entries = await _loadPersisted(scope.scopeKey);
      removed += entries.length;
      _persisted.remove(scope.scopeKey);
      await _store.clearScope('metered:${scope.scopeKey}');
    }
    return removed;
  }

  void _startWatching() {
    if (watchInterval <= Duration.zero || _timer != null) return;
    _timer = Timer.periodic(watchInterval, (_) => unawaited(checkNow()));
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }

  /// Satu putaran cek: bila kebijakan sekarang mengizinkan, lanjutkan
  /// antre scope aktif lewat callback mesin. Entri scope lain tidak
  /// pernah dilanjutkan di bawah profil yang salah. Mengembalikan
  /// jumlah yang benar-benar dilanjutkan.
  Future<int> checkNow() async {
    if (_checking) return 0;
    _checking = true;
    try {
      final scope = currentScope;
      if (!scope.gateOpen) return 0;
      final entries = await _entriesFor(scope);
      if (entries.isEmpty) {
        dispose();
        return 0;
      }
      final network = await _networkGate.state();
      _observeNetwork(network);
      final prefs = _prefs();
      final ready = <DeferredDownload>[];
      var simulatedUsed = meteredBytesUsedThisConnection;
      for (final entry in entries) {
        final decision = MeteredDownloadPolicy.decide(
          scope: scope,
          network: network,
          prefs: prefs,
          estimatedBytes: entry.estimatedBytes,
          meteredBytesUsedThisConnection: simulatedUsed,
        );
        if (decision.allowed) {
          ready.add(entry);
          // Cap per koneksi berlaku kumulatif: antre yang lanjut
          // bersamaan tidak boleh bersama-sama melewati cap.
          final est = entry.estimatedBytes;
          if (network == NetworkGateState.metered &&
              est != null &&
              est > 0) {
            simulatedUsed += est;
          }
        }
      }
      if (ready.isEmpty) return 0;
      var resumed = 0;
      for (final kind in DeferredDownloadKind.values) {
        final hashes = ready
            .where((e) => e.kind == kind)
            .map((e) => e.recordHash)
            .toSet();
        if (hashes.isEmpty) continue;
        final resumer = _resumers[kind];
        // Tanpa callback mesin terdaftar, entri tetap antre — tidak
        // diklaim lanjut.
        if (resumer == null) continue;
        final done = await resumer(hashes);
        // Hash yang diminta tapi tidak dilanjutkan = record sudah
        // tidak ada/dibatalkan; entrinya dibuang supaya antre tidak
        // macet selamanya. Yang dilanjutkan juga dibuang dari antre.
        for (final hash in hashes) {
          entries.removeWhere(
            (e) => e.recordHash == hash && e.kind == kind,
          );
          if (!scope.incognito) {
            await _store.delete('metered:${scope.scopeKey}', '${kind.name}:$hash');
          }
          if (done.contains(hash)) resumed++;
        }
      }
      if (resumed > 0 && network == NetworkGateState.metered) {
        _meteredScopeKey = scope.scopeKey;
        _meteredBytesUsed = simulatedUsed;
      }
      if (entries.isEmpty) dispose();
      return resumed;
    } finally {
      _checking = false;
    }
  }
}

// ── Laporan siap offline ────────────────────────────────────────────

enum OfflineReadyKind { video, chapter, catalogCache, detailCache, searchCache }

enum OfflineReadyStatus {
  /// Selesai dan berkas/cache terbukti ada.
  ready,

  /// Selesai di record, berkasnya tidak ditemukan.
  missingFile,

  /// Sedang berjalan/antre mesin.
  active,

  /// Ditunda kebijakan metered/identitas.
  deferred,

  failed,

  /// Cache basi (masih dilayani offline, bukan segar).
  staleCache,
}

/// Satu baris masukan laporan. [bytes] null = ukuran tak diketahui,
/// tidak pernah dihitung 0. [profileId] null = item manual/legacy
/// tingkat perangkat. [isAdult] null = status dewasa tak diketahui.
class OfflineReadyItem {
  const OfflineReadyItem({
    required this.kind,
    required this.status,
    this.bytes,
    this.profileId,
    this.isAdult,
  });

  final OfflineReadyKind kind;
  final OfflineReadyStatus status;
  final int? bytes;
  final String? profileId;
  final bool? isAdult;
}

enum OfflineReadinessNote {
  identityUnknown,
  noReadyItems,
  unknownSizes,
  missingFiles,
  deferredWaiting,
  staleCacheOnly,
  adultUnknownInKidsScope,
  sessionOnlyIncognito,
}

/// Laporan jujur kesiapan offline satu profil: hanya item terbukti
/// ada yang dihitung siap; sisanya dilaporkan apa adanya.
class OfflineReadinessReport {
  const OfflineReadinessReport({
    required this.readyCount,
    required this.readyBytesKnown,
    required this.readyUnknownSizeCount,
    required this.missingFileCount,
    required this.activeCount,
    required this.deferredCount,
    required this.failedCount,
    required this.staleCacheCount,
    required this.readyByKind,
    required this.notes,
  });

  final int readyCount;

  /// Jumlah byte hanya dari item siap yang ukurannya diketahui.
  final int readyBytesKnown;
  final int readyUnknownSizeCount;
  final int missingFileCount;
  final int activeCount;
  final int deferredCount;
  final int failedCount;
  final int staleCacheCount;
  final Map<OfflineReadyKind, int> readyByKind;
  final List<OfflineReadinessNote> notes;

  bool get hasReadyItems => readyCount > 0;
}

OfflineReadinessReport buildOfflineReadinessReport({
  required OfflineScope scope,
  required List<OfflineReadyItem> items,
}) {
  if (!scope.gateOpen) {
    // Fail-closed: tanpa identitas, laporan tidak membocorkan
    // hitungan profil siapa pun.
    return const OfflineReadinessReport(
      readyCount: 0,
      readyBytesKnown: 0,
      readyUnknownSizeCount: 0,
      missingFileCount: 0,
      activeCount: 0,
      deferredCount: 0,
      failedCount: 0,
      staleCacheCount: 0,
      readyByKind: {},
      notes: [OfflineReadinessNote.identityUnknown],
    );
  }
  var ready = 0;
  var readyBytes = 0;
  var unknownSize = 0;
  var missing = 0;
  var active = 0;
  var deferred = 0;
  var failed = 0;
  var stale = 0;
  var adultUnknownInKids = false;
  final byKind = <OfflineReadyKind, int>{};
  for (final item in items) {
    // Item smart milik profil lain tidak masuk laporan profil ini.
    if (item.profileId != null && item.profileId != scope.profileId) {
      continue;
    }
    if (scope.isKids && item.isAdult == true) continue;
    if (scope.isKids && item.isAdult == null) adultUnknownInKids = true;
    switch (item.status) {
      case OfflineReadyStatus.ready:
        ready++;
        byKind[item.kind] = (byKind[item.kind] ?? 0) + 1;
        final bytes = item.bytes;
        if (bytes != null && bytes > 0) {
          readyBytes += bytes;
        } else {
          unknownSize++;
        }
      case OfflineReadyStatus.missingFile:
        missing++;
      case OfflineReadyStatus.active:
        active++;
      case OfflineReadyStatus.deferred:
        deferred++;
      case OfflineReadyStatus.failed:
        failed++;
      case OfflineReadyStatus.staleCache:
        stale++;
    }
  }
  final notes = <OfflineReadinessNote>[
    if (ready == 0) OfflineReadinessNote.noReadyItems,
    if (unknownSize > 0) OfflineReadinessNote.unknownSizes,
    if (missing > 0) OfflineReadinessNote.missingFiles,
    if (deferred > 0) OfflineReadinessNote.deferredWaiting,
    if (stale > 0 && ready == 0) OfflineReadinessNote.staleCacheOnly,
    if (adultUnknownInKids)
      OfflineReadinessNote.adultUnknownInKidsScope,
    if (scope.incognito) OfflineReadinessNote.sessionOnlyIncognito,
  ];
  return OfflineReadinessReport(
    readyCount: ready,
    readyBytesKnown: readyBytes,
    readyUnknownSizeCount: unknownSize,
    missingFileCount: missing,
    activeCount: active,
    deferredCount: deferred,
    failedCount: failed,
    staleCacheCount: stale,
    readyByKind: Map.unmodifiable(byKind),
    notes: List.unmodifiable(notes),
  );
}

/// Adapter record video → baris laporan. [presentIds] adalah id yang
/// berkasnya terbukti ada (cek `DownloadManager.filePresent`);
/// [deferredHashes] dari antre penjaga. Record selesai tanpa bukti
/// berkas = [OfflineReadyStatus.missingFile], bukan siap.
List<OfflineReadyItem> videoOfflineItems(
  List<DownloadRecord> records, {
  required Set<String> presentIds,
  Set<String> deferredHashes = const {},
}) => [
  for (final rec in records)
    OfflineReadyItem(
      kind: OfflineReadyKind.video,
      status: switch (rec.status) {
        DownloadStatus.done =>
          presentIds.contains(rec.id)
              ? OfflineReadyStatus.ready
              : OfflineReadyStatus.missingFile,
        DownloadStatus.failed ||
        DownloadStatus.unsupported ||
        DownloadStatus.canceled => OfflineReadyStatus.failed,
        _ =>
          rec.deferredMetered ||
                  deferredHashes.contains(
                    DeferredDownload.hashOf(rec.id),
                  )
              ? OfflineReadyStatus.deferred
              : OfflineReadyStatus.active,
      },
      bytes: rec.bytesTotal > 0 ? rec.bytesTotal : null,
      profileId: rec.profileId,
    ),
];

/// Adapter chapter → baris laporan. Chapter selesai dihitung siap
/// hanya bila ada jalur berkas/halaman tercatat; tanpa itu jujurnya
/// berkas hilang.
List<OfflineReadyItem> chapterOfflineItems(
  List<ChapterDownload> chapters, {
  Set<String> deferredHashes = const {},
}) => [
  for (final rec in chapters)
    OfflineReadyItem(
      kind: OfflineReadyKind.chapter,
      status: switch (rec.status) {
        ChapterDownloadStatus.done =>
          (rec.archivePath?.isNotEmpty ?? false) ||
                  rec.pagePaths.isNotEmpty ||
                  (rec.textPath?.isNotEmpty ?? false)
              ? OfflineReadyStatus.ready
              : OfflineReadyStatus.missingFile,
        ChapterDownloadStatus.failed => OfflineReadyStatus.failed,
        _ =>
          rec.deferredMetered ||
                  deferredHashes.contains(
                    DeferredDownload.hashOf(rec.id),
                  )
              ? OfflineReadyStatus.deferred
              : OfflineReadyStatus.active,
      },
      bytes: rec.bytes > 0 ? rec.bytes : null,
      profileId: rec.profileId,
    ),
];
