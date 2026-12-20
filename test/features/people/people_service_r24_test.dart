// R24 karakterisasi PeopleService: wilayah people sebelumnya
// nol test. Perilaku nyata yang dipin: pemetaan AniList
// character/staff (dedupe VA + karya, peran, manga=reading,
// bio plain-text) dan TMDB (urut popularitas, peran dari
// billing order, URL gambar), plus kegagalan best-effort
// selalu null, bukan throw.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/people_service.dart';
import 'package:hutatsu/core/models/person.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);
  final ({int status, Object body}) Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final r = handler(options);
    return ResponseBody.fromString(
      jsonEncode(r.body),
      r.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

PeopleService _service(_FakeAdapter adapter) =>
    PeopleService(Dio()..httpClientAdapter = adapter);

PersonRef _ref(PersonSource source, int id) =>
    PersonRef(id: EntityNumericId(id), source: source, name: 'x');

void main() {
  group('AniList character', () {
    test('works, VA dedupe, role title-case, manga reading, plain bio',
        () async {
      final adapter = _FakeAdapter(
        (_) => (
          status: 200,
          body: {
            'data': {
              'Character': {
                'name': {'full': 'Anya', 'native': 'アーニャ'},
                'image': {'large': 'https://img/anya.png'},
                'description': 'Spy <b>kid</b>.<br>~!Secret!~ __bold__',
                'media': {
                  'edges': [
                    {
                      'characterRole': 'MAIN',
                      'node': {
                        'id': 11,
                        'idMal': 21,
                        'type': 'ANIME',
                        'title': {'romaji': 'Spy x Family', 'english': 'SxF'},
                        'coverImage': {'large': 'https://img/sxf.png'},
                      },
                      'voiceActors': [
                        {
                          'id': 31,
                          'name': {'full': 'VA One'},
                          'image': {'large': 'https://img/va.png'},
                        },
                        {
                          'id': 31,
                          'name': {'full': 'VA One'},
                          'image': {'large': 'https://img/va.png'},
                        },
                        {'id': 32, 'name': {'full': ''}},
                      ],
                    },
                    {
                      'characterRole': 'SUPPORTING',
                      'node': {
                        'id': 12,
                        'type': 'MANGA',
                        'title': {'romaji': 'Manga Only'},
                        'coverImage': {'medium': 'https://img/m.png'},
                      },
                      'voiceActors': [
                        {
                          'id': 33,
                          'name': {'full': 'VA Two'},
                        },
                      ],
                    },
                    {'characterRole': 'MAIN', 'node': {'title': {}}},
                    'bukan-map',
                  ],
                },
              },
            },
          },
        ),
      );
      final profile = await _service(adapter)
          .load(_ref(PersonSource.anilistCharacter, 7));
      expect(profile, isNotNull);
      expect(profile!.name, 'Anya');
      expect(profile.nativeName, 'アーニャ');
      expect(profile.photo, 'https://img/anya.png');
      expect(profile.subtitle, 'Character');
      expect(profile.description, 'Spy kid.\nSecret bold');
      expect(profile.works, hasLength(2));
      final first = profile.works.first;
      expect(first.title, 'SxF', reason: 'english menang atas romaji');
      expect(first.romaji, 'Spy x Family');
      expect(first.subtitle, 'Main');
      expect(first.malId, 21);
      expect(first.anilistId, 11);
      expect(first.isReading, isFalse);
      final second = profile.works[1];
      expect(second.title, 'Manga Only');
      expect(second.subtitle, 'Supporting');
      expect(second.isReading, isTrue);
      expect(second.cover, 'https://img/m.png',
          reason: 'medium dipakai bila large absen');
      // VA sama dari dua edge = satu chip; nama kosong dibuang.
      expect(profile.related.map((r) => r.id), [31, 33]);
      expect(profile.related.first.source, PersonSource.anilistStaff);
      // Query dikirim sebagai POST GraphQL dengan variabel id.
      final req = adapter.requests.single;
      expect(req.method, 'POST');
      expect(req.uri.host, 'graphql.anilist.co');
      expect((req.data as Map)['variables'], {'id': 7});
    });

    test('missing character / error status / malformed body -> null',
        () async {
      for (final body in <Object>[
        {'data': {'Character': null}},
        {'errors': [{'message': 'nope'}]},
        'bukan map',
      ]) {
        final adapter = _FakeAdapter((_) => (status: 200, body: body));
        expect(
          await _service(adapter)
              .load(_ref(PersonSource.anilistCharacter, 7)),
          isNull,
          reason: '$body',
        );
      }
      final failing = _FakeAdapter((_) => (status: 500, body: {}));
      expect(
        await _service(failing).load(_ref(PersonSource.anilistStaff, 7)),
        isNull,
        reason: '5xx ditelan best-effort, bukan throw ke halaman',
      );
    });
  });

  group('AniList staff', () {
    test('voiced + worked-on dedupe by title, occupation subtitle',
        () async {
      Map<String, dynamic> edge(
        String title,
        Map<String, dynamic> extra,
      ) => {
        ...extra,
        'node': {
          'id': title.hashCode.abs(),
          'type': 'ANIME',
          'title': {'english': title},
          'coverImage': {'large': 'https://img/x.png'},
        },
      };
      final adapter = _FakeAdapter(
        (_) => (
          status: 200,
          body: {
            'data': {
              'Staff': {
                'name': {'full': 'Mangaka'},
                'primaryOccupations': ['Mangaka', 'Illustrator'],
                'characterMedia': {
                  'edges': [
                    edge('Shared Title', {
                      'characters': [
                        {'name': {'full': 'Hero'}},
                      ],
                    }),
                  ],
                },
                'staffMedia': {
                  'edges': [
                    edge('Shared Title', {'staffRole': 'Director'}),
                    edge('Written Only', {'staffRole': 'Original Creator'}),
                  ],
                },
              },
            },
          },
        ),
      );
      final profile =
          await _service(adapter).load(_ref(PersonSource.anilistStaff, 9));
      expect(profile!.subtitle, 'Mangaka');
      expect(
        profile.works.map((w) => (w.title, w.subtitle)),
        [('Shared Title', 'Hero'), ('Written Only', 'Original Creator')],
        reason: 'judul sama dari dua seksi tampil sekali, yang pertama menang',
      );
    });
  });

  group('TMDB person', () {
    test('popularity order with title/id tie-break, billing role, images',
        () async {
      final adapter = _FakeAdapter((options) {
        if (options.uri.path.endsWith('/combined_credits')) {
          return (
            status: 200,
            body: {
              'cast': [
                {
                  'id': 3,
                  'name': 'Beta Show',
                  'media_type': 'tv',
                  'popularity': 10,
                  'order': 5,
                  'character': 'Sidekick',
                  'poster_path': '/beta.jpg',
                },
                {
                  'id': 2,
                  'title': 'alpha film',
                  'media_type': 'movie',
                  'popularity': 10,
                  'order': 0,
                  'character': 'Lead',
                },
                {
                  'id': 1,
                  'title': 'Top Film',
                  'media_type': 'movie',
                  'popularity': 99,
                  'character': 'Cameo',
                  'poster_path': '/top.jpg',
                },
                {'id': 4, 'title': '', 'popularity': 1000},
              ],
            },
          );
        }
        return (
          status: 200,
          body: {
            'name': 'Actor',
            'profile_path': '/actor.jpg',
            'biography': '  Bio text.  ',
            'known_for_department': 'Acting',
          },
        );
      });
      final profile =
          await _service(adapter).load(_ref(PersonSource.tmdb, 42));
      expect(profile!.name, 'Actor');
      expect(profile.photo, 'https://image.tmdb.org/t/p/w300/actor.jpg');
      expect(profile.description, 'Bio text.');
      expect(profile.subtitle, 'Acting');
      expect(profile.works.map((w) => w.title),
          ['Top Film', 'alpha film', 'Beta Show']);
      expect(profile.works[0].subtitle, 'Cameo',
          reason: 'tanpa order, nama karakter saja');
      expect(profile.works[0].cover,
          'https://image.tmdb.org/t/p/w342/top.jpg');
      expect(profile.works[1].subtitle, 'Main · Lead');
      expect(profile.works[1].cover, isNull);
      expect(profile.works[2].subtitle, 'Supporting · Sidekick');
      expect(profile.works[2].tmdbIsTv, isTrue);
      expect(profile.works[2].tmdbId, 3);
      expect(
        adapter.requests.map((r) => r.uri.path),
        ['/3/person/42', '/3/person/42/combined_credits'],
      );
    });

    test('empty name -> null; credits failure keeps profile, no works',
        () async {
      final noName = _FakeAdapter((_) => (status: 200, body: {'name': ''}));
      expect(await _service(noName).load(_ref(PersonSource.tmdb, 1)), isNull);

      final noCredits = _FakeAdapter(
        (options) => options.uri.path.endsWith('/combined_credits')
            ? (status: 404, body: {'status_message': 'gone'})
            : (status: 200, body: {'name': 'Solo', 'biography': '   '}),
      );
      final profile =
          await _service(noCredits).load(_ref(PersonSource.tmdb, 1));
      expect(profile!.name, 'Solo');
      expect(profile.description, isNull, reason: 'bio kosong -> null');
      expect(profile.works, isEmpty);
    });
  });
}
