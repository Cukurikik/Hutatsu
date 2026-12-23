import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/extensions/provider_self_heal.dart';

void main() {
  test('provider self-heal nol gate Kids siklus82', () {
    final src = File(
      'lib/core/extensions/provider_self_heal.dart',
    ).readAsStringSync();
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('kids'), isFalse);
  });

  test('gate tanpa argumen umur menilai; identity/incognito/NSFW tetap '
      'fail-closed siklus82', () {
    final now = DateTime.utc(2026, 12, 23);
    ProviderIdentity id(ProviderContentClass c) => ProviderIdentity(
          id: 'site.example',
          host: 'provider.example.com',
          origin: ProviderOrigin.official,
          currentVersion: '1.4.2',
          contentClass: c,
        );
    final ok = ProviderSignal(
      kind: ProviderSignalKind.healthProbe,
      observedAt: now,
      succeeded: true,
    );
    final open = evaluateProviderSelfHeal(
      identity: id(ProviderContentClass.safe),
      signals: [ok],
      gate: const ProviderSelfHealGate(
        identityLoaded: true,
        incognito: false,
      ),
      now: now,
    );
    expect(open.status, ProviderHealthStatus.healthy);
    expect(open.decision, ProviderHealDecision.noAction);
    for (final gate in [
      const ProviderSelfHealGate(),
      const ProviderSelfHealGate(identityLoaded: true, incognito: true),
      const ProviderSelfHealGate(identityLoaded: false, incognito: false),
    ]) {
      final plan = evaluateProviderSelfHeal(
        identity: id(ProviderContentClass.safe),
        signals: [ok],
        gate: gate,
        now: now,
      );
      expect(plan.decision, ProviderHealDecision.blockedByGate);
    }
    final nsfw = evaluateProviderSelfHeal(
      identity: id(ProviderContentClass.adult),
      signals: [ok],
      gate: const ProviderSelfHealGate(
        identityLoaded: true,
        incognito: false,
      ),
      now: now,
    );
    expect(nsfw.decision, ProviderHealDecision.blockedByGate);
    expect(nsfw.reasons, contains(ProviderHealReason.adultNotAllowed));
  });
}
