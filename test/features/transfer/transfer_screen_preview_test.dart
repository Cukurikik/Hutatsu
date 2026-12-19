import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/features/transfer/transfer_screen.dart';
import 'package:hutatsu/features/transfer/transfer_session.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Widget _app(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: child,
);

void _bigSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _settleUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _profiles = [
  {'id': 'default', 'name': 'Home'},
  {'id': 'prof-b', 'name': 'Bee'},
];

void main() {
  late Directory hiveDir;
  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp();
    Hive.init(hiveDir.path);
  });
  tearDownAll(() async {
    // Boxes were opened from widget-test fake-async zones;
    // deleteFromDisk/Hive.close can wait forever on their write
    // locks, so just remove the temp directory (Linux unlinks
    // open files; the test isolate exits right after).
    if (hiveDir.existsSync()) await hiveDir.delete(recursive: true);
  });

  testWidgets(
    'M-B/M-D/H-B preview: id shown, plan cached, double taps safe, '
    'commit cannot be cancelled',
    (tester) async {
    _bigSurface(tester);
      final commitGate = Completer<void>();
      late final TransferHost host;
      await tester.runAsync(() async {
        await Hive.openBox<Map>('my_list');
        await Hive.openBox<Map>('watch_history');
        await Hive.openBox<Map>('read_history');
        await Hive.openBox<Map>('read_positions');
        await Hive.openBox('list_status');
        await Hive.openBox('viewer_profiles');
        host = await TransferHost.start();
      });
      List<int> payload(String id) => utf8.encode(
        jsonEncode(
          buildTransferPayload(
            snapshot: const TransferSnapshot(
              profile: {'id': 'prof-b', 'name': 'Bee'},
              myList: [
                {'sourceId': 's', 'id': '1', 'title': 'Sender Row'},
              ],
            ),
            transferId: id,
            createdAtMs: 1,
          ),
        ),
      );
      addTearDown(host.cancel);
      var hostDone = false;
      final hostFuture = host.run(
        direction: TransferDirection.exportToGuest,
        deviceName: 'TV',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: payload,
        decidePreview: (p, planFor) async => null,
        commit: (plan) async => true,
        currentSnapshot: (target) => const TransferSnapshot(
          profile: {'id': 'default', 'name': 'Home'},
        ),
      );
      unawaited(hostFuture.then((_) => hostDone = true));
      await tester.pumpWidget(
        _app(
          TransferScreen(
            isTvOverride: false,
            debugProfiles: _profiles,
            debugScanner: () async => host.qr.encode(),
            debugCommitGate: () => commitGate.future,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transfer-receive-from-device')));
      // Real socket IO needs real time, not the fake test clock.
      await _settleUntil(tester, find.byKey(const Key('transfer-sas-match')));
      expect(find.byKey(const Key('transfer-sas-match')), findsOneWidget);
      // Double tap must not throw StateError on the completer:
      // invoke the button handler twice synchronously, before any
      // frame can replace the SAS view.
      final sasButton = tester.widget<TvFocusable>(
        find.byKey(const Key('transfer-sas-match')),
      );
      sasButton.onTap!();
      sasButton.onTap!();
      await _settleUntil(
        tester,
        find.byKey(const Key('transfer-preview-commit')),
      );
      expect(find.byKey(const Key('transfer-preview-commit')), findsOneWidget);
      // H-B: sender profile id is visible in the preview.
      expect(find.textContaining('ID: prof-b'), findsWidgets);
      // Fix 5: both Kids flags are shown in the preview.
      expect(
        find.textContaining('Sender profile is Kids: No'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Target profile is Kids: No'),
        findsOneWidget,
      );
      expect(find.textContaining('1 new items'), findsOneWidget);
      // M-D: time passing alone must not recompute the displayed
      // plan; state changing under it forces a fresh preview at
      // commit time instead of landing the stale numbers.
      await tester.runAsync(
        () => Hive.box<Map>('my_list').put('p:prof-b::s::1', {
          'sourceId': 's',
          'id': '1',
          'title': 'Local Row',
        }),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('1 new items'), findsOneWidget);
      await tester.tap(find.byKey(const Key('transfer-preview-commit')));
      // Fix-3 revalidation: the row landed locally under the
      // preview, so the stale plan must not commit — a fresh
      // preview (0 new, 1 already here) is shown for review.
      await _settleUntil(
        tester,
        find.textContaining('0 new items'),
      );
      expect(find.textContaining('0 new items'), findsOneWidget);
      expect(find.textContaining('1 already here'), findsOneWidget);
      await tester.tap(find.byKey(const Key('transfer-preview-commit')));
      await tester.pump();
      await tester.pump();
      // M-B: committing state is honest and has no cancel.
      expect(find.textContaining('cannot be cancelled'), findsOneWidget);
      expect(find.byKey(const Key('transfer-working-cancel')), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.textContaining('cannot be cancelled'), findsOneWidget);
      commitGate.complete();
      await _settleUntil(tester, find.textContaining('Done.'));
      expect(find.textContaining('Done.'), findsOneWidget);
      // The revalidated existing-wins plan landed: the local row
      // that appeared under the first preview is preserved, not
      // overwritten by the stale displayed plan.
      expect(
        Hive.box<Map>('my_list').get('p:prof-b::s::1')?['title'],
        'Local Row',
      );
      expect(Hive.box<Map>('my_list').get('s::1'), isNull);
      for (var i = 0; i < 100 && !hostDone; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(hostDone, isTrue);
    },
  );
}
