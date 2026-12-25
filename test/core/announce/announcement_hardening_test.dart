import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/announce/announcement_service.dart';

void main() {
  group('Announcement.fromJson hardening', () {
    test('wrong-typed date/type do not throw and lose the entry', () {
      final a = Announcement.fromJson({
        'id': 'a1',
        'title': 'Halo',
        'body': 'Isi',
        'date': 20261219,
        'type': 42,
      });
      expect(a, isNotNull);
      expect(a!.date, isNull);
      expect(a.type, 'info');
    });

    test('oversized id rejects, display fields truncate', () {
      expect(
        Announcement.fromJson({
          'id': 'x' * (AnnouncementCaps.maxIdLength + 1),
          'title': 'T',
        }),
        isNull,
      );
      final a = Announcement.fromJson({
        'id': 'a2',
        'title': 'T' * 500,
        'body': 'B' * 9000,
      })!;
      expect(a.title.length, AnnouncementCaps.maxTitleLength);
      expect(a.body.length, AnnouncementCaps.maxBodyLength);
    });

    test('feed cannot claim episode type or non-web image/action URLs', () {
      final a = Announcement.fromJson({
        'id': 'a3',
        'title': 'T',
        'type': 'episode',
        'imageUrl': 'file:///etc/passwd',
        'action': {'label': 'Buka', 'url': 'javascript:alert(1)'},
      })!;
      expect(a.type, 'info');
      expect(a.imageUrl, isNull);
      expect(a.actionUrl, isNull);
      expect(a.actionLabel, isNull);
    });

    test('credential-bearing and hostless URLs dropped, emoji cap safe', () {
      final a = Announcement.fromJson({
        'id': 'a5',
        'title': '😀' * 300,
        'imageUrl': 'https://user:pass@example.com/a.png',
        'action': {'label': 'Buka', 'url': 'https:///no-host'},
      })!;
      expect(a.imageUrl, isNull);
      expect(a.actionUrl, isNull);
      expect(a.title.runes.length, AnnouncementCaps.maxTitleLength);
    });

    test('web image/action URLs survive, oversized URL dropped', () {
      final a = Announcement.fromJson({
        'id': 'a4',
        'title': 'T',
        'type': 'warning',
        'imageUrl': 'https://example.com/a.png',
        'action': {
          'label': 'Buka',
          'url': 'https://example.com/${'p' * 3000}',
        },
      })!;
      expect(a.type, 'warning');
      expect(a.imageUrl.toString(), 'https://example.com/a.png');
      expect(a.actionUrl, isNull);
    });
  });

  group('Announcement.fromMap / cleanRow hardening', () {
    test('wrong-typed stored fields do not throw', () {
      final a = Announcement.fromMap({
        'id': 's1',
        'title': 'T',
        'body': 'B',
        'type': 'episode',
        'actionLabel': 7,
        'actionUrl': 8,
        'date': 9,
        'imageUrl': 'data:text/html;base64,AAAA',
        'imageHeaders': {
          'Authorization': 'Bearer secret',
          'Cookie': 'session=secret',
          'Referer': 'https://example.com/',
          'Bad Name': 'x',
          'X-Long': 'v' * 600,
        },
      });
      expect(a.type, 'episode');
      expect(a.actionLabel, isNull);
      expect(a.actionUrl, isNull);
      expect(a.imageUrl, isNull);
      expect(a.imageHeaders, {'Referer': 'https://example.com/'});
    });

    test('cleanRow caps, rejects oversized id, strips credentials', () {
      final row = AnnouncementStore.cleanRow({
        'id': 'y' * 200,
        'title': 'T' * 500,
        'body': 'B' * 9000,
        'type': 'bogus',
        'imageUrl': 'file:///tmp/x.png',
        'imageHeaders': {'Authorization': 'Bearer s', 'Referer': 'https://e/'},
      });
      // Stored ids keep the wider ceiling (siklus181): a long
      // episode id survives restore, unbounded junk does not.
      expect(row['id'], 'y' * 200);
      expect(
        AnnouncementStore.cleanRow({
          'id': 'y' * (AnnouncementCaps.maxStoredIdLength + 1),
          'title': 'T',
        })['id'],
        '',
      );
      expect((row['title'] as String).length, AnnouncementCaps.maxTitleLength);
      expect((row['body'] as String).length, AnnouncementCaps.maxBodyLength);
      expect(row['type'], 'info');
      expect(row['imageUrl'], isNull);
      expect(row['imageHeaders'], {'Referer': 'https://e/'});
    });
  });

  group('AnnouncementService feed caps', () {
    late Directory dir;
    late AnnouncementStore store;

    setUp(() async {
      PackageInfo.setMockInitialValues(
        appName: 'Hutatsu',
        packageName: 'com.hutatsu.app',
        version: '2.3.7',
        buildNumber: '23767',
        buildSignature: '',
      );
      dir = await Directory.systemTemp.createTemp('announce-hardening');
      Hive.init(dir.path);
      await AnnouncementStore.init();
      store = AnnouncementStore();
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    Dio dioReturning(String body) {
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter(body);
      return dio;
    }

    test('oversized feed body is dropped whole, nothing stored', () async {
      final body = jsonEncode({
        'announcements': [
          {'id': 'big', 'title': 'T', 'body': 'B' * 300000},
        ],
      });
      final fresh = await AnnouncementService(dioReturning(body), store)
          .check();
      expect(fresh, isEmpty);
      expect(store.all(), isEmpty);
    });

    test('item cap applies and one bad entry keeps the rest', () async {
      final items = <Object?>[
        {'id': 'bad', 'title': 'T', 'date': 123},
        'not-a-map',
        for (var i = 0; i < 80; i++) {'id': 'n$i', 'title': 'T$i'},
      ];
      final body = jsonEncode({'announcements': items});
      await AnnouncementService(dioReturning(body), store).check();
      expect(store.all().length, lessThanOrEqualTo(AnnouncementCaps.maxFeedItems));
      expect(store.all().map((a) => a.id.toString()), contains('bad'));
    });
  });
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.body);
  final String body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: ['text/plain'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
