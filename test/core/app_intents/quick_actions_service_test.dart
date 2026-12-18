import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_intents/app_intent_link.dart';
import 'package:hutatsu/core/app_intents/quick_actions_service.dart';
import 'package:quick_actions/quick_actions.dart';

final class FakeAdapter implements QuickActionsAdapter {
  void Function(String type)? handler;
  List<ShortcutItem>? published;
  int clears = 0;
  int sets = 0;
  bool failNext = false;

  @override
  Future<void> initialize(void Function(String type) onAction) async {
    handler = onAction;
  }

  @override
  Future<void> setShortcutItems(List<ShortcutItem> items) async {
    if (failNext) {
      failNext = false;
      throw StateError('plugin');
    }
    sets++;
    published = items;
  }

  @override
  Future<void> clearShortcutItems() async {
    clears++;
    published = null;
  }
}

void main() {
  var gate = const QuickActionsGate(
    supported: true,
    identityLoaded: true,
    isKids: false,
    incognito: false,
  );
  var labels = const QuickActionsLabels(
    continueWatching: 'Continue Watching',
    search: 'Search',
  );
  late FakeAdapter adapter;
  late List<AppIntentLink> intents;
  late QuickActionsService service;

  setUp(() {
    gate = const QuickActionsGate(
      supported: true,
      identityLoaded: true,
      isKids: false,
      incognito: false,
    );
    labels = const QuickActionsLabels(
      continueWatching: 'Continue Watching',
      search: 'Search',
    );
    adapter = FakeAdapter();
    intents = [];
    service = QuickActionsService(
      gate: () => gate,
      labels: () => labels,
      onIntent: intents.add,
      adapter: adapter,
    );
  });

  test('publishes only the two generic allowlisted shortcuts', () async {
    await service.sync();
    expect(adapter.published, hasLength(2));
    expect(
      adapter.published!.map((item) => item.type),
      ['hutatsu.continue', 'hutatsu.search'],
    );
    expect(
      adapter.published!.map((item) => item.localizedTitle),
      ['Continue Watching', 'Search'],
    );
    expect(adapter.published!.every((item) => item.icon == null), isTrue);
  });

  test('unchanged set is not republished; label change is', () async {
    await service.sync();
    await service.sync();
    expect(adapter.sets, 1);
    labels = const QuickActionsLabels(
      continueWatching: 'Lanjut Menonton',
      search: 'Cari',
    );
    await service.sync();
    expect(adapter.sets, 2);
    expect(adapter.published!.first.localizedTitle, 'Lanjut Menonton');
  });

  test('kids, incognito, unloaded, unsupported all clear', () async {
    await service.sync();
    for (final blocked in [
      const QuickActionsGate(
        supported: true,
        identityLoaded: true,
        isKids: true,
        incognito: false,
      ),
      const QuickActionsGate(
        supported: true,
        identityLoaded: true,
        isKids: false,
        incognito: true,
      ),
      const QuickActionsGate(
        supported: true,
        identityLoaded: false,
        isKids: false,
        incognito: false,
      ),
      const QuickActionsGate(
        supported: false,
        identityLoaded: true,
        isKids: false,
        incognito: false,
      ),
    ]) {
      gate = blocked;
      await service.sync();
      expect(adapter.published, isNull);
      gate = const QuickActionsGate(
        supported: true,
        identityLoaded: true,
        isKids: false,
        incognito: false,
      );
      await service.sync();
      expect(adapter.published, hasLength(2));
    }
  });

  test('tap maps to allowlisted intents only', () async {
    await service.sync();
    adapter.handler!('hutatsu.continue');
    adapter.handler!('hutatsu.search');
    adapter.handler!('hutatsu.open');
    adapter.handler!('');
    expect(intents, hasLength(2));
    expect(intents[0], isA<ContinueIntentLink>());
    expect(intents[1], isA<SearchIntentLink>());
    expect((intents[1] as SearchIntentLink).query, isNull);
  });

  test('tap is re-gated live after profile switch to kids', () async {
    await service.sync();
    gate = const QuickActionsGate(
      supported: true,
      identityLoaded: true,
      isKids: true,
      incognito: false,
    );
    adapter.handler!('hutatsu.continue');
    expect(intents, isEmpty);
  });

  test('blank or hostile labels publish nothing', () async {
    labels = const QuickActionsLabels(continueWatching: '  ', search: 'Cari');
    await service.sync();
    expect(adapter.published, isNull);
    expect(QuickActionsService.sanitizeTitle('a\nb\u0000c'), 'a b c');
    expect(
      QuickActionsService.sanitizeTitle('x' * 100),
      hasLength(QuickActionsService.maxTitleLength),
    );
  });

  test('plugin failure is swallowed and retried next sync', () async {
    adapter.failNext = true;
    await service.sync();
    expect(adapter.published, isNull);
    await service.sync();
    expect(adapter.published, hasLength(2));
  });

  test('clearAndSync drops previous identity set first', () async {
    await service.sync();
    final clearsBefore = adapter.clears;
    await service.clearAndSync();
    expect(adapter.clears, clearsBefore + 1);
    expect(adapter.published, hasLength(2));
  });
}
