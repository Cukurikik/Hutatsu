import 'translation_runtime.dart';
import 'translation_settings.dart';

/// Why a novel translation was refused before any network call.
enum NovelTranslationRefusal {
  /// The one translation setting does not govern the novel
  /// surface (the user turned the novel toggle off).
  surfaceDisabled,

  /// Nothing to translate.
  emptyText,

  /// No target language is set in the one translation setting;
  /// the novel surface has no legacy target to fall back to.
  noTargetLanguage,
}

class NovelTranslationException implements Exception {
  const NovelTranslationException(this.refusal);

  final NovelTranslationRefusal refusal;

  @override
  String toString() => 'NovelTranslationException(${refusal.name})';
}

class NovelTranslationResult {
  const NovelTranslationResult({
    required this.translatedText,
    required this.sourceLanguage,
    required this.targetLanguage,
    required this.chunkCount,
    required this.truncated,
  });

  final String translatedText;
  final String sourceLanguage;
  final String targetLanguage;
  final int chunkCount;

  /// True when the chapter was longer than the total cap and
  /// only its head was translated — stated, never silent.
  final bool truncated;
}

/// Translates one chunk of plain text. Injectable so tests never
/// touch the network; production uses the runtime's service
/// (the user's own instance wins over the owner chain).
typedef NovelTextTranslator = Future<String> Function(
  String text, {
  required String sourceLanguage,
  required String targetLanguage,
});

/// AY10: the novel consumer of the AY20 one-door translation
/// setting. Until now the novel toggle governed nothing — novel
/// chapters had no translation path at all, while subtitle and
/// manga already resolved through [TranslationRuntime].
///
/// Fail-closed rules mirror the other surfaces: a disabled
/// novel surface refuses by name before any network call, an
/// unset target refuses instead of guessing a language, and
/// history recording goes through the runtime (incognito,
/// guest and unloaded identity write nothing).
class NovelTranslationService {
  NovelTranslationService({
    required TranslationRuntime runtime,
    NovelTextTranslator? translator,
  })  : _runtime = runtime,
        _translator = translator;

  final TranslationRuntime _runtime;
  final NovelTextTranslator? _translator;

  /// Per-request cap: translator endpoints reject very long
  /// queries, and one failed chunk must not lose the chapter.
  static const int maxChunkChars = 1200;

  /// Whole-chapter cap for one tap. Longer chapters translate
  /// their head and say so ([NovelTranslationResult.truncated]).
  static const int maxTotalChars = 12000;

  Future<NovelTranslationResult> translate(String plainText) async {
    // AY11: pin the identity that asked for this chapter; a
    // profile switch mid-translation records nothing.
    final identity = _runtime.captureIdentity();
    final snapshot = _runtime.settings;
    if (!snapshot.surfaces.contains(TranslationSurface.novel)) {
      throw const NovelTranslationException(
        NovelTranslationRefusal.surfaceDisabled,
      );
    }
    final text = plainText.trim();
    if (text.isEmpty) {
      throw const NovelTranslationException(
        NovelTranslationRefusal.emptyText,
      );
    }
    final target = snapshot.resolveTarget(TranslationSurface.novel, '');
    if (target.isEmpty) {
      throw const NovelTranslationException(
        NovelTranslationRefusal.noTargetLanguage,
      );
    }
    final source = snapshot.resolveSource(TranslationSurface.novel, 'auto');
    final chunks = chunkNovelText(text);
    final translate = _translator ??
        _runtime.serviceFor(snapshot).translate;
    final translated = <String>[];
    for (final chunk in chunks) {
      translated.add(
        await translate(
          chunk,
          sourceLanguage: source,
          targetLanguage: target,
        ),
      );
    }
    final joined = translated.join('\n\n');
    // One history entry per tap, not per chunk: the store caps
    // and truncates, and a chapter must not evict everything.
    await _runtime.record(
      surface: TranslationSurface.novel,
      sourceLanguage: source,
      targetLanguage: target,
      sourceText: chunks.first,
      translatedText: translated.first,
      provider: _runtime.providerLabelFor(snapshot),
      expectedIdentity: identity,
    );
    return NovelTranslationResult(
      translatedText: joined,
      sourceLanguage: source,
      targetLanguage: target,
      chunkCount: chunks.length,
      truncated: text.length > maxTotalChars,
    );
  }
}

/// Splits chapter plain text into translator-sized chunks:
/// paragraphs are packed together, an over-long paragraph is
/// cut at a word boundary, and the total is capped. Pure and
/// order-preserving; empty paragraphs never become chunks.
List<String> chunkNovelText(
  String text, {
  int maxChunkChars = NovelTranslationService.maxChunkChars,
  int maxTotalChars = NovelTranslationService.maxTotalChars,
}) {
  final chunks = <String>[];
  var total = 0;
  var current = '';

  void flush() {
    if (current.trim().isEmpty) return;
    chunks.add(current.trim());
    total += current.trim().length;
    current = '';
  }

  for (final paragraph in text.split(RegExp(r'\n\s*\n'))) {
    var rest = paragraph.trim();
    while (rest.isNotEmpty) {
      final budget = maxTotalChars - total - current.length;
      if (budget <= 0) {
        flush();
        return chunks;
      }
      final separator = current.isEmpty ? 0 : 2;
      if (separator + rest.length <= maxChunkChars - current.length &&
          separator + rest.length <= budget) {
        current = current.isEmpty ? rest : '$current\n\n$rest';
        rest = '';
      } else if (current.isNotEmpty) {
        flush();
      } else {
        final cap = budget < maxChunkChars ? budget : maxChunkChars;
        var cut = rest.lastIndexOf(' ', cap);
        if (cut <= 0) cut = cap;
        current = rest.substring(0, cut);
        rest = rest.substring(cut).trim();
        flush();
      }
    }
  }
  flush();
  return chunks;
}
