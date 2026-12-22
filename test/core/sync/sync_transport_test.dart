import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/sync/sync_transport.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

void main() {
  late HttpServer server;
  late List<({String path, String? auth, Map<String, dynamic> body})> requests;
  late int statusCode;
  late Object responseBody;
  late Map<String, String> responseHeaders;
  String? token = 'fixture-token';

  setUp(() async {
    requests = [];
    statusCode = 200;
    responseBody = {'ok': true, 'results': [], 'latest_seq': 0};
    responseHeaders = {};
    token = 'fixture-token';
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      requests.add((
        path: request.uri.path,
        auth: request.headers.value(HttpHeaders.authorizationHeader),
        body: body.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(body) as Map<String, dynamic>,
      ));
      request.response
        ..statusCode = statusCode
        ..headers.contentType = ContentType.json;
      responseHeaders.forEach(request.response.headers.set);
      request.response.write(jsonEncode(responseBody));
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  HttpSyncTransport transport() => HttpSyncTransport(
    baseUrl: Uri.parse('http://127.0.0.1:${server.port}'),
    accessToken: () => token,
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

  test('push posts the batch to /sync/push with the user token', () async {
    responseBody = {
      'ok': true,
      'latest_seq': 7,
      'results': [
        {
          'client_mutation_id': 'mut-1',
          'status': 'applied',
          'version': 1,
          'server_seq': 7,
        },
      ],
    };
    final response = await transport().push([mutation()]);
    expect(response.latestSeq, 7);
    expect(response.results.single.applied, isTrue);
    expect(response.results.single.version, 1);
    expect(requests.single.path, '/sync/push');
    expect(requests.single.auth, 'Bearer fixture-token');
    final sent = (requests.single.body['mutations'] as List).single as Map;
    expect(sent['client_mutation_id'], 'mut-1');
    expect(sent['collection'], 'mylist');
    expect(sent['base_version'], 0);
    expect(sent.containsKey('user_id'), isFalse);
  });

  test('pull posts the server_seq cursor, unfiltered', () async {
    responseBody = {
      'ok': true,
      'next_cursor': 9,
      'has_more': true,
      'items': [
        {
          'collection': 'mylist',
          'item_id': 'a',
          'payload': null,
          'version': 2,
          'server_seq': 9,
          'deleted': true,
        },
      ],
    };
    final response = await transport().pull(sinceSeq: 4, limit: 100);
    expect(response.nextCursor, 9);
    expect(response.hasMore, isTrue);
    expect(response.items.single.deleted, isTrue);
    expect(requests.single.path, '/sync/pull');
    expect(requests.single.body, {'since_seq': 4, 'limit': 100});
  });

  test('missing token fails closed without contacting the Worker', () async {
    token = null;
    await expectLater(
      transport().push([mutation()]),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          'sign_in_required',
        ),
      ),
    );
    expect(requests, isEmpty);
  });

  test('HTTP failures map to stable codes, bodies never surface', () async {
    final cases = <int, String>{
      401: 'sign_in_required',
      403: 'sign_in_required',
      400: 'invalid_request',
      413: 'payload_too_large',
      502: 'sync_unavailable',
      503: 'sync_unavailable',
    };
    for (final entry in cases.entries) {
      statusCode = entry.key;
      responseBody = {'error': 'secret-detail-that-must-not-leak'};
      await expectLater(
        transport().pull(sinceSeq: 0, limit: 1),
        throwsA(
          isA<SyncException>()
              .having((e) => e.code, 'code', entry.value)
              .having(
                (e) => e.toString(),
                'toString',
                isNot(contains('secret-detail')),
              ),
        ),
      );
    }
  });

  test('429 honours Retry-After delta-seconds, not hardcoded 30',
      () async {
    statusCode = 429;
    responseHeaders = {'retry-after': '120'};
    await expectLater(
      transport().pull(sinceSeq: 0, limit: 1),
      throwsA(
        isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')
            .having(
              (e) => e.retryAfter,
              'retryAfter',
              const Duration(seconds: 120),
            ),
      ),
    );
  });

  test('429 without Retry-After keeps the 30s default', () async {
    statusCode = 429;
    await expectLater(
      transport().pull(sinceSeq: 0, limit: 1),
      throwsA(
        isA<SyncException>().having(
          (e) => e.retryAfter,
          'retryAfter',
          const Duration(seconds: 30),
        ),
      ),
    );
  });

  test('parseRetryAfter clamps and parses HTTP-date', () {
    expect(parseRetryAfter('0'), const Duration(seconds: 1));
    expect(parseRetryAfter('-5'), const Duration(seconds: 1));
    expect(parseRetryAfter('99999'), const Duration(seconds: 300));
    expect(parseRetryAfter('nonsense'), const Duration(seconds: 30));
    expect(parseRetryAfter(null), const Duration(seconds: 30));
    expect(parseRetryAfter(' 45 '), const Duration(seconds: 45));
    final now = DateTime.utc(2026, 12, 20, 12, 0, 0);
    expect(
      parseRetryAfter('Sun, 20 Dec 2026 12:02:00 GMT', now: now),
      const Duration(seconds: 120),
    );
    // Tanggal lampau tidak jadi tunggu negatif/nol.
    expect(
      parseRetryAfter('Sun, 20 Dec 2026 11:00:00 GMT', now: now),
      const Duration(seconds: 1),
    );
  });

  test('structured RPC refusal maps through ok:false', () async {
    responseBody = {'ok': false, 'error': 'sign_in_required'};
    await expectLater(
      transport().pull(sinceSeq: 0, limit: 1),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          'sign_in_required',
        ),
      ),
    );
  });

  test('malformed success body is invalid_response, not a fake ack',
      () async {
    responseBody = {'ok': true, 'results': 'nope'};
    await expectLater(
      transport().push([mutation()]),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          'invalid_response',
        ),
      ),
    );
  });

  // AY1: the deployed Worker wraps the RPC object in
  // {ok:true, data:{...}}. A 200 in that shape must ack, not
  // die as invalid_response with the queue stuck.
  test('legacy Worker envelope push acks the applied result', () async {
    responseBody = {
      'ok': true,
      'data': {
        'ok': true,
        'latest_seq': 7,
        'results': [
          {
            'client_mutation_id': 'mut-1',
            'status': 'applied',
            'version': 1,
            'server_seq': 7,
          },
        ],
      },
    };
    final response = await transport().push([mutation()]);
    expect(response.latestSeq, 7);
    expect(response.results.single.clientMutationId, 'mut-1');
    expect(response.results.single.applied, isTrue);
  });

  test('legacy Worker envelope pull returns items and cursor', () async {
    responseBody = {
      'ok': true,
      'data': {
        'ok': true,
        'next_cursor': 9,
        'has_more': false,
        'items': [
          {
            'collection': 'mylist',
            'item_id': 'a',
            'payload': null,
            'version': 2,
            'server_seq': 9,
            'deleted': true,
          },
        ],
      },
    };
    final response = await transport().pull(sinceSeq: 4, limit: 100);
    expect(response.nextCursor, 9);
    expect(response.hasMore, isFalse);
    expect(response.items.single.deleted, isTrue);
  });

  test('legacy Worker envelope refusal maps, not invalid_response',
      () async {
    responseBody = {
      'ok': true,
      'data': {'ok': false, 'error': 'sign_in_required'},
    };
    await expectLater(
      transport().push([mutation()]),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          'sign_in_required',
        ),
      ),
    );
  });

  test('malformed legacy envelope is invalid_response, not a fake ack',
      () async {
    responseBody = {'ok': true, 'data': 'nope'};
    await expectLater(
      transport().push([mutation()]),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          'invalid_response',
        ),
      ),
    );
  });

  test('non-Map push result entry is invalid_response, not dropped',
      () async {
    responseBody = {
      'ok': true,
      'latest_seq': 7,
      'results': [
        {
          'client_mutation_id': 'mut-1',
          'status': 'applied',
          'version': 1,
          'server_seq': 7,
        },
        'junk',
      ],
    };
    await expectLater(
      transport().push([mutation()]),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          'invalid_response',
        ),
      ),
    );
  });

  test('non-Map pull item entry is invalid_response, cursor not returned',
      () async {
    responseBody = {
      'ok': true,
      'next_cursor': 9,
      'has_more': false,
      'items': ['junk'],
    };
    await expectLater(
      transport().pull(sinceSeq: 4, limit: 100),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          'invalid_response',
        ),
      ),
    );
  });

  test('invalid_response message does not promise automatic retry', () {
    // invalid_response is not retryable in-run (sync_engine
    // _retryable); the next trigger retries the same chunk, so the
    // message must not claim an automatic retry is already coming.
    const e = SyncException('invalid_response');
    expect(e.message, isNot(contains('retry automatically')));
    expect(e.message, contains('still saved on this device'));
  });
}
