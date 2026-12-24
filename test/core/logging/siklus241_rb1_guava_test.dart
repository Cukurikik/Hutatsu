import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus241 bare code equals long', () {
    test('bare long code eaten, neighbours survive', () {
      final out = LogRedaction.redact(
        'code=AbC241xYzLongOAuthCodeValue0123456789 '
        'grant_type=authorization_code mode=auto',
      );
      expect(out, isNot(contains('AbC241xYzLongOAuthCodeValue0123456789')));
      expect(out, contains('code=<redacted>'));
      expect(out, contains('grant_type=authorization_code'));
      expect(out, contains('mode=auto'));
    });

    test('form shape eaten beside covered verifier', () {
      final out = LogRedaction.redact(
        'form code=AbC241xYzLongOAuthCodeValue0123456789'
        '&code_verifier=verifier241secretvalue0123456789 rating=5',
      );
      expect(out, isNot(contains('AbC241xYzLongOAuthCodeValue0123456789')));
      expect(out, isNot(contains('verifier241secretvalue0123456789')));
      expect(out, contains('rating=5'));
    });

    test('old pins and short codes survive', () {
      const s = 'boot code=200 code=net code=preview_stale mode=auto';
      expect(LogRedaction.redact(s), s);
      const t = '{userId: 42, hostId: 7, name: lobby, tags: [a], eps: 12}';
      expect(LogRedaction.redact(t), t);
    });
  });
}
