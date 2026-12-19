// B16: account deletion + full export + tombstones, fake seams only.
// No real account, network, or Supabase client is touched.

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/account/account_data_service.dart';
import 'package:hutatsu/core/sync/sync_types.dart';
import 'package:hutatsu/core/time/clock.dart';

class _FakeRemote implements AccountRemote {
  String? reauthResult = 'user-1';
  bool preflight = true;
  Object? preflightError;
  Object? deleteError;
  final calls = <String>[];

  @override
  Future<String?> reauthenticate({
    required String email,
    required String password,
  }) async {
    calls.add('reauth');
    return reauthResult;
  }

  @override
  Future<bool> preflightDelete() async {
    calls.add('preflight');
    if (preflightError != null) throw preflightError!;
    return preflight;
  }

  @override
  Future<void> deleteProfileData(String userId) async {
    calls.add('profile:$userId');
    if (deleteError != null) throw deleteError!;
  }

  @override
  Future<void> deleteAuthUser() async {
    calls.add('auth');
  }
}

class _FakeSync implements AccountSyncSink {
  List<AccountSyncItem> data = [
    const AccountSyncItem(
      collection: 'mylist',
      itemId: 'a',
      deleted: false,
      payload: {'title': 'A', 'api_key': 'should-not-export'},
      version: 3,
    ),
    const AccountSyncItem(
      collection: 'viewer_profiles',
      itemId: 'default',
      deleted: false,
      payload: {'name': 'Main'},
      version: 1,
    ),
    const AccountSyncItem(
      collection: 'history',
      itemId: 'gone',
      deleted: true,
      version: 2,
    ),
  ];
  AccountSyncFlush refreshResult = (
    pending: 0,
    conflicts: 0,
    errorCode: null,
  );
  AccountSyncFlush flushResult = (
    pending: 0,
    conflicts: 0,
    errorCode: null,
  );
  Object? refreshError;
  final tombstones = <String>[];
  final calls = <String>[];

  @override
  Future<AccountSyncFlush> refresh() async {
    calls.add('refresh');
    if (refreshError != null) throw refreshError!;
    return refreshResult;
  }

  @override
  Future<List<AccountSyncItem>> items() async {
    calls.add('items');
    return data;
  }

  @override
  Future<void> enqueueTombstone(String collection, String itemId) async {
    tombstones.add('$collection/$itemId');
  }

  @override
  Future<void> resolveTombstoneConflicts() async {
    calls.add('resolve');
  }

  @override
  Future<AccountSyncFlush> flush() async {
    calls.add('flush');
    return flushResult;
  }

  @override
  Future<void> clearLocal() async {
    calls.add('clearLocal');
  }
}

SyncGateState _gate({
  String? userId = 'user-1',
  bool token = true,
  bool identityLoaded = true,
  bool kids = false,
  bool incognito = false,
  bool guest = false,
}) => SyncGateState(
  userId: userId,
  hasAccessToken: token,
  identityLoaded: identityLoaded,
  isKids: kids,
  incognito: incognito,
  isGuest: guest,
);

void main() {
  late _FakeRemote remote;
  late _FakeSync sync;
  late SyncGateState gate;
  var deletedLocal = 0;

  AccountDataService service() => AccountDataService(
    gate: () => gate,
    account: () => (
      id: 'user-1',
      email: 'owner@example.test',
      name: 'Owner',
      avatarPath: 'user-1/a.jpg',
    ),
    profiles: () => [
      {'id': 'default', 'name': 'Main', 'isKids': false},
    ],
    backupPayload: () async => {
      'bundles': {
        'library': {'items': 2},
        'sources': {
          'refresh_token': 'should-not-export',
          'repo': 'https://user:pass@example.test/r?token=abc&x=1',
        },
      },
    },
    remote: remote,
    sync: sync,
    onDeletedLocal: () async => deletedLocal++,
    clock: FakeClock(DateTime.utc(2026, 12, 19, 14, 16)),
  );

  setUp(() {
    remote = _FakeRemote();
    sync = _FakeSync();
    gate = _gate();
    deletedLocal = 0;
  });

  group('gate fail-closed', () {
    final blocked = <String, SyncGateState Function()>{
      'kids': () => _gate(kids: true),
      'incognito': () => _gate(incognito: true),
      'identity not loaded': () => _gate(identityLoaded: false),
      'guest': () => _gate(guest: true),
      'signed out': () => _gate(userId: null, token: false),
      'no token': () => _gate(token: false),
    };
    for (final entry in blocked.entries) {
      test('${entry.key} blocks export and delete before any seam',
          () async {
        gate = entry.value();
        await expectLater(
          service().exportAll(),
          throwsA(
            isA<AccountDataException>().having(
              (e) => e.code,
              'code',
              AccountDataError.gateBlocked,
            ),
          ),
        );
        await expectLater(
          service().deleteAccount(password: 'pw'),
          throwsA(isA<AccountDataException>()),
        );
        expect(remote.calls, isEmpty);
        expect(sync.calls, isEmpty);
        expect(sync.tombstones, isEmpty);
      });
    }

    test('gate/identity account mismatch blocks as not loaded',
        () async {
      gate = _gate(userId: 'someone-else');
      await expectLater(
        service().deleteAccount(password: 'pw'),
        throwsA(
          isA<AccountDataException>().having(
            (e) => e.block,
            'block',
            SyncGateBlock.identityNotLoaded,
          ),
        ),
      );
      expect(remote.calls, isEmpty);
    });
  });

  group('export', () {
    test('full export redacts secrets and checksums content', () async {
      final export = await service().exportAll();
      expect(export.fileName, 'hutatsu-account-export-20261219-1416.json');
      expect(export.syncRefreshed, isTrue);
      expect(export.counts['profiles'], 1);
      expect(export.counts['syncLiveItems'], 2);
      expect(export.counts['syncTombstones'], 1);
      expect(export.counts['redactedValues'], 3);
      expect(export.json, isNot(contains('should-not-export')));
      expect(export.json, isNot(contains('user:pass')));
      expect(export.json, isNot(contains('token=abc')));
      expect(export.json, contains('[redacted]'));
      final decoded = jsonDecode(export.json) as Map<String, dynamic>;
      expect(decoded['kind'], 'account-export');
      expect((decoded['account'] as Map)['email'],
          'owner@example.test');
      final collections =
          (decoded['sync'] as Map)['collections'] as Map;
      expect(collections.keys, containsAll(kSyncCollections));
      final history = collections['history'] as List;
      expect((history.single as Map)['deleted'], isTrue);
      expect((history.single as Map).containsKey('payload'), isFalse);
      // Checksum covers everything except the manifest itself.
      final content = Map<String, dynamic>.from(decoded)
        ..remove('manifest');
      expect(
        sha256.convert(utf8.encode(jsonEncode(content))).toString(),
        export.sha256,
      );
      expect((decoded['manifest'] as Map)['sha256'], export.sha256);
    });

    test('offline refresh still exports and marks snapshot stale',
        () async {
      sync.refreshError = StateError('offline');
      final export = await service().exportAll();
      expect(export.syncRefreshed, isFalse);
      expect(
        (export.payload['manifest'] as Map)['syncRefreshed'],
        isFalse,
      );
    });
  });

  group('delete', () {
    test('happy path tombstones live items then deletes in order',
        () async {
      final result = await service().deleteAccount(password: 'pw');
      expect(result.tombstoned, 2);
      expect(
        sync.tombstones,
        containsAll(['mylist/a', 'viewer_profiles/default']),
      );
      expect(sync.tombstones, isNot(contains('history/gone')));
      expect(remote.calls, [
        'reauth',
        'preflight',
        'profile:user-1',
        'auth',
      ]);
      expect(sync.calls, containsAllInOrder([
        'refresh',
        'items',
        'resolve',
        'flush',
        'clearLocal',
      ]));
      expect(deletedLocal, 1);
    });

    test('empty password and refused re-auth delete nothing', () async {
      await expectLater(
        service().deleteAccount(password: ''),
        throwsA(
          isA<AccountDataException>().having(
            (e) => e.code,
            'code',
            AccountDataError.reauthFailed,
          ),
        ),
      );
      remote.reauthResult = null;
      await expectLater(
        service().deleteAccount(password: 'wrong'),
        throwsA(
          isA<AccountDataException>().having(
            (e) => e.code,
            'code',
            AccountDataError.reauthFailed,
          ),
        ),
      );
      expect(sync.tombstones, isEmpty);
      expect(remote.calls, isNot(contains('auth')));
    });

    test('password of another account aborts before tombstones',
        () async {
      remote.reauthResult = 'user-2';
      await expectLater(
        service().deleteAccount(password: 'pw'),
        throwsA(
          isA<AccountDataException>().having(
            (e) => e.code,
            'code',
            AccountDataError.identityMismatch,
          ),
        ),
      );
      expect(sync.tombstones, isEmpty);
      expect(remote.calls, ['reauth']);
    });

    test('missing server RPC aborts before any tombstone', () async {
      remote.preflight = false;
      await expectLater(
        service().deleteAccount(password: 'pw'),
        throwsA(
          isA<AccountDataException>().having(
            (e) => e.code,
            'code',
            AccountDataError.deleteUnavailable,
          ),
        ),
      );
      remote.preflightError = StateError('rpc missing');
      await expectLater(
        service().deleteAccount(password: 'pw'),
        throwsA(isA<AccountDataException>()),
      );
      expect(sync.tombstones, isEmpty);
      expect(remote.calls, isNot(contains('auth')));
    });

    test('failed refresh aborts before tombstones', () async {
      sync.refreshResult = (
        pending: 1,
        conflicts: 0,
        errorCode: 'online_required',
      );
      await expectLater(
        service().deleteAccount(password: 'pw'),
        throwsA(
          isA<AccountDataException>().having(
            (e) => e.code,
            'code',
            AccountDataError.syncIncomplete,
          ),
        ),
      );
      expect(sync.tombstones, isEmpty);
      expect(remote.calls, isNot(contains('auth')));
    });

    test('unflushed tombstones keep the account intact', () async {
      sync.flushResult = (
        pending: 2,
        conflicts: 0,
        errorCode: 'sync_unavailable',
      );
      await expectLater(
        service().deleteAccount(password: 'pw'),
        throwsA(
          isA<AccountDataException>().having(
            (e) => e.code,
            'code',
            AccountDataError.syncIncomplete,
          ),
        ),
      );
      expect(sync.tombstones, hasLength(2));
      expect(remote.calls, isNot(contains('profile:user-1')));
      expect(remote.calls, isNot(contains('auth')));
      expect(deletedLocal, 0);
    });

    test('remote failure after flush is retryable, no local wipe',
        () async {
      remote.deleteError = StateError('boom');
      await expectLater(
        service().deleteAccount(password: 'pw'),
        throwsA(
          isA<AccountDataException>().having(
            (e) => e.code,
            'code',
            AccountDataError.remoteFailed,
          ),
        ),
      );
      expect(remote.calls, isNot(contains('auth')));
      expect(deletedLocal, 0);
    });

    test('error messages never echo the password', () async {
      remote.reauthResult = null;
      try {
        await service().deleteAccount(password: 'hunter2-secret');
        fail('should throw');
      } on AccountDataException catch (e) {
        expect(e.message, isNot(contains('hunter2-secret')));
        expect(e.toString(), isNot(contains('hunter2-secret')));
      }
    });
  });
}
