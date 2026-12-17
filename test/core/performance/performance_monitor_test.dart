import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/performance/performance_monitor.dart';

class FakeTraceHandle implements PerformanceTraceHandle {
  FakeTraceHandle(this.name, this.calls);

  final String name;
  final List<String> calls;

  @override
  void setMetric(String name, int value) =>
      calls.add('metric:${this.name}:$name=$value');

  @override
  Future<void> stop() async => calls.add('stop:$name');
}

class FakePerformanceBackend implements PerformanceBackend {
  final List<String> calls = [];
  Completer<void>? enableGate;
  bool failEnable = false;
  int failDisableTimes = 0;
  bool failTrace = false;

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    calls.add('collection:$enabled');
    if (enabled) {
      await enableGate?.future;
      if (failEnable) throw StateError('enable failed');
    } else if (failDisableTimes > 0) {
      failDisableTimes--;
      throw StateError('disable failed');
    }
  }

  @override
  Future<PerformanceTraceHandle> startTrace(String name) async {
    calls.add('start:$name');
    if (failTrace) throw StateError('trace failed');
    return FakeTraceHandle(name, calls);
  }
}

PerformanceGate gate({
  bool firebaseReady = true,
  bool identityLoaded = true,
  bool signedIn = true,
  bool isKids = false,
  bool incognito = false,
  bool optedOut = false,
  String? identityKey = 'adult-1',
}) => PerformanceGate(
  firebaseReady: firebaseReady,
  identityLoaded: identityLoaded,
  signedIn: signedIn,
  isKids: isKids,
  incognito: incognito,
  optedOut: optedOut,
  identityKey: identityKey,
);

void main() {
  late FakePerformanceBackend backend;

  setUp(() {
    backend = FakePerformanceBackend();
    PerformanceMonitor.configureForTest(backend);
  });

  tearDown(PerformanceMonitor.resetForTest);

  group('gate reasons fail closed', () {
    test('only loaded signed-in non-Kids, incognito off, no opt-out '
        'may collect', () {
      expect(gate().mayCollect, isTrue);
      expect(
        gate(firebaseReady: false).reason,
        PerformanceGateReason.firebaseUnavailable,
      );
      expect(
        gate(identityLoaded: false).reason,
        PerformanceGateReason.identityUnknown,
      );
      expect(gate(signedIn: false).reason, PerformanceGateReason.guest);
      expect(gate(isKids: true).reason, PerformanceGateReason.kids);
      expect(
        gate(incognito: true).reason,
        PerformanceGateReason.incognito,
      );
      expect(
        gate(optedOut: true).reason,
        PerformanceGateReason.optedOut,
      );
      for (final closed in [
        gate(firebaseReady: false),
        gate(identityLoaded: false),
        gate(signedIn: false),
        gate(isKids: true),
        gate(incognito: true),
        gate(optedOut: true),
      ]) {
        expect(closed.mayCollect, isFalse);
      }
    });

    test('guest/Kids/incognito/opt-out never enable collection', () async {
      for (final closed in [
        gate(signedIn: false, identityKey: null),
        gate(isKids: true),
        gate(incognito: true),
        gate(optedOut: true),
        gate(identityLoaded: false, identityKey: null),
      ]) {
        await PerformanceMonitor.sync(closed);
        expect(PerformanceMonitor.enabled, isFalse);
        expect(backend.calls, isNot(contains('collection:true')));
      }
      // One protective disable for persisted state, then no further
      // SDK calls while the gate stays closed.
      expect(backend.calls, ['collection:false']);
      await PerformanceMonitor.sync(gate(isKids: true));
      expect(backend.calls, ['collection:false']);
    });
  });

  group('open/close transitions', () {
    test('adult opens, Kids closes synchronously', () async {
      await PerformanceMonitor.sync(gate());
      expect(PerformanceMonitor.enabled, isTrue);
      expect(PerformanceMonitor.status, PerformanceStatus.active);

      final closing = PerformanceMonitor.sync(gate(isKids: true));
      expect(PerformanceMonitor.enabled, isFalse);
      await closing;
      expect(PerformanceMonitor.status, PerformanceStatus.gateClosed);
      expect(backend.calls, ['collection:true', 'collection:false']);
    });

    test('opt-out closes and identical re-sync is a no-op', () async {
      await PerformanceMonitor.sync(gate());
      await PerformanceMonitor.sync(gate(optedOut: true));
      await PerformanceMonitor.sync(gate(optedOut: true));
      expect(backend.calls, ['collection:true', 'collection:false']);
    });

    test('stale enable cannot overtake a Kids close', () async {
      backend.enableGate = Completer<void>();
      final opening = PerformanceMonitor.sync(gate());
      final closing = PerformanceMonitor.sync(gate(isKids: true));
      backend.enableGate!.complete();
      await Future.wait([opening, closing]);
      expect(PerformanceMonitor.enabled, isFalse);
      expect(PerformanceMonitor.status, PerformanceStatus.gateClosed);
      expect(backend.calls, ['collection:true', 'collection:false']);
    });

    test('enable failure fails closed and retries on next sync',
        () async {
      backend.failEnable = true;
      await PerformanceMonitor.sync(gate());
      expect(PerformanceMonitor.enabled, isFalse);
      expect(PerformanceMonitor.status, PerformanceStatus.failed);
      expect(backend.calls, ['collection:true', 'collection:false']);

      backend.failEnable = false;
      await PerformanceMonitor.sync(gate());
      expect(PerformanceMonitor.enabled, isTrue);
      expect(PerformanceMonitor.status, PerformanceStatus.active);
    });

    test('close failure is honest and retries on next sync', () async {
      await PerformanceMonitor.sync(gate());
      backend.failDisableTimes = 1;
      await PerformanceMonitor.sync(gate(optedOut: true));
      expect(PerformanceMonitor.status, PerformanceStatus.closeFailed);

      await PerformanceMonitor.sync(gate(optedOut: true));
      expect(PerformanceMonitor.status, PerformanceStatus.gateClosed);
      expect(
        backend.calls,
        ['collection:true', 'collection:false', 'collection:false'],
      );
    });

    test('ready -> unavailable closes an open SDK', () async {
      await PerformanceMonitor.sync(gate());
      await PerformanceMonitor.markFirebaseUnavailable();
      expect(PerformanceMonitor.enabled, isFalse);
      expect(backend.calls, ['collection:true', 'collection:false']);
      await PerformanceMonitor.markFirebaseReady();
      expect(PerformanceMonitor.enabled, isTrue);
    });
  });

  group('lifecycle suspend/resume', () {
    test('suspend closes persisted collection, resume reopens only '
        'for an open gate', () async {
      await PerformanceMonitor.sync(gate());
      await PerformanceMonitor.suspendForLifecycle();
      expect(PerformanceMonitor.enabled, isFalse);
      expect(PerformanceMonitor.status, PerformanceStatus.suspended);
      expect(backend.calls, ['collection:true', 'collection:false']);

      await PerformanceMonitor.resumeFromLifecycle();
      expect(PerformanceMonitor.enabled, isTrue);
      expect(PerformanceMonitor.status, PerformanceStatus.active);
    });

    test('resume does not reopen for Kids', () async {
      await PerformanceMonitor.sync(gate());
      await PerformanceMonitor.suspendForLifecycle();
      await PerformanceMonitor.sync(gate(isKids: true));
      await PerformanceMonitor.resumeFromLifecycle();
      expect(PerformanceMonitor.enabled, isFalse);
      expect(
        backend.calls.where((c) => c == 'collection:true'),
        hasLength(1),
      );
    });
  });

  group('unsupported platform (tvOS/desktop/web)', () {
    test('never touches the SDK and reports honestly', () async {
      PerformanceMonitor.configureForTest(backend, supported: false);
      await PerformanceMonitor.sync(gate());
      expect(PerformanceMonitor.enabled, isFalse);
      expect(PerformanceMonitor.status, PerformanceStatus.unsupported);
      expect(backend.calls, isEmpty);

      await PerformanceMonitor.sync(gate(isKids: true));
      expect(PerformanceMonitor.status, PerformanceStatus.gateClosed);
      expect(backend.calls, isEmpty);
    });
  });

  group('custom traces are static-name only', () {
    test('startup trace once, static name + startup_ms metric',
        () async {
      PerformanceMonitor.configureForTest(
        backend,
        startupElapsed: const Duration(milliseconds: 1234),
      );
      await PerformanceMonitor.sync(gate());
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls, contains('start:hutatsu_startup'));
      expect(
        backend.calls,
        contains('metric:hutatsu_startup:startup_ms=1234'),
      );
      expect(backend.calls, contains('stop:hutatsu_startup'));

      await PerformanceMonitor.sync(gate(isKids: true));
      await PerformanceMonitor.sync(gate());
      await Future<void>.delayed(Duration.zero);
      expect(
        backend.calls.where((c) => c == 'start:hutatsu_startup'),
        hasLength(1),
      );
    });

    test('no startup trace when the gate opens late or never',
        () async {
      PerformanceMonitor.configureForTest(
        backend,
        startupElapsed: const Duration(minutes: 5),
      );
      await PerformanceMonitor.sync(gate());
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls, isNot(contains('start:hutatsu_startup')));
    });

    test('screen render trace stops after first frame, '
        'static name only', () async {
      final frame = Completer<void>();
      PerformanceMonitor.frameWaiterOverride = () => frame.future;
      await PerformanceMonitor.sync(gate());
      final observer = PerformanceMonitor.observer;
      observer.didPush(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/settings'),
          builder: (_) => const SizedBox(),
        ),
        null,
      );
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls, contains('start:hutatsu_screen_render'));
      expect(backend.calls, isNot(contains('stop:hutatsu_screen_render')));
      frame.complete();
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls, contains('start:hutatsu_screen_render'));
      expect(backend.calls, contains('stop:hutatsu_screen_render'));
      // No route name anywhere in what reached the backend.
      expect(backend.calls.join(' '), isNot(contains('/settings')));
    });

    test('unsafe route names and closed gate start no trace', () async {
      await PerformanceMonitor.sync(gate());
      final observer = PerformanceMonitor.observer;
      observer.didPush(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/detail/Some Title 123'),
          builder: (_) => const SizedBox(),
        ),
        null,
      );
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls, isNot(contains('start:hutatsu_screen_render')));

      await PerformanceMonitor.sync(gate(incognito: true));
      observer.didPush(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/settings'),
          builder: (_) => const SizedBox(),
        ),
        null,
      );
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls, isNot(contains('start:hutatsu_screen_render')));
    });

    test('trace spanning a gate close is discarded, not sent', () async {
      final frame = Completer<void>();
      PerformanceMonitor.frameWaiterOverride = () => frame.future;
      await PerformanceMonitor.sync(gate());
      PerformanceMonitor.observer.didPush(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/settings'),
          builder: (_) => const SizedBox(),
        ),
        null,
      );
      // Close before the frame lands.
      await PerformanceMonitor.sync(gate(optedOut: true));
      frame.complete();
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls, contains('start:hutatsu_screen_render'));
      expect(backend.calls, isNot(contains('stop:hutatsu_screen_render')));
    });
  });

  group('source pins', () {
    test('no attribute/URL/free-name trace API in the module', () {
      final source = File(
        'lib/core/performance/performance_monitor.dart',
      ).readAsStringSync();
      expect(source, isNot(contains('putAttribute')));
      expect(source, isNot(contains('newHttpMetric')));
      expect(source, isNot(contains('setUserId')));
      expect(source, contains("startup('hutatsu_startup')"));
      expect(source, contains("screenRender('hutatsu_screen_render')"));
    });

    test('native collection + instrumentation default off', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      expect(manifest, contains('firebase_performance_collection_enabled'));
      final gradle = File('android/gradle.properties').readAsStringSync();
      expect(
        gradle,
        contains('firebasePerformanceInstrumentationEnabled=false'),
      );
      for (final plist in [
        'ios/Runner/Info.plist',
        'ios/RemoteActivity/Info.plist',
        'ios/ShareExtension/Info.plist',
        'tvos/Runner/Info.plist',
      ]) {
        final text = File(plist).readAsStringSync();
        expect(
          text,
          contains('firebase_performance_collection_enabled'),
          reason: plist,
        );
        expect(
          text,
          contains('firebase_performance_instrumentation_enabled'),
          reason: plist,
        );
      }
    });

    test('tile, search index and disclosure exist in 12 languages', () {
      final privacy = File(
        'lib/features/settings/settings_privacy.dart',
      ).readAsStringSync();
      expect(privacy, contains('performanceTitle'));
      expect(privacy, contains('performanceDisclosure'));
      final index = File(
        'lib/features/settings/settings_search_index.dart',
      ).readAsStringSync();
      expect(index, contains('performanceTitle'));

      const locales = [
        'ar', 'de', 'en', 'es', 'fr', 'id',
        'it', 'ja', 'pt', 'tr', 'zh', 'zh_TW',
      ];
      for (final locale in locales) {
        final arb = jsonDecode(
          File('lib/l10n/app_$locale.arb').readAsStringSync(),
        ) as Map<String, dynamic>;
        for (final key in [
          'performanceTitle',
          'performanceBody',
          'performanceDisclosure',
        ]) {
          expect(arb[key], isA<String>(), reason: '$locale $key');
          expect(
            (arb[key] as String).trim(),
            isNotEmpty,
            reason: '$locale $key',
          );
        }
        expect(
          arb['performanceDisclosure'],
          contains('Firebase'),
          reason: locale,
        );
        expect(arb['performanceDisclosure'], contains('Kids'),
            reason: locale);
        // The shared opt-out switch must say it controls both.
        expect(
          arb['analyticsDisclosure'],
          isNot(contains('Analytics only')),
          reason: locale,
        );
      }
    });
  });
}
