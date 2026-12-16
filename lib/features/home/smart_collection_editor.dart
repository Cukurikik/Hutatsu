import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/collections/smart_collection.dart';
import '../../core/collections/smart_collection_evaluator.dart';
import '../../core/collections/smart_collection_store.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import '../../core/models/watch_status.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'cubit/my_list_cubit.dart';
import 'smart_collection_facts.dart';

/// Editor + live preview for one smart collection (ronde 70).
///
/// One screen for phone and TV: every control is a standard
/// focusable Material control (chips, buttons, text fields, list
/// rows), so the whole flow — name, operator, add/remove rules,
/// preview, save, delete — is reachable with a D-pad alone: every
/// text field (name and all dialog fields) is wrapped in
/// [dpadTextField] so up/down leaves the field instead of trapping
/// the remote, dialogs take initial focus, and deleting a rule
/// moves focus to a neighbour. Back leaves without saving. The
/// preview is computed by the same evaluator the saved tab uses,
/// recomputed on each rule/operator edit over a freshly-read pool
/// (never in build, never on name keystrokes), and unknown/gated
/// counts are shown, not hidden.
///
/// Definitions are local to this device and profile; the screen
/// says so instead of implying account sync.
class SmartCollectionEditor extends StatefulWidget {
  const SmartCollectionEditor({
    super.key,
    required this.store,
    required this.entries,
    this.existing,
    this.kind,
    this.onOpenItem,
    this.factsBuilder,
    this.entriesProvider,
  });

  final SmartCollectionStore store;

  /// Own-list entries in the current mode: the preview pool and the
  /// source of genre/source suggestions (only values that really
  /// exist in this profile's library are suggested).
  final List<MyListEntry> entries;
  final SmartCollection? existing;

  /// ContentMode name the collection belongs to, or null for all.
  final String? kind;
  final void Function(MediaItem item)? onOpenItem;
  final SmartFactsBuilder? factsBuilder;

  /// Fresh preview pool on demand: the same live, mode-filtered
  /// entries the smart tab evaluates, re-read on each edit and on
  /// save so library/history changes behind the editor are seen
  /// instead of a snapshot frozen at open. Falls back to [entries].
  final List<MyListEntry> Function()? entriesProvider;

  @override
  State<SmartCollectionEditor> createState() => _SmartCollectionEditorState();
}

/// Wraps a single-line text field so D-pad up/down leaves the field
/// (focus traversal) instead of being swallowed as cursor movement —
/// on TV there is no other way out of the name field.
Widget dpadTextField(Widget child, {TextEditingController? controller}) {
  return Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: (node, event) {
      if (event is! KeyDownEvent) return KeyEventResult.ignored;
      if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
        node.nextFocus();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        node.previousFocus();
        return KeyEventResult.handled;
      }
      // Left/right stay cursor movement inside the text, but at the
      // text edge they leave the field (min -> max in a range row).
      final selection = controller?.selection;
      if (controller != null && selection != null && selection.isValid) {
        if (event.logicalKey == LogicalKeyboardKey.arrowRight &&
            selection.end >= controller.text.length) {
          node.nextFocus();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowLeft &&
            selection.start <= 0) {
          node.previousFocus();
          return KeyEventResult.handled;
        }
      }
      return KeyEventResult.ignored;
    },
    child: child,
  );
}

class _SmartCollectionEditorState extends State<SmartCollectionEditor> {
  late final TextEditingController _name = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late SmartOperator _operator =
      widget.existing?.operator ?? SmartOperator.all;
  late final List<SmartRule> _rules = [...?widget.existing?.rules];
  SmartFactsBuilder get _facts =>
      widget.factsBuilder ?? SmartFactsBuilder.fromStores();

  /// One focus node per rule row's delete button, so removing a
  /// rule can hand focus to a visible neighbour instead of
  /// dropping it on the scope.
  final List<FocusNode> _ruleDeleteFocus = [];
  final FocusNode _addRuleFocus = FocusNode();
  late SmartEvaluation<MyListEntry> _preview;

  /// Member-order keys the next save will store, and how many
  /// matched titles could not be included (cap reached or an
  /// unusable title id). Computed with the preview so the
  /// truncation is shown before saving, never silent (N1/LOW).
  List<String> _memberOrderKeys = const [];
  int _memberOrderDropped = 0;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _syncRuleFocusNodes();
    _recompute();
  }

  @override
  void didUpdateWidget(SmartCollectionEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.entries, widget.entries) ||
        oldWidget.existing != widget.existing ||
        oldWidget.factsBuilder != widget.factsBuilder) {
      _recompute();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    for (final n in _ruleDeleteFocus) {
      n.dispose();
    }
    _addRuleFocus.dispose();
    super.dispose();
  }

  void _syncRuleFocusNodes() {
    while (_ruleDeleteFocus.length < _rules.length) {
      _ruleDeleteFocus.add(FocusNode());
    }
    while (_ruleDeleteFocus.length > _rules.length) {
      _ruleDeleteFocus.removeLast().dispose();
    }
  }

  List<MyListEntry> get _pool => widget.entriesProvider?.call() ?? widget.entries;

  SmartCollection _draft() => SmartCollection(
    id: widget.existing?.id ?? '',
    name: _name.text,
    position: widget.existing?.position ?? 0,
    kind: widget.existing?.kind ?? widget.kind,
    operator: _operator,
    rules: _rules,
    memberOrder: widget.existing?.memberOrder ?? const [],
  );

  void _recompute() {
    // Fresh pool + fresh history facts on every rule edit: the
    // preview must judge the library as it is now, from the same
    // pool the tab shows — not a snapshot from when it opened.
    _preview = _facts.evaluate(_draft(), _pool);
    final keys = <String>[];
    final seen = <String>{};
    var dropped = 0;
    for (final e in _preview.matched) {
      final k = SmartFactsBuilder.keyOf(e);
      if (!seen.add(k)) continue;
      if (keys.length >= SmartCollectionCaps.maxMemberOrderKeys ||
          !SmartCollection.isValidMemberOrderKey(k)) {
        dropped++;
      } else {
        keys.add(k);
      }
    }
    _memberOrderKeys = keys;
    _memberOrderDropped = dropped;
  }

  void _changed() {
    setState(() {
      _error = null;
      _recompute();
    });
  }

  List<String> get _genreSuggestions {
    final seen = <String, String>{};
    for (final e in _pool) {
      for (final g in e.item.genres) {
        final t = g.trim();
        if (t.isNotEmpty) seen.putIfAbsent(t.toLowerCase(), () => t);
      }
    }
    return seen.values.toList()..sort();
  }

  List<String> _valueSuggestions(SmartRuleKind kind) {
    final values = <String>{};
    for (final e in _pool) {
      final v = switch (kind) {
        SmartRuleKind.source => e.item.sourceId,
        SmartRuleKind.savedFrom => e.item.savedFrom,
        _ => null,
      };
      if (v != null && v.isNotEmpty) values.add(v);
    }
    return values.toList()..sort();
  }

  String _ruleLabel(SmartRuleKind kind) {
    final l10n = context.l10n;
    return switch (kind) {
      SmartRuleKind.genre => l10n.smartRuleGenre,
      SmartRuleKind.watchStatus => l10n.smartRuleWatchStatus,
      SmartRuleKind.publicationStatus => l10n.smartRulePublicationStatus,
      SmartRuleKind.catalogueScore => l10n.smartRuleCatalogueScore,
      SmartRuleKind.userScore => l10n.smartRuleUserScore,
      SmartRuleKind.year => l10n.smartRuleYear,
      SmartRuleKind.source => l10n.smartRuleSource,
      SmartRuleKind.savedFrom => l10n.smartRuleSavedFrom,
      SmartRuleKind.mediaType => l10n.smartRuleMediaType,
      SmartRuleKind.unwatched => l10n.smartRuleUnwatched,
      SmartRuleKind.staleDays => l10n.smartRuleStaleDays,
    };
  }

  String _valueLabel(SmartRuleKind kind, String value) {
    final l10n = context.l10n;
    return switch (kind) {
      SmartRuleKind.watchStatus =>
        watchStatusFromName(value)?.shortLabel ?? value,
      SmartRuleKind.publicationStatus => switch (value) {
        'ongoing' => l10n.smartPubOngoing,
        'completed' => l10n.smartPubCompleted,
        'hiatus' => l10n.smartPubHiatus,
        'cancelled' => l10n.smartPubCancelled,
        _ => l10n.smartPubUnknown,
      },
      SmartRuleKind.mediaType => switch (value) {
        'anime' => l10n.anime,
        'movie' => l10n.movie,
        'manga' => l10n.smartTypeManga,
        'novel' => l10n.smartTypeNovel,
        _ => value,
      },
      _ => value,
    };
  }

  String _ruleSummary(SmartRule rule) {
    final l10n = context.l10n;
    return switch (rule.kind) {
      SmartRuleKind.unwatched => l10n.smartRuleUnwatched,
      SmartRuleKind.staleDays => l10n.smartStaleSummary(rule.days ?? 0),
      SmartRuleKind.catalogueScore ||
      SmartRuleKind.userScore ||
      SmartRuleKind.year =>
        '${_ruleLabel(rule.kind)}: '
            '${rule.min == null && rule.max != null ? '≤ ' : ''}'
            '${rule.min == null ? '' : _num(rule.min!)}'
            '${rule.min != null && rule.max != null ? ' – ' : ''}'
            '${rule.max == null ? '' : _num(rule.max!)}'
            '${rule.min != null && rule.max == null ? '+' : ''}',
      _ =>
        '${_ruleLabel(rule.kind)}: '
            '${rule.values.map((v) => _valueLabel(rule.kind, v)).join(', ')}',
    };
  }

  static String _num(double v) =>
      v == v.roundToDouble() ? '${v.toInt()}' : '$v';

  Future<void> _addRule() async {
    if (_rules.length >= SmartCollectionCaps.maxRulesPerCollection) return;
    final l10n = context.l10n;
    final kind = await showDialog<SmartRuleKind>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.smartAddRule, style: AppText.title),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (var i = 0; i < SmartRuleKind.values.length; i++)
                ListTile(
                  // First row takes D-pad focus on open.
                  autofocus: i == 0,
                  title: Text(_ruleLabel(SmartRuleKind.values[i])),
                  onTap: () => Navigator.pop(ctx, SmartRuleKind.values[i]),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
        ],
      ),
    );
    if (kind == null || !mounted) return;
    final rule = switch (kind) {
      SmartRuleKind.unwatched => SmartRule(kind: kind),
      SmartRuleKind.genre => await _pickValues(
        kind,
        _genreSuggestions,
        allowCustom: true,
        note: l10n.smartGenreAnyNote,
      ),
      SmartRuleKind.watchStatus => await _pickValues(kind, [
        for (final s in WatchStatus.values) s.name,
      ]),
      SmartRuleKind.publicationStatus => await _pickValues(kind, [
        for (final s in MediaStatus.values) s.name,
      ]),
      SmartRuleKind.mediaType => await _pickValues(kind, [
        for (final t in ProviderType.values) t.name,
      ]),
      SmartRuleKind.source || SmartRuleKind.savedFrom => await _pickValues(
        kind,
        _valueSuggestions(kind),
        allowCustom: true,
      ),
      SmartRuleKind.catalogueScore ||
      SmartRuleKind.userScore ||
      SmartRuleKind.year => await _pickRange(kind),
      SmartRuleKind.staleDays => await _pickDays(),
    };
    if (rule == null || !mounted) return;
    if (rule.validate() != null) {
      setState(() => _error = context.l10n.smartInvalidRange);
      return;
    }
    _rules.add(rule);
    _syncRuleFocusNodes();
    _changed();
  }

  Future<SmartRule?> _pickValues(
    SmartRuleKind kind,
    List<String> options, {
    bool allowCustom = false,
    String? note,
  }) {
    final l10n = context.l10n;
    final picked = <String>{};
    final custom = TextEditingController();
    return showDialog<SmartRule>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(_ruleLabel(kind), style: AppText.title),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.smartPickValues, style: AppText.caption),
                  if (note != null) ...[
                    const SizedBox(height: 4),
                    Text(note, style: AppText.caption),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (index, option)
                          in {...options, ...picked}.indexed)
                        FilterChip(
                          autofocus: index == 0,
                          label: Text(_valueLabel(kind, option)),
                          selected: picked.contains(option),
                          onSelected: (on) => setLocal(() {
                            if (on) {
                              if (picked.length <
                                  SmartCollectionCaps.maxValuesPerRule) {
                                picked.add(option);
                              }
                            } else {
                              picked.remove(option);
                            }
                          }),
                        ),
                    ],
                  ),
                  if (allowCustom) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: dpadTextField(
                            TextField(
                              controller: custom,
                              autofocus: options.isEmpty,
                              maxLength: SmartCollectionCaps.maxValueLength,
                              decoration: InputDecoration(
                                hintText: l10n.smartCustomValueHint,
                                counterText: '',
                              ),
                              onSubmitted: (v) =>
                                  setLocal(() => _addCustom(picked, custom, v)),
                            ),
                            controller: custom,
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.add,
                          icon: const Icon(Icons.add_rounded),
                          onPressed: () => setLocal(
                            () => _addCustom(picked, custom, custom.text),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: picked.isEmpty
                  ? null
                  : () => Navigator.pop(
                      ctx,
                      SmartRule(kind: kind, values: picked.toList()),
                    ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
              ),
              child: Text(l10n.add),
            ),
          ],
        ),
      ),
    ).whenComplete(custom.dispose);
  }

  /// Adds a custom value unless a case-variant is already picked
  /// (`Action` + `action` must not eat two cap slots).
  void _addCustom(
    Set<String> picked,
    TextEditingController custom,
    String raw,
  ) {
    final t = raw.trim();
    if (t.isEmpty) return;
    if (picked.length >= SmartCollectionCaps.maxValuesPerRule) return;
    if (picked.any((v) => v.toLowerCase() == t.toLowerCase())) {
      custom.clear();
      return;
    }
    picked.add(t);
    custom.clear();
  }

  Future<SmartRule?> _pickRange(SmartRuleKind kind) {
    final l10n = context.l10n;
    final minC = TextEditingController();
    final maxC = TextEditingController();
    String? error;
    return showDialog<SmartRule>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(_ruleLabel(kind), style: AppText.title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (kind == SmartRuleKind.year) ...[
                Text(l10n.smartYearUnknownNote, style: AppText.caption),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: dpadTextField(
                      TextField(
                      controller: minC,
                      autofocus: true,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      decoration: InputDecoration(labelText: l10n.smartMin),
                      ),
                      controller: minC,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: dpadTextField(
                      TextField(
                      controller: maxC,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      decoration: InputDecoration(labelText: l10n.smartMax),
                      ),
                      controller: maxC,
                    ),
                  ),
                ],
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error!,
                  style: AppText.caption.copyWith(color: AppColors.accent),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () {
                final rule = SmartRule(
                  kind: kind,
                  min: double.tryParse(minC.text.trim()),
                  max: double.tryParse(maxC.text.trim()),
                );
                if (rule.validate() != null) {
                  setLocal(() => error = l10n.smartInvalidRange);
                  return;
                }
                Navigator.pop(ctx, rule);
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
              ),
              child: Text(l10n.add),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      minC.dispose();
      maxC.dispose();
    });
  }

  Future<SmartRule?> _pickDays() {
    final l10n = context.l10n;
    final controller = TextEditingController(text: '30');
    String? error;
    return showDialog<SmartRule>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(l10n.smartRuleStaleDays, style: AppText.title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              dpadTextField(
                TextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(labelText: l10n.smartDays),
                ),
                controller: controller,
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error!,
                  style: AppText.caption.copyWith(color: AppColors.accent),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () {
                final rule = SmartRule(
                  kind: SmartRuleKind.staleDays,
                  days: int.tryParse(controller.text.trim()),
                );
                if (rule.validate() != null) {
                  setLocal(() => error = l10n.smartInvalidRange);
                  return;
                }
                Navigator.pop(ctx, rule);
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
              ),
              child: Text(l10n.add),
            ),
          ],
        ),
      ),
    ).whenComplete(controller.dispose);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    SmartCollection? saved;
    try {
      // Judge the library as it is at save time, not as it was
      // when the editor opened; the store merges this one-mode
      // order with previously known keys instead of erasing them.
      _recompute();
      // Unusable keys were already dropped (and counted for the
      // preview note) in _recompute: one long/bidi title id must
      // not make the whole collection unsavable (N1).
      final draft = _draft().copyWith(memberOrder: _memberOrderKeys);
      saved = draft.validate() == null
          ? await widget.store.save(draft)
          : null;
    } catch (_) {
      // Closed box, Hive failure, anything: an honest error, and
      // the editor must never stick in the saving state.
      saved = null;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;
    if (saved == null) {
      setState(() => _error = context.l10n.smartSaveFailed);
      return;
    }
    Navigator.of(context).pop(saved);
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.smartDeleteCollection, style: AppText.title),
        content: Text(l10n.smartDeleteConfirm(existing.name)),
        actions: [
          // Safe choice takes initial focus on TV.
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    var deleted = false;
    try {
      deleted = await widget.store.delete(existing.id);
    } catch (_) {
      deleted = false;
    }
    if (!mounted) return;
    if (!deleted) {
      // A delete that did not happen is an error, not a success
      // pop (N3): closed box / unreadable payload / unknown id.
      setState(() => _error = context.l10n.smartSaveFailed);
      return;
    }
    Navigator.of(context).pop(existing);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final preview = _preview;
    final shownTitles = preview.matched.take(50).toList();
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(
          widget.existing == null
              ? l10n.newSmartCollection
              : l10n.editSmartCollection,
          style: AppText.title,
        ),
        actions: [
          if (widget.existing != null)
            IconButton(
              tooltip: l10n.smartDeleteCollection,
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _delete,
            ),
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(l10n.save),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            dpadTextField(
              TextField(
                controller: _name,
              autofocus: true,
              maxLength: SmartCollectionCaps.maxNameLength,
              style: AppText.body.copyWith(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: l10n.smartCollectionNameHint,
                counterText: '',
              ),
                // The name does not affect the rules: no preview
                // recompute per keystroke, just clear a stale error.
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
              controller: _name,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.smartLocalOnlyNote,
              style: AppText.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(l10n.smartMatchAll),
                  selected: _operator == SmartOperator.all,
                  onSelected: (_) {
                    _operator = SmartOperator.all;
                    _changed();
                  },
                ),
                ChoiceChip(
                  label: Text(l10n.smartMatchAny),
                  selected: _operator == SmartOperator.any,
                  onSelected: (_) {
                    _operator = SmartOperator.any;
                    _changed();
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_rules.isEmpty)
              Text(
                l10n.smartNoRules,
                style: AppText.body.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            for (var i = 0; i < _rules.length; i++)
              Card(
                color: AppColors.surface,
                child: ListTile(
                  title: Text(
                    _ruleSummary(_rules[i]),
                    style: AppText.body.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  trailing: IconButton(
                    focusNode: _ruleDeleteFocus[i],
                    tooltip: l10n.smartRemoveRule,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _rules.removeAt(i);
                      _syncRuleFocusNodes();
                      _changed();
                      // Hand D-pad focus to the neighbouring rule's
                      // delete button, or Add rule when none remain.
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted) return;
                        if (_ruleDeleteFocus.isNotEmpty) {
                          _ruleDeleteFocus[i < _ruleDeleteFocus.length
                                  ? i
                                  : _ruleDeleteFocus.length - 1]
                              .requestFocus();
                        } else {
                          _addRuleFocus.requestFocus();
                        }
                      });
                    },
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                focusNode: _addRuleFocus,
                onPressed:
                    _rules.length >=
                        SmartCollectionCaps.maxRulesPerCollection
                    ? null
                    : _addRule,
                icon: const Icon(Icons.add_rounded),
                label: Text(l10n.smartAddRule),
              ),
            ),
            if (_rules.length >= SmartCollectionCaps.maxRulesPerCollection)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  l10n.smartRuleLimit(
                    SmartCollectionCaps.maxRulesPerCollection,
                  ),
                  style: AppText.caption,
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: AppText.body.copyWith(color: AppColors.accent),
              ),
            ],
            const SizedBox(height: 24),
            Text(l10n.smartPreviewTitle, style: AppText.title),
            const SizedBox(height: 8),
            Text(
              l10n.smartPreviewMatched(preview.matched.length),
              style: AppText.body.copyWith(color: AppColors.textPrimary),
            ),
            if (preview.unknownCount > 0)
              Text(
                l10n.smartPreviewUnknown(preview.unknownCount),
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            if (preview.gatedCount > 0)
              Text(
                l10n.smartPreviewGated(preview.gatedCount),
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            if (_memberOrderDropped > 0)
              Text(
                l10n.smartOrderTruncated(_memberOrderDropped),
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            const SizedBox(height: 8),
            if (preview.matched.isEmpty)
              Text(
                preview.unknownCount > 0
                    ? l10n.smartPreviewAllUnknown
                    : l10n.smartPreviewEmpty,
                style: AppText.body.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            for (final entry in shownTitles)
              ListTile(
                dense: true,
                leading: const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.textTertiary,
                ),
                title: Text(
                  entry.item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                onTap: widget.onOpenItem == null
                    ? null
                    : () => widget.onOpenItem!(entry.item),
              ),
            if (preview.matched.length > shownTitles.length)
              Text(
                l10n.smartMoreTitles(
                  preview.matched.length - shownTitles.length,
                ),
                style: AppText.caption,
              ),
          ],
        ),
      ),
    );
  }
}
