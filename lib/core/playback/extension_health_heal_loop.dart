/// Extension/source health heal loop (round A3).
///
/// Turns recorded health evidence into a bounded, self-limiting recovery
/// plan instead of a permanent blacklist or an endless retry hammer:
///
///  * a fresh "dead" mark is left alone until its recheck window lapses;
///  * a stale dead mark earns exactly one recheck probe;
///  * repeated probe failures back off exponentially (capped) and then
///    open a circuit breaker — the source is parked, not deleted, and a
///    human can still retry it manually;
///  * "empty but answered" and "blocked" are alive signals, never strikes;
///  * playback-dead evidence (many distinct titles, no playable link) is
///    advisory: it suggests quarantine in the health screen, it never
///    uninstalls, disables, or hides anything by itself.
///
/// Pure decision logic plus a runner with injected probe/clock/sleep, so
/// the loop is testable without timers, network, or a device.
library;

import 'package:hutatsu/core/types/id_url_types.dart';

import 'source_health_store.dart';

enum HealAction {
  /// Healthy, or evidence too fresh to act on.
  none,

  /// Stale dead mark: run one probe now.
  recheck,

  /// Probe just proved the source alive: clear the dead mark.
  clearDeadMark,

  /// Circuit open / backoff not elapsed: wait, do not probe.
  waitBackoff,

  /// Playback looks dead across many titles: surface to the user.
  /// Advisory only — never auto-disable or auto-remove.
  suggestQuarantine,
}

class HealDecision {
  const HealDecision(this.action, this.reason, {this.retryAfter});
  final HealAction action;
  final String reason;
  final Duration? retryAfter;
  @override
  String toString() => 'HealDecision(${action.name}, $reason)';
}

/// Per-source heal bookkeeping (in-memory; health evidence itself stays in
/// [SourceHealthStore]). Deliberately not persisted: after an app restart
/// a parked source gets one fresh chance, which is the desired behaviour.
class HealState {
  int consecutiveProbeFailures = 0;
  DateTime? lastProbeAt;
  DateTime? circuitOpenedAt;
}

class ExtensionHealthHealLoop {
  ExtensionHealthHealLoop({
    this.baseBackoff = const Duration(minutes: 5),
    this.maxBackoff = const Duration(hours: 6),
    this.maxProbeFailures = 4,
    this.circuitCooldown = const Duration(hours: 12),
  });

  final Duration baseBackoff;
  final Duration maxBackoff;

  /// Failures before the circuit opens and probing stops entirely.
  final int maxProbeFailures;
  final Duration circuitCooldown;

  final Map<String, HealState> _states = {};
  HealState stateOf(String id) => _states.putIfAbsent(id, HealState.new);

  /// Exponential backoff for the n-th consecutive failure (1-based), capped.
  Duration backoffFor(int failures) {
    if (failures <= 0) return Duration.zero;
    var ms = baseBackoff.inMilliseconds << (failures - 1).clamp(0, 20);
    if (ms > maxBackoff.inMilliseconds) ms = maxBackoff.inMilliseconds;
    return Duration(milliseconds: ms);
  }

  /// Decide what to do with one source given its recorded evidence.
  ///
  /// [record] is the search-health record (null = never checked),
  /// [playbackFailures] the distinct-title playback strike count, and
  /// [now] injected for tests.
  HealDecision decide({
    required String id,
    required SourceHealthRecord? record,
    required int playbackFailures,
    required DateTime now,
  }) {
    final state = stateOf(id);
    if (state.circuitOpenedAt != null) {
      final until = state.circuitOpenedAt!.add(circuitCooldown);
      if (now.isBefore(until)) {
        return HealDecision(
          HealAction.waitBackoff,
          'circuit terbuka sesudah ${state.consecutiveProbeFailures} '
              'probe gagal; sumber diparkir, bukan dihapus',
          retryAfter: until.difference(now),
        );
      }
      // Cooldown elapsed: one fresh chance, counters reset.
      state.circuitOpenedAt = null;
      state.consecutiveProbeFailures = 0;
    }
    if (playbackFailures >= SourceHealthStore.deadAfterTitles &&
        (record == null || record.status != SourceHealth.dead)) {
      return HealDecision(
        HealAction.suggestQuarantine,
        '$playbackFailures judul berbeda gagal diputar; '
            'sarankan karantina manual, jangan nonaktifkan otomatis',
      );
    }
    if (record == null || record.status != SourceHealth.dead) {
      return const HealDecision(HealAction.none, 'sehat atau belum dicek');
    }
    final age = now.difference(record.checkedAt);
    if (age < SourceHealthStore.recheckWindow) {
      return HealDecision(
        HealAction.waitBackoff,
        'tanda dead masih segar; tunggu jendela cek ulang',
        retryAfter: SourceHealthStore.recheckWindow - age,
      );
    }
    if (state.lastProbeAt != null &&
        state.consecutiveProbeFailures > 0) {
      final wait = backoffFor(state.consecutiveProbeFailures);
      final until = state.lastProbeAt!.add(wait);
      if (now.isBefore(until)) {
        return HealDecision(
          HealAction.waitBackoff,
          'backoff probe gagal ke-${state.consecutiveProbeFailures}',
          retryAfter: until.difference(now),
        );
      }
    }
    return const HealDecision(
      HealAction.recheck,
      'tanda dead kedaluwarsa; satu probe pemulihan',
    );
  }

  /// Fold a probe outcome back into the loop. Returns the follow-up action:
  /// alive outcomes (including empty/blocked/slow — the source answered)
  /// clear the dead mark; only a hard error counts as a failure.
  HealDecision recordProbeOutcome(
    String id,
    SourceOutcome outcome, {
    required DateTime now,
  }) {
    final state = stateOf(id);
    state.lastProbeAt = now;
    if (outcome != SourceOutcome.error) {
      state.consecutiveProbeFailures = 0;
      state.circuitOpenedAt = null;
      return HealDecision(
        HealAction.clearDeadMark,
        'probe menjawab (${outcome.name}); sumber hidup lagi',
      );
    }
    state.consecutiveProbeFailures++;
    if (state.consecutiveProbeFailures >= maxProbeFailures) {
      state.circuitOpenedAt = now;
      return HealDecision(
        HealAction.waitBackoff,
        'probe gagal ${state.consecutiveProbeFailures}x; circuit dibuka',
        retryAfter: circuitCooldown,
      );
    }
    return HealDecision(
      HealAction.waitBackoff,
      'probe gagal; backoff sebelum percobaan berikutnya',
      retryAfter: backoffFor(state.consecutiveProbeFailures),
    );
  }

  /// Manual retry by the user always wins over backoff/circuit.
  void resetForManualRetry(String id) => _states.remove(id);
}

/// Runs one heal pass over [ids]: decides per source, probes only those
/// due a recheck (at most [maxProbesPerPass], so a library full of dead
/// sources cannot stampede the network), and applies outcomes to [store].
///
/// [probe] must be a cheap liveness check supplied by the caller (the
/// loop itself knows no source protocol and sends nothing anywhere).
/// Returns the decisions taken, keyed by source id, for display/logging.
Future<Map<String, HealDecision>> runHealPass({
  required ExtensionHealthHealLoop loop,
  required SourceHealthStore store,
  required Iterable<String> ids,
  required Future<SourceOutcome> Function(String id) probe,
  required DateTime Function() now,
  int maxProbesPerPass = 3,
  Duration probeTimeout = const Duration(seconds: 15),
}) async {
  final out = <String, HealDecision>{};
  var probes = 0;
  for (final id in ids) {
    final decision = loop.decide(
      id: id,
      record: store.recordOf(EntityId(id)),
      playbackFailures: store.playbackFailures(EntityId(id)),
      now: now(),
    );
    if (decision.action != HealAction.recheck) {
      out[id] = decision;
      continue;
    }
    if (probes >= maxProbesPerPass) {
      out[id] = const HealDecision(
        HealAction.waitBackoff,
        'kuota probe per putaran habis; giliran berikutnya',
      );
      continue;
    }
    probes++;
    SourceOutcome outcome;
    try {
      outcome = await probe(id).timeout(probeTimeout);
    } catch (_) {
      outcome = SourceOutcome.error;
    }
    final followUp = loop.recordProbeOutcome(id, outcome, now: now());
    if (followUp.action == HealAction.clearDeadMark) {
      await store.record(EntityId(id), outcome);
    }
    out[id] = followUp;
  }
  return out;
}
