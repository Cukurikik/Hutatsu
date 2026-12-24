import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus243 bare code equals long single-case', () {
    test('bare long lowercase-only code without digit eaten', () {
      final out = LogRedaction.redact(
        'code=abcdefghijklmnopqr '
        'grant_type=authorization_code mode=auto',
      );
      expect(out, isNot(contains('abcdefghijklmnopqr')));
      expect(out, contains('code=<redacted>'));
      expect(out, contains('grant_type=authorization_code'));
      expect(out, contains('mode=auto'));
    });

    test('bare long uppercase-only code eaten beside covered verifier', () {
      final out = LogRedaction.redact(
        'form grant_type=authorization_code '
        'code=ABCDEFGHIJKLMNOPQR'
        '&code_verifier=verifier243secretvalue0123456789 rating=5',
      );
      expect(out, isNot(contains('ABCDEFGHIJKLMNOPQR')));
      expect(out, isNot(contains('verifier243secretvalue0123456789')));
      expect(out, contains('code=<redacted>'));
      expect(out, contains('rating=5'));
    });

    test('old pins and separated long enums survive', () {
      const s = 'boot code=200 code=net code=preview_stale '
          'code=preview_stale_longer_enum_value '
          'code=SERVICE_UNAVAILABLE_LONGER '
          'code=abcdefghijklmnop.qr code=abcdefghijklmnop-qr '
          'code=abcdefghijklmnop_qr mode=auto';
      expect(LogRedaction.redact(s), s);
      const t = '{userId: 42, hostId: 7, name: lobby, tags: [a], eps: 12}';
      expect(LogRedaction.redact(t), t);
    });
  });
}
