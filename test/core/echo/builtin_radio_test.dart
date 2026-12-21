import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/builtin_radio.dart';
import 'package:dio/dio.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

void main() {
  group('parseBuiltinRadioStations', () {
    test('keeps real https stations, drops unsafe entries', () {
      final tracks = parseBuiltinRadioStations([
        {
          'name': 'MANGORADIO',
          'stationuuid': 'uuid-1',
          'url_resolved': 'https://mangoradio.stream.laut.fm/mangoradio',
          'country': 'Germany',
          'codec': 'MP3',
          'bitrate': 128,
          'tags': 'pop',
          'lastcheckok': 1,
          'favicon': 'https://example.com/icon.png',
        },
        {
          'name': 'Cleartext',
          'stationuuid': 'uuid-2',
          'url_resolved': 'http://example.com/stream',
          'lastcheckok': 1,
        },
        {
          'name': 'Broken',
          'stationuuid': 'uuid-3',
          'url_resolved': 'https://example.com/broken',
          'lastcheckok': 0,
        },
        {
          'name': 'Adult Contemporary FM',
          'stationuuid': 'uuid-4',
          'url_resolved': 'https://example.com/adult',
          'tags': 'adult contemporary',
          'lastcheckok': 1,
        },
        {'name': '', 'url_resolved': 'https://example.com/x'},
        'garbage',
        {
          'name': 'Duplicate',
          'stationuuid': 'uuid-1',
          'url_resolved': 'https://example.com/dup',
          'lastcheckok': 1,
        },
      ]);
      expect(tracks, hasLength(2));
      final track = tracks.first;
      expect(track.title, 'MANGORADIO');
      expect(track.extensionKey, builtinRadioExtensionKey);
      expect(track.artistLine, contains('Germany'));
      expect(
        builtinRadioStreamUrl(track),
        'https://mangoradio.stream.laut.fm/mangoradio',
      );
      // No age gate: an "adult contemporary" tag is a mainstream
      // music genre, not a reason to hide the station.
      expect(tracks[1].title, 'Adult Contemporary FM');
    });

    test('non-list payload yields empty, never throws', () {
      expect(parseBuiltinRadioStations(null), isEmpty);
      expect(parseBuiltinRadioStations({'a': 1}), isEmpty);
      expect(parseBuiltinRadioStations('x'), isEmpty);
    });
  });

  group('builtinRadioStreamUrl', () {
    EchoTrack trackWith(Object? url) => EchoTrack(
      extensionKey: builtinRadioExtensionKey,
      id: 'x',
      title: 'X',
      trackJson: {'streamUrl': url},
    );

    test('rejects cleartext, malformed and missing payloads', () {
      expect(builtinRadioStreamUrl(trackWith('http://a.b/c')), isNull);
      expect(builtinRadioStreamUrl(trackWith('not a url')), isNull);
      expect(builtinRadioStreamUrl(trackWith(null)), isNull);
      expect(builtinRadioStreamUrl(trackWith(42)), isNull);
      expect(
        builtinRadioStreamUrl(trackWith('https://a.b/c')),
        'https://a.b/c',
      );
    });
  });

  group('EchoManager built-in radio', () {
    test('guest with no extension can play and resolve a station',
        () async {
      final manager = EchoManager(
        dio: Dio(),
        identityLoaded: () => true,
        isGuest: () => true,
      );
      final track = parseBuiltinRadioStations([
        {
          'name': 'MANGORADIO',
          'stationuuid': 'uuid-1',
          'url_resolved': 'https://mangoradio.stream.laut.fm/mangoradio',
          'lastcheckok': 1,
        },
      ]).single;
      expect(manager.catalogAvailable, isFalse);
      expect(manager.catalogExtensions, isEmpty);
      expect(manager.isTrackPlayable(track, 'default'), isTrue);
      final streams = await manager.resolveStreams(track);
      expect(streams, hasLength(1));
      expect(
        streams.single.url,
        'https://mangoradio.stream.laut.fm/mangoradio',
      );
      expect(streams.single.isLive, isTrue);
    });

    test('cleartext station payload is never playable', () {
      final manager = EchoManager(dio: Dio(), identityLoaded: () => true);
      const track = EchoTrack(
        extensionKey: builtinRadioExtensionKey,
        id: 'x',
        title: 'X',
        trackJson: {'streamUrl': 'http://example.com/stream'},
      );
      expect(manager.isTrackPlayable(track, 'default'), isFalse);
    });
  });

  group('radio search + filter (P0 RB5 isi ulang)', () {
    test('search URI over-fetches so https stations survive', () {
      final uri = builtinRadioSearchUri('smooth jazz');
      expect(uri.host, 'de1.api.radio-browser.info');
      expect(uri.path, '/json/stations/search');
      expect(uri.queryParameters['name'], 'smooth jazz');
      expect(uri.queryParameters['hidebroken'], 'true');
      // Live-verified: limit=5 name=jazz has 0 https stations,
      // limit=100 has 30. A small limit would search to empty.
      expect(int.parse(uri.queryParameters['limit']!), greaterThanOrEqualTo(100));
    });

    test('search URI pages by raw offset, negative clamps', () {
      // Live 2026-12-21 name=jazz offset 0/100/200 yielded
      // 30/50/58 https stations, overlap 0.
      expect(
        builtinRadioSearchUri('jazz').queryParameters['offset'],
        '0',
      );
      expect(
        builtinRadioSearchUri(
          'jazz',
          offset: 200,
        ).queryParameters['offset'],
        '200',
      );
      expect(
        builtinRadioSearchUri(
          'jazz',
          offset: -5,
        ).queryParameters['offset'],
        '0',
      );
    });

    test('empty search query never touches the network', () async {
      expect(await searchBuiltinRadioStations('  '), isEmpty);
    });

    test('local filter matches title/country, empty keeps shelf', () {
      final stations = parseBuiltinRadioStations([
        {
          'name': 'SmoothJazz.com 128k mp3',
          'stationuuid': 'j1',
          'url_resolved': 'https://example.com/jazz',
          'country': 'The United States Of America',
          'codec': 'MP3',
          'bitrate': 128,
          'lastcheckok': 1,
        },
        {
          'name': 'MANGORADIO',
          'stationuuid': 'm1',
          'url_resolved': 'https://example.com/mango',
          'country': 'Germany',
          'codec': 'MP3',
          'bitrate': 128,
          'lastcheckok': 1,
        },
      ]);
      expect(filterBuiltinRadioStations(stations, ''), hasLength(2));
      expect(
        filterBuiltinRadioStations(stations, 'jazz').single.title,
        contains('Jazz'),
      );
      expect(
        filterBuiltinRadioStations(stations, 'germany').single.title,
        'MANGORADIO',
      );
      expect(filterBuiltinRadioStations(stations, 'zzz'), isEmpty);
    });
  });

  group('radio top-voted paging (P0 RB5 isi ulang 10)', () {
    test('top URI pages by raw offset, votes order', () {
      final uri = builtinRadioTopUri(100);
      expect(uri.path, '/json/stations/search');
      expect(uri.queryParameters['order'], 'votes');
      expect(uri.queryParameters['reverse'], 'true');
      expect(uri.queryParameters['hidebroken'], 'true');
      expect(uri.queryParameters['limit'], '$builtinRadioRawPageSize');
      expect(uri.queryParameters['offset'], '100');
      expect(builtinRadioTopUri(-5).queryParameters['offset'], '0');
    });

    test('page parse keeps https tail past the search cap', () {
      final raw = [
        for (var i = 0; i < 40; i++)
          {
            'name': 'Station $i',
            'stationuuid': 'u$i',
            'url_resolved': 'https://example.com/$i',
            'lastcheckok': 1,
          },
      ];
      expect(parseBuiltinRadioStations(raw), hasLength(30));
      expect(
        parseBuiltinRadioStations(raw, limit: builtinRadioRawPageSize),
        hasLength(40),
      );
    });

    test('merge drops overlapping station ids', () {
      List<EchoTrack> page(List<int> ids) => parseBuiltinRadioStations([
        for (final i in ids)
          {
            'name': 'Station $i',
            'stationuuid': 'u$i',
            'url_resolved': 'https://example.com/$i',
            'lastcheckok': 1,
          },
      ]);
      final merged = mergeBuiltinRadioStations(page([1, 2]), page([2, 3]));
      expect(merged.map((t) => t.id), ['u1', 'u2', 'u3']);
    });
  });

  group('radio mirror fallback (P0 RB5 isi ulang 23)', () {
    // Live 2026-12-21: /json/servers lists de1 + fi1 only;
    // nl1 DNS is gone, at1 is stale. Both listed mirrors
    // answered search and fi1 stream bytes were audio.
    test('official mirrors in order, URI builders honor host', () {
      expect(builtinRadioHosts, [
        'de1.api.radio-browser.info',
        'fi1.api.radio-browser.info',
      ]);
      expect(builtinRadioTopUri(0).host, builtinRadioHosts.first);
      expect(
        builtinRadioTopUri(100, host: builtinRadioHosts[1]).host,
        'fi1.api.radio-browser.info',
      );
      expect(
        builtinRadioSearchUri('jazz', host: builtinRadioHosts[1]).host,
        'fi1.api.radio-browser.info',
      );
    });

    test('first mirror failure falls through to the second', () async {
      final tried = <String>[];
      final tracks = await fetchBuiltinRadioAcrossHosts(
        uriForHost: (host) => builtinRadioTopUri(0, host: host),
        attempt: (uri) async {
          tried.add(uri.host);
          if (uri.host.startsWith('de1')) {
            throw const HttpException('Radio Browser HTTP 503');
          }
          return parseBuiltinRadioStations([
            {
              'name': 'FI Mirror FM',
              'stationuuid': 'fi-1',
              'url_resolved': 'https://example.com/fi',
              'lastcheckok': 1,
            },
          ]);
        },
      );
      expect(tried, builtinRadioHosts);
      expect(tracks.single.title, 'FI Mirror FM');
    });

    test('genuine empty page is not retried on a lagging mirror',
        () async {
      var attempts = 0;
      final tracks = await fetchBuiltinRadioAcrossHosts(
        uriForHost: (host) => builtinRadioSearchUri('zzz', host: host),
        attempt: (uri) async {
          attempts++;
          return const [];
        },
      );
      expect(tracks, isEmpty);
      expect(attempts, 1);
    });

    test('all mirrors failing rethrows the last failure', () async {
      await expectLater(
        fetchBuiltinRadioAcrossHosts(
          uriForHost: (host) => builtinRadioTopUri(0, host: host),
          attempt: (uri) async =>
              throw HttpException('down ${uri.host}'),
        ),
        throwsA(
          isA<HttpException>().having(
            (e) => e.message,
            'message',
            contains('fi1'),
          ),
        ),
      );
    });
  });

  group('radio tag search (P0 RB5 isi ulang 26)', () {
    // Live 2026-12-21 from plum: name=lofi 22 https vs
    // tag=lofi 61 https (49 tag-only, first tag-only stream
    // 200 audio/mpeg 8192 bytes); name=anime 25 vs tag=anime
    // 49 (39 tag-only). Name-only search hid most matches.
    List<EchoTrack> page(List<String> ids) => parseBuiltinRadioStations([
      for (final id in ids)
        {
          'name': 'Station $id',
          'stationuuid': id,
          'url_resolved': 'https://example.com/$id',
          'lastcheckok': 1,
        },
    ]);

    test('tag search URI carries tag, paging and mirror host', () {
      final uri = builtinRadioTagSearchUri('lofi', offset: 100);
      expect(uri.path, '/json/stations/search');
      expect(uri.queryParameters['tag'], 'lofi');
      expect(uri.queryParameters.containsKey('name'), isFalse);
      expect(uri.queryParameters['hidebroken'], 'true');
      expect(uri.queryParameters['limit'], '$builtinRadioRawPageSize');
      expect(uri.queryParameters['offset'], '100');
      expect(
        builtinRadioTagSearchUri('lofi', host: builtinRadioHosts[1]).host,
        'fi1.api.radio-browser.info',
      );
    });

    test('name and tag pages merge name-first, deduped', () async {
      final merged = await resolveBuiltinRadioSearchPages(
        Future.value(page(['n1', 'both'])),
        Future.value(page(['both', 't1', 't2'])),
      );
      expect(merged.map((t) => t.id), ['n1', 'both', 't1', 't2']);
    });

    test('one failed page never hides the other page', () async {
      final tagOnly = await resolveBuiltinRadioSearchPages(
        Future.error(const HttpException('name down')),
        Future.value(page(['t1'])),
      );
      expect(tagOnly.map((t) => t.id), ['t1']);
      final nameOnly = await resolveBuiltinRadioSearchPages(
        Future.value(page(['n1'])),
        Future.error(const HttpException('tag down')),
      );
      expect(nameOnly.map((t) => t.id), ['n1']);
    });

    test('both pages failing rethrows honestly', () async {
      await expectLater(
        resolveBuiltinRadioSearchPages(
          Future.error(const HttpException('name down')),
          Future.error(const HttpException('tag down')),
        ),
        throwsA(
          isA<HttpException>().having(
            (e) => e.message,
            'message',
            contains('tag down'),
          ),
        ),
      );
    });
  });
}
