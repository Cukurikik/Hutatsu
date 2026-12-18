import 'package:flutter/material.dart';

import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_back_button.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../l10n/l10n.dart';
import 'managed_extensions_offline_status.dart';
import 'managed_extensions_tv_screen.dart';

/// Label izin terlokalisasi per kemampuan plugin.
/// Kemampuan sensitif ditandai terpisah oleh layar
/// detail lewat [HutatsuPluginCapabilityInfo.isSensitive].
String managedExtensionPermissionLabel(
  BuildContext context,
  HutatsuPluginCapability capability,
) {
  final l10n = context.l10n;
  return switch (capability) {
    HutatsuPluginCapability.catalogProvide =>
      l10n.managedExtPermCatalogProvide,
    HutatsuPluginCapability.searchProvide =>
      l10n.managedExtPermSearchProvide,
    HutatsuPluginCapability.mediaResolve =>
      l10n.managedExtPermMediaResolve,
    HutatsuPluginCapability.playbackProvide =>
      l10n.managedExtPermPlaybackProvide,
    HutatsuPluginCapability.subtitleProvide =>
      l10n.managedExtPermSubtitleProvide,
    HutatsuPluginCapability.chapterProvide =>
      l10n.managedExtPermChapterProvide,
    HutatsuPluginCapability.pageProvide =>
      l10n.managedExtPermPageProvide,
    HutatsuPluginCapability.ttsProvide =>
      l10n.managedExtPermTtsProvide,
    HutatsuPluginCapability.dictionaryProvide =>
      l10n.managedExtPermDictionaryProvide,
    HutatsuPluginCapability.readingModeProvide =>
      l10n.managedExtPermReadingModeProvide,
    HutatsuPluginCapability.metadataProvide =>
      l10n.managedExtPermMetadataProvide,
    HutatsuPluginCapability.syncRead =>
      l10n.managedExtPermSyncRead,
    HutatsuPluginCapability.syncWrite =>
      l10n.managedExtPermSyncWrite,
    HutatsuPluginCapability.trackerSyncProvide =>
      l10n.managedExtPermTrackerSyncProvide,
    HutatsuPluginCapability.backupProvide =>
      l10n.managedExtPermBackupProvide,
    HutatsuPluginCapability.networkFetch =>
      l10n.managedExtPermNetworkFetch,
    HutatsuPluginCapability.ownStorage =>
      l10n.managedExtPermOwnStorage,
    HutatsuPluginCapability.downloadWrite =>
      l10n.managedExtPermDownloadWrite,
    HutatsuPluginCapability.downloadPolicyProvide =>
      l10n.managedExtPermDownloadPolicyProvide,
    HutatsuPluginCapability.notificationPolicyProvide =>
      l10n.managedExtPermNotificationPolicyProvide,
    HutatsuPluginCapability.notificationShow =>
      l10n.managedExtPermNotificationShow,
    HutatsuPluginCapability.castProvide =>
      l10n.managedExtPermCastProvide,
    HutatsuPluginCapability.lockPolicyProvide =>
      l10n.managedExtPermLockPolicyProvide,
  };
}

/// Detail sumber ekstensi transparan (tahap 7.2):
/// identitas sumber, host + URL index persis, bendera
/// kepercayaan efektif, status pasang/kesehatan, dan
/// daftar izin per ekstensi dengan peringatan izin
/// sensitif — semua sebelum pengguna memasang apa pun.
///
/// Aturan mengikat sama dengan katalog 7.1: resmi
/// terverifikasi host terkelola otomatis (tidak pernah
/// ada tombol pasang manual), komunitas berlabel belum
/// terverifikasi dan hanya terpasang sesudah aksi
/// eksplisit pengguna di layar ini. Izin yang belum
/// diketahui host dinyatakan jujur dan memblokir
/// pemasangan komunitas (fail-closed), bukan dianggap
/// tanpa izin. Gerbang Kids/incognito/identitas/18+
/// diperiksa hidup saat build dan diulang tepat saat
/// aksi, sehingga balapan ganti profil tidak bisa
/// memasang atau membocorkan nama/URL sumber.
class ManagedExtensionDetailTvScreen extends StatelessWidget {
  const ManagedExtensionDetailTvScreen({
    super.key,
    required this.source,
    this.status = const ManagedExtensionTvStatus(),
    this.gate = const ManagedExtensionsTvGate(),
    this.gateReader,
    this.permissions,
    this.indexState = ManagedExtensionsTvIndexState.ready,
    this.offlineStatus =
        ManagedExtensionsOfflineStatus.unknown,
    this.nowReader,
    this.onInstallCommunity,
    this.onToggleEnabled,
  });

  final HutatsuPluginExtCatalogPlanSource source;
  final ManagedExtensionTvStatus status;
  final ManagedExtensionsTvGate gate;

  /// Pembaca gerbang hidup; bawaan memakai [gate].
  final ManagedExtensionsTvGate Function()? gateReader;

  /// Izin terdeklarasi host untuk ekstensi ini.
  /// Null berarti belum diketahui: ditampilkan jujur
  /// dan pemasangan komunitas diblokir. Set kosong
  /// berarti host menyatakan tanpa izin.
  final Set<HutatsuPluginCapability>? permissions;

  /// Keadaan index katalog. Offline/belum terbit
  /// memblokir pasang/perbarui/coba lagi (pemasangan
  /// baru dijeda); toggle lokal enable/disable tetap
  /// mengikuti aturan izin.
  final ManagedExtensionsTvIndexState indexState;

  /// Asal katalog (cache/bawaan/cermin) + umur/basi
  /// dari host; detail menyatakan jujur katalog yang
  /// sedang dilihat pengguna.
  final ManagedExtensionsOfflineStatus offlineStatus;
  final DateTime Function()? nowReader;

  final void Function(HutatsuPluginExtCatalogPlanSource source)?
      onInstallCommunity;
  final void Function(
    HutatsuPluginExtCatalogPlanSource source,
    bool enable,
  )? onToggleEnabled;

  ManagedExtensionsTvGate get _liveGate =>
      gateReader?.call() ?? gate;

  bool _gateAllows(ManagedExtensionsTvGate live) =>
      live.isOpen && (!source.nsfw || live.adultToggle);

  bool get _consistent {
    if (source.isVerifiedOfficial) {
      return source.autoManaged && !source.manualInstallOnly;
    }
    return !source.autoManaged &&
        !source.autoUpdate &&
        source.manualInstallOnly;
  }

  /// Aksi yang boleh ditawarkan sekarang, atau null.
  /// Resmi belum terpasang tidak pernah dapat aksi
  /// pasang manual; komunitas dengan izin tak diketahui
  /// tidak dapat aksi pasang/perbarui/coba lagi.
  bool get _installPaused =>
      indexState != ManagedExtensionsTvIndexState.ready;

  _DetailAction? get _action {
    if (!_consistent) return null;
    return switch (status.installState) {
      ManagedExtensionTvInstallState.installedEnabled =>
        _DetailAction.disable,
      // Mengaktifkan lagi sama dengan memasang: izin tak
      // diketahui memblokir. Menonaktifkan selalu boleh.
      ManagedExtensionTvInstallState.installedDisabled =>
        permissions == null ? null : _DetailAction.enable,
      ManagedExtensionTvInstallState.notInstalled =>
        source.isVerifiedOfficial ||
                permissions == null ||
                _installPaused
            ? null
            : _DetailAction.install,
      ManagedExtensionTvInstallState.updateAvailable =>
        source.isVerifiedOfficial ||
                permissions == null ||
                _installPaused
            ? null
            : _DetailAction.update,
      ManagedExtensionTvInstallState.failed =>
        source.isVerifiedOfficial ||
                permissions == null ||
                _installPaused
            ? null
            : _DetailAction.retry,
      ManagedExtensionTvInstallState.installing => null,
    };
  }

  void _onAction(BuildContext context, _DetailAction action) {
    // Cek ulang gerbang hidup + konsistensi + izin tepat
    // saat aksi; keadaan saat build tidak cukup.
    if (!_gateAllows(_liveGate)) return;
    if (_action != action) return;
    switch (action) {
      case _DetailAction.install:
      case _DetailAction.update:
      case _DetailAction.retry:
        if (source.isVerifiedOfficial) return;
        onInstallCommunity?.call(source);
      case _DetailAction.enable:
        onToggleEnabled?.call(source, true);
      case _DetailAction.disable:
        onToggleEnabled?.call(source, false);
    }
    Navigator.of(context).maybePop();
  }

  String _actionLabel(BuildContext context, _DetailAction action) {
    final l10n = context.l10n;
    return switch (action) {
      _DetailAction.install => l10n.managedExtActionInstall,
      _DetailAction.update => l10n.managedExtActionUpdate,
      _DetailAction.retry => l10n.managedExtActionRetry,
      _DetailAction.enable => l10n.managedExtActionEnable,
      _DetailAction.disable => l10n.managedExtActionDisable,
    };
  }

  Widget _factRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 320,
            child: Text(label, style: AppText.caption),
          ),
          Expanded(child: Text(value, style: AppText.headline)),
        ],
      ),
    );
  }

  Widget _permissionRow(
    BuildContext context,
    HutatsuPluginCapability capability,
  ) {
    final l10n = context.l10n;
    final sensitive = capability.isSensitive;
    final label = managedExtensionPermissionLabel(context, capability);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: AppText.headline)),
          if (sensitive)
            Text(
              l10n.managedExtPermissionSensitive,
              style: AppText.caption,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final live = _liveGate;
    final allowed = _gateAllows(live);
    final action = allowed ? _action : null;
    final uri = Uri.tryParse(source.indexUrl);
    final host = (uri != null && uri.host.isNotEmpty)
        ? uri.host
        : source.indexUrl;
    final perms = permissions;
    final sortedPerms = perms == null
        ? const <HutatsuPluginCapability>[]
        : (perms.toList()
          ..sort((a, b) {
            // Sensitif dulu, lalu urutan deklarasi enum
            // (deterministik, bukan urutan host).
            if (a.isSensitive != b.isSensitive) {
              return a.isSensitive ? -1 : 1;
            }
            return a.index.compareTo(b.index);
          }));
    final hasSensitive = sortedPerms.any((c) => c.isSensitive);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FocusTraversalGroup(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 48, 16),
                child: Row(
                  children: [
                    const TvBackButton(autofocus: true),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        allowed
                            ? source.label
                            : l10n.managedExtDetailTitle,
                        style: AppText.largeTitle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: FocusTraversalGroup(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(48, 12, 48, 48),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                    if (!allowed)
                      Text(
                        l10n.managedExtBlocked,
                        style: AppText.headline,
                      )
                    else ...[
                      Text(
                        source.isVerifiedOfficial
                            ? l10n.managedExtOfficialNote
                            : l10n.managedExtCommunityWarning,
                        style: AppText.headline,
                      ),
                      if (_installPaused) ...[
                        const SizedBox(height: 12),
                        Text(
                          indexState ==
                                  ManagedExtensionsTvIndexState
                                      .offline
                              ? l10n.managedExtOffline
                              : l10n.managedExtNotPublished,
                          style: AppText.headline,
                        ),
                      ],
                      if (offlineStatus.hasNotice) ...[
                        const SizedBox(height: 12),
                        Text(
                          managedExtOfflineStatusLines(
                            l10n,
                            offlineStatus,
                            nowReader?.call() ??
                                DateTime.now(),
                          ).join('\n'),
                          style: AppText.headline,
                        ),
                      ],
                      const SizedBox(height: 20),
                      _factRow(
                        l10n.managedExtTrust,
                        source.isVerifiedOfficial
                            ? l10n.managedExtOfficial
                            : l10n.managedExtUnverified,
                      ),
                      _factRow(l10n.managedExtSourceId, source.id),
                      _factRow(l10n.managedExtSiteId, source.siteId),
                      _factRow(l10n.managedExtIndexHost, host),
                      _factRow(
                        l10n.managedExtIndexUrl,
                        source.indexUrl,
                      ),
                      _factRow(
                        l10n.categories,
                        [
                          for (final c in source.categories)
                            c.wireName,
                        ].join(', '),
                      ),
                      _factRow(
                        l10n.languages,
                        source.languages.join(', '),
                      ),
                      _factRow(
                        l10n.managedExtAdultContent,
                        source.nsfw ? l10n.yes : l10n.no,
                      ),
                      _factRow(
                        l10n.managedExtAutoManaged,
                        source.autoManaged ? l10n.yes : l10n.no,
                      ),
                      _factRow(
                        l10n.managedExtAutoUpdate,
                        source.autoUpdate ? l10n.yes : l10n.no,
                      ),
                      _factRow(
                        l10n.managedExtManualOnly,
                        source.manualInstallOnly
                            ? l10n.yes
                            : l10n.no,
                      ),
                      if (source.refreshIntervalHours != null)
                        _factRow(
                          l10n.managedExtRefreshHours,
                          '${source.refreshIntervalHours}',
                        ),
                      _factRow(
                        l10n.status,
                        managedExtensionTvStatusText(
                          context,
                          source,
                          status,
                        ),
                      ),
                      if (!_consistent)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            l10n.managedExtInconsistent,
                            style: AppText.headline,
                          ),
                        ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.managedExtPermissions,
                        style: AppText.sectionTitle,
                      ),
                      const SizedBox(height: 12),
                      if (perms == null)
                        Text(
                          l10n.managedExtPermissionsUnknown,
                          style: AppText.headline,
                        )
                      else if (sortedPerms.isEmpty)
                        Text(
                          l10n.managedExtPermissionsNone,
                          style: AppText.headline,
                        )
                      else ...[
                        if (hasSensitive)
                          Padding(
                            padding:
                                const EdgeInsets.only(bottom: 12),
                            child: Text(
                              l10n.managedExtSensitiveWarning,
                              style: AppText.headline,
                            ),
                          ),
                        for (final capability in sortedPerms)
                          _permissionRow(context, capability),
                      ],
                      if (action != null) ...[
                        const SizedBox(height: 20),
                        TvListFocusable(
                          semanticLabel: _actionLabel(context, action),
                          onTap: () => _onAction(context, action),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 16,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              _actionLabel(context, action),
                              style: AppText.headline,
                            ),
                          ),
                        ),
                      ],
                    ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _DetailAction { install, update, retry, enable, disable }
