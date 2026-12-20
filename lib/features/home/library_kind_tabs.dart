import 'package:flutter/material.dart';

import '../../core/mode/content_mode.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import '../../l10n/ui_strings.dart';

/// Segmented Anime/Manga/Novel switch for the Library header: a
/// sliding accent capsule behind the picked kind. Purely presentational
/// — the screen owns the picked kind and what a change invalidates.
class LibraryKindTabs extends StatelessWidget {
  const LibraryKindTabs({
    super.key,
    required this.kinds,
    required this.selected,
    required this.onSelected,
  });

  final List<ContentMode> kinds;
  final ContentMode selected;
  final ValueChanged<ContentMode> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      child: LayoutBuilder(
        builder: (context, c) {
          final segW = (c.maxWidth - 8) / kinds.length;
          return Container(
            height: 48,
            padding: const EdgeInsets.all(4),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(23),
            ),
            child: Stack(
              children: [
                AnimatedAlign(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment(
                    kinds.length == 1
                        ? 0
                        : -1 +
                              2 *
                                  (kinds.indexOf(selected) /
                                      (kinds.length - 1)),
                    0,
                  ),
                  child: Container(
                    width: segW,
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(19),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final k in kinds)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onSelected(k),
                          child: Center(
                            child: Text(
                              contentModeLabel(context.l10n, k),
                              style: AppText.body.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: selected == k
                                    ? Colors.white
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
