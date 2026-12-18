import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/category_store.dart';
import 'package:hutatsu/core/sync/detail_handoff.dart';
import 'package:hutatsu/core/sync/sync_engine.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

import 'fake_sync_server.dart';

/// Cross-device Detail handoff over the C5 engine: two engines
/// (phone + TV) sharing one fake Worker/RPC contract.
void main() {
  late FakeSyncServer server;
  var nowMs = 1766000000000;

  DetailHandoff handoff({
    String device = 'dev-phone',
    DetailHandoffOrigin origin = DetailHandoffOrigin.phone,
    String? profileId,
    bool isAdult = false,
    String title = 'Judul Hebat',
    String itemUrl = 'https://example.com/show1',
    int tab = 1,
    int? updatedAtMs,
  }) => DetailHandoff(
    profileId: profileId,
    sourceId: 'src1',
    itemId: 'show1',
    itemUrl: itemUrl,
    title: title,
    type: 'anime',
    isAdult: isAdult,
    episodeId: 'ep7',
    episodeNumber: 7,
    season: 2,
    category: 'dub',
    tab: tab,
    scrollFraction: 0.4,
    originDeviceId: device,
    origin: origin,
    updatedAtMs: updatedAtMs ?? nowMs,
  );

  ({
    SyncEngine engine,
    DetailHandoffService service,
    void Function(DetailHandoffGate) setGate,
  })
  device(String deviceId, {DetailHandoffGate? gate}) {
    var currentGate =
        gate ??
        const DetailHandoffGate(
          profileId: null,
          identityLoaded: true,
          isKids: false,
          incognito: false,
          isGuest: false,
        );
    var counter = 0;
    final engine = SyncEngine(
      transport: server,
      store: MemorySyncStateStore(),
      gate: () => SyncGateState(
        userId: 'user-1',
        hasAccessToken: true,
        identityLoaded: currentGate.identityLoaded,
        isKids: currentGate.isKids,
        incognito: currentGate.incognito,
        isGuest: currentGate.isGuest,
      ),
      mutationIdGenerator: () => '$deviceId-mut-${++counter}',
      sleeper: (_) async {},
    );
    final service = DetailHandoffService(
      engine: engine,
      gate: () => currentGate,
      deviceId: () async => deviceId,
      dismissals: MemoryDetailHandoffDismissals(),
      now: () => DateTime.fromMillisecondsSinceEpoch(nowMs),
    );
    return (
      engine: engine,
      service: service,
      setGate: (g) => currentGate = g,
    );
  }

  setUp(() {
    server = FakeSyncServer();
    nowMs = 1766000000000;
  });

  test('phone publishes, TV is offered the exact position', () async {
    final phone = device('dev-phone');
    final tv = device('dev-tv');
    expect(await phone.service.publish(handoff()), isTrue);
    await phone.engine.syncNow();

    final offer = await tv.service.fetchOffer();
    expect(offer, isA<DetailHandoffAvailable>());
    final h = (offer as DetailHandoffAvailable).handoff;
    expect(h.title, 'Judul Hebat');
    expect(h.episodeId, 'ep7');
    expect(h.episodeNumber, 7);
    expect(h.season, 2);
    expect(h.category, 'dub');
    expect(h.tab, 1);
    expect(h.scrollFraction, 0.4);
    expect(h.origin, DetailHandoffOrigin.phone);

    // The publishing device is never offered its own position.
    expect(await phone.service.fetchOffer(), isA<DetailHandoffNone>());
  });

  test('payload is a whitelist with no stream/credential fields', () {
    final payload = handoff().toPayload();
    expect(payload.keys.toSet(), {
      '_kind',
      'v',
      'source_id',
      'item_id',
      'item_url',
      'title',
      'type',
      'is_adult',
      'episode_id',
      'episode_number',
      'season',
      'category',
      'tab',
      'scroll_fraction',
      'origin_device_id',
      'origin',
      'updated_at_ms',
    });
  });

  test('Kids/incognito/guest/unloaded publish and read nothing', () async {
    for (final gate in [
      const DetailHandoffGate(
        profileId: null,
        identityLoaded: true,
        isKids: true,
        incognito: false,
        isGuest: false,
      ),
      const DetailHandoffGate(
        profileId: null,
        identityLoaded: true,
        isKids: false,
        incognito: true,
        isGuest: false,
      ),
      const DetailHandoffGate(
        profileId: null,
        identityLoaded: true,
        isKids: false,
        incognito: false,
        isGuest: true,
      ),
      const DetailHandoffGate(
        profileId: null,
        identityLoaded: false,
        isKids: false,
        incognito: false,
        isGuest: false,
      ),
    ]) {
      server = FakeSyncServer();
      final phone = device('dev-phone', gate: gate);
      expect(await phone.service.publish(handoff()), isFalse);
      await phone.engine.syncNow();
      expect(server.items, isEmpty);

      // Even a handoff already on the server is not read.
      final adult = device('dev-other');
      await adult.service.publish(handoff(device: 'dev-other'));
      await adult.engine.syncNow();
      final reader = device('dev-tv', gate: gate);
      expect(await reader.service.fetchOffer(), isA<DetailHandoffNone>());
    }
  });

  test('adult handoff never reaches a Kids profile; profile mismatch '
      'is hidden', () async {
    final phone = device(
      'dev-phone',
      gate: const DetailHandoffGate(
        profileId: 'p1',
        identityLoaded: true,
        isKids: false,
        incognito: false,
        isGuest: false,
      ),
    );
    expect(
      await phone.service.publish(handoff(isAdult: true, profileId: 'p1')),
      isTrue,
    );
    await phone.engine.syncNow();

    final kids = device(
      'dev-tv',
      gate: const DetailHandoffGate(
        profileId: 'p1',
        identityLoaded: true,
        isKids: true,
        incognito: false,
        isGuest: false,
      ),
    );
    expect(await kids.service.fetchOffer(), isA<DetailHandoffNone>());

    final otherProfile = device(
      'dev-tv2',
      gate: const DetailHandoffGate(
        profileId: 'p2',
        identityLoaded: true,
        isKids: false,
        incognito: false,
        isGuest: false,
      ),
    );
    expect(await otherProfile.service.fetchOffer(), isA<DetailHandoffNone>());

    final sameProfile = device(
      'dev-tv3',
      gate: const DetailHandoffGate(
        profileId: 'p1',
        identityLoaded: true,
        isKids: false,
        incognito: false,
        isGuest: false,
      ),
    );
    expect(
      await sameProfile.service.fetchOffer(),
      isA<DetailHandoffAvailable>(),
    );
  });

  test('concurrent publishes conflict explicitly; keep-other resolves',
      () async {
    final phone = device('dev-phone');
    final tv = device('dev-tv');
    await phone.service.publish(handoff(title: 'Dari HP'));
    await phone.engine.syncNow();
    // TV pulls v1, then phone moves to v2.
    expect(await tv.service.fetchOffer(), isA<DetailHandoffAvailable>());
    await phone.service.publish(handoff(title: 'Dari HP v2', tab: 2));
    await phone.engine.syncNow();
    // TV publishes from its stale v1 base: explicit conflict,
    // no silent overwrite of the phone's v2.
    await tv.service.publish(
      handoff(
        device: 'dev-tv',
        origin: DetailHandoffOrigin.tv,
        title: 'Dari TV',
        tab: 0,
      ),
    );
    await tv.engine.syncNow();
    final offer = await tv.service.fetchOffer();
    expect(offer, isA<DetailHandoffConflict>());
    final conflict = offer as DetailHandoffConflict;
    expect(conflict.local?.title, 'Dari TV');
    expect(conflict.server?.title, 'Dari HP v2');

    expect(await tv.service.resolveConflict(keepLocal: false), isTrue);
    final after = await tv.service.fetchOffer();
    expect(after, isA<DetailHandoffAvailable>());
    expect((after as DetailHandoffAvailable).handoff.title, 'Dari HP v2');
  });

  test('keep-mine resolution re-queues the local side explicitly',
      () async {
    final phone = device('dev-phone');
    final tv = device('dev-tv');
    await phone.service.publish(handoff(title: 'HP'));
    await phone.engine.syncNow();
    await tv.service.fetchOffer();
    await phone.service.publish(handoff(title: 'HP v2'));
    await phone.engine.syncNow();
    await tv.service.publish(
      handoff(device: 'dev-tv', origin: DetailHandoffOrigin.tv, title: 'TV'),
    );
    await tv.engine.syncNow();
    expect(await tv.service.fetchOffer(), isA<DetailHandoffConflict>());
    expect(await tv.service.resolveConflict(keepLocal: true), isTrue);
    await tv.engine.syncNow();
    // Phone now sees the TV position as the offer.
    final offer = await phone.service.fetchOffer();
    expect(offer, isA<DetailHandoffAvailable>());
    expect((offer as DetailHandoffAvailable).handoff.title, 'TV');
  });

  test('dismissal is local to the receiving device', () async {
    final phone = device('dev-phone');
    final tv = device('dev-tv');
    final tablet = device('dev-tablet');
    await phone.service.publish(handoff());
    await phone.engine.syncNow();
    final offer = await tv.service.fetchOffer() as DetailHandoffAvailable;
    await tv.service.dismiss(offer.handoff);
    expect(await tv.service.fetchOffer(), isA<DetailHandoffNone>());
    expect(await tablet.service.fetchOffer(), isA<DetailHandoffAvailable>());
  });

  test('stale and far-future handoffs are not offered; small '
      'clock skew is tolerated', () async {
    final phone = device('dev-phone');
    final tv = device('dev-tv');
    await phone.service.publish(
      handoff(
        updatedAtMs:
            nowMs - kDetailHandoffMaxAge.inMilliseconds - 1000,
      ),
    );
    await phone.engine.syncNow();
    expect(await tv.service.fetchOffer(), isA<DetailHandoffNone>());

    // Publishing clock a minute ahead: still a current offer.
    server = FakeSyncServer();
    final phone2 = device('dev-phone');
    final tv2 = device('dev-tv');
    await phone2.service.publish(handoff(updatedAtMs: nowMs + 60000));
    await phone2.engine.syncNow();
    expect(await tv2.service.fetchOffer(), isA<DetailHandoffAvailable>());

    // Beyond the skew tolerance it is not offered.
    server = FakeSyncServer();
    final phone3 = device('dev-phone');
    final tv3 = device('dev-tv');
    await phone3.service.publish(
      handoff(
        updatedAtMs:
            nowMs + kDetailHandoffClockSkew.inMilliseconds + 60000,
      ),
    );
    await phone3.engine.syncNow();
    expect(await tv3.service.fetchOffer(), isA<DetailHandoffNone>());
  });

  test('publish refuses signed and stream item URLs', () async {
    final phone = device('dev-phone');
    for (final badUrl in [
      'https://example.com/show1?X-Amz-Signature=abc',
      'https://example.com/show1?session_id=abc',
      'https://example.com/stream.m3u8',
      'https://example.com/manifest.mpd',
    ]) {
      expect(
        await phone.service.publish(handoff(itemUrl: badUrl)),
        isFalse,
        reason: badUrl,
      );
    }
    await phone.engine.syncNow();
    expect(server.items, isEmpty);
  });

  test('category readers never see handoff rows', () async {
    final phone = device('dev-phone');
    await phone.service.publish(handoff());
    await phone.engine.syncNow();
    final categories = CategoryRemote(engine: phone.engine);
    expect(await categories.categoriesFor('user-1'), isEmpty);
    expect(await categories.assignmentsFor('user-1'), isEmpty);
  });

  test('strict parse rejects credential URLs, bidi titles, bad types', () {
    final base = handoff().toPayload();
    expect(DetailHandoff.fromPayload(base), isNotNull);
    for (final bad in [
      {...base, 'item_url': 'https://user:pass@example.com/show1'},
      {...base, 'item_url': 'https://example.com/show1?token=abc'},
      {...base, 'item_url': 'https://example.com/stream.m3u8#frag'},
      {...base, 'item_url': 'file:///etc/passwd'},
      {...base, 'title': 'Judul\u202eHebat'},
      {...base, 'type': 'game'},
      {...base, 'title': ''},
      {...base, '_kind': 'category'},
    ]) {
      expect(DetailHandoff.fromPayload(bad), isNull, reason: '$bad');
    }
    // Signed/session/stream spellings an exact-match key list
    // used to let through (independent-review probe).
    for (final badUrl in [
      'https://example.com/show1?X-Amz-Signature=abc',
      'https://example.com/show1?X-Amz-Credential=abc',
      'https://example.com/show1?x-goog-signature=abc',
      'https://example.com/show1?session_id=abc',
      'https://example.com/show1?sessionId=abc',
      'https://example.com/show1?PHPSESSID=abc',
      'https://example.com/show1?access-token=abc',
      'https://example.com/show1?accessToken=abc',
      'https://example.com/show1?jwt=abc',
      'https://example.com/show1?Policy=abc',
      'https://example.com/show1?Key-Pair-Id=abc',
      'https://example.com/show1?hdnts=exp=1~hmac=abc',
      'https://example.com/show1?hdntl=exp=1~hmac=abc',
      'https://example.com/show1?hdnea=exp=1~hmac=abc',
      'https://example.com/show1?refresh_token=abc',
      'https://example.com/show1?client_secret=abc',
      'https://example.com/show1?api-key=abc',
      'https://example.com/show1?oauth_signature=abc',
      'https://example.com/show1?page=2;session_id=abc',
      // Plain stream addresses, no query needed.
      'https://example.com/stream.m3u8',
      'https://example.com/live/master.M3U8',
      'https://example.com/dash/manifest.mpd',
      'https://example.com/live/master.m3u8?quality=hd',
      'https://example.com/dash/manifest.mpd/segment1',
      'https://example.com/stream%2Em3u8',
      'https://example.com/stream%252Em3u8',
      'https://example.com/stream.m3u8;jsessionid=abc',
      'https://example.com/watch?file=stream.m3u8',
      'https://example.com/watch?next=/dash/manifest.mpd',
    ]) {
      expect(isSafeHandoffItemUrl(badUrl), isFalse, reason: badUrl);
      expect(
        DetailHandoff.fromPayload({...base, 'item_url': badUrl}),
        isNull,
        reason: badUrl,
      );
    }
    // Ordinary Detail parameters are not credentials.
    for (final goodUrl in [
      'https://example.com/show1?page=2&season=2',
      'https://example.com/show1?author=someone',
      'https://example.com/anime/m3u8-explained',
    ]) {
      expect(isSafeHandoffItemUrl(goodUrl), isTrue, reason: goodUrl);
    }
    // Catalogue identity URLs (zm://) are the majority of titles.
    expect(
      DetailHandoff.fromPayload({...base, 'item_url': 'zm://anime/mal:123'}),
      isNotNull,
    );
    // Missing adult flag is treated as adult (fail-closed).
    final noFlag = {...base}..remove('is_adult');
    expect(DetailHandoff.fromPayload(noFlag)?.isAdult, isTrue);
  });
}
