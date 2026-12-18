import '../../di/injector.dart';

import '../../privacy/incognito_mode.dart';
import '../../profiles/viewer_profile.dart';

/// Why manga translation egress (online translation or a model
/// download) is blocked for the current profile/mode.
enum MangaTranslationGateBlock {
  /// Profile identity has not finished loading, so Kids state cannot
  /// be proven safe yet.
  identityNotLoaded,

  /// The active profile is a Kids profile.
  kidsProfile,

  /// Incognito mode is on: nothing may leave the device or persist
  /// new model storage on the user's behalf.
  incognito,

  /// The content is adult-rated and the active profile may not use
  /// adult content.
  adultContentNotAllowed,
}

/// Snapshot of everything the manga translation gate needs, read fresh
/// at every egress step so a profile switch or incognito toggle
/// mid-flight stops the next step instead of leaking through it.
///
/// The gate guards only the steps that leave the device or persist
/// storage: online translation (recognized text is sent to a
/// translation service) and model downloads (network + on-device
/// model storage). On-device OCR and offline translation never send
/// the page image or recognized text anywhere, so they stay usable
/// in every profile/mode once their models are already present.
class MangaTranslationGateState {
  const MangaTranslationGateState({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    this.isAdultContent = false,
    this.adultContentAllowed = false,
  });

  /// Whether the active profile identity is proven loaded.
  final bool identityLoaded;

  /// Whether the active profile is a Kids profile.
  final bool isKids;

  /// Whether incognito mode is on.
  final bool incognito;

  /// Whether the page being translated is adult-rated. The reader
  /// seam has no content classification of its own (entry to adult
  /// content is gated upstream), so callers that do know must set
  /// this; it defaults to false.
  final bool isAdultContent;

  /// Whether the active profile may use adult content.
  final bool adultContentAllowed;

  /// The first blocking reason for an egress step, or null when the
  /// step may run. Order is deliberate: identity problems are
  /// reported before mode blocks so diagnostics name the root cause.
  MangaTranslationGateBlock? get egressBlock {
    if (!identityLoaded) {
      return MangaTranslationGateBlock.identityNotLoaded;
    }
    if (isKids) return MangaTranslationGateBlock.kidsProfile;
    if (incognito) return MangaTranslationGateBlock.incognito;
    if (isAdultContent && !adultContentAllowed) {
      return MangaTranslationGateBlock.adultContentNotAllowed;
    }
    return null;
  }

  bool get egressAllowed => egressBlock == null;
}

/// Structured gate failure. [block] is stable for tests/UI mapping;
/// the message never carries page text, URLs, or credentials.
class MangaTranslationGateException implements Exception {
  const MangaTranslationGateException(this.block);

  final MangaTranslationGateBlock block;

  @override
  String toString() =>
      'MangaTranslationGateException: translation egress blocked '
      '(${block.name})';
}

/// Reads the live gate state from the registered profile store and
/// incognito switch. Fail-closed: when no profile store is
/// registered (identity cannot be proven), egress is blocked.
MangaTranslationGateState currentMangaTranslationGateState() {
  final store = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  return MangaTranslationGateState(
    identityLoaded: store?.isLoadedForCurrentUser ?? false,
    isKids: store?.activeProfile.isKids ?? true,
    incognito: IncognitoMode.on,
    adultContentAllowed: store?.adultMetadataAllowed ?? false,
  );
}
