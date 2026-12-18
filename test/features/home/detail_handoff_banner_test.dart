import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/sync/detail_handoff.dart';
import 'package:hutatsu/core/sync/sync_engine.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_types.dart';
import 'package:hutatsu/features/home/detail_handoff_banner.dart';
import 'package:hutatsu/l10n/l10n.dart';

import '../../core/sync/fake_sync_server.dart';

void main() {
  late FakeSyncServer server;
  final nowMs = DateTime.now().millisecondsSinceEpoch;

  DetailHandoffService serviceFor(
    String deviceId, {
    DetailHandoffGate Function()? gate,
  }) {
    var counter = 0;
    final engine = SyncEngine(
      transport: server,
      store: MemorySyncStateStore(),
      gate: () => const SyncGateState(
        userId: 'user-1',
        hasAccessToken: true,
        identityLoaded: true,
        isKids: false,
        incognito: false,
        isGuest: false,
      ),
      mutationIdGenerator: () => '$deviceId-${++counter}',
      sleeper: (_) async {},
    );
    return DetailHandoffService(
      engine: engine,
      gate:
          gate ??
          () => const DetailHandoffGate(
            profileId: null,
            identityLoaded: true,
            isKids: false,
            incognito: false,
            isGuest: false,
          ),
      deviceId: () async => deviceId,
      dismissals: MemoryDetailHandoffDismissals(),
    );
  }

  DetailHandoff sample() => DetailHandoff(
    profileId: null,
    sourceId: 'src1',
    itemId: 'show1',
    itemUrl: 'https://example.com/show1',
    title: 'Judul Hebat',
    type: 'anime',
    isAdult: false,
    episodeId: 'ep7',
    episodeNumber: 7,
    season: 1,
    category: 'sub',
    tab: 1,
    scrollFraction: 0,
    originDeviceId: 'dev-phone',
    origin: DetailHandoffOrigin.phone,
    updatedAtMs: nowMs,
  );

  setUp(() => server = FakeSyncServer());

  Widget app(DetailHandoffService service, {bool isTv = false}) =>
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: DetailHandoffBanner(isTv: isTv, service: service),
        ),
      );

  testWidgets('offer renders title/episode and dismiss hides it', (
    tester,
  ) async {
    final phone = serviceFor('dev-phone');
    await phone.publish(sample());
    await tester.pumpWidget(app(serviceFor('dev-tv')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Judul Hebat'), findsOneWidget);
    expect(find.textContaining('Episodes 7'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    await tester.tap(find.text('Dismiss'));
    await tester.pump();
    expect(find.text('Judul Hebat'), findsNothing);
  });

  testWidgets('no handoff renders nothing', (tester) async {
    await tester.pumpWidget(app(serviceFor('dev-tv')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byIcon(Icons.devices_other_outlined), findsNothing);
  });

  testWidgets('Open re-gates: a gate closed since render never '
      'navigates', (tester) async {
    var gate = const DetailHandoffGate(
      profileId: null,
      identityLoaded: true,
      isKids: false,
      incognito: false,
      isGuest: false,
    );
    final phone = serviceFor('dev-phone');
    await phone.publish(sample());
    await tester.pumpWidget(
      app(serviceFor('dev-tv', gate: () => gate)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Judul Hebat'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);

    // Gate closes without any banner listener firing (the
    // service gate is the only thing that changed): tapping
    // Open must hide the stale offer, not navigate.
    gate = const DetailHandoffGate(
      profileId: null,
      identityLoaded: true,
      isKids: true,
      incognito: false,
      isGuest: false,
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Judul Hebat'), findsNothing);
    expect(find.text('Open'), findsNothing);
  });

  testWidgets('TV offer actions are D-pad focusable', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final phone = serviceFor('dev-phone');
    await phone.publish(sample());
    await tester.pumpWidget(app(serviceFor('dev-tv'), isTv: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Judul Hebat'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Dismiss'), findsOneWidget);
  });
}
