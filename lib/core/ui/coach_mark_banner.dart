import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../di/injector.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/viewer_profile.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../tv/tv_focusable.dart';
import 'coach_marks.dart';

/// A dismissible one-time hint card for [def], rendered inline at the surface
/// it explains. Renders nothing when the mark was already seen on this
/// profile, when coach marks are turned off, when identity is not loaded yet
/// (fail-closed), or when the mark is not kids-safe on a Kids profile.
///
/// The dismiss action is a [TvFocusable] so a D-pad can reach and activate it
/// on TV; on touch devices the same widget handles the tap.
class CoachMarkBanner extends StatelessWidget {
  const CoachMarkBanner({
    super.key,
    required this.def,
    required this.title,
    required this.body,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 12),
  });

  final CoachMarkDef def;
  final String title;
  final String body;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: CoachMarks.revision,
      builder: (context, _, _) {
        if (!sl.isRegistered<ViewerProfileStore>()) {
          return const SizedBox.shrink();
        }
        final store = sl<ViewerProfileStore>();
        if (!store.isLoadedForCurrentUser) return const SizedBox.shrink();
        final profileId = store.dataProfileId.value;
        final isKids = store.activeProfile.isKids;
        if (!CoachMarks.shouldShow(def, profileId: profileId, isKids: isKids)) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: padding,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
            decoration: BoxDecoration(
              color: AppColors.accentSoft,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.hairline),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lightbulb_outline_rounded,
                    color: AppColors.accent, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: AppText.body
                              .copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(body, style: AppText.caption),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TvFocusable(
                          semanticLabel: context.l10n.coachMarkGotIt,
                          onTap: () => CoachMarks.dismiss(
                            def,
                            profileId: profileId,
                            incognito: IncognitoMode.on,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            child: Text(
                              context.l10n.coachMarkGotIt,
                              style: AppText.body.copyWith(
                                color: AppColors.accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
