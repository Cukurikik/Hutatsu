import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/launcher_badge.dart';

// Siklus138: leg Kids gate launcher badge dicabut.
// Identity/incognito/supported/adult-alert fail-closed tetap utuh.
void main() {
  test('pin138 launcher badge gate tanpa leg Kids, wiring bersih', () {
    final src =
        File('lib/core/notify/launcher_badge.dart').readAsStringSync();
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    final injector = File('lib/core/di/injector.dart').readAsStringSync();
    final start = injector.indexOf('gate: () => LauncherBadgeGate(');
    expect(start, greaterThanOrEqualTo(0));
    final wiring = injector.substring(start, injector.indexOf('summary:', start));
    expect(wiring.contains('isKids'), isFalse);
    expect(wiring.contains('kidsProfile'), isFalse);
  });

  const summary = (unseenTotal: 5, hasUnseenContentAlert: false);

  test('loaded identity shows unseen total capped', () {
    const open = LauncherBadgeGate(supported: true, identityLoaded: true);
    expect(resolveLauncherBadgeCount(open, summary), 5);
    expect(
      resolveLauncherBadgeCount(
        open,
        (unseenTotal: 250, hasUnseenContentAlert: false),
      ),
      launcherBadgeCap,
    );
  });

  test('identity, incognito and unsupported still fail closed', () {
    expect(resolveLauncherBadgeCount(const LauncherBadgeGate(), summary), 0);
    expect(
      resolveLauncherBadgeCount(
        const LauncherBadgeGate(supported: true),
        summary,
      ),
      0,
      reason: 'identity not loaded yet',
    );
    expect(
      resolveLauncherBadgeCount(
        const LauncherBadgeGate(
          supported: true,
          identityLoaded: true,
          incognito: true,
          adultContentEnabled: true,
        ),
        summary,
      ),
      0,
    );
    expect(
      resolveLauncherBadgeCount(
        const LauncherBadgeGate(identityLoaded: true),
        summary,
      ),
      0,
      reason: 'unsupported surface resolves to clear',
    );
  });

  test('content alert leg stays whole without adult toggles', () {
    const mixed = (unseenTotal: 4, hasUnseenContentAlert: true);
    const open = LauncherBadgeGate(supported: true, identityLoaded: true);
    const adultOpen = LauncherBadgeGate(
      supported: true,
      identityLoaded: true,
      adultContentEnabled: true,
    );
    expect(resolveLauncherBadgeCount(open, mixed), 0);
    expect(resolveLauncherBadgeCount(adultOpen, mixed), 4);
  });
}
