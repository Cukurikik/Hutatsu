// UX16: scrubber thumbnail preview + page bookmark/note controls
// for the manga reader's bottom bar.
//
// The slider itself is the existing ReaderSlider; this widget adds
// a thumbnail bubble that follows the thumb while scrubbing, tick
// dots for marked pages, and bookmark/notes buttons. Gate rules
// (incognito/identity) are decided by the caller through
// PageMarkAccess — blocked hides the mark buttons and ticks, the
// thumbnail preview stays because it only shows pages of the
// chapter already on screen.
import 'package:flutter/material.dart';

import '../../core/models/page_content.dart';
import '../../core/reading/page_mark_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'reader_chrome.dart';

class ReaderPageScrubber extends StatefulWidget {
  const ReaderPageScrubber({
    super.key,
    required this.pages,
    required this.start,
    required this.inChapter,
    required this.count,
    required this.marks,
    required this.access,
    required this.thumbnailProvider,
    required this.onSeek,
    required this.onCommit,
    required this.onToggleBookmark,
    required this.onSetNote,
    required this.onRemoveMark,
  });

  /// Every page in the reader strip (may span chapters).
  final List<PageImage> pages;

  /// Strip index of this chapter's first page.
  final int start;

  /// Current page inside the chapter, zero-based.
  final int inChapter;

  /// Pages in this chapter.
  final int count;

  final List<PageMark> marks;
  final PageMarkAccess access;

  /// Bounded-decode provider for a page thumbnail. The caller
  /// passes the reader's own provider so local/CBZ/native pages
  /// preview exactly as they render.
  final ImageProvider Function(PageImage page) thumbnailProvider;

  /// Strip-index seek callbacks, same contract as the old slider.
  final void Function(int stripPage) onSeek;
  final void Function(int stripPage) onCommit;

  /// Chapter-page mark actions. The caller re-checks the gate
  /// fresh before applying them.
  final void Function(int page) onToggleBookmark;
  final void Function(int page, String note) onSetNote;
  final void Function(int page) onRemoveMark;

  @override
  State<ReaderPageScrubber> createState() => _ReaderPageScrubberState();
}

class _ReaderPageScrubberState extends State<ReaderPageScrubber> {
  /// Chapter page under the thumb while scrubbing; null at rest.
  int? _dragPage;

  PageMark? _markAt(int page) {
    for (final m in widget.marks) {
      if (m.page == page) return m;
    }
    return null;
  }

  Future<void> _editNote(int page) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _PageNoteDialog(
        page: page,
        initial: _markAt(page)?.note ?? '',
      ),
    );
    if (result != null && mounted) widget.onSetNote(page, result);
  }

  void _openNotesSheet() {
    final marks = widget.marks;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => ReaderSheetShell(
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 2),
                child: Text(ctx.l10n.readerBookmarksNotes, style: AppText.headline),
              ),
              if (widget.access == PageMarkAccess.sessionOnly)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                  child: Text(
                    ctx.l10n.readerMarksSessionOnly,
                    style: AppText.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(ctx).height * 0.5,
                  ),
                  child: marks.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                          child: Text(
                            ctx.l10n.readerMarksEmpty,
                            style: AppText.body.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: marks.length,
                          itemBuilder: (context, i) {
                            final mark = marks[i];
                            return Material(
                              type: MaterialType.transparency,
                              child: ListTile(
                              key: ValueKey('page-mark-${mark.page}'),
                              leading: Icon(
                                mark.bookmarked
                                    ? Icons.bookmark_rounded
                                    : Icons.sticky_note_2_outlined,
                                color: AppColors.accent,
                              ),
                              title: Text(context.l10n.readerMarkPage(mark.page + 1)),
                              subtitle: mark.note.isEmpty
                                  ? null
                                  : Text(
                                      mark.note,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: context.l10n.readerMarkEditNote,
                                    icon: const Icon(
                                      Icons.edit_note_rounded,
                                      size: 20,
                                    ),
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      _editNote(mark.page);
                                    },
                                  ),
                                  IconButton(
                                    tooltip: context.l10n.readerMarkRemove,
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 20,
                                    ),
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      widget.onRemoveMark(mark.page);
                                    },
                                  ),
                                ],
                              ),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  widget.onCommit(widget.start + mark.page);
                                },
                              ),
                            );
                          },
                        ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: OutlinedButton.icon(
                  key: const ValueKey('page-note-add-current'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _editNote(widget.inChapter);
                  },
                  icon: const Icon(Icons.note_add_outlined, size: 18),
                  label: Text(ctx.l10n.readerMarkNoteOnPage(widget.inChapter + 1)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _thumbnailBubble(int page, double trackWidth) {
    const bubbleWidth = 84.0;
    final fraction = widget.count < 2 ? 0.0 : page / (widget.count - 1);
    final left = (fraction * (trackWidth - bubbleWidth)).clamp(
      0.0,
      trackWidth > bubbleWidth ? trackWidth - bubbleWidth : 0.0,
    );
    final stripIndex = widget.start + page;
    final pageImage = stripIndex >= 0 && stripIndex < widget.pages.length
        ? widget.pages[stripIndex]
        : null;
    final marked = _markAt(page);
    return Positioned(
      left: left,
      bottom: 44,
      child: IgnorePointer(
        child: Container(
          key: const ValueKey('scrubber-thumbnail'),
          width: bubbleWidth,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.hairline, width: .5),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 104,
                width: bubbleWidth,
                child: pageImage == null
                    ? const Icon(
                        Icons.image_not_supported_outlined,
                        color: AppColors.textTertiary,
                      )
                    : Image(
                        image: widget.thumbnailProvider(pageImage),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.broken_image_outlined,
                          color: AppColors.textTertiary,
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (marked != null) ...[
                      Icon(
                        Icons.bookmark_rounded,
                        size: 11,
                        color: AppColors.accent,
                      ),
                      const SizedBox(width: 2),
                    ],
                    Text(
                      'pg ${page + 1}/${widget.count}',
                      style: AppText.caption.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.count;
    final blocked = widget.access == PageMarkAccess.blocked;
    final currentMark = blocked ? null : _markAt(widget.inChapter);
    return Row(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final dragPage = _dragPage;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  ReaderSlider(
                    value: widget.inChapter.toDouble().clamp(
                      0,
                      (count - 1).toDouble(),
                    ),
                    min: 0,
                    max: (count - 1).toDouble(),
                    divisions: count - 1,
                    onChangeStart: (v) =>
                        setState(() => _dragPage = v.round()),
                    onChanged: (v) {
                      setState(() => _dragPage = v.round());
                      widget.onSeek(widget.start + v.round());
                    },
                    onChangeEnd: (v) {
                      setState(() => _dragPage = null);
                      widget.onCommit(widget.start + v.round());
                    },
                  ),
                  if (!blocked)
                    for (final mark in widget.marks)
                      if (mark.page >= 0 && mark.page < count)
                        Positioned(
                          left:
                              (mark.page / (count - 1)) *
                                  (constraints.maxWidth - 4),
                          bottom: 2,
                          child: IgnorePointer(
                            child: Container(
                              key: ValueKey('scrubber-tick-${mark.page}'),
                              width: 4,
                              height: 4,
                              decoration: BoxDecoration(
                                color: AppColors.accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                  if (dragPage != null)
                    _thumbnailBubble(dragPage, constraints.maxWidth),
                ],
              );
            },
          ),
        ),
        if (!blocked) ...[
          IconButton(
            key: const ValueKey('page-bookmark-toggle'),
            tooltip: currentMark?.bookmarked == true
                ? context.l10n.readerRemovePageBookmark
                : context.l10n.readerBookmarkPage,
            icon: Icon(
              currentMark?.bookmarked == true
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              color: currentMark?.bookmarked == true
                  ? AppColors.accent
                  : AppColors.textPrimary,
              size: 21,
            ),
            onPressed: () => widget.onToggleBookmark(widget.inChapter),
          ),
          IconButton(
            key: const ValueKey('page-notes-open'),
            tooltip: context.l10n.readerBookmarksNotes,
            icon: Badge(
              isLabelVisible: widget.marks.isNotEmpty,
              label: Text('${widget.marks.length}'),
              child: const Icon(
                Icons.sticky_note_2_outlined,
                color: AppColors.textPrimary,
                size: 21,
              ),
            ),
            onPressed: _openNotesSheet,
          ),
        ],
      ],
    );
  }
}

/// Note editor dialog. Owns its controller so disposal happens
/// with the dialog element, not while its exit animation still
/// rebuilds the field.
class _PageNoteDialog extends StatefulWidget {
  const _PageNoteDialog({required this.page, required this.initial});

  final int page;
  final String initial;

  @override
  State<_PageNoteDialog> createState() => _PageNoteDialogState();
}

class _PageNoteDialogState extends State<_PageNoteDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.readerMarkNoteTitle(widget.page + 1)),
      content: TextField(
        key: const ValueKey('page-note-field'),
        controller: _controller,
        autofocus: true,
        maxLines: 4,
        maxLength: kPageMarkNoteMaxChars,
        decoration: InputDecoration(
          hintText: context.l10n.readerMarkNoteHint,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
        TextButton(
          key: const ValueKey('page-note-save'),
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(context.l10n.save),
        ),
      ],
    );
  }
}
