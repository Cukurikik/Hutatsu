// Detail funnel: closed-enum events behind both Firebase gates.
// Guest/unknown/Kids/incognito/either opt-out must emit zero events
// and touch neither SDK; parameters carry enum names only.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/analytics/analytics.dart';
import 'package:hutatsu/core/analytics/detail_funnel.dart';
import 'package:hutatsu/core/logging/observability.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';

class _FakeBackend implements AnalyticsBackend {
  final List<String> calls = [];

  /// When set, funnel sends block on this gate inside the backend,
  /// so later funnel events stay queued behind the blocked send.
  Completer<void>? funnelGate;

  @override
  Future<void> setConsent({required bool analytics}) async =>
      calls.add('consent:$analytics');
  @override
  Future<void> setCollectionEnabled(bool enabled) async =>
      calls.add('collection:$enabled');
  @override
  Future<void> clearUserId() async => calls.add('clearUserId');
  @override
  Future<void> resetData() async => calls.add('reset');
  @override
  Future<void> logScreenView(String screenName) async =>
      calls.add('screen:$screenName');
  @override
  Future<void> logDetailFunnel(DetailFunnelEvent event) async {
    final gate = funnelGate;
    if (gate != null) await gate.future;
    calls.add('funnel:${event.breadcrumb}');
  }

  List<String> get funnelCalls =>
      calls.where((c) => c.startsWith('funnel:')).toList();
}

AnalyticsGate _gate({
  bool firebaseReady = true,
  bool identityLoaded = true,
  bool signedIn = true,
  bool isKids = false,
  bool incognito = false,
  bool optedOut = false,
}) => AnalyticsGate(
  firebaseReady: firebaseReady,
  identityLoaded: identityLoaded,
  signedIn: signedIn,
  isKids: isKids,
  incognito: incognito,
  optedOut: optedOut,
  identityKey: signedIn ? 'account-a:adult' : null,
);

const _event = DetailFunnelEvent(
  action: DetailFunnelAction.play,
  outcome: DetailFunnelOutcome.success,
  category: DetailFunnelCategory.anime,
  surface: DetailFunnelSurface.phone,
  origin: DetailFunnelOrigin.hero,
);

void main() {
  late _FakeBackend backend;
  late List<String> notes;
  late List<(String, String)> keys;

  setUp(() {
    backend = _FakeBackend();
    Analytics.configureForTest(backend);
    DetailFunnel.resetForTest();
    notes = [];
    keys = [];
    Observability.overrideSinksForTest(
      note: notes.add,
      setKey: (k, v) => keys.add((k, v)),
    );
  });

  tearDown(() {
    Analytics.resetForTest();
    DetailFunnel.resetForTest();
    Observability.resetSinksForTest();
  });

  group('closed vocabulary', () {
    test('parameters are exactly the five enum names', () {
      expect(DetailFunnelEvent.eventName, 'detail_funnel');
      expect(_event.parameters, {
        'action': 'play',
        'outcome': 'success',
        'content_category': 'anime',
        'surface': 'phone',
        'origin': 'hero',
      });
      expect(_event.breadcrumb, 'detail_funnel=play:success:anime:phone:hero');
    });

    test('category mapping is enum-to-enum, movie is film', () {
      expect(
        detailFunnelCategory(ProviderType.anime),
        DetailFunnelCategory.anime,
      );
      expect(
        detailFunnelCategory(ProviderType.movie),
        DetailFunnelCategory.film,
      );
      expect(
        detailFunnelCategory(ProviderType.manga),
        DetailFunnelCategory.manga,
      );
      expect(
        detailFunnelCategory(ProviderType.novel),
        DetailFunnelCategory.novel,
      );
    });

    test('breadcrumb sink emits the static string and no custom key', () {
      Observability.detailFunnel(_event);
      expect(notes, ['detail_funnel=play:success:anime:phone:hero']);
      expect(keys, isEmpty);
    });
  });

  group('gate truth table', () {
    test('only all-allowed emits; breadcrumb also needs CrashReports', () {
      for (final gateAllowed in [true, false]) {
        for (final applied in [true, false]) {
          for (final crashOptedOut in [true, false]) {
            for (final crashEnabled in [true, false]) {
              final d = DetailFunnel.decide(
                analyticsGateAllowed: gateAllowed,
                analyticsAppliedOpen: applied,
                crashOptedOut: crashOptedOut,
                crashReportsEnabled: crashEnabled,
              );
              final analytics = gateAllowed && applied && !crashOptedOut;
              expect(d.analytics, analytics);
              expect(d.breadcrumb, analytics && crashEnabled);
            }
          }
        }
      }
    });
  });

  group('dispatch', () {
    test('allowed adult emits exactly one event', () async {
      DetailFunnel.crashOptedOutReader = () => false;
      await Analytics.sync(_gate());
      expect(Analytics.enabled, isTrue);
      DetailFunnel.record(_event);
      await Future<void>.delayed(Duration.zero);
      expect(backend.funnelCalls, [
        'funnel:detail_funnel=play:success:anime:phone:hero',
      ]);
      // CrashReports is not live in tests, so no breadcrumb is sent
      // to a disabled crash SDK.
      expect(notes, isEmpty);
    });

    test(
      'guest, unknown, Kids, incognito and opt-out emit zero events',
      () async {
        DetailFunnel.crashOptedOutReader = () => false;
        for (final gate in [
          _gate(signedIn: false),
          _gate(identityLoaded: false),
          _gate(isKids: true),
          _gate(incognito: true),
          _gate(optedOut: true),
          _gate(firebaseReady: false),
        ]) {
          backend.calls.clear();
          await Analytics.sync(gate);
          DetailFunnel.record(_event);
          await Future<void>.delayed(Duration.zero);
          expect(backend.funnelCalls, isEmpty, reason: '${gate.reason}');
          expect(notes, isEmpty, reason: '${gate.reason}');
        }
      },
    );

    test('crashlytics opt-out, unwired reader and throwing reader '
        'all emit zero events', () async {
      await Analytics.sync(_gate());
      expect(Analytics.enabled, isTrue);

      // Unwired reader (injector has not run) fails closed.
      DetailFunnel.record(_event);
      DetailFunnel.crashOptedOutReader = () => true;
      DetailFunnel.record(_event);
      DetailFunnel.crashOptedOutReader = () => throw StateError('boom');
      DetailFunnel.record(_event);
      await Future<void>.delayed(Duration.zero);
      expect(backend.funnelCalls, isEmpty);
      expect(notes, isEmpty);
    });

    test('event queued before opt-out is dropped, never uploaded', () async {
      DetailFunnel.crashOptedOutReader = () => false;
      await Analytics.sync(_gate());
      DetailFunnel.record(_event);
      // Opt-out lands before the queued operation runs.
      final closing = Analytics.sync(_gate(optedOut: true));
      await closing;
      await Future<void>.delayed(Duration.zero);
      expect(backend.funnelCalls, isEmpty);
    });

    // Reviewer probe: backend blocked, event queued behind the
    // blocked send, Crashlytics opt-out flips, backend released.
    // The queued event must never reach the backend.
    test('event queued behind a blocked backend is dropped when the '
        'crash opt-out flips before release', () async {
      var crashOptedOut = false;
      DetailFunnel.crashOptedOutReader = () => crashOptedOut;
      await Analytics.sync(_gate());
      backend.funnelGate = Completer<void>();
      // Blocker: enters the backend and waits there.
      DetailFunnel.record(_event);
      await Future<void>.delayed(Duration.zero);
      // Probe: queued behind the blocker.
      const probe = DetailFunnelEvent(
        action: DetailFunnelAction.download,
        outcome: DetailFunnelOutcome.failure,
        category: DetailFunnelCategory.anime,
        surface: DetailFunnelSurface.phone,
        origin: DetailFunnelOrigin.hero,
      );
      DetailFunnel.record(probe);
      crashOptedOut = true;
      backend.funnelGate!.complete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(backend.funnelCalls, [
        'funnel:detail_funnel=play:success:anime:phone:hero',
      ]);
    });

    test('flip-back before release does not resurrect a queued event',
        () async {
      var crashOptedOut = false;
      DetailFunnel.crashOptedOutReader = () => crashOptedOut;
      await Analytics.sync(_gate());
      backend.funnelGate = Completer<void>();
      DetailFunnel.record(_event);
      await Future<void>.delayed(Duration.zero);
      const probe = DetailFunnelEvent(
        action: DetailFunnelAction.download,
        outcome: DetailFunnelOutcome.failure,
        category: DetailFunnelCategory.anime,
        surface: DetailFunnelSurface.phone,
        origin: DetailFunnelOrigin.hero,
      );
      DetailFunnel.record(probe);
      // Flip on (injector listener invalidates the queue), then
      // back off before the backend drains.
      crashOptedOut = true;
      DetailFunnel.crashOptOutChanged();
      crashOptedOut = false;
      backend.funnelGate!.complete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(backend.funnelCalls, [
        'funnel:detail_funnel=play:success:anime:phone:hero',
      ]);
    });
  });

  group('attempt pairing', () {
    test('run settles success only after the handoff completes', () async {
      final outcomes = <DetailFunnelOutcome>[];
      final attempt = DetailFunnelAttempt.withRecorder(outcomes.add);
      final gate = Completer<void>();
      final running = attempt.run(() => gate.future);
      await Future<void>.delayed(Duration.zero);
      expect(outcomes, [DetailFunnelOutcome.started]);
      gate.complete();
      await running;
      expect(outcomes, [
        DetailFunnelOutcome.started,
        DetailFunnelOutcome.success,
      ]);
    });

    test('run throw settles failure alone and rethrows', () async {
      final outcomes = <DetailFunnelOutcome>[];
      final attempt = DetailFunnelAttempt.withRecorder(outcomes.add);
      await expectLater(
        attempt.run(() async => throw StateError('launch failed')),
        throwsStateError,
      );
      expect(outcomes, [
        DetailFunnelOutcome.started,
        DetailFunnelOutcome.failure,
      ]);
    });

    test('exactly one terminal outcome: later settles are ignored', () {
      final outcomes = <DetailFunnelOutcome>[];
      final attempt = DetailFunnelAttempt.withRecorder(outcomes.add);
      attempt.settle(DetailFunnelOutcome.cancelled);
      attempt.settle(DetailFunnelOutcome.success);
      attempt.settle(DetailFunnelOutcome.failure);
      expect(outcomes, [
        DetailFunnelOutcome.started,
        DetailFunnelOutcome.cancelled,
      ]);
      expect(attempt.isSettled, isTrue);
    });

    test('track settles success only once the enqueue completes', () async {
      final outcomes = <DetailFunnelOutcome>[];
      final attempt = DetailFunnelAttempt.withRecorder(outcomes.add);
      final gate = Completer<void>();
      attempt.track(gate.future);
      await Future<void>.delayed(Duration.zero);
      expect(outcomes, [DetailFunnelOutcome.started]);
      gate.complete();
      await Future<void>.delayed(Duration.zero);
      expect(outcomes, [
        DetailFunnelOutcome.started,
        DetailFunnelOutcome.success,
      ]);
    });

    test('track enqueue throw settles failure alone', () async {
      final outcomes = <DetailFunnelOutcome>[];
      final attempt = DetailFunnelAttempt.withRecorder(outcomes.add);
      final errors = <Object>[];
      await runZonedGuarded(
        () async {
          attempt.track(Future<void>.error(StateError('enqueue failed')));
          await Future<void>.delayed(Duration.zero);
        },
        (error, stack) => errors.add(error),
      );
      expect(outcomes, [
        DetailFunnelOutcome.started,
        DetailFunnelOutcome.failure,
      ]);
      // The error still reaches the zone, as the bare unawaited
      // enqueue did before.
      expect(errors, hasLength(1));
    });
  });

  group('crashlytics opt-out pref', () {
    late Directory directory;
    setUp(() async {
      directory = await Directory.systemTemp.createTemp('funnel_prefs');
      Hive.init(directory.path);
      await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
    });
    tearDown(() async {
      await Hive.close();
      await directory.delete(recursive: true);
    });

    test('defaults off, persists, corrupt value fails closed', () async {
      final prefs = PlaybackPrefs();
      expect(prefs.crashlyticsOptOut, isFalse);
      await prefs.setCrashlyticsOptOut(true);
      expect(PlaybackPrefs().crashlyticsOptOut, isTrue);
      await Hive.box<dynamic>(
        PlaybackPrefs.boxName,
      ).put('crashlyticsOptOut', 'yes');
      expect(PlaybackPrefs().crashlyticsOptOut, isTrue);
    });
  });

  group('source sweep', () {
    test('funnel hooks live only on Detail surfaces', () {
      final libFiles = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));
      final sites = <String>[];
      for (final f in libFiles) {
        final code = f
            .readAsStringSync()
            .split('\n')
            .where((l) => !l.trimLeft().startsWith('//'))
            .join('\n');
        if (code.contains('DetailFunnel.recordDetail') ||
            code.contains('DetailFunnel.record(') ||
            code.contains('DetailFunnelAttempt(')) {
          sites.add(f.path.replaceAll(r'\', '/'));
        }
      }
      expect(sites.toSet(), {
        'lib/core/analytics/detail_funnel.dart',
        'lib/features/detail/detail_download_actions.dart',
        'lib/features/detail/detail_playback_actions.dart',
        'lib/features/detail/detail_player_picker.dart',
        'lib/features/detail/detail_screen.dart',
        'lib/features/detail/detail_screen_tv.dart',
        'lib/features/detail/detail_title_actions.dart',
      });
    });

    test('no funnel call site passes a title, id or url', () {
      for (final path in [
        'lib/features/detail/detail_download_actions.dart',
        'lib/features/detail/detail_playback_actions.dart',
        'lib/features/detail/detail_player_picker.dart',
        'lib/features/detail/detail_screen.dart',
        'lib/features/detail/detail_screen_tv.dart',
        'lib/features/detail/detail_title_actions.dart',
      ]) {
        final source = File(path).readAsStringSync();
        for (final m in RegExp(
          r'(?:DetailFunnel\.recordDetail|DetailFunnelAttempt)\(([^)]*)\)',
          dotAll: true,
        ).allMatches(source)) {
          final args = m.group(1)!;
          expect(args, isNot(contains('title')), reason: path);
          expect(args, isNot(contains('.id')), reason: path);
          expect(args, isNot(contains('url')), reason: path);
        }
      }
    });
  });
}
