import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestClient;
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Ronde 65, MyList paging wire (bug R64 HIGH-1, mekanisme terkoreksi):
/// `.order('sync_id')` tanpa `ascending` adalah DESC di postgrest-dart,
/// jadi cursor `gt(page.last)` sesudah halaman DESC penuh hanya
/// mengambil ulang 499 baris terbesar dan baris terkecil di jendela
/// tidak pernah terambil (bukan loop: maksimal 2 halaman).
///
/// Oracle loopback ini MENAFSIRKAN query yang benar-benar dikirim —
/// filter eq/gt/lte, `order=<kolom>.asc|desc` dibaca dari URI, limit —
/// terhadap tabel fixture. Fake yang meng-hardcode ASC akan meloloskan
/// kode lama (tautologi arah). Request ke-11 ditolak 500 supaya
/// regresi loop sungguhan gagal cepat, bukan menggantung suite.
/// Tetap tidak membuktikan PostgREST hidup mem-parse-nya (caveat R61).
void main() {
  late HttpServer server;
  late PostgrestClient client;
  late List<Uri> requests;
  late Map<String, List<Map<String, Object?>>> tables;

  /// Rogue mode for the cursor guard: every page request returns the
  /// same full page whatever the cursor filter says.
  var rogueFullPage = false;

  bool matches(Map<String, Object?> row, String column, String filter) {
    final dot = filter.indexOf('.');
    final op = filter.substring(0, dot);
    final raw = filter.substring(dot + 1);
    final value = row[column];
    if (value is num) {
      final n = num.parse(raw);
      return switch (op) {
        'eq' => value == n,
        'gt' => value > n,
        'lte' => value <= n,
        _ => throw StateError('oracle: op $op'),
      };
    }
    // String columns only ever get eq in these remotes; profile_scope
    // '' must match a stored '' exactly, not a missing column.
    if (op != 'eq') throw StateError('oracle: $op on $column');
    return '$value' == raw;
  }

  setUp(() async {
    requests = [];
    tables = {
      'mylist': [],
      'profile_mylist': [],
      'mylist_sync_tombstones': [],
      'mylist_sync_clock': [],
    };
    rogueFullPage = false;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests.add(request.uri);
      await request.drain<void>();
      if (requests.length > 10) {
        request.response
          ..statusCode = HttpStatus.internalServerError
          ..write('oracle: too many requests (paging loop?)');
        await request.response.close();
        return;
      }
      final table = request.uri.path.substring(1);
      var rows = [...?tables[table]];
      if (rogueFullPage && table == 'mylist') {
        rows = [for (var i = 1; i <= 500; i++) _row(i)];
      } else {
        for (final entry in request.uri.queryParametersAll.entries) {
          if (entry.key == 'select' ||
              entry.key == 'order' ||
              entry.key == 'limit') {
            continue;
          }
          for (final filter in entry.value) {
            rows = [
              for (final row in rows)
                if (matches(row, entry.key, filter)) row,
            ];
          }
        }
        final order = request.uri.queryParametersAll['order']?.single;
        if (order != null) {
          final parts = order.split('.');
          final column = parts[0];
          final ascending = parts[1] == 'asc';
          rows.sort((a, b) {
            final c = (a[column] as num).compareTo(b[column] as num);
            return ascending ? c : -c;
          });
        }
        final limit = request.uri.queryParametersAll['limit']?.single;
        if (limit != null) rows = rows.take(int.parse(limit)).toList();
      }
      final select = request.uri.queryParametersAll['select']?.single;
      final body = select == null
          ? rows
          : [
              for (final row in rows)
                {
                  for (final column in select.split(','))
                    if (row.containsKey(column)) column: row[column],
                },
            ];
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

  MyListRemote remote() => MyListRemote(
    SupabaseService(),
    vpsClient: client,
    accessToken: () => 'token',
    syncAvailable: true,
  );

  void seedList(int n, {int step = 1, String table = 'mylist'}) {
    tables[table] = [
      for (var i = 1; i <= n; i++)
        _row(i * step, profile: table == 'profile_mylist'),
    ];
  }

  List<int> syncIds(List<Map<String, dynamic>> rows) => [
    for (final row in rows) (row['sync_id'] as num).toInt(),
  ];

  test('listFor 501 rows: exact ascending, each once, asc on the wire',
      () async {
    seedList(501);
    final rows = await remote().listFor('user1');
    expect(syncIds(rows), [for (var i = 1; i <= 501; i++) i]);
    // Head snapshot bound (desc limit 1 is correct) + two pages.
    expect(requests, hasLength(3));
    expect(requests[0].queryParametersAll['order'], ['sync_id.desc.nullslast']);
    expect(requests[0].queryParametersAll['limit'], ['1']);
    for (final page in requests.skip(1)) {
      expect(page.path, '/mylist');
      expect(page.queryParametersAll['order'], ['sync_id.asc.nullslast']);
      expect(page.queryParametersAll['limit'], ['500']);
      expect(page.queryParametersAll['user_key'], ['eq.user1']);
      expect(page.queryParametersAll['sync_id'], contains('lte.501'));
    }
    expect(requests[1].queryParametersAll['sync_id'], contains('gt.0'));
    expect(requests[2].queryParametersAll['sync_id'], contains('gt.500'));
  });

  test('listFor exactly 500: once each, second page empty', () async {
    seedList(500);
    final rows = await remote().listFor('user1');
    expect(syncIds(rows), [for (var i = 1; i <= 500; i++) i]);
    expect(requests, hasLength(3)); // head + full page + empty page
  });

  test('listFor 499 and 0 rows (lower-bound controls)', () async {
    seedList(499);
    expect(syncIds(await remote().listFor('user1')), hasLength(499));
    tables['mylist'] = [];
    expect(await remote().listFor('user1'), isEmpty);
  });

  test('listFor 1001 rows: three pages, nothing lost or doubled',
      () async {
    seedList(1001);
    final rows = await remote().listFor('user1');
    expect(syncIds(rows), [for (var i = 1; i <= 1001; i++) i]);
    expect(requests, hasLength(4)); // head + 500 + 500 + 1
  });

  test('listFor profile variant pages profile_mylist with its filter',
      () async {
    seedList(501, table: 'profile_mylist');
    final rows = await remote().listFor(
      'user1',
      profileId: const ProfileId('kid'),
    );
    expect(syncIds(rows), [for (var i = 1; i <= 501; i++) i]);
    for (final request in requests) {
      expect(request.path, '/profile_mylist');
      expect(request.queryParametersAll['profile_id'], ['eq.kid']);
    }
  });

  test('listFor sparse sync_ids page by rank, not by value', () async {
    seedList(501, step: 7);
    final rows = await remote().listFor('user1');
    expect(syncIds(rows), [for (var i = 1; i <= 501; i++) i * 7]);
  });

  test('changesFor 501 changed rows: ascending versions, none lost',
      () async {
    seedList(501);
    final changes = await remote().changesFor(
      'user1',
      afterVersion: 0,
      throughVersion: 501,
    );
    expect(
      [for (final c in changes) (c['sync_version'] as num).toInt()],
      [for (var i = 1; i <= 501; i++) i],
    );
    expect(changes.every((c) => c['deleted'] == false), isTrue);
    final rowPages = requests.where((r) => r.path == '/mylist').toList();
    expect(rowPages, hasLength(2));
    for (final page in rowPages) {
      expect(
        page.queryParametersAll['order'],
        ['sync_version.asc.nullslast'],
      );
    }
    expect(rowPages[1].queryParametersAll['sync_version'], contains('gt.500'));
  });

  test('changesFor 501 tombstones: smallest version not lost', () async {
    tables['mylist_sync_tombstones'] = [
      for (var i = 1; i <= 501; i++) _tombstone(i),
    ];
    final changes = await remote().changesFor(
      'user1',
      afterVersion: 0,
      throughVersion: 501,
    );
    expect(
      [for (final c in changes) (c['sync_version'] as num).toInt()],
      [for (var i = 1; i <= 501; i++) i],
    );
    expect(changes.every((c) => c['deleted'] == true), isTrue);
    final pages = requests
        .where((r) => r.path == '/mylist_sync_tombstones')
        .toList();
    expect(pages, hasLength(2));
    for (final page in pages) {
      expect(
        page.queryParametersAll['order'],
        ['sync_version.asc.nullslast'],
      );
      expect(page.queryParametersAll['profile_scope'], ['eq.']);
    }
  });

  test('changesFor mixed rows+tombstones merge in version order; '
      'partial window keeps only its versions', () async {
    // Odd versions changed, even versions tombstoned, 1..600.
    tables['mylist'] = [for (var i = 1; i <= 600; i += 2) _row(i)];
    tables['mylist_sync_tombstones'] = [
      for (var i = 2; i <= 600; i += 2) _tombstone(i),
    ];
    final changes = await remote().changesFor(
      'user1',
      afterVersion: 0,
      throughVersion: 600,
    );
    expect(
      [for (final c in changes) (c['sync_version'] as num).toInt()],
      [for (var i = 1; i <= 600; i++) i],
    );
    expect(
      [for (final c in changes) c['deleted']],
      [for (var i = 1; i <= 600; i++) i.isEven],
    );

    requests.clear();
    final window = await remote().changesFor(
      'user1',
      afterVersion: 250,
      throughVersion: 600,
    );
    expect(
      [for (final c in window) (c['sync_version'] as num).toInt()],
      [for (var i = 251; i <= 600; i++) i],
    );
  });

  test('deletedKeysFor 501 tombstones returns every key', () async {
    tables['mylist_sync_clock'] = [
      {'user_key': 'user1', 'profile_scope': '', 'version': 501},
    ];
    tables['mylist_sync_tombstones'] = [
      for (var i = 1; i <= 501; i++) _tombstone(i),
    ];
    final keys = await remote().deletedKeysFor('user1');
    expect(keys, {for (var i = 1; i <= 501; i++) 'src::item$i'});
  });

  test('a full page whose cursor does not advance is refused, '
      'not looped or duplicated', () async {
    rogueFullPage = true;
    await expectLater(remote().listFor('user1'), throwsStateError);
    // Head + first page + the non-advancing page, then stop.
    expect(requests.length, lessThanOrEqualTo(3));
  });
}

Map<String, Object?> _row(int syncId, {bool profile = false}) => {
  'sync_id': syncId,
  'sync_version': syncId,
  'user_key': 'user1',
  if (profile) 'profile_id': 'kid',
  'source_id': 'src',
  'item_id': 'item$syncId',
  'title': 'Title $syncId',
  'cover': null,
  'cover_headers': null,
  'url': 'https://x.test/$syncId',
  'type': 'anime',
  'status': null,
  'added_at': syncId,
};

Map<String, Object?> _tombstone(int version) => {
  'user_key': 'user1',
  'profile_scope': '',
  'source_id': 'src',
  'item_id': 'item$version',
  'sync_version': version,
};
