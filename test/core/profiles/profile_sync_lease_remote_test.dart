import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestClient;
import 'package:hutatsu/core/profiles/profile_sync_lease_remote.dart';

void main() {
  late HttpServer server;
  late PostgrestClient client;
  late PostgrestProfileSyncLeaseRemote remote;
  final paths = <String>[];
  final tokens = <String?>[];
  final bodies = <Map<String, dynamic>>[];
  final fixedNow = DateTime.utc(2026, 12, 18, 5);
  String? token;
  var status = 200;
  var response = <String, dynamic>{};

  String futureExpiry() =>
      fixedNow.add(const Duration(seconds: 90)).toIso8601String();
  String serverNow() => fixedNow.toIso8601String();

  ProfileSyncLease heldLease({int fencingToken = 3}) => ProfileSyncLease(
    profileId: 'private',
    deviceId: 'device-a',
    fencingToken: fencingToken,
    expiresAt: fixedNow.add(const Duration(seconds: 60)),
  );

  Matcher throwsLeaseCode(String code) => throwsA(
    isA<ProfileSyncLeaseException>().having((e) => e.code, 'code', code),
  );

  setUp(() async {
    paths.clear();
    tokens.clear();
    bodies.clear();
    token = 'first';
    status = 200;
    response = {
      'ok': true,
      'fencing_token': 3,
      'expires_at': futureExpiry(),
      'server_now': serverNow(),
    };
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      expect(request.method, 'POST');
      expect(request.uri.query, isEmpty);
      paths.add(request.uri.path);
      tokens.add(request.headers.value('authorization'));
      bodies.add(
        jsonDecode(await utf8.decoder.bind(request).join())
            as Map<String, dynamic>,
      );
      request.response.statusCode = status;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(response));
      await request.response.close();
    });
    client = PostgrestClient('http://127.0.0.1:${server.port}');
    // No availability argument: the owner-Supabase endpoint is the
    // default, so `available` must default to true.
    remote = PostgrestProfileSyncLeaseRemote(
      client,
      () => token,
      now: () => fixedNow,
    );
  });
  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });

  test('acquire posts ids in the body and parses the lease', () async {
    final lease = await remote.acquire(
      profileId: 'private',
      deviceId: 'device-a',
    );
    expect(paths, ['/rpc/profile_lease_acquire']);
    expect(tokens.single, startsWith('Bearer '));
    expect(bodies.single, {
      'p_profile_id': 'private',
      'p_device_id': 'device-a',
      'p_ttl_seconds': 90,
    });
    expect(lease.profileId, 'private');
    expect(lease.deviceId, 'device-a');
    expect(lease.fencingToken, 3);
    expect(lease.expiresAt, fixedNow.add(const Duration(seconds: 90)));
    expect(lease.toString(), isNot(contains('device-a')));
  });

  test('clock skew either way still accepts a live lease', () async {
    // Server answer is fixed: server_now = fixedNow, expiry 90s
    // later on the server clock. A device clock 5 minutes fast must
    // not reject the lease as expired, and a clock 5 minutes slow
    // must not believe it lives 5 minutes longer: the local deadline
    // is local-now plus the server's remaining 90 seconds either way.
    for (final offset in [
      const Duration(minutes: 5),
      const Duration(minutes: -5),
    ]) {
      final skewed = PostgrestProfileSyncLeaseRemote(
        client,
        () => token,
        now: () => fixedNow.add(offset),
      );
      final lease = await skewed.acquire(
        profileId: 'private',
        deviceId: 'device-a',
      );
      expect(
        lease.expiresAt,
        fixedNow.add(offset).add(const Duration(seconds: 90)),
        reason: 'offset $offset',
      );
    }
  });

  test('heartbeat, assert and release use their own RPCs', () async {
    final lease = heldLease();
    final extended = await remote.heartbeat(lease, ttlSeconds: 120);
    expect(extended.fencingToken, 3);
    expect(bodies.last['p_ttl_seconds'], 120);
    final asserted = await remote.assertHeld(lease);
    expect(asserted, extended);
    // Release answers with an already-expired timestamp; that is the
    // success shape, not an invalid response.
    response = {
      'ok': true,
      'fencing_token': 3,
      'expires_at': fixedNow.toIso8601String(),
      'server_now': serverNow(),
    };
    await remote.release(lease);
    expect(paths, [
      '/rpc/profile_lease_heartbeat',
      '/rpc/profile_lease_assert',
      '/rpc/profile_lease_release',
    ]);
    expect(bodies.last['p_fencing_token'], 3);
  });

  test('unavailable switch and missing login never contact server', () async {
    final gated = PostgrestProfileSyncLeaseRemote(
      client,
      () => token,
      available: false,
      now: () => fixedNow,
    );
    try {
      await gated.acquire(profileId: 'private', deviceId: 'device-a');
      fail('expected failure');
    } on ProfileSyncLeaseException catch (error) {
      expect(error.code, 'sync_unavailable');
      // Honest message: no claim about an unconfigured sync server;
      // the endpoint is the owner Supabase project itself.
      expect(error.message, isNot(contains('sync server')));
      expect(error.message, isNot(contains('configured')));
    }
    token = '';
    await expectLater(
      remote.acquire(profileId: 'private', deviceId: 'device-a'),
      throwsLeaseCode('sign_in_required'),
    );
    expect(paths, isEmpty);
  });

  test('invalid ids and ttl are rejected before any request', () async {
    for (final call in <Future<ProfileSyncLease> Function()>[
      () => remote.acquire(profileId: ' ', deviceId: 'device-a'),
      // Whitespace-padded ids are rejected, never trimmed silently.
      () => remote.acquire(profileId: ' private', deviceId: 'device-a'),
      () => remote.acquire(profileId: 'private ', deviceId: 'device-a'),
      () => remote.acquire(profileId: 'private', deviceId: ' device-a'),
      () => remote.acquire(profileId: 'private', deviceId: 'device-a '),
      () => remote.acquire(profileId: 'private', deviceId: 'x' * 129),
      () => remote.acquire(
        profileId: 'private',
        deviceId: 'device-a',
        ttlSeconds: 14,
      ),
      () => remote.acquire(
        profileId: 'private',
        deviceId: 'device-a',
        ttlSeconds: 301,
      ),
      () => remote.heartbeat(heldLease(fencingToken: 0)),
    ]) {
      await expectLater(call(), throwsLeaseCode('invalid_request'));
    }
    expect(paths, isEmpty);
  });

  test('lease_held carries retryAfter and never the holder', () async {
    response = {
      'ok': false,
      'error': 'lease_held',
      'retry_after': 42,
      'expires_at': futureExpiry(),
      'server_now': serverNow(),
      // A server bug must not turn into a client-side leak.
      'owner_device': 'other-device',
    };
    try {
      await remote.acquire(profileId: 'private', deviceId: 'device-a');
      fail('expected failure');
    } on ProfileSyncLeaseException catch (error) {
      expect(error.code, 'lease_held');
      expect(error.retryAfter, 42);
      expect(error.toString(), isNot(contains('other-device')));
      expect(error.message, isNot(contains('other-device')));
    }
  });

  test('retry_after is clamped to 1..300', () async {
    for (final (raw, expected) in [(0, 1), (-5, 1), (9999, 300)]) {
      response = {
        'ok': false,
        'error': 'lease_held',
        'retry_after': raw,
        'server_now': serverNow(),
      };
      try {
        await remote.acquire(profileId: 'private', deviceId: 'device-a');
        fail('expected failure');
      } on ProfileSyncLeaseException catch (error) {
        expect(error.code, 'lease_held');
        expect(error.retryAfter, expected, reason: 'raw $raw');
      }
    }
    // Contention can also answer heartbeat (asserting write holds
    // the row): same lease_held shape, not lease_lost.
    response = {
      'ok': false,
      'error': 'lease_held',
      'retry_after': 2,
      'server_now': serverNow(),
    };
    try {
      await remote.heartbeat(heldLease());
      fail('expected failure');
    } on ProfileSyncLeaseException catch (error) {
      expect(error.code, 'lease_held');
      expect(error.retryAfter, 2);
    }
    // A held answer without server_now is not the contract shape.
    response = {'ok': false, 'error': 'lease_held', 'retry_after': 2};
    await expectLater(
      remote.acquire(profileId: 'private', deviceId: 'device-a'),
      throwsLeaseCode('invalid_response'),
    );
  });

  test('lease_lost surfaces from heartbeat, assert and release', () async {
    response = {'ok': false, 'error': 'lease_lost'};
    final lease = heldLease();
    for (final call in <Future<Object?> Function()>[
      () => remote.heartbeat(lease),
      () => remote.assertHeld(lease),
      () => remote.release(lease),
    ]) {
      await expectLater(call(), throwsLeaseCode('lease_lost'));
    }
  });

  test('malformed success payloads are invalid_response', () async {
    final badPayloads = <Map<String, dynamic>>[
      {
        'fencing_token': 3,
        'expires_at': futureExpiry(),
        'server_now': serverNow(),
      },
      {
        'ok': 'true',
        'fencing_token': 3,
        'expires_at': futureExpiry(),
        'server_now': serverNow(),
      },
      {
        'ok': true,
        'fencing_token': 0,
        'expires_at': futureExpiry(),
        'server_now': serverNow(),
      },
      {
        'ok': true,
        'fencing_token': 2.5,
        'expires_at': futureExpiry(),
        'server_now': serverNow(),
      },
      {
        'ok': true,
        'fencing_token': 3,
        'expires_at': 'not-a-date',
        'server_now': serverNow(),
      },
      // Missing or unparseable server_now: remaining lifetime cannot
      // be computed without trusting the skewed local clock.
      {'ok': true, 'fencing_token': 3, 'expires_at': futureExpiry()},
      {
        'ok': true,
        'fencing_token': 3,
        'expires_at': futureExpiry(),
        'server_now': 'not-a-date',
      },
      // Remaining lifetime must be in (0, 300] on the server clock.
      {
        'ok': true,
        'fencing_token': 3,
        'expires_at': fixedNow
            .subtract(const Duration(seconds: 1))
            .toIso8601String(),
        'server_now': serverNow(),
      },
      {
        'ok': true,
        'fencing_token': 3,
        'expires_at': serverNow(),
        'server_now': serverNow(),
      },
      {
        'ok': true,
        'fencing_token': 3,
        'expires_at': fixedNow
            .add(const Duration(seconds: 301))
            .toIso8601String(),
        'server_now': serverNow(),
      },
      {'ok': false, 'error': 'something_new'},
      {'ok': false, 'error': 'lease_held'},
    ];
    for (final payload in badPayloads) {
      response = payload;
      await expectLater(
        remote.acquire(profileId: 'private', deviceId: 'device-a'),
        throwsLeaseCode('invalid_response'),
      );
    }
    // Heartbeat must echo the same fencing token it was given.
    response = {
      'ok': true,
      'fencing_token': 4,
      'expires_at': futureExpiry(),
      'server_now': serverNow(),
    };
    await expectLater(
      remote.heartbeat(heldLease()),
      throwsLeaseCode('invalid_response'),
    );
  });

  test('release success shape is parsed strictly', () async {
    final lease = heldLease();
    final badPayloads = <Map<String, dynamic>>[
      // Token must be echoed exactly; missing or different is no
      // proof this lease was the one released.
      {
        'ok': true,
        'expires_at': fixedNow.toIso8601String(),
        'server_now': serverNow(),
      },
      {
        'ok': true,
        'fencing_token': 4,
        'expires_at': fixedNow.toIso8601String(),
        'server_now': serverNow(),
      },
      // expires_at must be present and parseable.
      {'ok': true, 'fencing_token': 3, 'server_now': serverNow()},
      {
        'ok': true,
        'fencing_token': 3,
        'expires_at': 'not-a-date',
        'server_now': serverNow(),
      },
      // A released lease cannot expire after server_now.
      {
        'ok': true,
        'fencing_token': 3,
        'expires_at': fixedNow
            .add(const Duration(seconds: 1))
            .toIso8601String(),
        'server_now': serverNow(),
      },
      {
        'ok': true,
        'fencing_token': 3,
        'expires_at': fixedNow.toIso8601String(),
      },
    ];
    for (final payload in badPayloads) {
      response = payload;
      await expectLater(
        remote.release(lease),
        throwsLeaseCode('invalid_response'),
      );
    }
  });

  test('HTTP auth failure maps to sign_in_required without leaks', () async {
    status = 401;
    response = {'code': 'PGRST301', 'message': 'private device-a detail'};
    try {
      await remote.acquire(profileId: 'private', deviceId: 'device-a');
      fail('expected failure');
    } on ProfileSyncLeaseException catch (error) {
      expect(error.code, 'sign_in_required');
      expect(error.toString(), isNot(contains('device-a')));
    }
  });

  test('lock and deployment errors map without leaks', () async {
    // 55P03 lock_not_available (assert waiting on a writer) is
    // contention: lease_held with a short retry. PGRST202 (RPC not
    // in schema cache) and 42501 (execute not granted) mean the
    // lease service is not deployed for this client.
    for (final (httpStatus, pgCode, expected, retry) in [
      (400, '55P03', 'lease_held', 2),
      (404, 'PGRST202', 'sync_unavailable', null),
      (403, '42501', 'sync_unavailable', null),
    ]) {
      status = httpStatus;
      response = {'code': pgCode, 'message': 'private device-a detail'};
      try {
        await remote.assertHeld(heldLease());
        fail('expected failure');
      } on ProfileSyncLeaseException catch (error) {
        expect(error.code, expected, reason: pgCode);
        expect(error.retryAfter, retry, reason: pgCode);
        expect(error.toString(), isNot(contains('device-a')));
        expect(error.message, isNot(contains('device-a')));
      }
    }
  });
}
