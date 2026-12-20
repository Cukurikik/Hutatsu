import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/download/download_manager.dart';
import '../../core/download/download_record.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'chapter_downloads_screen.dart' show fmtDownloadSize;
import 'package:hutatsu/core/types/id_url_types.dart';

import 'download_center.dart';

/// Panel Pusat Unduhan (UX6) di tab Episode: antrean tunggu yang
/// bisa diseret prioritasnya, perkiraan ruang, grup per judul
/// yang belum selesai, dan alasan gagal + retry per item.
///
/// Di atas seam existing: DownloadManager tetap mesinnya (retry
/// sadar metered B8, reorder hanya item queued), panel ini hanya
/// permukaan. Gate incognito/identitas fail-closed dievaluasi
/// hidup dan dicek ulang segar sebelum aksi retry/reorder, jadi
/// ganti profil di tengah jalan tidak membocorkan judul profil
/// lain dan tidak menjalankan aksi untuk scope lama.
class DownloadCenterPanel extends StatelessWidget {
  const DownloadCenterPanel({super.key, this.gateContextOverride});

  /// Hanya untuk test; produksi membaca profil + incognito asli.
  final DownloadCenterGateContext? gateContextOverride;

  DownloadCenterGateContext _resolveContext() {
    final override = gateContextOverride;
    if (override != null) return override;
    if (!sl.isRegistered<ViewerProfileStore>()) {
      // Identitas tidak terbukti termuat = terblokir.
      return const DownloadCenterGateContext(
        identityLoaded: false,
        incognito: true,
        activeProfileId: null,
      );
    }
    final profiles = sl<ViewerProfileStore>();
    return DownloadCenterGateContext(
      identityLoaded: profiles.isLoadedForCurrentUser,
      incognito: IncognitoMode.on,
      activeProfileId: profiles.activeId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final profiles = gateContextOverride == null &&
            sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    Widget gated(BuildContext context) {
      return ValueListenableBuilder<bool>(
        valueListenable: IncognitoMode.notifier,
        builder: (context, _, _) => _buildGated(context),
      );
    }

    if (profiles == null) return gated(context);
    return ValueListenableBuilder<int>(
      valueListenable: profiles.revision,
      builder: (context, _, _) => ValueListenableBuilder<int>(
        valueListenable: profiles.identityRevision,
        builder: (context, _, _) => gated(context),
      ),
    );
  }

  Widget _buildGated(BuildContext context) {
    final manager = sl<DownloadManager>();
    final model = buildDownloadCenterModel(manager.all, _resolveContext());
    if (model.isBlocked) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
        child: Text(
          model.block == DownloadCenterBlock.incognito
              ? context.l10n.downloadQueueBlockedIncognito
              : context.l10n.downloadQueueBlockedIdentity,
          style: AppText.caption.copyWith(fontSize: 11),
        ),
      );
    }
    if (model.queue.isEmpty && model.failed.isEmpty && model.groups.isEmpty) {
      return const SizedBox.shrink();
    }
    final space = model.space;
    final l10n = context.l10n;
    final spaceParts = <String>[
      l10n.downloadQueueSpaceDownloaded(fmtDownloadSize(space.doneBytesKnown)),
      if (space.pendingBytesKnown > 0)
        l10n.downloadQueueSpaceNeedsMore(
          fmtDownloadSize(space.pendingBytesKnown),
        ),
      if (space.pendingUnknownSizeCount > 0)
        l10n.downloadQueueUnknownSizeQueued(space.pendingUnknownSizeCount),
      if (space.doneUnknownSizeCount > 0)
        l10n.downloadQueueUnknownSizeDownloaded(space.doneUnknownSizeCount),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.hairline, width: .5),
        ),
        child: ConstrainedBox(
          // Antrean panjang tidak boleh mendorong grid keluar
          // layar: panel bergulir di dalam batasnya sendiri.
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .45,
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.downloadQueueTitle,
                style: AppText.headline.copyWith(fontSize: 14),
              ),
              const SizedBox(height: 2),
              Text(
                spaceParts.join(' · '),
                style: AppText.caption.copyWith(fontSize: 11),
              ),
              if (model.groups.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  [
                    for (final group in model.groups)
                      '${group.showTitle} (${group.items.length})',
                  ].join(' · '),
                  style: AppText.caption.copyWith(fontSize: 11),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (model.queue.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.downloadQueueDragPriority,
                  style: AppText.caption.copyWith(fontSize: 11),
                ),
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: model.queue.length,
                  onReorderItem: (oldIndex, newIndex) {
                    // Gate dicek segar: scope bisa berubah sejak
                    // panel digambar (ganti profil/incognito).
                    if (downloadCenterBlock(_resolveContext()) !=
                        DownloadCenterBlock.none) {
                      return;
                    }
                    final ids = downloadCenterReorderedIds(
                      [for (final rec in model.queue) rec.id],
                      oldIndex,
                      newIndex,
                    );
                    if (ids == null) return;
                    manager.reorderQueue([for (final id in ids) EntityId(id)]);
                  },
                  itemBuilder: (context, index) {
                    final rec = model.queue[index];
                    return ListTile(
                      key: ValueKey('queue-${rec.id}'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        _itemLabel(rec),
                        style: AppText.body.copyWith(fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        rec.deferredMetered
                            ? l10n.downloadQueueWaitingWifi
                            : l10n.downloadQueueQueued,
                        style: AppText.caption.copyWith(fontSize: 11),
                      ),
                      trailing: ReorderableDragStartListener(
                        index: index,
                        child: const Icon(
                          Icons.drag_handle_rounded,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    );
                  },
                ),
              ],
              if (model.failed.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (final rec in model.failed)
                  ListTile(
                    key: ValueKey('failed-${rec.id}'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.error_outline_rounded,
                      color: AppColors.textSecondary,
                      size: 20,
                    ),
                    title: Text(
                      _itemLabel(rec),
                      style: AppText.body.copyWith(fontSize: 13),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      downloadCenterFailureReason(rec) ??
                          l10n.downloadQueueFailedNoReason,
                      style: AppText.caption.copyWith(fontSize: 11),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: downloadCenterCanRetry(rec)
                        ? TextButton(
                            onPressed: () {
                              if (downloadCenterBlock(_resolveContext()) !=
                                  DownloadCenterBlock.none) {
                                return;
                              }
                              unawaited(manager.retry(rec));
                            },
                            child: Text(l10n.retry),
                          )
                        : null,
                  ),
              ],
              ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _itemLabel(DownloadRecord rec) {
    final episode = rec.episodeNumber;
    final episodeLabel = episode == null
        ? rec.episodeTitle
        : 'E${episode.toInt()} · ${rec.episodeTitle}';
    return '${rec.showTitle} — $episodeLabel';
  }
}
