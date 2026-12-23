import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/notify/subscriptions_screen_tv.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// RB4 siklus 30: TV inbox writes (mark seen / mark all read) that
/// hang or throw must hit the deadline with an honest error instead
/// of swallowing the OK press forever or staying unhandled. Phone
/// twin was guarded in isi ulang 28.
///
/// RB4 siklus 32 (jarum review31 #1+#4): subscription detail OK
/// ganda pushes once; episode-alert open holds busy across the
/// open (its future is the detail route's lifetime, so no
/// deadline) and a throw surfaces honestly.
class _OneRow extends AnnouncementStore {
  @override
  List<Announcement> all() => const [
    Announcement(id: EntityId('one'), title: 'First news', body: 'body'),
  ];
}

class _NoSubs extends SubscriptionStore {
  @override
  List<Subscription> all() => const [];
}

class _Rows extends AnnouncementStore {
  _Rows(this.items);
  final List<Announcement> items;
  @override
  List<Announcement> all() => items;
}

class _Subs extends SubscriptionStore {
  _Subs(this.items);
  final List<Subscription> items;
  @override
  List<Subscription> all() => items;
}

class _LoadedProfiles extends ViewerProfileStore {
  @override
  bool get isLoadedForCurrentUser => true;
  @override
  ViewerProfile get activeProfile =>
      const ViewerProfile(id: EntityId('adult-1'), name: 'P');
  @override
  ProfileId get dataProfileId => const ProfileId('adult-1');
}

void main() {
  tearDown(() async {
    await GetIt.instance.reset();
  });

  Future<void> pump(
    WidgetTester tester, {
    Future<void> Function(Future<void> Function() write)? override,
    List<Announcement>? announcements,
    List<Subscription>? subs,
    Future<void> Function(String payload)? openShow,
    Route<dynamic>? Function(RouteSettings settings)? onGenerateRoute,
  }) async {
    GetIt.instance.registerSingleton<AnnouncementStore>(
      announcements == null ? _OneRow() : _Rows(announcements),
    );
    GetIt.instance.registerSingleton<SubscriptionStore>(
      subs == null ? _NoSubs() : _Subs(subs),
    );
    GetIt.instance.registerSingleton<ViewerProfileStore>(_LoadedProfiles());
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        onGenerateRoute: onGenerateRoute,
        home: SubscriptionsScreenTv(
          actionTimeout: const Duration(milliseconds: 100),
          writeOverride: override,
          openShowOverride: openShow,
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('mark-seen hang hits deadline: honest error, row stays, '
      'no unhandled error', (tester) async {
    await pump(tester, override: (_) => Completer<void>().future);
    await tester.tap(find.text('First news'));
    await tester.pump();
    expect(find.text('Something went wrong'), findsNothing);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('First news'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mark-all throw: honest error, no unhandled error', (
    tester,
  ) async {
    await pump(
      tester,
      override: (_) async => throw StateError('store down'),
    );
    await tester.tap(find.text('Mark all as read'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('busy guard: repeat OK while write hangs runs it once', (
    tester,
  ) async {
    var calls = 0;
    await pump(
      tester,
      override: (_) {
        calls++;
        return Completer<void>().future;
      },
    );
    await tester.tap(find.text('First news'));
    await tester.pump();
    await tester.tap(find.text('First news'));
    await tester.pump();
    expect(calls, 1);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
  });

  testWidgets('detail busy guard: repeat OK on a subscription row '
      'pushes detail once', (tester) async {
    var pushes = 0;
    await pump(
      tester,
      announcements: const [],
      subs: const [
        Subscription(
          sourceId: SourceId('src'),
          url: WebUrl('https://example.com/show'),
          title: 'My Show',
        ),
      ],
      onGenerateRoute: (settings) {
        pushes++;
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const Scaffold(body: Text('Detail page')),
        );
      },
    );
    await tester.tap(find.text('My Show'));
    await tester.pump();
    await tester.tap(find.text('My Show'), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(pushes, 1);
    expect(find.text('Detail page'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('episode open holds busy: repeat OK while the show is '
      'open runs mark-seen and open once', (tester) async {
    var writes = 0;
    var opens = 0;
    await pump(
      tester,
      announcements: const [
        Announcement(
          id: EntityId('ep1'),
          title: 'New episode',
          body: 'body',
          type: 'episode',
          sourceId: SourceId('src'),
          showUrl: ShowUrl('https://example.com/show'),
        ),
      ],
      override: (_) async {
        writes++;
      },
      openShow: (_) {
        opens++;
        return Completer<void>().future;
      },
    );
    await tester.tap(find.text('New episode'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('New episode'));
    await tester.pump();
    expect(writes, 1);
    expect(opens, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('episode open throw: honest error, no unhandled error', (
    tester,
  ) async {
    await pump(
      tester,
      announcements: const [
        Announcement(
          id: EntityId('ep1'),
          title: 'New episode',
          body: 'body',
          type: 'episode',
          sourceId: SourceId('src'),
          showUrl: ShowUrl('https://example.com/show'),
        ),
      ],
      override: (_) async {},
      openShow: (_) async => throw StateError('router down'),
    );
    await tester.tap(find.text('New episode'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('New episode'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
