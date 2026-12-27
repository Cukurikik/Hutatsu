import '../playback/watch_history.dart';
import '../privacy/adult_genre.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Android TV Watch Next + Leanback preview channel (Audit Skills
/// C8): Continue Watching programs on the TV home screen.
///
/// The launcher is readable by anyone in the room, so this gate is
/// fail-closed like the continue widget and the cast handoff:
/// Incognito, or an identity that has not finished loading
/// for the current account publishes NOTHING and purges whatever
/// a previous identity left (logout / profile switch / profile
/// delete all flow through the same context change). An
/// adult-marked title never reaches the launcher, toggle or not
/// (the cast-metadata rule). An entry from an NSFW-flagged source
/// is excluded unless the 18+ toggle is on AND its title is
/// clean. Deep links are `hutatsu://open` only, built here, never
/// taken from entry data. Pure Dart: the Kotlin side only writes
/// what this builder approved.
class WatchNextGate {
  const WatchNextGate({
    this.identityLoaded = false,
    this.incognito = true,
    this.adultToggleEnabled = false,
    this.nsfwSourceIds = const {},
  });

  final bool identityLoaded;
  final bool incognito;

  /// The 18+ / NSFW-sources toggle. Off (default) excludes every
  /// NSFW-source entry; on still never publishes an adult-marked
  /// title.
  final bool adultToggleEnabled;

  /// Source ids flagged NSFW in ANY ecosystem (conflicting flags
  /// veto, same set the widget gate uses).
  final Set<SourceId> nsfwSourceIds;

  /// Whole-channel purge: nothing may stay on the launcher.
  bool get mustPurge => !identityLoaded || incognito;
}

/// One approved launcher program. [internalId] is stable per
/// source+show so the native side updates in place instead of
/// duplicating rows.
class WatchNextProgram {
  const WatchNextProgram({
    required this.internalId,
    required this.title,
    required this.episodeTitle,
    required this.intentUri,
    required this.lastEngagementMillis,
    this.posterUri,
    this.episodeNumber,
    this.durationMillis = 0,
    this.playbackPositionMillis = 0,
  });

  final String internalId;
  final String title;
  final String episodeTitle;

  /// Always `hutatsu://open?...`, built by the builder.
  final String intentUri;
  final int lastEngagementMillis;
  final String? posterUri;
  final double? episodeNumber;
  final int durationMillis;
  final int playbackPositionMillis;

  Map<String, Object?> toPayload() => {
    'internalId': internalId,
    'title': title,
    'episodeTitle': episodeTitle,
    'intentUri': intentUri,
    'lastEngagementMillis': lastEngagementMillis,
    if (posterUri != null) 'posterUri': posterUri,
    if (episodeNumber != null) 'episodeNumber': episodeNumber,
    'durationMillis': durationMillis,
    'playbackPositionMillis': playbackPositionMillis,
  };

  String get signature => [
    internalId,
    title,
    episodeTitle,
    intentUri,
    lastEngagementMillis,
    posterUri ?? '',
    episodeNumber ?? '',
    durationMillis,
    playbackPositionMillis,
  ].join('|');
}

/// What the native side must do: [purge] deletes channel +
/// programs; otherwise [programs] is the complete desired set
/// (native deletes rows not in it, updates rows in it).
class WatchNextPlan {
  const WatchNextPlan({required this.purge, required this.programs});

  const WatchNextPlan.purge() : purge = true, programs = const [];

  final bool purge;
  final List<WatchNextProgram> programs;

  String get signature =>
      purge ? 'purge' : programs.map((p) => p.signature).join('\n');
}

/// Launcher rows beyond this are noise; WatchHistory.recent
/// already caps at 20, the builder re-caps defensively.
const int watchNextProgramCap = 20;
const int watchNextTitleCap = 120;

String _clean(String raw) {
  final stripped = raw
      .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return stripped.length <= watchNextTitleCap
      ? stripped
      : stripped.substring(0, watchNextTitleCap).trimRight();
}

String? _poster(HistoryEntry e) {
  final raw = (e.thumbnail ?? e.cover)?.toString();
  if (raw == null || raw.isEmpty) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
    return null;
  }
  // Covers needing custom headers will simply not render in the
  // launcher; headers never leave the app.
  return raw;
}

/// Builds the complete desired launcher state from continue
/// [entries] (newest first) under [gate]. [episodeLabel] is the
/// localized "Episode N" line builder from the widget labels.
WatchNextPlan buildWatchNextPlan(
  List<HistoryEntry> entries, {
  required WatchNextGate gate,
  required String Function(double? number) episodeLabel,
}) {
  if (gate.mustPurge) return const WatchNextPlan.purge();
  final seen = <String>{};
  final programs = <WatchNextProgram>[];
  for (final e in entries) {
    if (programs.length >= watchNextProgramCap) break;
    if (e.finished) continue;
    final title = _clean(e.showTitle);
    if (title.isEmpty) continue;
    // Adult-marked title: never to the launcher, toggle or not.
    if (isAdultGenreName(e.showTitle)) continue;
    // NSFW source: only with the 18+ toggle on (title already
    // proven clean above).
    if (gate.nsfwSourceIds.contains(e.sourceId) &&
        !gate.adultToggleEnabled) {
      continue;
    }
    if (e.sourceId.isEmpty || e.showUrl.isEmpty) continue;
    // A non-finite episode number is unnumbered here: the
    // production label builder truncates the number (which
    // throws for NaN/Infinity, poisoning every launcher sync
    // while the entry lives) and the native payload must never
    // carry NaN/Infinity. Finite numbers pass through exactly.
    final rawEpisodeNumber = e.episodeNumber;
    final episodeNumber =
        (rawEpisodeNumber != null && rawEpisodeNumber.isFinite)
        ? rawEpisodeNumber
        : null;
    final internalId = '${e.sourceId}|${e.showId}';
    if (!seen.add(internalId)) continue;
    final intent = Uri(
      scheme: 'hutatsu',
      host: 'open',
      queryParameters: {
        's': e.sourceId.toString(),
        'u': e.showUrl.toString(),
        't': title,
        'y': e.category == 'movie' ? 'm' : 'a',
      },
    ).toString();
    programs.add(
      WatchNextProgram(
        internalId: internalId,
        title: title,
        episodeTitle: _clean(episodeLabel(episodeNumber)),
        intentUri: intent,
        lastEngagementMillis: e.updatedAt,
        posterUri: _poster(e),
        episodeNumber: episodeNumber,
        durationMillis: e.duration.inMilliseconds,
        playbackPositionMillis: e.position.inMilliseconds,
      ),
    );
  }
  return WatchNextPlan(purge: false, programs: programs);
}
