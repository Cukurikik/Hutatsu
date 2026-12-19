import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/parental/parental_admin_gate.dart';
import 'package:hutatsu/core/parental/parental_controls.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/settings/parental_controls_screen.dart';

const _adult = ViewerProfile(id: EntityId('adult-1'), name: 'Parent');
const _kid = ViewerProfile(
  id: EntityId('kid-1'),
  name: 'Kid',
  isKids: true,
);

class _FakeProfiles extends ViewerProfileStore {
  _FakeProfiles({required this.actor, this.loaded = true, this.guest = false});

  final ViewerProfile actor;
  final bool loaded;
  final bool guest;

  @override
  List<ViewerProfile> get profiles => const [_adult, _kid];

  @override
  ViewerProfile get activeProfile => actor;

  @override
  bool get isLoadedForCurrentUser => loaded;

  @override
  ProfileId get dataProfileId =>
      guest ? const ProfileId('__device_guest__') : ProfileId(actor.id.value);
}

void main() {
  group('parental admin gate', () {
    ParentalAdminBlock? block({
      bool loaded = true,
      bool kids = false,
      bool incognito = false,
      String data = 'adult-1',
      String target = 'kid-1',
    }) => parentalAdminBlock(
      identityLoaded: loaded,
      actorIsKids: kids,
      incognito: incognito,
      dataProfileId: data,
      targetProfileId: target,
    );

    test('loaded adult may edit a valid target', () {
      expect(block(), isNull);
    });

    test('kids, incognito, unloaded, guest, bad target all lock', () {
      expect(block(kids: true), ParentalAdminBlock.kidsActor);
      expect(block(incognito: true), ParentalAdminBlock.incognito);
      expect(block(loaded: false), ParentalAdminBlock.identityNotLoaded);
      expect(
        block(data: '__device_guest__'),
        ParentalAdminBlock.guestBucket,
      );
      expect(block(target: 'bad:id'), ParentalAdminBlock.invalidTarget);
      expect(block(target: '__device_guest__'),
          ParentalAdminBlock.invalidTarget);
    });
  });

  group('policy copyWith', () {
    test('edits preserve whitelist; explicit null clears caps', () {
      const policy = ParentalPolicy(
        enabled: true,
        dailyLimitMinutes: 60,
        windowStartMinute: 420,
        windowEndMinute: 1200,
        whitelistEnabled: true,
        whitelistTitleIds: {'title-1'},
        maxAgeRating: ParentalAgeRating.seven,
      );
      final edited = policy.copyWith(blockDownloads: true);
      expect(edited.whitelistTitleIds, {'title-1'});
      expect(edited.dailyLimitMinutes, 60);
      final cleared = policy.copyWith(
        dailyLimitMinutes: null,
        windowStartMinute: null,
        windowEndMinute: null,
        maxAgeRating: null,
      );
      expect(cleared.dailyLimitMinutes, isNull);
      expect(cleared.windowStartMinute, isNull);
      expect(cleared.maxAgeRating, isNull);
      expect(cleared.enabled, isTrue);
    });
  });

  group('settings screen', () {
    late Directory dir;
    late ParentalControlsStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('parental_ui_test');
      Hive.init(dir.path);
      await ParentalControlsStore.init();
      store = ParentalControlsStore();
      IncognitoMode.notifier.value = false;
    });

    tearDown(() async {
      IncognitoMode.notifier.value = false;
      await Hive.close();
      await dir.delete(recursive: true);
    });

    Widget screen(_FakeProfiles profiles) => MaterialApp(
      home: ParentalControlsScreen(store: store, profileStore: profiles),
    );

    testWidgets('kids actor sees locked surface, no switches', (
      tester,
    ) async {
      await tester.pumpWidget(screen(_FakeProfiles(actor: _kid)));
      await tester.pump();
      expect(find.textContaining('Only a loaded adult profile'),
          findsOneWidget);
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('incognito and unloaded identity lock the surface', (
      tester,
    ) async {
      IncognitoMode.notifier.value = true;
      await tester.pumpWidget(screen(_FakeProfiles(actor: _adult)));
      await tester.pump();
      expect(find.byType(Switch), findsNothing);

      IncognitoMode.notifier.value = false;
      await tester.pumpWidget(
        screen(_FakeProfiles(actor: _adult, loaded: false)),
      );
      await tester.pump();
      expect(find.byType(Switch), findsNothing);

      await tester.pumpWidget(
        screen(_FakeProfiles(actor: _adult, guest: true)),
      );
      await tester.pump();
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('adult toggles the kids profile policy on and off', (
      tester,
    ) async {
      await tester.pumpWidget(screen(_FakeProfiles(actor: _adult)));
      await tester.pump();
      // Default target is the Kids profile; default policy is off.
      expect(store.policyFor('kid-1').enabled, isFalse);
      expect(find.text('Kid'), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.byType(Switch).first);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      expect(store.policyFor('kid-1').enabled, isTrue);

      await tester.runAsync(() async {
        await tester.tap(find.byType(Switch).first);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      expect(store.policyFor('kid-1').enabled, isFalse);
    });

    testWidgets('installed PIN locks edits until verified', (tester) async {
      await tester.runAsync(() async {
        await store.savePolicy(
          'kid-1',
          const ParentalPolicy(enabled: true, dailyLimitMinutes: 45),
        );
        await store.savePin(
          'kid-1',
          await ParentalPinVerifier.create('1234'),
        );
      });
      await tester.pumpWidget(screen(_FakeProfiles(actor: _adult)));
      await tester.pump();
      expect(find.textContaining('parent PIN protects'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
      // Stored values are not shown behind the PIN.
      expect(find.textContaining('45'), findsNothing);

      // Wrong PIN stays locked. Tap inside runAsync: PBKDF2 verify
      // (real isolate) + Hive persist must run on the real clock;
      // pumps afterwards flush the fake-zone continuations.
      await tester.tap(find.text('Enter parent PIN'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '9999');
      await tester.runAsync(() async {
        await tester.tap(find.text('Unlock'));
        await Future<void>.delayed(const Duration(seconds: 2));
      });
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.text('Wrong PIN, try again').evaluate().isNotEmpty) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
      }
      expect(store.pinFor('kid-1')?.attempts, 1);
      expect(find.byType(Switch), findsNothing);
      await tester.pump(const Duration(seconds: 5));

      // Correct PIN unlocks and shows the stored value as-is.
      await tester.tap(find.text('Enter parent PIN'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1234');
      await tester.runAsync(() async {
        await tester.tap(find.text('Unlock'));
        await Future<void>.delayed(const Duration(seconds: 2));
      });
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.byType(Switch).evaluate().isNotEmpty) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
      }
      expect(find.byType(Switch), findsWidgets);
      expect(find.textContaining('45 minutes per day'), findsOneWidget);
      // Flush snackbar timer + Hive writes so tearDown can close.
      await tester.pump(const Duration(seconds: 5));
      await tester.runAsync(() async {
        await Hive.box(ParentalControlsStore.boxName).flush();
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
    });

    testWidgets('edit applies to fresh policy, whitelist not lost', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await store.savePolicy(
          'kid-1',
          const ParentalPolicy(
            enabled: true,
            whitelistEnabled: true,
            whitelistTitleIds: {'title-1'},
          ),
        );
      });
      await tester.pumpWidget(screen(_FakeProfiles(actor: _adult)));
      await tester.pump();
      await tester.ensureVisible(find.byType(Switch).at(2));
      await tester.pump(const Duration(seconds: 5));
      // Whitelist changes behind the open screen (stale snapshot in
      // the widget); toggling downloads must not overwrite it.
      await tester.runAsync(() async {
        await store.savePolicy(
          'kid-1',
          const ParentalPolicy(
            enabled: true,
            whitelistEnabled: true,
            whitelistTitleIds: {'title-1', 'title-2'},
          ),
        );
        // Third switch: enabled, whitelist, block downloads.
        await tester.tap(find.byType(Switch).at(2));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      final policy = store.policyFor('kid-1');
      expect(policy.blockDownloads, isTrue);
      expect(policy.whitelistTitleIds, {'title-1', 'title-2'});
    });

    testWidgets('local report shows counts only, no titles', (tester) async {
      await tester.runAsync(() async {
        await store.savePolicy(
          'kid-1',
          const ParentalPolicy(enabled: true, reportEnabled: true),
        );
        await store.recordReport(
          'kid-1',
          const ParentalDayReport(
            dayKey: '2026-12-19',
            minutesUsed: 42,
            sessions: 2,
            blocked: {ParentalBlock.dailyLimitReached: 3},
          ),
          incognito: false,
        );
      });
      await tester.pumpWidget(screen(_FakeProfiles(actor: _adult)));
      await tester.pump();
      await tester.scrollUntilVisible(find.text('2026-12-19'), 200);
      expect(find.text('2026-12-19'), findsOneWidget);
      expect(find.textContaining('42 minutes per day'), findsOneWidget);
      expect(find.textContaining('daily limit reached ×3'), findsOneWidget);
    });
  });
}
