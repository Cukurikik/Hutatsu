// Pub.dev background_fetch round: the package was rejected as a
// duplicate scheduler; these pin the gate that closed the real
// gap — the Android WorkManager CS mirror carried no Kids /
// incognito / identity / NSFW gate and stayed armed across
// profile switches.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/background/background_refresh_gate.dart';
import 'package:hutatsu/core/notify/cs_notify.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

BackgroundRefreshGate _gate({
  bool identityLoaded = true,
  bool isKids = false,
  bool incognito = false,
  bool adultSourcesEnabled = false,
  Set<SourceId> knownSafe = const {SourceId('cs:SafeApi')},
  Set<SourceId> nsfw = const {SourceId('cs:AdultApi')},
}) => BackgroundRefreshGate(
  identityLoaded: identityLoaded,
  isKids: isKids,
  incognito: incognito,
  adultSourcesEnabled: adultSourcesEnabled,
  knownSafeSourceIds: knownSafe,
  nsfwSourceIds: nsfw,
);

Subscription _sub(String sourceId, {String title = 'Show'}) => Subscription(
  sourceId: SourceId(sourceId),
  url: WebUrl('https://example.invalid/$sourceId'),
  title: title,
);

void main() {
  group('backgroundRefreshHold', () {
    test('loaded adult profile, incognito off: no hold', () {
      expect(backgroundRefreshHold(_gate()), BackgroundRefreshHold.none);
    });

    test('unloaded identity holds first, even for Kids', () {
      expect(
        backgroundRefreshHold(_gate(identityLoaded: false, isKids: true)),
        BackgroundRefreshHold.identityNotLoaded,
      );
    });

    test('Kids holds', () {
      expect(
        backgroundRefreshHold(_gate(isKids: true)),
        BackgroundRefreshHold.kids,
      );
    });

    test('incognito holds', () {
      expect(
        backgroundRefreshHold(_gate(incognito: true)),
        BackgroundRefreshHold.incognito,
      );
    });
  });

  group('backgroundRefreshMirror', () {
    final safe = _sub('cs:SafeApi');
    final adult = _sub('cs:AdultApi', title: 'Adult Show');
    final unknown = _sub('cs:GoneApi');
    final nonCs = _sub('aniyomi:123');

    test('only proven-safe cs sources mirror by default', () {
      expect(
        backgroundRefreshMirror([safe, adult, unknown, nonCs], _gate()),
        [safe],
      );
    });

    test('adult source mirrors only behind the toggle', () {
      expect(
        backgroundRefreshMirror(
          [safe, adult],
          _gate(adultSourcesEnabled: true),
        ),
        [safe, adult],
      );
    });

    test('adult toggle never overrides Kids/incognito/identity', () {
      for (final gate in [
        _gate(isKids: true, adultSourcesEnabled: true),
        _gate(incognito: true, adultSourcesEnabled: true),
        _gate(identityLoaded: false, adultSourcesEnabled: true),
      ]) {
        expect(backgroundRefreshMirror([safe, adult], gate), isEmpty);
      }
    });

    test('nsfw flag vetoes a safe claim without the toggle', () {
      final gate = _gate(
        knownSafe: const {SourceId('cs:SafeApi'), SourceId('cs:AdultApi')},
      );
      expect(backgroundRefreshMirror([adult], gate), isEmpty);
    });

    test('empty allowlist (providers not loaded) mirrors nothing', () {
      expect(
        backgroundRefreshMirror([safe], _gate(knownSafe: const {})),
        isEmpty,
      );
    });
  });

  group('CsNotify gate wiring', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final channel = CsNotify.channelForTest;
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      CsNotify.gateProvider = null;
      CsNotify.resetMirrorSignatureForTest();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return null;
          });
    });

    tearDown(() {
      CsNotify.gateProvider = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('no gate provider: mirror fails closed (empty, disarm)', () async {
      await CsNotify.sync(
        [_sub('cs:SafeApi')],
        platform: const PlatformInfo.android(),
      );
      expect(calls, hasLength(1));
      expect(calls.single.method, 'syncSubscriptions');
      expect((calls.single.arguments as Map)['subs'], isEmpty);
    });

    test('Kids gate mirrors nothing and checkNow is held', () async {
      CsNotify.gateProvider = () => _gate(isKids: true);
      await CsNotify.sync(
        [_sub('cs:SafeApi')],
        platform: const PlatformInfo.android(),
      );
      await CsNotify.checkNow(platform: const PlatformInfo.android());
      expect(calls.map((c) => c.method), ['syncSubscriptions']);
      expect((calls.single.arguments as Map)['subs'], isEmpty);
    });

    test('open gate mirrors safe only; unchanged mirror deduped', () async {
      CsNotify.gateProvider = () => _gate();
      final subs = [_sub('cs:SafeApi'), _sub('cs:AdultApi')];
      await CsNotify.sync(subs, platform: const PlatformInfo.android());
      await CsNotify.sync(subs, platform: const PlatformInfo.android());
      expect(calls, hasLength(1));
      final sent = (calls.single.arguments as Map)['subs'] as List;
      expect(sent, hasLength(1));
      expect((sent.single as Map)['apiName'], 'SafeApi');
    });

    test('gate closing after an open mirror sends the disarm', () async {
      CsNotify.gateProvider = () => _gate();
      await CsNotify.sync(
        [_sub('cs:SafeApi')],
        platform: const PlatformInfo.android(),
      );
      CsNotify.gateProvider = () => _gate(incognito: true);
      await CsNotify.sync(
        [_sub('cs:SafeApi')],
        platform: const PlatformInfo.android(),
      );
      expect(calls, hasLength(2));
      expect((calls.last.arguments as Map)['subs'], isEmpty);
    });

    test('checkNow enqueues only under an open gate', () async {
      CsNotify.gateProvider = () => _gate();
      await CsNotify.checkNow(platform: const PlatformInfo.android());
      expect(calls.map((c) => c.method), ['checkSubscriptionsNow']);
    });

    test('off Android nothing is sent', () async {
      CsNotify.gateProvider = () => _gate();
      await CsNotify.sync(
        [_sub('cs:SafeApi')],
        platform: const PlatformInfo.ios(),
      );
      await CsNotify.checkNow(platform: const PlatformInfo.ios());
      expect(calls, isEmpty);
    });
  });
}
