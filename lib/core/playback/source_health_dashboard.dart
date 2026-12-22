/// UX5 source health dashboard model: honest per-source status,
/// latency and last success, plus one-tap switching rules.
///
/// Pure and probe-free by construction. The dashboard reads records
/// the search/probe paths already wrote to [SourceHealthStore]; it
/// never fetches an index, a manifest or any source content itself,
/// so opening it cannot hammer a source, trip a rate limit, or
/// install anything. A source with no record is [notChecked] —
/// never silently healthy — and a failed source keeps the time it
/// last actually responded, so "broken since when" is answerable.
///
/// Switching is gated twice: the privacy gate (Kids / guest /
/// incognito / unloaded identity, the same fail-closed context the
/// Detail transparency section uses) must allow it, and the target
/// must be an already-installed source that recently responded.
/// Community sources are never installed by this dashboard; an
/// unverified-provenance source can be seen but not switched to.
library;

import 'source_health_store.dart';
import 'source_transparency.dart' show SourceTransparencyBlock;
import 'package:hutatsu/core/types/id_url_types.dart';

/// What the last recorded outcome says about a source.
enum SourceDashboardStatus {
  /// Responded within the slow threshold.
  healthy,

  /// Responded, but slower than [SourceHealthStore.slowThreshold].
  slow,

  /// Last outcome was a hard error.
  failed,

  /// No outcome recorded yet. Unknown stays unknown.
  notChecked,
}

/// Where a source came from, as far as the app can prove.
///
/// [unverified] is the honest default when provenance cannot be
/// proven; it is never upgraded by guessing.
enum SourceTrustLabel {
  /// Bundled / officially managed by Hutatsu.
  official,

  /// Installed by the user from a known community repository.
  community,

  /// Provenance not proven. Visible, never auto-installed and
  /// never a one-tap switch target.
  unverified,
}

/// One dashboard row. Holds display facts only: no URLs, headers
/// or credentials ever enter a row.
class SourceDashboardEntry {
  const SourceDashboardEntry({
    required this.id,
    required this.name,
    required this.status,
    required this.trust,
    required this.isActive,
    required this.canSwitch,
    this.latencyMs,
    this.lastCheckedAt,
    this.lastSuccessAt,
  });

  final EntityId id;
  final String name;
  final SourceDashboardStatus status;
  final SourceTrustLabel trust;
  final bool isActive;

  /// True only when every gate passes: privacy gate allowed,
  /// source installed (it is in the caller's loaded list),
  /// recently responded, provenance proven, and not already the
  /// active source.
  final bool canSwitch;

  /// Last measured response time; null unless the source actually
  /// responded. A failure's elapsed time is not latency.
  final int? latencyMs;

  final DateTime? lastCheckedAt;

  /// Last time the source actually responded, preserved across
  /// later failures. Null when it never has (or predates the
  /// field — unknown, never invented).
  final DateTime? lastSuccessAt;
}

/// The whole dashboard: rows plus the refusal reason when the
/// privacy gate is closed. When [block] is non-null [entries] is
/// empty — a blocked context names no sources at all.
class SourceHealthDashboard {
  const SourceHealthDashboard({required this.entries, this.block});

  final List<SourceDashboardEntry> entries;
  final SourceTransparencyBlock? block;

  int countOf(SourceDashboardStatus s) =>
      entries.where((e) => e.status == s).length;
}

/// AY22 gelombang-22: how long a responded record still counts
/// as "recently responded" for switching. Older than this the
/// row reads [SourceDashboardStatus.notChecked] — unknown again,
/// never a stale healthy lie. A failed record goes stale after
/// [SourceHealthStore.recheckWindow], matching isSkippable: the
/// source may be retried, so the dashboard must not brand it
/// failed forever.
const Duration sourceDashboardRespondedWindow = Duration(hours: 24);

/// Builds the dashboard from already-loaded sources and their
/// stored records. [trustById] carries proven provenance; a
/// missing id reads as [SourceTrustLabel.unverified].
///
/// [now] enables freshness: stale failed/responded records read
/// as notChecked (last-checked/last-success still shown, latency
/// and switching withdrawn). Without [now] the legacy behaviour
/// is exact, so pure callers/tests keep their meaning.
SourceHealthDashboard buildSourceHealthDashboard({
  required List<({EntityId id, String name})> sources,
  required SourceHealthRecord? Function(EntityId id) recordOf,
  required Map<EntityId, SourceTrustLabel> trustById,
  required EntityId? activeId,
  required SourceTransparencyBlock? block,
  DateTime? now,
}) {
  if (block != null) {
    return SourceHealthDashboard(entries: const [], block: block);
  }
  final entries = <SourceDashboardEntry>[];
  final seen = <EntityId>{};
  for (final s in sources) {
    if (!seen.add(s.id)) continue;
    final record = recordOf(s.id);
    final trust = trustById[s.id] ?? SourceTrustLabel.unverified;
    final status = _statusOf(record, now: now);
    final responded =
        status == SourceDashboardStatus.healthy ||
        status == SourceDashboardStatus.slow;
    entries.add(
      SourceDashboardEntry(
        id: s.id,
        name: s.name,
        status: status,
        trust: trust,
        isActive: s.id == activeId,
        canSwitch:
            responded &&
            trust != SourceTrustLabel.unverified &&
            s.id != activeId,
        latencyMs: responded ? record?.responseMs : null,
        lastCheckedAt: record?.checkedAt,
        lastSuccessAt: record?.lastSuccessAt,
      ),
    );
  }
  entries.sort((a, b) {
    final byStatus = _rank(a.status).compareTo(_rank(b.status));
    if (byStatus != 0) return byStatus;
    final la = a.latencyMs ?? 1 << 30;
    final lb = b.latencyMs ?? 1 << 30;
    if (la != lb) return la.compareTo(lb);
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return SourceHealthDashboard(entries: entries);
}

int _rank(SourceDashboardStatus s) => switch (s) {
  SourceDashboardStatus.healthy => 0,
  SourceDashboardStatus.slow => 1,
  SourceDashboardStatus.notChecked => 2,
  SourceDashboardStatus.failed => 3,
};

SourceDashboardStatus _statusOf(
  SourceHealthRecord? record, {
  DateTime? now,
}) {
  if (record == null) return SourceDashboardStatus.notChecked;
  final failed = record.status == SourceHealth.dead ||
      record.reason == 'timeout' ||
      record.reason == 'blocked';
  if (now != null) {
    final age = now.difference(record.checkedAt);
    // AY23 gelombang-23: a future record (clock rollback /
    // junk) is unknown again, not fresh forever — latency
    // and switching are withdrawn like a stale record.
    if (age.isNegative) return SourceDashboardStatus.notChecked;
    if (failed && age >= SourceHealthStore.recheckWindow) {
      return SourceDashboardStatus.notChecked;
    }
    if (!failed && age >= sourceDashboardRespondedWindow) {
      return SourceDashboardStatus.notChecked;
    }
  }
  if (failed) {
    return SourceDashboardStatus.failed;
  }
  // AY22: timeout/blocked tercatat status ok (tidak di-skip di
  // search) tapi BUKAN healthy di dashboard; slow tetap slow
  // walau responseMs di bawah ambang. Reason 'empty' hidup
  // (merespons tanpa isi) dan jatuh ke healthy di bawah,
  // dibedakan lewat record.reason, bukan disembunyikan.
  if (record.reason == 'slow') return SourceDashboardStatus.slow;
  final ms = record.responseMs;
  if (ms != null && ms > SourceHealthStore.slowThreshold.inMilliseconds) {
    return SourceDashboardStatus.slow;
  }
  return SourceDashboardStatus.healthy;
}
