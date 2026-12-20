import 'package:flutter/material.dart';

import '../../core/models/media_item.dart';
import '../../core/playback/category_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/types/id_url_types.dart';
import '../../l10n/l10n.dart';
import 'cubit/my_list_cubit.dart';
import 'library_bulk_smart.dart';

/// MU4 bulk selection state for the Library (own list, phone).
///
/// Owns the mode flag plus the picked entry keys ([BulkSelection],
/// keys only) and notifies just its listeners — the bulk bar and the
/// per-poster check overlays — so toggling a pick never rebuilds the
/// whole screen. The gate (identity loaded, incognito off,
/// fail-closed) is re-checked on every action and on every gate
/// source flip while attached; a flip that shuts the gate exits the
/// mode and drops the picks.
class LibraryBulkController extends ChangeNotifier {
  final BulkSelection _selection = BulkSelection();
  bool _active = false;
  bool Function()? _gateOpen;
  List<Listenable> _gateSources = const [];

  bool get active => _active;
  bool get isEmpty => _selection.isEmpty;
  int get count => _selection.count;
  bool contains(String key) => _selection.contains(key);

  /// Long-press entry: enter the mode and pick [key].
  void enter(String key) {
    _active = true;
    _selection.toggle(key);
    notifyListeners();
  }

  void toggle(String key) {
    _selection.toggle(key);
    notifyListeners();
  }

  void selectAllVisible(Iterable<String> visibleKeys) {
    _selection.selectAllVisible(visibleKeys);
    notifyListeners();
  }

  void exit() {
    if (!_active && _selection.isEmpty) return;
    _active = false;
    _selection.clear();
    notifyListeners();
  }

  /// Watch the gate sources (incognito, identity revision) so a flip
  /// that shuts the gate mid-selection cancels the mode at once.
  void attachGate({
    required bool Function() gateOpen,
    required List<Listenable?> sources,
  }) {
    _gateOpen = gateOpen;
    _gateSources = sources.whereType<Listenable>().toList();
    for (final source in _gateSources) {
      source.addListener(_onGateChanged);
    }
  }

  void detachGate() {
    for (final source in _gateSources) {
      source.removeListener(_onGateChanged);
    }
    _gateSources = const [];
    _gateOpen = null;
  }

  void _onGateChanged() {
    final gateOpen = _gateOpen;
    if (_active && gateOpen != null && !gateOpen()) exit();
  }
}

/// MU4 bulk bar: count, select-all-visible, add to category, remove
/// (confirmed, count only), done. Every action re-checks the gate
/// fresh; a profile/incognito flip mid-dialog cancels the action.
class LibraryBulkBar extends StatelessWidget {
  const LibraryBulkBar({
    super.key,
    required this.controller,
    required this.entries,
    required this.visibleKeys,
    required this.entryKey,
    required this.gateOpen,
    required this.categoryStore,
    required this.onRemoveItems,
  });

  final LibraryBulkController controller;
  final List<MyListEntry> entries;
  final List<String> visibleKeys;
  final String Function(MyListEntry) entryKey;
  final bool Function() gateOpen;
  final CategoryStore? categoryStore;
  final Future<void> Function(List<MediaItem>) onRemoveItems;

  List<MediaItem> _selectedItems() => [
    for (final e in entries)
      if (controller.contains(entryKey(e))) ...bulkEntryItems(e),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      key: const ValueKey('library-bulk-bar'),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${controller.count} ${l10n.selected}',
              style: AppText.body.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          TextButton(
            onPressed: () => controller.selectAllVisible(visibleKeys),
            child: Text(l10n.selectAll),
          ),
          if (categoryStore case final store?
              when store.all().isNotEmpty)
            TextButton(
              onPressed: controller.isEmpty
                  ? null
                  : () async {
                      final cats = store.all();
                      final picked =
                          await showModalBottomSheet<ListCategory>(
                        context: context,
                        builder: (ctx) => SafeArea(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  l10n.addToCategory,
                                  style: AppText.headline,
                                ),
                              ),
                              for (final c in cats)
                                ListTile(
                                  title: Text(c.name),
                                  onTap: () => Navigator.pop(ctx, c),
                                ),
                            ],
                          ),
                        ),
                      );
                      if (picked == null ||
                          !context.mounted ||
                          !gateOpen()) {
                        return;
                      }
                      for (final item in _selectedItems()) {
                        await store.setMembership(
                          item,
                          CategoryId(picked.id),
                          true,
                        );
                      }
                      if (context.mounted) controller.exit();
                    },
              child: Text(l10n.addToCategory),
            ),
          TextButton(
            onPressed: controller.isEmpty
                ? null
                : () async {
                    final items = _selectedItems();
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        content: Text(l10n.bulkRemoveConfirm(items.length)),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: Text(l10n.cancel),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: Text(l10n.remove),
                          ),
                        ],
                      ),
                    );
                    if (ok != true || !context.mounted || !gateOpen()) {
                      return;
                    }
                    await onRemoveItems(items);
                    if (context.mounted) controller.exit();
                  },
            child: Text(l10n.remove),
          ),
          IconButton(
            tooltip: l10n.done,
            icon: const Icon(Icons.check_rounded),
            onPressed: controller.exit,
          ),
        ],
      ),
    );
  }
}

/// Check badge over a picked poster. Listens to the controller on
/// its own so a toggle repaints only the affected cells, never the
/// grid around them.
class BulkSelectionOverlay extends StatelessWidget {
  const BulkSelectionOverlay({
    super.key,
    required this.controller,
    required this.cellKey,
    required this.enabled,
    required this.child,
  });

  final LibraryBulkController controller;
  final String cellKey;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      child: child,
      builder: (context, child) {
        final visual = child ?? const SizedBox.shrink();
        final selected =
            enabled && controller.active && controller.contains(cellKey);
        if (!selected) return visual;
        return Stack(
          children: [
            visual,
            Positioned(
              top: 6,
              right: 6,
              child: Container(
                key: ValueKey('bulk-check-$cellKey'),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(3),
                child: const Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
