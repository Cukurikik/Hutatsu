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
/// preview, save, delete — is reachable with a D-pad alone, and
/// Back leaves without saving. The preview is computed by the same
/// evaluator the saved tab uses, recomputed on each edit (never in
/// build), and unknown/gated counts are shown, not hidden.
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

  @override
  State<SmartCollectionEditor> createState() => _SmartCollectionEditorState();
}

/// Wraps a single-line text field so D-pad up/down leaves the field
/// (focus traversal) instead of being swallowed as cursor movement —
/// on TV there is no other way out of the name field.
Widget dpadTextField(Widget child) {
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
  late final SmartFactsBuilder _facts =
      widget.factsBuilder ?? SmartFactsBuilder.fromStores();
  late SmartEvaluation<MyListEntry> _preview;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _recompute();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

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
    _preview = _facts.evaluate(_draft(), widget.entries);
  }

  void _changed() {
    setState(() {
      _error = null;
      _recompute();
    });
  }

  List<String> get _genreSuggestions {
    final seen = <String, String>{};
    for (final e in widget.entries) {
      for (final g in e.item.genres) {
        final t = g.trim();
        if (t.isNotEmpty) seen.putIfAbsent(t.toLowerCase(), () => t);
      }
    }
    return seen.values.toList()..sort();
  }

  List<String> _valueSuggestions(SmartRuleKind kind) {
    final values = <String>{};
    for (final e in widget.entries) {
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
              for (final k in SmartRuleKind.values)
                ListTile(
                  title: Text(_ruleLabel(k)),
                  onTap: () => Navigator.pop(ctx, k),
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
                      for (final option in {...options, ...picked})
                        FilterChip(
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
                          child: TextField(
                            controller: custom,
                            maxLength: SmartCollectionCaps.maxValueLength,
                            decoration: InputDecoration(
                              hintText: l10n.smartCustomValueHint,
                              counterText: '',
                            ),
                            onSubmitted: (v) => setLocal(() {
                              final t = v.trim();
                              if (t.isNotEmpty &&
                                  picked.length <
                                      SmartCollectionCaps.maxValuesPerRule) {
                                picked.add(t);
                                custom.clear();
                              }
                            }),
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.add,
                          icon: const Icon(Icons.add_rounded),
                          onPressed: () => setLocal(() {
                            final t = custom.text.trim();
                            if (t.isNotEmpty &&
                                picked.length <
                                    SmartCollectionCaps.maxValuesPerRule) {
                              picked.add(t);
                              custom.clear();
                            }
                          }),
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
                    child: TextField(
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
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: maxC,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      decoration: InputDecoration(labelText: l10n.smartMax),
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
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(labelText: l10n.smartDays),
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
    final draft = _draft().copyWith(
      memberOrder: [
        for (final e in _preview.matched) SmartFactsBuilder.keyOf(e),
      ],
    );
    final saved = draft.validate() == null
        ? await widget.store.save(draft)
        : null;
    if (!mounted) return;
    setState(() => _saving = false);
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
    await widget.store.delete(existing.id);
    if (!mounted) return;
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
              autofocus: widget.existing == null,
              maxLength: SmartCollectionCaps.maxNameLength,
              style: AppText.body.copyWith(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: l10n.smartCollectionNameHint,
                counterText: '',
              ),
                onChanged: (_) => _changed(),
              ),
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
                    tooltip: l10n.smartRemoveRule,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _rules.removeAt(i);
                      _changed();
                    },
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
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
