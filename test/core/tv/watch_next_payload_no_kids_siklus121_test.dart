import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tv/tv_capabilities.dart';
import 'package:hutatsu/core/tv/watch_next_payload.dart';

void main() {
  test('siklus121 seam watch next payload tanpa gate Kids', () {
    const caps = TvCapabilities(
      isTv: true,
      refreshRatesHz: [60],
      hdrFormats: {},
      passthroughCodecs: {},
      watchNextSupported: true,
    );
    const choices = TvPlaybackChoices(
      matchFrameRate: false,
      preferHdr: false,
      audioPassthrough: false,
      watchNextOptIn: true,
    );
    // Konteks terbuka diizinkan tanpa field Kids.
    const open = WatchNextGate(
      identityLoaded: true,
      incognito: false,
      capabilities: caps,
      choices: choices,
    );
    expect(open.allowed, isTrue);
    expect(open.blockReason, isNull);
    // Identity/incognito/opt-in/capabilities fail-closed utuh.
    expect(
      const WatchNextGate(
        identityLoaded: false,
        incognito: false,
        capabilities: caps,
        choices: choices,
      ).blockReason,
      'identity-not-loaded',
    );
    expect(
      const WatchNextGate(
        identityLoaded: true,
        incognito: true,
        capabilities: caps,
        choices: choices,
      ).blockReason,
      'incognito',
    );
    expect(
      const WatchNextGate(
        identityLoaded: true,
        incognito: false,
        capabilities: caps,
        choices: TvPlaybackChoices.safeDefaults,
      ).blockReason,
      'not-opted-in',
    );
    expect(
      const WatchNextGate(
        identityLoaded: true,
        incognito: false,
        capabilities: TvCapabilities.unknown,
        choices: choices,
      ).allowed,
      isFalse,
    );
    final source = File(
      'lib/core/tv/watch_next_payload.dart',
    ).readAsStringSync();
    expect(source.contains('isKids'), isFalse);
    expect(source.contains('kidsProfile'), isFalse);
  });
}
