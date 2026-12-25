// Siklus131 RB4 durian: CsNotify mirror signature must cover the
// exact payload. The old signature joined apiName|url|title per
// line without lastCount, so (1) a provider title containing a
// newline/pipe could collide two different mirrors into one
// signature and the new mirror never reached native, and (2) a
// lastCount-only advance (Dart sweep saw the new episode) was
// deduped away in-session, leaving the native worker baseline
// stale to alert the same episode again.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/background/background_refresh_gate.dart';
import 'package:hutatsu/core/notify/cs_notify.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Subscription _sub(
  String sourceId,
  String url, {
  String title = 'Show',
  int lastCount = 0,
}) =>
    Subscription(
      sourceId: SourceId(sourceId),
      url: WebUrl(url),
      title: title,
      lastCount: lastCount,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final channel = CsNotify.channelForTest;
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    CsNotify.resetMirrorSignatureForTest();
    CsNotify.gateProvider = () => const BackgroundRefreshGate(
          identityLoaded: true,
          isKids: false,
          incognito: false,
          adultSourcesEnabled: false,
          knownSafeSourceIds: {SourceId('cs:SafeApi'), SourceId('cs:OtherApi')},
          nsfwSourceIds: {},
        );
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

  test('lastCount-only advance is re-mirrored, not deduped', () async {
    await CsNotify.sync(
      [_sub('cs:SafeApi', 'https://a.invalid/x', lastCount: 3)],
      platform: const PlatformInfo.android(),
    );
    await CsNotify.sync(
      [_sub('cs:SafeApi', 'https://a.invalid/x', lastCount: 4)],
      platform: const PlatformInfo.android(),
    );
    expect(calls, hasLength(2));
    final sent = (calls.last.arguments as Map)['subs'] as List;
    expect((sent.single as Map)['lastCount'], 4);
  });

  test('newline/pipe title cannot collide two different mirrors',
      () async {
    await CsNotify.sync(
      [
        _sub(
          'cs:SafeApi',
          'https://a.invalid/x',
          title: 'T\nOtherApi|https://b.invalid/y|U',
        ),
      ],
      platform: const PlatformInfo.android(),
    );
    await CsNotify.sync(
      [
        _sub('cs:SafeApi', 'https://a.invalid/x', title: 'T'),
        _sub('cs:OtherApi', 'https://b.invalid/y', title: 'U'),
      ],
      platform: const PlatformInfo.android(),
    );
    expect(calls, hasLength(2));
    final sent = (calls.last.arguments as Map)['subs'] as List;
    expect(sent, hasLength(2));
  });

  test('unchanged mirror is still deduped exactly', () async {
    final subs = [
      _sub('cs:SafeApi', 'https://a.invalid/x', title: 'T | U', lastCount: 7),
    ];
    await CsNotify.sync(subs, platform: const PlatformInfo.android());
    await CsNotify.sync(subs, platform: const PlatformInfo.android());
    expect(calls, hasLength(1));
    final sent = (calls.single.arguments as Map)['subs'] as List;
    expect((sent.single as Map)['title'], 'T | U');
    expect((sent.single as Map)['lastCount'], 7);
  });
}
