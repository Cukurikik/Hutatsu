import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/network/network_status.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';

/// A mode the persistent indicator can announce. Order is display order.
enum PersistentMode { kids, incognito, offline }

/// Which modes are provably active right now.
///
/// Fail-closed on identity: [isKids] is only believed once
/// [identityLoaded] — before that the active profile is a placeholder
/// default, and announcing (or denying) Kids from it would show the
/// wrong mode. Incognito is a device switch and offline is a network
/// probe; neither depends on identity, so both may show while the
/// profile is still loading. Offline is only claimed on a positive
/// `online == false`: `null` means "not probed yet", never offline.
///
/// [suppressIncognito] exists for the Home tab, whose header already
/// carries the tappable incognito chip — the indicator must not
/// duplicate it there, but covers every other main screen.
List<PersistentMode> resolvePersistentModes({
  required bool identityLoaded,
  required bool isKids,
  required bool incognito,
  required bool? online,
  bool suppressIncognito = false,
}) => [
  if (identityLoaded && isKids) PersistentMode.kids,
  if (incognito && !suppressIncognito) PersistentMode.incognito,
  if (online == false) PersistentMode.offline,
];

/// Small persistent pills in the top corner of the main screens
/// (UX19): Kids / incognito / offline, only while each is active.
///
/// Before this, incognito was only visible in the Home header, Kids
/// only in the profile list, and offline only as a transient banner
/// on the flip — on every other tab all three were invisible. The
/// pills carry no title or content, never take taps or focus, and
/// render nothing at all when no mode is active, so the shell layout
/// is unchanged in the common case.
///
/// The listenable/callback parameters are test seams; production
/// reads [ViewerProfileStore], [IncognitoMode] and [NetworkStatus].
class PersistentModeIndicator extends StatelessWidget {
  const PersistentModeIndicator({
    super.key,
    this.suppressIncognito = false,
    this.incognitoListenable,
    this.onlineListenable,
    this.profileListenable,
    this.identityLoaded,
    this.isKids,
  });

  final bool suppressIncognito;
  final ValueListenable<bool>? incognitoListenable;
  final ValueListenable<bool?>? onlineListenable;
  final Listenable? profileListenable;
  final bool Function()? identityLoaded;
  final bool Function()? isKids;

  @override
  Widget build(BuildContext context) {
    final profiles = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    final incognito = incognitoListenable ?? IncognitoMode.notifier;
    final online = onlineListenable ?? NetworkStatus.online;
    return ListenableBuilder(
      listenable: Listenable.merge([
        incognito,
        online,
        profileListenable ??
            (profiles == null
                ? null
                : Listenable.merge([
                    profiles.active,
                    profiles.identityRevision,
                    profiles.contextRevision,
                    profiles.revision,
                  ])),
      ]),
      builder: (context, _) {
        final modes = resolvePersistentModes(
          identityLoaded:
              identityLoaded?.call() ??
              ((profiles?.isLoadedForCurrentUser ?? false) &&
                  profiles?.active.value != null),
          isKids: isKids?.call() ?? (profiles?.activeProfile.isKids ?? false),
          incognito: incognito.value,
          online: online.value,
          suppressIncognito: suppressIncognito,
        );
        if (modes.isEmpty) return const SizedBox.shrink();
        return ExcludeFocus(
          // Taps and D-pad focus pass through; the Semantics labels
          // below still reach screen readers.
          child: IgnorePointer(
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 6,
              runSpacing: 6,
              children: [for (final mode in modes) _ModePill(mode: mode)],
            ),
          ),
        );
      },
    );
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({required this.mode});

  final PersistentMode mode;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (icon, label, semanticLabel, color) = switch (mode) {
      PersistentMode.kids => (
        Icons.child_care_rounded,
        l10n.modeKids,
        l10n.modeKidsActive,
        AppColors.accent,
      ),
      PersistentMode.incognito => (
        Icons.visibility_off_rounded,
        l10n.incognito,
        l10n.incognitoMode,
        AppColors.accent,
      ),
      PersistentMode.offline => (
        Icons.wifi_off_rounded,
        l10n.modeOffline,
        l10n.modeOfflineActive,
        AppColors.warning,
      ),
    };
    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: DecoratedBox(
          key: ValueKey('mode-indicator-${mode.name}'),
          decoration: BoxDecoration(
            color: AppColors.surface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 5),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppText.fontFamily,
                      fontFamilyFallback: AppText.fontFamilyFallback,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                      color: color,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
