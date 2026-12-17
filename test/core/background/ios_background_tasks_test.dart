// Ronde 74: iOS BGTask gates + service. The native scheduler
// cannot run on the Linux box, so these pin everything Dart
// decides: who may run, when battery/Wi-Fi hold the work, that a
// hold completes as success, that timeouts fail, and that the
// cold-launch pending pickup completes exactly once.
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show MethodCall;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/background/ios_background_tasks.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/notify/subscription_checker.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

IosBgGate _gate({
  bool supported = true,
  bool identityLoaded = true,
  bool optedIn = true,
  bool wifiOnly = true,
  bool incognito = false,
  bool isKids = false,
}) => IosBgGate(
  supported: supported,
  identityLoaded: identityLoaded,
  optedIn: optedIn,
  wifiOnly: wifiOnly,
  incognito: incognito,
  isKids: isKids,
);

const _wifi = IosBgEnvironment(
  batteryLevel: 0.8,
  networkSatisfied: true,
  networkExpensive: false,
);
const _cellular = IosBgEnvironment(
  batteryLevel: 0.8,
  networkSatisfied: true,
  networkExpensive: true,
);

Subscription _sub(String sourceId) => Subscription(
  sourceId: SourceId(sourceId),
  url: WebUrl('https://example.test/$sourceId'),
  title: 'A Show',
  lastCount: 1,
);

class _Repo implements CatalogueRepository {
  final asked = <String>[];
  @override
  Future<List<Episode>> episodes(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    asked.add('$sourceId');
    return [
      for (var i = 0; i < 3; i++)
        Episode(
          id: EntityId('$i'),
          number: i + 1,
          title: 'Ep $i',
          url: WebUrl('$url/ep/$i'),
        ),
    ];
  }

  @override
  Future<List<HomeSection>> home({String category = 'sub', SourceId? sourceId}) async => const [];
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  group('iosBgHold', () {
    test('opted-in adult profile on Wi-Fi may run both kinds', () {
      expect(iosBgHold(IosBgTaskKind.refresh, _gate(), _wifi), IosBgHold.none);
      expect(
        iosBgHold(IosBgTaskKind.processing, _gate(), _wifi),
        IosBgHold.none,
      );
    });

    test('unsupported / unloaded identity / opt-in off hold everything', () {
      for (final kind in IosBgTaskKind.values) {
        expect(
          iosBgHold(kind, _gate(supported: false), _wifi),
          IosBgHold.unsupported,
        );
        expect(
          iosBgHold(kind, _gate(identityLoaded: false), _wifi),
          IosBgHold.identityNotLoaded,
        );
        expect(
          iosBgHold(kind, _gate(optedIn: false), _wifi),
          IosBgHold.optInOff,
        );
      }
    });

    test('Kids and incognito never run background work', () {
      for (final kind in IosBgTaskKind.values) {
        expect(iosBgHold(kind, _gate(isKids: true), _wifi), IosBgHold.kids);
        expect(
          iosBgHold(kind, _gate(incognito: true), _wifi),
          IosBgHold.incognito,
        );
      }
    });

    test('Low Power Mode holds both kinds', () {
      const env = IosBgEnvironment(
        batteryLevel: 0.9,
        lowPowerMode: true,
        networkSatisfied: true,
        networkExpensive: false,
      );
      for (final kind in IosBgTaskKind.values) {
        expect(iosBgHold(kind, _gate(), env), IosBgHold.lowPowerMode);
      }
    });

    test('battery floors differ by kind and charging overrides', () {
      IosBgEnvironment at(double level, {bool charging = false}) =>
          IosBgEnvironment(
            batteryLevel: level,
            charging: charging,
            networkSatisfied: true,
            networkExpensive: false,
          );
      // 15%: processing held, refresh (small fetch) allowed.
      expect(
        iosBgHold(IosBgTaskKind.processing, _gate(), at(0.15)),
        IosBgHold.lowBattery,
      );
      expect(
        iosBgHold(IosBgTaskKind.refresh, _gate(), at(0.15)),
        IosBgHold.none,
      );
      // 5%: both held. Charging: both allowed.
      expect(
        iosBgHold(IosBgTaskKind.refresh, _gate(), at(0.05)),
        IosBgHold.lowBattery,
      );
      expect(
        iosBgHold(IosBgTaskKind.processing, _gate(), at(0.05, charging: true)),
        IosBgHold.none,
      );
      // Unknown level never invents a hold.
      expect(
        iosBgHold(
          IosBgTaskKind.processing,
          _gate(),
          const IosBgEnvironment(
            networkSatisfied: true,
            networkExpensive: false,
          ),
        ),
        IosBgHold.none,
      );
    });

    test('Wi-Fi-only holds processing on cellular/unknown, not refresh', () {
      expect(
        iosBgHold(IosBgTaskKind.processing, _gate(), _cellular),
        IosBgHold.waitingWifi,
      );
      expect(
        iosBgHold(IosBgTaskKind.refresh, _gate(), _cellular),
        IosBgHold.none,
        reason: 'episode check is a small fetch; downloads are gated',
      );
      expect(
        iosBgHold(
          IosBgTaskKind.processing,
          _gate(),
          const IosBgEnvironment(batteryLevel: 0.8),
        ),
        IosBgHold.networkUnknown,
        reason: 'unknown network fails closed for downloads',
      );
      expect(
        iosBgHold(
          IosBgTaskKind.processing,
          _gate(wifiOnly: false),
          _cellular,
        ),
        IosBgHold.none,
      );
    });
  });

  group('environment decode', () {
    test('tolerant: wrong types become unknown, never guessed fine', () {
      final env = IosBgEnvironment.fromMap({
        'batteryLevel': 'full',
        'charging': 'yes',
        'networkSatisfied': true,
        'networkExpensive': false,
      });
      expect(env.batteryLevel, isNull);
      expect(env.charging, isFalse);
      expect(env.onWifi, isTrue);
      expect(IosBgEnvironment.fromMap(null).onWifi, isFalse);
      expect(
        IosBgEnvironment.fromMap({'batteryLevel': -1}).batteryLevel,
        isNull,
      );
    });
  });

  group('subscription filter', () {
    test('NSFW-source and cs: subscriptions are never background-checked', () {
      final nsfw = {SourceId('ani:nsfw')};
      expect(iosBgSubscriptionAllowed(_sub('ani:ok'), nsfw), isTrue);
      expect(iosBgSubscriptionAllowed(_sub('ani:nsfw'), nsfw), isFalse);
      expect(iosBgSubscriptionAllowed(_sub('cs:Some'), nsfw), isFalse);
    });

    test('checker honours the include filter', () async {
      final dir = await Directory.systemTemp.createTemp('bgsub');
      Hive.init(dir.path);
      await SubscriptionStore.init();
      final store = SubscriptionStore();
      await store.add(_sub('ani:ok'));
      await store.add(_sub('ani:nsfw'));
      final repo = _Repo();
      await SubscriptionChecker(
        repo,
        store,
        null,
        (sub) => iosBgSubscriptionAllowed(sub, {SourceId('ani:nsfw')}),
      ).checkAll();
      expect(repo.asked, ['ani:ok']);
      await Hive.close();
      await dir.delete(recursive: true);
    });
  });

  group('service', () {
    IosBackgroundTaskService service({
      required List<(String, Object?)> sent,
      IosBgGate? gate,
      Future<void> Function()? onRefresh,
      Future<void> Function()? onProcessing,
      Object? pending,
      Map<String, Object?> env = const {
        'batteryLevel': 0.8,
        'networkSatisfied': true,
        'networkExpensive': false,
      },
      Duration refreshBudget = const Duration(seconds: 5),
    }) => IosBackgroundTaskService(
      sender: (method, args) async {
        sent.add((method, args));
        return switch (method) {
          'bgTaskEnvironment' => env,
          'bgTaskTakePending' => pending,
          _ => null,
        };
      },
      gate: () => gate ?? _gate(),
      onRefresh: onRefresh ?? () async {},
      onProcessing: onProcessing ?? () async {},
      supported: () => true,
      refreshBudget: refreshBudget,
    );

    test('a gate hold completes as success and runs no work', () async {
      var ran = false;
      final s = service(
        sent: [],
        gate: _gate(isKids: true),
        onRefresh: () async => ran = true,
      );
      expect(await s.run(IosBgTaskKind.refresh), isTrue);
      expect(ran, isFalse);
      expect(s.lastHold, IosBgHold.kids);
    });

    test('work runs under the gate; a throw completes as failure', () async {
      var refreshed = 0;
      final s = service(sent: [], onRefresh: () async => refreshed++);
      expect(await s.run(IosBgTaskKind.refresh), isTrue);
      expect(refreshed, 1);
      final failing = service(
        sent: [],
        onProcessing: () async => throw StateError('boom'),
      );
      expect(await failing.run(IosBgTaskKind.processing), isFalse);
    });

    test('a worker over budget times out as failure', () async {
      final s = service(
        sent: [],
        onRefresh: () => Completer<void>().future,
        refreshBudget: const Duration(milliseconds: 50),
      );
      expect(await s.run(IosBgTaskKind.refresh), isFalse);
    });

    test('runs serialize: refresh and processing never overlap', () async {
      final order = <String>[];
      final s = service(
        sent: [],
        onRefresh: () async {
          order.add('refresh-start');
          await Future<void>.delayed(const Duration(milliseconds: 30));
          order.add('refresh-end');
        },
        onProcessing: () async => order.add('processing'),
      );
      await Future.wait([
        s.run(IosBgTaskKind.refresh),
        s.run(IosBgTaskKind.processing),
      ]);
      expect(order, ['refresh-start', 'refresh-end', 'processing']);
    });

    test('start syncs schedule, picks up pending, completes once', () async {
      final sent = <(String, Object?)>[];
      var processed = 0;
      final s = service(
        sent: sent,
        pending: 'processing',
        onProcessing: () async => processed++,
      );
      await s.start();
      expect(processed, 1);
      expect(sent.map((e) => e.$1), [
        'bgTaskSchedule',
        'bgTaskTakePending',
        'bgTaskEnvironment',
        'bgTaskComplete',
      ]);
      final schedule = sent.first.$2 as Map;
      expect(schedule['enabled'], isTrue);
      expect(schedule['wifiOnly'], isTrue);
      final complete = sent.last.$2 as Map;
      expect(complete, {'kind': 'processing', 'success': true});
    });

    test('schedule follows opt-in/Kids/identity, never inherited', () async {
      for (final gate in [
        _gate(optedIn: false),
        _gate(isKids: true),
        _gate(identityLoaded: false),
      ]) {
        final sent = <(String, Object?)>[];
        await service(sent: sent, gate: gate).syncSchedule();
        expect((sent.single.$2 as Map)['enabled'], isFalse);
      }
    });

    test('native bgTaskRun dispatch; unknown methods/kinds refused', () async {
      var refreshed = 0;
      final s = service(sent: [], onRefresh: () async => refreshed++);
      expect(
        await s.handleNativeCall(const MethodCall('bgTaskRun', 'refresh')),
        isTrue,
      );
      expect(refreshed, 1);
      expect(
        await s.handleNativeCall(const MethodCall('bgTaskRun', 'bogus')),
        isFalse,
      );
      expect(await s.handleNativeCall(const MethodCall('nope')), isNull);
    });

    test('unsupported platform is a no-op everywhere', () async {
      final sent = <(String, Object?)>[];
      final s = IosBackgroundTaskService(
        sender: (m, a) async {
          sent.add((m, a));
          return null;
        },
        gate: _gate,
        onRefresh: () async {},
        onProcessing: () async {},
        supported: () => false,
      );
      await s.start();
      await s.syncSchedule();
      expect(await s.run(IosBgTaskKind.refresh), isTrue);
      expect(sent, isEmpty);
      expect(s.lastHold, IosBgHold.unsupported);
    });
  });

  group('per-profile prefs', () {
    test('opt-in defaults off, Wi-Fi-only on, profiles isolated', () async {
      final dir = await Directory.systemTemp.createTemp('bgprefs');
      Hive.init(dir.path);
      await Hive.openBox(DownloadPrefs.boxName);
      var profile = ProfileId('alice');
      final prefs = DownloadPrefs(currentProfileId: () => profile);
      expect(prefs.bgTasksEnabled, isFalse);
      expect(prefs.bgWifiOnly, isTrue);
      await prefs.setBgTasksEnabled(true);
      await prefs.setBgWifiOnly(false);
      expect(prefs.bgTasksEnabled, isTrue);
      profile = ProfileId('bob');
      expect(prefs.bgTasksEnabled, isFalse, reason: 'no inheritance');
      expect(prefs.bgWifiOnly, isTrue);
      await Hive.close();
      await dir.delete(recursive: true);
    });
  });

  group('native declarations', () {
    test('Info.plist permits both identifiers and modes', () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, contains('BGTaskSchedulerPermittedIdentifiers'));
      expect(plist, contains('com.hutatsu.app.refresh'));
      expect(plist, contains('com.hutatsu.app.processing'));
      expect(plist, contains('<string>fetch</string>'));
      expect(plist, contains('<string>processing</string>'));
    });

    test('AppDelegate registers before launch finishes', () {
      final delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
      final register = delegate.indexOf('HutatsuBackgroundTasks.register()');
      final superCall = delegate.indexOf('return super.application');
      expect(register, greaterThanOrEqualTo(0));
      expect(register, lessThan(superCall));
    });

    test('settings copy states timing is not guaranteed, 12 locales', () {
      for (final loc in [
        'en', 'id', 'ja', 'zh', 'zh_TW', 'es',
        'de', 'fr', 'it', 'pt', 'tr', 'ar',
      ]) {
        final arb = File('lib/l10n/app_$loc.arb').readAsStringSync();
        expect(arb, contains('"bgTasksTitle"'), reason: loc);
        expect(arb, contains('"bgTasksBody"'), reason: loc);
        expect(arb, contains('"bgWifiOnlyTitle"'), reason: loc);
        expect(arb, contains('"bgWifiOnlyBody"'), reason: loc);
      }
      final en = File('lib/l10n/app_en.arb').readAsStringSync();
      expect(en, contains('never guaranteed'));
    });
  });
}
