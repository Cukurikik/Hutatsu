import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestClient;
import 'package:hutatsu/core/collections/keyset_cursor.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';

/// Ronde 64 keyset pagination, wire layer: the real remotes against a
/// loopback HTTP server that records the exact request URI and
/// replies with scripted pages. This is the proof that the quoted
/// cursor filter, the novel type filter AND cursor filter as two
/// separate `or` parameters (which PostgREST ANDs), and the
/// seed/notify enumeration cursors are what actually leaves the app.
/// It cannot prove a live PostgREST parses them — no sync server is
/// configured yet (R61) — so that remains a stated caveat; the
/// encoding follows PostgREST's documented quoting rule for logical
/// filters.
void main() {
  late HttpServer server;
  late PostgrestClient client;
  late List<Uri> requests;
  late List<Object> responses; // JSON-encodable bodies, in order

  setUp(() async {
    requests = [];
    responses = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests.add(request.uri);
      await request.drain<void>();
      final body = responses.isEmpty ? const [] : responses.removeAt(0);
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
      await request.response.close();
    });
    client = PostgrestClient('http://127.0.0.1:${server.port}');
  });

  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });

  HistoryRemote watchRemote() => HistoryRemote(
    SupabaseService(),
    vpsClient: client,
    accessToken: () => 'token',
    syncAvailable: true,
  );

  ReadingHistoryRemote readingRemote() => ReadingHistoryRemote(
    SupabaseService(),
    vpsClient: client,
    accessToken: () => 'token',
    syncAvailable: true,
  );

  CloudNotifyRemote notifyRemote() => CloudNotifyRemote(
    SupabaseService(),
    vpsClient: client,
    accessToken: () => 'token',
    syncAvailable: true,
  );

  void expectOrder(Uri uri, List<String> fragments) {
    final order = uri.queryParametersAll['order']!.single;
    var at = -1;
    for (final fragment in fragments) {
      final next = order.indexOf(fragment, at + 1);
      expect(next, greaterThan(at), reason: '$fragment in order=$order');
      at = next;
    }
  }

  test('watch pageFor sends the quoted tuple cursor, limit, no offset',
      () async {
    responses.add(const []);
    await watchRemote().pageFor(
      'user1',
      after: const HistoryCursor(updated: 9, sourceId: 'a,b', showId: 'c"d'),
    );
    final uri = requests.single;
    expect(uri.path, '/history');
    expect(uri.queryParametersAll['or'], [
      r'(updated_at.lt.9,'
          r'and(updated_at.eq.9,source_id.gt."a,b"),'
          r'and(updated_at.eq.9,source_id.eq."a,b",show_id.gt."c\"d"))',
    ]);
    expect(uri.queryParametersAll['limit'], ['200']);
    expect(uri.queryParameters.containsKey('offset'), isFalse);
    expectOrder(uri, ['updated_at.desc', 'source_id.asc', 'show_id.asc']);
  });

  test('watch first page sends no cursor filter', () async {
    responses.add(const []);
    await watchRemote().pageFor('user1');
    expect(requests.single.queryParametersAll.containsKey('or'), isFalse);
    expect(requests.single.queryParametersAll['limit'], ['200']);
  });

  test('novel pageFor sends type or AND cursor or as two parameters',
      () async {
    responses.add(const []);
    await readingRemote().pageFor(
      'user1',
      type: ProviderType.novel,
      after: const HistoryCursor(
        updated: 7,
        sourceId: 's(1)',
        showId: r'h\2',
      ),
    );
    final uri = requests.single;
    expect(uri.path, '/reading_history');
    expect(uri.queryParametersAll['or'], [
      '(type.neq.manga,type.is.null)',
      r'(updated_ms.lt.7,'
          r'and(updated_ms.eq.7,source_id.gt."s(1)"),'
          r'and(updated_ms.eq.7,source_id.eq."s(1)",show_id.gt."h\\2"))',
    ]);
    expect(uri.queryParametersAll['limit'], ['200']);
    expectOrder(uri, ['updated_ms.desc', 'source_id.asc', 'show_id.asc']);
  });

  test('manga pageFor sends type eq plus only the cursor or', () async {
    responses.add(const []);
    await readingRemote().pageFor(
      'user1',
      type: ProviderType.manga,
      after: const HistoryCursor(updated: 7, sourceId: 's', showId: 'h'),
    );
    final uri = requests.single;
    expect(uri.queryParametersAll['type'], ['eq.manga']);
    expect(uri.queryParametersAll['or'], hasLength(1));
    expect(uri.queryParametersAll['or']!.single, contains('updated_ms.lt.7'));
  });

  test('watch listFor enumerates by (source_id, show_id) cursor',
      () async {
    responses.add([
      for (var i = 0; i < 1000; i++)
        {
          'source_id': 'src',
          'show_id': 'show${i.toString().padLeft(4, '0')}',
          'updated_at': i,
        },
    ]);
    responses.add([
      {'source_id': 'src', 'show_id': 'show1000', 'updated_at': 1000},
    ]);
    final rows = await watchRemote().listFor('user1');
    expect(rows, hasLength(1001));
    expect(requests, hasLength(2));
    expect(requests[0].queryParametersAll.containsKey('or'), isFalse);
    expect(requests[0].queryParametersAll['limit'], ['1000']);
    expect(requests[1].queryParametersAll['or'], [
      '(source_id.gt."src",and(source_id.eq."src",show_id.gt."show0999"))',
    ]);
    expectOrder(requests[1], ['source_id.asc', 'show_id.asc']);
  });

  test('reading listFor enumerates by (source_id, show_id) cursor',
      () async {
    responses.add([
      for (var i = 0; i < 1000; i++)
        {
          'source_id': 'a,b',
          'show_id': 'show${i.toString().padLeft(4, '0')}',
          'updated_ms': i,
        },
    ]);
    responses.add(const []);
    final rows = await readingRemote().listFor('user1');
    expect(rows, hasLength(1000));
    expect(requests, hasLength(2));
    expect(requests[1].queryParametersAll['or'], [
      '(source_id.gt."a,b",and(source_id.eq."a,b",show_id.gt."show0999"))',
    ]);
  });

  test('listFor refuses a full page with no usable cursor', () async {
    responses.add([
      for (var i = 0; i < 1000; i++)
        {
          'source_id': i == 999 ? null : 'src',
          'show_id': 'show$i',
          'updated_at': i,
        },
    ]);
    await expectLater(
      watchRemote().listFor('user1'),
      throwsStateError,
    );
    expect(requests, hasLength(1)); // no retry loop
  });

  test('subscriptions enumerate by (profile_id, id), same id kept',
      () async {
    responses.add([
      for (var i = 0; i < 499; i++)
        {'profile_id': '', 'id': 'id${i.toString().padLeft(4, '0')}'},
      {'profile_id': '', 'id': 'same'},
    ]);
    // Same id under another profile sits right past the boundary;
    // an id-only cursor would have skipped it on the server.
    responses.add([
      {'profile_id': 'kid', 'id': 'same'},
    ]);
    final rows = await notifyRemote().subscriptions('user1');
    expect(rows, hasLength(501));
    expect(rows.last['profile_id'], 'kid');
    expect(requests, hasLength(2));
    expect(requests[0].path, '/subscriptions');
    expect(requests[0].queryParametersAll['limit'], ['500']);
    expect(requests[1].queryParametersAll['or'], [
      '(profile_id.gt."",and(profile_id.eq."",id.gt."same"))',
    ]);
    expectOrder(requests[1], ['profile_id.asc', 'id.asc']);
  });

  test('notifications enumerate by id cursor', () async {
    responses.add([
      for (var i = 0; i < 500; i++)
        {'id': 'id${i.toString().padLeft(4, '0')}'},
    ]);
    responses.add([
      {'id': 'id0500'},
    ]);
    final rows = await notifyRemote().notifications('user1');
    expect(rows, hasLength(501));
    expect(requests[1].path, '/notifications');
    expect(requests[1].queryParametersAll['or'], ['(id.gt."id0499")']);
    expectOrder(requests[1], ['id.asc']);
  });

  test('notify refuses a full page with no usable cursor', () async {
    responses.add([
      for (var i = 0; i < 500; i++) {'id': i == 499 ? 42 : 'id$i'},
    ]);
    await expectLater(
      notifyRemote().notifications('user1'),
      throwsStateError,
    );
    expect(requests, hasLength(1));
  });
}
