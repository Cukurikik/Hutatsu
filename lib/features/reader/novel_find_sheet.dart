// Find-in-chapter sheet for the novel reader (Reader v2).
//
// The engine is novel_find.dart (pure, unit-tested); this is only the UI:
// a search field over the current chapter, results with context snippets,
// tap a result to jump. Scroll mode jumps by chapter fraction, paged mode
// jumps to the exact page. Nothing is persisted — a search is a session
// action, and in Kids/incognito the chapter on screen already passed the
// reader's own gates, so searching it adds no new surface.
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'novel_find.dart';
import 'reader_chrome.dart';

/// Opens the find sheet. [plainText] is the chapter's plain text (scroll
/// mode); [pageTexts] non-null switches to paged search. Exactly one of
/// [onJumpFraction]/[onJumpPage] is used, matching the mode.
Future<void> showNovelFindSheet(
  BuildContext context, {
  required String plainText,
  required List<String>? pageTexts,
  required void Function(double fraction) onJumpFraction,
  required void Function(int pageIndex) onJumpPage,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => _NovelFindSheet(
      plainText: plainText,
      pageTexts: pageTexts,
      onJumpFraction: onJumpFraction,
      onJumpPage: onJumpPage,
    ),
  );
}

class _NovelFindSheet extends StatefulWidget {
  const _NovelFindSheet({
    required this.plainText,
    required this.pageTexts,
    required this.onJumpFraction,
    required this.onJumpPage,
  });

  final String plainText;
  final List<String>? pageTexts;
  final void Function(double fraction) onJumpFraction;
  final void Function(int pageIndex) onJumpPage;

  @override
  State<_NovelFindSheet> createState() => _NovelFindSheetState();
}

class _NovelFindSheetState extends State<_NovelFindSheet> {
  final _controller = TextEditingController();
  List<NovelFindMatch> _matches = const [];
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search(String value) {
    setState(() {
      _query = value.trim();
      final pages = widget.pageTexts;
      _matches = pages != null
          ? findInPages(pages, value)
          : findInChapter(widget.plainText, value);
    });
  }

  void _jump(NovelFindMatch match) {
    Navigator.of(context).pop();
    final page = match.pageIndex;
    if (page != null) {
      widget.onJumpPage(page);
    } else {
      widget.onJumpFraction(match.fraction);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final searching = _query.length >= novelFindMinQuery;
    return ReaderSheetShell(
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: Padding(
            // Keep the field above the keyboard.
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textTertiary.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                  child: Text(l10n.findInChapter, style: AppText.headline),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: TextField(
                    key: const ValueKey('novel-find-field'),
                    controller: _controller,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onChanged: _search,
                    style: AppText.body.copyWith(
                      color: AppColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: l10n.findInChapterHint,
                      hintStyle: AppText.body.copyWith(
                        color: AppColors.textTertiary,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: AppColors.textSecondary,
                      ),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                color: AppColors.textSecondary,
                              ),
                              onPressed: () {
                                _controller.clear();
                                _search('');
                              },
                            ),
                      filled: true,
                      fillColor: AppColors.surface2,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                if (searching)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                    child: Text(
                      _matches.isEmpty
                          ? l10n.findInChapterNoResults
                          : l10n.findInChapterResults(_matches.length),
                      style: AppText.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                if (_matches.isNotEmpty)
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 12),
                      itemCount: _matches.length,
                      itemBuilder: (context, i) {
                        final match = _matches[i];
                        return InkWell(
                          key: ValueKey('novel-find-result-$i'),
                          onTap: () => _jump(match),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 10,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 52,
                                  child: Text(
                                    match.pageIndex != null
                                        ? '${match.pageIndex! + 1}'
                                        : '${(match.fraction * 100).round()}%',
                                    style: AppText.caption.copyWith(
                                      color: AppColors.accent,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    match.snippet,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.body.copyWith(
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
