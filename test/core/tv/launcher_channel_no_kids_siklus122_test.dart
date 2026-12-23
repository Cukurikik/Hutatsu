import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tv/launcher_channel_plan.dart';
import 'package:hutatsu/core/tv/tv_capabilities.dart';
import 'package:hutatsu/core/tv/watch_next_payload.dart';

void main() {
  test('siklus122 seam launcher channel tanpa gate Kids', () {
    const caps = TvCapabilities(
      isTv: true,
      watchNextSupported: true,
      launcherChannelSupported: true,
    );
    const choices = TvPlaybackChoices(launcherChannelOptIn: true);
    // Konteks terbuka diizinkan tanpa field Kids.
    const open = LauncherChannelGate(
      identityLoaded: true,
      incognito: false,
      capabilities: caps,
      choices: choices,
    );
    expect(open.allowed, isTrue);
    expect(open.blockReason, isNull);
    const candidate = WatchNextCandidate(
      id: 'show-1',
      title: 'A Show',
      isAdult: false,
      deepLink: 'hutatsu://watch/show-1',
    );
    final plan = buildLauncherChannelPlan(
      gate: open,
      title: 'Continue',
      candidates: const [candidate],
    );
    expect(plan.action, LauncherChannelAction.publish);
    expect(plan.programs, hasLength(1));
    // Identity/incognito/opt-in/capabilities fail-closed utuh.
    expect(
      const LauncherChannelGate(
        identityLoaded: false,
        incognito: false,
        capabilities: caps,
        choices: choices,
      ).blockReason,
      'identity-not-loaded',
    );
    expect(
      const LauncherChannelGate(
        identityLoaded: true,
        incognito: true,
        capabilities: caps,
        choices: choices,
      ).blockReason,
      'incognito',
    );
    expect(
      const LauncherChannelGate(
        identityLoaded: true,
        incognito: false,
        capabilities: caps,
        choices: TvPlaybackChoices(),
      ).blockReason,
      'not-opted-in',
    );
    expect(
      const LauncherChannelGate(
        identityLoaded: true,
        incognito: false,
        capabilities: TvCapabilities(launcherChannelSupported: true),
        choices: choices,
      ).blockReason,
      'not-known-tv',
    );
    expect(
      const LauncherChannelGate(
        identityLoaded: true,
        incognito: false,
        capabilities: TvCapabilities(isTv: true),
        choices: choices,
      ).blockReason,
      'launcher-channel-unreported',
    );
    // Adult/adult-unknown sanitiser utuh: kosong -> clear.
    final adultPlan = buildLauncherChannelPlan(
      gate: open,
      title: 'Continue',
      candidates: const [
        WatchNextCandidate(
          id: 'a',
          title: 'Adult',
          isAdult: true,
          deepLink: 'hutatsu://watch/a',
        ),
        WatchNextCandidate(
          id: 'b',
          title: 'Unknown',
          deepLink: 'hutatsu://watch/b',
        ),
      ],
    );
    expect(adultPlan.action, LauncherChannelAction.clear);
    expect(adultPlan.blockReason, 'no-programs');
    final source = File(
      'lib/core/tv/launcher_channel_plan.dart',
    ).readAsStringSync();
    expect(source.contains('isKids'), isFalse);
    expect(source.contains('kidsProfile'), isFalse);
    expect(source.contains('kids-profile'), isFalse);
  });
}
