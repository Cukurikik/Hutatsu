import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus240 personal tags list', () {
    test('personal map tags eaten, neighbours survive', () {
      final out = LogRedaction.redact(
        '{rating: 5, note: rahasia pribadi saya240, '
        'tags: [favorit saya240, tontonan rahasia240], '
        'episodeNotes: {ep1: rahasia240}, isAdult: false}',
      );
      expect(out, isNot(contains('favorit saya240')));
      expect(out, isNot(contains('tontonan rahasia240')));
      expect(out, contains('rating: 5'));
      expect(out, contains('isAdult: false'));
    });

    test('payload and equals shapes eaten', () {
      final json = LogRedaction.redact(
        '{"note":"rahasia240","tags":["favorit saya240","rahasia240"],'
        '"rating":5}',
      );
      expect(json, isNot(contains('favorit saya240')));
      expect(json, isNot(contains('rahasia240')));
      expect(json, contains('"rating":5'));
      final eq = LogRedaction.redact(
        'tags=[favorit240, rahasia240] rating=5 mode=auto',
      );
      expect(eq, isNot(contains('favorit240')));
      expect(eq, isNot(contains('rahasia240')));
      expect(eq, contains('rating=5'));
      expect(eq, contains('mode=auto'));
    });

    test('old pins and empty list survive', () {
      const s = '{userId: 42, hostId: 7, name: lobby, tags: [a], eps: 12}';
      expect(LogRedaction.redact(s), s);
      const empty = '{rating: 5, tags: [], mode: auto}';
      expect(LogRedaction.redact(empty), empty);
      expect(
        LogRedaction.redact('boot code=200 code=net mode=auto'),
        contains('code=200'),
      );
    });
  });
}
