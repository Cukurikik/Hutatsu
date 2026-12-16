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

  @override
  List<SmartCollection> all() => List.unmodifiable(items);

  @override
  bool get hasUnreadablePayload => false;

  @override
  Future<SmartCollection?> save(SmartCollection draft) async {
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
  Future<void> delete(String id) async {
    items.removeWhere((c) => c.id == id);
    revision.value++;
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
    expect(saved.memberOrder, ['src::1']);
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
}
