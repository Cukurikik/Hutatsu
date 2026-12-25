import 'package:flutter/foundation.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../time/clock.dart';

/// The reliability state of a single source, derived from search/probe outcomes.
///
///  - [ok]    — responded without error/timeout (even 0 results counts).
///  - [slow]  — responded, but over the slow threshold.
///  - [dead]  — errored or timed out. RECOVERABLE: a dead mark expires after
///              [SourceHealthStore.recheckWindow] and the source is retried.
enum SourceHealth { ok, slow, dead }

/// The outcome of one search/probe attempt against a source. This is what the
/// caller knows; the store turns it into a [SourceHealth] + a short reason.
///
/// CRITICAL: [empty] (0 results WITHOUT an error/timeout) is ALIVE, not dead —
/// many sources legitimately return nothing for niche queries. Only [timeout],
/// [blocked] and [error] count against a source's health.
enum SourceOutcome {
  ok, // responded with results
  empty, // responded with 0 results, no error → still alive
  slow, // responded (with or without results) but over the slow threshold
  timeout, // the probe/search capped out
  blocked, // a Cloudflare / WAF block
  error, // any other thrown failure
}

/// One persisted health record for a source.
class SourceHealthRecord {
  const SourceHealthRecord({
    required this.status,
    required this.reason,
    required this.checkedAtMs,
    this.responseMs,
    this.lastSuccessAtMs,
  });

  final SourceHealth status;

  /// A short human reason: "ok" / "empty" / "slow" / "timeout" /
  /// "blocked" / "error". AY22 gelombang-22: empty is recorded as
  /// itself so an empty catalogue (markup moved) is never
  /// indistinguishable from a catalogue with content.
  final String reason;

  /// Epoch-ms of the last outcome recorded for this source.
  final int checkedAtMs;

  /// Last measured response time (ms) when the source responded; null otherwise.
  final int? responseMs;

  /// Epoch-ms of the last outcome where the source actually
  /// responded (ok / empty / slow), preserved across later
  /// failures so the health dashboard can say when it last
  /// worked. Null when it never has, or the record predates
  /// the field — unknown, never invented.
  final int? lastSuccessAtMs;

  DateTime get checkedAt => DateTime.fromMillisecondsSinceEpoch(checkedAtMs);

  DateTime? get lastSuccessAt => lastSuccessAtMs == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(lastSuccessAtMs!);

  Map<String, dynamic> toMap() => {
    'status': status.name,
    'reason': reason,
    'checkedAtMs': checkedAtMs,
    if (responseMs != null) 'responseMs': responseMs,
    if (lastSuccessAtMs != null) 'lastSuccessAtMs': lastSuccessAtMs,
  };

  static SourceHealthRecord? fromMap(dynamic raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    // AY22 gelombang-22: junk fails closed to unknown. An
    // unrecognised status used to read as ok — a healthy lie —
    // and a non-positive timestamp is not a real check.
    int? numField(String key) {
      final v = m[key];
      return v is num && v.isFinite ? v.toInt() : null;
    }

    SourceHealth? status;
    for (final v in SourceHealth.values) {
      if (v.name == m['status']) status = v;
    }
    if (status == null) return null;
    // Siklus80 RB2 lime: stamp huge finite (1e300) lolos
    // isFinite lalu toInt() saturasi int64 maks dan getter
    // checkedAt melempar di luar rentang DateTime. Cap
    // 2100-01-01 (pola index_retry/next_episode transport):
    // di atas itu junk fail-closed, future sah AY23 utuh.
    const maxStampMs = 4102444800000;
    final checkedAtMs = numField('checkedAtMs');
    if (checkedAtMs == null ||
        checkedAtMs <= 0 ||
        checkedAtMs > maxStampMs) {
      return null;
    }
    final rawResponseMs = numField('responseMs');
    final responseMs =
        rawResponseMs == null || rawResponseMs > maxStampMs
            ? null
            : rawResponseMs;
    final lastSuccessAtMs = numField('lastSuccessAtMs');
    // Siklus81 RB2 lime: reason junk/inkonsisten fail-closed.
    // Reason apa pun dulu lolos lewat toString(), jadi ok +
    // error tampil healthy di dashboard dan dead tanpa reason
    // jadi 'dead' di luar set terdokumentasi. Hanya reason
    // pemetaan produksi record() yang sah per status; selain
    // itu fallback jujur ok/slow/error.
    final rawReason = m['reason'];
    final reason = switch (status) {
      SourceHealth.ok => switch (rawReason) {
          'ok' || 'empty' || 'slow' || 'timeout' || 'blocked' =>
            rawReason as String,
          _ => 'ok',
        },
      SourceHealth.slow => 'slow',
      SourceHealth.dead => 'error',
    };
    return SourceHealthRecord(
      status: status,
      reason: reason,
      checkedAtMs: checkedAtMs,
      responseMs: responseMs == null || responseMs < 0 ? null : responseMs,
      // AY23 gelombang-23: a last-success after the check
      // itself is impossible (junk / clock rollback) — read
      // it as unknown, never as a future success.
      lastSuccessAtMs:
          lastSuccessAtMs == null ||
                  lastSuccessAtMs <= 0 ||
                  lastSuccessAtMs > checkedAtMs
              ? null
              : lastSuccessAtMs,
    );
  }
}

/// Tracks per-source reliability so search can order healthy sources first and
/// temporarily skip dead ones (recoverably). Backed by a tiny Hive box, same
/// pattern as [SearchSourcePrefs] / [SearchPrefs].
///
/// Design rules (mirrors the CF negative-cache in [ProviderManager]):
///  - A "dead" mark is NEVER a permanent blacklist. It expires after
///    [recheckWindow] and the source is retried on the next search/probe.
///  - Empty-without-error is recorded as [SourceHealth.ok], never a strike.
///  - Best-effort: every accessor is null-safe and an unknown source is treated
///    as healthy, so this can never block or break search.
///
/// A [ChangeNotifier] so the health screen rebuilds as records update.
class SourceHealthStore extends ChangeNotifier {
  SourceHealthStore({Clock? clock}) : _clock = clock ?? const SystemClock();

  final Clock _clock;

  static const String boxName = 'source_health';

  /// How long a "dead" source is skipped before it's retried. Mirrors the CF
  /// 30-min negative-cache window so a source we can't reach isn't hammered yet
  /// is never permanently shut out.
  static const Duration recheckWindow = Duration(minutes: 30);

  /// Responses slower than this are flagged "slow" (responded, but sluggish).
  static const Duration slowThreshold = Duration(seconds: 4);

  /// Opens the box. Call once during app bootstrap before constructing.
  static Future<void> init() async {
    // Best-effort: Hive uninitialized/foreign must never throw
    // into search or the health screen (CI hang root).
    await whitelistedBoxOrOpen(boxName);
  }

  /// Null when the box is closed or already open with a foreign type;
  /// callers fail closed (unknown = healthy, writes inert) instead of
  /// crashing search ordering with a HiveError.
  WhitelistedBox? get _box {
    return WhitelistedBox.openOrNull(boxName);
  }

  /// The current record for [id], or null if the source was never checked.
  SourceHealthRecord? recordOf(EntityId id) =>
      SourceHealthRecord.fromMap(_getOrNull(id));

  /// The last-known status for [id]. Unknown → [SourceHealth.ok] (treat as
  /// healthy when unsure). A stale "dead" mark (past [recheckWindow]) also reads
  /// as ok, so the source surfaces as retryable rather than dead.
  SourceHealth statusOf(EntityId id) {
    final r = recordOf(id);
    if (r == null) return SourceHealth.ok;
    if (r.status == SourceHealth.dead && !_isFresh(r)) return SourceHealth.ok;
    return r.status;
  }

  /// True only while a FRESH "dead" mark is within [recheckWindow]. Search uses
  /// this to skip a source without querying it — but only until the window
  /// lapses, after which the source is retried (never permanently blacklisted).
  bool isSkippable(EntityId id) {
    final r = recordOf(id);
    return r != null && r.status == SourceHealth.dead && _isFresh(r);
  }

  // AY23 gelombang-23: a future checkedAt (clock rollback /
  // junk record) is NOT fresh — negative age used to keep a
  // dead mark skippable until the clock caught up, possibly
  // years. Future reads as stale/retryable, never fresh.
  bool _isFresh(SourceHealthRecord r) {
    final age = _clock.now().difference(r.checkedAt);
    return !age.isNegative && age < recheckWindow;
  }

  /// Records the outcome of one search/probe attempt against [id]. [responseMs]
  /// is the measured round-trip when known (drives the "slow" classification and
  /// the response-time shown on the health screen).
  ///
  /// Mapping: ok/empty → ok (empty is NOT a strike); slow → slow; timeout →
  /// dead("timeout"); blocked → dead("blocked"); error → dead("error").
  Future<void> record(EntityId id, SourceOutcome outcome, {int? responseMs}) async {
    if (!Hive.isBoxOpen(boxName)) {
      try {
        await init();
      } catch (_) {
        return; // best-effort, lihat _putOrFalse
      }
    }
    // Only a hard error is "dead" (and thus skippable in search). slow / timeout
    // (just slow — e.g. Stremio's addon search) / Cloudflare-blocked / empty all
    // mean the source is ALIVE, so they read as ok.
    // AY22: reason persis outcome supaya dashboard jujur
    // (timeout/blocked/slow tidak tampil healthy), status dead
    // tetap hanya error agar isSkippable tidak berubah.
    final (status, reason) = switch (outcome) {
      SourceOutcome.error => (SourceHealth.dead, 'error'),
      SourceOutcome.timeout => (SourceHealth.ok, 'timeout'),
      SourceOutcome.blocked => (SourceHealth.ok, 'blocked'),
      SourceOutcome.slow => (SourceHealth.ok, 'slow'),
      SourceOutcome.empty => (SourceHealth.ok, 'empty'),
      SourceOutcome.ok => (SourceHealth.ok, 'ok'),
    };
    final nowMs = _clock.now().millisecondsSinceEpoch;
    // Only a real response stamps last-success: timeout/blocked
    // mean it did not answer usefully, error means it failed.
    // A failure preserves the previous stamp instead of erasing
    // when the source last worked.
    final responded = switch (outcome) {
      SourceOutcome.ok || SourceOutcome.empty || SourceOutcome.slow => true,
      _ => false,
    };
    final written = await _putOrFalse(
      id,
      SourceHealthRecord(
        status: status,
        reason: reason,
        checkedAtMs: nowMs,
        responseMs:
            responseMs == null || responseMs < 0 ? null : responseMs,
        lastSuccessAtMs: responded
            ? nowMs
            : recordOf(id)?.lastSuccessAtMs,
      ).toMap(),
    );
    if (written) notifyListeners();
  }

  // ── Playback health ────────────────────────────────────────────────────────
  //
  // Deliberately a SEPARATE record from the search one above, under its own
  // key, because the two fail independently and the interesting case is a
  // source where search is perfect and playback is dead: the site is up and the
  // pages parse, but the embed host moved and no playable link comes out. One
  // flag cannot say that, and collapsing them would report such a source as
  // healthy — which is exactly how a source quietly rots in someone's list.
  //
  // Nothing reads these yet except the health screen. Search ordering and
  // [isSkippable] stay on the search record alone, so a playback strike can
  // never make a source disappear from search.

  static String _playKey(EntityId id) => 'play::$id';

  /// How many DISTINCT titles must fail to resolve before playback is called
  /// dead. Per-title, not per-attempt: retrying the same broken title five
  /// times is one piece of evidence, not five, and a title genuinely missing
  /// from a source is not the source's fault.
  static const int deadAfterTitles = 6;

  /// Evidence older than this is dropped. A source that broke months ago and
  /// was fixed should not still be carrying strikes.
  static const Duration playbackWindow = Duration(days: 14);

  /// Records that [id] was asked for playable links for [titleKey].
  ///
  /// [ok] true the moment it returns any link — that clears the source outright,
  /// because one success proves the path works. A failure is remembered per
  /// title so repeated attempts at one broken title cannot convict a source.
  Future<void> recordPlayback(
    EntityId id,
    String titleKey, {
    required bool ok,
  }) async {
    // Siklus82 RB2 lime: titleKey blank bukan judul — gagal
    // berkunci blank tidak menulis bukti dan sukses blank
    // tidak menghapus bukti sah (pemanggil hanya jaga isEmpty,
    // url whitespace-only lolos).
    if (titleKey.trim().isEmpty) return;
    final box = _box;
    if (box == null) return;
    final key = _playKey(id);
    if (ok) {
      if (_getOrNull(key) == null) return;
      if (await _deleteOrFalse(key)) notifyListeners();
      return;
    }
    final now = _clock.now().millisecondsSinceEpoch;
    final cutoff = now - playbackWindow.inMilliseconds;
    final titles = _playbackEvidence(box.get(key), cutoff, now);
    titles[titleKey] = now;
    if (await _putOrFalse(key, titles)) notifyListeners();
  }

  /// Distinct titles that failed to produce a playable link recently.
  int playbackFailures(EntityId id) {
    final raw = _getOrNull(_playKey(id));
    if (raw is! Map) return 0;
    final cutoff =
        _clock.now().millisecondsSinceEpoch - playbackWindow.inMilliseconds;
    final nowMs = _clock.now().millisecondsSinceEpoch;
    // AY23: a future strike never expires under a plain
    // >= cutoff check; count only evidence inside the window.
    return _playbackEvidence(raw, cutoff, nowMs).length;
  }


  /// Siklus79 RB2 lime: bukti playback junk fail-closed.
  /// Kunci non-string diabaikan (bukan Map.from yang melempar)
  /// dan nilai hanya num finite di dalam jendela yang
  /// dipertahankan — NaN/Infinity toInt() melempar, junk
  /// non-num bukan bukti. AY23: future/stale terprune sama.
  /// Siklus82: kunci String kosong/whitespace juga bukan
  /// judul — 6 varian blank junk tidak boleh memvonis mati;
  /// kunci sah utuh persis termasuk padding.
  static Map<String, int> _playbackEvidence(
    Object? raw,
    int cutoff,
    int now,
  ) {
    if (raw is! Map) return <String, int>{};
    return <String, int>{
      for (final e in raw.entries)
        if (e.key is String &&
            (e.key as String).trim().isNotEmpty &&
            e.value is num &&
            (e.value as num).isFinite &&
            (e.value as num).toInt() >= cutoff &&
            (e.value as num).toInt() <= now)
          e.key as String: (e.value as num).toInt(),
    };
  }

  /// True when enough DIFFERENT titles have failed that the source is very
  /// likely broken for playback. Advisory only — it drives what the health
  /// screen offers, never anything automatic.
  bool playbackLooksDead(EntityId id) =>
      playbackFailures(id) >= deadAfterTitles;

  /// Forgets playback evidence for [id] — after a reinstall, or when the user
  /// decides to keep the source anyway.
  Future<void> clearPlayback(EntityId id) async {
    if (await _deleteOrFalse(_playKey(id))) notifyListeners();
  }

  /// Drops the SEARCH record for [id] so it's treated as healthy/unknown again.
  ///
  /// Deliberately leaves the playback record alone. Search calls this when the
  /// user retries a failed source, and a retried search says nothing about
  /// whether that source can still produce a video — wiping it there would
  /// quietly reset the evidence for anyone who ever hits retry, and the
  /// playback signal would never accumulate. [clearPlayback] is the other half.
  Future<void> clear(EntityId id) async {
    if (await _deleteOrFalse(id)) notifyListeners();
  }
  // Siklus200: box source_health bisa sudah terbuka jalur
  // Box<dynamic>/Box<Object?>/Box<Object> oleh jalur lain, atau
  // tipe asing (Box<int>/Box<bool>) - Hive.box polos throw
  // HiveError dan bocor lewat read/write/delete. Baca/tulis/hapus
  // lewat tipe benar-benar; tipe asing fail-closed (default,
  // tulis ditolak zero-write box asing utuh tanpa
  // reopen/quarantine, tanpa notify), tertutup dibuka lagi
  // seperti semula lewat init/openBoxSafely.
  Object? _getOrNull(String key) =>
      WhitelistedBox.openOrNull(boxName)?.get(key);

  Future<bool> _putOrFalse(String key, Object? value) async {
    if (!Hive.isBoxOpen(boxName)) {
      try {
        await init();
      } catch (_) {
        // Best-effort: Hive belum init/path null tidak boleh
        // meledak sesudah probe selesai (source_health_screen).
        return false;
      }
    }
    final box = WhitelistedBox.openOrNull(boxName);
    if (box == null) return false;
    await box.put(key, value);
    return true;
  }

  Future<bool> _deleteOrFalse(String key) async {
    if (!Hive.isBoxOpen(boxName)) {
      try {
        await init();
      } catch (_) {
        return false;
      }
    }
    final box = WhitelistedBox.openOrNull(boxName);
    if (box == null) return false;
    await box.delete(key);
    return true;
  }

}
