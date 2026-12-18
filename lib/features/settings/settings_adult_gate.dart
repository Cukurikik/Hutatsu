/// Fail-closed gate for the adult (18+) settings tiles: NSFW sources,
/// the adult catalogue, and NSFW Aniyomi sources.
///
/// Enabling any of them needs a loaded identity, a healthy signed-in
/// session (not guest, not unknown, not waiting on a reconnect), a
/// non-Kids profile, and incognito off — the same posture as the
/// privacy opt-out undo gates, plus incognito. Before identity loads
/// the active profile is a placeholder and its Kids flag proves
/// nothing, so the gate stays closed.
///
/// Disabling is always allowed: a Kids, guest, unloaded, or incognito
/// session must always be able to turn adult content back off.
class SettingsAdultGate {
  const SettingsAdultGate({
    required this.identityLoaded,
    required this.signedInHealthy,
    required this.isKids,
    required this.incognito,
  });

  /// The profile store has loaded for the current user.
  final bool identityLoaded;

  /// Signed in with a live session.
  final bool signedInHealthy;

  /// The active profile is a Kids profile.
  final bool isKids;

  /// Incognito mode is on.
  final bool incognito;

  /// Whether an adult setting may be turned ON in this state.
  bool get canEnable =>
      identityLoaded && signedInHealthy && !isKids && !incognito;

  /// Whether changing an adult setting to [value] is allowed:
  /// turning it off always is, turning it on needs [canEnable].
  bool allows(bool value) => !value || canEnable;
}
