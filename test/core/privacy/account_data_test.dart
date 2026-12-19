import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/account_data.dart';

AccountDataGateContext ctx({
  bool signedIn = true,
  bool identityLoaded = true,
  bool isKids = false,
  bool incognito = false,
  bool needsReconnect = false,
  bool mfaChallengePending = false,
  String? accountId = 'user-1',
  String? email = 'user@example.com',
}) => AccountDataGateContext(
  signedIn: signedIn,
  identityLoaded: identityLoaded,
  isKids: isKids,
  incognito: incognito,
  needsReconnect: needsReconnect,
  mfaChallengePending: mfaChallengePending,
  accountId: accountId,
  email: email,
);

void main() {
  group('gate fail-closed', () {
    test('open only for loaded adult signed-in identity', () {
      expect(evaluateAccountDataGate(ctx()), isNull);
    });
    test('kids blocked', () {
      expect(
        evaluateAccountDataGate(ctx(isKids: true)),
        AccountDataBlock.kidsProfile,
      );
    });
    test('incognito blocked', () {
      expect(
        evaluateAccountDataGate(ctx(incognito: true)),
        AccountDataBlock.incognito,
      );
    });
    test('identity not loaded blocked', () {
      expect(
        evaluateAccountDataGate(ctx(identityLoaded: false)),
        AccountDataBlock.identityNotLoaded,
      );
    });
    test('signed out / reconnect / mfa pending / missing id blocked', () {
      expect(
        evaluateAccountDataGate(ctx(signedIn: false)),
        AccountDataBlock.signedOut,
      );
      expect(
        evaluateAccountDataGate(ctx(needsReconnect: true)),
        AccountDataBlock.needsReconnect,
      );
      expect(
        evaluateAccountDataGate(ctx(mfaChallengePending: true)),
        AccountDataBlock.mfaChallengePending,
      );
      expect(
        evaluateAccountDataGate(ctx(accountId: null)),
        AccountDataBlock.missingIdentity,
      );
      expect(
        evaluateAccountDataGate(ctx(email: ' ')),
        AccountDataBlock.missingIdentity,
      );
    });
  });

  group('export sanitisation', () {
    test('secret keys dropped at any depth, names reported', () {
      final out = sanitiseExportValue({
        'title': 'Show',
        'access_token': 'abc',
        'nested': {
          'password': 'hunter2',
          'apiKey': 'k',
          'keep': 1,
          'list': [
            {'refreshToken': 'r', 'name': 'x'},
          ],
        },
      });
      final json = jsonEncode(out.value);
      expect(json, isNot(contains('abc')));
      expect(json, isNot(contains('hunter2')));
      expect(json, contains('Show'));
      expect(
        out.omittedKeys,
        containsAll(['access_token', 'password', 'apiKey', 'refreshToken']),
      );
    });

    test('credential-shaped strings scrubbed', () {
      final jwt =
          'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.signaturepart';
      expect(scrubExportString('auth $jwt end'), isNot(contains(jwt)));
      expect(
        scrubExportString('Bearer abcdefgh12345678'),
        'Bearer [redacted]',
      );
      expect(
        scrubExportString('https://x.test/v?token=sekret&ok=1'),
        'https://x.test/v?token=[redacted]&ok=1',
      );
    });

    test('envelope carries sections and omitted keys, no secrets', () {
      final env = buildAccountExport(
        accountId: 'user-1',
        email: 'user@example.com',
        sections: {
          'library': {'items': 3, 'client_secret': 'nope'},
          'token': 'whole-section-secret',
        },
        exportedAt: DateTime.utc(2026, 12, 19),
      );
      final json = jsonEncode(env);
      expect(env['format'], 'hutatsu-account-export');
      expect(json, isNot(contains('nope')));
      expect(json, isNot(contains('whole-section-secret')));
      expect(env['omitted_secret_keys'], contains('client_secret'));
    });

    test('non-JSON objects never leak fields', () {
      final out = sanitiseExportValue({'when': DateTime.utc(2026)});
      expect(jsonEncode(out.value), contains('[omitted: DateTime]'));
    });
  });

  group('confirmation + reauth proof', () {
    test('typed email must match, case/space tolerant', () {
      expect(
        validateDeletionConfirmation(
          accountEmail: 'User@Example.com',
          typedEmail: ' user@example.com ',
          password: 'pw',
          mfaEnabled: false,
          mfaCode: null,
        ),
        isNull,
      );
      expect(
        validateDeletionConfirmation(
          accountEmail: 'user@example.com',
          typedEmail: 'other@example.com',
          password: 'pw',
          mfaEnabled: false,
          mfaCode: null,
        ),
        DeletionConfirmationFailure.emailMismatch,
      );
    });

    test('password required; MFA code required and well-formed', () {
      expect(
        validateDeletionConfirmation(
          accountEmail: 'u@e.com',
          typedEmail: 'u@e.com',
          password: '',
          mfaEnabled: false,
          mfaCode: null,
        ),
        DeletionConfirmationFailure.passwordMissing,
      );
      expect(
        validateDeletionConfirmation(
          accountEmail: 'u@e.com',
          typedEmail: 'u@e.com',
          password: 'pw',
          mfaEnabled: true,
          mfaCode: null,
        ),
        DeletionConfirmationFailure.mfaCodeMissing,
      );
      expect(
        validateDeletionConfirmation(
          accountEmail: 'u@e.com',
          typedEmail: 'u@e.com',
          password: 'pw',
          mfaEnabled: true,
          mfaCode: '12ab56',
        ),
        DeletionConfirmationFailure.mfaCodeMalformed,
      );
      expect(
        validateDeletionConfirmation(
          accountEmail: 'u@e.com',
          typedEmail: 'u@e.com',
          password: 'pw',
          mfaEnabled: true,
          mfaCode: '123 456',
        ),
        isNull,
      );
    });

    test('proof is bound to account and freshness window', () {
      final now = DateTime.utc(2026, 12, 19, 12);
      final proof = ReauthProof(
        accountId: 'user-1',
        verifiedAt: now.subtract(const Duration(minutes: 4)),
        usedMfa: false,
      );
      expect(proof.isFreshFor('user-1', now), isTrue);
      expect(proof.isFreshFor('user-2', now), isFalse);
      expect(
        proof.isFreshFor('user-1', now.add(const Duration(minutes: 2))),
        isFalse,
      );
    });
  });

  group('tombstone store', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('tombstone_test');
      Hive.init(dir.path);
      await AccountTombstoneStore.init();
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('records hash only, recognises the same account', () async {
      final store = AccountTombstoneStore();
      expect(store.isTombstoned('user-1'), isFalse);
      await store.record('user-1', DateTime.utc(2026, 12, 19));
      expect(store.isTombstoned('user-1'), isTrue);
      expect(store.isTombstoned('user-2'), isFalse);
      final raw = jsonEncode(store.all.single.toJson());
      expect(raw, isNot(contains('user-1')));
      expect(store.all.single.accountHash, accountTombstoneHash('user-1'));
    });

    test('corrupt entries are ignored, not trusted', () async {
      final box = Hive.box<dynamic>(AccountTombstoneStore.boxName);
      await box.put('junk', {'account_hash': 'nope'});
      expect(AccountTombstoneStore().all, isEmpty);
      expect(AccountTombstoneStore().isTombstoned('junk'), isFalse);
    });
  });

  group('orchestration', () {
    AccountDataService service({
      AccountDataGateContext Function()? gate,
      bool? mfa = false,
      bool reauth = true,
      ServerDeletionResult server = const ServerDeletionResult.ok(),
      List<String>? events,
      List<String> purgeFailures = const [],
      Map<String, Object?> sections = const {
        'library': {'items': 1},
      },
    }) => AccountDataService(
      gateContext: gate ?? ctx,
      collectExportSections: () async => sections,
      mfaEnabled: () async => mfa,
      reauthenticate: (pw, code) async {
        events?.add('reauth');
        return reauth;
      },
      requestServerDeletion: (email) async {
        events?.add('server');
        return server;
      },
      recordTombstone: (id) async => events?.add('tombstone'),
      purgeLocal: () async {
        events?.add('purge');
        return purgeFailures;
      },
      signOut: () async => events?.add('signout'),
      clock: () => DateTime.utc(2026, 12, 19, 12),
    );

    test('export blocked for kids, collector never runs', () async {
      var collected = false;
      final svc = AccountDataService(
        gateContext: () => ctx(isKids: true),
        collectExportSections: () async {
          collected = true;
          return {};
        },
        mfaEnabled: () async => false,
        reauthenticate: (_, _) async => true,
        requestServerDeletion: (_) async =>
            const ServerDeletionResult.ok(),
        recordTombstone: (_) async {},
        purgeLocal: () async => [],
        signOut: () async {},
      );
      final result = await svc.exportData();
      expect(result.ok, isFalse);
      expect(result.block, AccountDataBlock.kidsProfile);
      expect(collected, isFalse);
    });

    test('export identity flip during collect is refused', () async {
      var calls = 0;
      final svc = service(
        gate: () => ++calls == 1 ? ctx() : ctx(accountId: 'user-2'),
      );
      final result = await svc.exportData();
      expect(result.ok, isFalse);
    });

    test('happy delete: reauth, server, tombstone, purge, signout',
        () async {
      final events = <String>[];
      final result = await service(events: events).deleteAccount(
        password: 'pw',
        typedEmail: 'user@example.com',
      );
      expect(result.deleted, isTrue);
      expect(result.tombstoneRecorded, isTrue);
      expect(events, ['reauth', 'server', 'tombstone', 'purge', 'signout']);
    });

    test('server failure: honest not-deleted, nothing local touched',
        () async {
      final events = <String>[];
      final result = await service(
        events: events,
        server: const ServerDeletionResult.failed('server_unavailable'),
      ).deleteAccount(password: 'pw', typedEmail: 'user@example.com');
      expect(result.deleted, isFalse);
      expect(result.failure, AccountDeletionFailure.serverFailed);
      expect(result.serverErrorCode, 'server_unavailable');
      expect(events, ['reauth', 'server']);
    });

    test('reauth failure never reaches the server', () async {
      final events = <String>[];
      final result = await service(
        events: events,
        reauth: false,
      ).deleteAccount(password: 'wrong', typedEmail: 'user@example.com');
      expect(result.deleted, isFalse);
      expect(result.failure, AccountDeletionFailure.reauthFailed);
      expect(events, ['reauth']);
    });

    test('unknown MFA status fails closed before reauth', () async {
      final events = <String>[];
      final result = await service(
        events: events,
        mfa: null,
      ).deleteAccount(password: 'pw', typedEmail: 'user@example.com');
      expect(result.failure, AccountDeletionFailure.mfaStatusUnknown);
      expect(events, isEmpty);
    });

    test('MFA enabled requires the code through reauth', () async {
      String? seenCode;
      final svc = AccountDataService(
        gateContext: ctx,
        collectExportSections: () async => {},
        mfaEnabled: () async => true,
        reauthenticate: (pw, code) async {
          seenCode = code;
          return true;
        },
        requestServerDeletion: (_) async =>
            const ServerDeletionResult.ok(),
        recordTombstone: (_) async {},
        purgeLocal: () async => [],
        signOut: () async {},
      );
      final noCode = await svc.deleteAccount(
        password: 'pw',
        typedEmail: 'user@example.com',
      );
      expect(noCode.deleted, isFalse);
      expect(
        noCode.confirmationFailure,
        DeletionConfirmationFailure.mfaCodeMissing,
      );
      final withCode = await svc.deleteAccount(
        password: 'pw',
        typedEmail: 'user@example.com',
        mfaCode: '123456',
      );
      expect(withCode.deleted, isTrue);
      expect(seenCode, '123456');
    });

    test('identity flip after reauth stops before server', () async {
      var calls = 0;
      final events = <String>[];
      final result = await service(
        events: events,
        gate: () => ++calls == 1 ? ctx() : ctx(isKids: true),
      ).deleteAccount(password: 'pw', typedEmail: 'user@example.com');
      expect(result.deleted, isFalse);
      expect(result.failure, AccountDeletionFailure.identityChanged);
      expect(events, ['reauth']);
    });

    test('purge failure after server success is reported partial',
        () async {
      final result = await service(
        purgeFailures: const ['my_list'],
      ).deleteAccount(password: 'pw', typedEmail: 'user@example.com');
      expect(result.deleted, isTrue);
      expect(result.purgeFailures, ['my_list']);
    });
  });
}
