import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../network/network_status.dart';
import '../privacy/incognito_mode.dart';
import '../theme/app_colors.dart';

/// Persistent mode indicator (UX19): small chips in the top corner of
/// every screen while an incognito or offline state is really active,
/// so the mode is never a guess from behaviour alone.
///
/// Honesty rules, all from live state:
///  * Incognito mirrors [IncognitoMode.notifier] exactly.
///  * Offline only when [NetworkStatus.online] is really `false`;
///    `null` (not probed yet) claims nothing. This complements the
///    transient network banner pill, which only announces changes
///    and then hides; the chip stays for as long as offline lasts.
///  * Chips carry mode labels only — never a profile name, account,
///    or title — and never take taps or D-pad focus.
enum HutatsuMode { incognito, offline }

/// Which modes to show, in display order.
List<HutatsuMode> resolveHutatsuModes({
  required bool incognito,
  required bool? online,
}) => [
  if (incognito) HutatsuMode.incognito,
  if (online == false) HutatsuMode.offline,
];

class ModeIndicator extends StatelessWidget {
  const ModeIndicator({super.key, this.incognito, this.online});

  /// Test seams; production reads the live stores.
  final ValueListenable<bool>? incognito;
  final ValueListenable<bool?>? online;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        incognito ?? IncognitoMode.notifier,
        online ?? NetworkStatus.online,
      ]),
      builder: (context, _) {
        final modes = resolveHutatsuModes(
          incognito: (incognito ?? IncognitoMode.notifier).value,
          online: (online ?? NetworkStatus.online).value,
        );
        if (modes.isEmpty) return const SizedBox.shrink();
        final l10n = context.l10n;
        String label(HutatsuMode mode) => switch (mode) {
          HutatsuMode.incognito => l10n.incognito,
          HutatsuMode.offline => l10n.modeIndicatorOffline,
        };
        IconData icon(HutatsuMode mode) => switch (mode) {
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
