// Detail share sheet: QR + link for this title, optionally
// pinned to the exact episode/chapter the viewer is about to
// continue. The QR encodes the hutatsu://open deep link (see
// ShareLink.deepLinkForItem); Share/Copy carry the https link
// with the identical parameters, so both land on the same
// Detail — on the same episode, highlighted, never auto-played.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/models/episode.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import '../../core/share/share_link.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';

Future<void> showDetailShareSheet(
  BuildContext context, {
  required MediaItem item,
  required bool adult,
  int? season,
  Episode? episode,
  required void Function(String message) snack,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _DetailShareSheet(
      item: item,
      adult: adult,
      season: season,
      episode: episode,
      snack: snack,
    ),
  );
}

class _DetailShareSheet extends StatefulWidget {
  const _DetailShareSheet({
    required this.item,
    required this.adult,
    required this.season,
    required this.episode,
    required this.snack,
  });

  final MediaItem item;

  /// Proven adult on this Detail (detailTitleAdult): the link
  /// carries `ad=1` and the sheet says so before sharing.
  final bool adult;
  final int? season;

  /// The continue/resume episode, when the title has one.
  final Episode? episode;
  final void Function(String message) snack;

  @override
  State<_DetailShareSheet> createState() => _DetailShareSheetState();
}

class _DetailShareSheetState extends State<_DetailShareSheet> {
  // AY30: the resume pin defaults OFF — it is the sender's
  // progress, and sharing a title must not leak how far they
  // got unless they explicitly include it.
  bool _includeEpisode = false;
  bool _sharing = false;

  bool get _pinned => _includeEpisode && widget.episode != null;

  int? get _season => _pinned ? (widget.episode!.season ?? widget.season) : null;
  String? get _episodeId => _pinned ? widget.episode!.id : null;
  double? get _episodeNumber => _pinned ? widget.episode!.number : null;

  String get _link => ShareLink.forItem(
    widget.item,
    season: _season,
    episodeId: _episodeId,
    episodeNumber: _episodeNumber,
    adult: widget.adult,
  );

  String get _qrData => ShareLink.deepLinkForItem(
    widget.item,
    season: _season,
    episodeId: _episodeId,
    episodeNumber: _episodeNumber,
    adult: widget.adult,
  );

  String get _episodeLabel {
    final ep = widget.episode;
    if (ep == null) return '';
    final reading =
        widget.item.type == ProviderType.manga ||
        widget.item.type == ProviderType.novel;
    final number = ep.number;
    // Non-finite numbers are unnumbered, like null: Infinity
    // equals its own truncateToDouble() so toInt() below
    // would throw during build, and NaN would bake
    // "Episode NaN" into the sheet. ShareLink already drops
    // a non-finite ep param from the link/QR.
    final numberText = (number == null || !number.isFinite)
        ? ep.title
        : (number == number.truncateToDouble()
              ? number.toInt().toString()
              : number.toString());
    final season = ep.season ?? widget.season;
    final seasonText = (!reading && season != null && season > 1)
        ? 'S$season · '
        : '';
    return '$seasonText${reading ? 'Chapter' : 'Episode'} $numberText';
  }

  Future<void> _share() async {
    if (_sharing) return;
    _sharing = true;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: ShareLink.shareText(
            widget.item,
            season: _season,
            episodeId: _episodeId,
            episodeNumber: _episodeNumber,
            adult: widget.adult,
          ),
        ),
      );
    } catch (_) {
      if (mounted) widget.snack(context.l10n.somethingWentWrong);
    } finally {
      _sharing = false;
    }
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: _link));
    } catch (_) {
      if (mounted) widget.snack(context.l10n.somethingWentWrong);
      return;
    }
    if (mounted) widget.snack(context.l10n.linkCopied);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.headline,
                  ),
                ),
                if (widget.adult) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text('18+', style: AppText.caption),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            // White quiet zone whatever the theme: a QR on a
            // dark surface does not scan reliably.
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Semantics(
                label: 'QR code: ${widget.item.title}'
                    '${_pinned ? ', $_episodeLabel' : ''}',
                child: QrImageView(
                  data: _qrData,
                  size: 196,
                  gapless: true,
                  backgroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _pinned
                  ? 'Scan to open on $_episodeLabel'
                  : 'Scan to open this title in Hutatsu',
              textAlign: TextAlign.center,
              style: AppText.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (widget.adult) ...[
              const SizedBox(height: 6),
              Text(
                '18+ title — the link only opens with 18+ sources on.',
                textAlign: TextAlign.center,
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            if (widget.episode != null) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Include $_episodeLabel'),
                subtitle: const Text(
                  'Opens Detail on that exact episode, highlighted. '
                  'This is where you left off — including it shares '
                  'your progress.',
                ),
                value: _includeEpisode,
                onChanged: (v) => setState(() => _includeEpisode = v),
              ),
            ],
            if (IncognitoMode.on) ...[
              const SizedBox(height: 8),
              Text(
                l10n.shareIncognitoWarning,
                textAlign: TextAlign.center,
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _copy,
                    icon: const Icon(Icons.link_rounded),
                    label: Text(l10n.copyLink),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _share,
                    icon: const Icon(Icons.ios_share_rounded),
                    label: Text(l10n.share),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
