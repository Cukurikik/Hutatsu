import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/personal_api/personal_api_token.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 5);
  var counter = 0;
  List<int> deterministicBytes(int count) {
    counter++;
    return List<int>.generate(count, (i) => (counter * 37 + i * 11) & 0xff);
  }

  IssuedPersonalApiToken issue({
    String ownerId = 'owner-1',
    String label = 'My script',
    Set<PersonalApiScope> scopes = const {PersonalApiScope.libraryRead},
    DateTime? expiresAt,
  }) {
    return PersonalApiToken.issue(
      ownerId: ownerId,
      label: label,
      scopes: scopes,
      now: now,
      expiresAt: expiresAt ?? now.add(const Duration(days: 30)),
      randomBytes: deterministicBytes,
    );
  }

  PersonalApiVerification verify(
    IssuedPersonalApiToken issued, {
    String? presented,
    PersonalApiTokenRecord? record,
    String ownerId = 'owner-1',
    PersonalApiScope scope = PersonalApiScope.libraryRead,
    DateTime? at,
  }) {
    return PersonalApiToken.verify(
      presented: presented ?? issued.plaintext,
      record: record ?? issued.record,
      ownerId: ownerId,
      scope: scope,
      now: at ?? now.add(const Duration(hours: 1)),
    );
  }

  group('issue', () {
    test('plaintext is shown once and never stored in the record', () {
      final issued = issue();
      expect(issued.plaintext, startsWith('hut_pat_'));
      final stored = jsonEncode(issued.record.toJson());
      final secret = issued.plaintext.split('.').last;
      expect(stored.contains(secret), isFalse);
      expect(stored.contains(issued.plaintext), isFalse);
      expect(issued.record.secretHashHex, hasLength(64));
      expect(issued.record.displayPrefix, 'hut_pat_${issued.record.id}');
    });

    test('rejects blank owner, empty scopes and bad expiry', () {
      expect(() => issue(ownerId: '  '), throwsArgumentError);
      expect(() => issue(scopes: const {}), throwsArgumentError);
      expect(() => issue(expiresAt: now), throwsArgumentError);
      expect(
        () => issue(expiresAt: now.add(const Duration(days: 366))),
        throwsArgumentError,
      );
      expect(
        () => issue(expiresAt: now.add(PersonalApiToken.maxLifetime)),
        returnsNormally,
      );
    });

    test('label is sanitised, capped and never blank', () {
      expect(issue(label: '  a\n\tb  ').record.label, 'a b');
      expect(issue(label: '   ').record.label, 'Personal token');
      final long = issue(label: 'x' * 200).record.label;
      expect(long.runes.length, PersonalApiToken.maxLabelRunes);
    });

    test('there is no write scope to grant', () {
      for (final scope in PersonalApiScope.values) {
        expect(scope.wireName, endsWith(':read'));
      }
      expect(PersonalApiScope.fromWireName('library:write'), isNull);
      expect(PersonalApiScope.fromWireName('admin'), isNull);
    });
  });

  group('verify', () {
    test('grants the owner a granted scope and touches lastUsedAt', () {
      final issued = issue();
      final result = verify(issued);
      expect(result.granted, isTrue);
      expect(result.record!.lastUsedAt, now.add(const Duration(hours: 1)));
      expect(issued.record.lastUsedAt, isNull);
    });

    test('denies malformed, unknown and wrong-secret tokens', () {
      final issued = issue();
      expect(verify(issued, presented: 'nope').denial,
          PersonalApiDenial.malformed);
      expect(verify(issued, presented: 'hut_pat_xyz.abc').denial,
          PersonalApiDenial.malformed);
      final other = issue();
      expect(verify(issued, record: other.record).denial,
          PersonalApiDenial.unknownToken);
      final tampered =
          '${issued.plaintext.substring(0, issued.plaintext.length - 1)}0';
      final wrong = tampered == issued.plaintext
          ? '${issued.plaintext.substring(0, issued.plaintext.length - 1)}1'
          : tampered;
      expect(verify(issued, presented: wrong).denial,
          PersonalApiDenial.wrongSecret);
    });

    test('denies wrong owner and ungranted scope', () {
      final issued = issue();
      expect(verify(issued, ownerId: 'owner-2').denial,
          PersonalApiDenial.wrongOwner);
      expect(verify(issued, scope: PersonalApiScope.statsRead).denial,
          PersonalApiDenial.scopeNotGranted);
    });

    test('denies at and after expiry, grants just before', () {
      final issued = issue(expiresAt: now.add(const Duration(days: 1)));
      expect(
        verify(issued, at: now.add(const Duration(days: 1))).denial,
        PersonalApiDenial.expired,
      );
      expect(
        verify(issued,
                at: now
                    .add(const Duration(days: 1))
                    .subtract(const Duration(seconds: 1)))
            .granted,
        isTrue,
      );
    });

    test('revoked token denies and revoke is idempotent', () {
      final issued = issue();
      final revoked = PersonalApiToken.revoke(issued.record, now: now);
      expect(verify(issued, record: revoked).denial,
          PersonalApiDenial.revoked);
      final again = PersonalApiToken.revoke(
        revoked,
        now: now.add(const Duration(days: 1)),
      );
      expect(again.revokedAt, now);
    });
  });

  group('record json', () {
    test('round-trips exactly', () {
      final issued = issue(scopes: const {
        PersonalApiScope.libraryRead,
        PersonalApiScope.statsRead,
      });
      final restored = PersonalApiTokenRecord.fromJson(
        issued.record.toJson(),
      );
      expect(restored, isNotNull);
      expect(restored!.id, issued.record.id);
      expect(restored.scopes, issued.record.scopes);
      expect(restored.secretHashHex, issued.record.secretHashHex);
      expect(verify(issued, record: restored).granted, isTrue);
    });

    test('rejects write scope, bad hash and broken dates', () {
      final issued = issue();
      Map<String, Object?> mutated(String key, Object? value) =>
          issued.record.toJson()..[key] = value;
      expect(
        PersonalApiTokenRecord.fromJson(
            mutated('scopes', ['library:write'])),
        isNull,
      );
      expect(
        PersonalApiTokenRecord.fromJson(mutated('scopes', <String>[])),
        isNull,
      );
      expect(
        PersonalApiTokenRecord.fromJson(
            mutated('secretHashHex', 'plaintext-secret')),
        isNull,
      );
      expect(
        PersonalApiTokenRecord.fromJson(mutated('expiresAt', 'junk')),
        isNull,
      );
      expect(
        PersonalApiTokenRecord.fromJson(mutated('id', 'not-hex')),
        isNull,
      );
    });
  });

  group('store', () {
    test('caps active tokens per owner, revoked ones free a slot', () {
      final store = InMemoryPersonalApiTokenStore();
      IssuedPersonalApiToken? first;
      for (var i = 0; i < PersonalApiToken.maxActivePerOwner; i++) {
        final issued = issue(label: 't$i');
        first ??= issued;
        expect(store.add(issued.record, now: now), isTrue);
      }
      final extra = issue(label: 'extra');
      expect(store.add(extra.record, now: now), isFalse);
      // Another owner is unaffected by the cap.
      expect(store.add(issue(ownerId: 'owner-2').record, now: now), isTrue);
      store.save(PersonalApiToken.revoke(first!.record, now: now));
      expect(store.add(extra.record, now: now), isTrue);
      // Duplicate id never overwrites.
      expect(store.add(extra.record, now: now), isFalse);
    });

    test('purgeOwner removes only that owner', () {
      final store = InMemoryPersonalApiTokenStore();
      final mine = issue();
      final theirs = issue(ownerId: 'owner-2');
      store.add(mine.record, now: now);
      store.add(theirs.record, now: now);
      expect(store.purgeOwner('owner-1'), 1);
      expect(store.byId(mine.record.id), isNull);
      expect(store.forOwner('owner-2'), hasLength(1));
      expect(store.purgeOwner('owner-1'), 0);
    });
  });
}
