/// Fail-closed gate for TV voice search (Audit Skills C5).
///
/// Voice search is the one search path that opens a microphone, so it is
/// gated harder than typing:
///
/// * The identity must be loaded for the active account — a result must
///   never land in a profile bucket that was still being resolved.
/// * Kids profiles never get voice search. The recognised phrase is
///   produced by the device speech service (which may process audio off
///   the TV), and a child must not be able to send voice to it.
/// * Incognito never gets voice search. Typing in incognito records
///   nothing locally, but voice would still hand audio to the speech
///   service, which is exactly the recording incognito promises to pause.
/// * The microphone permission must be granted to this app before the
///   system recogniser dialog opens. The dialog records in the system
///   process and would work without our permission, which is precisely
///   why it must not be used to walk around a microphone denial.
/// * No recogniser on the device means no mic affordance at all (the
///   platform seam stays honest instead of showing a dead button).
///
/// Nothing here records, stores, or logs audio or transcripts. The only
/// value that ever leaves the gate is the sanitised search phrase.
library;

/// Why TV voice search is closed, in the order the checks run. The order
/// matters: identity/Kids/incognito are decided before any permission
/// prompt, so a blocked profile is never asked for the microphone.
enum TvVoiceBlock {
  /// Profile identity for the active account has not loaded yet.
  identityNotLoaded,

  /// The active profile is a Kids profile.
  kids,

  /// Incognito mode is on.
  incognito,

  /// The device has no speech recogniser activity.
  recognizerUnavailable,

  /// Microphone permission is not granted to this app.
  microphoneDenied,
}

/// The facts the gate decides on, captured at one instant. A snapshot is
/// taken before the permission prompt and again after the recogniser
/// returns; if the two differ, the result is discarded.
class TvVoiceGateFacts {
  const TvVoiceGateFacts({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.recognizerAvailable,
    required this.microphoneGranted,
    required this.contextKey,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;
  final bool recognizerAvailable;
  final bool microphoneGranted;

  /// Owner + active profile the result would belong to.
  final String contextKey;

  /// Whether the mic affordance may be shown at all. Permission is not
  /// part of this: a denied microphone still shows the mic so the user
  /// can grant it, but Kids/incognito/unloaded identity hide it fully.
  bool get affordanceVisible =>
      identityLoaded && !isKids && !incognito && recognizerAvailable;

  /// The first block that closes the gate, or null when voice may run.
  TvVoiceBlock? get block {
    if (!identityLoaded) return TvVoiceBlock.identityNotLoaded;
    if (isKids) return TvVoiceBlock.kids;
    if (incognito) return TvVoiceBlock.incognito;
    if (!recognizerAvailable) return TvVoiceBlock.recognizerUnavailable;
    if (!microphoneGranted) return TvVoiceBlock.microphoneDenied;
    return null;
  }

  bool get allowed => block == null;

  /// True when [other] describes the same owner/profile in the same
  /// gate state, so a late recogniser result still belongs here.
  bool sameContextAs(TvVoiceGateFacts other) =>
      contextKey == other.contextKey &&
      identityLoaded == other.identityLoaded &&
      isKids == other.isKids &&
      incognito == other.incognito;
}

/// Longest phrase accepted as a search query. A recogniser that returns
/// a paragraph (or a hostile/broken service returning megabytes) must
/// not flood the search field, history, or the catalogue request.
const int kTvVoiceMaxQueryLength = 120;

/// Turns a raw recogniser result into a search phrase, or null when
/// there is nothing searchable. Control characters are dropped,
/// whitespace is collapsed, and the phrase is capped. The raw result
/// is never stored or logged anywhere.
String? sanitizeTvVoiceQuery(String? raw) {
  if (raw == null) return null;
  final cleaned = raw
      .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (cleaned.isEmpty) return null;
  if (cleaned.length <= kTvVoiceMaxQueryLength) return cleaned;
  return cleaned.substring(0, kTvVoiceMaxQueryLength).trimRight();
}
