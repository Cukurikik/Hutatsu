import 'package:flutter/material.dart';

import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import '../../core/repository/repo_lifecycle.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_back_button.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../l10n/l10n.dart';
import 'managed_extension_detail_tv_screen.dart';
import 'managed_extensions_offline_status.dart';

/// Keadaan pasang satu sumber ekstensi terkelola di TV.
/// Diisi host (install manager); layar ini tidak pernah
/// mengunduh/memasang sendiri.
enum ManagedExtensionTvInstallState {
  notInstalled,
  installedEnabled,
  installedDisabled,
  updateAvailable,
  installing,
  failed,
}

/// Kesehatan sumber menurut host; [unknown] jujur bila
/// belum ada bukti, bukan diklaim sehat.
enum ManagedExtensionTvHealth {
  unknown,
  healthy,
  degraded,
  down,
  blocked,
}

/// Keadaan index katalog terkelola. Offline/belum terbit
/// dinyatakan jujur, bukan layar kosong.
enum ManagedExtensionsTvIndexState {
  ready,
  offline,
  notPublished,
}

/// Status host per sumber (kunci: id sumber rencana).
class ManagedExtensionTvStatus {
  const ManagedExtensionTvStatus({
    this.installState = ManagedExtensionTvInstallState.notInstalled,
    this.health = ManagedExtensionTvHealth.unknown,
    this.installedVersion,
    this.availableVersion,
  });

  final ManagedExtensionTvInstallState installState;
  final ManagedExtensionTvHealth health;
  final String? installedVersion;
  final String? availableVersion;

  /// Tahap instal bersama AY24 (satu enum semua permukaan).
  ExtensionInstallStage get installStage => switch (installState) {
    ManagedExtensionTvInstallState.notInstalled =>
      ExtensionInstallStage.notInstalled,
    ManagedExtensionTvInstallState.installedEnabled =>
      ExtensionInstallStage.installedEnabled,
    ManagedExtensionTvInstallState.installedDisabled =>
      ExtensionInstallStage.installedDisabled,
    ManagedExtensionTvInstallState.updateAvailable =>
      ExtensionInstallStage.updateAvailable,
    ManagedExtensionTvInstallState.installing =>
      ExtensionInstallStage.installing,
    ManagedExtensionTvInstallState.failed => ExtensionInstallStage.failed,
  };
}

/// Gerbang tampil/aksi, fail-closed secara bawaan:
/// identitas belum termuat, profil Anak, atau incognito
/// menutup seluruh katalog (nama sumber tidak tampil).
/// Sumber 18+ hanya tampil bila [adultToggle] menyala
/// dan gerbang utama terbuka.
class ManagedExtensionsTvGate {
  const ManagedExtensionsTvGate({
    this.identityLoaded = false,
    this.isKids = false,
    this.incognito = false,
    this.adultToggle = false,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;
  final bool adultToggle;

  bool get isOpen => identityLoaded && !isKids && !incognito;
}

enum _Filter { all, official, community }

/// Layar Ekstensi Terkelola TV (tahap 7.1): katalog
/// sumber dari rencana katalog terverifikasi (P13),
/// dibedakan jujur — resmi terverifikasi host terkelola
/// otomatis (tanpa tombol pasang manual, pengguna tidak
/// mengisi apa pun), komunitas selalu berlabel belum
/// terverifikasi dan hanya terpasang sesudah Select
/// pengguna sendiri. Tidak ada pemasangan otomatis
/// komunitas dalam bentuk apa pun di layar ini.
///
/// Select per baris membuka detail sumber transparan
/// (tahap 7.2) — identitas/URL index/izin per ekstensi
/// terlihat sebelum apa pun terpasang; aksi pasang/
/// toggle hanya ada di layar detail sesudah peringatan
/// izin. Pembukaan detail memeriksa ulang gerbang
/// hidup lewat [gateReader] tepat saat Select, sehingga
/// balapan ganti profil tidak bisa membuka detail.
/// Sumber yang bendera kepercayaannya tidak konsisten
/// (resmi tanpa autoManaged, komunitas mengaku otomatis)
/// tetap bisa dilihat detailnya tetapi tidak diberi
/// aksi apa pun di sana.
class ManagedExtensionsTvScreen extends StatefulWidget {
  const ManagedExtensionsTvScreen({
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

  /// Izin terdeklarasi host per id sumber untuk layar
  /// detail. Id yang tidak ada berarti izin belum
  /// diketahui: detail menyatakannya jujur dan
  /// pemasangan komunitas diblokir (fail-closed).
  final Map<String, Set<HutatsuPluginCapability>>
      permissionsBySourceId;
  final ManagedExtensionsTvGate gate;

  /// Pembaca gerbang hidup untuk cek ulang saat aksi;
  /// bawaan memakai [gate].
  final ManagedExtensionsTvGate Function()? gateReader;
  final ManagedExtensionsTvIndexState indexState;

  /// Status rantai offline index dari host: asal
  /// katalog (live/cermin/cache/bawaan), kegagalan,
  /// umur/basi, backoff retry, karantina. Bawaan
  /// tidak diketahui — layar tidak mengklaim asal.
  final ManagedExtensionsOfflineStatus offlineStatus;

  /// Retry manual rantai index milik seam fetch host.
  /// Layar hanya memicu sesudah Select pengguna,
  /// gerbang hidup terbuka, dan backoff host lewat;
  /// null = tidak ada tombol retry (bukan tombol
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
  State<ManagedExtensionsTvScreen> createState() =>
      _ManagedExtensionsTvScreenState();
}

class _ManagedExtensionsTvScreenState
    extends State<ManagedExtensionsTvScreen> {
  _Filter _filter = _Filter.all;

  /// Node fokus stabil per id sumber: memori fokus baris
  /// bertahan saat filter/status berubah (pola TV v2).
  final Map<String, FocusNode> _rowNodes = {};

  @override
  void didUpdateWidget(ManagedExtensionsTvScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ids = {for (final s in widget.sources) s.id};
    _rowNodes.removeWhere((id, node) {
      if (ids.contains(id)) return false;
      node.dispose();
      return true;
    });
  }

  @override
  void dispose() {
    for (final node in _rowNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  FocusNode _nodeFor(String id) =>
      _rowNodes.putIfAbsent(id, FocusNode.new);

  ManagedExtensionsTvGate get _liveGate =>
      widget.gateReader?.call() ?? widget.gate;

  /// Sumber yang boleh tampil: gerbang terbuka, 18+
  /// tersaring, id ganda dibuang seluruhnya (komunitas
  /// tidak bisa menyamar resmi lewat id sama).
  List<HutatsuPluginExtCatalogPlanSource> _visible(
    ManagedExtensionsTvGate gate,
  ) {
    if (!gate.isOpen) return const [];
    final counts = <String, int>{};
    for (final source in widget.sources) {
      counts[source.id] = (counts[source.id] ?? 0) + 1;
    }
    return [
      for (final source in widget.sources)
        if (counts[source.id] == 1 &&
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

  void _onSelect(HutatsuPluginExtCatalogPlanSource source) {
    // Cek ulang gerbang hidup + visibilitas tepat saat
    // Select; keadaan saat build tidak cukup. Detail
    // memeriksa ulang lagi saat build dan saat aksi.
    final gate = _liveGate;
    if (!gate.isOpen) return;
    if (source.nsfw && !gate.adultToggle) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ManagedExtensionDetailTvScreen(
          source: source,
          status: widget.statuses[source.id] ??
              const ManagedExtensionTvStatus(),
          gate: gate,
          gateReader: widget.gateReader,
          permissions: widget.permissionsBySourceId[source.id],
          indexState: widget.indexState,
          offlineStatus: widget.offlineStatus,
          nowReader: widget.nowReader,
          onInstallCommunity: widget.onInstallCommunity,
          onToggleEnabled: widget.onToggleEnabled,
        ),
      ),
    );
  }

  String? _actionHint(
    BuildContext context,
    HutatsuPluginExtCatalogPlanSource source,
  ) {
    final l10n = context.l10n;
    if (!_consistent(source)) return l10n.managedExtInconsistent;
    return l10n.managedExtDetailSelect;
  }

  DateTime get _now => widget.nowReader?.call() ?? DateTime.now();

  bool get _retryOffered =>
      widget.onRetryIndex != null &&
      widget.indexState !=
          ManagedExtensionsTvIndexState.notPublished &&
      (widget.offlineStatus.failure !=
              ManagedExtIndexFailure.none ||
          widget.offlineStatus.provenance ==
              ManagedExtIndexProvenance.cache ||
          widget.offlineStatus.provenance ==
              ManagedExtIndexProvenance.bundled ||
          widget.offlineStatus.provenance ==
              ManagedExtIndexProvenance.none);

  void _onRetry() {
    // Cek ulang gerbang hidup + backoff tepat saat
    // Select; keadaan saat build tidak cukup.
    if (!_liveGate.isOpen) return;
    if (!widget.offlineStatus.retryDueAt(_now)) return;
    widget.onRetryIndex?.call();
  }

  /// Banner status offline jujur + tombol retry
  /// D-pad. Hanya tampil bila ada yang perlu
  /// dinyatakan; katalog live segar tidak berisik,
  /// asal tak diketahui tidak dikarang.
  Widget? _offlineBanner(
    BuildContext context, {
    required bool autofocusRetry,
  }) {
    final l10n = context.l10n;
    final status = widget.offlineStatus;
    final lines = [
      if (widget.indexState ==
          ManagedExtensionsTvIndexState.offline)
        l10n.managedExtOffline,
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
          if (showLines)
            Semantics(
              liveRegion: status.loading,
              label: lines.join('. '),
              child: Text(
                lines.join('\n'),
                style: AppText.headline,
              ),
            ),
          if (_retryOffered) ...[
            const SizedBox(height: 12),
            TvListFocusable(
              autofocus: autofocusRetry,
              semanticLabel: due
                  ? l10n.managedExtRetryIndex
                  : '${l10n.managedExtRetryIndex}. '
                      '${lines.join('. ')}',
              onTap: _onRetry,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: due
                      ? AppColors.surface2
                      : AppColors.surface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  l10n.managedExtRetryIndex,
                  style: AppText.headline,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(
    BuildContext context,
    _Filter filter,
    String label, {
    bool autofocus = false,
  }) {
    final selected = _filter == filter;
    return TvListFocusable(
      autofocus: autofocus,
      semanticLabel: label,
      onTap: () => setState(() => _filter = filter),
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.surface2 : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(label, style: AppText.headline),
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
    final hint = _actionHint(context, source);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TvListFocusable(
        focusNode: _nodeFor(source.id),
        semanticLabel: '${source.label}. $meta. '
            '${managedExtensionTvStatusText(context, source, status)}',
        onTap: () => _onSelect(source),
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(source.label, style: AppText.headline),
              const SizedBox(height: 3),
              Text(meta, style: AppText.caption),
              const SizedBox(height: 3),
              Text(
                managedExtensionTvStatusText(context, source, status),
                style: AppText.caption,
              ),
              if (hint != null) ...[
                const SizedBox(height: 3),
                Text(hint, style: AppText.caption),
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
          child: Text(title, style: AppText.sectionTitle),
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
    final official = [
      for (final s in visible)
        if (s.isVerifiedOfficial) s,
    ];
    final community = [
      for (final s in visible)
        if (!s.isVerifiedOfficial) s,
    ];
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
                    TvBackButton(autofocus: !gate.isOpen),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        l10n.managedExtTitle,
                        style: AppText.largeTitle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: FocusTraversalGroup(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(48, 12, 48, 48),
                  children: [
                    if (!gate.isOpen)
                      Text(
                        l10n.managedExtBlocked,
                        style: AppText.headline,
                      )
                    else ...[
                      if (widget.indexState ==
                          ManagedExtensionsTvIndexState
                              .notPublished)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(
                            l10n.managedExtNotPublished,
                            style: AppText.headline,
                          ),
                        )
                      else if (widget.indexState ==
                              ManagedExtensionsTvIndexState
                                  .offline &&
                          !widget.offlineStatus.hasNotice)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(
                            l10n.managedExtOffline,
                            style: AppText.headline,
                          ),
                        ),
                      // Katalog kosong + retry tersedia:
                      // fokus awal ke retry, bukan chip
                      // filter katalog kosong. Satu
                      // autofocus saja (pola TV).
                      ?_offlineBanner(
                        context,
                        autofocusRetry:
                            visible.isEmpty && _retryOffered,
                      ),
                      Row(
                        children: [
                          _chip(
                            context,
                            _Filter.all,
                            l10n.all,
                            autofocus:
                                !(visible.isEmpty && _retryOffered),
                          ),
                          const SizedBox(width: 12),
                          _chip(
                            context,
                            _Filter.official,
                            l10n.managedExtOfficialFilter,
                          ),
                          const SizedBox(width: 12),
                          _chip(
                            context,
                            _Filter.community,
                            l10n.managedExtCommunityFilter,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (visible.isEmpty &&
                          !widget.offlineStatus.allFailed)
                        Text(
                          l10n.managedExtEmpty,
                          style: AppText.headline,
                        ),
                      if (_filter != _Filter.community)
                        _section(
                          context,
                          l10n.managedExtOfficialSection,
                          official,
                        ),
                      if (_filter != _Filter.official)
                        _section(
                          context,
                          l10n.managedExtCommunitySection,
                          community,
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Teks status pasang/kesehatan/versi satu sumber,
/// dipakai baris katalog dan layar detail supaya
/// keduanya tidak pernah berbeda cerita.
String managedExtensionTvStatusText(
  BuildContext context,
  HutatsuPluginExtCatalogPlanSource source,
  ManagedExtensionTvStatus status,
) {
  final l10n = context.l10n;
  final parts = <String>[
    switch (status.installState) {
      ManagedExtensionTvInstallState.notInstalled =>
        source.isVerifiedOfficial
            ? l10n.managedExtAutoManaged
            : l10n.managedExtNotInstalled,
      ManagedExtensionTvInstallState.installedEnabled =>
        l10n.managedExtEnabled,
      ManagedExtensionTvInstallState.installedDisabled =>
        l10n.managedExtDisabled,
      ManagedExtensionTvInstallState.updateAvailable =>
        l10n.updateAvailable,
      ManagedExtensionTvInstallState.installing =>
        l10n.managedExtInstalling,
      ManagedExtensionTvInstallState.failed =>
        l10n.managedExtFailed,
    },
    switch (status.health) {
      ManagedExtensionTvHealth.unknown =>
        l10n.managedExtHealthUnknown,
      ManagedExtensionTvHealth.healthy =>
        l10n.managedExtHealthHealthy,
      ManagedExtensionTvHealth.degraded =>
        l10n.managedExtHealthDegraded,
      ManagedExtensionTvHealth.down => l10n.managedExtHealthDown,
      ManagedExtensionTvHealth.blocked =>
        l10n.managedExtHealthBlocked,
    },
    if (status.installedVersion != null)
      'v${status.installedVersion}',
    if (status.availableVersion != null &&
        status.installState ==
            ManagedExtensionTvInstallState.updateAvailable)
      '→ v${status.availableVersion}',
  ];
  return parts.join(' · ');
}
