import 'package:flutter/material.dart';

import '../../core/community/community_extension_catalog.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';

/// Katalog ekstensi komunitas: label belum terverifikasi di setiap
/// item, unduh/pasang hanya dari ketukan eksplisit pengguna per item
/// sesudah dialog konfirmasi, dan status gagal/kosong/karantina yang
/// jujur. Widget ini tidak mengunduh atau memasang apa pun sendiri:
/// [onInstallRequested] adalah seam ke pemasang per ekosistem, dan
/// selama seam itu belum dihubungkan (null) tombol tampil nonaktif
/// dengan alasan jujur, bukan berpura-pura bisa memasang.
class CommunityExtensionsSection extends StatelessWidget {
  const CommunityExtensionsSection({
    super.key,
    required this.state,
    required this.gate,
    this.onInstallRequested,
    this.onRetry,
  });

  final CommunityCatalogState state;
  final CommunityGateContext gate;

  /// Dipanggil hanya sesudah pengguna mengetuk tombol item ini dan
  /// mengonfirmasi dialog belum-terverifikasi. Null = pemasang
  /// belum terhubung untuk jalur ini. Kontrak seam: pemasang nyata
  /// wajib memvalidasi ulang gerbang terkini (identitas/Kids/
  /// incognito/18+) tepat sebelum mengunduh, karena gerbang bisa
  /// berubah selama dialog konfirmasi terbuka.
  final void Function(CommunityExtensionEntry entry)? onInstallRequested;

  /// Muat ulang katalog sesudah gagal; null menyembunyikan tombol.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.communityExtensionsTitle.toUpperCase(),
          style: AppText.overline,
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: AppColors.warning,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.communityExtensionsUnverifiedNotice,
                style: AppText.caption,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _body(context),
      ],
    );
  }

  Widget _body(BuildContext context) {
    final l10n = context.l10n;
    return switch (state) {
      CommunityCatalogLoading() => Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Text(l10n.loading, style: AppText.body),
          ],
        ),
      // Pesan mentah kegagalan tidak ditampilkan: ia bisa memuat
      // URL index atau detail jaringan yang bukan urusan UI.
      CommunityCatalogFailed() => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.communityCatalogFailed, style: AppText.body),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: Text(l10n.retry)),
          ],
        ),
      CommunityCatalogReady(:final entries) => _ready(context, entries),
    };
  }

  Widget _ready(
    BuildContext context,
    List<CommunityExtensionEntry> entries,
  ) {
    final l10n = context.l10n;
    final view = CommunityInstallPlanner.view(entries, gate);
    if (view.catalogHidden) {
      return Text(l10n.communityCatalogHidden, style: AppText.body);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (view.visible.isEmpty)
          Text(l10n.communityCatalogEmpty, style: AppText.body),
        for (final entry in view.visible) ...[
          _CommunityExtensionTile(
            entry: entry,
            gate: gate,
            onInstallRequested: onInstallRequested,
          ),
          const SizedBox(height: 8),
        ],
        if (view.quarantinedCount > 0)
          Text(
            l10n.communityQuarantinedCount(view.quarantinedCount),
            style: AppText.caption,
          ),
        if (view.hiddenNsfwCount > 0)
          Text(
            l10n.communityHiddenNsfwCount(view.hiddenNsfwCount),
            style: AppText.caption,
          ),
      ],
    );
  }
}

class _CommunityExtensionTile extends StatelessWidget {
  const _CommunityExtensionTile({
    required this.entry,
    required this.gate,
    required this.onInstallRequested,
  });

  final CommunityExtensionEntry entry;
  final CommunityGateContext gate;
  final void Function(CommunityExtensionEntry entry)? onInstallRequested;

  String _ecosystemLabel() => switch (entry.ecosystem) {
        CommunityEcosystem.aniyomiMihon => 'Aniyomi/Mihon',
        CommunityEcosystem.cloudstream => 'CloudStream',
        CommunityEcosystem.lnreaderShosetsu => 'LNReader/Shosetsu',
        CommunityEcosystem.hayase => 'Hayase',
        CommunityEcosystem.shiru => 'Shiru',
        CommunityEcosystem.other => 'Community',
      };

  String? _blockLabel(BuildContext context, CommunityBlockReason? reason) {
    final l10n = context.l10n;
    return switch (reason) {
      null => null,
      CommunityBlockReason.scanPending => l10n.communityBlockScanPending,
      CommunityBlockReason.signerChanged =>
        l10n.communityBlockSignerChanged,
      CommunityBlockReason.signerUnchecked =>
        l10n.communityBlockSignerUnchecked,
      CommunityBlockReason.hashMissing => l10n.communityBlockHashMissing,
      CommunityBlockReason.installerUnavailable =>
        l10n.communityBlockInstallerUnavailable,
      CommunityBlockReason.nsfwNotAllowed ||
      CommunityBlockReason.nsfwUnmarked =>
        l10n.communityBlockNsfw,
      CommunityBlockReason.identityNotLoaded ||
      CommunityBlockReason.kidsProfile ||
      CommunityBlockReason.incognito =>
        l10n.communityCatalogHidden,
      CommunityBlockReason.quarantined ||
      CommunityBlockReason.scanFailed =>
        l10n.communityQuarantinedCount(1),
      CommunityBlockReason.notExplicit => null,
    };
  }

  Future<void> _confirmAndInstall(BuildContext context) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.communityExtensionConfirmTitle(entry.name)),
        content: Text(l10n.communityExtensionConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.communityExtensionDownloadInstall),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    // Rencana ulang pada saat ketukan terkonfirmasi memakai
    // gerbang yang terlihat widget ini; pemasang nyata tetap
    // wajib memvalidasi gerbang terkini sebelum mengunduh
    // (kontrak seam di [CommunityExtensionsSection]).
    final decision = CommunityInstallPlanner.planExplicitInstall(
      entry,
      gate,
      explicitUserTap: true,
      installerAvailable: onInstallRequested != null,
    );
    if (decision.allowed) onInstallRequested?.call(entry);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final decision = CommunityInstallPlanner.assess(
      entry,
      gate,
      installerAvailable: onInstallRequested != null,
    );
    final blockLabel = _blockLabel(context, decision.reason);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.name, style: AppText.body),
                  Text(
                    '${_ecosystemLabel()} · ${entry.version} · '
                    '${entry.sourceRepoLabel}',
                    style: AppText.caption,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(
              onPressed: decision.allowed
                  ? () => _confirmAndInstall(context)
                  : null,
              child: Text(l10n.communityExtensionDownloadInstall),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            _badge(l10n.communityExtensionUnverified, AppColors.warning),
            if (entry.nsfwDeclared == true)
              _badge(l10n.suggestedRepoContainsNsfw, AppColors.warning),
            if (entry.nsfwDeclared == null)
              _badge(l10n.suggestedRepoNsfwUnmarked, AppColors.warning),
            if (entry.scanStatus == CommunityScanStatus.passed)
              _badge(l10n.communityScanPassed, AppColors.accent),
            if (entry.hasWellFormedHash)
              _badge(l10n.communityHashPresent, AppColors.accent),
            if (entry.signerConsistent == true && entry.hasSigner)
              _badge(l10n.communitySignerConsistent, AppColors.accent),
          ],
        ),
        if (blockLabel != null) ...[
          const SizedBox(height: 4),
          Text(blockLabel, style: AppText.caption),
        ],
      ],
    );
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label, style: AppText.caption),
    );
  }
}
