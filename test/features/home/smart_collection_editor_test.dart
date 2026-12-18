import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/collections/smart_collection.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/cubit/my_list_cubit.dart';
import 'package:hutatsu/features/home/smart_collection_editor.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/features/home/smart_collection_facts.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

MyListEntry entry(
  String id,
  String title, {
  List<String> genres = const [],
  WatchStatus? status,
}) => MyListEntry(
  MediaItem(
    id: EntityId(id),
    title: title,
    url: WebUrl('/$id'),
    type: ProviderType.anime,
    sourceId: SourceId('src'),
    genres: genres,
  ),
  status,
);

/// In-memory store: Hive IO inside a widget test's fake-async zone
/// never lands; the real store is covered by its own unit test.
class _FakeStore extends SmartCollectionStore {
  final List<SmartCollection> items = [];
  bool throwOnSave = false;
  bool deleteFails = false;

  @override
  List<SmartCollection> all() => List.unmodifiable(items);

  @override
  bool get hasUnreadablePayload => false;

  @override
  Future<SmartCollection?> save(SmartCollection draft) async {
    if (throwOnSave) throw StateError('box closed');
    if (draft.validate() != null) return null;
    if (items.any(
      (c) => c.id != draft.id &&
          c.name.toLowerCase() == draft.name.trim().toLowerCase(),
    )) {
      return null;
    }
    final saved = SmartCollection(
      id: draft.id.isEmpty ? 'fake-${items.length + 1}' : draft.id,
      name: draft.name.trim(),
      position: draft.position,
      kind: draft.kind,
      operator: draft.operator,
      rules: draft.rules,
      memberOrder: draft.memberOrder,
    );
    items.removeWhere((c) => c.id == saved.id);
    items.add(saved);
    revision.value++;
    return saved;
  }

  @override
  Future<bool> delete(String id) async {
    if (deleteFails) return false;
    final before = items.length;
    items.removeWhere((c) => c.id == id);
    if (items.length == before) return false;
    revision.value++;
    return true;
  }
}

void main() {
  late _FakeStore store;

  setUp(() {
    store = _FakeStore();
  });

  Widget app({SmartCollection? existing, List<MyListEntry>? entries}) {
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SmartCollectionEditor(
        store: store,
        entries:
            entries ??
            [
              entry('1', 'Action One', genres: ['Action']),
              entry('2', 'Drama Two', genres: ['Drama']),
              entry('3', 'Mystery Three'),
            ],
        existing: existing,
        kind: 'anime',
                    factsBuilder: SmartFactsBuilder(adultAllowed: true),
                  ),
                ),
              ),
              child: const Text('Open editor'),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openEditor(WidgetTester tester) async {
    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
  }

  testWidgets('no rules: honest empty preview, local-only note shown', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await openEditor(tester);
    expect(find.textContaining('matches nothing'), findsOneWidget);
    expect(find.textContaining('do not sync'), findsOneWidget);
    expect(find.text('0 titles match'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('add a genre rule: preview counts matched and unknown', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await openEditor(tester);
    await tester.enterText(find.byType(TextField).first, 'Aksi saya');
    await tester.tap(find.text('Add rule'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Genre').last);
    await tester.pumpAndSettle();
    // Suggestions come from the library itself.
    expect(find.text('Action'), findsWidgets);
    await tester.tap(find.widgetWithText(FilterChip, 'Action'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('1 titles match'), findsOneWidget);
    expect(find.textContaining('could not be judged'), findsOneWidget);
    expect(find.text('Action One'), findsOneWidget);
    expect(find.text('Drama Two'), findsNothing);
    // Save lands in the store with the previewed member order.
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved = store.all().single;
    expect(saved.name, 'Aksi saya');
    expect(saved.rules.single.kind, SmartRuleKind.genre);
    expect(saved.memberOrder, ['mk1:3:src:1:1']);
  });

  testWidgets('back without saving changes nothing', (tester) async {
    final existing = await store.save(
      SmartCollection(
        id: '',
        name: 'Before',
        position: 0,
        kind: 'anime',
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
      ),
    );
    final revision = store.revision.value;
    await tester.pumpWidget(app(existing: existing));
    await tester.pumpAndSettle();
    await openEditor(tester);
    await tester.enterText(find.byType(TextField).first, 'Changed');
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(store.all().single.name, 'Before');
    expect(store.revision.value, revision);
  });

  testWidgets('delete asks first, safe choice focused, cancel keeps it', (
    tester,
  ) async {
    final existing = await store.save(
      SmartCollection(
        id: '',
        name: 'Doomed',
        position: 0,
        kind: 'anime',
        rules: const [],
      ),
    );
    await tester.pumpWidget(app(existing: existing));
    await tester.pumpAndSettle();
    await openEditor(tester);
    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.textContaining('only this rule set goes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.all(), hasLength(1));
  });

  testWidgets('D-pad can reach and activate controls', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await openEditor(tester);
    // Name field is autofocused for a new collection; move focus
    // down through the operator chips to Add rule and activate it
    // with the remote's select key alone.
    var opened = false;
    for (var i = 0; i < 12 && !opened; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      opened = find.text('My status').evaluate().isNotEmpty;
    }
    expect(opened, isTrue, reason: 'Add rule dialog opens via D-pad');
    // Back out of the dialog without picking.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('My status'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  bool focusInTextField(WidgetTester tester) {
    final ctx = tester.binding.focusManager.primaryFocus?.context;
    if (ctx == null) return false;
    final w = ctx.widget;
    return (w is Focus && w.debugLabel == 'EditableText') ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  Future<void> openAddRule(WidgetTester tester, String ruleLabel) async {
    await tester.tap(find.text('Add rule'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(ruleLabel),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(ruleLabel).last);
    await tester.pumpAndSettle();
  }

  testWidgets('H1 range dialog: D-pad down leaves the min field',
      (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await openEditor(tester);
    await openAddRule(tester, 'Catalogue score (0-100)');
    expect(focusInTextField(tester), isTrue, reason: 'min autofocused');
    final minField = find.widgetWithText(TextField, 'Min');
    await tester.enterText(minField, '50');
    // Re-focus min, then arrow down must move focus out of the field
    // (to max, then the actions) instead of trapping the remote.
    await tester.tap(minField);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    var guard = 0;
    while (focusInTextField(tester) && guard++ < 4) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(focusInTextField(tester), isFalse,
        reason: 'D-pad escaped the text fields');
    expect(tester.takeException(), isNull);
  });

  testWidgets('H1 stale-days dialog: D-pad down leaves the days field',
      (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await openEditor(tester);
    await openAddRule(tester, 'Untouched for days');
    expect(focusInTextField(tester), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focusInTextField(tester), isFalse);
  });

  testWidgets('H1 genre custom field: D-pad down leaves it', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await openEditor(tester);
    await openAddRule(tester, 'Genre');
    await tester.tap(
      find.widgetWithText(TextField, 'Add your own value'),
    );
    await tester.pumpAndSettle();
    expect(focusInTextField(tester), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    var guard = 0;
    while (focusInTextField(tester) && guard++ < 4) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(focusInTextField(tester), isFalse);
  });

  testWidgets('M9 add-rule dialog starts focused; existing editor too',
      (tester) async {
    final existing = await store.save(
      SmartCollection(
        id: '',
        name: 'Existing',
        position: 0,
        kind: 'anime',
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
      ),
    );
    await tester.pumpWidget(app(existing: existing));
    await tester.pumpAndSettle();
    await openEditor(tester);
    expect(focusInTextField(tester), isTrue,
        reason: 'name field autofocused for existing too');
    await tester.tap(find.text('Add rule'));
    await tester.pumpAndSettle();
    final focusCtx = tester.binding.focusManager.primaryFocus?.context;
    expect(focusCtx, isNotNull);
    expect(focusCtx!.widget, isNot(isA<FocusScope>()),
        reason: 'first rule row takes initial focus');
  });

  testWidgets('M9 deleting a rule moves focus to a neighbour',
      (tester) async {
    final existing = await store.save(
      SmartCollection(
        id: '',
        name: 'Two rules',
        position: 0,
        kind: 'anime',
        rules: [
          SmartRule(kind: SmartRuleKind.genre, values: ['Action']),
          SmartRule(kind: SmartRuleKind.unwatched),
        ],
      ),
    );
    await tester.pumpWidget(app(existing: existing));
    await tester.pumpAndSettle();
    await openEditor(tester);
    final deleteButtons = find.byIcon(Icons.close_rounded);
    expect(deleteButtons, findsNWidgets(2));
    final ctx = tester.element(deleteButtons.first);
    Focus.of(ctx).requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    final focusCtx = tester.binding.focusManager.primaryFocus?.context;
    expect(focusCtx, isNotNull);
    expect(
      focusCtx!.findAncestorWidgetOfExactType<IconButton>() ??
          focusCtx.findAncestorWidgetOfExactType<OutlinedButton>(),
      isNotNull,
      reason: 'focus lands on a visible neighbour, not the scope',
    );
  });

  testWidgets('M8 a throwing save shows an error and unsticks saving',
      (tester) async {
    store.throwOnSave = true;
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await openEditor(tester);
    await tester.enterText(find.byType(TextField).first, 'Boom');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Save is usable again, not stuck disabled.
    store.throwOnSave = false;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.all().single.name, 'Boom');
  });

  testWidgets('L10 custom genre dedupes case-insensitively',
      (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await openEditor(tester);
    await openAddRule(tester, 'Genre');
    final custom = find.widgetWithText(TextField, 'Add your own value');
    await tester.enterText(custom, 'Action');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.enterText(custom, 'action');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final chips = find.byType(FilterChip);
    final selected = tester
        .widgetList<FilterChip>(chips)
        .where((c) => c.selected)
        .length;
    expect(selected, 1);
  });

  testWidgets('N3 a delete that does not happen shows an error, stays open',
      (tester) async {
    final existing = await store.save(
      SmartCollection(
        id: '',
        name: 'Stubborn',
        position: 0,
        kind: 'anime',
        rules: const [],
      ),
    );
    store.deleteFails = true;
    await tester.pumpWidget(app(existing: existing));
    await tester.pumpAndSettle();
    await openEditor(tester);
    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
    expect(store.all(), hasLength(1));
  });

  testWidgets('N1/LOW unusable member key is dropped visibly, save works',
      (tester) async {
    final existing = await store.save(
      SmartCollection(
        id: '',
        name: 'Long ids',
        position: 0,
        kind: 'anime',
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
      ),
    );
    await tester.pumpWidget(
      app(
        existing: existing,
        entries: [
          entry('x' * 600, 'Long One', genres: ['Action']),
          entry('2', 'Normal Two', genres: ['Action']),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await openEditor(tester);
    expect(find.textContaining('remembered order'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.all().single.memberOrder, ['mk1:3:src:1:2']);
  });

  test('N4 history revision key changes when history is written', () {
    final before = SmartFactsBuilder.historyRevisionKey;
    WatchHistory.revision.value++;
    final afterWatch = SmartFactsBuilder.historyRevisionKey;
    expect(afterWatch, isNot(before));
    ReadHistory.revision.value++;
    expect(SmartFactsBuilder.historyRevisionKey, isNot(afterWatch));
  });
}
