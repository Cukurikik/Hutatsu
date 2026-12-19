import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/player/danmaku_avplayer_overlay.dart';
import 'package:hutatsu/features/player/danmaku_overlay.dart';
import 'package:hutatsu/features/player/danmaku_provider.dart';
import 'package:hutatsu/features/player/tv_native_player.dart';

class _CountingProvider implements DanmakuProvider {
  int calls = 0;

  @override
  String get id => 'counting';

  @override
  Future<List<DanmakuTimedItem>> load(DanmakuRequest request) async {
    calls++;
    return const [
      DanmakuTimedItem(
        offset: Duration(seconds: 1),
        item: HutatsuDanmakuItem('hello'),
      ),
    ];
  }
}

void main() {
  group('nativeExoDanmakuPayload', () {
    test('off + gate closed: cannot enable, never display', () {
      final state = nativeExoDanmakuPayload(
        optIn: false,
        canEnable: false,
        provenSafe: true,
        adultToggle: true,
      );
      expect(state['danmakuEnabled'], isFalse);
      expect(state['danmakuCanEnable'], isFalse);
      expect(state['danmakuDisplayAllowed'], isFalse);
    });

    test('off + gate open: may enable, still not displaying', () {
      final state = nativeExoDanmakuPayload(
        optIn: false,
        canEnable: true,
        provenSafe: true,
        adultToggle: false,
      );
      expect(state['danmakuCanEnable'], isTrue);
      expect(state['danmakuDisplayAllowed'], isFalse);
    });

    test('on + identity gate closed (Kids/incognito): display hidden', () {
      final state = nativeExoDanmakuPayload(
        optIn: true,
        canEnable: false,
        provenSafe: true,
        adultToggle: true,
      );
      expect(state['danmakuEnabled'], isTrue);
      expect(state['danmakuDisplayAllowed'], isFalse);
    });

    test('on + proven-safe title: display allowed', () {
      final state = nativeExoDanmakuPayload(
        optIn: true,
        canEnable: true,
        provenSafe: true,
        adultToggle: false,
      );
      expect(state['danmakuDisplayAllowed'], isTrue);
    });

    test('on + unproven title needs the 18+ toggle', () {
      expect(
        nativeExoDanmakuPayload(
          optIn: true,
          canEnable: true,
          provenSafe: false,
          adultToggle: false,
        )['danmakuDisplayAllowed'],
        isFalse,
      );
      expect(
        nativeExoDanmakuPayload(
          optIn: true,
          canEnable: true,
          provenSafe: false,
          adultToggle: true,
        )['danmakuDisplayAllowed'],
        isTrue,
      );
    });
  });

  group('nativeExo danmaku wiring', () {
    test('handleDanmakuToggle without prefs/profile fails closed',
        () async {
      final state = await TvNativePlayer.handleDanmakuToggle();
      expect(state['danmakuEnabled'], isFalse);
      expect(state['danmakuCanEnable'], isFalse);
      expect(state['danmakuDisplayAllowed'], isFalse);
    });

    test('session: closed gate means zero provider calls, clear push',
        () async {
      final provider = _CountingProvider();
      final sent = <Map<String, Object?>>[];
      final session = NativeDanmakuSession(
        registry: DanmakuProviderRegistry([provider]),
        send: (p) async => sent.add(p),
      );
      session.update(
        request: DanmakuRequest(
          sourceId: SourceId('src'),
          episodeId: EpisodeId('ep1'),
          episodeUrl: EpisodeUrl('https://example.test/ep1'),
          category: 'sub',
        ),
        episodeIndex: 0,
        optIn: true,
        gate: const DanmakuGateContext(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: false,
          provenSafeContent: true,
          adultToggleOn: true,
        ),
      );
      await pumpEventQueue();
      expect(provider.calls, 0);
      expect(session.displayAllowed, isFalse);
      expect((await session.currentPayload())['displayAllowed'], isFalse);
      session.dispose();
    });

    test('encodeNativeDanmakuItems sanitises and sorts', () {
      final encoded = encodeNativeDanmakuItems(const [
        DanmakuTimedItem(
          offset: Duration(seconds: 2),
          item: HutatsuDanmakuItem('second'),
        ),
        DanmakuTimedItem(
          offset: Duration(seconds: 1),
          item: HutatsuDanmakuItem('first\u202Eevil'),
        ),
        DanmakuTimedItem(
          offset: Duration(seconds: -1),
          item: HutatsuDanmakuItem('negative'),
        ),
      ]);
      expect(encoded.length, 2);
      expect(encoded.first['text'], 'firstevil');
      expect(encoded.first['offsetMs'], 1000);
      expect(encoded.last['text'], 'second');
    });
  });
}
