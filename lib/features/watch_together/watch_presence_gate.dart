/// Privacy gate for Watch Party + "now watching" Presence (C2).
///
/// Owner gate, fail-closed at every step:
/// - Presence ("sedang menonton") is OPT-IN and defaults OFF. Joining
///   a room you were explicitly invited to is a deliberate act, but
///   broadcasting that you are watching is not implied by it.
/// - Kids profile, incognito, guest, signed-out, or an identity that
///   has not loaded for the current account blocks BOTH the party
///   and presence. Unknown state blocks; it never defaults open.
/// - Presence payloads carry identity + a generic state only. Title,
///   episode, position, and room code never leave the room: a
///   non-member must learn nothing about what is playing.
library;

enum WatchPartyBlock {
  signedOut,
  identityNotLoaded,
  guest,
  kidsProfile,
  incognito,
  presenceOptedOut,
}

/// Immutable snapshot of every gate input, re-read live by the
/// injector closure on each check (same shape as the sync gate).
class WatchPartyGateState {
  const WatchPartyGateState({
    required this.userId,
    required this.hasAccessToken,
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.isGuest,
    required this.presenceOptIn,
  });

  /// Fully closed state: the default before wiring / on any doubt.
  static const WatchPartyGateState closed = WatchPartyGateState(
    userId: null,
    hasAccessToken: false,
    identityLoaded: false,
    isKids: true,
    incognito: true,
    isGuest: true,
    presenceOptIn: false,
  );

  final String? userId;
  final bool hasAccessToken;
  final bool identityLoaded;
  final bool isKids;
  final bool incognito;
  final bool isGuest;

  /// Explicit user opt-in to Presence. Defaults false everywhere;
  /// only the settings toggle may turn it on.
  final bool presenceOptIn;

  /// First blocking reason for joining/hosting a party, or null.
  /// Presence opt-in is NOT required to join a room by code: the
  /// code itself is the invitation. It only gates Presence below.
  WatchPartyBlock? get partyBlock {
    if (userId == null || userId!.isEmpty || !hasAccessToken) {
      return WatchPartyBlock.signedOut;
    }
    if (!identityLoaded) return WatchPartyBlock.identityNotLoaded;
    if (isGuest) return WatchPartyBlock.guest;
    if (isKids) return WatchPartyBlock.kidsProfile;
    if (incognito) return WatchPartyBlock.incognito;
    return null;
  }

  bool get canParty => partyBlock == null;

  /// Presence additionally requires the explicit opt-in.
  WatchPartyBlock? get presenceBlock =>
      partyBlock ?? (presenceOptIn ? null : WatchPartyBlock.presenceOptedOut);

  bool get canPresence => presenceBlock == null;
}

/// Builds the ONLY payload Presence may carry. Deliberately takes no
/// title/episode/position/room parameters, so leaking them is a
/// compile-time impossibility rather than a review-time hope.
/// [watching] distinguishes "in a party, watching" from idle roster
/// membership; it never says WHAT is playing.
Map<String, dynamic> watchPresencePayload({
  required String userId,
  required String name,
  required String avatar,
  required bool watching,
  required int joinedAtMs,
  required bool wantsControl,
}) => {
  'userId': userId,
  'name': name,
  'avatar': avatar,
  'state': watching ? 'watching' : 'lobby',
  'joinedAt': joinedAtMs,
  'wantsControl': wantsControl,
};

/// Keys that must never appear in a Presence payload. Used by tests
/// and as a runtime guard before tracking.
const Set<String> kWatchPresenceForbiddenKeys = {
  'title',
  'showTitle',
  'episode',
  'episodeId',
  'episodeUrl',
  'position',
  'positionMs',
  'pos',
  'code',
  'room',
  'showUrl',
  'cover',
  'sourceId',
};

bool watchPresencePayloadIsClean(Map<String, dynamic> payload) =>
    !payload.keys.any(kWatchPresenceForbiddenKeys.contains);
