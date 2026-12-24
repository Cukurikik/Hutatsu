import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus227 camelCase identity keys', () {
    test('map dump photoUrl eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{photoUrl: https://cdn.example/p/99887766.jpg, eps: 12}',
      );
      expect(out, isNot(contains('99887766')));
      expect(out, contains('eps: 12'));
    });

    test('map dump coverUrl eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{coverUrl: https://cdn.example/c/99887766.jpg, eps: 12}',
      );
      expect(out, isNot(contains('99887766')));
      expect(out, contains('eps: 12'));
    });

    test('key= photoUrl eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        'photoUrl=https://cdn.example/p/99887766.jpg eps=12',
      );
      expect(out, isNot(contains('99887766')));
      expect(out, contains('eps=12'));
    });

    test('prose photoUrl without separator survives', () {
      const s = 'photoUrl is a key name here';
      expect(LogRedaction.redact(s), s);
    });

    test('neighbour photo cover keys survive', () {
      expect(
        LogRedaction.redact('{photo: placeholder, eps: 12}'),
        contains('placeholder'),
      );
      expect(
        LogRedaction.redact('{cover: placeholder, eps: 12}'),
        contains('placeholder'),
      );
    });
  });
}
