import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/player/danmaku_overlay.dart';
import 'package:hutatsu/features/player/danmaku_provider.dart';

const _openGate = DanmakuGateContext(
  identityLoaded: true,
  isKidsProfile: false,
  incognito: false,
  provenSafeContent: true,
);

DanmakuRequest _request({String episode = 'ep1'}) => DanmakuRequest(
  sourceId: const SourceId('source'),
  episodeId: EpisodeId(episode),
  episodeUrl: EpisodeUrl('https://example.invalid/$episode'),
  showUrl: const ShowUrl('https://example.invalid/show'),
  episodeNumber: 1,
);

DanmakuTimedItem _at(int seconds, String text) => DanmakuTimedItem(
  offset: Duration(seconds: seconds),
  item: HutatsuDanmakuItem(text),
);

class _FakeProvider implements DanmakuProvider {
  _FakeProvider(this.id, this.result);

  @override
  final String id;
  final Future<List<DanmakuTimedItem>> Function(DanmakuRequest) result;
  int calls = 0;
  DanmakuRequest? lastRequest;

  @override
  Future<List<DanmakuTimedItem>> load(DanmakuRequest request) {
    calls++;
    lastRequest = request;
    return result(request);
  }
}

class _RecordingController extends DanmakuOverlayController {
  @override
  bool get attached => true;

  final List<String> added = [];
  int clears = 0;

  @override
  bool add(HutatsuDanmakuItem item) {
    added.add(item.text);
    return true;
  }

  @override
  void clear() => clears++;
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('DanmakuProviderRegistry', () {
    test('empty registry is an honest no-feed state', () async {
      final registry = DanmakuProviderRegistry();
      expect(registry.isEmpty, isTrue);
      expect(await registry.load(_request()), isEmpty);
    });

    test('failover skips throwing and empty providers', () async {
      final bad = _FakeProvider('bad', (_) async => throw StateError('x'));
      final empty = _FakeProvider('empty', (_) async => const []);
      final good = _FakeProvider('good', (_) async => [_at(2, 'hello')]);
      final registry = DanmakuProviderRegistry([bad, empty, good]);

      final items = await registry.load(_request());

      expect(items.map((e) => e.item.text), ['hello']);
      expect(bad.calls, 1);
      expect(empty.calls, 1);
      expect(good.calls, 1);
    });

    test('hanging provider times out and failover continues', () async {
      final hanging = _FakeProvider(
        'hanging',
        (_) => Completer<List<DanmakuTimedItem>>().future,
      );
      final good = _FakeProvider('good', (_) async => [_at(1, 'ok')]);
      final registry = DanmakuProviderRegistry(
        [hanging, good],
        const Duration(milliseconds: 10),
      );
      final items = await registry.load(_request());
      expect(items.map((e) => e.item.text), ['ok']);
    });

    test('normalisation caps, sorts, dedupes, drops unusable items', () {
      final items = normalizeDanmakuItems(
        [
          _at(5, 'late'),
          _at(1, 'early'),
          _at(1, 'early'),
          _at(-1, 'negative'),
          _at(2, ' \n\t '),
          const DanmakuTimedItem(
            offset: Duration(seconds: 3),
            item: HutatsuDanmakuItem('top', type: HutatsuDanmakuType.top),
          ),
        ],
        maxItems: 2,
      );

      expect(items.map((e) => e.item.text), ['early', 'top']);
    });
  });

  group('DanmakuFeed', () {
    test('no provider call until opt-in and gate are both open', () async {
      final provider = _FakeProvider('p', (_) async => [_at(1, 'x')]);
      final feed = DanmakuFeed(
        registry: DanmakuProviderRegistry([provider]),
        controller: _RecordingController(),
      );

      feed.update(
        request: _request(),
        optIn: false,
        gate: _openGate,
        playing: true,
      );
      feed.update(
        request: _request(),
        optIn: true,
        gate: const DanmakuGateContext(),
        playing: true,
      );
      await _settle();
      expect(provider.calls, 0);

      feed.update(
        request: _request(),
        optIn: true,
        gate: _openGate,
        playing: true,
      );
      await _settle();
      expect(provider.calls, 1);
      expect(feed.loaded, isTrue);
      feed.dispose();
    });

    test('emits due items only while playing, seek does not replay', () async {
      final provider = _FakeProvider(
        'p',
        (_) async => [_at(1, 'one'), _at(2, 'two'), _at(30, 'thirty')],
      );
      final controller = _RecordingController();
      final feed = DanmakuFeed(
        registry: DanmakuProviderRegistry([provider]),
        controller: controller,
      );
      feed.update(
        request: _request(),
        optIn: true,
        gate: _openGate,
        playing: true,
      );
      await _settle();

      feed.onPosition(Duration.zero);
      feed.onPosition(const Duration(seconds: 1));
      expect(controller.added, ['one']);

      feed.update(
        request: _request(),
        optIn: true,
        gate: _openGate,
        playing: false,
      );
      feed.onPosition(const Duration(seconds: 2));
      expect(controller.added, ['one']);

      feed.update(
        request: _request(),
        optIn: true,
        gate: _openGate,
        playing: true,
      );
      feed.onPosition(const Duration(seconds: 3));
      expect(controller.added, ['one'], reason: 'paused span is not replayed');

      feed.onPosition(const Duration(seconds: 30));
      expect(controller.added, ['one'], reason: 'forward seek skips backlog');
      feed.onPosition(const Duration(seconds: 31));
      expect(
        controller.added,
        ['one', 'thirty'],
        reason: 'item exactly at seek landing remains eligible',
      );
      feed.dispose();
    });

    test('burst cap drops the rest of a tick instead of flooding', () async {
      final provider = _FakeProvider(
        'p',
        (_) async => [for (var i = 0; i < 10; i++) _at(1, 'item$i')],
      );
      final controller = _RecordingController();
      final feed = DanmakuFeed(
        registry: DanmakuProviderRegistry([provider]),
        controller: controller,
        maxBurstPerTick: 3,
      );
      feed.update(
        request: _request(),
        optIn: true,
        gate: _openGate,
        playing: true,
      );
      await _settle();
      feed.onPosition(Duration.zero);
      feed.onPosition(const Duration(seconds: 1));
      feed.onPosition(const Duration(seconds: 2));

      expect(controller.added, ['item0', 'item1', 'item2']);
      feed.dispose();
    });

    test('gate closing clears, invalidates load, reopening reloads', () async {
      final completer = Completer<List<DanmakuTimedItem>>();
      var calls = 0;
      final provider = _FakeProvider('p', (_) {
        calls++;
        return calls == 1
            ? completer.future
            : Future.value([_at(1, 'fresh')]);
      });
      final controller = _RecordingController();
      final feed = DanmakuFeed(
        registry: DanmakuProviderRegistry([provider]),
        controller: controller,
      );
      feed.update(
        request: _request(),
        optIn: true,
        gate: _openGate,
        playing: true,
      );
      feed.update(
        request: _request(),
        optIn: true,
        gate: const DanmakuGateContext(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: false,
          provenSafeContent: true,
        ),
        playing: true,
      );
      completer.complete([_at(1, 'stale')]);
      await _settle();
      expect(feed.itemCount, 0);
      expect(controller.clears, greaterThan(0));

      feed.update(
        request: _request(),
        optIn: true,
        gate: _openGate,
        playing: true,
      );
      await _settle();
      expect(provider.calls, 2);
      expect(feed.itemCount, 1);
      feed.dispose();
    });

    test('episode change reloads and stale episode load is ignored', () async {
      final first = Completer<List<DanmakuTimedItem>>();
      final provider = _FakeProvider(
        'p',
        (request) => request.episodeId == const EpisodeId('ep1')
            ? first.future
            : Future.value([_at(1, 'episode two')]),
      );
      final feed = DanmakuFeed(
        registry: DanmakuProviderRegistry([provider]),
        controller: _RecordingController(),
      );
      feed.update(
        request: _request(),
        optIn: true,
        gate: _openGate,
        playing: true,
      );
      feed.update(
        request: _request(episode: 'ep2'),
        optIn: true,
        gate: _openGate,
        playing: true,
      );
      await _settle();
      first.complete([_at(1, 'episode one')]);
      await _settle();

      expect(provider.calls, 2);
      expect(feed.loaded, isTrue);
      expect(feed.itemCount, 1);
      feed.dispose();
    });

    test('normalisation retains only bounded sanitised text', () {
      final items = normalizeDanmakuItems([
        DanmakuTimedItem(
          offset: Duration.zero,
          item: HutatsuDanmakuItem('x' * 100000),
        ),
      ]);
      expect(items.single.item.text.length, kDanmakuMaxTextLength);
    });

    test('exact-offset item survives seek landing on it', () async {
      final provider = _FakeProvider('p', (_) async => [_at(10, 'exact')]);
      final controller = _RecordingController();
      final feed = DanmakuFeed(
        registry: DanmakuProviderRegistry([provider]),
        controller: controller,
      );
      feed.update(
        request: _request(),
        optIn: true,
        gate: _openGate,
        playing: true,
      );
      await _settle();
      feed.onPosition(Duration.zero);
      feed.onPosition(const Duration(seconds: 10));
      feed.onPosition(const Duration(seconds: 11));
      expect(controller.added, ['exact']);
      feed.dispose();
    });

    test('request key ignores title correction but not category', () {
      const base = DanmakuRequest(
        sourceId: SourceId('s'),
        episodeId: EpisodeId('e'),
        episodeUrl: EpisodeUrl('https://example.invalid/e'),
        showTitle: 'Old',
      );
      const renamed = DanmakuRequest(
        sourceId: SourceId('s'),
        episodeId: EpisodeId('e'),
        episodeUrl: EpisodeUrl('https://example.invalid/e'),
        showTitle: 'New',
      );
      const dub = DanmakuRequest(
        sourceId: SourceId('s'),
        episodeId: EpisodeId('e'),
        episodeUrl: EpisodeUrl('https://example.invalid/e'),
        category: 'dub',
      );
      expect(renamed.key, base.key);
      expect(dub.key, isNot(base.key));
      const matched = DanmakuRequest(
        sourceId: SourceId('s'),
        episodeId: EpisodeId('e'),
        episodeUrl: EpisodeUrl('https://example.invalid/e'),
        malId: MalId(42),
      );
      expect(matched.key, isNot(base.key));
    });
  });
}
