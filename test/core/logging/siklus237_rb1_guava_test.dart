import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus237 keyed personal episode map', () {
    test('map dump episodeNotes eaten whole, neighbours survive', () {
      final out = LogRedaction.redact(
        '{rating: 5, episodeNotes: {ep1: rahasia237 satu, '
        'ep2: rahasia237 dua}, tags: [a]}',
      );
      expect(out, isNot(contains('rahasia237')));
      expect(out, contains('rating: 5'));
      expect(out, contains('tags: [a]'));
    });

    test('payload episodeNotes and episodeLabels eaten, neighbour survives',
        () {
      final out = LogRedaction.redact(
        '{"episodeNotes":{"ep1":"rahasia237 satu"},'
        '"episodeLabels":{"ep1":"label237 pribadi"},"rating":5}',
      );
      expect(out, isNot(contains('rahasia237')));
      expect(out, isNot(contains('label237')));
      expect(out, contains('"rating":5'));
    });

    test('key= map and empty map eaten like note', () {
      expect(
        LogRedaction.redact('episodeNotes={ep1: rahasia237} status=ok'),
        isNot(contains('rahasia237')),
      );
      expect(
        LogRedaction.redact('{episodeLabels: {}, rating: 5}'),
        contains('rating: 5'),
      );
      expect(
        LogRedaction.redact('{note: rahasia237, rating: 5}'),
        isNot(contains('rahasia237')),
      );
    });

    test('count keys and prose survive', () {
      const s = 'episodeNotesCount: 3, episodeLabelCount: 2, status: ok';
      expect(LogRedaction.redact(s), s);
      const prose = 'catatan episode tanpa separator di prosa biasa';
      expect(LogRedaction.redact(prose), prose);
    });
  });
}
