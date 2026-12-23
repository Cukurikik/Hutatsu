import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/notify/subscriptions_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// P0 RB4 isi ulang 11: check-now had no deadline, no double-tap
/// guard and no result feedback — a throw or a long sweep left
/// "Checking for new episodes..." as the last word.
class _MemStore extends AnnouncementStore {
  @override
  List<Announcement> all() => const [];
}

class _Profiles extends ViewerProfileStore {
  @override
  bool get isLoadedForCurrentUser => true;
  @override
  ViewerProfile get activeProfile =>
      const ViewerProfile(id: EntityId('adult-1'), name: 'P', isKids: false);
  @override
  ProfileId get dataProfileId => const ProfileId('adult-1');
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('checknow-ui');
    Hive.init(dir.path);
    await SubscriptionStore.init();
    await sl.reset();
    final subs = SubscriptionStore();
    await subs.add(const Subscription(
      sourceId: SourceId('src1'),
      url: WebUrl('https://example.invalid/show'),
      title: 'Show',
    ));
    sl.registerSingleton<AnnouncementStore>(_MemStore());
    sl.registerSingleton<SubscriptionStore>(subs);
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<ViewerProfileStore>(_Profiles());
  });

  tearDown(() async {
    await sl.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> pump(
    WidgetTester tester, {
    required Future<void> Function() check,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SubscriptionsScreen(checkOverride: check, checkTimeout: timeout),
    ));
    await tester.pump();
    expect(find.byTooltip('Check now'), findsOneWidget);
  }

  testWidgets('throw shows honest failure, button re-enabled',
      (tester) async {
    await pump(tester, check: () async => throw StateError('boom'));
    await tester.tap(find.byTooltip('Check now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Failed to load'), findsOneWidget);
    final button = tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip('Check now'),
        matching: find.byType(IconButton),
      ),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets('hang hits deadline and shows honest failure',
      (tester) async {
    await pump(
      tester,
      check: () => Completer<void>().future,
      timeout: const Duration(milliseconds: 100),
    );
    await tester.tap(find.byTooltip('Check now'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Failed to load'), findsOneWidget);
  });

  testWidgets('double tap runs one sweep only', (tester) async {
    var calls = 0;
    final gate = Completer<void>();
    await pump(tester, check: () {
      calls++;
      return gate.future;
    });
    await tester.tap(find.byTooltip('Check now'));
    await tester.pump();
    await tester.tap(find.byTooltip('Check now'));
    await tester.pump();
    expect(calls, 1);
    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Failed to load'), findsNothing);
  });
}
