import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus248 keywords list key', () {
    test('map list dump eaten, neighbours survive', () {
      final out = LogRedaction.redact(
        '{keywords: [Secret Genre One, Secret English Title], id: 7, '
        'count: 2}',
      );
      expect(out, isNot(contains('Secret Genre One')));
      expect(out, isNot(contains('Secret English Title')));
      expect(out, contains('keywords: <redacted>'));
      expect(out, contains('id: 7'));
      expect(out, contains('count: 2'));
    });

    test('equals and quoted JSON list shapes eaten', () {
      final out = LogRedaction.redact(
        'keywords=[Secret Genre One, Other Phrase] count=2 '
        '"keywords": ["Secret Genre", "Secret Title"], "id": 7',
      );
      expect(out, isNot(contains('Secret Genre One')));
      expect(out, isNot(contains('Other Phrase')));
      expect(out, isNot(contains('Secret Title')));
      expect(out, contains('count=2'));
      expect(out, contains('"id": 7'));
    });

    test('empty, single-letter, non-list, singular and old pins survive', () {
      expect(LogRedaction.redact('{keywords: [], id: 7}'),
          '{keywords: [], id: 7}');
      expect(LogRedaction.redact('{keywords: [a], id: 7}'),
          '{keywords: [a], id: 7}');
      expect(LogRedaction.redact('{keywords: none, id: 7}'),
          '{keywords: none, id: 7}');
      expect(LogRedaction.redact('{keyword: [Secret Genre One], id: 7}'),
          '{keyword: [Secret Genre One], id: 7}');
      expect(LogRedaction.redact('name: lobby'), 'name: lobby');
      expect(LogRedaction.redact('userId: 42'), 'userId: 42');
      expect(LogRedaction.redact('code=200'), 'code=200');
      expect(LogRedaction.redact('code=net'), 'code=net');
      expect(LogRedaction.redact('tags: [a]'), 'tags: [a]');
      expect(LogRedaction.redact('title=none'), 'title=none');
      final out = LogRedaction.redact(
        '{artists: [Secret Artist One], actorId: 123, hostId: 9}',
      );
      expect(out, contains('artists: <redacted>'));
      expect(out, contains('actorId: 123'));
      expect(out, contains('hostId: 9'));
    });
  });
}
