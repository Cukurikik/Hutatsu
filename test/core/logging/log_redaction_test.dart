import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/app_logger.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('LogRedaction.redact credentials', () {
    test('Authorization Basic does not leak the base64 credential', () {
      final out = LogRedaction.redact(
        'Authorization: Basic dXNlcjpwYXNzd29yZA== retry=2',
      );
      expect(out, isNot(contains('dXNlcjpwYXNzd29yZA')));
      expect(out, contains('Authorization: <redacted>'));
      expect(out, contains('retry=2'));
    });

    test('Authorization Bearer and bare token are fully eaten', () {
      expect(
        LogRedaction.redact('Authorization: Bearer abc.def.ghi'),
        'Authorization: <redacted>',
      );
      expect(
        LogRedaction.redact('authorization=rawtokenvalue'),
        'authorization=<redacted>',
      );
      expect(
        LogRedaction.redact('Bearer standalone-token-value'),
        isNot(contains('standalone-token-value')),
      );
    });

    test('underscore key names are redacted in JSON and pairs', () {
      final json = LogRedaction.redact(
        '{"access_token":"aaa111","refresh_token":"bbb222",'
        '"client_secret":"ccc333","api_key":"ddd444"}',
      );
      for (final secret in ['aaa111', 'bbb222', 'ccc333', 'ddd444']) {
        expect(json, isNot(contains(secret)), reason: secret);
      }
      expect(
        LogRedaction.redact('x-api-key: header-secret-value'),
        isNot(contains('header-secret-value')),
      );
    });

    test('cookie headers are eaten whole, whatever the cookie names', () {
      final out = LogRedaction.redact(
        'Cookie: cf_clearance=clear123; PHPSESSID=sess456; theme=dark',
      );
      expect(out, isNot(contains('clear123')));
      expect(out, isNot(contains('sess456')));
      expect(out, 'Cookie: <redacted>');
      expect(
        LogRedaction.redact('Set-Cookie: connect.sid=s%3Aabc; Path=/'),
        'Set-Cookie: <redacted>',
      );
    });

    test('URL userinfo and sensitive query params are redacted', () {
      final out = LogRedaction.redact(
        'GET https://user:hunter2@host.example/watch'
        '?token=tok123&page=2&sig=signed456&code=oauth789&quality=hd',
      );
      expect(out, isNot(contains('hunter2')));
      expect(out, isNot(contains('tok123')));
      expect(out, isNot(contains('signed456')));
      expect(out, isNot(contains('oauth789')));
      expect(out, contains('page=2'));
      expect(out, contains('quality=hd'));
      expect(out, contains('host.example/watch'));
    });

    test('known token prefixes, jwt, email and standard keys still go', () {
      final out = LogRedaction.redact(
        'ghp_1234567890abcdefghij sk-1234567890abcdefgh '
        'eyAbc123._payLoad-9.sig_ABC someone@example.com '
        'standard_2c3735bd0e4461c4813c4359d0617ba5',
      );
      expect(out, isNot(contains('ghp_1234')));
      expect(out, isNot(contains('sk-1234')));
      expect(out, isNot(contains('eyAbc123')));
      expect(out, isNot(contains('@example.com')));
      expect(out, isNot(contains('standard_2c37')));
    });

    test('keyed titles and search text never reach a sink', () {
      final out = LogRedaction.redact(
        'scrobble ep3 (mal=42 title="Judul Dewasa Contoh") -> ok '
        'query="kata kunci pribadi"',
      );
      expect(out, isNot(contains('Judul Dewasa')));
      expect(out, isNot(contains('kata kunci')));
      expect(out, contains('mal=42'));
      expect(out, contains('title=<redacted>'));
    });

    test('signed-url and header-map shapes are redacted', () {
      final out = LogRedaction.redact(
        'https://cdn.example/v.mp4?X-Amz-Signature=deadbeefcafe&exp=9 '
        "{'cookie': 'sessionid=mapsecret123', 'accept': 'video/*'}",
      );
      expect(out, isNot(contains('deadbeefcafe')));
      expect(out, isNot(contains('mapsecret123')));
      expect(out, contains('exp=9'));
      expect(out, contains('video/*'));
    });

    test('ordinary log lines survive untouched', () {
      const line = '[boot] stage=supabase author=system code=200 '
          'title=none results=12 session expired token refreshed';
      expect(LogRedaction.redact(line), line);
    });
  });

  group('LogPrivacyMode gate', () {
    tearDown(() => AppLogger.instance.clearForTest());

    test('kids and incognito drop the body, keep only a static tag', () {
      for (final mode in [LogPrivacyMode.kids, LogPrivacyMode.incognito]) {
        expect(
          LogRedaction.applyPrivacy('[AniList] title="Rahasia" ep1', mode),
          '[AniList] <private>',
        );
        expect(
          LogRedaction.applyPrivacy('judul tanpa tag sama sekali', mode),
          '<private>',
        );
      }
    });

    test('normal mode redacts but keeps the line', () {
      expect(
        LogRedaction.applyPrivacy(
          '[boot] token=abc123 stage=ok',
          LogPrivacyMode.normal,
        ),
        '[boot] token=<redacted> stage=ok',
      );
    });

    test('logger stores placeholders in private mode, console included',
        () {
      final log = AppLogger.instance..clearForTest();
      log.setPrivacyMode(LogPrivacyMode.incognito);
      log.log('[player] playing Judul Rahasia ep1');
      log.logError('failed Judul Rahasia', null);
      expect(log.contents, isNot(contains('Judul Rahasia')));
      expect(log.contents, contains('[player] <private>'));
      expect(log.contents, contains('<private>'));
    });

    test('entering private mode clears the pre-existing buffer', () {
      final log = AppLogger.instance..clearForTest();
      log.log('[player] playing Judul Sebelumnya');
      expect(log.contents, contains('Judul Sebelumnya'));
      log.setPrivacyMode(LogPrivacyMode.kids);
      expect(log.contents, isNot(contains('Judul Sebelumnya')));
      log.setPrivacyMode(LogPrivacyMode.normal);
      log.log('[boot] stage=ok');
      expect(log.contents, contains('stage=ok'));
    });

    test('AppLogger.redact is fail-closed in private mode for egress', () {
      final log = AppLogger.instance..clearForTest();
      log.setPrivacyMode(LogPrivacyMode.kids);
      expect(AppLogger.redact('error with Judul Rahasia'), '<private>');
      log.setPrivacyMode(LogPrivacyMode.normal);
      expect(
        AppLogger.redact('error token=abc123'),
        'error token=<redacted>',
      );
    });

    test('private mode also clears the on-disk log', () async {
      final dir = await Directory.systemTemp.createTemp('log-privacy');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/hutatsu.log');
      final log = AppLogger.instance..clearForTest();
      await log.initAt(file);
      log.log('[player] playing Judul Di Disk');
      await log.flush();
      expect(await file.readAsString(), contains('Judul Di Disk'));
      log.setPrivacyMode(LogPrivacyMode.incognito);
      await log.flush();
      expect(await file.readAsString(), isNot(contains('Judul Di Disk')));
    });
  });
}
