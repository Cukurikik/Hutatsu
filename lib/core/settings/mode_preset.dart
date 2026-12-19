import '../playback/playback_prefs.dart';

/// UX1 mode presets (Sinema / Hemat / Anak / TV) shown at the top of
/// Settings, unified with Settings search.
///
/// A preset is only a bundle of EXISTING [PlaybackPrefs] seams — no
/// new storage, no new player behaviour. Applying one writes the
/// same keys the individual Playback rows write, so every row stays
/// the source of truth afterwards and a hand-tuned value simply
/// stops matching any preset ([currentModePreset] returns null).
///
/// Fail-closed gates, re-read at apply time by the caller:
/// * identity not loaded yet — nothing is written;
/// * incognito — nothing is persisted (a preset is a persistent
///   device setting, so incognito blocks instead of leaking it);
/// * a Kids actor may apply only the Anak preset; Sinema/Hemat/TV
///   are adult-admin choices and are blocked for Kids.
enum ModePreset { cinema, saver, kids, tv }

class ModePresetValues {
  const ModePresetValues({
    required this.quality,
    required this.autoplayNext,
    required this.autoplayTrailer,
    required this.trailerHd,
    required this.seekSeconds,
    required this.tvSeekSeconds,
    required this.seekButtons,
  });
  final String quality;
  final bool autoplayNext;
  final bool autoplayTrailer;
  final bool trailerHd;
  final int seekSeconds;
  final int tvSeekSeconds;
  final bool seekButtons;
}

const modePresetValues = <ModePreset, ModePresetValues>{
  ModePreset.cinema: ModePresetValues(
    quality: 'highest',
    autoplayNext: true,
    autoplayTrailer: true,
    trailerHd: true,
    seekSeconds: 10,
    tvSeekSeconds: 10,
    seekButtons: true,
  ),
  ModePreset.saver: ModePresetValues(
    quality: '480p',
    autoplayNext: false,
    autoplayTrailer: false,
    trailerHd: false,
    seekSeconds: 10,
    tvSeekSeconds: 10,
    seekButtons: true,
  ),
  ModePreset.kids: ModePresetValues(
    quality: '720p',
    autoplayNext: false,
    autoplayTrailer: false,
    trailerHd: false,
    seekSeconds: 10,
    tvSeekSeconds: 10,
    seekButtons: true,
  ),
  ModePreset.tv: ModePresetValues(
    quality: 'auto',
    autoplayNext: true,
    autoplayTrailer: false,
    trailerHd: false,
    seekSeconds: 10,
    tvSeekSeconds: 30,
    seekButtons: true,
  ),
};

enum ModePresetBlock { identityNotLoaded, incognito, kidsActor }

ModePresetBlock? modePresetBlock(
  ModePreset preset, {
  required bool identityLoaded,
  required bool actorIsKids,
  required bool incognito,
}) {
  if (!identityLoaded) return ModePresetBlock.identityNotLoaded;
  if (incognito) return ModePresetBlock.incognito;
  if (actorIsKids && preset != ModePreset.kids) {
    return ModePresetBlock.kidsActor;
  }
  return null;
}

/// Applies [preset] through the existing prefs seams. Returns the
/// block when gated (zero writes), null on success.
Future<ModePresetBlock?> applyModePreset(
  ModePreset preset,
  PlaybackPrefs prefs, {
  required bool identityLoaded,
  required bool actorIsKids,
  required bool incognito,
}) async {
  final block = modePresetBlock(
    preset,
    identityLoaded: identityLoaded,
    actorIsKids: actorIsKids,
    incognito: incognito,
  );
  if (block != null) return block;
  final v = modePresetValues[preset]!;
  await prefs.setDefaultQuality(v.quality);
  await prefs.setAutoplayNext(v.autoplayNext);
  await prefs.setAutoplayTrailer(v.autoplayTrailer);
  await prefs.setTrailerHd(v.trailerHd);
  await prefs.setSeekSeconds(v.seekSeconds);
  await prefs.setTvSeekSeconds(v.tvSeekSeconds);
  await prefs.setSeekButtons(v.seekButtons);
  return null;
}

/// The preset the current prefs exactly match, or null for a custom
/// hand-tuned combination.
ModePreset? currentModePreset(PlaybackPrefs prefs) {
  for (final entry in modePresetValues.entries) {
    final v = entry.value;
    if (prefs.defaultQuality == v.quality &&
        prefs.autoplayNext == v.autoplayNext &&
        prefs.autoplayTrailer == v.autoplayTrailer &&
        prefs.trailerHd == v.trailerHd &&
        prefs.seekSeconds == v.seekSeconds &&
        prefs.tvSeekSeconds == v.tvSeekSeconds &&
        prefs.seekButtons == v.seekButtons) {
      return entry.key;
    }
  }
  return null;
}
