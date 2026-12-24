import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin203 Authorization JSON berkutip', () {
    test('JSON Bearer huruf-saja tidak bocor', () {
      final out = LogRedaction.redact(
        '{"authorization":"Bearer abcdefghij","retry":2}',
      );
      expect(out, isNot(contains('abcdefghij')));
      expect(out, contains('"retry":2'));
    });

    test('JSON Basic huruf-saja tidak bocor', () {
      final out = LogRedaction.redact(
        "{'Authorization': 'Basic qwertyuiop'}",
      );
      expect(out, isNot(contains('qwertyuiop')));
    });

    test('bentuk header lama tetap persis', () {
      expect(
        LogRedaction.redact('Authorization: Bearer abcdefghij retry=2'),
        'Authorization: <redacted> retry=2',
      );
    });
  });
}
