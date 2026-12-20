import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/stats/streak_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('streak_prefs');
    Hive.init(dir.path);
    await StreakPrefs.init();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('gate is fail-closed on every input', () {
    bool gate({
      bool enabled = true,
      bool incognito = false,
      bool identityLoaded = true,
      bool identityMatches = true,
    }) => StreakPrefs.visible(
      enabled: enabled,
      incognito: incognito,
      identityLoaded: identityLoaded,
      identityMatches: identityMatches,
    );
    expect(gate(), isTrue);
    expect(gate(enabled: false), isFalse);
    expect(gate(incognito: true), isFalse);
    expect(gate(identityLoaded: false), isFalse);
    expect(gate(identityMatches: false), isFalse);
  });

  test('default on; opt-out persists per owner and profile', () async {
    const alice = ProfileId('alice-profile');
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isFalse);
    // Same profile id under another account is a different person.
    expect(StreakPrefs.enabledFor('owner-b', kDefaultProfileId), isTrue);
    // Another profile of the same account keeps its own choice.
    expect(StreakPrefs.enabledFor('owner-a', alice), isTrue);
    await StreakPrefs.setEnabledFor('owner-a', alice, false);
    expect(StreakPrefs.enabledFor('owner-a', alice), isFalse);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, true);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
  });

  test('non-default key is profile-scoped for the delete purge', () {
    const alice = ProfileId('alice-profile');
    expect(
      StreakPrefs.keyFor('owner-a', alice),
      startsWith(profileScopePrefix(alice)),
    );
    expect(
      profileOwnsKey(StreakPrefs.keyFor('owner-a', alice), alice),
      isTrue,
    );
  });

  test('corrupt stored value reads as on, revision bumps', () async {
    final before = StreakPrefs.revision.value;
    await Hive.box(StreakPrefs.boxName).put(
      StreakPrefs.keyFor('owner-a', kDefaultProfileId),
      'yes',
    );
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(StreakPrefs.revision.value, before + 1);
  });
}
