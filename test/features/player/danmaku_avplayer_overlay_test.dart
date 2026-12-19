import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/player/danmaku_avplayer_overlay.dart';
import 'package:hutatsu/features/player/danmaku_overlay.dart';
import 'package:hutatsu/features/player/danmaku_provider.dart';

const _openGate = DanmakuGateContext(
  identityLoaded: true,
  isKidsProfile: false,
  incognito: false,
  provenSafeContent: true,
);

DanmakuRequest _request(String episode) => DanmakuRequest(
  sourceId: SourceId('src'),
  episodeId: EpisodeId(episode),
  episodeUrl: EpisodeUrl('https://example.test/$episode'),
  category: 'sub',
);

class _CountingProvider implements DanmakuProvider {
  _CountingProvider(this.items);

  final List<DanmakuTimedItem> items;
  int calls = 0;
  Completer<List<DanmakuTimedItem>>? gate;

  @override
  String get id => 'counting';

  @override
  Future<List<DanmakuTimedItem>> load(DanmakuRequest request) {
    calls++;
    final pending = gate;
    if (pending != null) return pending.future;
    return Future.value(items);
  }
}

void main() {
  group('AvPlayerDanmakuSession gate', () {
    test('opt-in off: provider never called, nothing pushed', () async {
      final provider = _CountingProvider(const []);
      final sent = <Map<String, Object?>>[];
      final session = AvPlayerDanmakuSession(
        registry: DanmakuProviderRegistry([provider]),
        send: (p) async => sent.add(p),
      );
      session.update(
        request: _request('ep1'),
        episodeIndex: 0,
        optIn: false,
        gate: _openGate,
      );
      await pumpEventQueue();
      expect(provider.calls, 0);
      expect(sent, isEmpty);
      expect(session.displayAllowed, isFalse);
      expect(
        (await session.currentPayload())['displayAllowed'],
        isFalse,
      );
      session.dispose();
    });

    test('Kids/incognito/unloaded/unproven gates: zero provider calls',
        () async {
      for (final gate in const [
        DanmakuGateContext(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: false,
          provenSafeContent: true,
          adultToggleOn: true,
        ),
        DanmakuGateContext(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: true,
          provenSafeContent: true,
          adultToggleOn: true,
        ),
        DanmakuGateContext(
          identityLoaded: false,
          isKidsProfile: false,
          incognito: false,
          provenSafeContent: true,
          adultToggleOn: true,
        ),
        DanmakuGateContext(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: false,
          provenSafeContent: false,
          adultToggleOn: false,
        ),
      ]) {
        final provider = _CountingProvider(const []);
        final session = AvPlayerDanmakuSession(
          registry: DanmakuProviderRegistry([provider]),
          send: (_) async {},
        );
        session.update(
          request: _request('ep1'),
          episodeIndex: 0,
          optIn: true,
          gate: gate,
        );
        await pumpEventQueue();
        expect(provider.calls, 0, reason: 'gate must close before load');
        expect(session.displayAllowed, isFalse);
        session.dispose();
      }
    });

    test('open gate + opt-in: loads once and pushes encoded items',
        () async {
      final provider = _CountingProvider([
        const DanmakuTimedItem(
          offset: Duration(seconds: 5),
          item: HutatsuDanmakuItem('second'),
        ),
        const DanmakuTimedItem(
          offset: Duration(seconds: 1),
          item: HutatsuDanmakuItem(
            'first\nline',
            type: HutatsuDanmakuType.top,
            color: Color(0xFFFF0000),
          ),
        ),
      ]);
      final sent = <Map<String, Object?>>[];
      final session = AvPlayerDanmakuSession(
        registry: DanmakuProviderRegistry([provider]),
        send: (p) async => sent.add(p),
      );
      session.update(
        request: _request('ep1'),
        episodeIndex: 3,
        optIn: true,
        gate: _openGate,
      );
      // A repeated refresh with unchanged state must not reload.
      session.update(
        request: _request('ep1'),
        episodeIndex: 3,
        optIn: true,
        gate: _openGate,
      );
      final payload = await session.currentPayload();
      await pumpEventQueue();
      expect(provider.calls, 1);
      expect(payload['displayAllowed'], isTrue);
      expect(payload['episodeIndex'], 3);
      final items = payload['items']! as List<Map<String, Object?>>;
      expect(items, hasLength(2));
      expect(items.first['offsetMs'], 1000);
      expect(items.first['text'], 'first line');
      expect(items.first['type'], 'top');
      expect(items.first['color'], 0xFFFF0000);
      expect(items.last['offsetMs'], 5000);
      expect(sent.last['displayAllowed'], isTrue);
      session.dispose();
    });

    test('gate closes mid-load: result dropped, clear pushed', () async {
      final provider = _CountingProvider(const [])
        ..gate = Completer<List<DanmakuTimedItem>>();
      final sent = <Map<String, Object?>>[];
      final session = AvPlayerDanmakuSession(
        registry: DanmakuProviderRegistry([provider]),
        send: (p) async => sent.add(p),
      );
      session.update(
        request: _request('ep1'),
        episodeIndex: 0,
        optIn: true,
        gate: _openGate,
      );
      expect(provider.calls, 1);
      session.update(
        request: _request('ep1'),
        episodeIndex: 0,
        optIn: true,
        gate: const DanmakuGateContext(), // Kids/incognito/unloaded
      );
      provider.gate!.complete([
        const DanmakuTimedItem(
          offset: Duration(seconds: 1),
          item: HutatsuDanmakuItem('must not show'),
        ),
      ]);
      await pumpEventQueue();
      expect(session.displayAllowed, isFalse);
      expect(session.itemCount, 0);
      expect(sent, hasLength(1));
      expect(sent.single['displayAllowed'], isFalse);
      expect(sent.single['items'], isEmpty);
      session.dispose();
    });

    test('episode change clears first, stale load dropped, reloads',
        () async {
      final provider = _CountingProvider([
        const DanmakuTimedItem(
          offset: Duration(seconds: 1),
          item: HutatsuDanmakuItem('ep comment'),
        ),
      ]);
      final sent = <Map<String, Object?>>[];
      final session = AvPlayerDanmakuSession(
        registry: DanmakuProviderRegistry([provider]),
        send: (p) async => sent.add(p),
      );
      session.update(
        request: _request('ep1'),
        episodeIndex: 0,
        optIn: true,
        gate: _openGate,
      );
      await session.currentPayload();
      await pumpEventQueue();
      expect(session.itemCount, 1);

      session.update(
        request: _request('ep2'),
        episodeIndex: 1,
        optIn: true,
        gate: _openGate,
      );
      // Clear for the new episode goes out before the new feed lands.
      expect(sent.last['displayAllowed'], isFalse);
      expect(sent.last['episodeIndex'], 1);
      final payload = await session.currentPayload();
      await pumpEventQueue();
      expect(provider.calls, 2);
      expect(payload['displayAllowed'], isTrue);
      expect(payload['episodeIndex'], 1);
      expect(session.itemCount, 1);
      session.dispose();
      // Dispose clears the native overlay.
      expect(sent.last['displayAllowed'], isFalse);
    });

    test('empty registry: display allowed, honest empty overlay',
        () async {
      final sent = <Map<String, Object?>>[];
      final session = AvPlayerDanmakuSession(
        registry: DanmakuProviderRegistry(),
        send: (p) async => sent.add(p),
      );
      session.update(
        request: _request('ep1'),
        episodeIndex: 0,
        optIn: true,
        gate: _openGate,
      );
      final payload = await session.currentPayload();
      await pumpEventQueue();
      expect(payload['displayAllowed'], isTrue);
      expect(payload['items'], isEmpty);
      session.dispose();
    });
  });

  group('encodeAvPlayerDanmakuItems', () {
    test('caps, drops negative/empty, sanitises bidi and controls', () {
      final items = encodeAvPlayerDanmakuItems([
        const DanmakuTimedItem(
          offset: Duration(seconds: -1),
          item: HutatsuDanmakuItem('negative'),
        ),
        const DanmakuTimedItem(
          offset: Duration(seconds: 1),
          item: HutatsuDanmakuItem('  \u202Eevil\u200B text  '),
        ),
        const DanmakuTimedItem(
          offset: Duration(seconds: 2),
          item: HutatsuDanmakuItem('   '),
        ),
      ]);
      expect(items, hasLength(1));
      expect(items.single['text'], 'evil text');
    });
  });
}
