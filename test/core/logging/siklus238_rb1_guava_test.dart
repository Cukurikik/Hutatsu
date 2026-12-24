import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus238 keyed code map', () {
    test('map dump OAuth code eaten, neighbours survive', () {
      final out = LogRedaction.redact(
        '{code: oauthcode238rahasia, grant_type: authorization_code, '
        'code_verifier: verifier238rahasia}',
      );
      expect(out, isNot(contains('oauthcode238rahasia')));
      expect(out, isNot(contains('verifier238rahasia')));
      expect(out, contains('grant_type: authorization_code'));
    });

    test('payload and single-quoted code eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"code":"oauthcode238rahasia","grant_type":"authorization_code"}',
      );
      expect(out, isNot(contains('oauthcode238rahasia')));
      expect(out, contains('"grant_type":"authorization_code"'));
      final single = LogRedaction.redact(
        "{'code': 'paircode238', 'status': 'pending'}",
      );
      expect(single, isNot(contains('paircode238')));
      expect(single, contains("'status': 'pending'"));
    });

    test('numeric code and equals pins survive', () {
      const mapNumeric = '{code: 23870, version: 2.3.7}';
      expect(LogRedaction.redact(mapNumeric), mapNumeric);
      const jsonNumeric = '{"code":200,"ok":true}';
      expect(LogRedaction.redact(jsonNumeric), jsonNumeric);
      const boot = '[boot] stage=supabase author=system code=200 '
          'title=none results=12';
      expect(LogRedaction.redact(boot), boot);
      expect(
        LogRedaction.redact('showTvPlaybackErrorDialog code=net show=tv/123'),
        contains('code=net'),
      );
    });

    test('userId and one-word name pins survive', () {
      const s = '{userId: 42, name: lobby, eps: 12}';
      expect(LogRedaction.redact(s), s);
    });
  });
}
