import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/builtin_radio.dart';
import 'package:dio/dio.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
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
          'name': 'Adult tagged',
          'stationuuid': 'uuid-4',
          'url_resolved': 'https://example.com/adult',
          'tags': 'adult talk',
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
      expect(tracks, hasLength(1));
      final track = tracks.single;
      expect(track.title, 'MANGORADIO');
      expect(track.extensionKey, builtinRadioExtensionKey);
      expect(track.artistLine, contains('Germany'));
      expect(
        builtinRadioStreamUrl(track),
        'https://mangoradio.stream.laut.fm/mangoradio',
      );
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
}
