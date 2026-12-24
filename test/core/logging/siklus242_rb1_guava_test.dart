import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus242 bare code equals long no digit', () {
    test('bare long mixed-case code without digit eaten', () {
      final out = LogRedaction.redact(
        'code=AbCdEfGhIjKlMnOpQrStUvWx '
        'grant_type=authorization_code mode=auto',
      );
      expect(out, isNot(contains('AbCdEfGhIjKlMnOpQrStUvWx')));
      expect(out, contains('code=<redacted>'));
      expect(out, contains('grant_type=authorization_code'));
      expect(out, contains('mode=auto'));
      final upper = LogRedaction.redact(
        'CODE=AbCdEfGhIjKlMnOpQrStUvWx mode=auto',
      );
      expect(upper, isNot(contains('AbCdEfGhIjKlMnOpQrStUvWx')));
      expect(upper, contains('CODE=<redacted>'));
    });

    test('form shape eaten beside covered verifier', () {
      final out = LogRedaction.redact(
        'form grant_type=authorization_code '
        'code=AbCdEfGhIjKlMnOpQrStUvWx'
        '&code_verifier=verifier242secretvalue0123456789 rating=5',
      );
      expect(out, isNot(contains('AbCdEfGhIjKlMnOpQrStUvWx')));
      expect(out, isNot(contains('verifier242secretvalue0123456789')));
      expect(out, contains('rating=5'));
    });

    test('old pins and long lowercase enum survive', () {
      const s = 'boot code=200 code=net code=preview_stale '
          'code=preview_stale_longer_enum_value mode=auto';
      expect(LogRedaction.redact(s), s);
      const t = '{userId: 42, hostId: 7, name: lobby, tags: [a], eps: 12}';
      expect(LogRedaction.redact(t), t);
    });
  });
}
