// Detail episode x source availability section (phone + TV): the
// table behind detail_episode_source_matrix.dart. Nothing here
// starts a fetch or a probe; on phone, tapping a checked episode
// cell opens that episode through the caller's existing open path,
// and on TV it takes no D-pad focus, so it can never trap the
// remote. The caller
// only builds it while the subtitle gate is open (Kids / incognito /
// identity / NSFW / reading fail closed there), so this widget reads
// no profile, download or preference state itself.

import 'package:flutter/material.dart';

import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'detail_episode_source_matrix.dart';
import 'detail_subtitle_section.dart';
import 'detail_tv_backdrop.dart';

/// Rows = checked episodes (unchecked ones are counted in one honest
/// summary line, never rendered as unavailable), columns = known
/// sources. A cell says available / not-in-resolve, the subtitle
/// languages that source sent, and its audio kind/lang -- or unknown
/// where the source sent nothing usable.
class DetailEpisodeSourceSection extends StatelessWidget {
  const DetailEpisodeSourceSection({
    super.key,
    required this.matrix,
    required this.episodes,
    this.isTv = false,
    this.onEpisodeTap,
  });

  final DetailEpisodeSourceMatrix matrix;

  /// The season episodes the matrix rows were built over, same order;
  /// used only for row labels.
  final List<Episode> episodes;
  final bool isTv;

  /// Phone only: opens the checked episode at this index into
  /// [episodes]. Null (and always on TV) keeps the table purely
  /// informational with no focus stop.
  final void Function(int episodeIndex)? onEpisodeTap;

  /// TV has no horizontal scroll without focus, so it shows fewer
  /// columns and counts the rest instead of clipping them silently.
  static const int tvMaxColumns = 6;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final columns = isTv
        ? matrix.columns.take(tvMaxColumns).toList()
        : matrix.columns;
    final hidden =
        matrix.hiddenColumnCount + (matrix.columns.length - columns.length);
    final knownRows = [
      for (var i = 0; i < matrix.rows.length; i++)
        if (matrix.rows[i].known) i,
    ];
    final titleStyle = isTv
        ? TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontSize: 14,
            fontWeight: FontWeight.w700,
          )
        : AppText.body.copyWith(fontWeight: FontWeight.w700);
    final noteStyle = isTv
        ? TextStyle(
            color: Colors.white.withValues(alpha: 0.65),
            fontSize: 12,
          )
        : AppText.caption.copyWith(color: AppColors.textSecondary);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.grid_view_rounded,
              size: 18,
              color: isTv
                  ? Colors.white.withValues(alpha: 0.75)
                  : AppColors.textSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.detailEpisodeSourceMatrixTitle,
                style: titleStyle,
              ),
            ),
            Text(
              l10n.detailSubtitleMatrixKnown(
                matrix.knownCount,
                matrix.totalCount,
              ),
              key: const ValueKey('detail-episode-source-matrix-summary'),
              style: noteStyle,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(l10n.detailEpisodeSourceMatrixNote, style: noteStyle),
        if (columns.isNotEmpty && knownRows.isNotEmpty) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            // TV: informational only, never a focus stop.
            physics: isTv ? const NeverScrollableScrollPhysics() : null,
            child: Table(
              defaultColumnWidth: const FixedColumnWidth(136),
              columnWidths: const {0: FixedColumnWidth(84)},
              border: TableBorder.all(
                color: isTv
                    ? Colors.white.withValues(alpha: 0.18)
                    : AppColors.hairline,
                borderRadius: BorderRadius.circular(8),
              ),
              children: [
                TableRow(
                  children: [
                    _headerCell(context, l10n.episodes),
                    for (var c = 0; c < columns.length; c++)
                      _headerCell(
                        context,
                        '${_columnLabel(context, columns[c], c)} · '
                        '${columns[c].availableCount}/${matrix.knownCount}',
                      ),
                  ],
                ),
                for (final i in knownRows)
                  TableRow(
                    children: [
                      _episodeCell(context, i),
                      for (var c = 0; c < columns.length; c++)
                        _cell(context, matrix.rows[i].cells[c], columns[c]),
                    ],
                  ),
              ],
            ),
          ),
        ],
        if (matrix.unknownCount > 0) ...[
          const SizedBox(height: 6),
          Text(
            l10n.detailEpisodeSourceUnknownEpisodes(matrix.unknownCount),
            key: const ValueKey('detail-episode-source-unknown-episodes'),
            style: noteStyle,
          ),
        ],
        if (hidden > 0) ...[
          const SizedBox(height: 4),
          Text(
            l10n.detailEpisodeSourceMoreSources(hidden),
            key: const ValueKey('detail-episode-source-more-sources'),
            style: noteStyle,
          ),
        ],
      ],
    );

    if (isTv) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(
          start: kTvDetailEdge,
          end: kTvDetailEdge,
          top: 10,
          bottom: 4,
        ),
        child: content,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: content,
    );
  }

  String _columnLabel(
    BuildContext context,
    DetailEpisodeSourceColumn column,
    int index,
  ) {
    final quality = column.quality?.trim();
    if (column.isDownload) {
      return (quality != null && quality.isNotEmpty)
          ? '${context.l10n.download} · $quality'
          : context.l10n.download;
    }
    final label = column.label?.trim();
    if (label == null || label.isEmpty) {
      return context.l10n.serverNumber(index + 1);
    }
    return (quality != null && quality.isNotEmpty && quality != label)
        ? '$label · $quality'
        : label;
  }

  String _episodeLabel(BuildContext context, int index) {
    if (index >= episodes.length) return '${index + 1}';
    final ep = episodes[index];
    final number = ep.number;
    if (number != null) {
      final whole = number.toInt();
      return number == whole
          ? context.l10n.episodeLabel(whole)
          : '${context.l10n.episodes} $number';
    }
    final title = ep.title.trim();
    return title.isNotEmpty ? title : context.l10n.episodeLabel(index + 1);
  }

  Widget _headerCell(BuildContext context, String label) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: Text(
      label,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: (isTv
              ? TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 12,
                )
              : AppText.caption.copyWith(color: AppColors.textPrimary))
          .copyWith(fontWeight: FontWeight.w700),
    ),
  );

  Widget _episodeCell(BuildContext context, int index) {
    final label = Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: Text(
      _episodeLabel(context, index),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: isTv
          ? TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            )
          : AppText.caption.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
    ),
    );
    final onTap = isTv ? null : onEpisodeTap;
    if (onTap == null) return label;
    return Semantics(
      button: true,
      label: _episodeLabel(context, index),
      child: InkWell(
        key: ValueKey('detail-episode-source-episode-$index'),
        onTap: () => onTap(index),
        child: label,
      ),
    );
  }

  String _audioLabel(BuildContext context, DetailEpisodeSourceCell cell) {
    final l10n = context.l10n;
    if (!cell.audioKnown) return l10n.detailEpisodeSourceAudioUnknown;
    final kind = switch (cell.kind) {
      AudioKind.sub => l10n.sub,
      AudioKind.dub => l10n.dub,
      AudioKind.raw => 'RAW',
      AudioKind.unknown => null,
    };
    final langs = cell.audioLanguages
        .map((l) => l.code.toUpperCase())
        .join('/');
    return [?kind, if (langs.isNotEmpty) langs].join(' · ');
  }

  String _subtitleLabel(
    BuildContext context,
    DetailEpisodeSourceCell cell,
  ) {
    final l10n = context.l10n;
    if (!cell.subtitlesKnown) {
      return l10n.detailEpisodeSourceSubtitleUnknown;
    }
    if (cell.subtitleLanguages.isEmpty) {
      return l10n.detailEpisodeSourceSubtitleNone;
    }
    return cell.subtitleLanguages
        .map(
          (l) => l.isUnknown
              ? detailSubtitleLanguageLabel(context, l)
              : l.code.toUpperCase(),
        )
        .join(' · ');
  }

  Widget _cell(
    BuildContext context,
    DetailEpisodeSourceCell cell,
    DetailEpisodeSourceColumn column,
  ) {
    final l10n = context.l10n;
    final available =
        cell.state == DetailEpisodeSourceCellState.available;
    final stateLabel = switch (cell.state) {
      DetailEpisodeSourceCellState.available =>
        l10n.detailEpisodeSourceAvailable,
      DetailEpisodeSourceCellState.notInResolve =>
        l10n.detailEpisodeSourceNotInResolve,
      DetailEpisodeSourceCellState.unknown =>
        l10n.detailEpisodeSourceUnknown,
    };
    final baseStyle = isTv
        ? TextStyle(
            color: Colors.white.withValues(alpha: available ? 0.9 : 0.5),
            fontSize: 12,
          )
        : AppText.caption.copyWith(
            color: available
                ? AppColors.textPrimary
                : AppColors.textTertiary,
          );
    return Semantics(
      container: true,
      label: available
          ? '$stateLabel · ${_subtitleLabel(context, cell)} · '
                '${_audioLabel(context, cell)}'
          : stateLabel,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  available
                      ? Icons.check_circle_rounded
                      : Icons.remove_circle_outline_rounded,
                  size: 14,
                  color: available
                      ? AppColors.success
                      : (isTv
                            ? Colors.white.withValues(alpha: 0.45)
                            : AppColors.textTertiary),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    stateLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: baseStyle.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            if (available) ...[
              const SizedBox(height: 2),
              Text(
                '${l10n.detailEpisodeSourceSubtitle}: '
                '${_subtitleLabel(context, cell)}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: baseStyle,
              ),
              Text(
                '${l10n.audio}: ${_audioLabel(context, cell)}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: baseStyle,
              ),
              if (cell.quality != null &&
                  cell.quality!.trim().isNotEmpty &&
                  cell.quality!.trim() != column.label?.trim())
                Text(
                  cell.quality!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: baseStyle,
                ),
            ],
            ],
          ),
        ),
      ),
    );
  }
}
