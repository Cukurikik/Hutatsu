import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus230 TV pairing credential keys', () {
    test('payload appSecret eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"appSecret":"hashSecret230value","ok":true}',
      );
      expect(out, isNot(contains('hashSecret230value')));
      expect(out, contains('"ok":true'));
    });

    test('map dump appSecret eaten, neighbour survives', () {
      final out =
          LogRedaction.redact('{appSecret: hashSecret230, status: approved}');
      expect(out, isNot(contains('hashSecret230')));
      expect(out, contains('status: approved'));
    });

    test('payload trackerBlob eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"trackerBlob":"blobSecret230value","trackersOnly":true}',
      );
      expect(out, isNot(contains('blobSecret230value')));
      expect(out, contains('"trackersOnly":true'));
    });

    test('map dump trackerBlob eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{trackerBlob: blobSecret230, trackersOnly: true}',
      );
      expect(out, isNot(contains('blobSecret230')));
      expect(out, contains('trackersOnly: true'));
    });

    test('prose without separator survives', () {
      const s = 'the appSecret field and trackerBlob value are documented';
      expect(LogRedaction.redact(s), s);
    });

    test('neighbour app/status keys and userId survive', () {
      expect(
        LogRedaction.redact('{app: hutatsu, status: pending, eps: 12}'),
        contains('hutatsu'),
      );
      expect(
        LogRedaction.redact('{"refreshToken":"segar456rahasia","userId":42}'),
        contains('"userId":42'),
      );
    });
  });
}
