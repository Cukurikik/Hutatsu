import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/share/android_share_intent.dart';
import 'package:hutatsu/core/share/share_inbox.dart';

const fullGate = ShareGate(identityLoaded: true, identityKey: 'owner:p1');
const optedOutGate = ShareGate(
  identityLoaded: true,
  optedIn: false,
  identityKey: 'owner:p1',
);
const incognitoGate = ShareGate(
  identityLoaded: true,
  incognito: true,
  identityKey: 'owner:p1',
);
const unknownGate = ShareGate();

Map<String, Object?> raw({
  Object? text = 'Frieren',
  Object? subject,
  Object? mime = 'text/plain',
  Object? hasStream = false,
  Object? oversize = false,
}) => {
  'text': text,
  'subject': subject,
  'mime': mime,
  'hasStream': hasStream,
  'oversize': oversize,
};

ShareDecision decide(Map<String, Object?> payload, [ShareGate gate = fullGate]) {
  final parsed = parseAndroidSharePayload(payload);
  if (parsed == null) return const ShareDiscard();
  return classifyAndroidShare(parsed, gate);
}

void main() {
  group('android share payload parsing', () {
    test('accepts text/plain, charset parameter tolerated', () {
      expect(parseAndroidSharePayload(raw()), isNotNull);
      expect(
        parseAndroidSharePayload(raw(mime: 'text/plain; charset=utf-8')),
        isNotNull,
      );
    });

    test('refuses other mime types, streams, oversize, malformed', () {
      expect(parseAndroidSharePayload(raw(mime: 'text/html')), isNull);
      expect(parseAndroidSharePayload(raw(mime: 'image/png')), isNull);
      expect(parseAndroidSharePayload(raw(mime: null)), isNull);
      // A stream attached refuses the whole payload, text included.
      expect(parseAndroidSharePayload(raw(hasStream: true)), isNull);
      expect(parseAndroidSharePayload(raw(oversize: true)), isNull);
      expect(parseAndroidSharePayload(raw(hasStream: 'yes')), isNull);
      expect(parseAndroidSharePayload(raw(text: 42)), isNull);
      expect(parseAndroidSharePayload('Frieren'), isNull);
      expect(parseAndroidSharePayload(null), isNull);
    });

    test('caps raw text and subject, refuses empty and NUL', () {
      expect(
        parseAndroidSharePayload(
          raw(text: 'a' * (AndroidSharePayload.maxRawTextLength + 1)),
        ),
        isNull,
      );
      expect(
        parseAndroidSharePayload(
          raw(subject: 'a' * (AndroidSharePayload.maxSubjectLength + 1)),
        ),
        isNull,
      );
      expect(parseAndroidSharePayload(raw(text: '  ', subject: '')), isNull);
      expect(parseAndroidSharePayload(raw(text: 'a\u0000b')), isNull);
    });

    test('subject alone is usable, subject with text is ignored', () {
      final only = decide(raw(text: null, subject: 'Frieren'));
      expect(only, isA<ShareSearch>());
      expect((only as ShareSearch).query, 'Frieren');
      final both = decide(
        raw(text: 'https://example.com/title', subject: 'Secret Page Title'),
      );
      expect(both, isA<ShareSaveLink>());
      expect((both as ShareSaveLink).url, 'https://example.com/title');
    });
  });

  group('android share classification', () {
    test('plain text searches sanitized, long text searches its head', () {
      final d = decide(raw(text: '  Frieren\n\tseason 2 '));
      expect((d as ShareSearch).query, 'Frieren season 2');
      final long = decide(raw(text: 'word ' * 400));
      expect(long, isA<ShareSearch>());
      // A colon in a title is not a blocked scheme.
      expect(decide(raw(text: 'Re:Zero')), isA<ShareSearch>());
    });

    test('bidi and zero-width characters are stripped from search', () {
      final d = decide(raw(text: 'Fri\u202Eeren\u200B'));
      expect((d as ShareSearch).query, 'Frieren');
    });

    test('browser shape: URL in text wins, tracking stripped on save', () {
      final d = decide(
        raw(
          text: 'Some Title\n\nhttps://example.com/watch/1?utm_source=x&id=7',
        ),
      );
      expect((d as ShareSaveLink).url, 'https://example.com/watch/1?id=7');
    });

    test('URL tail punctuation and wrapping brackets are trimmed', () {
      final d = decide(raw(text: '(see https://example.com/a).'));
      expect((d as ShareSaveLink).url, 'https://example.com/a');
      final balanced = decide(raw(text: 'https://example.com/a_(b)'));
      expect((balanced as ShareSaveLink).url, 'https://example.com/a_(b)');
    });

    test('hutatsu title link opens detail, other hosts refused', () {
      final link =
          'hutatsu://open?s=src1&u=${Uri.encodeComponent('https://example.com/t')}'
          '&t=Frieren';
      expect(decide(raw(text: 'Watch this $link')), isA<ShareOpenDetail>());
      expect(decide(raw(text: 'hutatsu://pair?code=123456')),
          isA<ShareDiscard>());
      expect(decide(raw(text: 'hutatsu://search?q=frieren')),
          isA<ShareDiscard>());
      expect(decide(raw(text: 'hutatsu://continue')), isA<ShareDiscard>());
    });

    test('site open URL opens detail through the same gate', () {
      final site = '${Environment.siteOpenUrl}'
          '?s=src1&u=${Uri.encodeComponent('https://example.com/t')}';
      expect(decide(raw(text: site)), isA<ShareOpenDetail>());
    });

    test('dangerous schemes anywhere discard the whole share', () {
      for (final text in [
        'javascript:alert(1)',
        'check file:///etc/passwd',
        'content://media/external/video/1',
        'intent://scan#Intent;scheme=zxing;end',
        'data:text/html;base64,SGVsbG8=',
      ]) {
        expect(decide(raw(text: text)), isA<ShareDiscard>(), reason: text);
      }
    });

    test('credential, local and private URLs are refused, not saved', () {
      for (final url in [
        'https://user:pass@example.com/a',
        'http://localhost:8080/admin',
        'http://127.0.0.1/a',
        'http://192.168.1.1/a',
        'http://10.0.0.5/a',
        'http://172.16.0.9/a',
        'http://169.254.1.1/a',
        'http://[::1]/a',
        'http://[fe80::1]/a',
        'http://printer.local/a',
        'http://intranet/a',
        'http://0177.0.0.1/a',
        'http://0x7f.0.0.1/a',
        'http://2130706433/a',
        'https://exa_mple.com/a',
      ]) {
        expect(decide(raw(text: url)), isA<ShareDiscard>(), reason: url);
      }
      // A public URL with a non-default port still saves.
      expect(
        decide(raw(text: 'https://example.com:8443/a')),
        isA<ShareSaveLink>(),
      );
    });

    test('oversize URL is refused, never truncated into another page', () {
      final url = 'https://example.com/${'a' * 2100}';
      expect(decide(raw(text: url)), isA<ShareDiscard>());
    });
  });

  group('android share gate (fail-closed)', () {
    test('opt-out discards text, web URL and title link alike', () {
      expect(decide(raw(text: 'Frieren'), optedOutGate), isA<ShareDiscard>());
      expect(
        decide(raw(text: 'https://example.com/a'), optedOutGate),
        isA<ShareDiscard>(),
      );
      expect(
        decide(
          raw(text: 'hutatsu://open?s=a&u=https%3A%2F%2Fexample.com'),
          optedOutGate,
        ),
        isA<ShareDiscard>(),
      );
    });

    test('opt-out and unknown identity discard everything', () {
      const optedOut = ShareGate(identityLoaded: true, optedIn: false);
      expect(decide(raw(), optedOut), isA<ShareDiscard>());
      expect(decide(raw(), unknownGate), isA<ShareDiscard>());
      expect(
        decide(raw(text: 'https://example.com/a'), unknownGate),
        isA<ShareDiscard>(),
      );
    });

    test('incognito may search text but never save or open detail', () {
      expect(decide(raw(text: 'Frieren'), incognitoGate), isA<ShareSearch>());
      expect(
        decide(raw(text: 'https://example.com/a'), incognitoGate),
        isA<ShareDiscard>(),
      );
      expect(
        decide(
          raw(text: 'hutatsu://open?s=a&u=https%3A%2F%2Fexample.com'),
          incognitoGate,
        ),
        isA<ShareDiscard>(),
      );
    });
  });

  group('android share wiring (manifest + native)', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final mainActivity = File(
      'android/app/src/main/kotlin/com/hutatsu/app/MainActivity.kt',
    ).readAsStringSync() +
        File(
          'android/app/src/main/kotlin/com/hutatsu/app/MainChannelsCore.kt',
        ).readAsStringSync();
    final service = File(
      'lib/features/share/open_link_service.dart',
    ).readAsStringSync();

    test('manifest claims SEND text/plain only, no stream types', () {
      expect(manifest, contains('android.intent.action.SEND'));
      expect(manifest, contains('android:mimeType="text/plain"'));
      expect(manifest, isNot(contains('android.intent.action.SEND_MULTIPLE')));
      // SEND filter is text/plain only (https VIEW elsewhere is
      // the tracker/app-link filter, not a share claim).
    });

    test('native forwards text/subject only and never reads the stream', () {
      expect(mainActivity, contains('hutatsu/share_target'));
      expect(mainActivity, contains('EXTRA_TEXT'));
      // The stream extra is only probed for presence.
      expect(mainActivity, contains('hasExtra(Intent.EXTRA_STREAM)'));
      expect(mainActivity, isNot(contains('getParcelableExtra')));
      expect(mainActivity, isNot(contains('EXTRA_STREAM) as')));
    });

    test('dart parks shares until identity loads and toasts generically', () {
      // Wave10 unify: shares park native until identity loads
      // (deferIdentity), preview confirms, discard is generic.
      expect(service, contains('pickupAndroidShare'));
      expect(service, contains('AndroidShareVerdict.deferIdentity'));
      expect(
        service,
        contains('Shared content was not opened for this profile.'),
      );
    });
  });
}
