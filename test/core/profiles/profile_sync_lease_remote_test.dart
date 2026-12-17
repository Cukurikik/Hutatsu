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

  ProfileSyncLease heldLease({int fencingToken = 3}) => ProfileSyncLease(
    profileId: 'private',
    deviceId: 'device-a',
    fencingToken: fencingToken,
    expiresAt: fixedNow.add(const Duration(seconds: 60)),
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
    remote = PostgrestProfileSyncLeaseRemote(
      client,
      () => token,
      syncAvailable: true,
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
    };
    await remote.release(lease);
    expect(paths, [
      '/rpc/profile_lease_heartbeat',
      '/rpc/profile_lease_assert',
      '/rpc/profile_lease_release',
    ]);
    expect(bodies.last['p_fencing_token'], 3);
  });

  test('sync gate and missing login never contact the server', () async {
    final gated = PostgrestProfileSyncLeaseRemote(
      client,
      () => token,
      syncAvailable: false,
      now: () => fixedNow,
    );
    await expectLater(
      gated.acquire(profileId: 'private', deviceId: 'device-a'),
      throwsA(
        isA<ProfileSyncLeaseException>().having(
          (e) => e.code,
          'code',
          'sync_unavailable',
        ),
      ),
    );
    token = '';
    await expectLater(
      remote.acquire(profileId: 'private', deviceId: 'device-a'),
      throwsA(
        isA<ProfileSyncLeaseException>().having(
          (e) => e.code,
          'code',
          'sign_in_required',
        ),
      ),
    );
    expect(paths, isEmpty);
  });

  test('invalid ids and ttl are rejected before any request', () async {
    for (final call in <Future<ProfileSyncLease> Function()>[
      () => remote.acquire(profileId: ' ', deviceId: 'device-a'),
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
      await expectLater(
        call(),
        throwsA(
          isA<ProfileSyncLeaseException>().having(
            (e) => e.code,
            'code',
            'invalid_request',
          ),
        ),
      );
    }
    expect(paths, isEmpty);
  });

  test('lease_held carries retryAfter and never the holder', () async {
    response = {
      'ok': false,
      'error': 'lease_held',
      'retry_after': 42,
      'expires_at': futureExpiry(),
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

  test('lease_lost surfaces from heartbeat, assert and release', () async {
    response = {'ok': false, 'error': 'lease_lost'};
    final lease = heldLease();
    for (final call in <Future<Object?> Function()>[
      () => remote.heartbeat(lease),
      () => remote.assertHeld(lease),
      () => remote.release(lease),
    ]) {
      await expectLater(
        call(),
        throwsA(
          isA<ProfileSyncLeaseException>().having(
            (e) => e.code,
            'code',
            'lease_lost',
          ),
        ),
      );
    }
  });

  test('malformed success payloads are invalid_response', () async {
    final badPayloads = <Map<String, dynamic>>[
      {'fencing_token': 3, 'expires_at': futureExpiry()},
      {'ok': 'true', 'fencing_token': 3, 'expires_at': futureExpiry()},
      {'ok': true, 'fencing_token': 0, 'expires_at': futureExpiry()},
      {'ok': true, 'fencing_token': 2.5, 'expires_at': futureExpiry()},
      {'ok': true, 'fencing_token': 3, 'expires_at': 'not-a-date'},
      {
        'ok': true,
        'fencing_token': 3,
        'expires_at': fixedNow
            .subtract(const Duration(seconds: 1))
            .toIso8601String(),
      },
      {'ok': false, 'error': 'something_new'},
      {'ok': false, 'error': 'lease_held'},
    ];
    for (final payload in badPayloads) {
      response = payload;
      await expectLater(
        remote.acquire(profileId: 'private', deviceId: 'device-a'),
        throwsA(
          isA<ProfileSyncLeaseException>().having(
            (e) => e.code,
            'code',
            'invalid_response',
          ),
        ),
      );
    }
    // Heartbeat must echo the same fencing token it was given.
    response = {
      'ok': true,
      'fencing_token': 4,
      'expires_at': futureExpiry(),
    };
    await expectLater(
      remote.heartbeat(heldLease()),
      throwsA(
        isA<ProfileSyncLeaseException>().having(
          (e) => e.code,
          'code',
          'invalid_response',
        ),
      ),
    );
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
}
