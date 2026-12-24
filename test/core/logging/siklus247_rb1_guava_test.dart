import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus247 artists/genres/studios/cast list keys', () {
    test('map list dumps eaten, neighbours survive', () {
      final out = LogRedaction.redact(
        '{artists: [Secret Artist One, Other Singer], id: 7, '
        'genres: [Secret Genre One, Drama], year: 2024, '
        'studios: [Secret Studio Works, Bones], status: finished, '
        'cast: [Secret Actor Name, Voice Star], subCount: 12}',
      );
      expect(out, isNot(contains('Secret Artist One')));
      expect(out, isNot(contains('Secret Genre One')));
      expect(out, isNot(contains('Secret Studio Works')));
      expect(out, isNot(contains('Secret Actor Name')));
      expect(out, contains('artists: <redacted>'));
      expect(out, contains('genres: <redacted>'));
      expect(out, contains('studios: <redacted>'));
      expect(out, contains('cast: <redacted>'));
      expect(out, contains('id: 7'));
      expect(out, contains('year: 2024'));
      expect(out, contains('status: finished'));
      expect(out, contains('subCount: 12'));
    });

    test('equals and quoted JSON list shapes eaten', () {
      final out = LogRedaction.redact(
        'artists=[Secret Artist One] id=7 '
        '"genres": ["Secret Genre", "Drama"], "year": 2024 '
        'studios=[Secret Studio] cast=[Secret Actor]',
      );
      expect(out, isNot(contains('Secret Artist One')));
      expect(out, isNot(contains('Secret Genre')));
      expect(out, isNot(contains('Secret Studio')));
      expect(out, isNot(contains('Secret Actor')));
      expect(out, contains('id=7'));
      expect(out, contains('"year": 2024'));
    });

    test('empty, single-letter, non-list and old pins survive', () {
      expect(
        LogRedaction.redact('{artists: [], genres: [], studios: [], cast: []}'),
        '{artists: [], genres: [], studios: [], cast: []}',
      );
      expect(
        LogRedaction.redact('{artists: [a], genres: [x], cast: [y]}'),
        '{artists: [a], genres: [x], cast: [y]}',
      );
      expect(
        LogRedaction.redact('{cast: true, genres: none, artists: unknown, studios: 3}'),
        '{cast: true, genres: none, artists: unknown, studios: 3}',
      );
      expect(LogRedaction.redact('name: lobby'), 'name: lobby');
      expect(LogRedaction.redact('userId: 42'), 'userId: 42');
      expect(LogRedaction.redact('code=200'), 'code=200');
      expect(LogRedaction.redact('code=net'), 'code=net');
      expect(LogRedaction.redact('tags: [a]'), 'tags: [a]');
      expect(LogRedaction.redact('description=none'), 'description=none');
      expect(LogRedaction.redact('overview=none'), 'overview=none');
      expect(LogRedaction.redact('album=none'), 'album=none');
      expect(LogRedaction.redact('title=none'), 'title=none');
      final out = LogRedaction.redact('{actorId: 123, userId: 42, hostId: 9}');
      expect(out, contains('actorId: 123'));
      expect(out, contains('userId: 42'));
      expect(out, contains('hostId: 9'));
    });
  });
}
