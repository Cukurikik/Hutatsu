// Manga reader loading bar and scroll page pill widgets.
// Extracted from manga_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';


/// A [ScaleGestureRecognizer] that stays out of the gesture arena until a
/// *second* pointer lands, then claims it immediately. That two-part rule is
/// what lets the webtoon strip zoom without losing its scroll: a lone finger
/// is never contested, so the ListView underneath scrolls normally; the moment
/// a second finger goes down this grabs the arena — before the Scrollable's
/// vertical-drag recognizer can cross its touch slop — so the pinch reliably
/// wins instead of being read as a drag.
/// What a chapter looks like while its page list is being fetched: the reader,
/// empty, with a spinner in the middle of it.
///
/// It replaced a full screen of shimmering page slots — see the `_loading`
/// branch of `_buildBody`. Indeterminate on purpose: a source hands back the
/// whole page list in one response, so there is no honest percentage to show,
/// and a ring sitting at some invented number would be worse than one that
/// just says "working".
class MangaChapterLoadingBar extends StatelessWidget {
  const MangaChapterLoadingBar({super.key, this.label});

  /// Which chapter is being fetched. Chrome is hidden when a chapter opens,
  /// so without this the screen is a spinner on black and says nothing about
  /// what it is waiting for.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final name = label;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 34,
            height: 34,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              strokeCap: StrokeCap.round,
              trackGap: 4,
              color: AppColors.accent,
              backgroundColor: AppColors.textSecondary.withValues(alpha: 0.16),
            ),
          ),
          if (name != null && name.isNotEmpty) ...[
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}


/// Mihon-style page pill ("08/26"), floating bottom-centre. Appears on every
/// page turn in both modes and fades 1.5s after the last one. Listens to the
/// index notifier itself so page turns never rebuild the reader, and stays
/// hidden while the chrome (which carries its own counter) is up.
class MangaScrollPagePill extends StatefulWidget {
  const MangaScrollPagePill({
    super.key,
    required this.pageIndex,
    required this.activity,
    required this.total,
    required this.visible,
  });

  final ValueListenable<int> pageIndex;

  /// Bumped every scroll frame — wakes the pill while scrolling.
  final ValueListenable<int> activity;
  final int total;
  final bool visible;

  @override
  State<MangaScrollPagePill> createState() => _MangaScrollPagePillState();
}

class _MangaScrollPagePillState extends State<MangaScrollPagePill> {
  bool _show = false;
  Timer? _hideTimer;
  int? _lastSeen;

  @override
  void initState() {
    super.initState();
    _lastSeen = widget.pageIndex.value;
    widget.pageIndex.addListener(_onPage);
    widget.activity.addListener(_poke);
    // UR6: show the indicator once when the chapter opens (then the
    // usual 1.5s fade), so it is findable without a first page turn.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _poke();
    });
  }

  @override
  void didUpdateWidget(MangaScrollPagePill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.pageIndex, widget.pageIndex)) {
      oldWidget.pageIndex.removeListener(_onPage);
      widget.pageIndex.addListener(_onPage);
    }
    if (!identical(oldWidget.activity, widget.activity)) {
      oldWidget.activity.removeListener(_poke);
      widget.activity.addListener(_poke);
    }
  }

  void _onPage() {
    if (_lastSeen == widget.pageIndex.value) return;
    _lastSeen = widget.pageIndex.value;
    _poke();
  }

  /// Show (or keep shown) and restart the 1.5s fade-out timer.
  void _poke() {
    _hideTimer?.cancel();
    if (mounted && !_show) setState(() => _show = true);
    if (!mounted) return;
    _hideTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _show = false);
    });
  }

  @override
  void dispose() {
    widget.pageIndex.removeListener(_onPage);
    widget.activity.removeListener(_poke);
    _hideTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.total;
    final show = _show && widget.visible && total > 0;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 36,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: show ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 250),
          child: Center(
            child: ValueListenableBuilder<int>(
              valueListenable: widget.pageIndex,
              builder: (context, index, _) {
                final width = math.max(2, total.toString().length);
                final cur = (index + 1).toString().padLeft(width, '0');
                final tot = total.toString().padLeft(width, '0');
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$cur/$tot',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
