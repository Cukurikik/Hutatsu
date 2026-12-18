// Episode synopsis dialog for the TV detail page.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/episode.dart';
import '../../core/models/episode_title.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/tv/tv_keys.dart';
import '../../l10n/l10n.dart';
import 'detail_a11y.dart';

// ─────────────────────────────────────────────────────────────────────────────
// TV episode synopsis — long-press an episode row to read the full description.
// The scroll body is focusable and moves with D-pad up/down; arrow-down at the
// end hands focus to Close.
// ─────────────────────────────────────────────────────────────────────────────

Future<void> showTvEpisodeDescriptionDialog(
  BuildContext context, {
  required Episode ep,
  required int epNum,
  String? displayTitle,
}) {
  final l10n = context.l10n;
  final srcTitle = (displayTitle ?? ep.title).trim();
  final titleText =
      episodeDisplayTitle(ep, sourceTitle: srcTitle, number: epNum) ?? '';
  final heading = titleText.isNotEmpty
      ? '$epNum. $titleText'
      : l10n.episodeLabel(epNum);
  final desc = (ep.description != null && ep.description!.trim().isNotEmpty)
      ? ep.description!.trim()
      : l10n.noDescriptionAvailable;

  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) =>
        TvEpisodeDescriptionDialog(title: heading, description: desc),
  );
}

class TvEpisodeDescriptionDialog extends StatefulWidget {
  const TvEpisodeDescriptionDialog({
    super.key,
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  State<TvEpisodeDescriptionDialog> createState() =>
      TvEpisodeDescriptionDialogState();
}

class TvEpisodeDescriptionDialogState
    extends State<TvEpisodeDescriptionDialog> {
  final _closeFocus = FocusNode();

  @override
  void dispose() {
    _closeFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final height = MediaQuery.sizeOf(context).height * 0.65;

    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 96, vertical: 64),
      child: SizedBox(
        width: 720,
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(40, 36, 40, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style: AppText.largeTitle.copyWith(fontSize: 26),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.synopsis,
                style: AppText.caption.copyWith(
                  color: detailMutedText,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: TvSynopsisScroll(
                  description: widget.description,
                  onReachEnd: () => _closeFocus.requestFocus(),
                ),
              ),
              const SizedBox(height: 20),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TvFocusable(
                  focusNode: _closeFocus,
                  variant: TvFocusVariant.pill,
                  onTap: () => Navigator.pop(context),
                  semanticLabel: l10n.close,
                  builder: (focused) => DecoratedBox(
                    decoration: BoxDecoration(
                      color: focused ? Colors.white : AppColors.accent,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 36,
                        vertical: 14,
                      ),
                      child: Text(
                        l10n.close,
                        style: AppText.headline.copyWith(
                          fontSize: 18,
                          color: focused ? Colors.black : Colors.white,
                        ),
                      ),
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
}

class TvSynopsisScroll extends StatefulWidget {
  const TvSynopsisScroll({
    super.key,
    required this.description,
    required this.onReachEnd,
  });

  final String description;
  final VoidCallback onReachEnd;

  @override
  State<TvSynopsisScroll> createState() => TvSynopsisScrollState();
}

class TvSynopsisScrollState extends State<TvSynopsisScroll> {
  final _scroll = ScrollController();
  final _focus = FocusNode();
  bool _focused = false;

  static const _step = 72.0;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (_focused != _focus.hasFocus) {
      setState(() => _focused = _focus.hasFocus);
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChange);
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _atTop => !_scroll.hasClients || _scroll.offset <= 0;
  bool get _atBottom =>
      !_scroll.hasClients ||
      _scroll.offset >= _scroll.position.maxScrollExtent - 1;

  void _scrollBy(double delta) {
    if (!_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    _scroll.animateTo(
      (_scroll.offset + delta).clamp(0.0, max),
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!event.isDown) return KeyEventResult.ignored;

    if (event.direction == TraversalDirection.down) {
      if (_atBottom) {
        widget.onReachEnd();
        return KeyEventResult.handled;
      }
      _scrollBy(_step);
      return KeyEventResult.handled;
    }
    if (event.direction == TraversalDirection.up) {
      if (_atTop) return KeyEventResult.ignored;
      _scrollBy(-_step);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.pageDown) {
      if (_atBottom) {
        widget.onReachEnd();
        return KeyEventResult.handled;
      }
      _scrollBy(_step * 3);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.pageUp) {
      if (_atTop) return KeyEventResult.ignored;
      _scrollBy(-_step * 3);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: _focused ? Colors.white54 : AppColors.hairline,
            width: _focused ? 2 : 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Text(
              widget.description,
              style: AppText.body.copyWith(
                fontSize: 18,
                height: 1.45,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
