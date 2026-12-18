import 'package:anitomy_dart/anitomy_dart.dart';

import '../privacy/adult_genre.dart';

/// Anime release filename parsing for downloads/extensions, backed by
/// the pure-Dart `anitomy_dart` 1.0.1 parser (MPL-2.0, unmodified).
///
/// Honest-unknown contract: every field is nullable and stays null
/// unless the filename itself proves it. Nothing is guessed from a
/// bare name: without a recognized media extension or a structural
/// signal (episode, season, release group, resolution) the whole
/// parse reports [AnimeReleaseFilename.recognized] false and no
/// title, so callers never match downloads against an invented
/// title. Input is capped and stripped of control/bidi/zero-width
/// characters before parsing, and every emitted string is cleaned
/// the same way, so a hostile filename cannot smuggle terminal or
/// UI spoofing sequences into logs or screens through this seam.
class AnimeReleaseFilename {
  const AnimeReleaseFilename({
    required this.recognized,
    this.title,
    this.episode,
    this.episodeEnd,
    this.season,
    this.year,
    this.resolutionHeight,
    this.releaseGroup,
    this.episodeTitle,
    this.source,
    this.fileExtension,
    this.adultMarked = false,
  });

  /// False when the name carried no trustworthy structure; all
  /// other fields are then null.
  final bool recognized;
  final String? title;

  /// Episode number, fractional specials kept (12.5). Null unknown.
  final double? episode;

  /// Last episode of an explicit range (`01-12`), else null.
  final double? episodeEnd;
  final int? season;
  final int? year;

  /// Vertical resolution in pixels (720, 1080, ...). Null unknown.
  final int? resolutionHeight;
  final String? releaseGroup;
  final String? episodeTitle;
  final String? source;
  final String? fileExtension;

  /// The raw name carried a strong adult marker (shared
  /// [isAdultGenreName] rule). Display/log gates below fail closed
  /// on this; it is a marker check, not a content rating.
  final bool adultMarked;

  static const int maxInputRunes = 512;
  static const int _maxFieldRunes = 160;

  static const AnimeReleaseFilename unknown = AnimeReleaseFilename(
    recognized: false,
  );

  /// Title safe to show, or null when it must not be shown.
  ///
  /// Fail-closed: in Kids or incognito the parsed title is only
  /// shown when the caller independently verified the item is
  /// non-adult ([verifiedNonAdult], e.g. from catalog metadata) —
  /// a filename alone never proves that. An adult-marked name is
  /// only shown when [adultContentAllowed] and never in Kids.
  String? displayTitle({
    required bool kids,
    required bool incognito,
    required bool adultContentAllowed,
    bool verifiedNonAdult = false,
  }) {
    final value = title;
    if (value == null) return null;
    if (kids && !verifiedNonAdult) return null;
    if (incognito && !verifiedNonAdult) return null;
    if (adultMarked && (kids || !adultContentAllowed)) return null;
    return value;
  }

  /// Label safe for logs: never the raw filename, never an
  /// adult-marked or Kids/incognito title. Episode/season numbers
  /// are not identifying and stay for download diagnostics.
  String logLabel({bool kids = false, bool incognito = false}) {
    final shown = displayTitle(
      kids: kids,
      incognito: incognito,
      adultContentAllowed: false,
    );
    final base = shown ?? 'anime-file';
    final ep = episode;
    if (ep == null) return base;
    final epText = ep == ep.roundToDouble()
        ? ep.toInt().toString()
        : ep.toString();
    final s = season;
    return s == null ? '$base ep$epText' : '$base S$s ep$epText';
  }

  static AnimeReleaseFilename parse(String raw) {
    if (raw.runes.length > maxInputRunes) return unknown;
    // Basename only: a path must never leak directories into a
    // title or log, and only the final segment is a filename.
    var name = raw.replaceAll('\\', '/');
    final slash = name.lastIndexOf('/');
    if (slash >= 0) name = name.substring(slash + 1);
    name = _clean(name);
    if (name.isEmpty) return unknown;

    final adult = isAdultGenreName(name);
    final parser = Anitomy();
    bool ok;
    try {
      ok = parser.parse(name);
    } catch (_) {
      return unknown;
    }
    if (!ok) return unknown;
    final elements = parser.elements;
    String field(ElementCategory category) =>
        _clean(elements.get(category));

    final extension = field(ElementCategory.fileExtension).toLowerCase();
    final episodeValues = elements
        .getAll(ElementCategory.episodeNumber)
        .map(_parseEpisode)
        .whereType<double>()
        .toList();
    final season = _parseBoundedInt(
      field(ElementCategory.animeSeason),
      min: 0,
      max: 99,
    );
    final group = _nullIfEmpty(field(ElementCategory.releaseGroup));
    final height = _resolutionHeight(
      field(ElementCategory.videoResolution),
    );
    final hasSignal =
        extension.isNotEmpty ||
        episodeValues.isNotEmpty ||
        season != null ||
        group != null ||
        height != null;
    if (!hasSignal) return unknown;

    final title = _nullIfEmpty(field(ElementCategory.animeTitle));
    if (title == null && episodeValues.isEmpty) return unknown;

    var episodeTitle = _nullIfEmpty(field(ElementCategory.episodeTitle));
    if (episodeTitle != null && !_plausibleEpisodeTitle(episodeTitle)) {
      episodeTitle = null;
    }

    return AnimeReleaseFilename(
      recognized: true,
      title: title,
      episode: episodeValues.isEmpty ? null : episodeValues.first,
      episodeEnd: episodeValues.length > 1 ? episodeValues.last : null,
      season: season,
      year: _parseBoundedInt(
        field(ElementCategory.animeYear),
        min: 1900,
        max: 2100,
      ),
      resolutionHeight: height,
      releaseGroup: group,
      episodeTitle: episodeTitle,
      source: _nullIfEmpty(field(ElementCategory.source)),
      fileExtension: extension.isEmpty ? null : extension,
      adultMarked: adult,
    );
  }

  /// Removes C0/C1 controls, bidi overrides/isolates, zero-width
  /// and BOM characters, collapses whitespace, caps length.
  static String _clean(String value) {
    final buffer = StringBuffer();
    for (final rune in value.runes) {
      if (rune < 0x20 || (rune >= 0x7f && rune <= 0x9f)) {
        buffer.write(' ');
        continue;
      }
      if (rune >= 0x202a && rune <= 0x202e) continue;
      if (rune >= 0x2066 && rune <= 0x2069) continue;
      if (rune == 0x200b ||
          rune == 0x200c ||
          rune == 0x200d ||
          rune == 0xfeff ||
          rune == 0x061c) {
        continue;
      }
      buffer.writeCharCode(rune);
    }
    var cleaned = buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.runes.length > _maxFieldRunes) {
      cleaned = String.fromCharCodes(
        cleaned.runes.take(_maxFieldRunes),
      ).trim();
    }
    return cleaned;
  }

  static String? _nullIfEmpty(String value) =>
      value.isEmpty ? null : value;

  static double? _parseEpisode(String raw) {
    final value = double.tryParse(raw.trim());
    if (value == null || value.isNaN || value.isInfinite) return null;
    if (value < 0 || value > 9999) return null;
    return value;
  }

  static int? _parseBoundedInt(
    String raw, {
    required int min,
    required int max,
  }) {
    final value = int.tryParse(raw.trim());
    if (value == null || value < min || value > max) return null;
    return value;
  }

  static int? _resolutionHeight(String raw) {
    final value = raw.trim().toLowerCase();
    int? height;
    final pMatch = RegExp(r'^(\d{3,4})p$').firstMatch(value);
    if (pMatch != null) {
      height = int.tryParse(pMatch.group(1)!);
    } else {
      final dimMatch = RegExp(r'^(\d{3,5})x(\d{3,4})$').firstMatch(value);
      if (dimMatch != null) height = int.tryParse(dimMatch.group(2)!);
    }
    if (height == null || height < 144 || height > 4320) return null;
    return height;
  }

  /// The upstream parser sometimes labels trailing technical terms
  /// or range leftovers as an episode title (`WEB-DL`, `~ 12`).
  /// Those are not titles; drop them instead of showing noise.
  static bool _plausibleEpisodeTitle(String value) {
    if (!RegExp(r'[A-Za-z]').hasMatch(value)) return false;
    const technical = {
      'web-dl',
      'webdl',
      'webrip',
      'bluray',
      'bdrip',
      'hdtv',
      'x264',
      'x265',
      'hevc',
      'avc',
      'aac',
      'flac',
    };
    return !technical.contains(value.toLowerCase());
  }
}
