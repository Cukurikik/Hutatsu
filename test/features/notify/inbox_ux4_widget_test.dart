import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/features/notify/subscriptions_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// UX4 inbox screen: opening does not mark read, per-item and
/// mark-all do, and gated rows never render.
class _MemStore extends AnnouncementStore {
  final Map<String, Map> items = {};

  @override
  List<Announcement> all() => [
    for (final r in items.values) Announcement.fromMap(r),
  ];

  @override
  Future<void> markSeen(EntityId id, {String? profileId}) async {
    final raw = items[id];
    if (raw != null) items[id] = {...raw, 'seen': true};
  }

  @override
  Future<void> markSeenIds(Iterable<EntityId> ids,
      {String? profileId}) async {
    for (final id in ids) {
      await markSeen(id, profileId: profileId);
    }
  }

  @override
  Future<Map?> remove(EntityId id) async => items.remove(id);

  @override
  Future<void> putBack(Map raw) async {
    items[raw['id'].toString()] = raw;
  }
}

class _Profiles extends ViewerProfileStore {
  _Profiles({required this.kids, required this.profileId});

  final bool kids;
  final String profileId;

  @override
  bool get isLoadedForCurrentUser => true;

  @override
  ViewerProfile get activeProfile =>
      ViewerProfile(id: EntityId(profileId), name: 'P', isKids: kids);

  @override
  ProfileId get dataProfileId => ProfileId(profileId);
}

Map _row(String id, String title, String type, {String? profileId}) => {
  'id': id,
  'title': title,
  'body': type == 'download' ? 'done|Episode 3' : 'body $id',
  'type': type,
  'profileId': ?profileId,
  'seen': false,
};

void main() {
  late Directory dir;
  late _MemStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('inbox-ui');
    Hive.init(dir.path);
    await SubscriptionStore.init();
    await sl.reset();
    store = _MemStore();
    store.items['ep'] = _row('ep', 'Episode Show', 'episode',
        profileId: 'adult-1');
    store.items['dl'] = _row('dl', 'Download Show', 'download',
        profileId: 'adult-1');
    store.items['other'] = _row('other', 'Other Profile Show', 'episode',
        profileId: 'adult-2');
    store.items['news'] = _row('news', 'News', 'info');
    sl.registerSingleton<AnnouncementStore>(store);
    sl.registerSingleton<SubscriptionStore>(SubscriptionStore());
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<ViewerProfileStore>(
      _Profiles(kids: false, profileId: 'adult-1'),
    );
  });

  tearDown(() async {
    await sl.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SubscriptionsScreen(),
      ),
    );
    await tester.pump();
  }

  testWidgets('shows own rows, hides other profile, opening marks nothing',
      (tester) async {
    await pump(tester);
    expect(find.text('Episode Show'), findsOneWidget);
    expect(find.text('Download Show'), findsOneWidget);
    expect(find.text('Download finished · Episode 3'), findsOneWidget);
    expect(find.text('News'), findsOneWidget);
    expect(find.text('Other Profile Show'), findsNothing);
    expect(store.items.values.every((r) => r['seen'] == false), isTrue);
    expect(find.byTooltip('Mark read'), findsNWidgets(3));
  });

  testWidgets('per-item mark read and mark all read touch visible only',
      (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Mark read').first);
    await tester.pump();
    expect(
      store.items.values.where((r) => r['seen'] == true),
      hasLength(1),
    );
    await tester.tap(find.byTooltip('Mark all as read'));
    await tester.pump();
    expect(store.items['ep']!['seen'], isTrue);
    expect(store.items['dl']!['seen'], isTrue);
    expect(store.items['news']!['seen'], isTrue);
    expect(
      store.items['other']!['seen'],
      isFalse,
      reason: 'hidden row must not be read on another profile behalf',
    );
    expect(find.byTooltip('Mark all as read'), findsNothing);
  });

  testWidgets('kids sees announcements only', (tester) async {
    await sl.unregister<ViewerProfileStore>();
    sl.registerSingleton<ViewerProfileStore>(
      _Profiles(kids: true, profileId: 'kid-1'),
    );
    await pump(tester);
    expect(find.text('News'), findsOneWidget);
    expect(find.text('Episode Show'), findsNothing);
    expect(find.text('Download Show'), findsNothing);
  });
}
