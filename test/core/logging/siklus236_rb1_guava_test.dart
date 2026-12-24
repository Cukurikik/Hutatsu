import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus236 keyed personal note', () {
    test('map dump note eaten, neighbours survive', () {
      final out = LogRedaction.redact(
        '{rating: 5, note: rahasia pribadi saya236, tags: [a]}',
      );
      expect(out, isNot(contains('rahasia pribadi saya236')));
      expect(out, contains('rating: 5'));
      expect(out, contains('tags: [a]'));
    });

    test('payload note eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"note":"catatan rahasia236","rating":5}',
      );
      expect(out, isNot(contains('catatan rahasia236')));
      expect(out, contains('"rating":5'));
    });

    test('single word note eaten like bio', () {
      expect(LogRedaction.redact('note=satu236'), 'note=<redacted>');
      expect(
        LogRedaction.redact('{bio: rahasia236, rating: 5}'),
        isNot(contains('rahasia236')),
      );
    });

    test('neighbour keys and prose survive', () {
      const s = 'context: normal, status: ok, mode: note';
      expect(LogRedaction.redact(s), s);
      const prose = 'catatan tanpa separator di prosa biasa';
      expect(LogRedaction.redact(prose), prose);
    });
  });
}
