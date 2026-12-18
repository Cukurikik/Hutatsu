// Continue Watching rail and the landscape progress card it (and the tracker
// rails) build from.
part of 'home_screen_tv.dart';

// ── Continue Watching Rail ──────────────────────────────────────────────────

/// A labelled row of D-pad-focusable Continue Watching cards (poster + progress
/// bar). OK resumes the episode at its saved position. Mirrors the phone home's
/// Continue Watching row; fed by local [WatchHistory.recent] history.
class _TvContinueRail extends StatefulWidget {
  const _TvContinueRail({
    required this.history,
    required this.onResume,
    this.onLongPress,
    this.firstAutofocus = false,
    this.onFocusEntry,
    this.focusScrollAlignment = 0.5,
    this.focusScrollCurve = Curves.ease,
    this.focusScrollDuration = const Duration(milliseconds: 200),
    this.focusScrollEdgeMargin,
  });

  /// Slide the row only near its edges; see
  /// [TvFocusable.focusScrollEdgeMargin].
  final double? focusScrollEdgeMargin;

  /// Curve and duration of the scroll that follows focus; see
  /// [TvFocusable.focusScrollCurve].
  final Curve focusScrollCurve;

  /// See [focusScrollCurve].
  final Duration focusScrollDuration;

  final List<HistoryEntry> history;
  final void Function(HistoryEntry) onResume;
  final void Function(HistoryEntry)? onLongPress;
  final bool firstAutofocus;

  /// Called when one of the cards takes focus (drives the home backdrop).
  final void Function(HistoryEntry)? onFocusEntry;

  /// Where a focused card lands in its scroll views; see
  /// [TvRail.focusScrollAlignment].
  final double focusScrollAlignment;

  // Landscape (16:9) art reads better than the phone's portrait ContinueCard on
  // a TV row — it's what Netflix/Disney+ TV apps do too.
  // Sized with the home's other rows (see [kTvHomeCardScale]).
  static const double _cardWidth = 300 * kTvHomeCardScale;
  static const double _cardHeight = _cardWidth * 9 / 16;

  @override
  State<_TvContinueRail> createState() => _TvContinueRailState();
}

class _TvContinueRailState extends State<_TvContinueRail> {
  /// Last focused card in this row, restored when D-pad Up/Down re-enters
  /// the row (see [TvRailFocusRegion]).
  final TvRailFocusMemory _memory = TvRailFocusMemory();
  final ScrollController _scroll = ScrollController();

  @override
  void didUpdateWidget(_TvContinueRail old) {
    super.didUpdateWidget(old);
    _memory.prune(widget.history.length);
  }

  @override
  void dispose() {
    _memory.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final history = widget.history;
    final onResume = widget.onResume;
    final onLongPress = widget.onLongPress;
    final firstAutofocus = widget.firstAutofocus;
    final onFocusEntry = widget.onFocusEntry;
    final focusScrollAlignment = widget.focusScrollAlignment;
    final focusScrollCurve = widget.focusScrollCurve;
    final focusScrollDuration = widget.focusScrollDuration;
    final focusScrollEdgeMargin = widget.focusScrollEdgeMargin;
    return TvRailFocusRegion(
      memory: _memory,
      itemCount: history.length,
      estimateItemOffset: (index) =>
          index * (_TvContinueRail._cardWidth + 16),
      scrollToOffset: (offset) {
        if (_scroll.hasClients) {
          _scroll.jumpTo(
            offset.clamp(
              _scroll.position.minScrollExtent,
              _scroll.position.maxScrollExtent,
            ),
          );
        }
      },
      child: Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12, right: 48),
            child: Text(
              context.l10n.continueWatching,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.86),
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Landscape art only (the title shows in the home backdrop); snug
          // headroom for the focused card's scale-up (Clip.none lets it
          // spill, so no crop).
          SizedBox(
            height: _TvContinueRail._cardHeight + 14,
            child: ListView.builder(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.only(left: 4, right: 40),
              itemCount: history.length,
              itemBuilder: (context, index) {
                final e = history[index];
                final sub = e.episodeNumber != null
                    ? context.l10n.continueDotEpisode(e.episodeNumber!.toInt())
                    : context.l10n.continueLabel;
                final card = _TvLandscapeCard(
                  focusNode: _memory.nodeFor(index),
                  title: e.showTitle,
                  sub: sub,
                  cover: e.cover,
                  headers: e.coverHeaders,
                  progress: e.progress,
                  width: _TvContinueRail._cardWidth,
                  autofocus: firstAutofocus && index == 0,
                  focusScrollAlignment: focusScrollAlignment,
                  focusScrollCurve: focusScrollCurve,
                  focusScrollDuration: focusScrollDuration,
                  focusScrollEdgeMargin: focusScrollEdgeMargin,
                  onTap: () => onResume(e),
                  onLongPress: onLongPress == null
                      ? null
                      : () => onLongPress(e),
                );
                final report = onFocusEntry;
                return Padding(
                  padding: const EdgeInsetsDirectional.only(end: 16),
                  child: SizedBox(
                    width: _TvContinueRail._cardWidth,
                    child: Focus(
                      canRequestFocus: false,
                      skipTraversal: true,
                      onFocusChange: (focused) {
                        if (!focused) return;
                        _memory.noteFocused(index);
                        report?.call(e);
                      },
                      child: card,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// TV-only LANDSCAPE progress card (16:9 art with the episode label and
/// progress bar on it; the title shows in the home backdrop) — the data-agnostic card the local Continue
/// Watching rail AND the tracker rows build from. Landscape reads better on
/// TV than the shared portrait ContinueCard; that shared widget is left
/// untouched for the phone.
class _TvLandscapeCard extends StatelessWidget {
  const _TvLandscapeCard({
    required this.title,
    required this.sub,
    required this.progress,
    required this.width,
    required this.onTap,
    this.cover,
    this.headers,
    this.onLongPress,
    this.autofocus = false,
    this.focusNode,
    this.focusScrollAlignment = 0.5,
    this.focusScrollCurve = Curves.ease,
    this.focusScrollDuration = const Duration(milliseconds: 200),
    this.focusScrollEdgeMargin,
  });

  final String title;

  /// Slide the row only near its edges.
  final double? focusScrollEdgeMargin;

  /// Where the focused card lands in its scroll views.
  final double focusScrollAlignment;

  /// Curve of that scroll.
  final Curve focusScrollCurve;

  /// Duration of that scroll.
  final Duration focusScrollDuration;
  final String sub;

  /// Resume progress in [0, 1], drawn as the bar pinned to the art's base.
  final double progress;
  final double width;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool autofocus;

  /// Stable node from the rail's focus memory, when the card sits in a
  /// rail that restores its last focused card on re-entry.
  final FocusNode? focusNode;
  final ImageUrl? cover;
  final Map<String, String>? headers;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Only the 16:9 ART gets the float focus (white outline hugs it).
          TvFocusable(
            focusNode: focusNode,
            autofocus: autofocus,
            variant: TvFocusVariant.float,
            scale: 1.05,
            focusScrollAlignment: focusScrollAlignment,
            focusScrollCurve: focusScrollCurve,
            focusScrollDuration: focusScrollDuration,
            focusScrollEdgeMargin: focusScrollEdgeMargin,
            onTap: onTap,
            onLongPress: onLongPress,
            semanticLabel: '$title, $sub',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if ((cover ?? '').isNotEmpty)
                      CachedNetworkImage(
                        imageUrl: cover!,
                        cacheManager: AppImageCache.manager,
                        httpHeaders: headers,
                        fit: BoxFit.cover,
                        memCacheWidth: 600,
                        placeholder: (_, _) =>
                            ColoredBox(color: AppColors.surface2),
                        errorWidget: (_, _, _) =>
                            ColoredBox(color: AppColors.surface2),
                      )
                    else
                      ColoredBox(color: AppColors.surface2),
                    // Episode label on the art, over a soft scrim.
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0),
                              Colors.black.withValues(alpha: 0.7),
                            ],
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 18, 10, 11),
                          child: ExcludeSemantics(
                            child: Text(
                              sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        height: 5,
                        color: Colors.black.withValues(alpha: 0.55),
                        alignment: AlignmentDirectional.centerStart,
                        child: FractionallySizedBox(
                          widthFactor: progress.clamp(0.0, 1.0),
                          child: Container(color: AppColors.accent),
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
    );
  }
}
