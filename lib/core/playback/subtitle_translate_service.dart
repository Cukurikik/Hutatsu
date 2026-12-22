import 'package:flutter/foundation.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import 'package:hutatsu/core/translation/plain_text_translation_service.dart';
import 'package:hutatsu/core/translation/translation_runtime.dart';
import 'package:hutatsu/core/translation/translation_runtime_production.dart';
import 'package:hutatsu/core/translation/translation_settings.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

/// Translates a whole SRT/WebVTT subtitle file into a target language using
/// Google's free (keyless) translate endpoint. Parses the cues, translates each
/// unique line (deduped + cached + bounded concurrency), and rebuilds a fresh
/// SRT. Best-effort per line: a line that fails to translate keeps its original
/// text, so playback never loses subtitles.
class SubtitleTranslateService {
  SubtitleTranslateService._()
    : _injectedService = null,
      _runtime = productionTranslationRuntime();

  @visibleForTesting
  SubtitleTranslateService.forTesting({
    required PlainTextTranslationService translationService,
    TranslationRuntime? runtime,
  }) : _injectedService = translationService,
       _runtime = runtime;

  static final SubtitleTranslateService instance = SubtitleTranslateService._();

  final PlainTextTranslationService? _injectedService;

  /// AY9: live one-door setting + per-profile history. Null only
  /// in tests that inject a service without a runtime, where the
  /// caller's languages stay exact and nothing is recorded.
  final TranslationRuntime? _runtime;

  // Cross-call cache: repeated lines (names, "...", recurring phrases) and
  // re-opens translate instantly. Keyed by "<provider>\x00<source>\x00<target>\x00<text>".
  // AY11: bounded (oldest evicted) and never read or written for an
  // incognito/guest/unloaded identity, so incognito lines cannot be
  // served to the next profile from memory.
  static const int _maxCacheEntries = 500;
  final Map<String, String> _cache = {};

  /// Translate SRT/VTT [content] to [targetIso] (ISO-639-1, e.g. 'es').
  /// Reports 0..1 progress. Throws if no cues can be parsed.
  Future<String> translate(
    String content,
    String targetIso, {
    void Function(double)? onProgress,
  }) async {
    final cues = _parse(content);
    if (cues.isEmpty) {
      throw const FormatException('No SRT/VTT cues found to translate');
    }
    // AY9: the one translation setting, read live per call, wins
    // over the per-surface legacy choice when it governs
    // subtitles; the user's own instance wins inside serviceFor.
    final runtime = _runtime;
    // AY11: pin identity at call start for record + cache rules.
    final identity = runtime?.captureIdentity();
    final useCache =
        identity == null || runtime!.identityCanPersist(identity);
    // One snapshot for the whole call: a setting changed
    // mid-translation must not mix the old target with the new
    // instance (or record under a provider that did not run).
    final snapshot = runtime?.settings;
    final target =
        snapshot?.resolveTarget(TranslationSurface.subtitle, targetIso) ??
        targetIso;
    final source =
        snapshot?.resolveSource(TranslationSurface.subtitle, 'auto') ??
        'auto';
    final service = _injectedService ?? runtime!.serviceFor(snapshot);
    final providerKey = snapshot == null
        ? 'injected'
        : '${snapshot.providerKind.name}|${snapshot.instanceBaseUrl}';

    final unique = [
      for (final c in dedupeBy(cues, (c) => c.text)) c.text,
    ];

    final result = <String, String>{};
    var done = 0;
    var next = 0;
    Future<void> worker() async {
      while (true) {
        final idx = next++; // synchronous → each worker gets a unique index
        if (idx >= unique.length) break;
        final text = unique[idx];
        result[text] = await _translateLine(
          text,
          source,
          target,
          service,
          providerKey,
          useCache: useCache,
        );
        done++;
        onProgress?.call(done / unique.length);
      }
    }

    // Modest concurrency — enough to be fast, low enough to avoid throttling.
    const concurrency = 6;
    await Future.wait(List.generate(concurrency, (_) => worker()));

    if (runtime != null) {
      // One history entry per call (the first changed line), not
      // one per cue: a whole file would evict every other
      // surface from the capped per-profile history.
      for (final text in unique) {
        final translated = result[text];
        if (translated != null && translated.trim() != text.trim()) {
          await runtime.record(
            surface: TranslationSurface.subtitle,
            sourceLanguage: source,
            targetLanguage: target,
            sourceText: text,
            translatedText: translated,
            provider: runtime.providerLabelFor(snapshot!),
            expectedIdentity: identity,
          );
          break;
        }
      }
    }

    final sb = StringBuffer();
    for (var i = 0; i < cues.length; i++) {
      final c = cues[i];
      sb
        ..writeln(i + 1)
        ..writeln('${c.start} --> ${c.end}')
        ..writeln(result[c.text] ?? c.text)
        ..writeln();
    }
    return sb.toString();
  }

  Future<String> _translateLine(
    String text,
    String sl,
    String tl,
    PlainTextTranslationService service,
    String providerKey, {
    required bool useCache,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return text;
    // Provider/instance in the key: changing the one-door
    // instance must not serve translations cached from the old
    // endpoint (or the legacy one) as if they were its output.
    final key = '$providerKey\x00$sl\x00$tl\x00$trimmed';
    if (useCache) {
      final cached = _cache.remove(key);
      if (cached != null) {
        _cache[key] = cached; // LRU touch
        return cached;
      }
    }
    try {
      final translated = await service.translate(
        trimmed,
        sourceLanguage: sl,
        targetLanguage: tl,
      );
      if (useCache) {
        _cache[key] = translated;
        while (_cache.length > _maxCacheEntries) {
          _cache.remove(_cache.keys.first);
        }
      }
      return translated;
    } on FormatException {
      ErrorReporting.debug('[translate] unparseable response for "$tl" — blocked?');
      return text;
    } catch (_) {
      return text; // keep the original line on any failure
    }
  }

  /// Pulls the translated text out of a translate_a/single body, or null when
  /// the body isn't one — most usefully when Google answers with its HTML
  /// "Sorry..." rate-limit page instead of JSON.
  ///
  /// Working shape: `[[["translated","original",...], ...], null, "en", ...]`
  /// — the first element is a list of segments, each segment's first entry is
  /// the translated text, and a long line arrives split across several.
  @visibleForTesting
  static String? parseTranslatedBody(String? body) =>
      PlainTextTranslationService.parseTranslatedBody(body);

  // ── SRT / WebVTT parsing ────────────────────────────────────────────────────
  // Strip styling before translating (translators mangle them): HTML/VTT tags
  // like <i>…</i> and ASS override blocks like {\an8}. Matches how the shaders'
  // reference translators sanitise.
  static final RegExp _htmlTag = RegExp(r'<[^>]*>');
  static final RegExp _assTag = RegExp(r'\{[^}]*\}');

  static final RegExp _tsPair = RegExp(
    r'(\d{1,2}:\d{2}:\d{2}[.,]\d{1,3}|\d{1,2}:\d{2}[.,]\d{1,3})\s*-->\s*'
    r'(\d{1,2}:\d{2}:\d{2}[.,]\d{1,3}|\d{1,2}:\d{2}[.,]\d{1,3})',
  );

  List<_Cue> _parse(String content) {
    final lines = content
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    final cues = <_Cue>[];
    var i = 0;
    while (i < lines.length) {
      final m = _tsPair.firstMatch(lines[i]);
      if (m == null) {
        i++;
        continue;
      }
      final start = _normTs(m.group(1)!);
      final end = _normTs(m.group(2)!);
      i++;
      final buf = <String>[];
      while (i < lines.length && lines[i].trim().isNotEmpty) {
        buf.add(lines[i]);
        i++;
      }
      final clean = buf
          .join('\n')
          .replaceAll(_assTag, '')
          .replaceAll(_htmlTag, '')
          .trim();
      if (clean.isNotEmpty) cues.add(_Cue(start, end, clean));
    }
    return cues;
  }

  /// Normalise a VTT/SRT timestamp to SRT form `HH:MM:SS,mmm`.
  String _normTs(String ts) {
    var t = ts.trim().replaceAll('.', ',');
    final parts = t.split(',');
    var hms = parts[0];
    var ms = parts.length > 1 ? parts[1] : '000';
    if (hms.split(':').length == 2) hms = '00:$hms'; // add missing hours
    ms = ms.padRight(3, '0').substring(0, 3);
    return '$hms,$ms';
  }
}

class _Cue {
  final String start;
  final String end;
  final String text;
  _Cue(this.start, this.end, this.text);
}
