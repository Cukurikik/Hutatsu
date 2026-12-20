import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../di/injector.dart';
import '../network/network_status.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/viewer_profile.dart';
import '../theme/app_colors.dart';

/// Persistent mode indicator (UX19): small chips in the top corner of
/// every screen while a Kids profile, incognito, or offline state is
/// really active, so the mode is never a guess from behaviour alone.
///
/// Honesty rules, all from live state:
///  * Kids only once the identity is loaded AND the active profile is a
///    Kids profile. Before the identity loads nothing is claimed —
///    guessing Kids (or not-Kids) would be a false statement either
///    way, and the content gates already fail closed in that window.
///  * Incognito mirrors [IncognitoMode.notifier] exactly.
///  * Offline only when [NetworkStatus.online] is really `false`;
///    `null` (not probed yet) claims nothing. This complements the
///    transient network banner pill, which only announces changes
///    and then hides; the chip stays for as long as offline lasts.
///  * Chips carry mode labels only — never a profile name, account,
///    or title — and never take taps or D-pad focus.
enum HutatsuMode { kids, incognito, offline }

/// Which modes to show, in display order.
List<HutatsuMode> resolveHutatsuModes({
  required bool identityLoaded,
  required bool isKidsProfile,
  required bool incognito,
  required bool? online,
}) => [
  if (identityLoaded && isKidsProfile) HutatsuMode.kids,
  if (incognito) HutatsuMode.incognito,
  if (online == false) HutatsuMode.offline,
];

class ModeIndicator extends StatelessWidget {
  const ModeIndicator({
    super.key,
    this.incognito,
    this.online,
    this.identityChanges,
    this.identity,
  });

  /// Test seams; production reads the live stores.
  final ValueListenable<bool>? incognito;
  final ValueListenable<bool?>? online;
  final Listenable? identityChanges;
  final ({bool loaded, bool isKids}) Function()? identity;

  ({bool loaded, bool isKids}) _identityNow() {
    if (identity != null) return identity!();
    final store = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    if (store == null) return (loaded: false, isKids: false);
    return (
      loaded: store.isLoadedForCurrentUser,
      isKids: store.activeProfile.isKids,
    );
  }

  Listenable _listenable() {
    final store = identity == null && sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    return Listenable.merge([
      incognito ?? IncognitoMode.notifier,
      online ?? NetworkStatus.online,
      ?identityChanges,
      ?store?.active,
      ?store?.identityRevision,
      ?store?.revision,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _listenable(),
      builder: (context, _) {
        final id = _identityNow();
        final modes = resolveHutatsuModes(
          identityLoaded: id.loaded,
          isKidsProfile: id.isKids,
          incognito: (incognito ?? IncognitoMode.notifier).value,
          online: (online ?? NetworkStatus.online).value,
        );
        if (modes.isEmpty) return const SizedBox.shrink();
        final l10n = context.l10n;
        String label(HutatsuMode mode) => switch (mode) {
          HutatsuMode.kids => l10n.profileKidsProfile,
          HutatsuMode.incognito => l10n.incognito,
          HutatsuMode.offline => l10n.modeIndicatorOffline,
        };
        IconData icon(HutatsuMode mode) => switch (mode) {
          HutatsuMode.kids => Icons.child_care_rounded,
          HutatsuMode.incognito => Icons.visibility_off_rounded,
          HutatsuMode.offline => Icons.cloud_off_rounded,
        };
        return IgnorePointer(
          child: ExcludeFocus(
            child: Semantics(
              container: true,
              label: modes.map(label).join(', '),
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final mode in modes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Material(
                          color: AppColors.surface.withValues(alpha: 0.92),
                          shape: StadiumBorder(
                            side: BorderSide(color: AppColors.hairline),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  icon(mode),
                                  size: 14,
                                  color: AppColors.textPrimary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  label(mode),
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
