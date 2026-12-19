import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../theme/app_colors.dart';

/// A persistent app mode the user should never have to guess about.
///
/// UX19: before this, incognito was only badged in the Home header,
/// Kids had no persistent badge at all, and offline was a transient
/// pill that auto-hid after 2.5 s (and stayed silent for the first
/// answer after launch). A mode that changes what the app records,
/// shows, or can fetch must stay visible on every screen, not just
/// the one where it was switched on.
enum ModeIndicatorKind { kids, incognito, offline }

/// Resolves which mode chips to show, in display order.
///
/// Fail-closed on identity: the Kids chip is only asserted when the
/// identity is proven loaded AND the active profile is Kids. Before
/// the first load the active profile is a non-Kids fallback, so
/// reading it directly would silently claim "not Kids" for a Kids
/// profile that has not loaded yet; instead nothing is claimed.
/// Incognito and offline are device modes known synchronously, so
/// they are shown even while identity is unloaded — the chips carry
/// only a generic mode label, never a title, profile name, or any
/// other personal data. Offline is only asserted on a proven
/// `online == false`; `null` (not probed yet) claims nothing.
List<ModeIndicatorKind> resolveModeIndicators({
  required bool identityLoaded,
  required bool isKids,
  required bool incognito,
  required bool? online,
}) => [
  if (identityLoaded && isKids) ModeIndicatorKind.kids,
  if (incognito) ModeIndicatorKind.incognito,
  if (online == false) ModeIndicatorKind.offline,
];

/// Presentational chips for [resolveModeIndicators]. Pure: the live
/// wiring lives in `mode_indicator_live.dart` so this file (and its
/// tests) never pull the injector graph.
///
/// The chips never take taps or focus ([IgnorePointer] +
/// [ExcludeFocus]): they overlay every route from the
/// `MaterialApp.builder` stack, including Player/Reader controls and
/// TV D-pad surfaces, so they must not steal a tap, a focus stop, or
/// a remote key. Leaving incognito stays where it already was (the
/// tappable Home chip and Settings), never an accidental overlay tap.
class ModeIndicatorChips extends StatelessWidget {
  const ModeIndicatorChips({super.key, required this.kinds});

  final List<ModeIndicatorKind> kinds;

  @override
  Widget build(BuildContext context) {
    if (kinds.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    // TV / large surfaces get a slightly larger chip so the mode is
    // readable across the room; phones stay compact in the corner.
    final large = MediaQuery.sizeOf(context).width >= 900;
    return IgnorePointer(
      child: ExcludeFocus(
        child: Semantics(
          container: true,
          label: kinds.map((kind) => _label(l10n, kind)).join(', '),
          // One announcement for the whole indicator, not one per
          // chip plus the container label again.
          child: ExcludeSemantics(
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final kind in kinds)
                  _ModeChip(
                    kind: kind,
                    label: _label(l10n, kind),
                    large: large,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _label(AppLocalizations l10n, ModeIndicatorKind kind) =>
      switch (kind) {
        ModeIndicatorKind.kids => l10n.modeIndicatorKids,
        ModeIndicatorKind.incognito => l10n.incognito,
        ModeIndicatorKind.offline => l10n.modeIndicatorOffline,
      };
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({required this.kind, required this.label, required this.large});

  final ModeIndicatorKind kind;
  final String label;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (kind) {
      ModeIndicatorKind.kids => (Icons.child_care_rounded, AppColors.warning),
      ModeIndicatorKind.incognito => (
        Icons.visibility_off_rounded,
        AppColors.accent,
      ),
      ModeIndicatorKind.offline => (
        Icons.cloud_off_rounded,
        AppColors.warning,
      ),
    };
    return DecoratedBox(
      key: ValueKey('mode-indicator-${kind.name}'),
      decoration: BoxDecoration(
        // Mostly-opaque dark backing so the chip stays legible over
        // bright posters/video without hiding what is under it.
        color: const Color(0xB3000000),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: large ? 12 : 9,
          vertical: large ? 7 : 5,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: large ? 16 : 13, color: color),
            const SizedBox(width: 5),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: large ? 13 : 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
