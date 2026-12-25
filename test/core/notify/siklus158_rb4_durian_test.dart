// Siklus158 durian: openShowFromNotification reads the
// subscription store unguarded, so a store read that throws
// (Hive box not open yet, corrupt row fromMap cannot parse)
// escapes to the live tap callback and Detail never opens,
// even though the sub == null fallback (empty title, Detail
// re-fetches by sourceId+url) already exists in the router.
// A broken lookup must degrade to that fallback, exactly
// like the siklus157 sweep read.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/notify/notification_router.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/global_messenger.dart';

class _BrokenStore extends SubscriptionStore {
  @override
  List<Subscription> all() =>
      throw StateError('subscription box not open');
}

class _FixedStore extends SubscriptionStore {
  @override
  List<Subscription> all() => [
        Subscription(
          sourceId: SourceId('ani:ok'),
          url: WebUrl('https://ok.test/1'),
          title: 'Real Title',
          lastCount: 3,
          mode: ContentMode.manga,
        ),
      ];
}

void main() {
  final captured = <RouteSettings>[];

  setUp(() async {
    captured.clear();
    await sl.reset();
  });

  tearDown(() async {
    await sl.reset();
  });

  Future<void> pumpNav(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        onGenerateRoute: (settings) {
          captured.add(settings);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const SizedBox(),
          );
        },
        home: const SizedBox(),
      ),
    );
    captured.clear();
  }

  testWidgets('a throwing store lookup still opens Detail from the payload',
      (tester) async {
    sl.registerSingleton<SubscriptionStore>(_BrokenStore());
    await pumpNav(tester);

    final opening =
        openShowFromNotification('ani:ok|https://ok.test/1');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(captured.length, 1);
    expect(captured.single.name, AppRoutes.detail);
    final args = captured.single.arguments as DetailRouteArgs;
    expect(args.item.title, '');
    expect(args.item.sourceId, SourceId('ani:ok'));
    expect(args.item.url, WebUrl('https://ok.test/1'));

    rootNavigatorKey.currentState!.pop();
    await opening;
  });

  testWidgets('a valid store lookup is preserved exactly', (tester) async {
    sl.registerSingleton<SubscriptionStore>(_FixedStore());
    await pumpNav(tester);

    final opening =
        openShowFromNotification('ani:ok|https://ok.test/1');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(captured.length, 1);
    final args = captured.single.arguments as DetailRouteArgs;
    expect(args.item.title, 'Real Title');
    expect(args.item.type, ProviderType.manga);

    rootNavigatorKey.currentState!.pop();
    await opening;
  });

  test('a throwing store lookup without a navigator completes', () async {
    sl.registerSingleton<SubscriptionStore>(_BrokenStore());

    await openShowFromNotification('ani:ok|https://ok.test/1');
  });

  testWidgets('a malformed payload opens nothing', (tester) async {
    sl.registerSingleton<SubscriptionStore>(_BrokenStore());
    await pumpNav(tester);

    await openShowFromNotification('no-separator');
    await openShowFromNotification(null);
    await tester.pump();

    expect(captured, isEmpty);
  });
}
