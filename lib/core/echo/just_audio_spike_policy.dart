/// PubDev24 `just_audio` spike foundation (pure policy, no dependency).
///
/// The package is NOT promoted to a direct dependency, no second audio
/// player is created, and no Echo surface is wired by this file. Echo
/// production playback stays on media_kit (`EchoAudioBackend`, audio-only
/// mpv); `just_audio` exists in the lockfile only as a transitive
/// dependency today. The queue allows exactly one spike — Android
/// equalizer plus waveform extraction — and forbids a duplicate
/// production player without a spike verdict and a merge decision.
///
/// Adoption therefore stays closed until a later round supplies every
/// proof below: an exact pin resolving on the project baseline, its
/// licence re-verified for that pin, the universal 4-ABI APK proven
/// unharmed, the spike itself proven on a real Android device, the
/// merge decision taken, and exclusive playback proven (media_kit and
/// the spike engine never audible at once). Until then every decision
/// falls back to media_kit.
///
/// Profiles, waveforms, cache keys, and handoffs are validated
/// fail-closed and rejected whole rather than repaired: an out-of-range
/// EQ gain is not clamped into a different sound, a NaN waveform sample
/// is not zeroed into fake silence, and a cache key is an opaque hash —
/// never a title or URL. Nothing here logs or persists a title, artist,
/// or stream URL; decisions carry only closed reason codes.
library;

/// Equalizer band-count bounds. Android's platform equalizer reports a
/// device-dependent band count; outside this range a profile cannot be
/// mapped honestly onto it.
const int eqMinBands = 3;
const int eqMaxBands = 10;

/// Audible band-centre bounds, in hertz.
const int eqMinFrequencyHz = 20;
const int eqMaxFrequencyHz = 20000;

/// Largest per-band gain magnitude accepted, in millibels (12 dB).
/// Beyond this a profile is a clipping hazard, not a preference.
const int eqMaxGainMillibels = 1200;

/// Largest summed positive boost across all bands, in millibels.
/// Ten bands at full boost would bury the mix even if each band alone
/// looked legal.
const int eqMaxTotalBoostMillibels = 2400;

/// Waveform bucket bounds. Fewer buckets cannot draw an honest shape;
/// more is unbounded memory for a decoration.
const int waveformMinBuckets = 16;
const int waveformMaxBuckets = 2000;

/// Longest track a waveform may describe. A longer "track" is a stream
/// or corrupt metadata, and its waveform would never finish extracting.
const Duration waveformMaxDuration = Duration(hours: 12);

/// Largest position drift allowed when playback hands over between
/// engines, in milliseconds. More drift is a restart, not a handoff.
const int handoffMaxPositionDeltaMs = 500;

enum JustAudioSpikeFeature { equalizer, waveform }

enum JustAudioSpikePlatform { android, ios, tvos, desktop, unknown }

enum JustAudioSpikeRoute { spikeEqualizer, spikeWaveform, mediaKitFallback }

enum JustAudioSpikeReason {
  adoptedSpikeOnly,
  pinMissing,
  resolveUnproven,
  licenceUnverified,
  abiUnproven,
  spikeVerdictMissing,
  mergeDecisionMissing,
  exclusivePlaybackUnproven,
  eqAndroidOnly,
  identityNotLoaded,
  incognito,
  persistNotOptedIn,
  invalidEqProfile,
  invalidWaveform,
  invalidCacheKey,
  handoffUnsafe,
}

/// Proofs a later adoption round must supply. All default to unproven
/// and no pin candidate exists in the queue yet, so the default policy
/// can never select the spike engine.
class JustAudioAdoptionGate {
  const JustAudioAdoptionGate({
    this.pinnedVersion,
    this.resolveProven = false,
    this.licenceVerified = false,
    this.abiUniversalProven = false,
    this.spikeVerdictProven = false,
    this.mergeDecisionTaken = false,
    this.exclusivePlaybackProven = false,
  });

  /// Exact pin proven to resolve on Flutter 3.44.7 / Dart 3.12.2.
  /// Null (the queue state today) blocks adoption outright; a caret or
  /// range is not an exact pin and also blocks. The transitive copy in
  /// the lockfile is not a pin and proves nothing.
  final String? pinnedVersion;
  final bool resolveProven;
  final bool licenceVerified;

  /// The package (and any native code it drags in) proven not to break
  /// the universal 4-ABI APK.
  final bool abiUniversalProven;

  /// The spike proven on a real Android device: EQ audibly applied,
  /// waveform extracted from a real Echo track. Server-green is not
  /// device-green.
  final bool spikeVerdictProven;

  /// The merge decision the queue demands before a second engine may
  /// exist beside media_kit at all.
  final bool mergeDecisionTaken;

  /// Proven that the two engines can never play at once: media_kit is
  /// paused or stopped before the spike engine opens, and vice versa.
  final bool exclusivePlaybackProven;

  bool get _pinIsExact {
    final pin = pinnedVersion;
    if (pin == null) return false;
    return RegExp(r'^\d+\.\d+\.\d+(\+\d+)?$').hasMatch(pin);
  }

  /// First unmet proof, in the order a later round must supply them,
  /// or null when adoption may proceed to the runtime checks.
  JustAudioSpikeReason? get blocker {
    if (!_pinIsExact) return JustAudioSpikeReason.pinMissing;
    if (!resolveProven) return JustAudioSpikeReason.resolveUnproven;
    if (!licenceVerified) return JustAudioSpikeReason.licenceUnverified;
    if (!abiUniversalProven) return JustAudioSpikeReason.abiUnproven;
    if (!spikeVerdictProven) {
      return JustAudioSpikeReason.spikeVerdictMissing;
    }
    if (!mergeDecisionTaken) {
      return JustAudioSpikeReason.mergeDecisionMissing;
    }
    if (!exclusivePlaybackProven) {
      return JustAudioSpikeReason.exclusivePlaybackUnproven;
    }
    return null;
  }
}

/// One equalizer band: centre frequency and gain.
class EqBand {
  const EqBand({required this.frequencyHz, required this.gainMillibels});

  final int frequencyHz;
  final int gainMillibels;
}

/// A validated equalizer profile. Constructed only whole: any illegal
/// band rejects the profile instead of being clamped into shape.
class EqProfile {
  const EqProfile._(this.bands);

  final List<EqBand> bands;

  bool get isFlat => bands.every((band) => band.gainMillibels == 0);

  int get totalBoostMillibels => bands
      .where((band) => band.gainMillibels > 0)
      .fold(0, (sum, band) => sum + band.gainMillibels);

  static EqProfile? tryCreate(List<EqBand> bands) {
    if (bands.length < eqMinBands || bands.length > eqMaxBands) {
      return null;
    }
    var previousHz = 0;
    var totalBoost = 0;
    for (final band in bands) {
      if (band.frequencyHz < eqMinFrequencyHz ||
          band.frequencyHz > eqMaxFrequencyHz) {
        return null;
      }
      // Centres must strictly rise; equal or falling centres cannot be
      // mapped onto the platform equalizer in order.
      if (band.frequencyHz <= previousHz) return null;
      previousHz = band.frequencyHz;
      if (band.gainMillibels.abs() > eqMaxGainMillibels) return null;
      if (band.gainMillibels > 0) totalBoost += band.gainMillibels;
    }
    if (totalBoost > eqMaxTotalBoostMillibels) return null;
    return EqProfile._(List.unmodifiable(bands));
  }
}

/// A validated waveform: one peak amplitude per bucket, each in
/// `0.0..1.0`, over a bounded track duration.
class WaveformData {
  const WaveformData._(this.amplitudes, this.duration);

  final List<double> amplitudes;
  final Duration duration;

  double get peak =>
      amplitudes.fold(0.0, (best, value) => value > best ? value : best);

  bool get isSilent => peak == 0.0;

  static WaveformData? tryCreate({
    required List<double> amplitudes,
    required Duration duration,
  }) {
    if (amplitudes.length < waveformMinBuckets ||
        amplitudes.length > waveformMaxBuckets) {
      return null;
    }
    if (duration <= Duration.zero || duration > waveformMaxDuration) {
      return null;
    }
    for (final value in amplitudes) {
      // NaN fails both comparisons below, so reject non-finite first:
      // a corrupt sample must not render as silence or full scale.
      if (!value.isFinite || value < 0.0 || value > 1.0) return null;
    }
    return WaveformData._(List.unmodifiable(amplitudes), duration);
  }

  /// Deterministic max-pool downsample to [targetBuckets]. Peaks are
  /// kept, never averaged away, so a quiet verse beside a loud chorus
  /// still draws honestly. Returns null for an illegal target instead
  /// of silently returning a different shape.
  List<double>? downsample(int targetBuckets) {
    if (targetBuckets < waveformMinBuckets ||
        targetBuckets > amplitudes.length) {
      return null;
    }
    if (targetBuckets == amplitudes.length) return amplitudes;
    final result = <double>[];
    for (var bucket = 0; bucket < targetBuckets; bucket++) {
      final start = bucket * amplitudes.length ~/ targetBuckets;
      final end = (bucket + 1) * amplitudes.length ~/ targetBuckets;
      var best = 0.0;
      for (var i = start; i < end; i++) {
        if (amplitudes[i] > best) best = amplitudes[i];
      }
      result.add(best);
    }
    return List.unmodifiable(result);
  }
}

/// A waveform cache key must be an opaque lowercase hex hash. Titles,
/// artist names, and stream URLs are never acceptable keys: they would
/// persist listening history in a filename.
bool isValidWaveformCacheKey(String? key) {
  if (key == null) return false;
  return RegExp(r'^[0-9a-f]{32,64}$').hasMatch(key);
}

enum MediaKitPlaybackState { playing, paused, stopped, unknown }

/// The state of the production engine at the moment the spike engine
/// would open the same track for equalized playback.
class PlaybackHandoff {
  const PlaybackHandoff({
    required this.mediaKitState,
    required this.sameTrack,
    required this.positionDeltaMs,
  });

  final MediaKitPlaybackState mediaKitState;

  /// The spike engine opens the track media_kit was playing, proven by
  /// opaque track identity — never by comparing titles or URLs here.
  final bool sameTrack;

  /// Signed drift between the two engines' positions.
  final int positionDeltaMs;

  bool get isSafe =>
      (mediaKitState == MediaKitPlaybackState.paused ||
          mediaKitState == MediaKitPlaybackState.stopped) &&
      sameTrack &&
      positionDeltaMs.abs() <= handoffMaxPositionDeltaMs;
}

class JustAudioSpikeDecision {
  const JustAudioSpikeDecision(this.route, this.reason);

  final JustAudioSpikeRoute route;
  final JustAudioSpikeReason reason;

  bool get usesSpikeEngine => route != JustAudioSpikeRoute.mediaKitFallback;
}

/// Decide whether the spike engine may be used for one feature.
///
/// Order is deliberate: adoption proofs first, then platform truth
/// (the platform equalizer is Android-only; elsewhere EQ stays a
/// media_kit no-op rather than a fake slider), then persistence
/// privacy for waveforms, then input validity, then handoff safety.
/// Every rejection falls back to media_kit, which is always able to
/// play the track without EQ or a waveform.
JustAudioSpikeDecision decideJustAudioSpike({
  required JustAudioAdoptionGate gate,
  required JustAudioSpikeFeature feature,
  required JustAudioSpikePlatform platform,
  bool identityLoaded = false,
  bool incognito = false,
  bool persistOptedIn = false,
  bool persistRequested = false,
  EqProfile? eqProfile,
  WaveformData? waveform,
  String? waveformCacheKey,
  PlaybackHandoff? handoff,
}) {
  JustAudioSpikeDecision fallback(JustAudioSpikeReason reason) =>
      JustAudioSpikeDecision(JustAudioSpikeRoute.mediaKitFallback, reason);

  final blocker = gate.blocker;
  if (blocker != null) return fallback(blocker);

  if (feature == JustAudioSpikeFeature.equalizer) {
    if (platform != JustAudioSpikePlatform.android) {
      return fallback(JustAudioSpikeReason.eqAndroidOnly);
    }
    if (eqProfile == null) {
      return fallback(JustAudioSpikeReason.invalidEqProfile);
    }
    if (handoff == null || !handoff.isSafe) {
      return fallback(JustAudioSpikeReason.handoffUnsafe);
    }
    return const JustAudioSpikeDecision(
      JustAudioSpikeRoute.spikeEqualizer,
      JustAudioSpikeReason.adoptedSpikeOnly,
    );
  }

  // Waveform extraction itself is ephemeral; only persisting it can
  // leak listening history, so privacy gates persistence, not drawing.
  if (persistRequested) {
    if (!identityLoaded) {
      return fallback(JustAudioSpikeReason.identityNotLoaded);
    }
    if (incognito) return fallback(JustAudioSpikeReason.incognito);
    if (!persistOptedIn) {
      return fallback(JustAudioSpikeReason.persistNotOptedIn);
    }
    if (!isValidWaveformCacheKey(waveformCacheKey)) {
      return fallback(JustAudioSpikeReason.invalidCacheKey);
    }
  }
  if (waveform == null) {
    return fallback(JustAudioSpikeReason.invalidWaveform);
  }
  return const JustAudioSpikeDecision(
    JustAudioSpikeRoute.spikeWaveform,
    JustAudioSpikeReason.adoptedSpikeOnly,
  );
}
