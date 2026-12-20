import 'dart:io';

/// The family of hardware video decoder a platform exposes to mpv.
///
/// Every platform names its own video chip: Android `mediacodec`, Apple
/// `videotoolbox`, Windows `d3d11va`, Linux `vaapi`. mpv only accepts the name
/// its own build was compiled with.
enum DecoderPlatform { android, apple, windows, linux, other }

/// Decoder priority used only by the fully-native Android TV player.
///
/// [wireValue] is passed over the Flutter method channel and must stay aligned
/// with the matching constants in TvPlayerActivity. Keep the first two values
/// compatible with the old boolean setting: 0 was hardware-only and 1 enabled
/// hardware-first FFmpeg fallback.
enum TvDecoderMode {
  hardwareOnly(0),
  hardwareFirst(1),
  softwareFirst(2);

  const TvDecoderMode(this.wireValue);

  final int wireValue;

  static TvDecoderMode fromStorage(
    Object? stored, {
    required bool legacySoftwareDecoding,
  }) {
    final storedValue = switch (stored) {
      int value => value,
      num value when value == value.toInt() => value.toInt(),
      _ => null,
    };
    return switch (storedValue) {
      0 => hardwareOnly,
      1 => hardwareFirst,
      2 => softwareFirst,
      _ => legacySoftwareDecoding ? hardwareFirst : hardwareOnly,
    };
  }
}

DecoderPlatform get currentDecoderPlatform {
  if (Platform.isAndroid) return DecoderPlatform.android;
  if (Platform.isIOS || Platform.isMacOS) return DecoderPlatform.apple;
  if (Platform.isWindows) return DecoderPlatform.windows;
  if (Platform.isLinux) return DecoderPlatform.linux;
  return DecoderPlatform.other;
}

/// The mpv `hwdec` value for decoder [choice] on [platform].
///
/// This MUST branch per platform, and the failure it prevents is silent. mpv
/// ACCEPTS any string here — the name is only looked up later, when the decoder
/// is initialised. Handing an iPhone Android's name produced exactly this, read
/// off a real iOS build:
///
///     Unsupported hwdec: mediacodec-copy
///     Using software decoding.
///
/// No error, no exception, nothing the app could notice — just a phone quietly
/// decoding 4K on its CPU and stuttering on hardware that handles 4K easily.
/// With the right name the same build reports `hwdec-current =
/// videotoolbox-copy` instead of `no`.
///
/// Pure so every platform's mapping is testable from one machine.
String resolveHwdec({
  required String choice,
  required String videoOutput,
  required DecoderPlatform platform,
}) {
  // mediacodec_embed keeps the frame on the Android surface, which only works
  // with the non-copy mediacodec decoder — every other choice renders nothing
  // at all, so the renderer pick wins over the decoder pick. It is an
  // Android-only renderer, so the override is too.
  if (platform == DecoderPlatform.android &&
      videoOutput == 'mediacodec_embed') {
    return 'mediacodec';
  }
  switch (choice) {
    case 'sw':
      return 'no';
    case 'auto':
      return 'auto-safe';
    case 'direct':
      return switch (platform) {
        DecoderPlatform.android => 'mediacodec',
        DecoderPlatform.apple => 'videotoolbox',
        DecoderPlatform.windows => 'd3d11va',
        DecoderPlatform.linux => 'vaapi',
        DecoderPlatform.other => 'auto',
      };
    case 'copy':
    default:
      return switch (platform) {
        DecoderPlatform.android => 'mediacodec-copy',
        // `-copy` and not plain `videotoolbox`, measured rather than assumed:
        // plain videotoolbox needs mpv's GL interop, and where that interop is
        // unavailable mpv logs "Using software decoding" and silently drops to
        // the CPU — the very failure this mapping exists to prevent. The copy
        // variant needs no interop and logs "Trying hardware decoding". This
        // is the default mode, so it takes the path that always decodes in
        // hardware; 'direct' below is the no-readback option.
        DecoderPlatform.apple => 'videotoolbox-copy',
        DecoderPlatform.windows => 'd3d11va-copy',
        DecoderPlatform.linux => 'vaapi-copy',
        DecoderPlatform.other => 'auto-copy',
      };
  }
}

/// Persistent, app-wide playback preferences (default quality, sub/dub
/// category, autoplay, speed, seek step, keep-screen-on, auto-resume). Backed
/// by a tiny untyped Hive box read anywhere via `sl<PlaybackPrefs>()`. Values
/// are read with defaults so a fresh install behaves sensibly; numbers are
/// coerced defensively since Hive may round-trip them as `int`/`double`/`num`.
enum PosterCardLayout { portrait, wide }

enum PosterCardSize { small, standard, large }

enum PosterTitlePlacement { adaptive, inside, below }

enum PosterTitleStyle { text, artwork }

/// How the built-in mobile player opens an episode:
/// [PlayerPresentation.watchPage] is the portrait page (video on top, episode
/// info below); [PlayerPresentation.fullscreen] is the fullscreen player, in
/// whichever orientation the lock holds. TV always opens fullscreen and
/// never reads the preference.
enum PlayerPresentation { watchPage, fullscreen }

/// One-time default-engine migration target (wired in injector after
/// [PlaybackPrefs.init]). Returns [PlaybackPrefs.androidPlayerId] when the
/// stored choice is absent (fresh install) or the old Built-in default (empty
/// string); a real external package is left alone. Null means keep the box.
