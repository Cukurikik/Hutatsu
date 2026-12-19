/// Declarative synced-lyrics plugin entries for Echo.
///
/// This branch does not yet contain the plugin foundation or the
/// declarative execution seam, so this module is deliberately a
/// pure, self-contained layer: it defines the data contract a
/// metadata-kind lyrics plugin may hand the host, validates it
/// fail-closed, and resolves plugin lyrics against the built-in
/// lyrics with honest priority. No third-party code is run, no
/// network is touched, and no credential or free-form URL may
/// cross this boundary. When the foundation/seam merge lands,
/// the seam only has to pass verified declarative entries here.
///
/// Synced lyrics only: plain (untimed) text is rejected rather
/// than presented as synced, timestamps must be monotonic, and
/// a candidate whose declared duration disagrees with the track
/// by more than two seconds is treated as a different recording
/// and refused.
library;

const int echoLyricsMaxRawChars = 40000;
const int echoLyricsMaxLines = 500;
const int echoLyricsMaxLineChars = 500;
const int echoLyricsMaxTextChars = 20000;
const int echoLyricsMaxStartMs = 12 * 60 * 60 * 1000;
const int echoLyricsDurationToleranceMs = 2000;
const int echoLyricsMaxCandidates = 32;
const int echoLyricsBuiltinPriority = 0;

final RegExp _pluginIdPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$');
final RegExp _languagePattern =
    RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$');
final RegExp _stampPattern =
    RegExp(r'^\[(\d{1,3}):([0-5]\d)(?:\.(\d{2,3}))?\](.*)$');
final RegExp _urlPattern = RegExp(
  r'(://|\bwww\.|\b(https?|ftp|file|javascript|data):)',
  caseSensitive: false,
);
final RegExp _credentialPattern = RegExp(
  r'(password|passwd|secret|token|api[_-]?key|access[_-]?key|'
  r'authorization|bearer|cookie|credential)\s*[:=]',
  caseSensitive: false,
);

const Set<String> _entryFields = {
  'pluginId',
  'kind',
  'hook',
  'runtime',
  'priority',
  'language',
  'explicit',
  'declaredDurationMs',
  'lrc',
};

/// Profile/privacy gate snapshot, re-checked on every resolve.
class EchoLyricsGateContext {
  const EchoLyricsGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.adultContentEnabled,
  });

  /// False while the active profile identity has not loaded;
  /// lyrics stay blocked until it has (fail-closed).
  final bool identityLoaded;
  final bool isKids;
  final bool incognito;

  /// The profile's 18+ toggle.
  final bool adultContentEnabled;
}

enum EchoLyricsBlockReason {
  identityNotLoaded,
  kidsProfile,
  incognito,
  explicitTrack,
}

class EchoSyncedLyricLine {
  const EchoSyncedLyricLine({required this.startMs, required this.text});

  final int startMs;
  final String text;
}

/// A validated lyrics candidate, from a plugin entry or built in.
class EchoLyricsCandidate {
  EchoLyricsCandidate._({
    required this.pluginId,
    required this.priority,
    required this.languageTag,
    required this.isExplicit,
    required this.isBuiltin,
    required this.declaredDurationMs,
    required List<EchoSyncedLyricLine> lines,
  }) : lines = List.unmodifiable(lines);

  final String pluginId;
  final int priority;

  /// BCP 47 tag; null only for built-in lyrics of unknown language.
  final String? languageTag;
  final bool isExplicit;
  final bool isBuiltin;
  final int? declaredDurationMs;
  final List<EchoSyncedLyricLine> lines;

  /// Validates built-in synced lyrics through the same parser as
  /// plugin lyrics; returns null when the text is not valid LRC.
  static EchoLyricsCandidate? builtin({
    required String lrc,
    String? languageTag,
    bool isExplicit = false,
    int? declaredDurationMs,
    int? trackDurationMs,
  }) {
    if (languageTag != null && !_languagePattern.hasMatch(languageTag)) {
      return null;
    }
    if (!_validDeclaredDuration(declaredDurationMs)) return null;
    final lines = parseEchoSyncedLrc(lrc, trackDurationMs: trackDurationMs);
    if (lines == null) return null;
    return EchoLyricsCandidate._(
      pluginId: 'builtin',
      priority: echoLyricsBuiltinPriority,
      languageTag: languageTag,
      isExplicit: isExplicit,
      isBuiltin: true,
      declaredDurationMs: declaredDurationMs,
      lines: lines,
    );
  }

  /// Validates lyrics from a named external source (for
  /// example LRCLIB) through the same parser as plugin and
  /// built-in lyrics. The source id may not impersonate the
  /// built-in candidate, and language may stay unknown (null)
  /// when the source does not declare one. Returns null when
  /// any field or the LRC text is invalid.
  static EchoLyricsCandidate? externalSource({
    required String pluginId,
    required String lrc,
    int priority = echoLyricsBuiltinPriority,
    String? languageTag,
    bool isExplicit = false,
    int? declaredDurationMs,
    int? trackDurationMs,
  }) {
    if (!_pluginIdPattern.hasMatch(pluginId) || pluginId == 'builtin') {
      return null;
    }
    if (priority < -100 || priority > 100) return null;
    if (languageTag != null && !_languagePattern.hasMatch(languageTag)) {
      return null;
    }
    if (!_validDeclaredDuration(declaredDurationMs)) return null;
    final lines = parseEchoSyncedLrc(lrc, trackDurationMs: trackDurationMs);
    if (lines == null) return null;
    return EchoLyricsCandidate._(
      pluginId: pluginId,
      priority: priority,
      languageTag: languageTag,
      isExplicit: isExplicit,
      isBuiltin: false,
      declaredDurationMs: declaredDurationMs,
      lines: lines,
    );
  }
}

bool _validDeclaredDuration(int? value) =>
    value == null || (value > 0 && value <= echoLyricsMaxStartMs);

bool _isCleanText(String text) {
  if (_urlPattern.hasMatch(text) || _credentialPattern.hasMatch(text)) {
    return false;
  }
  for (final rune in text.runes) {
    if (rune < 0x20 || (rune >= 0x7f && rune <= 0x9f)) return false;
    if (rune >= 0xd800 && rune <= 0xdfff) return false;
    if (rune == 0x00ad ||
        rune == 0x061c ||
        rune == 0x115f ||
        rune == 0x1160 ||
        rune == 0x17b4 ||
        rune == 0x17b5 ||
        rune == 0x180e ||
        rune == 0x200b ||
        rune == 0x200e ||
        rune == 0x200f ||
        (rune >= 0x202a && rune <= 0x202e) ||
        rune == 0x2028 ||
        rune == 0x2029 ||
        (rune >= 0x2060 && rune <= 0x2064) ||
        (rune >= 0x2066 && rune <= 0x206f) ||
        rune == 0x2800 ||
        rune == 0x3164 ||
        rune == 0xfeff ||
        rune == 0xffa0 ||
        (rune >= 0xfff0 && rune <= 0xffff) ||
        (rune >= 0xe0000 && rune <= 0xe0fff)) {
      return false;
    }
    // Variation selectors are refused except VS16 (emoji
    // presentation); ZWNJ/ZWJ stay legal for scripts that need
    // them.
    if (rune >= 0xfe00 && rune <= 0xfe0f && rune != 0xfe0f) return false;
  }
  return true;
}

/// Parses strict single-stamp LRC (`[mm:ss.xx] text` per line).
///
/// Returns null on any violation: oversize input, metadata or
/// untimed lines, non-monotonic stamps, stamps past the track
/// duration (one second of grace) or past twelve hours, dirty
/// text, or no sung line at all. Empty-text timed lines are kept
/// as instrumental breaks.
List<EchoSyncedLyricLine>? parseEchoSyncedLrc(
  String raw, {
  int? trackDurationMs,
}) {
  if (raw.isEmpty || raw.length > echoLyricsMaxRawChars) return null;
  if (trackDurationMs != null &&
      (trackDurationMs <= 0 || trackDurationMs > echoLyricsMaxStartMs)) {
    return null;
  }
  final lines = <EchoSyncedLyricLine>[];
  var totalText = 0;
  var sung = 0;
  var previousMs = -1;
  var sameStamp = 0;
  for (final rawLine in raw.split('\n')) {
    final line = rawLine.endsWith('\r')
        ? rawLine.substring(0, rawLine.length - 1)
        : rawLine;
    if (line.trim().isEmpty) continue;
    final match = _stampPattern.firstMatch(line);
    if (match == null) return null;
    final minutes = int.parse(match.group(1)!);
    final seconds = int.parse(match.group(2)!);
    final fraction = match.group(3);
    var startMs = (minutes * 60 + seconds) * 1000;
    if (fraction != null) {
      startMs += fraction.length == 2
          ? int.parse(fraction) * 10
          : int.parse(fraction);
    }
    if (startMs > echoLyricsMaxStartMs) return null;
    if (trackDurationMs != null && startMs > trackDurationMs + 1000) {
      return null;
    }
    if (startMs < previousMs) return null;
    sameStamp = startMs == previousMs ? sameStamp + 1 : 1;
    if (sameStamp > 4) return null;
    previousMs = startMs;
    final text = match.group(4)!.trim();
    if (text.length > echoLyricsMaxLineChars) return null;
    if (!_isCleanText(text)) return null;
    totalText += text.length;
    if (totalText > echoLyricsMaxTextChars) return null;
    if (text.isNotEmpty) sung++;
    lines.add(EchoSyncedLyricLine(startMs: startMs, text: text));
    if (lines.length > echoLyricsMaxLines) return null;
  }
  if (lines.isEmpty || sung == 0) return null;
  return List.unmodifiable(lines);
}

/// Validates one declarative plugin entry. The field set is
/// closed: unknown fields (including any credential field),
/// a non-metadata kind, a non-lyrics hook, or a non-declarative
/// runtime are all refused. Returns null when invalid.
EchoLyricsCandidate? parseEchoDeclarativeLyricsEntry(
  Map<String, dynamic> entry, {
  int? trackDurationMs,
}) {
  for (final key in entry.keys) {
    if (!_entryFields.contains(key)) return null;
  }
  final pluginId = entry['pluginId'];
  if (pluginId is! String ||
      !_pluginIdPattern.hasMatch(pluginId) ||
      pluginId == 'builtin') {
    return null;
  }
  if (entry['kind'] != 'metadata' ||
      entry['hook'] != 'lyrics' ||
      entry['runtime'] != 'declarative') {
    return null;
  }
  final priority = entry['priority'];
  if (priority is! int || priority < -100 || priority > 100) return null;
  final language = entry['language'];
  if (language is! String || !_languagePattern.hasMatch(language)) {
    return null;
  }
  final explicit = entry['explicit'];
  if (explicit is! bool) return null;
  final declared = entry['declaredDurationMs'];
  if (declared != null && declared is! int) return null;
  if (!_validDeclaredDuration(declared as int?)) return null;
  final lrc = entry['lrc'];
  if (lrc is! String) return null;
  final lines = parseEchoSyncedLrc(lrc, trackDurationMs: trackDurationMs);
  if (lines == null) return null;
  return EchoLyricsCandidate._(
    pluginId: pluginId,
    priority: priority,
    languageTag: language,
    isExplicit: explicit,
    isBuiltin: false,
    declaredDurationMs: declared,
    lines: lines,
  );
}

class EchoLyricsResolution {
  const EchoLyricsResolution({
    this.candidate,
    this.blockReason,
    this.rejectedPluginIds = const [],
  });

  /// The winning candidate, or null when blocked / none valid.
  final EchoLyricsCandidate? candidate;

  /// Non-null when the gate blocked lyrics entirely. A blocked
  /// resolution carries no lyrics text and no track metadata.
  final EchoLyricsBlockReason? blockReason;

  /// Plugin ids refused during resolution (invalid, explicit
  /// under a closed 18+ gate, language or duration mismatch,
  /// duplicate). Ids only — never lyric text.
  final List<String> rejectedPluginIds;
}

String _primarySubtag(String tag) => tag.split('-').first.toLowerCase();

EchoLyricsBlockReason? _gateBlockReason(
  EchoLyricsGateContext gate,
  bool trackExplicit,
) {
  if (!gate.identityLoaded) {
    return EchoLyricsBlockReason.identityNotLoaded;
  }
  if (gate.isKids) return EchoLyricsBlockReason.kidsProfile;
  if (gate.incognito) return EchoLyricsBlockReason.incognito;
  if (trackExplicit && !gate.adultContentEnabled) {
    return EchoLyricsBlockReason.explicitTrack;
  }
  return null;
}

/// Collects candidates under the gate/language/duration rules
/// shared by declarative entries and already-validated
/// candidates from a lyrics source.
class _CandidateCollector {
  _CandidateCollector({
    required this.gate,
    required this.trackDurationMs,
    required this.requestedLanguage,
  });

  final EchoLyricsGateContext gate;
  final int? trackDurationMs;
  final String? requestedLanguage;
  final List<String> rejected = [];
  final List<EchoLyricsCandidate> candidates = [];
  final Set<String> _seenIds = {};

  void consider(EchoLyricsCandidate? candidate, String fallbackId) {
    if (candidate == null) {
      rejected.add(fallbackId);
      return;
    }
    if (!candidate.isBuiltin && !_seenIds.add(candidate.pluginId)) {
      rejected.add(candidate.pluginId);
      return;
    }
    if (candidate.isExplicit && !gate.adultContentEnabled) {
      rejected.add(candidate.pluginId);
      return;
    }
    if (requestedLanguage != null && candidate.languageTag != null) {
      if (_primarySubtag(candidate.languageTag!) !=
          _primarySubtag(requestedLanguage!)) {
        rejected.add(candidate.pluginId);
        return;
      }
    }
    final declared = candidate.declaredDurationMs;
    if (declared != null &&
        trackDurationMs != null &&
        (declared - trackDurationMs!).abs() >
            echoLyricsDurationToleranceMs) {
      rejected.add(candidate.pluginId);
      return;
    }
    candidates.add(candidate);
  }

  EchoLyricsResolution finish() {
    if (candidates.isEmpty) {
      return EchoLyricsResolution(
        rejectedPluginIds: List.unmodifiable(rejected),
      );
    }
    candidates.sort((a, b) {
      final byPriority = b.priority.compareTo(a.priority);
      if (byPriority != 0) return byPriority;
      if (a.isBuiltin != b.isBuiltin) return a.isBuiltin ? -1 : 1;
      return a.pluginId.compareTo(b.pluginId);
    });
    return EchoLyricsResolution(
      candidate: candidates.first,
      rejectedPluginIds: List.unmodifiable(rejected),
    );
  }
}

/// Resolves plugin entries against built-in lyrics.
///
/// The gate runs before any entry is parsed, so a Kids,
/// incognito, or not-yet-loaded profile never causes plugin
/// data to be interpreted at all. An explicit track under a
/// closed 18+ gate blocks lyrics entirely; explicit candidates
/// are filtered while clean alternatives may still win.
/// Ordering is honest and deterministic: higher priority first,
/// built-in wins ties at its baseline priority, then plugin id.
/// A plugin therefore only overrides built-in lyrics when it
/// declares a strictly positive priority.
EchoLyricsResolution resolveEchoLyrics({
  required EchoLyricsGateContext gate,
  required bool trackExplicit,
  required List<Map<String, dynamic>> pluginEntries,
  EchoLyricsCandidate? builtin,
  int? trackDurationMs,
  String? requestedLanguage,
}) {
  final block = _gateBlockReason(gate, trackExplicit);
  if (block != null) return EchoLyricsResolution(blockReason: block);
  if (requestedLanguage != null &&
      !_languagePattern.hasMatch(requestedLanguage)) {
    return const EchoLyricsResolution();
  }

  final collector = _CandidateCollector(
    gate: gate,
    trackDurationMs: trackDurationMs,
    requestedLanguage: requestedLanguage,
  );
  final seenRawIds = <String>{};
  for (final entry in pluginEntries.take(echoLyricsMaxCandidates)) {
    final rawId = entry['pluginId'];
    // An id is reserved on first sight, even when that entry is
    // invalid, so a later entry cannot reuse it to slip past.
    if (rawId is String &&
        _pluginIdPattern.hasMatch(rawId) &&
        !seenRawIds.add(rawId)) {
      collector.rejected.add(rawId);
      continue;
    }
    collector.consider(
      parseEchoDeclarativeLyricsEntry(
        entry,
        trackDurationMs: trackDurationMs,
      ),
      rawId is String && _pluginIdPattern.hasMatch(rawId)
          ? rawId
          : '<invalid>',
    );
  }
  if (builtin != null) collector.consider(builtin, builtin.pluginId);
  return collector.finish();
}

/// Resolves already-validated candidates (for example from a
/// lyrics source such as LRCLIB) under exactly the same gate,
/// explicit, language, duration, duplicate, and ordering rules
/// as declarative entries. The gate is re-checked here, so a
/// candidate fetched while the gate was open cannot be shown
/// after it closes.
EchoLyricsResolution resolveEchoLyricsCandidates({
  required EchoLyricsGateContext gate,
  required bool trackExplicit,
  required List<EchoLyricsCandidate> candidates,
  int? trackDurationMs,
  String? requestedLanguage,
}) {
  final block = _gateBlockReason(gate, trackExplicit);
  if (block != null) return EchoLyricsResolution(blockReason: block);
  if (requestedLanguage != null &&
      !_languagePattern.hasMatch(requestedLanguage)) {
    return const EchoLyricsResolution();
  }
  final collector = _CandidateCollector(
    gate: gate,
    trackDurationMs: trackDurationMs,
    requestedLanguage: requestedLanguage,
  );
  for (final candidate in candidates.take(echoLyricsMaxCandidates)) {
    collector.consider(candidate, candidate.pluginId);
  }
  return collector.finish();
}

/// Index of the line active at [positionMs], or -1 before the
/// first line. Binary search over monotonic stamps.
int echoActiveLyricIndex(List<EchoSyncedLyricLine> lines, int positionMs) {
  var low = 0;
  var high = lines.length - 1;
  var result = -1;
  while (low <= high) {
    final mid = (low + high) >> 1;
    if (lines[mid].startMs <= positionMs) {
      result = mid;
      low = mid + 1;
    } else {
      high = mid - 1;
    }
  }
  return result;
}
