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
import 'package:hutatsu/core/download/hls_download_journal.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/notify/subscription_checker.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

IosBgGate _gate({
  bool supported = true,
  bool identityLoaded = true,
  bool optedIn = true,
  bool wifiOnly = true,
  bool incognito = false,
  bool isKids = false,
  String identityKey = '',
}) => IosBgGate(
  supported: supported,
  identityLoaded: identityLoaded,
  optedIn: optedIn,
  wifiOnly: wifiOnly,
  incognito: incognito,
  isKids: isKids,
  identityKey: identityKey,
);

const _wifi = IosBgEnvironment(
  batteryLevel: 0.8,
  charging: false,
  lowPowerMode: false,
  networkSatisfied: true,
  networkExpensive: false,
);
const _cellular = IosBgEnvironment(
  batteryLevel: 0.8,
  charging: false,
  lowPowerMode: false,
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
        charging: false,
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
            lowPowerMode: false,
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
      // Unknown battery/charging/Low Power fails closed.
      expect(
        iosBgHold(
          IosBgTaskKind.processing,
          _gate(),
          const IosBgEnvironment(
            networkSatisfied: true,
            networkExpensive: false,
          ),
        ),
        IosBgHold.environmentUnknown,
      );
      expect(
        iosBgHold(IosBgTaskKind.refresh, _gate(), const IosBgEnvironment()),
        IosBgHold.environmentUnknown,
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
          const IosBgEnvironment(
            batteryLevel: 0.8,
            charging: false,
            lowPowerMode: false,
          ),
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
      expect(env.charging, isNull);
      expect(env.lowPowerMode, isNull);
      expect(env.onWifi, isTrue);
      expect(IosBgEnvironment.fromMap(null).onWifi, isFalse);
      expect(
        IosBgEnvironment.fromMap({'batteryLevel': -1}).batteryLevel,
        isNull,
      );
    });
  });

  group('subscription filter', () {
    test('only proven-safe sources check; unknown fails closed (H2)', () {
      final safe = {SourceId('ani:ok'), SourceId('mihon:7')};
      expect(iosBgSubscriptionAllowed(_sub('ani:ok'), safe), isTrue);
      expect(iosBgSubscriptionAllowed(_sub('mihon:7'), safe), isTrue);
      // NSFW-flagged, other ecosystems, and unknown ids alike.
      for (final id in [
        'ani:nsfw',
        'cs:Some',
        'echo:x',
        'seanime:x',
        'hayase:x',
        'kotatsu:nsfw',
        'iread:9',
        'totally-unknown',
      ]) {
        expect(iosBgSubscriptionAllowed(_sub(id), safe), isFalse, reason: id);
      }
      expect(iosBgSubscriptionAllowed(_sub('ani:ok'), const {}), isFalse);
    });

    test('title redaction: any switch or unproven source (H2)', () {
      expect(
        iosBgTitleRedacted(anyNsfwSwitchOn: true, sourceProvenSafe: true),
        isTrue,
      );
      expect(
        iosBgTitleRedacted(anyNsfwSwitchOn: false, sourceProvenSafe: false),
        isTrue,
      );
      expect(
        iosBgTitleRedacted(anyNsfwSwitchOn: false, sourceProvenSafe: true),
        isFalse,
      );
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
        (sub) => iosBgSubscriptionAllowed(sub, {SourceId('ani:ok')}),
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
      Future<void> Function(IosBgRunContext)? onRefresh,
      Future<void> Function(IosBgRunContext)? onProcessing,
      Object? pending,
      Map<String, Object?> env = const {
        'batteryLevel': 0.8,
        'charging': false,
        'lowPowerMode': false,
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
      onRefresh: onRefresh ?? (_) async {},
      onProcessing: onProcessing ?? (_) async {},
      supported: () => true,
      refreshBudget: refreshBudget,
    );

    test('a gate hold completes as success and runs no work', () async {
      var ran = false;
      final s = service(
        sent: [],
        gate: _gate(isKids: true),
        onRefresh: (_) async => ran = true,
      );
      expect(await s.run(IosBgTaskKind.refresh), isTrue);
      expect(ran, isFalse);
      expect(s.lastHold, IosBgHold.kids);
    });

    test('work runs under the gate; a throw completes as failure', () async {
      var refreshed = 0;
      final s = service(sent: [], onRefresh: (_) async => refreshed++);
      expect(await s.run(IosBgTaskKind.refresh), isTrue);
      expect(refreshed, 1);
      final failing = service(
        sent: [],
        onProcessing: (_) async => throw StateError('boom'),
      );
      expect(await failing.run(IosBgTaskKind.processing), isFalse);
    });

    test('a worker over budget times out as failure', () async {
      final s = service(
        sent: [],
        onRefresh: (_) => Completer<void>().future,
        refreshBudget: const Duration(milliseconds: 50),
      );
      expect(await s.run(IosBgTaskKind.refresh), isFalse);
    });

    test('runs serialize: refresh and processing never overlap', () async {
      final order = <String>[];
      final s = service(
        sent: [],
        onRefresh: (_) async {
          order.add('refresh-start');
          await Future<void>.delayed(const Duration(milliseconds: 30));
          order.add('refresh-end');
        },
        onProcessing: (_) async => order.add('processing'),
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
      var takes = 0;
      final s = IosBackgroundTaskService(
        sender: (method, args) async {
          sent.add((method, args));
          return switch (method) {
            'bgTaskEnvironment' => const {
              'batteryLevel': 0.8,
              'charging': false,
              'lowPowerMode': false,
              'networkSatisfied': true,
              'networkExpensive': false,
            },
            'bgTaskTakePending' =>
              takes++ == 0
                  ? {'kind': 'processing', 'token': 'tok-1'}
                  : null,
            _ => null,
          };
        },
        gate: _gate,
        onRefresh: (_) async {},
        onProcessing: (_) async => processed++,
        supported: () => true,
      );
      await s.start();
      expect(processed, 1);
      expect(sent.map((e) => e.$1), [
        'bgTaskSchedule',
        'bgTaskTakePending',
        'bgTaskEnvironment',
        'bgTaskComplete',
        'bgTaskTakePending',
      ]);
      final schedule = sent.first.$2 as Map;
      expect(schedule['enabled'], isTrue);
      expect(schedule['wifiOnly'], isTrue);
      final complete = sent[3].$2 as Map;
      expect(complete, {
        'kind': 'processing',
        'token': 'tok-1',
        'success': true,
      });
    });

    test('schedule follows opt-in/Kids/incognito, never inherited', () async {
      for (final gate in [
        _gate(optedIn: false),
        _gate(isKids: true),
        _gate(incognito: true),
      ]) {
        final sent = <(String, Object?)>[];
        await service(sent: sent, gate: gate).syncSchedule();
        expect((sent.single.$2 as Map)['enabled'], isFalse);
      }
      // Identity unknown is not "off": no cancel, no submit.
      final sent = <(String, Object?)>[];
      await service(
        sent: sent,
        gate: _gate(identityLoaded: false),
      ).syncSchedule();
      expect(sent, isEmpty);
    });

    test('native bgTaskRun dispatch; unknown methods/kinds refused', () async {
      var refreshed = 0;
      final s = service(sent: [], onRefresh: (_) async => refreshed++);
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
        onRefresh: (_) async {},
        onProcessing: (_) async {},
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
      var owner = 'account-a';
      final prefs = DownloadPrefs(
        currentProfileId: () => profile,
        ownerId: () => owner,
      );
      expect(prefs.bgTasksEnabled, isFalse);
      expect(prefs.bgWifiOnly, isTrue);
      await prefs.setBgTasksEnabled(true);
      await prefs.setBgWifiOnly(false);
      expect(prefs.bgTasksEnabled, isTrue);
      profile = ProfileId('bob');
      expect(prefs.bgTasksEnabled, isFalse, reason: 'no inheritance');
      expect(prefs.bgWifiOnly, isTrue);
      // Same profile id, different account: no inheritance (M1).
      profile = ProfileId('default');
      owner = 'account-a';
      await prefs.setBgTasksEnabled(true);
      expect(prefs.bgTasksEnabled, isTrue);
      owner = 'account-b';
      expect(prefs.bgTasksEnabled, isFalse, reason: 'cross-account leak');
      // Identity unloaded: opt-in reads off.
      owner = '';
      expect(prefs.bgTasksEnabled, isFalse);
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

  group('review fixes', () {
    IosBackgroundTaskService svc({
      required List<(String, Object?)> sent,
      required IosBgGate Function() gate,
      Future<void> Function(IosBgRunContext)? onRefresh,
      Future<void> Function(IosBgRunContext)? onProcessing,
      Object? Function()? pending,
      Duration refreshBudget = const Duration(seconds: 5),
    }) => IosBackgroundTaskService(
      sender: (method, args) async {
        sent.add((method, args));
        return switch (method) {
          'bgTaskEnvironment' => const {
            'batteryLevel': 0.8,
            'charging': false,
            'lowPowerMode': false,
            'networkSatisfied': true,
            'networkExpensive': false,
          },
          'bgTaskTakePending' => pending?.call(),
          _ => null,
        };
      },
      gate: gate,
      onRefresh: onRefresh ?? (_) async {},
      onProcessing: onProcessing ?? (_) async {},
      supported: () => true,
      refreshBudget: refreshBudget,
    );

    test('H1: cold-launch pickup waits for identity, not discarded', () async {
      final sent = <(String, Object?)>[];
      var identityLoaded = false;
      var refreshed = 0;
      var takes = 0;
      final s = svc(
        sent: sent,
        gate: () => _gate(identityLoaded: identityLoaded),
        onRefresh: (_) async => refreshed++,
        pending: () =>
            takes++ == 0 ? {'kind': 'refresh', 'token': 't1'} : null,
      );
      await s.start();
      expect(refreshed, 0);
      expect(
        sent.where((e) => e.$1 == 'bgTaskTakePending'),
        isEmpty,
        reason: 'parked task must not be taken before identity loads',
      );
      identityLoaded = true;
      await s.onContextChanged();
      expect(refreshed, 1);
      final complete = sent.lastWhere((e) => e.$1 == 'bgTaskComplete').$2
          as Map;
      expect(complete['token'], 't1');
      expect(complete['success'], isTrue);
    });

    test('M3: both pending kinds drain, each with its token', () async {
      final sent = <(String, Object?)>[];
      final ran = <String>[];
      final queue = <Object?>[
        {'kind': 'refresh', 'token': 'tok-r'},
        {'kind': 'processing', 'token': 'tok-p'},
        null,
      ];
      final s = svc(
        sent: sent,
        gate: _gate,
        onRefresh: (_) async => ran.add('refresh'),
        onProcessing: (_) async => ran.add('processing'),
        pending: () => queue.removeAt(0),
      );
      await s.start();
      expect(ran, ['refresh', 'processing']);
      final tokens = [
        for (final e in sent.where((e) => e.$1 == 'bgTaskComplete'))
          (e.$2 as Map)['token'],
      ];
      expect(tokens, ['tok-r', 'tok-p']);
    });

    test('M4: timeout cancels the worker context', () async {
      IosBgRunContext? seen;
      final s = svc(
        sent: [],
        gate: _gate,
        refreshBudget: const Duration(milliseconds: 30),
        onRefresh: (context) async {
          seen = context;
          await Completer<void>().future;
        },
      );
      expect(await s.run(IosBgTaskKind.refresh), isFalse);
      expect(seen!.isCancelled, isTrue);
    });

    test('H3: wait holds until idle, gate close pauses', () async {
      var active = true;
      var paused = false;
      final context = IosBgRunContext(
        deadline: DateTime.now().add(const Duration(seconds: 5)),
      );
      final waiting = iosBgWaitForDownloads(
        context: context,
        hasActiveDownloads: () => active,
        currentHold: () async => IosBgHold.none,
        pollInterval: const Duration(milliseconds: 10),
      );
      await Future<void>.delayed(const Duration(milliseconds: 40));
      active = false;
      expect(await waiting, isTrue);

      final held = await iosBgWaitForDownloads(
        context: IosBgRunContext(
          deadline: DateTime.now().add(const Duration(seconds: 5)),
        ),
        hasActiveDownloads: () => true,
        currentHold: () async => IosBgHold.waitingWifi,
        onHold: () async => paused = true,
        pollInterval: const Duration(milliseconds: 10),
      );
      expect(held, isFalse);
      expect(paused, isTrue);
    });

    test('M2+M4: checker deadline caps fetch, no smart trigger', () async {
      final dir = await Directory.systemTemp.createTemp('bgdeadline');
      Hive.init(dir.path);
      await SubscriptionStore.init();
      final store = SubscriptionStore();
      await store.add(_sub('ani:ok'));
      var smartCalls = 0;
      final checker = SubscriptionChecker(_Repo(), store)
        ..onEpisodes = (_, _) => smartCalls++;
      await checker.checkAll(
        deadline: DateTime.now().add(const Duration(seconds: 5)),
        notifySmart: false,
      );
      expect(smartCalls, 0, reason: 'refresh must not enqueue downloads');
      // Already-expired deadline: nothing fetched, nothing counted.
      final repo = _Repo();
      await SubscriptionChecker(repo, store).checkAll(
        deadline: DateTime.now().subtract(const Duration(seconds: 1)),
      );
      expect(repo.asked, isEmpty);
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('journal profile filter fails closed (LOW)', () {
      expect(hlsJobAllowedForProfile({'profileId': null}, 'alice'), isTrue);
      expect(hlsJobAllowedForProfile({'profileId': 'alice'}, 'alice'), isTrue);
      expect(hlsJobAllowedForProfile({'profileId': 'bob'}, 'alice'), isFalse);
      expect(hlsJobAllowedForProfile({}, 'alice'), isFalse);
      expect(hlsJobAllowedForProfile({'profileId': 'bob'}, null), isTrue);
    });

    test('M5: plugin legacy identifier absent, onBackground inert', () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, isNot(contains('dev.flutter.background.refresh')));
      final service = File(
        'lib/core/download/download_service.dart',
      ).readAsStringSync();
      expect(service, contains('onBackground: null'));
    });

    test('F6: native resubmit conditional, disarm, deferred', () {
      final swift = File(
        'apple/AppleCompanionServices.swift',
      ).readAsStringSync();
      expect(swift, contains('scheduleEnabled == true'));
      expect(swift, contains('getPendingTaskRequests'));
      expect(swift, contains('"bgTaskDisarm"'));
      expect(swift, contains('pickupArmed = false'));
      expect(swift, contains('"deferred"'));
      // No unconditional resubmit in the delivery handler.
      final handle = swift.indexOf('private static func handle(');
      final dispatch = swift.indexOf('private static func dispatchIfReady');
      expect(
        swift.substring(handle, dispatch),
        isNot(contains('submit(kind:')),
      );
    });

    test('LOW: Kids profile gets no background tiles', () {
      final privacy = File(
        'lib/features/settings/settings_privacy.dart',
      ).readAsStringSync();
      expect(privacy, contains('_bgTilesVisible'));
      expect(privacy, contains('activeProfile.isKids'));
    });
  });

  group('fix2 re-review', () {
    IosBackgroundTaskService svc2({
      required List<(String, Object?)> sent,
      required IosBgGate Function() gate,
      Future<void> Function(IosBgRunContext)? onRefresh,
      Future<void> Function(IosBgRunContext)? onProcessing,
      Object? Function()? pending,
    }) => IosBackgroundTaskService(
      sender: (method, args) async {
        sent.add((method, args));
        return switch (method) {
          'bgTaskEnvironment' => const {
            'batteryLevel': 0.8,
            'charging': false,
            'lowPowerMode': false,
            'networkSatisfied': true,
            'networkExpensive': false,
          },
          'bgTaskTakePending' => pending?.call(),
          _ => null,
        };
      },
      gate: gate,
      onRefresh: onRefresh ?? (_) async {},
      onProcessing: onProcessing ?? (_) async {},
      supported: () => true,
    );

    test(
      'F1 HIGH boot production order: start before first load, '
      'pickup after loadForUser despite no contextRevision bump',
      () async {
        final dir = await Directory.systemTemp.createTemp('bgboot');
        Hive.init(dir.path);
        await ViewerProfileStore.init();
        final store = ViewerProfileStore(
          themeApplier: (_) async {},
        );
        final sent = <(String, Object?)>[];
        var refreshed = 0;
        var takes = 0;
        final s = svc2(
          sent: sent,
          gate: () => _gate(
            identityLoaded: store.isLoadedForCurrentUser,
            identityKey: '${store.ownerKey}:${store.dataProfileId}',
          ),
          onRefresh: (_) async => refreshed++,
          pending: () =>
              takes++ == 0 ? {'kind': 'refresh', 'token': 'boot1'} : null,
        );
        // Injector wiring (production order): listeners first,
        // start() inside initDependencies, loadForUser after.
        store.contextRevision.addListener(
          () => unawaited(s.onContextChanged()),
        );
        store.identityRevision.addListener(
          () => unawaited(s.onContextChanged()),
        );
        await s.start();
        expect(refreshed, 0);
        expect(
          sent.where((e) => e.$1 == 'bgTaskTakePending'),
          isEmpty,
          reason: 'identity not loaded yet',
        );
        await store.loadForUser(attemptRemote: false);
        expect(
          store.contextRevision.value,
          0,
          reason: 'first load deliberately does not bump it',
        );
        for (var i = 0; i < 50 && refreshed == 0; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(refreshed, 1, reason: 'pickup released by first load');
        final complete =
            sent.lastWhere((e) => e.$1 == 'bgTaskComplete').$2 as Map;
        expect(complete['token'], 'boot1');
        expect(complete['success'], isTrue);
        await Hive.close();
        await dir.delete(recursive: true);
      },
    );

    test('F5 profile change mid-run cancels + disarms', () async {
      final sent = <(String, Object?)>[];
      var key = 'acct:alice';
      IosBgRunContext? seen;
      final started = Completer<void>();
      final s = svc2(
        sent: sent,
        gate: () => _gate(identityKey: key),
        onProcessing: (context) async {
          seen = context;
          started.complete();
          while (!context.isCancelled) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
        },
      );
      final running = s.run(IosBgTaskKind.processing);
      await started.future;
      key = 'acct:bob';
      await s.onContextChanged();
      expect(seen!.isCancelled, isTrue);
      expect(await running, isFalse);
      expect(sent.map((e) => e.$1), contains('bgTaskDisarm'));
    });

    test('F5 same-identity reload does not cancel a run', () async {
      var key = 'acct:alice';
      IosBgRunContext? seen;
      final started = Completer<void>();
      final release = Completer<void>();
      final s = svc2(
        sent: [],
        gate: () => _gate(identityKey: key),
        onProcessing: (context) async {
          seen = context;
          started.complete();
          await release.future;
        },
      );
      final running = s.run(IosBgTaskKind.processing);
      await started.future;
      await s.onContextChanged();
      expect(seen!.isCancelled, isFalse);
      release.complete();
      expect(await running, isTrue);
    });

    test('F5 opt-out sync cancels the run in flight', () async {
      var optedIn = true;
      IosBgRunContext? seen;
      final started = Completer<void>();
      final s = svc2(
        sent: [],
        gate: () => _gate(optedIn: optedIn, identityKey: 'a:alice'),
        onRefresh: (context) async {
          seen = context;
          started.complete();
          while (!context.isCancelled) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
        },
      );
      final running = s.run(IosBgTaskKind.refresh);
      await started.future;
      optedIn = false;
      await s.syncSchedule();
      expect(seen!.isCancelled, isTrue);
      expect(await running, isFalse);
    });

    test('F6 dispatch into unloaded identity defers, not consumes',
        () async {
      final s = svc2(
        sent: [],
        gate: () => _gate(identityLoaded: false),
      );
      expect(
        await s.handleNativeCall(
          const MethodCall('bgTaskRun', {'kind': 'refresh', 'token': 't'}),
        ),
        'deferred',
      );
    });

    test('F4 wait pauses on deadline/cancel, not only gate hold',
        () async {
      var paused = 0;
      final context = IosBgRunContext(
        deadline: DateTime.now().add(const Duration(seconds: 5)),
      )..cancel();
      final held = await iosBgWaitForDownloads(
        context: context,
        hasActiveDownloads: () => true,
        currentHold: () async => IosBgHold.none,
        onHold: () async => paused++,
        pollInterval: const Duration(milliseconds: 10),
        pauseGrace: Duration.zero,
      );
      expect(held, isFalse);
      expect(paused, 1);
    });

    test('F3 journal marker fail-closed + clear only-if-mine',
        () async {
      final dir = await Directory.systemTemp.createTemp('bgjournal');
      final journal = HlsDownloadJournal(dir);
      expect(await journal.allowedProfile(), isNull);
      expect(await journal.setAllowedProfile('alice'), isTrue);
      expect(await journal.allowedProfile(), 'alice');
      // Stale window clearing for bob must not clear alice's.
      await journal.setAllowedProfile(null, onlyIfProfile: 'bob');
      expect(await journal.allowedProfile(), 'alice');
      await journal.setAllowedProfile(null, onlyIfProfile: 'alice');
      expect(await journal.allowedProfile(), isNull);
      // Corrupt/empty marker denies everything, manual included.
      await File('${dir.path}/allowed-profile.txt').writeAsString('');
      expect(await journal.allowedProfile(), hlsJournalDenyAllProfile);
      expect(
        hlsJobAllowedForProfile(
          {'profileId': null},
          hlsJournalDenyAllProfile,
        ),
        isFalse,
      );
      expect(await journal.setAllowedProfile(''), isFalse);
      await dir.delete(recursive: true);
    });

    test('F4 checker: cancel during fetch, no count/smart after',
        () async {
      final dir = await Directory.systemTemp.createTemp('bgcheck2');
      Hive.init(dir.path);
      await SubscriptionStore.init();
      final store = SubscriptionStore();
      await store.add(_sub('ani:ok'));
      var cancelled = false;
      var smartCalls = 0;
      final checker = SubscriptionChecker(_Repo(), store)
        ..onEpisodes = (_, _) => smartCalls++;
      // Cancel flips before the sweep: nothing fetched.
      cancelled = true;
      await checker.checkAll(isCancelled: () => cancelled);
      expect(smartCalls, 0);
      expect(store.all().single.lastCount, 1);
      await Hive.close();
      await dir.delete(recursive: true);
    });
  });
  group('fix3 re-review2', () {
    test('MEDIUM environment read is deadline-capped: hanging '
        'bridge starts no work after the deadline', () async {
      var ran = false;
      final s = IosBackgroundTaskService(
        sender: (method, args) => Completer<Object?>().future,
        gate: _gate,
        onRefresh: (_) async => ran = true,
        onProcessing: (_) async => ran = true,
        supported: () => true,
        refreshBudget: const Duration(milliseconds: 50),
      );
      final watch = Stopwatch()..start();
      expect(await s.run(IosBgTaskKind.refresh), isFalse);
      expect(ran, isFalse, reason: 'work must not start post-deadline');
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)),
          reason: 'run must not park on a hanging environment read');
    });

    test('MEDIUM wait: hanging hold read pauses at the deadline',
        () async {
      var paused = 0;
      final held = await iosBgWaitForDownloads(
        context: IosBgRunContext(
          deadline:
              DateTime.now().add(const Duration(milliseconds: 50)),
        ),
        hasActiveDownloads: () => true,
        currentHold: () => Completer<IosBgHold>().future,
        onHold: () async => paused++,
        pollInterval: const Duration(milliseconds: 10),
        pauseGrace: Duration.zero,
      );
      expect(held, isFalse);
      expect(paused, 1);
    });

    test('MEDIUM currentHold with context: hanging environment '
        'holds fail-closed', () async {
      final s = IosBackgroundTaskService(
        sender: (method, args) => Completer<Object?>().future,
        gate: _gate,
        onRefresh: (_) async {},
        onProcessing: (_) async {},
        supported: () => true,
      );
      final hold = await s.currentHold(
        IosBgTaskKind.processing,
        context: IosBgRunContext(
          deadline:
              DateTime.now().add(const Duration(milliseconds: 50)),
        ),
      );
      expect(hold, IosBgHold.environmentUnknown);
    });

    test('MEDIUM processing window flag only inside the worker',
        () async {
      late IosBackgroundTaskService s;
      bool? duringProcessing;
      bool? duringRefresh;
      s = IosBackgroundTaskService(
        sender: (method, args) async => const {
          'batteryLevel': 0.8,
          'charging': false,
          'lowPowerMode': false,
          'networkSatisfied': true,
          'networkExpensive': false,
        },
        gate: _gate,
        onRefresh: (_) async =>
            duringRefresh = s.isProcessingWindowActive,
        onProcessing: (_) async =>
            duringProcessing = s.isProcessingWindowActive,
        supported: () => true,
      );
      expect(s.isProcessingWindowActive, isFalse);
      await s.run(IosBgTaskKind.processing);
      expect(duringProcessing, isTrue);
      expect(s.isProcessingWindowActive, isFalse);
      await s.run(IosBgTaskKind.refresh);
      expect(duringRefresh, isFalse,
          reason: 'refresh is not a download window');
      // Injector gate reads the window, not mere opt-in.
      final injector =
          File('lib/core/di/injector.dart').readAsStringSync();
      expect(injector, contains('isProcessingWindowActive'));
      expect(
        injector,
        isNot(contains('return sl<DownloadPrefs>().bgTasksEnabled')),
      );
    });

    test('LOW identity+context double bump coalesces to one pass',
        () async {
      final sent = <(String, Object?)>[];
      final s = IosBackgroundTaskService(
        sender: (method, args) async {
          sent.add((method, args));
          return null;
        },
        gate: _gate,
        onRefresh: (_) async {},
        onProcessing: (_) async {},
        supported: () => true,
      );
      // identityRevision + contextRevision bump synchronously
      // on an identity-replacing load; both listeners fire.
      final a = s.onContextChanged();
      final b = s.onContextChanged();
      await Future.wait([a, b]);
      expect(sent.where((e) => e.$1 == 'bgTaskDisarm'), hasLength(1));
      expect(sent.where((e) => e.$1 == 'bgTaskSchedule'), hasLength(1));
      // A later, separate change still gets its own pass.
      await s.onContextChanged();
      expect(sent.where((e) => e.$1 == 'bgTaskDisarm'), hasLength(2));
    });

    test('LOW scheduleEnabled persisted for cold launch', () {
      final swift = File(
        'apple/AppleCompanionServices.swift',
      ).readAsStringSync();
      expect(swift, contains('hutatsu.bgTask.scheduleEnabled'));
      expect(swift, contains('UserDefaults.standard.object'));
      expect(swift, contains('UserDefaults.standard.set'));
      expect(swift, contains('scheduleEnabled == true'));
    });

    test('HIGH2+LOW pause markers wired manager/isolate, MP4 '
        'partial-pause fallback', () {
      final manager = File(
        'lib/core/download/download_manager.dart',
      ).readAsStringSync();
      expect(manager, contains('hlsJobMayAutoResume'));
      expect(manager, contains('background: true'));
      expect(manager, contains('hlsPauseKindUser'));
      expect(manager, contains("'resumeIds'"));
      // MP4: unpausable native task is cancelled so bytes
      // stop, and its canceled update cannot eat the pause.
      expect(manager, contains('pauseAttempted'));
      expect(manager, contains('cancelTaskWithId(rec.id)'));
      final service = File(
        'lib/core/download/download_service.dart',
      ).readAsStringSync();
      expect(service, contains('hlsJobUserPaused'));
      expect(service, contains('hlsJobBackgroundPaused'));
      expect(service, contains('resumeIds'));
    });
  });
}
