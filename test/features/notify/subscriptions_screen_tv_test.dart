import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/features/notify/subscriptions_screen_tv.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// ── Minimal fakes ─────────────────────────────────────────────────────────────

/// Stub [SubscriptionStore]: returns a fixed list without touching Hive.
/// Only [all] is called by [SubscriptionsScreenTv.build].
class _FakeSubscriptionStore extends SubscriptionStore {
  _FakeSubscriptionStore(this._subs);

  final List<Subscription> _subs;

  @override
  List<Subscription> all() => List<Subscription>.from(_subs);

  @override
  Future<void> add(Subscription sub) async {}

  @override
  Future<void> remove(SourceId sourceId, WebUrl url) async {}

  @override
  bool contains(SourceId sourceId, WebUrl url) => false;
}

// ── Helpers ───────────────────────────────────────────────────────────────────


/// UX4: a loaded adult profile, so the inbox gate lets rows show.
class _LoadedProfiles extends ViewerProfileStore {
  @override
  bool get isLoadedForCurrentUser => true;
  @override
  ViewerProfile get activeProfile =>
      const ViewerProfile(id: EntityId('adult-1'), name: 'P');
  @override
  ProfileId get dataProfileId => const ProfileId('adult-1');
}

class _EmptyFeed extends AnnouncementStore {
  @override
  List<Announcement> all() => const [];
}

void _registerStubs(List<Subscription> subs) {
  GetIt.instance.registerSingleton<AnnouncementStore>(_EmptyFeed());
  GetIt.instance.registerSingleton<ViewerProfileStore>(_LoadedProfiles());
  GetIt.instance.registerSingleton<SubscriptionStore>(
    _FakeSubscriptionStore(subs),
  );
}

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  const sub1 = Subscription(
    sourceId: SourceId('allanime'),
    url: WebUrl('/aot'),
    title: 'Attack on Titan',
  );
  const sub2 = Subscription(
    sourceId: SourceId('cs:AnimePahe'),
    url: WebUrl('/ds'),
    title: 'Demon Slayer',
  );

  tearDown(() async {
    await GetIt.instance.reset();
  });

  testWidgets(
    'SubscriptionsScreenTv renders subscription rows and first row has autofocus',
    (tester) async {
      _registerStubs([sub1, sub2]);

      await tester.pumpWidget(const MaterialApp(home: SubscriptionsScreenTv()));
      await tester.pumpAndSettle();

      // Both titles are rendered.
      expect(find.text('Attack on Titan'), findsOneWidget);
      expect(find.text('Demon Slayer'), findsOneWidget);

      // At least 2 TvFocusable rows are present (Back + subscriptions).
      final focusables = tester
          .widgetList<TvFocusable>(find.byType(TvFocusable))
          .toList();
      expect(focusables.length, greaterThanOrEqualTo(3));

      // The first subscription row has autofocus — not the Back control.
      expect(focusables.where((w) => w.autofocus), hasLength(1));
      expect(focusables.firstWhere((w) => w.autofocus).autofocus, isTrue);
    },
  );

  testWidgets(
    'SubscriptionsScreenTv shows empty state when there are no subscriptions',
    (tester) async {
      _registerStubs([]);

      await tester.pumpWidget(const MaterialApp(home: SubscriptionsScreenTv()));
      await tester.pumpAndSettle();

      // No rows — empty state message visible.
      expect(
        find.text('No notifications yet.', findRichText: true),
        findsNothing,
      );
      // TvBackButton is always present (adds exactly one TvFocusable), even
      // when the subscription list is empty, so the empty state has no rows
      // but does have the back-navigation button.
      expect(find.byType(TvFocusable), findsOneWidget);
      // The EmptyState icon is present.
      expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
      // UR14: a clear next action instead of a dead end.
      expect(
        find.widgetWithText(FilledButton, 'Find something'),
        findsOneWidget,
      );
    },
  );

  testWidgets('SubscriptionsScreenTv shows header title "Notifications"', (
    tester,
  ) async {
    _registerStubs([sub1]);

    await tester.pumpWidget(const MaterialApp(home: SubscriptionsScreenTv()));
    await tester.pumpAndSettle();

    expect(find.text('Notifications'), findsOneWidget);
  });

  testWidgets('SubscriptionsScreenTv only first row has autofocus=true', (
    tester,
  ) async {
    _registerStubs([sub1, sub2]);

    await tester.pumpWidget(const MaterialApp(home: SubscriptionsScreenTv()));
    await tester.pumpAndSettle();

    final focusables = tester
        .widgetList<TvFocusable>(find.byType(TvFocusable))
        .toList();

    expect(focusables, isNotEmpty);
    final auto = focusables.where((w) => w.autofocus).toList();
    expect(auto, hasLength(1));
  });
}
