import 'package:flutter/material.dart';

import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/settings_widgets.dart';
import '../../l10n/l10n.dart';
import 'managed_extension_detail_tv_screen.dart';
import 'managed_extensions_offline_status.dart';
import 'managed_extensions_tv_screen.dart';

enum _PhoneFilter { all, official, community }

/// Layar Ekstensi Terkelola phone: permukaan katalog
/// yang sama dengan TV (model status offline bersama
/// [ManagedExtensionsOfflineStatus], gerbang bersama
/// [ManagedExtensionsTvGate], status per sumber
/// bersama [ManagedExtensionTvStatus]) dengan interaksi
/// sentuh — pencarian, chip filter, tombol aksi per
/// baris, dan dialog konfirmasi sebelum pasang
/// komunitas. Layar ini tidak pernah mengambil index,
/// mengunduh, atau memasang sendiri; semua aksi
/// diteruskan ke seam host sesudah ketukan eksplisit
/// pengguna dan pemeriksaan ulang gerbang hidup.
///
/// Aturan mengikat sama dengan katalog TV:
/// - resmi terverifikasi host berlabel terkelola
///   otomatis, tidak pernah ada tombol pasang manual;
/// - komunitas selalu berlabel belum terverifikasi,
///   hanya terpasang sesudah ketukan tombol + konfirmasi
///   dialog, izin belum diketahui memblokir pasang;
/// - offline (termasuk asal cache/bawaan yang mengaku
///   ready, dan semua-gagal) memblokir pasang komunitas
///   walau callback seam masih terpasang;
/// - gerbang Kids/incognito/identitas belum termuat
///   menyembunyikan nama, asal katalog, hitungan
///   karantina, dan retry — hanya status generik;
/// - 18+ tersembunyi tanpa toggle 18+;
/// - banner asal katalog live/cermin/cache/bawaan,
///   umur/basi, kegagalan tertutup (pesan mentah tidak
///   pernah tampil), loading, dan hitungan karantina
///   saja; retry hanya bila seam host ada, keadaan
///   memang perlu, dan backoff host dihormati —
///   diperiksa ulang tepat saat ketukan.
class ManagedExtensionsPhoneScreen extends StatefulWidget {
  const ManagedExtensionsPhoneScreen({
    super.key,
    required this.sources,
    this.statuses = const {},
    this.permissionsBySourceId = const {},
    this.gate = const ManagedExtensionsTvGate(),
    this.gateReader,
    this.indexState = ManagedExtensionsTvIndexState.notPublished,
    this.offlineStatus = ManagedExtensionsOfflineStatus.unknown,
    this.onRetryIndex,
    this.nowReader,
    this.onInstallCommunity,
    this.onToggleEnabled,
  });

  final List<HutatsuPluginExtCatalogPlanSource> sources;
  final Map<String, ManagedExtensionTvStatus> statuses;

  /// Izin terdeklarasi host per id sumber. Id yang
  /// tidak ada berarti izin belum diketahui: pasang
  /// komunitas diblokir (fail-closed).
  final Map<String, Set<HutatsuPluginCapability>>
      permissionsBySourceId;
  final ManagedExtensionsTvGate gate;

  /// Pembaca gerbang hidup untuk cek ulang saat aksi;
  /// bawaan memakai [gate].
  final ManagedExtensionsTvGate Function()? gateReader;
  final ManagedExtensionsTvIndexState indexState;
  final ManagedExtensionsOfflineStatus offlineStatus;

  /// Retry manual rantai index milik seam fetch host.
  /// Null = tidak ada tombol retry (bukan tombol
  /// pura-pura).
  final void Function()? onRetryIndex;

  /// Jam untuk umur/backoff; bawaan jam perangkat.
  final DateTime Function()? nowReader;
  final void Function(HutatsuPluginExtCatalogPlanSource source)?
      onInstallCommunity;
  final void Function(
    HutatsuPluginExtCatalogPlanSource source,
    bool enable,
  )? onToggleEnabled;

  @override
  State<ManagedExtensionsPhoneScreen> createState() =>
      _ManagedExtensionsPhoneScreenState();
}

class _ManagedExtensionsPhoneScreenState
    extends State<ManagedExtensionsPhoneScreen> {
  _PhoneFilter _filter = _PhoneFilter.all;
  String _query = '';

  ManagedExtensionsTvGate get _liveGate =>
      widget.gateReader?.call() ?? widget.gate;

  DateTime get _now => widget.nowReader?.call() ?? DateTime.now();

  /// Status efektif fail-closed, sama seperti sanitasi
  /// snapshot TV: klaim live di bawah offline tidak
  /// dipercaya (asal diturunkan none, bukan dikarang
  /// cache), karantina negatif ditutup nol, retryAt
  /// lebih dari 7 hari dipotong cap Retry-After.
  ManagedExtensionsOfflineStatus get _status {
    final raw = widget.offlineStatus;
    final now = _now;
    final cap = now.add(const Duration(days: 7));
    var retryAt = raw.retryAt;
    if (retryAt != null && retryAt.isAfter(cap)) retryAt = cap;
    final provenance =
        widget.indexState == ManagedExtensionsTvIndexState.offline &&
                raw.isLive
            ? ManagedExtIndexProvenance.none
            : raw.provenance;
    return ManagedExtensionsOfflineStatus(
      provenance: provenance,
      failure: raw.failure,
      indexGeneratedAt: raw.indexGeneratedAt,
      retryAt: retryAt,
      loading: raw.loading,
      quarantinedCount:
          raw.quarantinedCount < 0 ? 0 : raw.quarantinedCount,
    );
  }

  bool get _allFailed => _status.allFailed;

  /// Offline efektif: keadaan offline, asal
  /// cache/bawaan (walau seam mengaku ready), atau
  /// semua-gagal. Pasang komunitas dijeda.
  bool get _offline =>
      widget.indexState == ManagedExtensionsTvIndexState.offline ||
      _status.provenance == ManagedExtIndexProvenance.cache ||
      _status.provenance == ManagedExtIndexProvenance.bundled ||
      _allFailed;

  bool get _notPublished =>
      widget.indexState ==
      ManagedExtensionsTvIndexState.notPublished;

  /// Sumber yang boleh tampil: gerbang terbuka, 18+
  /// tersaring, id ganda dibuang seluruhnya, id/nama
  /// kosong dibuang, semua-gagal membuang klaim
  /// katalog, belum-terbit tidak menampilkan daftar.
  List<HutatsuPluginExtCatalogPlanSource> _visible(
    ManagedExtensionsTvGate gate,
  ) {
    if (!gate.isOpen || _notPublished || _allFailed) {
      return const [];
    }
    final counts = <String, int>{};
    for (final source in widget.sources) {
      counts[source.id] = (counts[source.id] ?? 0) + 1;
    }
    return [
      for (final source in widget.sources)
        if (counts[source.id] == 1 &&
            source.id.isNotEmpty &&
            source.label.isNotEmpty &&
            (!source.nsfw || gate.adultToggle))
          source,
    ];
  }

  bool _consistent(HutatsuPluginExtCatalogPlanSource source) {
    if (source.isVerifiedOfficial) {
      return source.autoManaged && !source.manualInstallOnly;
    }
    return !source.autoManaged &&
        !source.autoUpdate &&
        source.manualInstallOnly;
  }

  bool get _retryOffered =>
      widget.onRetryIndex != null &&
      !_notPublished &&
      (_status.failure != ManagedExtIndexFailure.none ||
          _status.provenance == ManagedExtIndexProvenance.cache ||
          _status.provenance ==
              ManagedExtIndexProvenance.bundled ||
          _status.provenance == ManagedExtIndexProvenance.none);

  void _onRetry() {
    // Cek ulang gerbang hidup + keadaan perlu + backoff
    // tepat saat ketukan; keadaan saat build tidak cukup.
    if (!_liveGate.isOpen) return;
    if (!_retryOffered) return;
    if (!_status.retryDueAt(_now)) return;
    widget.onRetryIndex?.call();
  }

  /// Aksi komunitas yang tersedia untuk satu sumber,
  /// atau null bila tidak ada aksi jujur: resmi,
  /// inkonsisten, izin belum diketahui (pasang),
  /// offline (pasang), seam tidak ada, sedang pasang.
  /// Toggle lokal tetap boleh saat offline.
  ({String label, bool isInstall, bool enable})? _actionFor(
    BuildContext context,
    HutatsuPluginExtCatalogPlanSource source,
    ManagedExtensionTvStatus status,
  ) {
    final l10n = context.l10n;
    if (source.isVerifiedOfficial || !_consistent(source)) {
      return null;
    }
    switch (status.installState) {
      case ManagedExtensionTvInstallState.installedEnabled:
        if (widget.onToggleEnabled == null) return null;
        return (
          label: l10n.managedExtActionDisable,
          isInstall: false,
          enable: false,
        );
      case ManagedExtensionTvInstallState.installedDisabled:
        if (widget.onToggleEnabled == null) return null;
        return (
          label: l10n.managedExtActionEnable,
          isInstall: false,
          enable: true,
        );
      case ManagedExtensionTvInstallState.installing:
        return null;
      case ManagedExtensionTvInstallState.notInstalled:
      case ManagedExtensionTvInstallState.updateAvailable:
      case ManagedExtensionTvInstallState.failed:
        if (widget.onInstallCommunity == null || _offline) {
          return null;
        }
        if (widget.permissionsBySourceId[source.id] == null) {
          return null;
        }
        return (
          label: switch (status.installState) {
            ManagedExtensionTvInstallState.updateAvailable =>
              l10n.managedExtActionUpdate,
            ManagedExtensionTvInstallState.failed =>
              l10n.managedExtActionRetry,
            _ => l10n.managedExtActionInstall,
          },
          isInstall: true,
          enable: true,
        );
    }
  }

  Future<void> _confirmAction(
    HutatsuPluginExtCatalogPlanSource source,
    ({String label, bool isInstall, bool enable}) action,
  ) async {
    // Cek ulang gerbang hidup + visibilitas + offline
    // tepat saat ketukan, sebelum dialog dibuka.
    final gate = _liveGate;
    if (!gate.isOpen) return;
    if (source.nsfw && !gate.adultToggle) return;
    if (action.isInstall && _offline) return;
    final l10n = context.l10n;
    final permissions = widget.permissionsBySourceId[source.id];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          action.isInstall
              ? l10n.managedExtConfirmInstallTitle
              : action.label,
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(source.label, style: AppText.headline),
              const SizedBox(height: 8),
              if (action.isInstall) ...[
                Text(l10n.managedExtCommunityWarning),
                const SizedBox(height: 8),
                Text(
                  l10n.managedExtPermissions,
                  style: AppText.headline,
                ),
                const SizedBox(height: 4),
                if (permissions == null || permissions.isEmpty)
                  Text(l10n.managedExtPermissionsNone)
                else ...[
                  if (permissions.any((p) => p.isSensitive)) ...[
                    Text(l10n.managedExtSensitiveWarning),
                    const SizedBox(height: 4),
                  ],
                  for (final permission in permissions)
                    Text(
                      '• ${managedExtensionPermissionLabel(dialogContext, permission)}'
                      '${permission.isSensitive ? ' (${l10n.managedExtPermissionSensitive})' : ''}',
                    ),
                ],
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(action.isInstall ? l10n.install : action.label),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    // Gerbang bisa berbalik selama dialog terbuka:
    // periksa ulang tepat sebelum seam dipanggil.
    final liveGate = _liveGate;
    if (!liveGate.isOpen) return;
    if (source.nsfw && !liveGate.adultToggle) return;
    if (action.isInstall) {
      if (_offline) return;
      if (widget.permissionsBySourceId[source.id] == null) return;
      widget.onInstallCommunity?.call(source);
    } else {
      widget.onToggleEnabled?.call(source, action.enable);
    }
  }

  Widget? _offlineBanner(BuildContext context) {
    // Belum terbit membuang status apa pun yang diklaim
    // seam: asal/karantina/retry tidak tampil.
    if (_notPublished) return null;
    final l10n = context.l10n;
    final status = _status;
    final lines = [
      if (_offline && !_allFailed) l10n.managedExtOffline,
      ...managedExtOfflineStatusLines(l10n, status, _now),
    ];
    final showLines = status.hasNotice && lines.isNotEmpty;
    if (!showLines && !_retryOffered) return null;
    final due = status.retryDueAt(_now);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (status.loading) ...[
            Semantics(
              label: l10n.managedExtIndexLoading,
              child: const LinearProgressIndicator(),
            ),
            const SizedBox(height: 12),
          ],
          if (showLines)
            Semantics(
              liveRegion: status.loading,
              label: lines.join('. '),
              child: Text(lines.join('\n'), style: AppText.headline),
            ),
          if (_retryOffered) ...[
            const SizedBox(height: 12),
            Semantics(
              button: true,
              enabled: due,
              label: due
                  ? l10n.managedExtRetryIndex
                  : '${l10n.managedExtRetryIndex}. '
                      '${lines.join('. ')}',
              child: OutlinedButton.icon(
                onPressed: due ? _onRetry : null,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(l10n.managedExtRetryIndex),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    HutatsuPluginExtCatalogPlanSource source,
  ) {
    final l10n = context.l10n;
    final status = widget.statuses[source.id] ??
        const ManagedExtensionTvStatus();
    final meta = <String>[
      source.isVerifiedOfficial
          ? l10n.managedExtOfficial
          : l10n.managedExtUnverified,
      for (final category in source.categories) category.wireName,
      ...source.languages,
      if (source.nsfw) '18+',
    ].join(' · ');
    final action = _actionFor(context, source, status);
    final permissionsUnknown = !source.isVerifiedOfficial &&
        _consistent(source) &&
        widget.permissionsBySourceId[source.id] == null &&
        (status.installState ==
                ManagedExtensionTvInstallState.notInstalled ||
            status.installState ==
                ManagedExtensionTvInstallState.updateAvailable ||
            status.installState ==
                ManagedExtensionTvInstallState.failed);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        container: true,
        label: '${source.label}. $meta. '
            '${managedExtensionTvStatusText(context, source, status)}',
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                source.label,
                style: AppText.headline,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Text(meta, style: AppText.caption),
              const SizedBox(height: 3),
              Text(
                managedExtensionTvStatusText(context, source, status),
                style: AppText.caption,
              ),
              if (!_consistent(source)) ...[
                const SizedBox(height: 3),
                Text(l10n.managedExtInconsistent,
                    style: AppText.caption),
              ] else if (source.isVerifiedOfficial) ...[
                const SizedBox(height: 3),
                Text(l10n.managedExtOfficialNote,
                    style: AppText.caption),
              ] else if (permissionsUnknown) ...[
                const SizedBox(height: 3),
                Text(l10n.managedExtPermissionsUnknown,
                    style: AppText.caption),
              ],
              if (action != null) ...[
                const SizedBox(height: 10),
                Semantics(
                  button: true,
                  label: '${action.label}: ${source.label}',
                  child: OutlinedButton(
                    onPressed: () => _confirmAction(source, action),
                    child: Text(action.label),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(
    BuildContext context,
    String title,
    List<HutatsuPluginExtCatalogPlanSource> sources,
  ) {
    if (sources.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 12),
          child: Semantics(
            header: true,
            child: Text(title, style: AppText.sectionTitle),
          ),
        ),
        for (final source in sources) _row(context, source),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final gate = widget.gate;
    final visible = _visible(gate);
    final query = _query.trim().toLowerCase();
    bool matches(HutatsuPluginExtCatalogPlanSource s) =>
        query.isEmpty ||
        s.label.toLowerCase().contains(query) ||
        s.categories.any(
          (c) => c.wireName.toLowerCase().contains(query),
        ) ||
        s.languages.any(
          (l) => l.toLowerCase().contains(query),
        );
    final official = [
      for (final s in visible)
        if (s.isVerifiedOfficial && matches(s)) s,
    ];
    final community = [
      for (final s in visible)
        if (!s.isVerifiedOfficial && matches(s)) s,
    ];
    final showCatalogControls =
        gate.isOpen && !_notPublished && !_allFailed;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(l10n.managedExtTitle),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
        children: [
          if (!gate.isOpen)
            Text(l10n.managedExtBlocked, style: AppText.headline)
          else ...[
            if (_notPublished)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  l10n.managedExtNotPublished,
                  style: AppText.headline,
                ),
              )
            else if (_offline && !_status.hasNotice)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  l10n.managedExtOffline,
                  style: AppText.headline,
                ),
              ),
            ?_offlineBanner(context),
            if (showCatalogControls) ...[
              Semantics(
                textField: true,
                label: l10n.managedExtPhoneSearchHint,
                child: TextField(
                  onChanged: (value) =>
                      setState(() => _query = value),
                  decoration: InputDecoration(
                    hintText: l10n.managedExtPhoneSearchHint,
                    prefixIcon: const Icon(Icons.search_rounded),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(l10n.all),
                    selected: _filter == _PhoneFilter.all,
                    onSelected: (_) =>
                        setState(() => _filter = _PhoneFilter.all),
                  ),
                  ChoiceChip(
                    label: Text(l10n.managedExtOfficialFilter),
                    selected: _filter == _PhoneFilter.official,
                    onSelected: (_) => setState(
                      () => _filter = _PhoneFilter.official,
                    ),
                  ),
                  ChoiceChip(
                    label: Text(l10n.managedExtCommunityFilter),
                    selected: _filter == _PhoneFilter.community,
                    onSelected: (_) => setState(
                      () => _filter = _PhoneFilter.community,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (official.isEmpty && community.isEmpty)
                Text(l10n.managedExtEmpty, style: AppText.headline),
              if (_filter != _PhoneFilter.community)
                _section(
                  context,
                  l10n.managedExtOfficialSection,
                  official,
                ),
              if (_filter != _PhoneFilter.official)
                _section(
                  context,
                  l10n.managedExtCommunitySection,
                  community,
                ),
            ],
          ],
        ],
      ),
    );
  }
}
