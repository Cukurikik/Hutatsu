import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/alert_digest.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus139: leg Kids gate alert digest dicabut.
// Profile/adult/incognito/redacted fail-closed tetap utuh.
void main() {
  test('pin139 alert digest gate tanpa leg Kids, wiring bersih', () {
    final src = File('lib/core/notify/alert_digest.dart').readAsStringSync();
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    final injector = File('lib/core/di/injector.dart').readAsStringSync();
    final start = injector.indexOf('return DigestPolicy(');
    expect(start, greaterThanOrEqualTo(0));
    final wiring = injector.substring(start, injector.indexOf('};', start));
    expect(wiring.contains('isKids'), isFalse);
    expect(wiring.contains('kidsProfile'), isFalse);
  });

  const policy = DigestPolicy(
    activeProfileId: ProfileId('p1'),
    adultAllowed: false,
  );

  DigestAlert alert(
    String title, {
    String profile = 'p1',
    bool isAdult = false,
    bool redactTitle = false,
    bool reading = false,
  }) => DigestAlert(
    profileId: ProfileId(profile),
    title: title,
    number: 1,
    atMs: 1,
    isAdult: isAdult,
    redactTitle: redactTitle,
    reading: reading,
  );

  test('clean title shown, adult still dropped when not allowed', () {
    final plan = planAlertDigest(
      [alert('Clean Show'), alert('Adult Show', isAdult: true)],
      policy,
    );
    expect(plan.suppressedAdult, 1);
    expect(plan.lines.single.title, 'Clean Show');
  });

  test('incognito, other profile and redacted still fail closed', () {
    final incognito = planAlertDigest(
      [alert('Mine')],
      const DigestPolicy(
        activeProfileId: ProfileId('p1'),
        adultAllowed: true,
        incognito: true,
      ),
    );
    expect(incognito.isEmpty, isTrue);
    expect(incognito.suppressedIncognito, 1);
    final other = planAlertDigest([alert('Theirs', profile: 'p2')], policy);
    expect(other.isEmpty, isTrue);
    expect(other.suppressedOtherProfile, 1);
    final redacted = planAlertDigest(
      [alert('Secret Show', redactTitle: true, reading: true)],
      policy,
    );
    expect(redacted.lines.single.title, 'New chapter');
  });
}
