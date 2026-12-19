import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Offline ujung-ke-ujung (Audit Skills B17): cache katalog/Detail/cari,
/// antre aksi (outbox) saat offline, dan planner resume unduhan.
///
/// Aturan gerbang, fail-closed di semua jalur:
/// * Identitas belum diketahui ([OfflineScope.identityKnown] false)
///   menolak baca, tulis, antre, dan flush — tidak ada fallback ke
///   profil default.
/// * Scope terikat pemilik + profil + status Kids. Cache profil dewasa
///   tidak pernah terbaca profil Kids (dan sebaliknya), dan payload
///   dewasa ditolak masuk scope Kids.
/// * Incognito tidak pernah dipersist: cache-nya sesi-saja dan hilang
///   saat scope berubah; aksi incognito ditolak antre sama sekali.
/// * Flush antre hanya saat online, gerbang terbuka, dan scope sama
///   persis dengan scope saat aksi diantre.

enum OfflineCacheKind { catalog, detail, search }

/// Identitas scope offline. [ownerKey] + [profileId] membedakan akun
/// dan profil; [isKids] ikut mengikat supaya pergantian status Kids
/// pada profil yang sama tidak mewarisi cache lama.
final class OfflineScope {
  const OfflineScope({
    required this.ownerKey,
    required this.profileId,
    required this.isKids,
    required this.incognito,
    required this.identityKnown,
  });

  final String ownerKey;
  final String profileId;
  final bool isKids;
  final bool incognito;
  final bool identityKnown;

  bool get gateOpen =>
      identityKnown && ownerKey.isNotEmpty && profileId.isNotEmpty;

  /// Kunci scope ter-hash: kunci mentah pemilik/profil tidak pernah
  /// menjadi kunci penyimpanan.
  String get scopeKey => sha256
      .convert(utf8.encode('$ownerKey|$profileId|${isKids ? 'k' : 'a'}'))
      .toString();

  @override
  bool operator ==(Object other) =>
      other is OfflineScope &&
      other.ownerKey == ownerKey &&
      other.profileId == profileId &&
      other.isKids == isKids &&
      other.incognito == incognito &&
      other.identityKnown == identityKnown;

  @override
  int get hashCode =>
      Object.hash(ownerKey, profileId, isKids, incognito, identityKnown);
}

final class OfflineCacheEntry {
  const OfflineCacheEntry({
    required this.kind,
    required this.key,
    required this.payload,
    required this.fetchedAt,
    required this.isAdult,
  });

  final OfflineCacheKind kind;
  final String key;
  final String payload;
  final DateTime fetchedAt;
  final bool isAdult;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'key': key,
    'payload': payload,
    'fetchedAtMs': fetchedAt.millisecondsSinceEpoch,
    'isAdult': isAdult,
  };

  static OfflineCacheEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = OfflineCacheKind.values
        .where((k) => k.name == raw['kind'])
        .firstOrNull;
    final key = raw['key'];
    final payload = raw['payload'];
    final fetchedAtMs = raw['fetchedAtMs'];
    if (kind == null || key is! String || payload is! String) return null;
    if (fetchedAtMs is! int) return null;
    return OfflineCacheEntry(
      kind: kind,
      key: key,
      payload: payload,
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(fetchedAtMs),
      isAdult: raw['isAdult'] == true,
    );
  }
}

final class OfflineCacheHit {
  const OfflineCacheHit(this.entry, {required this.isFresh});
  final OfflineCacheEntry entry;
  final bool isFresh;
  bool get isStale => !isFresh;
}

/// Penyimpanan persisten cache offline (diimplementasikan lapisan
/// Hive/berkas di wiring; tes memakai peta dalam memori).
abstract interface class OfflineKvStore {
  Future<Map<String, String>> readAll(String scopeKey);
  Future<void> write(String scopeKey, String entryKey, String value);
  Future<void> delete(String scopeKey, String entryKey);
  Future<void> clearScope(String scopeKey);
}

final class InMemoryOfflineKvStore implements OfflineKvStore {
  final Map<String, Map<String, String>> _data = {};

  @override
  Future<Map<String, String>> readAll(String scopeKey) async =>
      Map.of(_data[scopeKey] ?? const {});

  @override
  Future<void> write(String scopeKey, String entryKey, String value) async {
    (_data[scopeKey] ??= {})[entryKey] = value;
  }

  @override
  Future<void> delete(String scopeKey, String entryKey) async {
    _data[scopeKey]?.remove(entryKey);
  }

  @override
  Future<void> clearScope(String scopeKey) async {
    _data.remove(scopeKey);
  }
}

/// Cache katalog/Detail/cari per scope dengan TTL segar dan jendela
/// basi-saat-offline. Batas eksklusif mengikuti pola cache yang ada:
/// segar iff `0 <= age < ttl`; `fetchedAt` masa depan tidak pernah
/// segar. Basi masih dilayani sampai [maxStale], sesudah itu miss
/// dan entri dibuang.
final class OfflineCatalogCache {
  OfflineCatalogCache(
    this._store, {
    this.ttl = const Duration(hours: 6),
    this.maxStale = const Duration(days: 7),
    this.maxEntriesPerScope = 200,
    this.maxPayloadBytes = 512 * 1024,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final OfflineKvStore _store;
  final Duration ttl;
  final Duration maxStale;
  final int maxEntriesPerScope;
  final int maxPayloadBytes;
  final DateTime Function() _now;

  // Cache incognito: sesi-saja, tidak pernah menyentuh store.
  final Map<String, OfflineCacheEntry> _session = {};
  String? _sessionScopeKey;

  static String normalizeKey(OfflineCacheKind kind, String raw) {
    final collapsed = raw.trim().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    return '${kind.name}:$collapsed';
  }

  Future<bool> put(
    OfflineScope scope,
    OfflineCacheKind kind,
    String rawKey,
    String payload, {
    bool isAdult = false,
  }) async {
    if (!scope.gateOpen) return false;
    if (scope.isKids && isAdult) return false;
    if (utf8.encode(payload).length > maxPayloadBytes) return false;
    final entry = OfflineCacheEntry(
      kind: kind,
      key: normalizeKey(kind, rawKey),
      payload: payload,
      fetchedAt: _now(),
      isAdult: isAdult,
    );
    if (scope.incognito) {
      if (_sessionScopeKey != scope.scopeKey) {
        _session.clear();
        _sessionScopeKey = scope.scopeKey;
      }
      _session[entry.key] = entry;
      _evictSession();
      return true;
    }
    await _store.write(
      scope.scopeKey,
      entry.key,
      jsonEncode(entry.toJson()),
    );
    await _evictPersisted(scope.scopeKey);
    return true;
  }

  Future<OfflineCacheHit?> get(
    OfflineScope scope,
    OfflineCacheKind kind,
    String rawKey,
  ) async {
    if (!scope.gateOpen) return null;
    final key = normalizeKey(kind, rawKey);
    final OfflineCacheEntry? entry;
    if (scope.incognito) {
      entry = _sessionScopeKey == scope.scopeKey ? _session[key] : null;
    } else {
      final all = await _store.readAll(scope.scopeKey);
      final raw = all[key];
      entry = raw == null ? null : OfflineCacheEntry.fromJson(_decode(raw));
      if (raw != null && entry == null) {
        await _store.delete(scope.scopeKey, key);
      }
    }
    if (entry == null) return null;
    if (scope.isKids && entry.isAdult) {
      await _remove(scope, key);
      return null;
    }
    final age = _now().difference(entry.fetchedAt);
    if (age > maxStale) {
      await _remove(scope, key);
      return null;
    }
    final fresh = !age.isNegative && age < ttl;
    return OfflineCacheHit(entry, isFresh: fresh);
  }

  /// Baca-tembus: coba jaringan dulu; gagal apa pun melayani cache
  /// (segar atau basi dalam jendela) dengan penanda jujur, sukses
  /// memperbarui cache. Tanpa cache, kegagalan diteruskan.
  Future<({String payload, bool fromCache, bool isStale})> readThrough(
    OfflineScope scope,
    OfflineCacheKind kind,
    String rawKey,
    Future<String> Function() fetch, {
    bool isAdult = false,
  }) async {
    try {
      final payload = await fetch();
      await put(scope, kind, rawKey, payload, isAdult: isAdult);
      return (payload: payload, fromCache: false, isStale: false);
    } catch (_) {
      final hit = await get(scope, kind, rawKey);
      if (hit == null) rethrow;
      return (
        payload: hit.entry.payload,
        fromCache: true,
        isStale: hit.isStale,
      );
    }
  }

  /// Scope berubah (ganti profil/akun/status Kids/incognito): cache
  /// sesi incognito selalu dibuang; cache persisten scope lain tidak
  /// disentuh di sini — ia tidak terbaca dari scope baru, dan purge
  /// eksplisit tersedia lewat [purgeScope].
  void onScopeChanged() {
    _session.clear();
    _sessionScopeKey = null;
  }

  Future<void> purgeScope(OfflineScope scope) async {
    if (_sessionScopeKey == scope.scopeKey) onScopeChanged();
    await _store.clearScope(scope.scopeKey);
  }

  Future<void> _remove(OfflineScope scope, String key) async {
    if (scope.incognito) {
      _session.remove(key);
    } else {
      await _store.delete(scope.scopeKey, key);
    }
  }

  void _evictSession() {
    while (_session.length > maxEntriesPerScope) {
      _session.remove(_session.keys.first);
    }
  }

  Future<void> _evictPersisted(String scopeKey) async {
    final all = await _store.readAll(scopeKey);
    if (all.length <= maxEntriesPerScope) return;
    final entries = <OfflineCacheEntry>[];
    for (final raw in all.values) {
      final entry = OfflineCacheEntry.fromJson(_decode(raw));
      if (entry != null) entries.add(entry);
    }
    entries.sort((a, b) => a.fetchedAt.compareTo(b.fetchedAt));
    final excess = all.length - maxEntriesPerScope;
    for (final entry in entries.take(excess)) {
      await _store.delete(scopeKey, entry.key);
    }
  }

  static Object? _decode(String raw) {
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }
}

enum OfflineActionType { favorite, listStatus, progress, rating, note }

final class OfflineAction {
  const OfflineAction({
    required this.idempotencyKey,
    required this.type,
    required this.payload,
    required this.enqueuedAt,
    this.attempts = 0,
    this.nextRetryAt,
  });

  final String idempotencyKey;
  final OfflineActionType type;
  final Map<String, Object?> payload;
  final DateTime enqueuedAt;
  final int attempts;
  final DateTime? nextRetryAt;

  OfflineAction copyWith({int? attempts, DateTime? nextRetryAt}) =>
      OfflineAction(
        idempotencyKey: idempotencyKey,
        type: type,
        payload: payload,
        enqueuedAt: enqueuedAt,
        attempts: attempts ?? this.attempts,
        nextRetryAt: nextRetryAt ?? this.nextRetryAt,
      );
}

enum OfflineActionOutcome { done, transientFailure, permanentFailure }

final class OfflineFlushReport {
  const OfflineFlushReport({
    required this.completed,
    required this.deadLettered,
    required this.remaining,
    required this.blockedReason,
  });

  final int completed;
  final int deadLettered;
  final int remaining;

  /// Non-null bila flush tidak berjalan sama sekali (offline,
  /// gerbang tertutup, scope berubah, incognito).
  final String? blockedReason;
}

/// Antre aksi offline (outbox) per scope: dedupe kunci idempotensi,
/// FIFO ketat, backoff eksponensial ber-cap, dead-letter sesudah
/// [maxAttempts] atau kegagalan permanen.
final class OfflineActionQueue {
  OfflineActionQueue({
    this.maxActions = 500,
    this.maxAttempts = 8,
    this.baseBackoff = const Duration(seconds: 30),
    this.maxBackoff = const Duration(hours: 6),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final int maxActions;
  final int maxAttempts;
  final Duration baseBackoff;
  final Duration maxBackoff;
  final DateTime Function() _now;

  final List<OfflineAction> _queue = [];
  final List<OfflineAction> _dead = [];
  String? _scopeKey;

  List<OfflineAction> get pending => List.unmodifiable(_queue);
  List<OfflineAction> get deadLetters => List.unmodifiable(_dead);

  /// Antre aksi. Menolak (false) bila gerbang tertutup, incognito,
  /// scope berbeda dari antre yang ada, kunci kosong, atau antre
  /// penuh. Kunci idempotensi duplikat adalah no-op sukses.
  bool enqueue(OfflineScope scope, OfflineAction action) {
    if (!scope.gateOpen || scope.incognito) return false;
    if (action.idempotencyKey.trim().isEmpty) return false;
    if (_scopeKey != null && _scopeKey != scope.scopeKey) return false;
    if (_queue.any((a) => a.idempotencyKey == action.idempotencyKey)) {
      return true;
    }
    if (_queue.length >= maxActions) return false;
    _scopeKey = scope.scopeKey;
    _queue.add(action);
    return true;
  }

  Duration backoffFor(int attempts) {
    final shift = attempts <= 0 ? 0 : attempts - 1;
    final scaled = baseBackoff * (1 << (shift > 10 ? 10 : shift));
    return scaled > maxBackoff ? maxBackoff : scaled;
  }

  Future<OfflineFlushReport> flush(
    OfflineScope scope, {
    required bool online,
    required Future<OfflineActionOutcome> Function(OfflineAction) execute,
  }) async {
    OfflineFlushReport blocked(String reason) => OfflineFlushReport(
      completed: 0,
      deadLettered: 0,
      remaining: _queue.length,
      blockedReason: reason,
    );
    if (!scope.gateOpen) return blocked('gate-closed');
    if (scope.incognito) return blocked('incognito');
    if (!online) return blocked('offline');
    if (_scopeKey != null && _scopeKey != scope.scopeKey) {
      return blocked('scope-changed');
    }
    var completed = 0;
    var deadLettered = 0;
    while (_queue.isNotEmpty) {
      final action = _queue.first;
      final retryAt = action.nextRetryAt;
      if (retryAt != null && _now().isBefore(retryAt)) break;
      final outcome = await execute(action);
      switch (outcome) {
        case OfflineActionOutcome.done:
          _queue.removeAt(0);
          completed++;
        case OfflineActionOutcome.permanentFailure:
          _queue.removeAt(0);
          _dead.add(action);
          deadLettered++;
        case OfflineActionOutcome.transientFailure:
          final attempts = action.attempts + 1;
          if (attempts >= maxAttempts) {
            _queue.removeAt(0);
            _dead.add(action.copyWith(attempts: attempts));
            deadLettered++;
          } else {
            _queue[0] = action.copyWith(
              attempts: attempts,
              nextRetryAt: _now().add(backoffFor(attempts)),
            );
            // FIFO ketat: kegagalan sementara di kepala menghentikan
            // flush agar urutan aksi tidak pernah terbalik.
            return OfflineFlushReport(
              completed: completed,
              deadLettered: deadLettered,
              remaining: _queue.length,
              blockedReason: null,
            );
          }
      }
    }
    if (_queue.isEmpty) _scopeKey = null;
    return OfflineFlushReport(
      completed: completed,
      deadLettered: deadLettered,
      remaining: _queue.length,
      blockedReason: null,
    );
  }

  /// Scope berubah: antre scope lama tidak boleh ter-flush di bawah
  /// identitas baru. Pemanggil mem-persist/memulihkan per scope;
  /// di memori, antre lama dibuang dari jalur aktif.
  void onScopeChanged() {
    _queue.clear();
    _scopeKey = null;
  }
}

enum DownloadPauseKind { none, user, background }

enum DownloadResumeDecision {
  resumeRange,
  restart,
  alreadyComplete,
  waitGate,
  waitUser,
  giveUp,
}

final class DownloadResumePlan {
  const DownloadResumePlan(this.decision, {this.rangeStart = 0});
  final DownloadResumeDecision decision;
  final int rangeStart;
}

/// Planner resume unduhan murni: memutuskan lanjut-range, mulai
/// ulang, selesai, atau menunggu — tanpa menyentuh berkas/jaringan.
/// Pause pengguna tidak pernah di-auto-resume; gerbang tertutup
/// selalu menunggu; validator (ETag/ukuran) berubah berarti mulai
/// ulang, bukan menyambung byte dari sumber berbeda.
abstract final class DownloadResumePlanner {
  static DownloadResumePlan plan({
    required bool gateOpen,
    required DownloadPauseKind pauseKind,
    required int downloadedBytes,
    required int? totalBytes,
    required bool partialExists,
    required bool validatorMatches,
    required int attempts,
    int maxAttempts = 8,
  }) {
    if (!gateOpen) {
      return const DownloadResumePlan(DownloadResumeDecision.waitGate);
    }
    if (pauseKind == DownloadPauseKind.user) {
      return const DownloadResumePlan(DownloadResumeDecision.waitUser);
    }
    if (totalBytes != null && downloadedBytes > totalBytes) {
      return const DownloadResumePlan(DownloadResumeDecision.restart);
    }
    if (totalBytes != null &&
        totalBytes > 0 &&
        downloadedBytes == totalBytes &&
        partialExists) {
      return const DownloadResumePlan(
        DownloadResumeDecision.alreadyComplete,
      );
    }
    if (attempts >= maxAttempts) {
      return const DownloadResumePlan(DownloadResumeDecision.giveUp);
    }
    if (!partialExists || downloadedBytes <= 0 || !validatorMatches) {
      return const DownloadResumePlan(DownloadResumeDecision.restart);
    }
    return DownloadResumePlan(
      DownloadResumeDecision.resumeRange,
      rangeStart: downloadedBytes,
    );
  }
}
