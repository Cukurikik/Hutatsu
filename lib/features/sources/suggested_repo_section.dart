import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../l10n/l10n.dart';
import 'suggested_repos.dart';

/// The "Suggested" section inside a format's add-repo dialog: one tile per
/// curated repository, Add on tap, or a disabled Added label when the
/// active profile already has it. Tapping only hands the repo URL to the
/// dialog's existing submit path ([onAdd]) — this widget stores nothing,
/// fetches nothing, and knows no format's persistence.
class SuggestedRepoSection extends StatelessWidget {
  const SuggestedRepoSection({
    super.key,
    required this.repos,
    required this.addedUrls,
    required this.onAdd,
    this.isTv = false,
    this.enabled = true,
  });

  final List<SuggestedRepo> repos;

  /// Repo URLs the active profile has already added for this format.
  final Iterable<String> addedUrls;

  /// Called with the tapped suggestion; the dialog routes it through the
  /// same submit path as its manual URL field.
  final void Function(SuggestedRepo repo) onAdd;

  /// TV tiles are D-pad focusable rows instead of InkWells.
  final bool isTv;

  /// False while an add is in flight (the native dialog's loading state).
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (repos.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.l10n.suggestedRepositories.toUpperCase(),
          style: AppText.overline,
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < repos.length; i++) ...[
          if (repos[i].group != null &&
              (i == 0 || repos[i - 1].group != repos[i].group)) ...[
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 8, bottom: 8),
              child: Text(
                suggestedRepoGroupLabel(context, repos[i].group!),
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          _SuggestedRepoTile(
            repo: repos[i],
            added: isSuggestedRepoAdded(repos[i], addedUrls),
            isTv: isTv,
            enabled: enabled,
            onAdd: () => onAdd(repos[i]),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 4),
      ],
    );
  }
}

/// Localised language/region group header for a suggestion group.
String suggestedRepoGroupLabel(
  BuildContext context,
  SuggestedRepoGroup group,
) {
  final l10n = context.l10n;
  return switch (group) {
    SuggestedRepoGroup.indonesia => l10n.suggestedGroupIndonesia,
    SuggestedRepoGroup.arabic => l10n.suggestedGroupArabic,
    SuggestedRepoGroup.french => l10n.suggestedGroupFrench,
    SuggestedRepoGroup.italian => l10n.suggestedGroupItalian,
    SuggestedRepoGroup.german => l10n.suggestedGroupGerman,
    SuggestedRepoGroup.ukrainian => l10n.suggestedGroupUkrainian,
    SuggestedRepoGroup.turkish => l10n.suggestedGroupTurkish,
    SuggestedRepoGroup.portuguese => l10n.suggestedGroupPortuguese,
    SuggestedRepoGroup.spanish => l10n.suggestedGroupSpanish,
    SuggestedRepoGroup.hindi => l10n.suggestedGroupHindi,
    SuggestedRepoGroup.bengali => l10n.suggestedGroupBengali,
    SuggestedRepoGroup.nordic => l10n.suggestedGroupNordic,
    SuggestedRepoGroup.general => l10n.suggestedGroupGeneral,
    SuggestedRepoGroup.special => l10n.suggestedGroupSpecial,
  };
}

class _SuggestedRepoTile extends StatelessWidget {
  const _SuggestedRepoTile({
    required this.repo,
    required this.added,
    required this.isTv,
    required this.enabled,
    required this.onAdd,
  });

  final SuggestedRepo repo;
  final bool added;
  final bool isTv;
  final bool enabled;
  final VoidCallback onAdd;

  String _subtitle(BuildContext context) {
    final l10n = context.l10n;
    final format = switch (repo.format) {
      SuggestedRepoFormat.hutatsu => l10n.zangetsu,
      SuggestedRepoFormat.mangayomi => 'Mangayomi',
      SuggestedRepoFormat.aniyomi => l10n.aniyomi,
      SuggestedRepoFormat.mihon => l10n.mihon,
      SuggestedRepoFormat.lnreader => l10n.lnreader,
      SuggestedRepoFormat.cloudstream => l10n.cloudStream,
    };
    final kind = switch (repo.kind) {
      SuggestedRepoKind.streaming => l10n.suggestedKindStreaming,
      SuggestedRepoKind.anime => l10n.anime,
      SuggestedRepoKind.manga => l10n.suggestedKindManga,
      SuggestedRepoKind.novel => l10n.suggestedKindNovel,
    };
    // LNReader plugins carry no 18+ marking to filter by — say so on the
    // tile instead of implying the catalogue is filtered.
    if (repo.format == SuggestedRepoFormat.lnreader) {
      return '$format · $kind · ${l10n.suggestedRepoNsfwUnmarked}';
    }
    final group = repo.group;
    if (group != null) {
      return '$format · $kind · ${suggestedRepoGroupLabel(context, group)}';
    }
    return '$format · $kind';
  }

  @override
  Widget build(BuildContext context) {
    final tappable = enabled && !added;
    final row = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        repo.name,
                        style: AppText.body.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (repo.nsfw == SuggestedRepoNsfw.mixed) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          context.l10n.suggestedRepoContainsNsfw,
                          style: AppText.overline.copyWith(
                            color: AppColors.accent,
                            fontSize: 9,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(_subtitle(context), style: AppText.caption),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (added)
            Text(
              context.l10n.suggestedRepoAlreadyAdded,
              style: AppText.body.copyWith(color: AppColors.textTertiary),
            )
          else
            Text(
              context.l10n.navTabsAdd,
              style: AppText.body.copyWith(
                color: tappable ? AppColors.accent : AppColors.textTertiary,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
    if (isTv) {
      if (!tappable) return row;
      return TvListFocusable(
        onTap: onAdd,
        semanticLabel: repo.name,
        child: row,
      );
    }
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: tappable ? onAdd : null, child: row),
    );
  }
}
