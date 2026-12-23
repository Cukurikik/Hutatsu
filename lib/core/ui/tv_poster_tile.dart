import 'dart:async';

import 'package:flutter/material.dart';

import '../models/media_item.dart';
import '../poster_source/custom_poster_prefs.dart';
import '../stremio/stremio_poster_shape.dart';
import '../theme/app_colors.dart';
import '../playback/playback_prefs.dart';
import 'poster_card.dart';
import '../tv/tv_focus_preview.dart';
import '../tv/tv_focusable.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Shared TV grid tile. Title placement and artwork follow poster settings;
/// focus remains on the artwork itself.
///
/// UX23: resting focus on the tile for [kTvFocusPreviewDelay] reveals a
/// silent info preview over the artwork (metadata the row already
/// carries — no audio, no fetch), and held OK opens a remote context
/// menu when the caller supplied no [onLongPress] of its own. A caller
/// handler (e.g. My List's own menu) is preserved exactly.
class TvPosterTile extends StatefulWidget {
  const TvPosterTile({
    super.key,
    required this.title,
    this.imageUrl,
    this.wideImageUrl,
    this.headers,
    this.tags = const [],
    this.qualityBadge,
    this.dubBadge,
    this.topLeftBadge,
    this.scoreBadge,
    this.genres = const [],
    this.isAdult = false,
    this.progressBadge,
    this.topRightBadge,
    this.logoItem,
    this.surface,
    required this.onTap,
    this.onLongPress,
    this.autofocus = false,
    this.focusNode,
  });

  final String title;
  final ImageUrl? imageUrl;
  final ImageUrl? wideImageUrl;
  final Map<String, String>? headers;
  final List<String> tags;

  /// Release quality drawn in the poster's top-right corner. See [PosterCard].
  final String? qualityBadge;
  final String? dubBadge;
  final String? topLeftBadge;
  final int? scoreBadge;
  final List<String> genres;
  final bool isAdult;
  final String? progressBadge;
  final Widget? topRightBadge;
  final MediaItem? logoItem;
  final CustomPosterSurface? surface;

  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool autofocus;

  /// Optional external focus node, so a parent can move
  /// D-pad focus onto this tile programmatically (e.g.
  /// first search result after a query replaces the grid).
  final FocusNode? focusNode;

  @override
  State<TvPosterTile> createState() => _TvPosterTileState();
}

class _TvPosterTileState extends State<TvPosterTile> {
  Timer? _previewTimer;
  bool _focused = false;
  bool _previewVisible = false;

  /// Score/year may arrive on the tile or only on [TvPosterTile.logoItem]
  /// (callers differ); the row's own stated values win either way.
  int? get _score => widget.scoreBadge ?? widget.logoItem?.score;
  int? get _releaseYear => widget.logoItem?.releaseYear;
  List<String> get _genres =>
      widget.genres.isNotEmpty ? widget.genres : widget.logoItem?.genres ?? const [];

  bool get _hasPreviewInfo => tvPreviewHasInfo(
    releaseYear: _releaseYear,
    score: _score,
    quality: widget.qualityBadge,
    dub: widget.dubBadge,
    progress: widget.progressBadge,
    genres: _genres,
    englishTitle: widget.logoItem?.englishTitle,
    title: widget.title,
  );

  @override
  void didUpdateWidget(TvPosterTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A recycled grid cell now showing another title must not keep the
    // previous title's preview (or its dwell credit).
    if (oldWidget.title != widget.title ||
        oldWidget.logoItem?.id != widget.logoItem?.id) {
      _previewTimer?.cancel();
      _previewTimer = null;
      _previewVisible = false;
      if (_focused) _armPreviewTimer();
    }
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    super.dispose();
  }

  void _armPreviewTimer() {
    _previewTimer?.cancel();
    if (!_hasPreviewInfo) return;
    _previewTimer = Timer(kTvFocusPreviewDelay, () {
      if (!mounted || !_focused) return;
      setState(() => _previewVisible = true);
    });
  }

  void _onFocusChange(bool hasFocus) {
    _focused = hasFocus;
    if (hasFocus) {
      _armPreviewTimer();
    } else {
      // Focus moved on (or a dialog/sheet took it): the preview ends
      // with the rest, and a quick pass never earns one.
      _previewTimer?.cancel();
      _previewTimer = null;
      if (_previewVisible) setState(() => _previewVisible = false);
    }
  }

  void _showPreviewNow() {
    if (!_hasPreviewInfo) return;
    _previewTimer?.cancel();
    _previewTimer = null;
    // The context menu restores focus to this tile as it closes; the
    // pinned preview shows immediately instead of re-earning the dwell.
    if (mounted) setState(() => _previewVisible = true);
    // If focus never comes back (restore re-validation refused), the
    // pin must not strand a preview on an unfocused card.
    _previewTimer = Timer(const Duration(milliseconds: 600), () {
      if (!mounted || _focused) return;
      setState(() => _previewVisible = false);
    });
  }

  void _openContextMenu() {
    showTvPosterContextMenu(
      context,
      title: widget.title,
      onOpen: widget.onTap,
      onShowPreview: _hasPreviewInfo ? _showPreviewNow : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final defaultWide = posterLayout(context) == PosterCardLayout.wide;
    final aspect = widget.logoItem == null
        ? null
        : stremioPosterAspect(widget.logoItem!, landscape: defaultWide);
    final wide = aspect == null ? defaultWide : aspect > 1;
    final titleInside = posterTitleInside(
      context,
      wide: wide,
      item: widget.logoItem,
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, tileConstraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight:
                  widget.logoItem?.sourceId == 'stremio' &&
                      !titleInside &&
                      tileConstraints.maxHeight.isFinite
                  ? (tileConstraints.maxHeight - 28)
                        .clamp(0, double.infinity)
                        .toDouble()
                  : double.infinity,
            ),
            child: AspectRatio(
              aspectRatio: aspect ?? (wide ? 16 / 9 : 2 / 3),
              // Ancestor Focus only observes: the TvFocusable descendant
              // keeps sole D-pad ownership, this node never takes focus
              // or joins traversal.
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onFocusChange: _onFocusChange,
                child: TvFocusable(
                  autofocus: widget.autofocus,
                  focusNode: widget.focusNode,
                  variant: TvFocusVariant.float,
                  scale: 1.04,
                  borderRadius: 12,
                  onTap: widget.onTap,
                  // Caller handler wins; otherwise held OK is the
                  // remote context menu (UX23).
                  onLongPress: widget.onLongPress ?? _openContextMenu,
                  semanticLabel: widget.title,
                  child: LayoutBuilder(
                    builder: (context, constraints) => Stack(
                      fit: StackFit.expand,
                      children: [
                        PosterCard(
                          title: widget.title,
                          logoItem: widget.logoItem,
                          surface: widget.surface,
                          imageUrl: widget.imageUrl,
                          wideImageUrl: widget.wideImageUrl,
                          headers: widget.headers,
                          tags: widget.tags,
                          qualityBadge: widget.qualityBadge,
                          dubBadge: widget.dubBadge,
                          topLeftBadge: widget.topLeftBadge,
                          scoreBadge: widget.scoreBadge,
                          genres: widget.genres,
                          isAdult: widget.isAdult,
                          progressBadge: widget.progressBadge,
                          topRightBadge: widget.topRightBadge,
                          cellWidth: constraints.maxWidth,
                          showTitle: false,
                          wideOverride: aspect == null ? null : wide,
                          // Touch gestures are disabled on TV; TvFocusable handles OK-key
                          // (including held-OK long-press when [onLongPress] is set).
                          onTap: null,
                          onLongPress: null,
                        ),
                        Positioned.fill(
                          child: AnimatedOpacity(
                            opacity: _previewVisible ? 1 : 0,
                            duration: reduceMotion
                                ? Duration.zero
                                : kTvFocusPreviewFade,
                            child: _previewVisible
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: TvFocusPreviewPanel(
                                    title: widget.title,
                                    englishTitle:
                                        widget.logoItem?.englishTitle,
                                    metaLine: tvPreviewMetaLine(
                                      releaseYear: _releaseYear,
                                      score: _score,
                                      quality: widget.qualityBadge,
                                      dub: widget.dubBadge,
                                      progress: widget.progressBadge,
                                    ),
                                      genres: tvPreviewGenres(_genres),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (!titleInside) ...[
            const SizedBox(height: 8),
            // The focusable above already announces the title via semanticLabel.
            ExcludeSemantics(
              child: PosterCardTitle(
                title: widget.title,
                logoItem: widget.logoItem,
                width: tileConstraints.maxWidth,
                maxHeight: 20,
                maxLines: 1,
                inside: false,
                textStyle: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
