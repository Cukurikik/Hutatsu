import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/logging/app_logger.dart';
import 'package:hutatsu/core/logging/crash_reports.dart';
import 'package:hutatsu/core/support/support_report.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/support/support_screen.dart';

void main() {
  late Directory tmp;
  var owner = 'user1';
  var profile = const ProfileId('default');
  var loaded = true;
  var incognito = false;

  SupportContext context() => SupportContext(
    identityOf: () => SupportIdentity(ownerKey: owner, profileId: profile),
    identityLoaded: () => loaded,
    incognitoOn: () => incognito,
  );

  setUp(() async {
    owner = 'user1';
    profile = const ProfileId('default');
    loaded = true;
    incognito = false;
    tmp = await Directory.systemTemp.createTemp('support-test');
    Hive.init(tmp.path);
    await Hive.openBox(SupportStore.boxName);
  });

  tearDown(() async {
    await Hive.close();
    await tmp.delete(recursive: true);
  });

  group('SupportStore crash consent', () {
    test('default is no consent, for every identity', () {
      final store = SupportStore(context());
      expect(store.crashConsent, isFalse);
      owner = 'user2';
      expect(store.crashConsent, isFalse);
    });

    test('consent is per owner+profile, never inherited', () async {
      final store = SupportStore(context());
      expect(await store.setCrashConsent(true), isTrue);
      expect(store.crashConsent, isTrue);

      owner = 'user2';
      expect(store.crashConsent, isFalse, reason: 'other account, same phone');
      owner = 'user1';
      profile = const ProfileId('kid');
      expect(store.crashConsent, isFalse, reason: 'other profile');
      profile = const ProfileId('default');
      expect(store.crashConsent, isTrue);
    });

    test('incognito blocks granting and hides consent, revoke still lands',
        () async {
      final store = SupportStore(context());
      incognito = true;
      expect(await store.setCrashConsent(true), isFalse);
      incognito = false;
      expect(store.crashConsent, isFalse, reason: 'grant never landed');

      await store.setCrashConsent(true);
      incognito = true;
      expect(store.crashConsent, isFalse, reason: 'paused while incognito');
      expect(await store.setCrashConsent(false), isTrue,
          reason: 'revoking is never harder than granting');
      incognito = false;
      expect(store.crashConsent, isFalse);
    });

    test('identity not loaded fails closed both ways', () async {
      final store = SupportStore(context());
      await store.setCrashConsent(true);
      loaded = false;
      expect(store.crashConsent, isFalse);
      expect(await store.setCrashConsent(true), isFalse);
      expect(await store.setCrashConsent(false), isFalse,
          reason: 'no writing under a half-loaded identity');
      loaded = true;
      expect(store.crashConsent, isTrue, reason: 'nothing was overwritten');
    });
  });

  group('send throttle', () {
    test('one report a minute per identity', () async {
      final store = SupportStore(context());
      final now = DateTime(2026, 12, 20, 4);
      expect(store.cooldownRemaining(now), Duration.zero);
      await store.markSent(now);
      expect(store.cooldownRemaining(now.add(const Duration(seconds: 30))),
          const Duration(seconds: 30));
      expect(store.cooldownRemaining(now.add(const Duration(seconds: 61))),
          Duration.zero);
      owner = 'user2';
      expect(store.cooldownRemaining(now), Duration.zero,
          reason: 'throttle does not leak across accounts');
    });
  });

  group('sanitizeSupportNote', () {
    test('drops links whole and redacts secrets', () {
      final out = sanitizeSupportNote(
        'crashes on https://src.example/watch/my-show?token=abc123 '
        'mail me at a@b.example token=xyz',
      );
      expect(out, isNot(contains('my-show')));
      expect(out, isNot(contains('abc123')));
      expect(out, isNot(contains('a@b.example')));
      expect(out, isNot(contains('xyz')));
      expect(out, contains('<link>'));
    });

    test('caps at the Worker limit', () {
      expect(sanitizeSupportNote('x' * 500).length, 200);
    });
  });

  group('redaction hardening (D12)', () {
    test('URL path and query never survive redact', () {
      final out = AppLogger.redact(
        'GET https://cdn.example/watch/some-title-slug?q=my+search&sig=deadbeef failed',
      );
      expect(out, contains('https://cdn.example/'));
      expect(out, isNot(contains('some-title-slug')));
      expect(out, isNot(contains('my+search')));
      expect(out, isNot(contains('deadbeef')));
    });

    test('access_token and quoted title/query values are stripped', () {
      final out = AppLogger.redact(
        'access_token=sekrit title="My Secret Show" query="hidden words"',
      );
      expect(out, isNot(contains('sekrit')));
      expect(out, isNot(contains('My Secret Show')));
      expect(out, isNot(contains('hidden words')));
    });

    test('scrubSupportLog redacts every line', () {
      final out = scrubSupportLog(
        'ok line\nfetch https://x.example/a/b?token=t1\nmail a@b.example',
      );
      expect(out, contains('ok line'));
      expect(out, isNot(contains('t1')));
      expect(out, isNot(contains('a@b.example')));
    });
  });

  group('CrashReports consent gate', () {
    test('no consent applied means never enabled', () async {
      await CrashReports.disable();
      expect(CrashReports.consented, isFalse);
      expect(CrashReports.enabled, isFalse);
      // Consent without Firebase (tests, no Firebase config) still
      // collects nothing.
      await CrashReports.applyConsent(true);
      expect(CrashReports.consented, isTrue);
      expect(CrashReports.enabled, isFalse);
      await CrashReports.applyConsent(false);
      expect(CrashReports.consented, isFalse);
    });
  });

  group('SupportScreen', () {
    Widget app(
      WidgetTester tester, {
      required SupportSender sender,
      List<bool>? crashApplied,
    }) {
      tester.view.physicalSize = const Size(900, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      return MaterialApp(
        home: SupportScreen(
          contextOverride: context(),
          storeOverride: SupportStore(context()),
          senderOverride: sender,
          deviceLabelLoader: () async => 'TestPhone - Android 15 (SDK 35)',
          crashApplyOverride: (v) async => crashApplied?.add(v),
        ),
      );
    }

    // Taps that persist (Hive file IO) need real async, not the
    // fake-async zone testWidgets runs in.
    Future<void> tapReal(WidgetTester tester, Finder f) async {
      await tester.runAsync(() async {
        await tester.tap(f);
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pump();
    }

    testWidgets('incognito blocks sending and says why', (tester) async {
      incognito = true;
      var sends = 0;
      await tester.pumpWidget(
        app(
          tester,
          sender: ({required note, required includeContext, required includeLog}) async {
            sends++;
            return 'ABC123';
          },
        ),
      );
      await tester.pump();
      expect(find.textContaining('Incognito is on'), findsOneWidget);
      final send = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Send report'),
      );
      expect(send.onPressed, isNull);
      expect(sends, 0);
    });

    testWidgets('context and log are off unless switched on', (tester) async {
      final calls = <({String note, bool ctx, bool log})>[];
      await tester.pumpWidget(
        app(
          tester,
          sender: ({required note, required includeContext, required includeLog}) async {
            calls.add((note: note, ctx: includeContext, log: includeLog));
            return 'K7M2QX';
          },
        ),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'player freezes');
      await tapReal(tester, find.text('Send report'));
      expect(calls, hasLength(1));
      expect(calls.single.note, 'player freezes');
      expect(calls.single.ctx, isFalse, reason: 'context needs explicit opt-in');
      expect(calls.single.log, isFalse, reason: 'log needs explicit opt-in');
      expect(find.textContaining('K7M2QX'), findsWidgets);
    });

    testWidgets('switching context on sends it, crash toggle applies',
        (tester) async {
      final calls = <({bool ctx, bool log})>[];
      final crashApplied = <bool>[];
      await tester.pumpWidget(
        app(
          tester,
          sender: ({required note, required includeContext, required includeLog}) async {
            calls.add((ctx: includeContext, log: includeLog));
            return 'K7M2QX';
          },
          crashApplied: crashApplied,
        ),
      );
      await tester.pump();
      expect(find.textContaining('TestPhone'), findsWidgets,
          reason: 'device context is previewed before sending');
      await tester.tap(find.text('Include version & device'));
      await tester.pump();
      await tapReal(tester, find.text('Send report'));
      expect(calls.single.ctx, isTrue);
      expect(calls.single.log, isFalse);

      await tapReal(tester, find.text('Send crash reports'));
      expect(crashApplied, [true]);
      expect(SupportStore(context()).crashConsent, isTrue);
    });
  });
}
