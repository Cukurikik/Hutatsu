// jarum137: cast mentah numerik transport sync tidak boleh throw
// TypeError/UnsupportedError mentah. Body sukses malformed adalah
// SyncException invalid_response (kontrak sync_transport_test),
// bukan fake ack dan bukan throw yang lolos tangkapan
// SyncException saja di sync_engine.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/sync/sync_transport.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

void main() {
  late HttpServer server;
  var rawBody = '{}';

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await utf8.decoder.bind(request).join();
      request.response
        ..statusCode = 200
        ..headers.contentType = ContentType.json
        ..write(rawBody);
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  HttpSyncTransport transport() => HttpSyncTransport(
    baseUrl: Uri.parse('http://127.0.0.1:${server.port}'),
    accessToken: () => 'fixture-token',
  );

  SyncMutation mutation() => SyncMutation(
    clientMutationId: 'mut-1',
    collection: 'mylist',
    itemId: 'a',
    baseVersion: 0,
    payload: {'title': 'A'},
    deleted: false,
    enqueuedAtMs: 1,
  );

  Matcher invalidResponse() => throwsA(
    isA<SyncException>().having((e) => e.code, 'code', 'invalid_response'),
  );

  group('jarum137 numerik transport malformed invalid_response', () {
    test('push latest_seq/result numerik mistyped atau non-finite',
        () async {
      for (final body in [
        '{"ok":true,"latest_seq":"7","results":[]}',
        '{"ok":true,"latest_seq":1e999,"results":[]}',
        '{"ok":true,"latest_seq":7,"results":[{"client_mutation_id":"mut-1","status":"applied","version":"1"}]}',
        '{"ok":true,"latest_seq":7,"results":[{"client_mutation_id":"mut-1","status":"applied","server_seq":true}]}',
        '{"ok":true,"latest_seq":7,"results":[{"client_mutation_id":"mut-1","status":"conflict","server_version":[]}]}',
        '{"ok":true,"latest_seq":7,"results":[{"client_mutation_id":"mut-1","status":"applied","version":1e999}]}',
      ]) {
        rawBody = body;
        await expectLater(
          transport().push([mutation()]),
          invalidResponse(),
          reason: body,
        );
      }
    });

    test('pull next_cursor/item numerik mistyped atau non-finite',
        () async {
      for (final body in [
        '{"ok":true,"next_cursor":1e999,"items":[]}',
        '{"ok":true,"next_cursor":9,"items":[{"collection":"mylist","item_id":"a","version":"1","server_seq":9}]}',
        '{"ok":true,"next_cursor":9,"items":[{"collection":"mylist","item_id":"a","version":1,"server_seq":1e999}]}',
      ]) {
        rawBody = body;
        await expectLater(
          transport().pull(sinceSeq: 0, limit: 1),
          invalidResponse(),
          reason: body,
        );
      }
    });

    test('nilai sah utuh: truncasi double, absen/null tetap lama',
        () async {
      rawBody =
          '{"ok":true,"latest_seq":7.9,"results":[{"client_mutation_id":"mut-1","status":"applied","version":null}]}';
      final push = await transport().push([mutation()]);
      expect(push.latestSeq, 7);
      expect(push.results.single.version, isNull);
      expect(push.results.single.serverSeq, isNull);
      expect(push.results.single.serverVersion, isNull);

      rawBody = '{"ok":true,"results":[]}';
      expect((await transport().push([mutation()])).latestSeq, 0);

      rawBody =
          '{"ok":true,"next_cursor":9,"has_more":false,"items":[{"collection":"mylist","item_id":"a","version":2.9,"server_seq":9,"payload":{"title":"A"}}]}';
      final pull = await transport().pull(sinceSeq: 0, limit: 1);
      expect(pull.nextCursor, 9);
      expect(pull.items.single.version, 2);
      expect(pull.items.single.serverSeq, 9);
    });
  });
}
