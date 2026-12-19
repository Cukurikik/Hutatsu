import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../cache/app_image_cache.dart';
import '../cache/image_decode_budget.dart';
import '../../l10n/l10n.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import 'placement_slide.dart';
import 'reveal_item.dart';

/// How the section header's "See All" action renders.
///
/// [text] is the default everywhere: an accent-coloured text button
/// (14pt w600, 48x48 target). [pill] is the bright pill from the Home
/// reference ("See All ->", white fill, near-black label) — reserved for
/// the Recently Released section, so only one section per viewport spends
/// the bright-pill moment (accent budget, UI-UX-REF.md §2.1).
enum SeeAllStyle { text, pill }

/// An edge-bleed horizontal content row with an optional header and "See All" link.
///
/// Content scrolls lazily via [ListView.builder] so items off-screen are never
/// built. Left/right padding is 16 px; items spill off the right edge to signal
/// "more" (no right-side padding on the list itself).
///
/// When [itemKeys] is provided (one stable key per item, aligned with
/// [itemCount]), the row diffs items across rebuilds and glides moved cards
/// from their old slot instead of teleporting them — the same placement
/// animation as the library grid. Uniform-width rows only (a single
/// [itemWidth] plus the 12px gap); rows with per-index widths skip placement
/// and behave exactly as before.
class ContentRow extends StatefulWidget {
  const ContentRow({
    super.key,
    required this.title,
    this.overline,
    required this.itemCount,
    required this.itemBuilder,
    this.itemWidth = 124,
    this.itemWidthForIndex,
    this.itemHeight = 210,
    this.onSeeAll,
    this.seeAllStyle = SeeAllStyle.text,
    this.itemKeys,
    this.prefetchUrl,
    this.prefetchHeaders,
    // 300ms like the library grid: reads as a glide, not a snap.
    this.slideDuration = const Duration(milliseconds: 300),
  });

  final String title;
  final String? overline;
  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final double itemWidth;
  final double Function(int index)? itemWidthForIndex;
  final double itemHeight;
  final VoidCallback? onSeeAll;

  /// Which "See All" treatment the header uses. Defaults to the accent
  /// text button; pass [SeeAllStyle.pill] for the Recently Released
  /// section (the reference's bright pill). Wiring lives in the caller —
  /// home_screen picks the style per section — so no section is matched
  /// by title string here.
  final SeeAllStyle seeAllStyle;
  final List<String>? itemKeys;

  /// Poster url for an index. When set, the next few posters past the one just
  /// built are fetched and decoded ahead of the swipe, so they are on screen
  /// the moment they scroll in. Null (the default) leaves the row as before.
  final String? Function(int index)? prefetchUrl;
  final Map<String, String>? Function(int index)? prefetchHeaders;
  final Duration slideDuration;

  @override
  State<ContentRow> createState() => _ContentRowState();
}

class _ContentRowState extends State<ContentRow> {
  /// Item key → where its card starts gliding from. Same shape as the library
  /// grid's map: ends at zero, which is always the true spot.
  final Map<String, Offset> _placing = {};

  @override
  void didUpdateWidget(ContentRow old) {
    super.didUpdateWidget(old);
    final keys = widget.itemKeys;
    if (keys == null || widget.itemWidthForIndex != null) return;
    if (identical(keys, _prevKeys)) return;
    final step = widget.itemWidth + 12;
    final oldIndex = <String, int>{};
    for (var i = 0; i < _prevKeys.length; i++) {
      oldIndex.putIfAbsent(_prevKeys[i], () => i);
    }
    for (var i = 0; i < keys.length; i++) {
      final from = oldIndex[keys[i]];
      if (from == null || from == i) continue;
      // Everything moves along one axis here: left by the slots jumped.
      _placing[keys[i]] = Offset((from - i) * step, 0);
    }
    _placing.removeWhere((k, _) => !keys.contains(k));
    _prevKeys = keys;
  }

  List<String> _prevKeys = const [];

  // Indices already queued, so a rebuild never queues the same poster twice.
  final Set<int> _prefetched = {};

  void _prefetchAhead(int built) {
    final url = widget.prefetchUrl;
    if (url == null) return;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    // Skip the cards the lazy window already builds; warm the ones after it.
    for (var i = built + 3; i <= built + 8 && i < widget.itemCount; i++) {
      if (!_prefetched.add(i)) continue;
      final u = url(i);
      if (u == null || u.isEmpty) continue;
      final w = widget.itemWidthForIndex?.call(i) ?? widget.itemWidth;
      final provider = ResizeImage.resizeIfNeeded(
        // Same bucketed width PosterCard displays at (B10), so prefetch
        // warms the exact variant instead of a second decode.
        decodeWidthFor(
              logicalWidth: w,
              devicePixelRatio: dpr,
              surface: ImageSurface.cover,
            ) ??
            (w * dpr).round(),
        null,
        CachedNetworkImageProvider(
          u,
          cacheManager: AppImageCache.manager,
          headers: widget.prefetchHeaders?.call(i),
        ),
      );
      // Best effort: a failed warm-up just means the card loads itself later.
      precacheImage(provider, context, onError: (_, _) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    // Baseline the key list on first build (didUpdateWidget never runs for
    // it). Mutating here triggers no rebuild — it only keeps the next diff
    // honest — and the next build recomputes from scratch anyway.
    final keys = widget.itemKeys;
    if (_prevKeys.isEmpty && keys != null && keys.isNotEmpty) {
      _prevKeys = keys;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Header(
          title: widget.title,
          overline: widget.overline,
          onSeeAll: widget.onSeeAll,
          seeAllStyle: widget.seeAllStyle,
        ),
        SizedBox(
          height: widget.itemHeight,
          child: ListView.builder(
            // With a screen reader on, build every item (not just the lazy
            // window) so TalkBack can focus each one and the row auto-scrolls to
            // it — otherwise horizontal swipe navigation stalls at the first few.
            // Sighted users keep the lazy 600px window unchanged.
            scrollCacheExtent: ScrollCacheExtent.pixels(MediaQuery.of(context).accessibleNavigation
                ? double.infinity
                : 600), scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: widget.itemCount,
            // Keyed cells: each entry's element (image included) travels to
            // its new slot instead of a fresh card remounting there with a
            // fade-in. Null keys (rows that don't opt in) behave exactly as
            // before.
            findChildIndexCallback: (key) {
              final keys = widget.itemKeys;
              if (keys == null || key is! ValueKey<String>) return null;
              const prefix = 'cell:';
              final v = key.value;
              if (!v.startsWith(prefix)) return null;
              final i = keys.indexOf(v.substring(prefix.length));
              return i < 0 ? null : i;
            },
            itemBuilder: (context, index) {
              if (widget.prefetchUrl != null) {
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => mounted ? _prefetchAhead(index) : null,
                );
              }
              final keys = widget.itemKeys;
              final key = keys != null && index < keys.length
                  ? keys[index]
                  : null;
              final from = key == null
                  ? Offset.zero
                  : (_placing[key] ?? Offset.zero);
              return Padding(
                // The key lives on the slot widget itself: only direct sliver
                // children participate in key-based moves, so a key deeper
                // inside would remount (and replay the entrance) on every
                // shift.
                key: key == null ? null : ValueKey('cell:$key'),
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: SizedBox(
                  width:
                      widget.itemWidthForIndex?.call(index) ?? widget.itemWidth,
                  child: RepaintBoundary(
                    child: RevealItem(
                      index: index,
                      // The slide rides INSIDE the entrance wrapper for the
                      // same reason — and stays mounted (zero travel when
                      // still) so the subtree shape never changes and cached
                      // images never remount.
                      child: PlacementSlide(
                        from: from,
                        duration: widget.slideDuration,
                        onDone: key == null
                            ? () {}
                            : () => _placing.remove(key),
                        child: widget.itemBuilder(context, index),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    this.overline,
    this.onSeeAll,
    this.seeAllStyle = SeeAllStyle.text,
  });

  final String title;
  final String? overline;
  final VoidCallback? onSeeAll;
  final SeeAllStyle seeAllStyle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Top clears the previous row's posters so each section reads as its
      // own block; bottom is the tighter title-to-poster gap within this row.
      // The two are deliberately far apart — a header belongs to the row under
      // it, so the space above must beat the space below or the title reads as
      // a caption on the row above. Now that the poster title is a fixed two
      // lines, this gap is the same under every row instead of shifting with
      // how long the last title happened to be.
      //
      // A "See All" row carries its own 48dp tap target, so its vertical
      // padding is folded into that target instead of being added on top of it.
      padding: EdgeInsets.fromLTRB(
        16,
        onSeeAll == null ? 26 : 12,
        16,
        onSeeAll == null ? 14 : 0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (overline != null) ...[
            Text(overline!, style: AppText.overline),
            const SizedBox(height: 2),
          ],
          if (onSeeAll != null)
            Row(
              children: [
                // A section heading for TalkBack, so the row is announced as
                // a heading rather than plain text. The Expanded keeps the
                // title wrapping (never clipped) at 200% font scale, with
                // the "See All" action holding its 48dp target beside it.
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: AppText.sectionTitle),
                  ),
                ),
                if (seeAllStyle == SeeAllStyle.pill)
                  _SeeAllPill(onPressed: onSeeAll!)
                else
                  // A 48dp target instead of the bare ~17dp text: the label
                  // stays where it was, but the whole button is comfortably
                  // tappable. TextButton also gives it the normal ripple.
                  TextButton(
                    onPressed: onSeeAll,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: AppColors.accent,
                      textStyle: AppText.seeAll,
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    child: Text(context.l10n.seeAll2),
                  ),
              ],
            )
          else
            Semantics(
              header: true,
              child: Text(title, style: AppText.sectionTitle),
            ),
        ],
      ),
    );
  }
}

/// The reference's bright "See All ->" pill: white fill, near-black label
/// and arrow, for the Recently Released section only. Colours come from
/// tokens — [AppColors.textPrimary] is the white fill (the same white the
/// hero CTA uses) and [AppColors.defaultBg] the near-black label, so the
/// pair stays near-black-on-white rather than pure black even when the
/// user picks the AMOLED pure-black background. Minimum 48x48, same as
/// the text variant.
class _SeeAllPill extends StatelessWidget {
  const _SeeAllPill({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        backgroundColor: AppColors.textPrimary,
        foregroundColor: AppColors.defaultBg,
        textStyle: AppText.seeAll,
        shape: const StadiumBorder(),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(context.l10n.seeAll2),
          const SizedBox(width: 4),
          // Decorative direction cue for the pill only (R-08: an arrow
          // only where the action genuinely needs a direction cue — a
          // "see all" that leaves the row does). No semantic label, so
          // TalkBack reads just the button label.
          const Icon(Icons.arrow_forward, size: 16),
        ],
      ),
    );
  }
}
