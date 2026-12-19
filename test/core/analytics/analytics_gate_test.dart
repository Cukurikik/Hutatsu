import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/analytics/analytics.dart';

class FakeAnalyticsBackend implements AnalyticsBackend {
  final List<String> calls = [];
  Completer<void>? consentGate;
  bool failNextReset = false;

  @override
  Future<void> setConsent({required bool analytics}) async {
    calls.add('consent:$analytics');
    await consentGate?.future;
  }

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    calls.add('collection:$enabled');
  }

  @override
  Future<void> clearUserId() async => calls.add('clearUserId');

  @override
  Future<void> resetData() async {
    calls.add('reset');
    if (failNextReset) {
      failNextReset = false;
      throw StateError('reset failed');
    }
  }

  @override
  Future<void> logScreenView(String screenName) async {
    calls.add('screen:$screenName');
  }

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    calls.add('event:$name:$parameters');
  }
}

AnalyticsGate gate({
  bool firebaseReady = true,
  bool identityLoaded = true,
  bool signedIn = true,
  bool isKids = false,
  bool incognito = false,
  bool optedOut = false,
  String? identityKey = 'account-a:adult',
}) => AnalyticsGate(
  firebaseReady: firebaseReady,
  identityLoaded: identityLoaded,
  signedIn: signedIn,
  isKids: isKids,
  incognito: incognito,
  optedOut: optedOut,
  identityKey: identityKey,
);

void main() {
  late FakeAnalyticsBackend backend;

  setUp(() {
    backend = FakeAnalyticsBackend();
    Analytics.configureForTest(backend);
  });

  tearDown(Analytics.resetForTest);

  test('gate truth table: only loaded signed-in adult may collect', () {
    expect(gate().reason, AnalyticsGateReason.allowed);
    expect(gate().mayCollect, isTrue);
    expect(
      gate(firebaseReady: false).reason,
      AnalyticsGateReason.firebaseUnavailable,
    );
    expect(
      gate(identityLoaded: false).reason,
      AnalyticsGateReason.identityUnknown,
    );
    expect(
      gate(signedIn: false, identityKey: null).reason,
      AnalyticsGateReason.guest,
    );
    expect(gate(isKids: true).reason, AnalyticsGateReason.kids);
    expect(gate(incognito: true).reason, AnalyticsGateReason.incognito);
    expect(gate(optedOut: true).reason, AnalyticsGateReason.optedOut);
    for (final closed in [
      gate(firebaseReady: false),
      gate(identityLoaded: false),
      gate(signedIn: false, identityKey: null),
      gate(isKids: true),
      gate(incognito: true),
      gate(optedOut: true),
    ]) {
      expect(closed.mayCollect, isFalse);
    }
  });

  test('open grants analytics consent before enabling collection', () async {
    await Analytics.sync(gate());
    expect(backend.calls, ['consent:true', 'collection:true']);
    expect(Analytics.enabled, isTrue);
  });

  test('opt-out closes synchronously, then disable-consent-clear-reset',
      () async {
    await Analytics.sync(gate());
    backend.calls.clear();

    final closing = Analytics.sync(gate(optedOut: true));
    expect(Analytics.enabled, isFalse);
    await closing;

    expect(backend.calls, [
      'collection:false',
      'consent:false',
      'clearUserId',
      'reset',
    ]);
  });

  test('guest, Kids, incognito and unknown never enable collection',
      () async {
    for (final closed in [
      gate(identityLoaded: false),
      gate(signedIn: false, identityKey: null),
      gate(isKids: true),
      gate(incognito: true),
    ]) {
      backend.calls.clear();
      await Analytics.sync(closed, resetData: true);
      expect(backend.calls, isNot(contains('collection:true')));
      expect(Analytics.enabled, isFalse);
    }
  });

  test('identity transition resets before opening for the new identity',
      () async {
    await Analytics.sync(gate());
    backend.calls.clear();

    await Analytics.sync(gate(identityKey: 'account-b:adult'));

    expect(backend.calls, [
      'collection:false',
      'consent:false',
      'clearUserId',
      'reset',
      'consent:true',
      'collection:true',
    ]);
  });

  test('stale enable cannot overtake a Kids transition', () async {
    backend.consentGate = Completer<void>();
    final opening = Analytics.sync(gate());
    await Future<void>.delayed(Duration.zero);
    expect(backend.calls, ['consent:true']);

    final closing = Analytics.sync(gate(isKids: true));
    expect(Analytics.enabled, isFalse);
    backend.consentGate!.complete();
    await Future.wait([opening, closing]);

    expect(backend.calls, isNot(contains('collection:true')));
    expect(backend.calls.last, 'reset');
    expect(Analytics.enabled, isFalse);
  });

  test('lifecycle suspend closes persisted collection and resume reopens',
      () async {
    await Analytics.sync(gate());
    backend.calls.clear();

    await Analytics.suspendForLifecycle();
    expect(Analytics.enabled, isFalse);
    expect(backend.calls, ['collection:false']);

    await Analytics.resumeFromLifecycle();
    expect(backend.calls, [
      'collection:false',
      'consent:true',
      'collection:true',
    ]);
    expect(Analytics.enabled, isTrue);
  });

  test('observer sends only safe static page-route names', () async {
    await Analytics.sync(gate());
    backend.calls.clear();
    final observer = Analytics.observer;

    observer.didPush(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/settings'),
        builder: (_) => const SizedBox(),
      ),
      null,
    );
    observer.didPush(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/detail/secret-title'),
        builder: (_) => const SizedBox(),
      ),
      null,
    );
    observer.didPush(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/search?q=secret'),
        builder: (_) => const SizedBox(),
      ),
      null,
    );
    await Future<void>.delayed(Duration.zero);

    expect(backend.calls, ['screen:/settings']);
    expect(Analytics.isSafeScreenName('/'), isTrue);
    expect(Analytics.isSafeScreenName('/settings-plain'), isTrue);
    expect(Analytics.isSafeScreenName('settings'), isFalse);
    expect(Analytics.isSafeScreenName('/Settings'), isFalse);
  });

  test('screen view queued before opt-out is dropped, then reset',
      () async {
    await Analytics.sync(gate());
    backend.calls.clear();
    Analytics.observer.didPush(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/settings'),
        builder: (_) => const SizedBox(),
      ),
      null,
    );
    await Analytics.sync(gate(optedOut: true));
    expect(backend.calls, [
      'collection:false',
      'consent:false',
      'clearUserId',
      'reset',
    ]);
  });

  test('identity transition while suspended still resets before reopen',
      () async {
    await Analytics.sync(gate());
    await Analytics.suspendForLifecycle();
    backend.calls.clear();

    await Analytics.sync(gate(identityKey: 'account-b:adult'));
    await Analytics.resumeFromLifecycle();

    expect(backend.calls, [
      'collection:false',
      'consent:false',
      'clearUserId',
      'reset',
      'consent:true',
      'collection:true',
    ]);
  });

  test('failed reset is retried before a later identity opens', () async {
    await Analytics.sync(gate());
    backend.failNextReset = true;
    await Analytics.sync(gate(signedIn: false, identityKey: null));
    backend.calls.clear();

    await Analytics.sync(gate(identityKey: 'account-b:adult'));

    expect(backend.calls, contains('reset'));
    expect(
      backend.calls.indexOf('reset'),
      lessThan(backend.calls.indexOf('collection:true')),
    );
  });

  test('markFirebaseUnavailable closes an already open SDK', () async {
    await Analytics.sync(gate());
    backend.calls.clear();

    await Analytics.markFirebaseUnavailable();

    expect(Analytics.enabled, isFalse);
    expect(backend.calls, contains('collection:false'));
    expect(backend.calls, contains('reset'));
  });

  test('native config starts collection and auto screen reporting off', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final key in [
      'firebase_analytics_collection_enabled',
      'google_analytics_automatic_screen_reporting_enabled',
      'google_analytics_adid_collection_enabled',
      'google_analytics_ssaid_collection_enabled',
    ]) {
      expect(manifest, contains(key));
    }
    for (final key in [
      'firebase_analytics_collection_enabled',
      'google_analytics_automatic_screen_reporting_enabled',
      'google_analytics_adid_collection_enabled',
      'google_analytics_ssaid_collection_enabled',
    ]) {
      expect(
        RegExp('android:name="$key"\\s+android:value="false"')
            .hasMatch(manifest),
        isTrue,
        reason: key,
      );
    }

    for (final path in [
      'ios/Runner/Info.plist',
      'ios/RemoteActivity/Info.plist',
      'ios/ShareExtension/Info.plist',
      'tvos/Runner/Info.plist',
    ]) {
      final plist = File(path).readAsStringSync();
      for (final key in [
        'FIREBASE_ANALYTICS_COLLECTION_ENABLED',
        'FirebaseAutomaticScreenReportingEnabled',
        'GOOGLE_ANALYTICS_ADID_COLLECTION_ENABLED',
        'GOOGLE_ANALYTICS_IDFV_COLLECTION_ENABLED',
        'GOOGLE_ANALYTICS_REGISTRATION_WITH_AD_NETWORK_ENABLED',
      ]) {
        expect(plist, contains('<key>$key</key>\n\t<false/>'), reason: path);
      }
    }
  });

  test('custom events are allowlist-only, no general-purpose API (BE7)', () {
    final source =
        File('lib/core/analytics/analytics.dart').readAsStringSync();
    // The only public custom-event entry takes a typed allowlisted
    // event; there is no free-form name/parameter surface, and no
    // user-id / user-property API to attach identity to events.
    expect(source, contains('static void logEvent(AnalyticsEvent event)'));
    expect(source, isNot(contains('static void logEvent(String')));
    expect(source, isNot(contains('static Future<void> log(')));
    expect(source, contains('isSafeAnalyticsEvent(name, parameters)'));
    expect(source, isNot(contains('setUserProperty')));
    expect(source, isNot(contains('setDefaultEventParameters')));
    final events =
        File('lib/core/analytics/analytics_event.dart').readAsStringSync();
    expect(events, contains('sealed class AnalyticsEvent'));
    expect(events, contains('final class PushReceivedEvent'));
    expect(events, contains('final class PushOpenedEvent'));
    expect(source, contains('adStorageConsentGranted: false'));
    expect(
      source,
      contains('adPersonalizationSignalsConsentGranted: false'),
    );
    expect(source, contains('adUserDataConsentGranted: false'));
  });

  test('opt-out toggle, search index and disclosure exist in 12 languages',
      () {
    final privacy =
        File('lib/features/settings/settings_privacy.dart').readAsStringSync();
    expect(privacy, contains('analyticsTitle'));
    expect(privacy, contains('analyticsDisclosure'));
    expect(privacy, contains('setAnalyticsOptOut'));
    expect(privacy, contains('_canEnableAnalytics'));
    final index = File('lib/features/settings/settings_search_index.dart')
        .readAsStringSync();
    expect(index, contains('analyticsTitle'));

    const locales = [
      'ar', 'de', 'en', 'es', 'fr', 'id',
      'it', 'ja', 'pt', 'tr', 'zh', 'zh_TW',
    ];
    for (final locale in locales) {
      final arb = jsonDecode(
        File('lib/l10n/app_$locale.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      for (final key in [
        'analyticsTitle',
        'analyticsBody',
        'analyticsDisclosure',
      ]) {
        expect(arb[key], isA<String>(), reason: '$locale $key');
        expect((arb[key] as String).trim(), isNotEmpty, reason: '$locale $key');
      }
      expect(arb['analyticsDisclosure'], contains('Firebase'),
          reason: locale);
      expect(arb['analyticsDisclosure'], contains('Google'), reason: locale);
      expect(arb['analyticsDisclosure'], contains('Kids'), reason: locale);
    }
  });
}
