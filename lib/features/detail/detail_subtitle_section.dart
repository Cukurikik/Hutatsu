// Detail subtitle-language matrix section (phone + TV) and the visit
// state behind it: gate evaluation, per-profile favourite, and merging
// the already-known subtitle data (prefetch-warmed resolves captured by
// the parent screen, finished downloads' offline sidecars) into the
// pure matrix in detail_subtitle_matrix.dart. Nothing here starts a
// fetch or a probe; while the gate blocks, nothing here reads download
// records or the stored favourite either.

import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/download/download_manager.dart';
import '../../core/download/download_record.dart';
import '../../core/models/episode.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'detail_episode_source_matrix.dart';
import 'detail_hero_meta.dart';
import 'detail_prefetch.dart';
import 'detail_subtitle_matrix.dart';
import 'detail_tv_backdrop.dart';
import 'detail_tv_hero_widgets.dart';

/// Title facts the subtitle gate needs, gathered by the phone body /
/// TV stage that already has them. [effectiveSourceId] is the source
/// that would actually resolve episodes (matched source for a metadata
/// title), so the NSFW switch checked is that ecosystem's own.
class DetailSubtitleGateInputs {
  const DetailSubtitleGateInputs({
    required this.itemIsAdult,
    required this.detailIsAdult,
    required this.genres,
    required this.ageRating,
    required this.effectiveSourceId,
    required this.titleIsMetadata,
    required this.isReading,
  });

  final bool itemIsAdult;
  final bool detailIsAdult;
  final List<String> genres;
  final String? ageRating;
  final String effectiveSourceId;
  final bool titleIsMetadata;
  final bool isReading;
}

/// Favourite + filter state for one Detail visit's episode list. The
/// favourite is read/written per viewer identity (owner + data
/// profile); an identity change re-reads it and drops the filter, so
/// one profile's choice never filters another profile's list.
class DetailSubtitleVisit {
  String? favouriteCode;
  bool onlyFavourite = false;
  String? _identity;

  String? get identity => _identity;

  /// Reconciles with the live [identity] and gate. Call from build:
  /// a blocked gate drops the filter at once (a live incognito/Kids/
  /// NSFW flip must stop filtering in the same frame), and a new
  /// identity re-reads its own favourite.
  void sync({required String? identity, required bool gateOpen}) {
    if (!gateOpen) {
      onlyFavourite = false;
      return;
    }
    if (identity == _identity) return;
    _identity = identity;
    onlyFavourite = false;
    favouriteCode = _readFavourite(identity);
  }

  /// Drops the only-favourite filter when the list context it was
  /// chosen against changed under it: a different title/source, the
  /// other sub/dub cut, an in-page effective-source re-match (the
  /// phone tab folds its download-source change into
  /// [effectiveSourceChanged] too), or a season switch. The phone
  /// episode tab is private to its screen part-file and the TV list
  /// is the only one a widget test can pump directly, so both call
  /// this one decision and the unit tests pin it for both; each
  /// caller still owns its other reset side effects (range, matrix,
  /// bulk snapshot). Returns whether the filter was dropped.
  bool resetFilterForContextChange({
    required bool titleOrSourceChanged,
    required bool categoryChanged,
    required bool effectiveSourceChanged,
    required bool seasonChanged,
  }) {
    if (!titleOrSourceChanged &&
        !categoryChanged &&
        !effectiveSourceChanged &&
        !seasonChanged) {
      return false;
    }
    onlyFavourite = false;
    return true;
  }

  String? _readFavourite(String? identity) {
    if (identity == null || !sl.isRegistered<PlaybackPrefs>()) return null;
    final stored = sl<PlaybackPrefs>().detailSubtitleFavouriteFor(identity);
    return detailSubtitleLanguageForCode(stored)?.code;
  }

  /// Persists [code] (null clears) under the identity captured NOW.
  /// The write is keyed to that identity, so a profile flip while it
  /// lands still writes the right bucket; the visible state only
  /// updates when the same identity is still active.
  ///
  /// The gate is re-checked immediately before the Hive write, not
  /// just at tap time: a live incognito/Kids/NSFW flip between the
  /// tap and the write landing must cancel the write — incognito in
  /// particular must leave no stored trace of the choice.
  Future<void> setFavourite(
    String? code, {
    required bool Function() stillActive,
    required bool Function() gateStillOpen,
    required VoidCallback onChanged,
  }) async {
    final identity = _identity;
    if (identity == null) return;
    if (IncognitoMode.on || !gateStillOpen()) return;
    final clean = detailSubtitleLanguageForCode(code)?.code;
    if (sl.isRegistered<PlaybackPrefs>()) {
      await sl<PlaybackPrefs>().setDetailSubtitleFavouriteFor(
        identity,
        clean ?? '',
      );
    }
    if (!stillActive() || identity != _identity) return;
    favouriteCode = clean;
    if (clean == null) onlyFavourite = false;
    onChanged();
  }
}

/// Everything one build of the episode list needs from the matrix:
/// the gate verdict, the built matrix (null while blocked), and the
/// viewer identity the favourite belongs to (null while blocked).
class DetailSubtitleVisitData {
  const DetailSubtitleVisitData({
    required this.block,
    required this.matrix,
    required this.identity,
    this.sourceMatrix,
  });

  final DetailSubtitleGateBlock block;
  final DetailSubtitleMatrix? matrix;

  /// Episode x source availability matrix (UX8), built from the same
  /// already-known data under the same gate; null while blocked.
  final DetailEpisodeSourceMatrix? sourceMatrix;
  final String? identity;

  bool get gateOpen => block == DetailSubtitleGateBlock.none;
}

/// The live gate verdict for [inputs] alone (no matrix, no download
/// or favourite read). [detailSubtitleVisitData] builds on it, and
/// the favourite write re-checks it right before persisting.
DetailSubtitleGateBlock detailSubtitleGateBlockFor(
  DetailSubtitleGateInputs inputs,
) {
  final prefs = sl.isRegistered<PlaybackPrefs>()
      ? sl<PlaybackPrefs>()
      : null;
  final profileLoaded =
      sl.isRegistered<ViewerProfileStore>() &&
      sl<ViewerProfileStore>().isLoadedForCurrentUser;
  return detailSubtitleGateBlock(
    incognito: IncognitoMode.on,
    profileLoaded: profileLoaded,
    isKids: detailIsKidsProfile(),
    itemIsAdult: inputs.itemIsAdult,
    detailIsAdult: inputs.detailIsAdult,
    genres: inputs.genres,
    ageRating: inputs.ageRating,
    nsfwAllowed:
        prefs != null &&
        detailPrefetchNsfwAllowed(
          titleIsMetadata: inputs.titleIsMetadata,
          effectiveSourceId: inputs.effectiveSourceId,
          nsfwSources: prefs.nsfwSources,
          adultMetadata: prefs.adultMetadata,
          showNsfwAniyomi: prefs.showNsfwAniyomi,
        ),
    isReading: inputs.isReading,
  );
}

/// Whether the matrix gate is open RIGHT NOW for [inputs] (null
/// inputs fail closed). The pre-write re-check for a favourite tap.
bool detailSubtitleGateStillOpen(DetailSubtitleGateInputs? inputs) =>
    inputs != null &&
    detailSubtitleGateBlockFor(inputs) == DetailSubtitleGateBlock.none &&
    _detailSubtitleIdentity() != null;

/// Evaluates the gate live (incognito, profile identity, Kids
/// classification, per-ecosystem NSFW switch) and, only when it opens,
/// builds the matrix over [episodes] from [knownTracksByKey] (the
/// parent screen's prefetch captures) merged with finished downloads'
/// offline subtitle languages for [category]. While blocked this reads
/// no download record and no stored favourite.
DetailSubtitleVisitData detailSubtitleVisitData({
  required DetailSubtitleGateInputs inputs,
  required List<Episode> episodes,
  required Map<String, List<DetailSubtitleTrackRef>> knownTracksByKey,
  Map<String, List<DetailEpisodeSourceRef>> knownSourcesByKey = const {},
  required String category,
  required SourceId sourceId,
  required ShowId showId,
  required String? favouriteCode,
}) {
  final block = detailSubtitleGateBlockFor(inputs);
  if (block != DetailSubtitleGateBlock.none) {
    return DetailSubtitleVisitData(block: block, matrix: null, identity: null);
  }
  final identity = _detailSubtitleIdentity();
  if (identity == null) {
    // An identity that cannot be read is not loaded: fail closed
    // rather than show a matrix whose favourite belongs to nobody.
    return const DetailSubtitleVisitData(
      block: DetailSubtitleGateBlock.profileNotLoaded,
      matrix: null,
      identity: null,
    );
  }
  final known = Map<String, List<DetailSubtitleTrackRef>>.of(
    knownTracksByKey,
  );
  final knownSources =
      Map<String, List<DetailEpisodeSourceRef>>.of(knownSourcesByKey);
  _mergeDownloadedSubtitles(
    known,
    knownSources,
    episodes: episodes,
    category: category,
    sourceId: sourceId,
    showId: showId,
    dataProfileId: identity.split(':').last,
  );
  return DetailSubtitleVisitData(
    block: block,
    identity: identity,
    matrix: buildDetailSubtitleMatrix(
      episodeKeys: [for (final ep in episodes) ep.url],
      knownTracksByKey: known,
      favouriteCode: favouriteCode,
    ),
    sourceMatrix: buildDetailEpisodeSourceMatrix(
      episodeKeys: [for (final ep in episodes) ep.url],
      knownSourcesByKey: knownSources,
      favouriteCode: favouriteCode,
    ),
  );
}

String? _detailSubtitleIdentity() {
  if (!sl.isRegistered<ViewerProfileStore>()) return null;
  final store = sl<ViewerProfileStore>();
  if (!store.isLoadedForCurrentUser) return null;
  try {
    return '${store.ownerKey}:${store.dataProfileId}';
  } catch (_) {
    return null;
  }
}

/// Finished downloads already know their offline subtitle languages.
/// Positive evidence only: a done record with sidecars adds those
/// languages; a done record without sidecars proves nothing (the
/// source may have had tracks the download did not save), so it never
/// marks an episode known-none. For the episode x source matrix the
/// same done record DOES prove offline availability, so it adds the
/// download column even without sidecars -- with its subtitle state
/// unknown, never none. Records from another profile's smart
/// downloads are skipped; manual/legacy records carry no profile and
/// follow the download icon's existing visibility.
void _mergeDownloadedSubtitles(
  Map<String, List<DetailSubtitleTrackRef>> known,
  Map<String, List<DetailEpisodeSourceRef>> knownSources, {
  required List<Episode> episodes,
  required String category,
  required SourceId sourceId,
  required ShowId showId,
  required String dataProfileId,
}) {
  if (!sl.isRegistered<DownloadManager>()) return;
  final manager = sl<DownloadManager>();
  for (final ep in episodes) {
    final record = manager.recordFor(sourceId, showId, EpisodeId(ep.id));
    if (record == null ||
        record.status != DownloadStatus.done ||
        record.category != category) {
      continue;
    }
    final owner = record.profileId;
    if (owner != null && owner.isNotEmpty && owner != dataProfileId) {
      continue;
    }
    final refs = [
      for (final track in record.subtitles)
        DetailSubtitleTrackRef(lang: track.lang, label: track.label),
    ];
    if (refs.isNotEmpty) {
      final existing = known[ep.url];
      known[ep.url] = existing == null ? refs : [...existing, ...refs];
    }
    final downloadRef = detailEpisodeDownloadSourceRef(
      quality: record.quality,
      subtitles: refs,
    );
    final existingSources = knownSources[ep.url];
    knownSources[ep.url] = existingSources == null
        ? [downloadRef]
        : [...existingSources, downloadRef];
  }
}

/// Localised label for one matrix language.
String detailSubtitleLanguageLabel(
  BuildContext context,
  DetailSubtitleLanguage language,
) => language.isUnknown
    ? context.l10n.detailSubtitleLanguageUnknown
    : language.displayLabel;

/// The matrix section above the episode list: summary counts, one chip
/// per known language with its episode count, the favourite picker and
/// the only-favourite filter. Phone chips are ≥48dp touch targets; TV
/// uses the same focusable pills as the season/range row, in one
/// horizontal row so D-pad order stays linear.
class DetailSubtitleSection extends StatelessWidget {
  const DetailSubtitleSection({
    super.key,
    required this.matrix,
    required this.onlyFavourite,
    required this.onSelectFavourite,
    required this.onToggleOnlyFavourite,
    this.isTv = false,
  });

  final DetailSubtitleMatrix matrix;
  final bool onlyFavourite;
  final ValueChanged<String?> onSelectFavourite;
  final VoidCallback onToggleOnlyFavourite;
  final bool isTv;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final favourite = detailSubtitleLanguageForCode(matrix.favouriteCode);
    final candidates = detailSubtitleFavouriteCandidates(matrix);
    final summaryLine = l10n.detailSubtitleMatrixKnown(
      matrix.knownCount,
      matrix.totalCount,
    );
    if (isTv) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(
          start: kTvDetailEdge,
          end: kTvDetailEdge,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${l10n.detailSubtitleMatrixTitle} · $summaryLine',
              key: const ValueKey('detail-subtitle-matrix-summary'),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.75),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 50,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: candidates.length + 2,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return TvDetailPill(
                      focusKey: const ValueKey(
                        'tv-subtitle-favourite-none',
                      ),
                      label: l10n.detailSubtitleNoFavourite,
                      selected: favourite == null,
                      onTap: () => onSelectFavourite(null),
                    );
                  }
                  if (i == candidates.length + 1) {
                    return TvDetailPill(
                      focusKey: const ValueKey('tv-subtitle-only-favourite'),
                      label: favourite == null
                          ? l10n.detailSubtitleOnlyFavouriteGeneric
                          : l10n.detailSubtitleOnlyFavourite(
                              detailSubtitleLanguageLabel(context, favourite),
                            ),
                      selected: onlyFavourite,
                      // No favourite yet: honestly disabled (not
                      // focusable, semantics disabled), never a
                      // focusable no-op the D-pad can land on.
                      onTap: favourite == null
                          ? null
                          : onToggleOnlyFavourite,
                    );
                  }
                  final language = candidates[i - 1];
                  final count = matrix.summary
                      .where((e) => e.language.code == language.code)
                      .map((e) => e.episodeCount)
                      .firstOrNull;
                  return TvDetailPill(
                    focusKey: ValueKey(
                      'tv-subtitle-favourite-${language.code}',
                    ),
                    label: count == null
                        ? detailSubtitleLanguageLabel(context, language)
                        : '${detailSubtitleLanguageLabel(context, language)} · $count',
                    selected: language.code == matrix.favouriteCode,
                    onTap: () => onSelectFavourite(language.code),
                  );
                },
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.subtitles_outlined,
                size: 18,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.detailSubtitleMatrixTitle,
                  style: AppText.body.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                summaryLine,
                key: const ValueKey('detail-subtitle-matrix-summary'),
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            l10n.detailSubtitleMatrixNote,
            style: AppText.caption.copyWith(color: AppColors.textSecondary),
          ),
          if (matrix.summary.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in matrix.summary)
                  _SummaryChip(
                    label:
                        '${detailSubtitleLanguageLabel(context, entry.language)} · '
                        '${l10n.episodeCount(entry.episodeCount)}',
                    highlighted:
                        entry.language.code == matrix.favouriteCode,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Text(
            l10n.detailSubtitleFavourite,
            style: AppText.caption.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _PickerChip(
                key: const ValueKey('detail-subtitle-favourite-none'),
                label: l10n.detailSubtitleNoFavourite,
                selected: favourite == null,
                onTap: () => onSelectFavourite(null),
              ),
              for (final language in candidates)
                _PickerChip(
                  key: ValueKey(
                    'detail-subtitle-favourite-${language.code}',
                  ),
                  label: detailSubtitleLanguageLabel(context, language),
                  selected: language.code == matrix.favouriteCode,
                  onTap: () => onSelectFavourite(language.code),
                ),
              _PickerChip(
                key: const ValueKey('detail-subtitle-only-favourite'),
                label: favourite == null
                    ? l10n.detailSubtitleOnlyFavouriteGeneric
                    : l10n.detailSubtitleOnlyFavourite(
                        detailSubtitleLanguageLabel(context, favourite),
                      ),
                selected: onlyFavourite,
                onTap: favourite == null ? null : onToggleOnlyFavourite,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({required this.label, required this.highlighted});

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: highlighted ? AppColors.accentSoft : AppColors.surface2,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: highlighted ? AppColors.accent : AppColors.hairline,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          label,
          style: AppText.caption.copyWith(
            color: highlighted ? AppColors.accent : AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _PickerChip extends StatelessWidget {
  const _PickerChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      child: Material(
        color: selected ? AppColors.accentSoft : AppColors.surface2,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? AppColors.accent : AppColors.hairline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: AppColors.accent,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      style: AppText.caption.copyWith(
                        color: onTap == null
                            ? AppColors.textTertiary
                            : AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Per-episode language chips for a phone episode row: favourite first,
/// alphabetical after, unknown last; a checked episode with no track
/// says so, an unchecked episode shows nothing (unknown is not a
/// claim). [row] null renders nothing.
class DetailSubtitleEpisodeChips extends StatelessWidget {
  const DetailSubtitleEpisodeChips({
    super.key,
    required this.row,
    required this.favouriteCode,
  });

  final DetailSubtitleEpisodeRow? row;
  final String? favouriteCode;

  @override
  Widget build(BuildContext context) {
    final row = this.row;
    if (row == null || !row.known) return const SizedBox.shrink();
    if (row.knownNone) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          context.l10n.detailSubtitleNoneKnown,
          key: ValueKey('detail-subtitle-none-${row.episodeKey}'),
          style: AppText.caption.copyWith(color: AppColors.textTertiary),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final language in row.languages)
            _SummaryChip(
              label: detailSubtitleLanguageLabel(context, language),
              highlighted: language.code == favouriteCode,
            ),
        ],
      ),
    );
  }
}
