/// UX24 source setup wizard model: first extension install,
/// health check, and the automatic fallback order — as one
/// guided sequence over state that already exists.
///
/// Built on the UX5 dashboard model ([SourceHealthDashboard]):
/// health counts and trust labels come from there, never from a
/// second reading of the records. The fallback list is the
/// caller's Auto Resolve sweep candidates (`sweepCandidates`)
/// truncated to the sweep cap — the exact order the sweep walks,
/// preserved as given and never re-sorted by health here, so the
/// wizard cannot show an order the app does not actually use.
///
/// Pure and probe-free by construction: building a wizard reads
/// no index, manifest or source content, installs nothing, and
/// tests nothing. Community extensions are never installed by
/// the wizard; an unverified source keeps its label in the
/// fallback list so the user sees what they chose themselves.
/// When the privacy gate is closed the wizard names no sources
/// at all — no rows, no counts, no fallback positions.
library;

import 'source_health_dashboard.dart';
import 'source_transparency.dart' show SourceTransparencyBlock;
import 'package:hutatsu/core/types/id_url_types.dart';

/// Where one wizard step stands.
enum SourceSetupStepStatus {
  /// The step's outcome is already in place.
  done,

  /// The user can do this step now.
  todo,

  /// An earlier step (or the privacy gate) must clear first.
  blocked,
}

/// One row of the automatic fallback order: a source Auto
/// Resolve will try, at its real sweep position.
class SourceFallbackEntry {
  const SourceFallbackEntry({
    required this.id,
    required this.name,
    required this.sweepPosition,
    required this.status,
    required this.trust,
  });

  final EntityId id;
  final String name;

  /// 1-based position in the sweep, before any display
  /// filtering. A gap means a source at that position is not
  /// named here (e.g. NSFW-flagged while the 18+ toggle is
  /// off) — positions are never renumbered into a lie.
  final int sweepPosition;

  /// Recorded health from the UX5 dashboard; [notChecked] when
  /// the source has no dashboard row (unknown stays unknown).
  final SourceDashboardStatus status;

  /// Proven provenance from the UX5 dashboard; unverified is
  /// the honest default and is shown, never upgraded.
  final SourceTrustLabel trust;

  bool get responded =>
      status == SourceDashboardStatus.healthy ||
      status == SourceDashboardStatus.slow;
}

/// The whole wizard: step verdicts plus the facts behind them.
class SourceSetupWizard {
  const SourceSetupWizard({
    required this.block,
    required this.installedCount,
    required this.healthyCount,
    required this.slowCount,
    required this.failedCount,
    required this.notCheckedCount,
    required this.fallback,
    required this.cap,
    required this.hiddenFallbackCount,
  });

  /// Non-null when the privacy gate is closed; every other
  /// field is then empty/zero and names nothing.
  final SourceTransparencyBlock? block;

  final int installedCount;
  final int healthyCount;
  final int slowCount;
  final int failedCount;
  final int notCheckedCount;

  /// The fallback order Auto Resolve walks, capped, in sweep
  /// order, minus sources that must not be named right now.
  final List<SourceFallbackEntry> fallback;

  /// How many sources the sweep may try before giving up.
  final int cap;

  /// Fallback positions withheld from display (never named).
  final int hiddenFallbackCount;

  int get respondedCount => healthyCount + slowCount;

  /// Step 1: at least one extension/source is installed.
  SourceSetupStepStatus get installStep {
    if (block != null) return SourceSetupStepStatus.blocked;
    return installedCount > 0
        ? SourceSetupStepStatus.done
        : SourceSetupStepStatus.todo;
  }

  /// Step 2: at least one installed source has actually
  /// responded in a recorded check. All-failed or never-checked
  /// is not done — unknown and broken stay honest.
  SourceSetupStepStatus get healthStep {
    if (block != null || installedCount == 0) {
      return SourceSetupStepStatus.blocked;
    }
    return respondedCount > 0
        ? SourceSetupStepStatus.done
        : SourceSetupStepStatus.todo;
  }

  /// Step 3: the automatic fallback order reaches at least one
  /// source that has responded. An order of only failed or
  /// unchecked sources exists, but it is not set up yet.
  SourceSetupStepStatus get fallbackStep {
    if (block != null || installedCount == 0) {
      return SourceSetupStepStatus.blocked;
    }
    return fallback.any((e) => e.responded)
        ? SourceSetupStepStatus.done
        : SourceSetupStepStatus.todo;
  }

  bool get isComplete =>
      installStep == SourceSetupStepStatus.done &&
      healthStep == SourceSetupStepStatus.done &&
      fallbackStep == SourceSetupStepStatus.done;
}

/// Builds the wizard from the UX5 [dashboard] and the sweep's
/// own candidate list.
///
/// [sweepCandidates] must be the existing sweep order (the same
/// list `sweepList` truncates); it is preserved exactly,
/// deduplicated by id (first occurrence wins, matching the
/// sweep), and truncated to [cap]. [hiddenIds] are sources that
/// must not be named in this context (NSFW-flagged while the
/// 18+ toggle is off): they keep their sweep position out of
/// the display and are counted, never named.
SourceSetupWizard buildSourceSetupWizard({
  required SourceHealthDashboard dashboard,
  required List<({EntityId id, String name})> sweepCandidates,
  required int cap,
  Set<EntityId> hiddenIds = const {},
}) {
  if (dashboard.block != null) {
    return SourceSetupWizard(
      block: dashboard.block,
      installedCount: 0,
      healthyCount: 0,
      slowCount: 0,
      failedCount: 0,
      notCheckedCount: 0,
      fallback: const [],
      cap: cap,
      hiddenFallbackCount: 0,
    );
  }
  final byId = {for (final e in dashboard.entries) e.id: e};
  final fallback = <SourceFallbackEntry>[];
  final seen = <EntityId>{};
  var hidden = 0;
  var position = 0;
  for (final s in sweepCandidates) {
    // Cap first, exactly like `sweepList` truncates the sweep;
    // deduplication and hiding only affect the display.
    if (position >= cap) break;
    position++;
    if (!seen.add(s.id)) continue;
    if (hiddenIds.contains(s.id)) {
      hidden++;
      continue;
    }
    final row = byId[s.id];
    fallback.add(
      SourceFallbackEntry(
        id: s.id,
        name: s.name,
        sweepPosition: position,
        status: row?.status ?? SourceDashboardStatus.notChecked,
        trust: row?.trust ?? SourceTrustLabel.unverified,
      ),
    );
  }
  return SourceSetupWizard(
    block: null,
    installedCount: dashboard.entries.length,
    healthyCount: dashboard.countOf(SourceDashboardStatus.healthy),
    slowCount: dashboard.countOf(SourceDashboardStatus.slow),
    failedCount: dashboard.countOf(SourceDashboardStatus.failed),
    notCheckedCount: dashboard.countOf(SourceDashboardStatus.notChecked),
    fallback: fallback,
    cap: cap,
    hiddenFallbackCount: hidden,
  );
}
