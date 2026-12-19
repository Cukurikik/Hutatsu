import 'playback_prefs.dart';

/// Named mpv quality presets (Audit Skills B20): one tap bundles the knobs
/// that already exist scattered across the player — Anime4K shader style/tier
/// ([ShaderPresets] in the player feature), deband + scaler render tuning
/// (see [mpvScalerOptions]) and the buffer size/length presets — into three
/// honest profiles:
///
///  * [MpvQualityPreset.hemat] — battery/data saver: no shader, no deband,
///    bilinear scaling, small buffers.
///  * [MpvQualityPreset.anime] — balanced anime: Anime4K Sharpen on the mid
///    GPU tier, deband on, default buffers.
///  * [MpvQualityPreset.maks] — maximum: Anime4K Sharpen on the high GPU
///    tier, stronger deband, spline36/mitchell scaling, large buffers.
///
/// No preset selected (the default) is the legacy behaviour, byte-identical:
/// the app-wide shader/buffer prefs drive playback exactly as before. A
/// preset is stored per viewer profile (owner + profile identity) and only
/// overrides playback for that profile; it never rewrites the app-wide
/// shader/buffer prefs, so one profile's Maks cannot leak into another
/// profile's playback.
///
/// Applying a preset is a transaction: render properties are set, the choice
/// is persisted, then the shader chain is refreshed. Any failure rolls back
/// to the exact previous snapshot (preset or legacy values) instead of
/// leaving a half-applied mix.
enum MpvQualityPreset { hemat, anime, maks }

extension MpvQualityPresetId on MpvQualityPreset {
  String get id => switch (this) {
    MpvQualityPreset.hemat => 'hemat',
    MpvQualityPreset.anime => 'anime',
    MpvQualityPreset.maks => 'maks',
  };

  /// True when the preset needs the downloaded Anime4K shader files.
  bool get needsShaders => this != MpvQualityPreset.hemat;
}

/// Parses a stored preset id. Unknown/absent values are legacy (null), never
/// a guessed preset.
MpvQualityPreset? mpvQualityPresetFromId(Object? stored) => switch (stored) {
  'hemat' => MpvQualityPreset.hemat,
  'anime' => MpvQualityPreset.anime,
  'maks' => MpvQualityPreset.maks,
  _ => null,
};

/// The full knob bundle one preset (or one legacy snapshot) applies.
class MpvQualityBundle {
  const MpvQualityBundle({
    required this.shaderStyle,
    required this.shaderTier,
    required this.bufferSize,
    required this.bufferLength,
    required this.renderProperties,
  });

  /// Anime4K style id: 'off' | 'a' | 'b' | 'c'.
  final String shaderStyle;

  /// Anime4K GPU tier: 'mid' | 'high'.
  final String shaderTier;

  /// Buffer size preset id understood by [PlaybackPrefs.bufferMaxBytesFor].
  final String bufferSize;

  /// Buffer length preset id understood by [PlaybackPrefs.bufferSecsFor].
  final String bufferLength;

  /// mpv render properties, applied verbatim via `setProperty`. Every bundle
  /// carries the same key set so rollback is symmetric: no key a preset sets
  /// is left behind when rolling back.
  final Map<String, String> renderProperties;

  Map<String, String> toMap() => {
    'shaderStyle': shaderStyle,
    'shaderTier': shaderTier,
    'bufferSize': bufferSize,
    'bufferLength': bufferLength,
    for (final e in renderProperties.entries) 'prop:${e.key}': e.value,
  };

  /// Defensive parse of a persisted snapshot. Anything malformed returns
  /// null so callers fall back to legacy instead of applying garbage.
  static MpvQualityBundle? fromMap(Object? stored) {
    if (stored is! Map) return null;
    String? field(String key) {
      final v = stored[key];
      return v is String && v.isNotEmpty ? v : null;
    }

    final style = field('shaderStyle');
    final tier = field('shaderTier');
    final size = field('bufferSize');
    final length = field('bufferLength');
    if (style == null || tier == null || size == null || length == null) {
      return null;
    }
    if (!const {'off', 'a', 'b', 'c'}.contains(style)) return null;
    if (!const {'mid', 'high'}.contains(tier)) return null;
    if (!PlaybackPrefs.bufferPresets.contains(size)) return null;
    if (!PlaybackPrefs.bufferPresets.contains(length)) return null;
    final props = <String, String>{};
    for (final key in kMpvQualityRenderKeys) {
      final v = field('prop:$key');
      if (v == null) return null;
      props[key] = v;
    }
    return MpvQualityBundle(
      shaderStyle: style,
      shaderTier: tier,
      bufferSize: size,
      bufferLength: length,
      renderProperties: Map.unmodifiable(props),
    );
  }
}

/// Render property keys every bundle must carry (symmetric rollback).
const List<String> kMpvQualityRenderKeys = [
  'deband',
  'deband-iterations',
  'deband-threshold',
  'scale',
  'cscale',
  'dscale',
  'interpolation',
];

Map<String, String> _render({
  required bool deband,
  required int debandIterations,
  required int debandThreshold,
  required Map<String, String> scalers,
}) => Map.unmodifiable({
  'deband': deband ? 'yes' : 'no',
  'deband-iterations': '$debandIterations',
  'deband-threshold': '$debandThreshold',
  ...scalers,
  // Frame interpolation stays off in every preset: it needs display-sync
  // tuning per device and can judder; presets differ by shader/scaler/
  // deband/buffer, which are safe to bundle.
  'interpolation': 'no',
});

/// The bundle for [preset]. Pure so the exact mpv values are unit-testable.
MpvQualityBundle mpvQualityBundleFor(MpvQualityPreset preset) =>
    switch (preset) {
      MpvQualityPreset.hemat => MpvQualityBundle(
        shaderStyle: 'off',
        shaderTier: 'mid',
        bufferSize: 'low',
        bufferLength: 'low',
        renderProperties: _render(
          deband: false,
          debandIterations: 1,
          debandThreshold: 48,
          scalers: const {
            'scale': 'bilinear',
            'cscale': 'bilinear',
            'dscale': 'bilinear',
          },
        ),
      ),
      MpvQualityPreset.anime => MpvQualityBundle(
        shaderStyle: 'a',
        shaderTier: 'mid',
        bufferSize: 'default',
        bufferLength: 'default',
        renderProperties: _render(
          deband: true,
          debandIterations: 2,
          debandThreshold: 48,
          // Mid tier keeps the existing fast scalers; the shader upscales.
          scalers: mpvScalerOptions(enhancementEnabled: true, highQuality: false),
        ),
      ),
      MpvQualityPreset.maks => MpvQualityBundle(
        shaderStyle: 'a',
        shaderTier: 'high',
        bufferSize: 'high',
        bufferLength: 'high',
        renderProperties: _render(
          deband: true,
          debandIterations: 4,
          debandThreshold: 64,
          scalers: mpvScalerOptions(enhancementEnabled: true, highQuality: true),
        ),
      ),
    };

/// The bundle the legacy app-wide prefs would apply right now — the rollback
/// target when no preset was selected before. Mirrors the existing
/// `applyRenderQuality` behaviour (deband 2/48 while a shader style is on).
MpvQualityBundle legacyMpvQualityBundle({
  required String shaderStyle,
  required String shaderTier,
  required String bufferSize,
  required String bufferLength,
}) {
  final on = shaderStyle != 'off';
  return MpvQualityBundle(
    shaderStyle: shaderStyle,
    shaderTier: shaderTier,
    bufferSize: bufferSize,
    bufferLength: bufferLength,
    renderProperties: _render(
      deband: on,
      debandIterations: 2,
      debandThreshold: 48,
      scalers: mpvScalerOptions(
        enhancementEnabled: on,
        highQuality: shaderTier == 'high',
      ),
    ),
  );
}

/// Why a preset change was refused. Fail-closed: any doubt blocks the change
/// and nothing is applied or persisted.
enum MpvPresetGate {
  allowed,

  /// Viewer identity not loaded for the current account yet — persisting
  /// under a guessed identity could write into another account's profile.
  identityNotLoaded,

  /// Incognito is on: preset changes are not recorded.
  incognito,

  /// Kids profile: only Hemat may be selected. Anime/Maks pull the shader
  /// download and heavy GPU work, which a Kids profile must not trigger.
  kidsRestricted,
}

MpvPresetGate evaluateMpvPresetGate({
  required MpvQualityPreset? preset,
  required bool identityLoaded,
  required bool isKids,
  required bool incognito,
}) {
  if (!identityLoaded) return MpvPresetGate.identityNotLoaded;
  if (incognito) return MpvPresetGate.incognito;
  if (isKids && preset != null && preset != MpvQualityPreset.hemat) {
    return MpvPresetGate.kidsRestricted;
  }
  return MpvPresetGate.allowed;
}

/// What playback should actually use for a stored preset under the current
/// profile context. A profile that became Kids after Maks was stored (or an
/// identity that is not loaded yet) must not run the heavy bundle:
/// Kids falls back to Hemat, unknown identity falls back to legacy (null).
MpvQualityPreset? effectiveMpvPreset({
  required MpvQualityPreset? stored,
  required bool identityLoaded,
  required bool isKids,
}) {
  if (stored == null || !identityLoaded) return null;
  if (isKids && stored != MpvQualityPreset.hemat) {
    return MpvQualityPreset.hemat;
  }
  return stored;
}

typedef MpvPropertySetter = Future<void> Function(String key, String value);

/// Persists [preset] (null = legacy/cleared) together with the [previous]
/// snapshot a later rollback returns to.
typedef MpvPresetPersister =
    Future<void> Function({
      required MpvQualityPreset? preset,
      required MpvQualityPreset? previousPreset,
      required MpvQualityBundle previous,
    });

class MpvPresetApplyResult {
  const MpvPresetApplyResult({
    required this.gate,
    required this.applied,
    required this.rolledBack,
  });

  final MpvPresetGate gate;
  final bool applied;

  /// True when applying failed partway and the previous snapshot was
  /// re-applied + re-persisted.
  final bool rolledBack;
}

/// Transactionally applies [preset] (null clears back to the legacy bundle
/// in [target]) over the [previous] snapshot.
///
/// Order: gate → render properties → persist → shader-chain refresh. The
/// shader refresh runs last because it reads the persisted choice; if any
/// step throws, the previous bundle's properties are re-applied, the
/// previous choice is re-persisted and the shader chain is refreshed again
/// (best-effort: a rollback step failing does not mask the original failure,
/// it just leaves [MpvPresetApplyResult.rolledBack] true with applied false).
Future<MpvPresetApplyResult> applyMpvQualityPreset({
  required MpvQualityPreset? preset,
  required MpvQualityBundle target,
  required MpvQualityPreset? previousPreset,
  required MpvQualityBundle previous,
  required MpvPresetGate gate,
  required MpvPropertySetter setProperty,
  required MpvPresetPersister persist,
  required Future<void> Function(MpvQualityBundle bundle) refreshShaderChain,
}) async {
  if (gate != MpvPresetGate.allowed) {
    return MpvPresetApplyResult(gate: gate, applied: false, rolledBack: false);
  }
  try {
    for (final entry in target.renderProperties.entries) {
      await setProperty(entry.key, entry.value);
    }
    await persist(
      preset: preset,
      previousPreset: previousPreset,
      previous: previous,
    );
    await refreshShaderChain(target);
    return const MpvPresetApplyResult(
      gate: MpvPresetGate.allowed,
      applied: true,
      rolledBack: false,
    );
  } catch (_) {
    // Roll back to the exact previous snapshot. Each step is best-effort so
    // one failing property cannot stop the rest of the restore.
    for (final entry in previous.renderProperties.entries) {
      try {
        await setProperty(entry.key, entry.value);
      } catch (_) {}
    }
    try {
      await persist(
        preset: previousPreset,
        previousPreset: preset,
        previous: target,
      );
    } catch (_) {}
    try {
      await refreshShaderChain(previous);
    } catch (_) {}
    return const MpvPresetApplyResult(
      gate: MpvPresetGate.allowed,
      applied: false,
      rolledBack: true,
    );
  }
}

/// Shader style playback will actually run for [identity]: the stored
/// preset's style when a preset is effective for this profile, otherwise
/// the legacy app-wide style. Renderer selection (gpu-next while a shader
/// is on) must use this, or a preset-only Anime/Maks profile would open on
/// the plain gpu renderer.
String effectiveMpvShaderStyle({
  required PlaybackPrefs prefs,
  required String? identity,
  required bool isKids,
}) {
  if (identity == null) return prefs.videoShaderStyle;
  final preset = effectiveMpvPreset(
    stored: mpvQualityPresetFromId(prefs.mpvQualityPresetIdFor(identity)),
    identityLoaded: true,
    isKids: isKids,
  );
  if (preset == null) return prefs.videoShaderStyle;
  return mpvQualityBundleFor(preset).shaderStyle;
}
