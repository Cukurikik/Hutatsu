import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/search/title_suggestion_service.dart';

// Siklus257: TitleSuggestionService cast AniList/TMDB fields with
// `as String?`. One junk-typed entry (english: 123, media_type: 7,
// title: 42) threw, the outer catch swallowed it, and every valid
// sibling suggestion was lost with it — TMDB even retried once
// (600ms) before returning empty. Junk fields must degrade
// per-entry: skip the junk, keep the valid romaji/name fallback
// and every valid sibling, with no retry.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.anilist, this.tmdb);

  final Object anilist;
  final Object tmdb;
  int tmdbCalls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final isAni = options.uri.host.contains('anilist');
    if (!isAni) tmdbCalls++;
    return ResponseBody.fromString(
      jsonEncode(isAni ? anilist : tmdb),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

TitleSuggestionService _service(_Adapter adapter) =>
    TitleSuggestionService(Dio()..httpClientAdapter = adapter);

void main() {
  test('junk AniList title fields degrade per-entry, siblings survive',
      () async {
    final adapter = _Adapter(
      {
        'data': {
          'Page': {
            'media': [
              {
                'title': {'english': 123, 'romaji': 'Romaji Fallback'},
              },
              {
                'title': {'english': 'Valid Anime', 'romaji': true},
              },
              {
                'title': {'english': ['junk'], 'romaji': {'junk': 1}},
              },
              {'title': 'junk'},
              'junk',
            ],
          },
        },
      },
      {'results': <Object>[]},
    );
    expect(
      await _service(adapter).suggest('va'),
      ['Romaji Fallback', 'Valid Anime'],
    );
  });

  test('junk TMDB fields degrade per-entry without a retry', () async {
    final adapter = _Adapter(
      {
        'data': {
          'Page': {'media': <Object>[]},
        },
      },
      {
        'results': [
          {'media_type': 7, 'title': 'Junk Type'},
          {'media_type': 'movie', 'title': 42, 'name': 'Name Fallback'},
          {'media_type': 'person', 'name': 'A Person'},
          {'media_type': 'tv', 'name': 'Valid Show'},
          {'media_type': 'movie', 'title': ['junk']},
        ],
      },
    );
    expect(
      await _service(adapter).suggest('va'),
      ['Name Fallback', 'Valid Show'],
    );
    expect(adapter.tmdbCalls, 1, reason: 'junk must not trigger the retry');
  });

  test('all-junk payloads still read as empty, never throw', () async {
    final adapter = _Adapter(
      {
        'data': {
          'Page': {
            'media': [
              {
                'title': {'english': 1, 'romaji': 2},
              },
            ],
          },
        },
      },
      {
        'results': [
          {'media_type': 'movie', 'title': 3, 'name': 4},
        ],
      },
    );
    expect(await _service(adapter).suggest('va'), isEmpty);
    expect(adapter.tmdbCalls, 1);
  });

  test('valid payloads interleave and dedupe exactly as before', () async {
    final adapter = _Adapter(
      {
        'data': {
          'Page': {
            'media': [
              {
                'title': {'english': 'Anime One', 'romaji': 'Anime One R'},
              },
              {
                'title': {'english': null, 'romaji': 'Anime Two'},
              },
            ],
          },
        },
      },
      {
        'results': [
          {'media_type': 'movie', 'title': 'Film One'},
          {'media_type': 'tv', 'name': 'anime one'},
        ],
      },
    );
    expect(
      await _service(adapter).suggest('an'),
      ['Film One', 'Anime One', 'Anime Two'],
    );
  });
}
