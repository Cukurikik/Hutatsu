/// How a playback launch handoff ended, reported by the launch
/// functions (`launchTvPlayback`, `launchDownloadedEpisode`) so a
/// caller measuring the launch (the Detail funnel) settles the
/// outcome that actually happened instead of assuming success when
/// the launch future completes — which is only when the player
/// session closes.
///
/// The future still completes at session end (existing callers
/// refresh history/UI after it); the launch functions additionally
/// take an `onLaunched` callback fired at the handoff itself —
/// player route pushed, or native player opening on a resolved
/// source — so `launched` can be settled immediately, not after
/// the viewer finishes watching.
enum PlaybackLaunchOutcome {
  /// The player accepted the handoff and started.
  launched,

  /// A prompt the launch itself showed (no sources installed,
  /// source picker) was dismissed without playing.
  cancelled,

  /// The launch could not start: no source matched, the episode
  /// was unavailable, a downloaded file was gone, the calling
  /// context unmounted mid-launch, or the player reported it
  /// never started.
  failed,
}
