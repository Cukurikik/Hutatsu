import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../theme/app_colors.dart';
import 'tv_focus_restore.dart';
import 'tv_focusable.dart';

/// UX23 TV focus preview + remote context menu for poster cards.
///
/// Resting D-pad focus on a card for [kTvFocusPreviewDelay] reveals a
/// silent info panel over the artwork: title, the metadata the row
/// already carries (year, score, quality, dub, progress, genres).
/// Silent means exactly that — no audio, no trailer player, and no
/// detail fetch while browsing. A catalogue row states no synopsis or
/// trailer (see MediaItem), and fetching detail for every card focus
/// rests on would hammer the source and spin a decoder on low-end
/// boxes for a glance. The panel is a gradient and text only: no
/// blur, no extra image load (special-channel art keeps PosterCard's
/// own loading path untouched).
const Duration kTvFocusPreviewDelay = Duration(milliseconds: 1200);

/// Fade for the preview panel; zero under reduced motion.
const Duration kTvFocusPreviewFade = Duration(milliseconds: 220);

/// One metadata line for the preview panel, or null when the row
/// states nothing beyond its title — a preview that only repeats the
/// title is noise, so callers show no panel at all then. Score is
/// MediaItem's 0-100 scale, shown out of ten like the poster chip.
/// Values are stated, never invented: an out-of-range year/score or a
/// blank badge contributes nothing.
String? tvPreviewMetaLine({
  int? releaseYear,
  int? score,
  String? quality,
  String? dub,
  String? progress,
}) {
  final parts = <String>[
    if (releaseYear != null && releaseYear >= 1900 && releaseYear <= 2100)
      '$releaseYear',
    if (score != null && score >= 0 && score <= 100)
      '★ ${(score / 10).toStringAsFixed(1)}',
    if (quality != null && quality.trim().isNotEmpty) quality.trim(),
    if (dub != null && dub.trim().isNotEmpty) dub.trim(),
    if (progress != null && progress.trim().isNotEmpty) progress.trim(),
  ];
  return parts.isEmpty ? null : parts.join('  ·  ');
}

/// Genres worth showing in the panel: trimmed, deduped in order,
/// capped so a tag-soup row cannot wallpaper the card.
List<String> tvPreviewGenres(List<String> genres, {int cap = 3}) {
  final seen = <String>{};
  final out = <String>[];
  for (final genre in genres) {
    final trimmed = genre.trim();
    if (trimmed.isEmpty || !seen.add(trimmed.toLowerCase())) continue;
    out.add(trimmed);
    if (out.length >= cap) break;
  }
  return out;
}

/// Whether a card has anything to preview beyond its title.
bool tvPreviewHasInfo({
  int? releaseYear,
  int? score,
  String? quality,
  String? dub,
  String? progress,
  List<String> genres = const [],
  String? englishTitle,
  String? title,
}) {
  if (tvPreviewMetaLine(
        releaseYear: releaseYear,
        score: score,
        quality: quality,
        dub: dub,
        progress: progress,
      ) !=
      null) {
    return true;
  }
  if (tvPreviewGenres(genres).isNotEmpty) return true;
  final english = englishTitle?.trim();
  return english != null &&
      english.isNotEmpty &&
      english.toLowerCase() != title?.trim().toLowerCase();
}

/// The silent preview panel drawn over the lower artwork while focus
/// rests on the card. Purely visual: it never takes focus or touches
/// (the card underneath keeps D-pad ownership), and it is excluded
/// from semantics — the card already announces its title, and a
/// second node appearing under TalkBack focus would talk over it.
class TvFocusPreviewPanel extends StatelessWidget {
  const TvFocusPreviewPanel({
    super.key,
    required this.title,
    this.englishTitle,
    this.metaLine,
    this.genres = const [],
  });

  final String title;
  final String? englishTitle;
  final String? metaLine;
  final List<String> genres;

  @override
  Widget build(BuildContext context) {
    final english = englishTitle?.trim();
    final showEnglish =
        english != null &&
        english.isNotEmpty &&
        english.toLowerCase() != title.trim().toLowerCase();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Color(0xE6000000)],
              stops: [0.35, 1],
            ),
          ),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 24, 10, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                    ),
                  ),
                  if (showEnglish)
                    Text(
                      english,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        height: 1.2,
                      ),
                    ),
                  if (metaLine != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      metaLine!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (genres.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      genres.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One row of the remote context menu.
class TvCardContextAction {
  const TvCardContextAction({
    required this.label,
    required this.icon,
    this.onSelected,
  });

  final String label;
  final IconData icon;

  /// Null = dismiss-only row (Close): selecting it just closes the
  /// menu, which the sheet already does before this would run (R30).
  final VoidCallback? onSelected;
}

/// Held-OK context menu for a poster card: a bottom sheet of
/// D-pad-focusable rows (first autofocused), closed before the chosen
/// action runs so an action that pushes Detail lands on a clean
/// stack. Closing returns focus to the card that opened it (UR15
/// restore via [showTvModalBottomSheet]); if the action pushed a
/// route, the restore re-validates and does not steal focus back.
Future<void> showTvCardContextMenu(
  BuildContext context, {
  required String title,
  required List<TvCardContextAction> actions,
}) {
  return showTvModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.defaultSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < actions.length; i++)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                child: TvFocusable(
                  autofocus: i == 0,
                  variant: TvFocusVariant.row,
                  scale: 1,
                  borderRadius: 12,
                  semanticLabel: actions[i].label,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    actions[i].onSelected?.call();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(actions[i].icon, color: Colors.white, size: 22),
                        const SizedBox(width: 12),
                        ExcludeSemantics(
                          child: Text(
                            actions[i].label,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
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
  );
}

/// The default held-OK menu for a card whose caller supplied no
/// long-press handler of its own: open the title, pin the silent
/// preview now (when the row has info to show), or close. Labels
/// reuse existing localizations — no new strings to translate.
Future<void> showTvPosterContextMenu(
  BuildContext context, {
  required String title,
  required VoidCallback onOpen,
  VoidCallback? onShowPreview,
}) {
  final l10n = context.l10n;
  return showTvCardContextMenu(
    context,
    title: title,
    actions: [
      TvCardContextAction(
        label: l10n.viewDetails,
        icon: Icons.open_in_new_rounded,
        onSelected: onOpen,
      ),
      if (onShowPreview != null)
        TvCardContextAction(
          label: l10n.info,
          icon: Icons.info_outline_rounded,
          onSelected: onShowPreview,
        ),
      TvCardContextAction(
        label: l10n.close,
        icon: Icons.close_rounded,
        // Dismiss-only: no onSelected (R30).
      ),
    ],
  );
}
