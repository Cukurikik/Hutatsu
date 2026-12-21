import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/builtin_librivox.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

void main() {
  group('parseBuiltinLibrivoxBooks', () {
    test('extended catalog book carries first chapter MP3', () {
      final tracks = parseBuiltinLibrivoxBooks({
        'books': [
          {
            'id': '47',
            'title': 'Count of Monte Cristo',
            'totaltimesecs': '178995',
            'authors': [
              {'first_name': 'Alexandre', 'last_name': 'Dumas'},
            ],
            'sections': [
              {
                'id': '121010',
                'section_number': '1',
                'title': 'Marseilles',
                'listen_url':
                    'https://www.archive.org/download/x/ch1.mp3',
                'playtime': '1179',
              },
            ],
          },
        ],
      });
      expect(tracks, hasLength(1));
      expect(tracks.single.id, 'book:47');
      expect(tracks.single.artistLine, 'Alexandre Dumas');
      expect(tracks.single.album, 'LibriVox');
      expect(
        builtinLibrivoxStreamUrl(tracks.single),
        'https://www.archive.org/download/x/ch1.mp3',
      );
      expect(builtinLibrivoxBookId(tracks.single), '47');
    });

    test('search book without sections keeps book id only', () {
      final tracks = parseBuiltinLibrivoxBooks({
        'books': [
          {'id': '253', 'title': 'Pride and Prejudice'},
        ],
      });
      expect(tracks.single.title, 'Pride and Prejudice');
      expect(builtinLibrivoxStreamUrl(tracks.single), isNull);
      expect(builtinLibrivoxBookId(tracks.single), '253');
    });

    test('malformed and cleartext entries never throw or leak', () {
      expect(parseBuiltinLibrivoxBooks(null), isEmpty);
      expect(parseBuiltinLibrivoxBooks({'error': 'x'}), isEmpty);
      final tracks = parseBuiltinLibrivoxBooks({
        'books': [
          {'id': '', 'title': 'No id'},
          {'id': '1', 'title': ''},
          'junk',
          {
            'id': '2',
            'title': 'Cleartext chapter',
            'sections': [
              {'listen_url': 'http://example.com/ch1.mp3'},
            ],
          },
          {'id': '2', 'title': 'Duplicate'},
        ],
      });
      expect(tracks, hasLength(1));
      expect(builtinLibrivoxStreamUrl(tracks.single), isNull);
    });
  });

  group('parseBuiltinLibrivoxSections', () {
    test('chapter queue in order, dead chapters dropped', () {
      final tracks = parseBuiltinLibrivoxSections({
        'books': [
          {
            'id': '47',
            'title': 'Count of Monte Cristo',
            'authors': [
              {'first_name': 'Alexandre', 'last_name': 'Dumas'},
            ],
            'sections': [
              {
                'id': '1',
                'section_number': '1',
                'title': 'Arrival',
                'listen_url': 'https://a.b/ch1.mp3',
                'playtime': '60',
              },
              {
                'id': '2',
                'section_number': '2',
                'title': 'Broken',
                'listen_url': 'http://a.b/ch2.mp3',
              },
              {
                'id': '3',
                'section_number': '3',
                'title': 'Departure',
                'listen_url': 'https://a.b/ch3.mp3',
                'playtime': 90,
              },
            ],
          },
        ],
      });
      expect(tracks.map((t) => t.title), ['1. Arrival', '3. Departure']);
      expect(tracks.first.album, 'Count of Monte Cristo');
      expect(tracks.first.durationMs, 60000);
      expect(tracks.last.durationMs, 90000);
    });

    test('empty payload is empty, not a crash', () {
      expect(parseBuiltinLibrivoxSections(null), isEmpty);
      expect(parseBuiltinLibrivoxSections({'books': []}), isEmpty);
    });
  });

  group('uris and filter', () {
    test('search uri uses the verified title-prefix form', () {
      final uri = builtinLibrivoxSearchUri('pride');
      expect(uri.host, 'librivox.org');
      expect(uri.path, contains('/title/'));
      expect(uri.path, contains('pride'));
      expect(uri.queryParameters['format'], 'json');
    });

    test('search uri pages by offset, page one has none', () {
      final first = builtinLibrivoxSearchUri('the');
      expect(first.queryParameters['limit'], '20');
      expect(first.queryParameters.containsKey('offset'), isFalse);
      final next = builtinLibrivoxSearchUri(
        'the',
        offset: builtinLibrivoxSearchPageSize,
      );
      expect(next.queryParameters['offset'], '20');
      expect(next.path, contains('the'));
    });

    test('multi-word search uri carries one token, never a space', () {
      // Live 2026-12-21: title/%5Epride%20and is HTTP 403, so
      // "pride and" / "count of monte cristo" from the search
      // box failed instead of finding the book.
      final uri = builtinLibrivoxSearchUri('pride and');
      expect(uri.path, contains('/title/'));
      expect(uri.path, contains('pride'));
      expect(uri.path, isNot(contains('%20')));
      expect(uri.path, isNot(contains('and')));
      expect(builtinLibrivoxSearchTokens('  Count of  Monte-Cristo! '), [
        'count',
        'of',
        'monte-cristo',
      ]);
      expect(builtinLibrivoxSearchTokens('a/b'), ['ab']);
    });

    test('author uri carries the surname token', () {
      final uri = builtinLibrivoxAuthorUri('jane austen', offset: 20);
      expect(uri.path, contains('/author/austen'));
      expect(uri.path, isNot(contains('%20')));
      expect(uri.queryParameters['offset'], '20');
      expect(
        builtinLibrivoxAuthorUri('dumas').path,
        contains('/author/dumas'),
      );
    });

    test('multi-word results must match every token', () {
      EchoTrack book(String id, String title, String author) => EchoTrack(
        extensionKey: builtinLibrivoxExtensionKey,
        id: id,
        title: title,
        artists: [author],
        trackJson: const {},
      );
      final books = [
        book('book:1', 'Pride and Prejudice', 'Jane Austen'),
        book('book:2', 'Pride and Prudence', 'Someone Else'),
        book('book:3', 'Emma', 'Jane Austen'),
      ];
      expect(
        filterBuiltinLibrivoxSearchResults(
          books,
          'pride and prejudice',
        ).map((b) => b.id),
        ['book:1'],
      );
      expect(
        filterBuiltinLibrivoxSearchResults(
          books,
          'jane austen',
        ).map((b) => b.id),
        ['book:1', 'book:3'],
      );
      // Single token: the server-side match stands as returned.
      expect(filterBuiltinLibrivoxSearchResults(books, 'pride'), books);
    });

    test('catalog uri pages by offset, page one has none', () {
      final first = builtinLibrivoxCatalogUri();
      expect(first.queryParameters['limit'], '12');
      expect(first.queryParameters.containsKey('offset'), isFalse);
      final next = builtinLibrivoxCatalogUri(offset: 12);
      expect(next.queryParameters['offset'], '12');
      expect(next.queryParameters['extended'], '1');
    });

    test('merge appends a page and drops overlap', () {
      EchoTrack book(String id) => EchoTrack(
        extensionKey: builtinLibrivoxExtensionKey,
        id: id,
        title: id,
        trackJson: const {},
      );
      final merged = mergeBuiltinLibrivoxBooks(
        [book('book:1'), book('book:2')],
        [book('book:2'), book('book:3')],
      );
      expect(merged.map((t) => t.id), [
        'book:1',
        'book:2',
        'book:3',
      ]);
      expect(
        mergeBuiltinLibrivoxBooks([book('book:1')], const []),
        hasLength(1),
      );
    });



    test('local filter matches title and author', () {
      EchoTrack book(String id, String title, String author) => EchoTrack(
        extensionKey: builtinLibrivoxExtensionKey,
        id: id,
        title: title,
        artists: [author],
        album: 'LibriVox',
        trackJson: const {},
      );
      final books = [
        book('book:1', 'Pride and Prejudice', 'Jane Austen'),
        book('book:2', 'Moby Dick', 'Herman Melville'),
      ];
      expect(filterBuiltinLibrivoxBooks(books, ''), hasLength(2));
      expect(
        filterBuiltinLibrivoxBooks(books, 'austen').single.title,
        'Pride and Prejudice',
      );
      expect(filterBuiltinLibrivoxBooks(books, 'zzz'), isEmpty);
    });

    test('stream url rejects cleartext and junk payloads', () {
      EchoTrack withUrl(Object? url) => EchoTrack(
        extensionKey: builtinLibrivoxExtensionKey,
        id: 'book:1',
        title: 'T',
        trackJson: {'streamUrl': url},
      );
      expect(builtinLibrivoxStreamUrl(withUrl('http://a.b/c')), isNull);
      expect(builtinLibrivoxStreamUrl(withUrl('not a url')), isNull);
      expect(builtinLibrivoxStreamUrl(withUrl(42)), isNull);
      expect(
        builtinLibrivoxStreamUrl(withUrl('https://a.b/c.mp3')),
        'https://a.b/c.mp3',
      );
    });
  });
}
