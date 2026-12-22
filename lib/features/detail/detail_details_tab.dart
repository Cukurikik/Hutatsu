// Details tab for the detail screen.
// Extracted from detail_tabs.dart (god-file split round 2); behaviour unchanged.

import 'package:flutter/material.dart';

import '../../core/zmode/metadata_filters.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_item.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../l10n/l10n.dart';


import 'detail_a11y.dart';
import 'detail_catalog_identity.dart';
import 'detail_metadata_provenance.dart';
import 'detail_tab_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Details tab — source / status / genres / studios / episode count / synopsis.
// ─────────────────────────────────────────────────────────────────────────────

class DetailsTab extends StatelessWidget {
  const DetailsTab({super.key, 
    required this.sourceName,
    required this.statusStr,
    required this.genres,
    required this.studios,
    required this.episodeCount,
    required this.year,
    this.detail,
    this.item,
    required this.description,
    this.reading = false,
    this.isMovie = false,
    this.embedded = false,
  });

  /// Sits inside the Overview page's own scroll view instead of scrolling itself.
  final bool embedded;

  final String sourceName;
  final String statusStr;
  final List<String> genres;
  final List<String> studios;
  final int episodeCount;
  final String? year;
  final String? description;

  /// The whole record, for the provider extras below. Optional: a
  /// source-only title has none of them, and the rows simply do not appear.
  final MediaDetail? detail;

  /// The listing item, for the metadata-provenance gate (adult
  /// evidence can live on the item). Null hides the section.
  final MediaItem? item;

  /// Manga/novel: the count row reads "Chapters". Display wording only.
  final bool reading;
  final bool isMovie;

  @override
  Widget build(BuildContext context) {
    final desc = description ?? '';
    if (embedded) {
      final tags = _tagChips(context);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                child: Column(
                  children: [
                    if (sourceName.isNotEmpty)
                      _DetailRow(
                        rightAlign: true,
                        label: context.l10n.playerInfoSource,
                        value: sourceName,
                      ),
                    if (statusStr.isNotEmpty)
                      _DetailRow(
                        rightAlign: true,
                        label: context.l10n.status,
                        value: statusStr,
                      ),
                    if ((year ?? '').isNotEmpty)
                      _DetailRow(
                        rightAlign: true,
                        label: context.l10n.year,
                        value: year!,
                      ),
                    if (!isMovie)
                      _DetailRow(
                        rightAlign: true,
                        label: reading
                            ? context.l10n.chapters
                            : context.l10n.episodes,
                        value: '$episodeCount',
                      ),
                    if (cleanCatalogLabels(studios).isNotEmpty)
                      _DetailRow(
                        rightAlign: true,
                        label: context.l10n.studio,
                        value: cleanCatalogLabels(studios).join(', '),
                      ),
                    ..._providerRows(context, rightAlign: true),
                  ],
                ),
              ),
            ),
            if (tags.isNotEmpty) ...[const SizedBox(height: 14), ...tags],
            if (item != null && detail != null)
              DetailMetadataProvenance(
                item: item!,
                detail: detail!,
                reading: reading,
              ),
          ],
        ),
      );
    }
    return ListView(
      shrinkWrap: embedded,
      physics: embedded ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.fromLTRB(
        16,
        embedded ? 8 : 20,
        16,
        embedded ? 24 : 40,
      ),
      children: [
        if (sourceName.isNotEmpty)
          _DetailRow(label: context.l10n.playerInfoSource, value: sourceName),
        if (statusStr.isNotEmpty)
          _DetailRow(label: context.l10n.status, value: statusStr),
        if ((year ?? '').isNotEmpty)
          _DetailRow(label: context.l10n.year, value: year!),
        if (!isMovie)
          _DetailRow(
            label: reading ? context.l10n.chapters : context.l10n.episodes,
            value: '$episodeCount',
          ),
        if (cleanCatalogLabels(studios).isNotEmpty)
          _DetailRow(label: context.l10n.studio, value: studios.join(', ')),
        ..._providerRows(context),
        if (genres.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            context.l10n.genres,
            style: AppText.caption.copyWith(color: detailMutedText),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 0,
            children: genres
                .map(
                  (g) => DetailFilterChip(
                    text: g,
                    // Tappable only on a metadata title, which is what the
                    // catalogue behind the tap can actually answer for. A
                    // source reports its genres as plain strings and filters
                    // by its own arbitrary list — many sources have no genre
                    // filter at all, and the ones that do use their own names
                    // and ids that these strings do not map onto. Sending the
                    // tap to the metadata catalogue would answer a question
                    // about a different library than the one on screen.
                    //
                    // Gated on the source id, NOT on `detail` being null: the
                    // record is always passed, so a null check here was never
                    // once true.
                    onTap: detail?.sourceId == ZmodeIds.sourceId
                        ? () => detailBrowseBy(context, MetaFilters(genres: [g]))
                        : null,
                  ),
                )
                .toList(),
          ),
        ],
        ..._tagChips(context),
        if (desc.isNotEmpty && !embedded) ...[
          const SizedBox(height: 20),
          Text(
            context.l10n.synopsis,
            style: AppText.caption.copyWith(color: detailMutedText),
          ),
          const SizedBox(height: 8),
          Text(desc, style: AppText.body),
        ],
        if (item != null && detail != null)
          DetailMetadataProvenance(
            item: item!,
            detail: detail!,
            reading: reading,
          ),
      ],
    );
  }

  /// Everything a metadata provider knows that the header has no room for.
  List<Widget> _providerRows(BuildContext context, {bool rightAlign = false}) {
    final d = detail;
    if (d == null) return const [];
    final l10n = context.l10n;
    String? dates() {
      final from = d.startDate, to = d.endDate;
      if (from == null) return null;
      final f = _ymd(from);
      // An open-ended run reads better as "2009 —" than as a false end date.
      if (to == null) return d.status == MediaStatus.ongoing ? '$f  —' : f;
      return '$f  —  ${_ymd(to)}';
    }

    final aired = dates();
    return [
      if (d.format != null)
        _DetailRow(
          rightAlign: rightAlign,
          label: l10n.format,
          value: d.format!,
        ),
      if (d.durationMins != null)
        _DetailRow(
          rightAlign: rightAlign,
          label: l10n.duration,
          value: '${d.durationMins} min',
        ),
      if (detailScoreValue(score: d.score, source: d.scoreSource)
          case final scoreValue?)
        _DetailRow(
          rightAlign: rightAlign,
          label: l10n.score,
          value: scoreValue,
        ),
      if (d.popularity != null)
        _DetailRow(
          rightAlign: rightAlign,
          label: l10n.popularity,
          value: _thousands(d.popularity!),
        ),
      if (d.favourites != null)
        _DetailRow(
          rightAlign: rightAlign,
          label: l10n.favourites,
          value: _thousands(d.favourites!),
        ),
      if (d.sourceMaterial != null)
        _DetailRow(
          rightAlign: rightAlign,
          label: l10n.sourceMaterial,
          value: d.sourceMaterial!,
        ),
      if (d.country != null)
        _DetailRow(
          rightAlign: rightAlign,
          label: l10n.country,
          value: _countryName(d.country!),
        ),
      if (aired != null)
        _DetailRow(rightAlign: rightAlign, label: l10n.aired, value: aired),
      if ((d.nativeTitle ?? '').trim().isNotEmpty &&
          (d.nativeTitle ?? '').trim().toLowerCase() != d.title.trim().toLowerCase())
        _DetailRow(
          rightAlign: rightAlign,
          label: l10n.nativeTitle,
          value: d.nativeTitle ?? '',
        ),
      if (detailSynonymsCleaned(
            title: d.title,
            nativeTitle: d.nativeTitle,
            synonyms: d.synonyms,
          )
          case final synonyms when synonyms.isNotEmpty)
        _DetailRow(
          rightAlign: rightAlign,
          label: l10n.alsoKnownAs,
          // Five is enough to recognise it by; some titles carry thirty.
          value: synonyms.take(5).join(' · '),
        ),
    ];
  }

  /// AniList's tags, which say more than the genres do — "Time Travel 92%"
  /// against "Sci-Fi". Spoiler tags are hidden behind a tap rather than
  /// dropped, so the choice stays the reader's.
  List<Widget> _tagChips(BuildContext context) {
    final tags = detail?.tags ?? const <MediaTag>[];
    if (tags.isEmpty) return const [];
    return [
      const SizedBox(height: 14),
      Text(
        context.l10n.tags,
        style: AppText.caption.copyWith(color: detailMutedText),
      ),
      const SizedBox(height: 10),
      _SpoilerTags(tags: tags),
    ];
  }

  static String _ymd(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';

  static String _thousands(int n) {
    final s = '$n';
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }

  /// The handful that actually appear on animation and comics. Anything else
  /// keeps its code rather than being guessed at.
  static String _countryName(String code) => switch (code.toUpperCase()) {
    'JP' => 'Japan',
    'KR' => 'South Korea',
    'CN' => 'China',
    'TW' => 'Taiwan',
    'US' => 'United States',
    _ => code.toUpperCase(),
  };
}

/// Tag chips where the spoilers stay covered until asked for.
class _SpoilerTags extends StatefulWidget {
  const _SpoilerTags({required this.tags});
  final List<MediaTag> tags;

  @override
  State<_SpoilerTags> createState() => _SpoilerTagsState();
}

class _SpoilerTagsState extends State<_SpoilerTags> {
  bool _showSpoilers = false;

  @override
  Widget build(BuildContext context) {
    final safe = widget.tags.where((t) => !t.isSpoiler).toList();
    final spoilers = widget.tags.where((t) => t.isSpoiler).toList();
    final shown = _showSpoilers ? widget.tags : safe;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 0,
          children: [
            for (final t in shown)
              DetailFilterChip(
                text: t.rank == null ? t.name : '${t.name}  ${t.rank}%',
                accent: t.isSpoiler,
                onTap: () => detailBrowseBy(context, MetaFilters(tags: [t.name])),
              ),
          ],
        ),
        if (spoilers.isNotEmpty && !_showSpoilers)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Semantics(
              button: true,
              expanded: false,
              label: context.l10n.showSpoilerTags(spoilers.length),
              onTap: () => setState(() => _showSpoilers = true),
              child: ExcludeSemantics(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _showSpoilers = true),
                  child: SizedBox(
                    height: 48,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        context.l10n.showSpoilerTags(spoilers.length),
                        style: AppText.caption.copyWith(
                          color: AppColors.accent,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.rightAlign = false,
  });
  final String label;
  final String value;

  /// The Overview's details card: the label on the left, the value pushed to
  /// the right edge, both a readable size.
  final bool rightAlign;

  @override
  Widget build(BuildContext context) {
    // One spoken node per fact ("Year: 2026"), not label and value as
    // separate stops. The label colour is detailMutedText: tertiary
    // was 3.9:1 for this small text.
    final row = rightAlign
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppText.body.copyWith(color: detailMutedText),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: AppText.body.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          )
        : Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 96,
                  child: Text(
                    label,
                    style: AppText.caption.copyWith(color: detailMutedText),
                  ),
                ),
                Expanded(
                  child: Text(
                    value,
                    style: AppText.caption.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          );
    return Semantics(
      label: '$label: $value',
      child: ExcludeSemantics(child: row),
    );
  }
}

