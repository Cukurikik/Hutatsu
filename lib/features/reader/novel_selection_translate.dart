import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

/// AY12: text selection in the novel scroll reader with a
/// translate action in the selection toolbar. Before this the
/// chapter body was plain [Text]/HTML with no selection at all,
/// so translating a passage meant translating the whole
/// chapter. The selected plain text is handed to
/// [onTranslateSelection]; empty/whitespace selections never
/// fire it. AY13: dedicated selection label in all locales.
/// AY14: paged mode reuses it in a long-press selection
/// sheet over the current page's plain text.
class NovelSelectionTranslateArea extends StatefulWidget {
  const NovelSelectionTranslateArea({
    super.key,
    required this.onTranslateSelection,
    required this.child,
    this.onTapUpPosition,
  });

  final void Function(String selectedText) onTranslateSelection;
  final Widget child;

  /// AY12: SelectionArea's tap recognizer wins the gesture
  /// arena over the reader's tap-to-toggle-chrome detector, so
  /// plain taps are re-reported here from raw pointer events.
  /// The reader dedupes against its own detector, so a tap
  /// that reaches both still toggles exactly once. A tap that
  /// starts with a live selection only clears it.
  final void Function(Offset globalPosition)? onTapUpPosition;

  @override
  State<NovelSelectionTranslateArea> createState() =>
      _NovelSelectionTranslateAreaState();
}

class _NovelSelectionTranslateAreaState
    extends State<NovelSelectionTranslateArea> {
  String _selected = '';
  Offset? _downPosition;
  DateTime? _downAt;
  bool _selectedAtDown = false;

  @override
  Widget build(BuildContext context) {
    return SelectionArea(
      onSelectionChanged: (content) {
        _selected = content?.plainText.trim() ?? '';
      },
      contextMenuBuilder: (context, selectableRegionState) {
        final selected = _selected;
        return AdaptiveTextSelectionToolbar.buttonItems(
          anchors: selectableRegionState.contextMenuAnchors,
          buttonItems: [
            if (selected.isNotEmpty)
              ContextMenuButtonItem(
                label: context.l10n.novelTranslationSelectionAction,
                onPressed: () {
                  selectableRegionState.hideToolbar();
                  widget.onTranslateSelection(selected);
                },
              ),
            ...selectableRegionState.contextMenuButtonItems,
          ],
        );
      },
      child: Listener(
        onPointerDown: (event) {
          _downPosition = event.position;
          _downAt = DateTime.now();
          _selectedAtDown = _selected.isNotEmpty;
        },
        onPointerUp: (event) {
          final down = _downPosition;
          final at = _downAt;
          _downPosition = null;
          _downAt = null;
          if (down == null || at == null || _selectedAtDown) return;
          if ((event.position - down).distance > 18) return;
          if (DateTime.now().difference(at) >
              const Duration(milliseconds: 500)) {
            return;
          }
          widget.onTapUpPosition?.call(event.position);
        },
        child: widget.child,
      ),
    );
  }
}
