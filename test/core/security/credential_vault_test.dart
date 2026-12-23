import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/security/credential_vault.dart';

class FakeBackend implements SecureKeyValueBackend {
  final Map<String, String> data = {};
  bool failWrites = false;

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('keystore unavailable');
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async => data.remove(key);

  @override
  Future<Map<String, String>> readAll() async => Map.of(data);
}

void main() {
  group('CredentialVault', () {
    test('account-scoped keys never leak across accounts', () async {
      final backend = FakeBackend();
      final vault = CredentialVault(backend);
      await vault.write(accountId: 'acc-a', name: 'mal.refresh', value: 'ra');
      await vault.write(accountId: 'acc-b', name: 'mal.refresh', value: 'rb');
      expect(
        await vault.read(accountId: 'acc-a', name: 'mal.refresh'),
        'ra',
      );
      expect(
        await vault.read(accountId: 'acc-b', name: 'mal.refresh'),
        'rb',
      );
      expect(
        await vault.read(accountId: 'acc-c', name: 'mal.refresh'),
        isNull,
      );
    });

    test('scope injection in account or name is refused fail-closed', () {
      expect(
        () => CredentialVault.scopedKey('acc-a:mal.refresh', 'x'),
        throwsArgumentError,
      );
      expect(
        () => CredentialVault.scopedKey('acc-a', 'x:y'),
        throwsArgumentError,
      );
      expect(() => CredentialVault.scopedKey('', 'x'), throwsArgumentError);
      expect(() => CredentialVault.scopedKey('acc-a', ''), throwsArgumentError);
    });

    test('wipeAccount deletes only that account and reports the count',
        () async {
      final backend = FakeBackend();
      final vault = CredentialVault(backend);
      await vault.write(accountId: 'acc-a', name: 'mal.access', value: '1');
      await vault.write(accountId: 'acc-a', name: 'mal.refresh', value: '2');
      await vault.write(accountId: 'acc-b', name: 'mal.access', value: '3');
      backend.data['unrelated'] = 'keep';
      expect(await vault.wipeAccount('acc-a'), 2);
      expect(await vault.read(accountId: 'acc-a', name: 'mal.access'), isNull);
      expect(await vault.read(accountId: 'acc-b', name: 'mal.access'), '3');
      expect(backend.data['unrelated'], 'keep');
    });

    test('legacy migration moves plaintext, verifies, then deletes it',
        () async {
      final backend = FakeBackend();
      final vault = CredentialVault(backend);
      var legacy = 'plain-token';
      final value = await vault.migrateLegacy(
        accountId: 'acc-a',
        name: 'anilist.access',
        legacyRead: () async => legacy,
        legacyDelete: () async => legacy = '',
      );
      expect(value, 'plain-token');
      expect(legacy, isEmpty);
      expect(
        await vault.read(accountId: 'acc-a', name: 'anilist.access'),
        'plain-token',
      );
    });

    test('vault value wins and stale legacy plaintext is still deleted',
        () async {
      final backend = FakeBackend();
      final vault = CredentialVault(backend);
      await vault.write(
        accountId: 'acc-a',
        name: 'anilist.access',
        value: 'secure-token',
      );
      var legacyDeleted = false;
      final value = await vault.migrateLegacy(
        accountId: 'acc-a',
        name: 'anilist.access',
        legacyRead: () async => 'stale-plain',
        legacyDelete: () async => legacyDeleted = true,
      );
      expect(value, 'secure-token');
      expect(legacyDeleted, isTrue);
    });

    test('failed vault write keeps legacy and throws (no plaintext fallback)',
        () async {
      final backend = FakeBackend()..failWrites = true;
      final vault = CredentialVault(backend);
      var legacyDeleted = false;
      await expectLater(
        vault.migrateLegacy(
          accountId: 'acc-a',
          name: 'anilist.access',
          legacyRead: () async => 'plain-token',
          legacyDelete: () async => legacyDeleted = true,
        ),
        throwsStateError,
      );
      expect(legacyDeleted, isFalse);
      expect(backend.data, isEmpty);
    });

    test('no legacy and no vault value migrates to null', () async {
      final vault = CredentialVault(FakeBackend());
      expect(
        await vault.migrateLegacy(
          accountId: 'acc-a',
          name: 'anilist.access',
          legacyRead: () async => null,
          legacyDelete: () async {},
        ),
        isNull,
      );
    });
  });
}
