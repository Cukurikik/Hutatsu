/// On-device subtitle translation foundation (D9).
///
/// Subtitle translation today is online-only
/// (`subtitle_translate_service.dart`): every cue line leaves the
/// device. An on-device engine (ML Kit class) would keep cue text on
/// the device once its language model is present, at the cost of a
/// model download and a native ABI dependency. This file fixes the
/// routing rules as pure policy. It grants nothing by itself: no
/// dependency, player wiring or settings surface may activate
/// on-device translation until the owner's ABI gate, and any such
/// round must inherit these rules fail-closed:
///
/// * Cue text leaves the device only on the explicit online-fallback
///   route, which requires its own opt-in and is never available in
///   incognito mode.
/// * A model download is egress too (network + persisted storage):
///   it needs consent, is blocked in incognito, and never runs on a
///   metered connection while data saver is on.
/// * A ready model translates locally in every mode, including
///   incognito and data saver, because nothing leaves the device.
/// * Unknown or malformed language tags never guess a route.
library;

/// Lifecycle of one on-device language model on this device.
enum SubtitleModelState { notDownloaded, downloading, ready, failed }

/// Where a subtitle translation request may go.
enum SubtitleTranslationRoute {
  /// Source and target are the same language; keep the original cues.
  identity,

  /// Translate locally with a ready model. No egress.
  onDevice,

  /// Download the model (consented), then translate locally. The
  /// download carries no cue text.
  downloadThenOnDevice,

  /// Send cue text to the online translator. Egress; opt-in only.
  onlineFallback,

  /// No route is allowed; keep the original cues.
  blocked,
}

/// Why a request was blocked. [none] for every allowed route.
enum SubtitleTranslationBlock {
  none,
  invalidLanguage,
  sourceLanguageUnknown,
  incognito,
  consentRequired,
  dataSaverMetered,
  modelDownloading,
  modelTooLarge,
}

/// Immutable inputs for one routing decision, read fresh by the
/// caller so a mode toggle mid-flight stops the next step.
class SubtitleTranslationRequest {
  const SubtitleTranslationRequest({
    required this.sourceLanguage,
    required this.targetLanguage,
    required this.modelState,
    this.downloadConsented = false,
    this.onlineFallbackOptedIn = false,
    this.incognito = false,
    this.dataSaver = false,
    this.meteredConnection = false,
    this.estimatedModelBytes,
  });

  /// ISO-639 tag of the subtitle track, or null/'auto' when unknown.
  final String? sourceLanguage;

  /// ISO-639 tag the viewer wants to read.
  final String targetLanguage;

  final SubtitleModelState modelState;

  /// The viewer agreed to download this language model.
  final bool downloadConsented;

  /// The viewer agreed that cue text may be sent online when no
  /// on-device route is available. Separate from download consent.
  final bool onlineFallbackOptedIn;

  final bool incognito;
  final bool dataSaver;
  final bool meteredConnection;

  /// Advertised model size when known; null means unknown, which is
  /// treated as too large to fetch silently (consent still decides).
  final int? estimatedModelBytes;
}

/// The routing verdict. [subtitleTextLeavesDevice] is derived from
/// the route, never set independently, so a wiring round cannot
/// claim a local route while sending text out.
class SubtitleTranslationPlan {
  const SubtitleTranslationPlan({
    required this.route,
    required this.block,
    required this.sourceLanguage,
    required this.targetLanguage,
  });

  final SubtitleTranslationRoute route;
  final SubtitleTranslationBlock block;

  /// Normalised tags (region stripped), null when invalid/unknown.
  final String? sourceLanguage;
  final String? targetLanguage;

  bool get subtitleTextLeavesDevice =>
      route == SubtitleTranslationRoute.onlineFallback;

  bool get downloadsModel =>
      route == SubtitleTranslationRoute.downloadThenOnDevice;
}

/// Pure routing policy for on-device subtitle translation.
abstract final class OnDeviceSubtitleTranslationPolicy {
  /// Hard ceiling for a single language model download. A model
  /// advertised above this is never fetched, consent or not; the
  /// viewer keeps the original cues (or the opted-in online route).
  static const int maxModelBytes = 64 * 1024 * 1024;

  static final RegExp _tagPattern = RegExp(r'^[a-z]{2,3}$');

  /// Normalises a language tag to its primary subtag ('en-US' ->
  /// 'en', ' ID ' -> 'id'), or null when it is not a plausible
  /// ISO-639 tag. 'auto' is not a language and normalises to null.
  static String? normaliseLanguage(String? tag) {
    if (tag == null) return null;
    final primary = tag.trim().toLowerCase().split(RegExp('[-_]')).first;
    if (primary == 'auto' || !_tagPattern.hasMatch(primary)) return null;
    return primary;
  }

  static SubtitleTranslationPlan plan(SubtitleTranslationRequest request) {
    final source = normaliseLanguage(request.sourceLanguage);
    final target = normaliseLanguage(request.targetLanguage);

    SubtitleTranslationPlan verdict(
      SubtitleTranslationRoute route, [
      SubtitleTranslationBlock block = SubtitleTranslationBlock.none,
    ]) => SubtitleTranslationPlan(
      route: route,
      block: block,
      sourceLanguage: source,
      targetLanguage: target,
    );

    // An unusable target can never be routed, not even online: the
    // online service would guess, and guessing is not a route.
    if (target == null) {
      return verdict(
        SubtitleTranslationRoute.blocked,
        SubtitleTranslationBlock.invalidLanguage,
      );
    }
    if (source != null && source == target) {
      return verdict(SubtitleTranslationRoute.identity);
    }

    final onlineAllowed = request.onlineFallbackOptedIn && !request.incognito;

    // A ready model needs an explicit source language: on-device
    // engines translate a known pair, they do not detect. Unknown
    // source may still use the opted-in online route (which can
    // detect), never a guessed local pair.
    if (request.modelState == SubtitleModelState.ready) {
      if (source == null) {
        return onlineAllowed
            ? verdict(SubtitleTranslationRoute.onlineFallback)
            : verdict(
                SubtitleTranslationRoute.blocked,
                SubtitleTranslationBlock.sourceLanguageUnknown,
              );
      }
      return verdict(SubtitleTranslationRoute.onDevice);
    }

    // No ready model. Decide whether a download may start; every
    // refusal falls through to the online route only when the
    // viewer opted into that separately.
    final downloadBlock = _downloadBlock(request, source);
    if (downloadBlock == SubtitleTranslationBlock.none) {
      return verdict(SubtitleTranslationRoute.downloadThenOnDevice);
    }
    if (onlineAllowed) {
      return verdict(SubtitleTranslationRoute.onlineFallback);
    }
    return verdict(SubtitleTranslationRoute.blocked, downloadBlock);
  }

  static SubtitleTranslationBlock _downloadBlock(
    SubtitleTranslationRequest request,
    String? source,
  ) {
    if (source == null) {
      return SubtitleTranslationBlock.sourceLanguageUnknown;
    }
    if (request.incognito) return SubtitleTranslationBlock.incognito;
    if (request.modelState == SubtitleModelState.downloading) {
      return SubtitleTranslationBlock.modelDownloading;
    }
    final bytes = request.estimatedModelBytes;
    if (bytes != null && bytes > maxModelBytes) {
      return SubtitleTranslationBlock.modelTooLarge;
    }
    if (!request.downloadConsented) {
      return SubtitleTranslationBlock.consentRequired;
    }
    if (request.dataSaver && request.meteredConnection) {
      return SubtitleTranslationBlock.dataSaverMetered;
    }
    return SubtitleTranslationBlock.none;
  }
}

/// One deduped batch of cue lines for a single engine call.
class SubtitleTranslationBatch {
  const SubtitleTranslationBatch(this.lines);

  /// Unique, non-empty lines in first-seen order.
  final List<String> lines;
}

/// Splits cue lines into bounded, deduped batches. On-device
/// engines are called per line or per small batch; an unbounded
/// whole-file call would stall playback on weak devices, and
/// duplicate lines (names, recurring phrases) must not be
/// translated twice.
abstract final class SubtitleTranslationBatcher {
  static const int maxLinesPerBatch = 32;
  static const int maxCharsPerBatch = 4096;
  static const int maxLineChars = 512;

  /// Returns batches covering every unique non-empty line exactly
  /// once, in first-seen order. Lines longer than [maxLineChars]
  /// are left out entirely: the caller keeps their original text
  /// rather than truncating a cue mid-sentence.
  static List<SubtitleTranslationBatch> batch(Iterable<String> cueLines) {
    final seen = <String>{};
    final batches = <SubtitleTranslationBatch>[];
    var current = <String>[];
    var currentChars = 0;

    void flush() {
      if (current.isEmpty) return;
      batches.add(SubtitleTranslationBatch(List.unmodifiable(current)));
      current = <String>[];
      currentChars = 0;
    }

    for (final raw in cueLines) {
      final line = raw.trim();
      if (line.isEmpty || line.length > maxLineChars) continue;
      if (!seen.add(line)) continue;
      if (current.length >= maxLinesPerBatch ||
          (current.isNotEmpty && currentChars + line.length > maxCharsPerBatch)) {
        flush();
      }
      current.add(line);
      currentChars += line.length;
    }
    flush();
    return batches;
  }
}

/// Bounded LRU cache for translated cue lines, keyed by language
/// pair plus a stable hash of the line. The pair is part of every
/// key, so a line translated for one target can never be served
/// for another, and [clearPair] drops exactly one pair (for
/// example when its model is deleted).
class SubtitleTranslationCache {
  SubtitleTranslationCache({this.maxEntries = 500})
    : assert(maxEntries > 0);

  final int maxEntries;
  final Map<String, String> _entries = {};

  int get length => _entries.length;

  /// Stable FNV-1a 64-bit hash, hex encoded. Deterministic across
  /// runs and devices, unlike [Object.hashCode].
  static String lineHash(String line) {
    var hash = 0xcbf29ce484222325;
    for (final unit in line.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  static String? _key(String? source, String? target, String line) {
    final s = OnDeviceSubtitleTranslationPolicy.normaliseLanguage(source);
    final t = OnDeviceSubtitleTranslationPolicy.normaliseLanguage(target);
    final trimmed = line.trim();
    if (s == null || t == null || s == t || trimmed.isEmpty) return null;
    return '$s>$t:${lineHash(trimmed)}';
  }

  String? lookup(String? source, String? target, String line) {
    final key = _key(source, target, line);
    if (key == null) return null;
    final value = _entries.remove(key);
    if (value == null) return null;
    _entries[key] = value; // reinsert: most recently used
    return value;
  }

  void store(String? source, String? target, String line, String translated) {
    final key = _key(source, target, line);
    if (key == null || translated.trim().isEmpty) return;
    _entries.remove(key);
    _entries[key] = translated;
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first); // least recently used
    }
  }

  void clearPair(String? source, String? target) {
    final s = OnDeviceSubtitleTranslationPolicy.normaliseLanguage(source);
    final t = OnDeviceSubtitleTranslationPolicy.normaliseLanguage(target);
    if (s == null || t == null) return;
    _entries.removeWhere((key, _) => key.startsWith('$s>$t:'));
  }
}
