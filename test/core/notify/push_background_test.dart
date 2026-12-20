import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/push_background.dart';
import 'package:shared_preferences/shared_preferences.dart';

// BE7: FCM background handler queue. The background isolate only queues
// a small payload; the main isolate drains it into the announcement
// store. Data-only messages are no longer dropped, non-http(s) links
// never survive parsing or storage, and the queue is bounded/deduped.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PushPayload.parse', () {
    test('notification message with http link and image', () {
      final payload = PushPayload.parse(
        messageId: 'abc123',
        notificationTitle: 'New episode',
        notificationBody: 'Out now',
        imageUrl: 'https://example.com/cover.jpg',
        data: const {'url': 'https://example.com/watch'},
        sentAtMs: 1700000000000,
      );
      expect(payload, isNotNull);
      expect(payload!.id, 'push_abc123');
      expect(payload.title, 'New episode');
      expect(payload.body, 'Out now');
      expect(payload.link, 'https://example.com/watch');
      expect(payload.imageUrl, 'https://example.com/cover.jpg');
      expect(payload.sentAtMs, 1700000000000);
    });

    test('data-only message uses data title/body/link/image', () {
      final payload = PushPayload.parse(
        data: const {
          'title': 'Data title',
          'body': 'Data body',
          'link': 'https://example.com/x',
          'image': 'https://example.com/i.png',
        },
        sentAtMs: 42,
      );
      expect(payload, isNotNull);
      expect(payload!.title, 'Data title');
      expect(payload.body, 'Data body');
      expect(payload.link, 'https://example.com/x');
      expect(payload.imageUrl, 'https://example.com/i.png');
      // No message id: stable content-hash id.
      final again = PushPayload.parse(
        data: const {'title': 'Data title', 'body': 'Data body'},
        sentAtMs: 42,
      );
      expect(again!.id, payload.id);
    });

    test('empty message is dropped', () {
      expect(PushPayload.parse(data: const {}), isNull);
      expect(
        PushPayload.parse(notificationTitle: '  ', notificationBody: ''),
        isNull,
      );
      expect(
        PushPayload.parse(data: const {'url': 'https://example.com'}),
        isNull,
      );
    });

    test('non-http(s) link and image are dropped, content kept', () {
      final payload = PushPayload.parse(
        notificationTitle: 'Hi',
        imageUrl: 'file:///etc/passwd',
        data: const {'url': 'javascript:alert(1)'},
      );
      expect(payload, isNotNull);
      expect(payload!.link, isNull);
      expect(payload.imageUrl, isNull);
      final deep = PushPayload.parse(
        notificationTitle: 'Hi',
        data: const {'link': 'hutatsu://title/123'},
      );
      expect(deep!.link, isNull);
    });

    test('title/body are truncated to bounded lengths', () {
      final payload = PushPayload.parse(
        notificationTitle: 't' * 500,
        notificationBody: 'b' * 5000,
      );
      expect(payload!.title.length, PushPayload.maxTitleLength);
      expect(payload.body.length, PushPayload.maxBodyLength);
    });

    test('fromJson re-validates link/image and rejects malformed', () {
      final payload = PushPayload.fromJson({
        'id': 'push_x',
        'title': 'T',
        'body': 'B',
        'link': 'intent://evil',
        'imageUrl': 'data:text/html;base64,AAAA',
        'sentAtMs': 7,
      });
      expect(payload, isNotNull);
      expect(payload!.link, isNull);
      expect(payload.imageUrl, isNull);
      expect(PushPayload.fromJson({'title': 'T'}), isNull);
      expect(
        PushPayload.fromJson({'id': 'push_x', 'title': '', 'body': ''}),
        isNull,
      );
    });
  });

  group('PushBackgroundQueue', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    PushPayload payload(String id) => PushPayload(
      id: id,
      title: 'Title $id',
      body: 'Body',
      sentAtMs: 1000,
    );

    test('enqueue then drain returns entries once, in order', () async {
      const queue = PushBackgroundQueue();
      await queue.enqueue(payload('push_1'));
      await queue.enqueue(payload('push_2'));
      final drained = await queue.drain();
      expect(drained.map((e) => e.id), ['push_1', 'push_2']);
      expect(await queue.drain(), isEmpty);
    });

    test('duplicate ids are queued once', () async {
      const queue = PushBackgroundQueue();
      await queue.enqueue(payload('push_1'));
      await queue.enqueue(payload('push_1'));
      expect(await queue.drain(), hasLength(1));
    });

    test('queue is capped, oldest dropped', () async {
      const queue = PushBackgroundQueue();
      for (var i = 0; i < PushBackgroundQueue.maxEntries + 5; i++) {
        await queue.enqueue(payload('push_$i'));
      }
      final drained = await queue.drain();
      expect(drained, hasLength(PushBackgroundQueue.maxEntries));
      expect(drained.first.id, 'push_5');
      expect(drained.last.id, 'push_${PushBackgroundQueue.maxEntries + 4}');
    });

    test('malformed entries are skipped and cleared', () async {
      SharedPreferences.setMockInitialValues({
        PushBackgroundQueue.prefsKey: [
          'not json',
          jsonEncode({'bogus': true}),
          jsonEncode(payload('push_ok').toJson()),
        ],
      });
      const queue = PushBackgroundQueue();
      final drained = await queue.drain();
      expect(drained.map((e) => e.id), ['push_ok']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(PushBackgroundQueue.prefsKey), isNull);
    });

    test('pure-garbage queue drains empty and is cleared', () async {
      SharedPreferences.setMockInitialValues({
        PushBackgroundQueue.prefsKey: ['garbage'],
      });
      const queue = PushBackgroundQueue();
      expect(await queue.drain(), isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(PushBackgroundQueue.prefsKey), isNull);
    });
  });

  test('background handler without a Firebase app is a no-op, no throw',
      () async {
    SharedPreferences.setMockInitialValues({});
    // No Firebase.initializeApp() has run in this process; the handler
    // must swallow the failure instead of throwing in the background
    // isolate, and must not queue anything.
    await hutatsuPushBackgroundHandler(
      const RemoteMessage(
        messageId: 'bg1',
        notification: RemoteNotification(title: 'Hi', body: 'There'),
      ),
    );
    expect(await const PushBackgroundQueue().drain(), isEmpty);
  });
}
