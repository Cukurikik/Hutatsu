/// TV display/audio capability model + playback plan (Audit Skills C8).
///
/// Pure Dart seam. The native side (Leanback / Watch Next / display
/// mode switching / audio passthrough) is NOT implemented yet: this
/// file defines what the app may *decide* once a native probe reports
/// facts, and it fails closed on every unknown. An unreported
/// capability is never treated as present: no refresh-rate switch is
/// planned, HDR is not claimed, and audio decodes locally instead of
/// passing through. Nothing here talks to a platform channel; see
/// `tv_native_contract.dart` for the wire contract and its honest
/// fallback when no native handler answers.
library;

/// HDR formats a display may report. [unknown] is the absence of a
/// report, never a format to request.
enum TvHdrFormat { unknown, sdr, hdr10, hdr10Plus, dolbyVision, hlg }

/// Compressed audio codecs a receiver may accept as passthrough.
enum TvAudioCodec { unknown, pcm, ac3, eac3, dts, dtsHd, trueHd }

/// Facts reported by the native probe. Every field is nullable /
/// empty when unreported, and consumers must treat that as "not
/// available", never as "probably fine".
class TvCapabilities {
  const TvCapabilities({
    this.isTv,
    this.refreshRatesHz = const [],
    this.hdrFormats = const {},
    this.passthroughCodecs = const {},
    this.watchNextSupported,
    this.launcherChannelSupported,
  });

  /// The all-unknown value: what a missing/failed probe yields.
  static const TvCapabilities unknown = TvCapabilities();

  /// True only when the native side positively reports a TV form
  /// factor (Leanback). Null = unreported.
  final bool? isTv;

  /// Display refresh rates in Hz, sanitised (sorted, deduped,
  /// plausible range only). Empty = unreported.
  final List<double> refreshRatesHz;

  /// HDR formats the display positively reports. Empty = unreported
  /// (which includes "SDR only" only when [TvHdrFormat.sdr] is in
  /// the set; an empty set claims nothing either way).
  final Set<TvHdrFormat> hdrFormats;

  /// Codecs the audio sink positively accepts as passthrough.
  /// Empty = unreported, so nothing passes through.
  final Set<TvAudioCodec> passthroughCodecs;

  /// True only when the launcher positively supports a Watch Next
  /// channel. Null = unreported, so nothing is published.
  final bool? watchNextSupported;

  /// True only when the launcher positively supports an app
  /// preview channel on the home screen. Null = unreported, so
  /// no channel is published (Audit Skills A4).
  final bool? launcherChannelSupported;

  bool get isKnownTv => isTv == true;

  /// Defensive parse of the native probe map. Wrong types, absurd
  /// values and unknown enum names are dropped, never guessed.
  factory TvCapabilities.fromNativeMap(Object? raw) {
    if (raw is! Map) return unknown;
    bool? asBool(Object? v) => v is bool ? v : null;
    final rates = <double>{};
    final rawRates = raw['refreshRatesHz'];
    if (rawRates is List) {
      for (final v in rawRates.take(32)) {
        if (v is num) {
          final hz = v.toDouble();
          // Plausible display rates only; NaN/infinity fail both
          // comparisons and drop out.
          if (hz >= 1 && hz <= 480) rates.add(hz);
        }
      }
    }
    Set<T> parseEnum<T extends Enum>(Object? v, List<T> values) {
      final out = <T>{};
      if (v is List) {
        for (final name in v.take(16)) {
          if (name is String) {
            for (final value in values) {
              if (value.name == name) out.add(value);
            }
          }
        }
      }
      return out;
    }

    final hdr = parseEnum(raw['hdrFormats'], TvHdrFormat.values)
      ..remove(TvHdrFormat.unknown);
    final codecs = parseEnum(raw['passthroughCodecs'], TvAudioCodec.values)
      ..remove(TvAudioCodec.unknown)
      ..remove(TvAudioCodec.pcm);
    return TvCapabilities(
      isTv: asBool(raw['isTv']),
      refreshRatesHz: rates.toList()..sort(),
      hdrFormats: hdr,
      passthroughCodecs: codecs,
      watchNextSupported: asBool(raw['watchNextSupported']),
      launcherChannelSupported: asBool(raw['launcherChannelSupported']),
    );
  }
}

/// Per-profile user choices that gate the plan. Defaults are the
/// safe ones: nothing switches, passes through or publishes until
/// the profile opts in (see `tv_playback_prefs.dart`).
class TvPlaybackChoices {
  const TvPlaybackChoices({
    this.matchFrameRate = false,
    this.preferHdr = false,
    this.audioPassthrough = false,
    this.watchNextOptIn = false,
    this.launcherChannelOptIn = false,
  });

  static const TvPlaybackChoices safeDefaults = TvPlaybackChoices();

  /// Allow switching the display to a 24p-family rate for film
  /// content. Off by default: a mode switch can black-screen some
  /// TVs, so it is an explicit opt-in.
  final bool matchFrameRate;

  /// Prefer the HDR rendition when the display positively reports
  /// the content's HDR format.
  final bool preferHdr;

  /// Allow compressed-audio passthrough to the receiver.
  final bool audioPassthrough;

  /// Allow publishing continue-watching entries to the launcher's
  /// Watch Next row. Off by default: the home screen is shared.
  final bool watchNextOptIn;

  /// Allow publishing the app's own preview channel on the
  /// launcher home screen. Separate from [watchNextOptIn]:
  /// agreeing to one shared surface is not agreeing to the
  /// other. Off by default.
  final bool launcherChannelOptIn;
}

enum TvHdrDecision {
  /// Content HDR format is positively supported and preferred.
  useHdr,

  /// Play the SDR rendition / tone-map; no HDR claim is made.
  useSdr,

  /// Capability or content format unknown: claim nothing, let the
  /// player pick its default rendition.
  unknownNoClaim,
}

enum TvAudioDecision {
  /// Codec is positively accepted by the sink and opted in.
  passthrough,

  /// Decode locally to PCM (always safe).
  decodePcm,
}

/// What the player may do for one title. Every field is a decision
/// already gated by capability *and* user choice; [reasons] records
/// why, for honest UI copy and tests.
class TvPlaybackPlan {
  const TvPlaybackPlan({
    required this.targetRefreshHz,
    required this.hdr,
    required this.audio,
    required this.reasons,
  });

  /// Display rate to request, or null to leave the display alone.
  final double? targetRefreshHz;
  final TvHdrDecision hdr;
  final TvAudioDecision audio;
  final List<String> reasons;
}

/// Picks the lowest reported rate that is the content rate or an
/// integer multiple of it (24 -> 24/48/72/96/120, 23.976 -> 23.976/
/// 47.952/119.88). Returns null when nothing matches closely: a
/// near miss like 25 Hz for 24p content is not a match, and forcing
/// it would judder worse than leaving 60 Hz alone.
double? matchRefreshRate(double contentFps, List<double> ratesHz) {
  if (!(contentFps > 0) || contentFps > 240) return null;
  double? best;
  var bestDiff = double.infinity;
  for (final rate in ratesHz) {
    if (!(rate > 0)) continue;
    final ratio = rate / contentFps;
    final multiple = ratio.round();
    if (multiple < 1 || multiple > 6) continue;
    // Tolerance in Hz at the display rate: 23.976 content on a
    // 24.000 display (0.024 Hz off) is the standard pairing and
    // must match; 24 on 25 (1 Hz off) must not. Among matches the
    // closest rate wins (24 content prefers a true 24 display
    // over 23.976), then the lowest multiple (48 over 120).
    final diff = (rate - contentFps * multiple).abs();
    if (diff <= 0.03 * multiple &&
        (diff < bestDiff ||
            (diff == bestDiff && (best == null || rate < best)))) {
      best = rate;
      bestDiff = diff;
    }
  }
  return best;
}

/// Builds the plan for one title. Fail-closed throughout: unknown
/// capability, unknown content facts or a missing opt-in all land
/// on the no-switch / no-claim / decode-locally side.
TvPlaybackPlan planTvPlayback({
  required TvCapabilities capabilities,
  required TvPlaybackChoices choices,
  double? contentFps,
  TvHdrFormat contentHdr = TvHdrFormat.unknown,
  TvAudioCodec contentAudio = TvAudioCodec.unknown,
}) {
  final reasons = <String>[];

  double? targetHz;
  if (!capabilities.isKnownTv) {
    reasons.add('not-known-tv');
  } else if (!choices.matchFrameRate) {
    reasons.add('frame-rate-match-opted-out');
  } else if (contentFps == null) {
    reasons.add('content-fps-unknown');
  } else if (capabilities.refreshRatesHz.isEmpty) {
    reasons.add('refresh-rates-unreported');
  } else {
    targetHz = matchRefreshRate(contentFps, capabilities.refreshRatesHz);
    reasons.add(targetHz == null ? 'no-matching-rate' : 'rate-matched');
  }

  final TvHdrDecision hdr;
  if (contentHdr == TvHdrFormat.unknown) {
    hdr = TvHdrDecision.unknownNoClaim;
    reasons.add('content-hdr-unknown');
  } else if (contentHdr == TvHdrFormat.sdr) {
    hdr = TvHdrDecision.useSdr;
    reasons.add('content-sdr');
  } else if (!choices.preferHdr) {
    hdr = TvHdrDecision.useSdr;
    reasons.add('hdr-opted-out');
  } else if (capabilities.hdrFormats.isEmpty) {
    hdr = TvHdrDecision.unknownNoClaim;
    reasons.add('display-hdr-unreported');
  } else if (capabilities.hdrFormats.contains(contentHdr)) {
    hdr = TvHdrDecision.useHdr;
    reasons.add('hdr-supported');
  } else {
    hdr = TvHdrDecision.useSdr;
    reasons.add('hdr-format-unsupported');
  }

  final TvAudioDecision audio;
  if (contentAudio == TvAudioCodec.unknown ||
      contentAudio == TvAudioCodec.pcm) {
    audio = TvAudioDecision.decodePcm;
    reasons.add('audio-decode-default');
  } else if (!choices.audioPassthrough) {
    audio = TvAudioDecision.decodePcm;
    reasons.add('passthrough-opted-out');
  } else if (capabilities.passthroughCodecs.contains(contentAudio)) {
    audio = TvAudioDecision.passthrough;
    reasons.add('passthrough-supported');
  } else {
    audio = TvAudioDecision.decodePcm;
    reasons.add('passthrough-unreported');
  }

  return TvPlaybackPlan(
    targetRefreshHz: targetHz,
    hdr: hdr,
    audio: audio,
    reasons: List.unmodifiable(reasons),
  );
}
