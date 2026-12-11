import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('default profile keeps legacy Hive keys unchanged', () {
    expect(profileScopedKey(kDefaultProfileId, 'source::show'), 'source::show');
    expect(profileOwnsKey('source::show', kDefaultProfileId), isTrue);
    expect(profileOwnsKey('p:kid::source::show', kDefaultProfileId), isFalse);
  });

  test('secondary profile keys cannot overlap another profile', () {
    final kidKey = profileScopedKey(ProfileId('kid'), 'source::show');

    expect(profileOwnsKey(kidKey, ProfileId('kid')), isTrue);
    expect(profileOwnsKey(kidKey, ProfileId('teen')), isFalse);
    expect(profileOwnsKey(kidKey, kDefaultProfileId), isFalse);
  });

  test('secondary profile keys stay within Hive byte limit', () {
    const profileId = '12345678-1234-1234-1234-123456789012';
    final key = profileScopedKey(ProfileId(profileId), 'x' * 220);

    expect(key, startsWith('p:$profileId::'));
    expect(utf8.encode(key).length, lessThanOrEqualTo(255));
    expect(profileOwnsKey(key, ProfileId(profileId)), isTrue);
    expect(profileScopedKey(ProfileId(profileId), 'x' * 220), key);
    expect(profileScopedKey(ProfileId(profileId), 'y' * 220), isNot(key));
  });

  test(
    'long profile IDs also stay within Hive byte limit and remain owned',
    () {
      final profileId = '🌀' * 100;
      final key = profileScopedKey(ProfileId(profileId), 'source::show');

      expect(utf8.encode(key).length, lessThanOrEqualTo(255));
      expect(profileOwnsKey(key, ProfileId(profileId)), isTrue);
    },
  );
}
