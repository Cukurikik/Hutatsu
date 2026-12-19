/// Real-profile gate adapter for TV remote dispatch.
///
/// TvRemoteKeyScope takes a `gateOf` callback so the gate is read
/// fresh on every press; this adapter is what a surface feeds it
/// from the live profile state (ViewerProfileStore identity/Kids
/// facts plus the incognito switch). It deliberately takes plain
/// nullable facts instead of importing the profile store, so the
/// TV dispatch layer stays free of the injector graph and the
/// fail-closed mapping is unit-testable on its own.
///
/// Null means "not known" and always fails closed for
/// non-transport keys: identity not loaded, Kids, and incognito
/// are each assumed until positively proven otherwise. Transport
/// of already-playing content is unaffected in every state (see
/// TvRemoteGate.blockReason).
library;

import 'tv_remote_keys.dart';

TvRemoteGate tvRemoteGateFromProfileFacts({
  required bool? identityLoaded,
  required bool? isKids,
  required bool? incognito,
}) {
  return TvRemoteGate(
    identityLoaded: identityLoaded ?? false,
    isKids: isKids ?? true,
    incognito: incognito ?? true,
  );
}

/// Builds a fresh-read `gateOf` from live fact readers. A reader
/// that throws (store not registered yet, identity mid-switch)
/// yields the fully closed gate rather than crashing dispatch or
/// guessing the profile is safe.
TvRemoteGate Function() tvRemoteGateReader({
  required bool? Function() identityLoaded,
  required bool? Function() isKids,
  required bool? Function() incognito,
}) {
  return () {
    try {
      return tvRemoteGateFromProfileFacts(
        identityLoaded: identityLoaded(),
        isKids: isKids(),
        incognito: incognito(),
      );
    } catch (_) {
      return const TvRemoteGate(
        identityLoaded: false,
        isKids: true,
        incognito: true,
      );
    }
  };
}
