// Firebase F4: payload validation allowlist + background handler.
//
// Ronde 60 guarded PushService.init() against a missing Firebase
// app; F4 replaces that entry point with the gate-owned
// PushService.sync() (covered in push_gate_test.dart). What
// remains here is the part every message passes through before
// it may be shown or stored, and the background handler that
// must store nothing at all.
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/push_service.dart';

RemoteMessage _message({
  String? messageId = 'msg-1',
  String? title = 'News',
  String? body = 'Something happened',
  String? imageUrl,
  Map<String, dynamic> data = const {},
  DateTime? sentTime,
  bool withNotification = true,
}) {
  return RemoteMessage(
    messageId: messageId,
    sentTime: sentTime,
    data: data,
    notification: withNotification
        ? RemoteNotification(
            title: title,
            body: body,
            android: AndroidNotification(imageUrl: imageUrl),
          )
        : null,
  );
}

void main() {
  group('validatePushMessage allowlist', () {
    test('keeps title/body/https image/allowlisted route', () {
      final validated = validatePushMessage(
        _message(
          imageUrl: 'https://example.com/cover.png',
          data: {'route': '/my-list'},
        ),
      );
      expect(validated, isNotNull);
      expect(validated!.id, 'msg-1');
      expect(validated.title, 'News');
      expect(validated.body, 'Something happened');
      expect(validated.imageUrl, 'https://example.com/cover.png');
      expect(validated.route, '/my-list');
    });

    test('free-form url/link data is dropped, never carried', () {
      final validated = validatePushMessage(
        _message(
          data: {
            'url': 'https://evil.example/phish',
            'link': 'hutatsu://detail?id=1',
            'token': 'secret-token-value',
            'title': 'spoofed',
          },
        ),
      );
      expect(validated, isNotNull);
      expect(validated!.route, isNull);
      expect(validated.title, 'News');
    });

    test('route must be an exact allowlisted name', () {
      for (final route in [
        '/detail',
        '/player',
        '/one-piece-episode-1000',
        'https://example.com',
        '/my-list?x=1',
        '/MY-LIST',
        '',
      ]) {
        final validated = validatePushMessage(
          _message(data: {'route': route}),
        );
        expect(validated!.route, isNull, reason: route);
      }
      for (final route in pushRouteAllowlist) {
        final validated = validatePushMessage(
          _message(data: {'route': route}),
        );
        expect(validated!.route, route, reason: route);
      }
      // A non-string route is dropped, not coerced.
      expect(
        validatePushMessage(_message(data: {'route': 42}))!.route,
        isNull,
      );
    });

    test('data-only and empty messages are dropped', () {
      expect(validatePushMessage(_message(withNotification: false)), isNull);
      expect(validatePushMessage(_message(title: '', body: '')), isNull);
      expect(validatePushMessage(_message(title: null, body: null)), isNull);
      expect(
        validatePushMessage(_message(title: '  ', body: '\n\t')),
        isNull,
      );
    });

    test('title/body are sanitized and capped', () {
      final validated = validatePushMessage(
        _message(
          title: 'A\u0000B\u001FC ${'x' * 300}',
          body: 'line1\nline2 ${'y' * 2000}',
        ),
      );
      expect(validated!.title.length, lessThanOrEqualTo(120));
      expect(validated.title, isNot(contains('\u0000')));
      expect(validated.body.length, lessThanOrEqualTo(1000));
      expect(validated.body, isNot(contains('\n')));
    });

    test('empty title falls back, body-only still records', () {
      final validated = validatePushMessage(_message(title: null));
      expect(validated!.title, 'Hutatsu');
      expect(validated.body, 'Something happened');
    });

    test('image must be https with a host and no credentials', () {
      for (final image in [
        'http://example.com/x.png',
        'https://user:pass@example.com/x.png',
        'https:///x.png',
        'file:///etc/passwd',
        'not a url',
        '',
      ]) {
        expect(
          validatePushMessage(_message(imageUrl: image))!.imageUrl,
          isNull,
          reason: image,
        );
      }
    });

    test('malformed message id falls back to a content hash', () {
      for (final id in [null, '', 'has spaces', 'a' * 200, 'id/with/slash']) {
        final validated = validatePushMessage(_message(messageId: id));
        expect(validated!.id, startsWith('h'), reason: '$id');
        expect(validated.id.length, lessThanOrEqualTo(16));
      }
      expect(
        validatePushMessage(_message(messageId: 'abc:123-DEF_4.5'))!.id,
        'abc:123-DEF_4.5',
      );
    });

    test('implausible future sentTime is dropped', () {
      final validated = validatePushMessage(
        _message(sentTime: DateTime.now().add(const Duration(days: 30))),
      );
      expect(validated!.sentTime, isNull);
      final past = DateTime(2026, 12, 18);
      expect(validatePushMessage(_message(sentTime: past))!.sentTime, past);
    });
  });

  group('background handler', () {
    test('completes without throwing and stores nothing', () async {
      // The handler has no recorder/store seam at all: a
      // background isolate cannot evaluate the identity gate,
      // so the payload — title, URL, token-like data and all —
      // is dropped by construction. This pins that it at least
      // never throws into the background isolate.
      await hutatsuPushBackgroundHandler(
        _message(
          data: {'url': 'https://evil.example', 'route': '/my-list'},
        ),
      );
      await hutatsuPushBackgroundHandler(
        _message(withNotification: false, data: {'x': 'y'}),
      );
    });
  });
}
