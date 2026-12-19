/// Closed Anime4K choice sets and their sanitizers.
///
/// The stored style/tier come back from Hive, so they are untrusted
/// input: a hostile or newer-build value must never reach mpv, the
/// renderer choice, or a cast. Anything that is not exactly a known
/// value falls back honestly — style to 'off' (no enhancement, the
/// stock renderer) and tier to 'mid' (the lighter GPU cost).
const Set<String> kShaderStyles = {'off', 'a', 'b', 'c'};
const Set<String> kShaderTiers = {'mid', 'high'};

String sanitizeShaderStyle(Object? raw) =>
    raw is String && kShaderStyles.contains(raw) ? raw : 'off';

String sanitizeShaderTier(Object? raw) =>
    raw is String && kShaderTiers.contains(raw) ? raw : 'mid';

/// True only for a known enhancement style. A hostile stored value
/// reads as off, so it cannot switch the renderer to gpu-next while
/// no shader chain actually applies.
bool shaderStyleEnabled(Object? raw) => sanitizeShaderStyle(raw) != 'off';
