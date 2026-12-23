
import '../locator/service_locator.dart';
import '../mode/content_mode.dart';
import '../mode/content_mode_cubit.dart';
import '../mangayomi/mangayomi_manager.dart';
import '../provider/provider_registry.dart';
import '../repository/source_repository.dart';
import '../zmode/source_matcher.dart';
import '../zmode/playback_resolver.dart';
import '../zmode/zmode_ids.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

enum TvPlaybackLoadFailureKind {
  /// No streaming/manga/novel extensions installed for this mode.
  noSourcesInstalled,

  /// Sources exist but none matched this metadata title.
  noSourceMatch,

  /// A source matched the show but not this episode / returned no streams.
  episodeNotAvailable,

  /// Network, Cloudflare, or other unexpected failure.
  generic,
}

class TvPlaybackLoadFailure {
  const TvPlaybackLoadFailure(this.kind, {this.mode, this.detail});

  final TvPlaybackLoadFailureKind kind;
  final ContentMode? mode;

  /// What actually stopped the sweep, when some source never answered — a
  /// timeout, a Cloudflare check, a cooldown. Null when every source did
  /// answer and [kind] alone is the honest story. See `sweepFailureDetail`.
  final String? detail;

  @override
  String toString() =>
      'TvPlaybackLoadFailure($kind, mode=$mode, detail=$detail)';
}

ContentMode playbackContentMode({ShowUrl? showUrl}) {
  final c = showUrl != null ? ZmodeIds.parseShow(WebUrl(showUrl)) : null;
  if (c != null) {
    final mode = switch (c.kind) {
      ZKind.manga => ContentMode.manga,
      ZKind.novel => ContentMode.novel,
      _ => ContentMode.anime,
    };
    ErrorReporting.debug(
      '[tv-playback] playbackContentMode · showUrl=$showUrl '
      '→ ZKind=${c.kind} → mode=$mode',
    );
    return mode;
  }
  if (sl.isRegistered<ContentModeCubit>()) {
    final mode = sl<ContentModeCubit>().state;
    ErrorReporting.debug(
      'playbackContentMode · no showUrl → cubit mode=$mode', context: 'tv-playback',
    );
    return mode;
  }
  ErrorReporting.debug('playbackContentMode · fallback → anime', context: 'tv-playback');
  return ContentMode.anime;
}

/// Checks whether at least one source is *installed and enabled* for [mode].
///
/// On TV, JS providers may not be loaded in the QuickJS runtime (loadAll is
/// skipped to avoid freezing the boot), so we check the **registry**
/// (ProviderRegistry) for JS sources rather than the runtime (ProviderManager).
/// CloudStream / Aniyomi / Mihon / LNReader sources are checked via their
/// respective managers, which don't depend on loadAll.
bool hasInstalledPlaybackSources(ContentMode mode) {
  // ── Runtime sources (loaded providers from all ecosystems) ──
  final runtime = sl<SourceRepository>().pickableSources;
  final runtimeIds = runtime.map((s) => s.id).toList();

  // ── Registry sources (installed + enabled JS providers) ──
  // On TV, loadAll() is skipped so _manager.all is empty even though sources
  // are installed. The registry is the source of truth for what's installed.
  final registryIds = <String>[];
  if (sl.isRegistered<ProviderRegistry>()) {
    for (final entry in sl<ProviderRegistry>().getAll()) {
      if (entry.enabled) {
        registryIds.add(entry.name);
      }
    }
  }

  final mangayomiIds = sl.isRegistered<MangayomiManager>()
      ? sl<MangayomiManager>().installed.map((item) => item.source.key)
      : const <String>[];

  // Merge: runtime + registry (deduplicated). This covers both the normal
  // phone path (runtime has everything) and the TV path (registry has what
  // the runtime doesn't because loadAll was skipped).
  final allIds = <String>{...runtimeIds, ...registryIds, ...mangayomiIds};

  ErrorReporting.debug(
    '[tv-playback] hasInstalledPlaybackSources · mode=$mode · '
    'runtime=${runtimeIds.length} (${runtimeIds.take(5).join(",")}'
    '${runtimeIds.length > 5 ? "…" : ""}) · '
    'registry=${registryIds.length} (${registryIds.take(5).join(",")}'
    '${registryIds.length > 5 ? "…" : ""})',
  );

  final result = switch (mode) {
    ContentMode.manga => allIds.any(
      (id) => sourceIdMatchesContentMode(SourceId(id), ContentMode.manga),
    ),
    ContentMode.novel => allIds.any(
      (id) => sourceIdMatchesContentMode(SourceId(id), ContentMode.novel),
    ),
    ContentMode.anime => allIds.any(
      (id) => sourceIdMatchesContentMode(SourceId(id), ContentMode.anime),
    ),
  };
  ErrorReporting.debug(
    '[tv-playback] hasInstalledPlaybackSources · mode=$mode → $result '
    '(${allIds.length} total candidate IDs)',
  );
  return result;
}

TvPlaybackLoadFailure classifyPlaybackError(
  Object? error, {
  required ContentMode mode,
}) {
  if (error is EpisodeNotAvailable) {
    final kind = error.hadTitleMatch
        ? TvPlaybackLoadFailureKind.episodeNotAvailable
        : TvPlaybackLoadFailureKind.noSourceMatch;
    final detail = sweepFailureDetail(error.outcomes);
    ErrorReporting.debug(
      '[tv-playback] classifyPlaybackError · EpisodeNotAvailable '
      '→ $kind (hadTitleMatch=${error.hadTitleMatch}) detail=$detail',
    );
    return TvPlaybackLoadFailure(kind, mode: mode, detail: detail);
  }
  if (error is NoSourceMatch) {
    final hasSources = hasInstalledPlaybackSources(mode);
    final kind = hasSources
        ? TvPlaybackLoadFailureKind.noSourceMatch
        : TvPlaybackLoadFailureKind.noSourcesInstalled;
    final detail = sweepFailureDetail(error.outcomes);
    ErrorReporting.debug(
      '[tv-playback] classifyPlaybackError · NoSourceMatch '
      '→ $kind (hasSources=$hasSources) detail=$detail',
    );
    return TvPlaybackLoadFailure(kind, mode: mode, detail: detail);
  }
  ErrorReporting.debug('classifyPlaybackError · generic · $error', context: 'tv-playback');
  return TvPlaybackLoadFailure(TvPlaybackLoadFailureKind.generic, mode: mode);
}

TvPlaybackLoadFailure? noSourcesFailureForPlay({ShowUrl? showUrl}) {
  final mode = playbackContentMode(showUrl: showUrl);
  final hasSources = hasInstalledPlaybackSources(mode);
  ErrorReporting.debug(
    '[tv-playback] noSourcesFailureForPlay · showUrl=$showUrl '
    '→ mode=$mode hasSources=$hasSources',
  );
  if (hasSources) return null;
  ErrorReporting.debug(
    '[tv-playback] noSourcesFailureForPlay → BLOCKING PLAY '
    '(no sources installed for mode=$mode)',
  );
  return TvPlaybackLoadFailure(
    TvPlaybackLoadFailureKind.noSourcesInstalled,
    mode: mode,
  );
}
