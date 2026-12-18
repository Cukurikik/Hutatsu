// Shared widgets for the detail tabs.
// Extracted from detail_tabs.dart (god-file split round 2); behaviour unchanged.

import 'package:flutter/material.dart';

import '../../core/ui/poster_card.dart';
import '../../core/mode/content_mode_cubit.dart';
import '../../core/zmode/metadata_filters.dart';
import '../../core/zmode/zmode_module.dart';
import '../../core/zmode/zmode_prefs.dart';
import '../../core/ui/app_toast.dart';
import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/zmode/metadata_repository.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../core/ui/badge.dart';
import '../../core/ui/states.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';




/// [EmptyState] wrapped so it can sit in a [TabBarView] body inside a
/// [NestedScrollView]: scrollable (so the header can still collapse) and
/// centered via a min-height box, which avoids the bottom overflow when the
/// collapsed viewport is shorter than the icon + text.
Widget detailEmptyTab(IconData icon, String message) => LayoutBuilder(
  builder: (context, constraints) => SingleChildScrollView(
    physics: const AlwaysScrollableScrollPhysics(),
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: constraints.maxHeight),
      child: EmptyState(icon: icon, message: message),
    ),
  ),
);

/// A tap target that visibly reacts, the same 0.97 squeeze [PosterCard] uses.
///
/// These grids were bare [GestureDetector]s over static art, so a tap looked
/// like nothing had happened — and opening a relation runs a source search
/// first, so "nothing" lasted about a second before the page changed.
class PressableCard extends StatefulWidget {
  const PressableCard({
    super.key,
    required this.onTap,
    required this.child,
    this.semanticLabel,
  });

  final VoidCallback onTap;
  final Widget child;

  /// Spoken name for the whole card. When set, the visual subtree is
  /// excluded so poster art, initials and captions are not announced
  /// piecemeal or twice.
  final String? semanticLabel;

  @override
  State<PressableCard> createState() => _PressableCardState();
}

class _PressableCardState extends State<PressableCard> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final card = GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      behavior: HitTestBehavior.opaque,
      child: AnimatedScale(
        scale: _down ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
    final label = widget.semanticLabel;
    if (label == null) return card;
    return Semantics(
      button: true,
      label: label,
      onTap: widget.onTap,
      child: ExcludeSemantics(child: card),
    );
  }
}

class AvatarFallback extends StatelessWidget {
  const AvatarFallback({super.key});
  @override
  Widget build(BuildContext context) => Container(
    color: AppColors.surface2,
    alignment: Alignment.center,
    child: const Icon(
      Icons.person_rounded,
      color: AppColors.textTertiary,
      size: 30,
    ),
  );
}

/// A small outlined chip beside the meta line — "4K", "HD", "18+".
///
/// No countdown chip here: the episode list already carries one, fed by the
/// tracker, and two of them on one page is one too many.
class MetaBadge extends StatelessWidget {
  const MetaBadge(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        border: Border.all(color: AppColors.hairline),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: AppText.caption.copyWith(
          color: AppColors.textPrimary,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// A genre or tag chip that opens a filtered browse.
///
/// Looks like [TagBadge] because it IS one — only the tap is new.
class DetailFilterChip extends StatelessWidget {
  const DetailFilterChip({super.key, 
    required this.text,
    required this.onTap,
    this.accent = false,
  });

  final String text;

  /// Null leaves the chip as plain information — see the genre chips, which
  /// are only tappable when a metadata provider is behind them.
  final VoidCallback? onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    // TagBadge's colour is label text on a 15% tint: plain accent
    // (AA on the Detail background), never detailAccentFill, which
    // darkens for white-on-fill and drops this text below AA.
    final badge = TagBadge(
      text: text,
      color: accent ? AppColors.accent : AppColors.textSecondary,
    );
    if (onTap == null) return badge;
    // 48dp hit area around the small visual badge, announced once as
    // a button with the chip text as its name.
    return Semantics(
      button: true,
      label: text,
      onTap: onTap,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(widthFactor: 1, heightFactor: 1, child: badge),
          ),
        ),
      ),
    );
  }
}

/// Open Search on everything matching [filters].
///
/// Only AniList and TMDB actually narrow a catalogue. MAL accepts a `genres`
/// parameter and answers with the same unfiltered list, and Simkl ignores its
/// own `genre` the same way — so on those the tap would look like it worked
/// and quietly show the wrong titles. It says so instead.
void detailBrowseBy(BuildContext context, MetaFilters filters) {
  if (!sl<MetadataRepository>().supportsFilters) {
    final kind = browseKindFor(
      sl<ContentModeCubit>().state,
      ZModePrefs.streamKind,
    );
    final needed = (kind == ZKind.movie || kind == ZKind.tv)
        ? 'TMDB'
        : 'AniList';
    showAppToast(context, context.l10n.filtersNeedProvider(needed));
    return;
  }
  Navigator.of(context).pushSearch<void>(SearchRouteArgs(initialFilters: filters));
}
