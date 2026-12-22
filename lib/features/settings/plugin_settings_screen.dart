import 'package:flutter/material.dart';

import '../../core/app_config.dart';
import '../../core/di/injector.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import '../../core/hutatsu_plugin/install/hutatsu_plugin_install_io.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/app_dialog.dart';
import '../../core/ui/settings_widgets.dart';
import '../../l10n/l10n.dart';

/// Konteks profil untuk layar plugin: gate context fondasi
/// + kunci profil pemilik sakelar aktif/nonaktif.
class PluginSettingsContext {
  const PluginSettingsContext({
    required this.gateContext,
    required this.profileKey,
  });

  final HutatsuPluginGateContext gateContext;

  /// Kunci per akun+profil (id profil saja bertabrakan
  /// antar akun, pola yang sama dengan identitas torrent).
  final String profileKey;

  // Gate umur dihapus total (perintah owner): hanya
  // identity belum termuat + incognito fail-closed.
  bool get blocked =>
      !gateContext.identityLoaded || gateContext.isIncognito;
}

typedef PluginSettingsContextProvider = PluginSettingsContext Function();

PluginSettingsContext _defaultContext() {
  if (!sl.isRegistered<ViewerProfileStore>()) {
    return PluginSettingsContext(
      gateContext: HutatsuPluginGateContext(
        identityLoaded: false,
        isKids: false, // gate umur dihapus
        isIncognito: IncognitoMode.on,
        adultToggle18: false,
        currentAppVersion: kAppVersion,
      ),
      profileKey: '',
    );
  }
  final store = sl<ViewerProfileStore>();
  return PluginSettingsContext(
    gateContext: HutatsuPluginGateContext(
      identityLoaded: store.isLoadedForCurrentUser,
      isKids: false, // gate umur dihapus; identity/incognito tetap
      isIncognito: IncognitoMode.on,
      // Gate umur dihapus total owner: tidak ada
      // sakelar 18+ yang mengunci plugin.
      adultToggle18: true,
      currentAppVersion: kAppVersion,
    ),
    profileKey: '${store.ownerKey}:${store.dataProfileId}',
  );
}

/// Layar Plugin di Settings: daftar terpasang (status,
/// provenance, jenis, versi), tambah dari index,
/// sideload manual dengan peringatan, detail izin per
/// kemampuan sebelum consent, aktif/nonaktif per profil,
/// uninstall. Jujur: plugin terpasang belum dijalankan.
class PluginSettingsScreen extends StatefulWidget {
  const PluginSettingsScreen({
    super.key,
    this.manager,
    this.contextProvider,
  });

  /// Injeksi untuk test; produksi membangun manager nyata
  /// (Hive + file artefak + fetcher https publik).
  final HutatsuPluginInstallManager? manager;
  final PluginSettingsContextProvider? contextProvider;

  @override
  State<PluginSettingsScreen> createState() =>
      _PluginSettingsScreenState();
}

class _PluginSettingsScreenState extends State<PluginSettingsScreen> {
  late final HutatsuPluginInstallManager _manager =
      widget.manager ??
      HutatsuPluginInstallManager(
        store: HutatsuPluginHiveInstallStore(),
        artifacts: HutatsuPluginFileArtifactStore(),
        fetcher: HutatsuPluginDioFetcher(),
      );

  HutatsuPluginInstallState? _state;
  bool _busy = false;

  PluginSettingsContext get _context =>
      (widget.contextProvider ?? _defaultContext)();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final state = await _manager.load();
    // Sapu artefak yatim hanya bila dokumen utuh;
    // manager menolak menyapu dokumen korup.
    if (state.droppedRecords == 0) {
      await _manager.cleanupOrphanArtifacts();
    }
    if (!mounted) return;
    setState(() => _state = state);
  }

  String _hostOf(String url) => Uri.tryParse(url)?.host ?? url;

  String _pathOf(String url) {
    final path = Uri.tryParse(url)?.path ?? '';
    return path.isEmpty ? '/' : path;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(
    Future<HutatsuPluginInstallResult> Function() operation,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await operation();
      await _reload();
      if (!result.isOk && mounted) {
        _showMessage(_resultMessage(context.l10n, result));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _resultMessage(
    AppLocalizations l10n,
    HutatsuPluginInstallResult result,
  ) {
    return switch (result.decision) {
      HutatsuPluginInstallDecision.ok => l10n.pluginInstalledBadge,
      HutatsuPluginInstallDecision.alreadyInstalled =>
        l10n.pluginAlreadyInstalled,
      HutatsuPluginInstallDecision.notInstalled =>
        l10n.pluginNotInstalled,
      HutatsuPluginInstallDecision.tooManyPlugins => l10n.pluginTooMany,
      HutatsuPluginInstallDecision.noChange => l10n.pluginNoChange,
      HutatsuPluginInstallDecision.updateConsentRequired =>
        l10n.pluginConsentNeeded,
      HutatsuPluginInstallDecision.invalidIndexUrl =>
        l10n.pluginUrlRejected,
      HutatsuPluginInstallDecision.indexRejected =>
        l10n.pluginIndexInvalid,
      HutatsuPluginInstallDecision.fetchFailed =>
        l10n.pluginFetchFailed,
      HutatsuPluginInstallDecision.storeCorrupt =>
        l10n.pluginStoreCorrupt,
      HutatsuPluginInstallDecision.gateRejected => _gateMessage(
        l10n,
        result.gateDecision,
      ),
      _ => l10n.pluginGateRejected,
    };
  }

  String _gateMessage(
    AppLocalizations l10n,
    HutatsuPluginGateDecision? decision,
  ) {
    return switch (decision) {
      HutatsuPluginGateDecision.incognito =>
        l10n.pluginIncognitoBlocked,
      HutatsuPluginGateDecision.identityNotLoaded =>
        l10n.pluginIdentityBlocked,
      HutatsuPluginGateDecision.nsfwNeedsAdultToggle =>
        l10n.pluginAdultToggleNeeded,
      HutatsuPluginGateDecision.hashMismatch ||
      HutatsuPluginGateDecision.sideloadHashMismatch =>
        l10n.pluginHashMismatch,
      HutatsuPluginGateDecision.sideloadHashMissing ||
      HutatsuPluginGateDecision.sideloadHashMalformed =>
        l10n.pluginSideloadHashNeeded,
      HutatsuPluginGateDecision.manifestInvalid =>
        l10n.pluginManifestInvalid,
      HutatsuPluginGateDecision.appVersionTooOld =>
        l10n.pluginVersionTooOld,
      HutatsuPluginGateDecision.nonHttpsUrl ||
      HutatsuPluginGateDecision.privateHost ||
      HutatsuPluginGateDecision.blacklistedHost ||
      HutatsuPluginGateDecision.nonCanonicalUrl =>
        l10n.pluginUrlRejected,
      HutatsuPluginGateDecision.sensitiveCapabilityNotApproved ||
      HutatsuPluginGateDecision.consentBindingMissing ||
      HutatsuPluginGateDecision.consentBindingMismatch =>
        l10n.pluginConsentNeeded,
      _ => l10n.pluginGateRejected,
    };
  }

  IconData _kindIcon(HutatsuPluginKind kind) => switch (kind) {
    HutatsuPluginKind.extension => Icons.extension_outlined,
    HutatsuPluginKind.player => Icons.play_circle_outline,
    HutatsuPluginKind.reader => Icons.menu_book_outlined,
    HutatsuPluginKind.metadata => Icons.info_outline_rounded,
    HutatsuPluginKind.sync => Icons.sync_rounded,
    HutatsuPluginKind.download => Icons.download_outlined,
    HutatsuPluginKind.cast => Icons.cast_outlined,
    HutatsuPluginKind.notification => Icons.notifications_outlined,
    HutatsuPluginKind.profileSecurity => Icons.lock_outline_rounded,
  };

  String _kindLabel(AppLocalizations l10n, HutatsuPluginKind kind) =>
      switch (kind) {
        HutatsuPluginKind.extension => l10n.pluginKindExtension,
        HutatsuPluginKind.player => l10n.pluginKindPlayer,
        HutatsuPluginKind.reader => l10n.pluginKindReader,
        HutatsuPluginKind.metadata => l10n.pluginKindMetadata,
        HutatsuPluginKind.sync => l10n.pluginKindSync,
        HutatsuPluginKind.download => l10n.pluginKindDownload,
        HutatsuPluginKind.cast => l10n.pluginKindCast,
        HutatsuPluginKind.notification => l10n.pluginKindNotification,
        HutatsuPluginKind.profileSecurity =>
          l10n.pluginKindProfileSecurity,
      };

  String _provenanceLabel(
    AppLocalizations l10n,
    HutatsuPluginProvenance provenance,
  ) => switch (provenance) {
    HutatsuPluginProvenance.official => l10n.pluginProvenanceOfficial,
    HutatsuPluginProvenance.community =>
      l10n.pluginProvenanceCommunity,
    HutatsuPluginProvenance.sideload => l10n.pluginProvenanceSideload,
  };

  String _capabilityLabel(
    AppLocalizations l10n,
    HutatsuPluginCapability capability,
  ) => switch (capability) {
    HutatsuPluginCapability.catalogProvide =>
      l10n.pluginCapCatalogProvide,
    HutatsuPluginCapability.searchProvide =>
      l10n.pluginCapSearchProvide,
    HutatsuPluginCapability.mediaResolve =>
      l10n.pluginCapMediaResolve,
    HutatsuPluginCapability.playbackProvide =>
      l10n.pluginCapPlaybackProvide,
    HutatsuPluginCapability.subtitleProvide =>
      l10n.pluginCapSubtitleProvide,
    HutatsuPluginCapability.chapterProvide =>
      l10n.pluginCapChapterProvide,
    HutatsuPluginCapability.pageProvide => l10n.pluginCapPageProvide,
    HutatsuPluginCapability.ttsProvide => l10n.pluginCapTtsProvide,
    HutatsuPluginCapability.dictionaryProvide =>
      l10n.pluginCapDictionaryProvide,
    HutatsuPluginCapability.readingModeProvide =>
      l10n.pluginCapReadingModeProvide,
    HutatsuPluginCapability.metadataProvide =>
      l10n.pluginCapMetadataProvide,
    HutatsuPluginCapability.syncRead => l10n.pluginCapSyncRead,
    HutatsuPluginCapability.syncWrite => l10n.pluginCapSyncWrite,
    HutatsuPluginCapability.trackerSyncProvide =>
      l10n.pluginCapTrackerSyncProvide,
    HutatsuPluginCapability.backupProvide =>
      l10n.pluginCapBackupProvide,
    HutatsuPluginCapability.networkFetch =>
      l10n.pluginCapNetworkFetch,
    HutatsuPluginCapability.ownStorage => l10n.pluginCapOwnStorage,
    HutatsuPluginCapability.downloadWrite =>
      l10n.pluginCapDownloadWrite,
    HutatsuPluginCapability.notificationShow =>
      l10n.pluginCapNotificationShow,
    HutatsuPluginCapability.downloadPolicyProvide =>
      l10n.pluginCapDownloadPolicyProvide,
    HutatsuPluginCapability.castProvide => l10n.pluginCapCastProvide,
    HutatsuPluginCapability.notificationPolicyProvide =>
      l10n.pluginCapNotificationPolicyProvide,
    HutatsuPluginCapability.lockPolicyProvide =>
      l10n.pluginCapLockPolicyProvide,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pluginContext = _context;
    final gate = pluginContext.gateContext;
    final state = _state;
    // Record NSFW tidak terlihat sama sekali pada
    // konteks incognito/identitas belum termuat.
    // Plugin tersembunyi (NSFW di konteks terblokir)
    // tidak diumumkan sama sekali: banner/teks kosong
    // khusus akan membocorkan keberadaannya.
    final visible = state?.visibleRecords(gate) ?? const [];
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(l10n.plugins),
      body: ListView(
        clipBehavior: Clip.none,
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: [
          _Banner(icon: Icons.info_outline_rounded, text: l10n.pluginNotRunningYet),
          if (!gate.identityLoaded)
            _Banner(
              icon: Icons.lock_outline_rounded,
              text: l10n.pluginIdentityBlocked,
            )
          else if (gate.isIncognito)
            _Banner(
              icon: Icons.visibility_off_outlined,
              text: l10n.pluginIncognitoBlocked,
            ),
          if ((state?.droppedRecords ?? 0) > 0)
            _Banner(
              icon: Icons.warning_amber_rounded,
              text: l10n.pluginStoreCorrupt,
            ),
          if (_busy)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              child: Row(
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  Text(l10n.pluginWorking, style: AppText.caption),
                ],
              ),
            ),
          SettingsSectionLabel(l10n.plugins),
          SettingsCard(
            children: [
              if (state == null || visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.extension_off_outlined,
                        size: 19,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          l10n.pluginInstalledEmpty,
                          style: AppText.body,
                        ),
                      ),
                    ],
                  ),
                )
              else
                for (var i = 0; i < visible.length; i++)
                  _recordTile(
                    l10n,
                    pluginContext,
                    visible[i],
                    autofocus: i == 0,
                  ),
            ],
          ),
          const SizedBox(height: 16),
          SettingsCard(
            children: [
              SettingsTile(
                icon: Icons.verified_outlined,
                title: l10n.pluginOfficialRepo,
                subtitle: l10n.pluginOfficialRepoSubtitle,
                autofocus: state == null || visible.isEmpty,
                onTap: pluginContext.blocked || _busy
                    ? null
                    : () =>
                        _addFromIndexUrl(hutatsuPluginOfficialIndexUrl),
              ),
              SettingsTile(
                icon: Icons.cloud_download_outlined,
                title: l10n.pluginAddFromIndex,
                onTap: pluginContext.blocked || _busy
                    ? null
                    : _addFromIndex,
              ),
              SettingsTile(
                icon: Icons.upload_file_outlined,
                title: l10n.pluginSideload,
                onTap: pluginContext.blocked || _busy
                    ? null
                    : _sideload,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _recordTile(
    AppLocalizations l10n,
    PluginSettingsContext pluginContext,
    HutatsuPluginInstalledRecord record, {
    bool autofocus = false,
  }) {
    final manifest = record.manifest;
    final active = _manager.isActiveFor(
      record,
      profileId: pluginContext.profileKey,
      context: pluginContext.gateContext,
    );
    final enabledHere = record.enabledProfileIds.contains(
      pluginContext.profileKey,
    );
    final subtitle = [
      'v${manifest.version}',
      _kindLabel(l10n, manifest.kind),
      _provenanceLabel(l10n, record.provenance),
      if (manifest.nsfw) l10n.pluginNsfwBadge,
      active ? l10n.pluginEnableForProfile : l10n.pluginDisabled,
    ].join(' · ');
    return SettingsTile(
      icon: _kindIcon(manifest.kind),
      title: manifest.name,
      subtitle: subtitle,
      subtitleMaxLines: 2,
      autofocus: autofocus,
      onTap: () => _showDetail(record),
      trailing: Switch.adaptive(
        value: enabledHere,
        activeTrackColor: AppColors.accent,
        activeThumbColor: AppColors.textPrimary,
        inactiveTrackColor: AppColors.surface2,
        inactiveThumbColor: AppColors.textSecondary,
        // Menonaktifkan selalu boleh; mengaktifkan
        // terblokir untuk incognito/identitas.
        onChanged: _busy || (pluginContext.blocked && !enabledHere)
            ? null
            : (value) => _run(
                () => _manager.setEnabled(
                  pluginId: record.id,
                  profileId: pluginContext.profileKey,
                  enabled: value,
                  context: pluginContext.gateContext,
                ),
              ),
      ),
    );
  }

  Future<void> _showDetail(HutatsuPluginInstalledRecord record) async {
    final l10n = context.l10n;
    final pluginContext = _context;
    // Detail record NSFW terkunci pada konteks
    // terblokir, walau daftar sudah menyembunyikannya
    // (konteks bisa berubah sesudah daftar tampil).
    if (!hutatsuPluginRecordVisibleInContext(
      record,
      pluginContext.gateContext,
    )) {
      _showMessage(
        _gateMessage(
          l10n,
          !pluginContext.gateContext.identityLoaded
              ? HutatsuPluginGateDecision.identityNotLoaded
              : HutatsuPluginGateDecision.incognito,
        ),
      );
      return;
    }
    final manifest = record.manifest;
    final enabledHere = record.enabledProfileIds.contains(
      pluginContext.profileKey,
    );
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(manifest.name),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _DetailRow(
                label: l10n.pluginDetailVersion,
                value: manifest.version,
              ),
              _DetailRow(
                label: l10n.pluginDetailKind,
                value: _kindLabel(l10n, manifest.kind),
              ),
              _DetailRow(
                label: l10n.pluginDetailSource,
                value: _provenanceLabel(l10n, record.provenance),
              ),
              _DetailRow(
                label: l10n.pluginDetailAuthor,
                value: manifest.author ?? l10n.pluginUnknownAuthor,
              ),
              if (record.indexUrl != null)
                _DetailRow(
                  label: l10n.pluginDetailIndexSource,
                  value: record.indexUrl!,
                ),
              if (manifest.homepageUrl != null)
                _DetailRow(
                  label: l10n.pluginDetailHomepage,
                  value: manifest.homepageUrl!,
                ),
              _DetailRow(
                label: l10n.pluginDetailArtifactHost,
                value: _hostOf(manifest.artifactUrl),
              ),
              _DetailRow(
                label: l10n.pluginDetailArtifactPath,
                value: _pathOf(manifest.artifactUrl),
              ),
              _DetailRow(
                label: l10n.pluginDetailEntryHost,
                value: _hostOf(manifest.entryUrl),
              ),
              _DetailRow(
                label: l10n.pluginDetailEntryPath,
                value: _pathOf(manifest.entryUrl),
              ),
              const SizedBox(height: 12),
              Text(l10n.pluginConsentTitle, style: AppText.headline),
              const SizedBox(height: 4),
              for (final capability in manifest.capabilities)
                Text(
                  capability.isSensitive
                      ? '${_capabilityLabel(l10n, capability)} '
                            '(${l10n.pluginSensitive})'
                      : _capabilityLabel(l10n, capability),
                  style: AppText.caption,
                ),
              const SizedBox(height: 12),
              _DetailRow(
                label: l10n.pluginDetailManifestHash,
                value: record.manifestSha256,
                mono: true,
              ),
              _DetailRow(
                label: l10n.pluginDetailArtifactHash,
                value: manifest.sha256,
                mono: true,
              ),
              _DetailRow(
                label: l10n.pluginDetailEntryHash,
                value: record.entrySha256,
                mono: true,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            // Uninstall terkunci pada konteks terblokir;
            // menonaktifkan tetap boleh.
            onPressed: pluginContext.blocked
                ? null
                : () => Navigator.of(dialogContext).pop('uninstall'),
            child: Text(l10n.uninstall),
          ),
          TextButton(
            onPressed: pluginContext.blocked && !enabledHere
                ? null
                : () => Navigator.of(dialogContext).pop('toggle'),
            child: Text(
              enabledHere ? l10n.pluginDisableAction : l10n.enable,
            ),
          ),
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'toggle') {
      await _run(
        () => _manager.setEnabled(
          pluginId: record.id,
          profileId: pluginContext.profileKey,
          enabled: !enabledHere,
          context: pluginContext.gateContext,
        ),
      );
    } else if (action == 'uninstall') {
      final confirmTitle = l10n.pluginUninstallTitle;
      final confirmed = await AppDialog.confirm(
        context,
        title: confirmTitle,
        message: l10n.pluginUninstallBody,
        confirmLabel: l10n.uninstall,
        destructive: true,
      );
      if (confirmed) {
        await _run(
          () => _manager.uninstall(
            record.id,
            context: _context.gateContext,
          ),
        );
      }
    }
  }

  Future<void> _addFromIndex() async {
    final indexUrl = await showDialog<String>(
      context: context,
      builder: (_) => const _IndexUrlDialog(),
    );
    if (!mounted || indexUrl == null || indexUrl.isEmpty) return;
    await _addFromIndexUrl(indexUrl);
  }

  /// Preview + pilih + consent dari satu index URL.
  /// Tile repo resmi dan dialog URL community memakai
  /// jalur yang sama persis: gate incognito/
  /// identitas, provenance (official hanya untuk URL
  /// index bawaan), dan consent tidak berbeda.
  Future<void> _addFromIndexUrl(String indexUrl) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    final preview = await _manager.previewIndex(
      indexUrl,
      _context.gateContext,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!preview.isOk) {
      _showMessage(
        _resultMessage(
          l10n,
          HutatsuPluginInstallResult(
            preview.decision,
            gateDecision: preview.gateDecision,
            indexReject: preview.indexReject,
            manifestReject: preview.manifestReject,
            fetchFailure: preview.fetchFailure,
          ),
        ),
      );
      return;
    }
    final chosen = await showDialog<HutatsuPluginManifest>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.pluginChooseFromIndex),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_provenanceLabel(l10n, _manager.provenanceForIndex(preview.indexUrl!))}'
                ' · ${preview.indexUrl}',
                style: AppText.caption,
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.builder(
            shrinkWrap: true,
            itemCount: preview.plugins.length,
            itemBuilder: (itemContext, index) {
              final manifest = preview.plugins[index];
              final installed = _state?.byId(manifest.id);
              final badge = installed == null
                  ? ''
                  : installed.manifest.version == manifest.version
                  ? ' · ${l10n.pluginInstalledBadge}'
                  : ' · ${l10n.pluginUpdateBadge}';
              return ListTile(
                autofocus: index == 0,
                leading: Icon(_kindIcon(manifest.kind)),
                title: Text(manifest.name),
                subtitle: Text(
                  'v${manifest.version} · '
                  '${_kindLabel(l10n, manifest.kind)} · '
                  '${manifest.author ?? l10n.pluginUnknownAuthor} · '
                  '${_hostOf(manifest.artifactUrl)}'
                  '${manifest.nsfw ? ' · ${l10n.pluginNsfwBadge}' : ''}'
                  '$badge',
                ),
                onTap: () => Navigator.of(dialogContext).pop(manifest),
              );
            },
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
        ],
      ),
    );
    if (!mounted || chosen == null) return;
    final installed = _state?.byId(chosen.id);
    final consent = await _askConsent(
      chosen,
      isUpdate: installed != null,
      provenance: _manager.provenanceForIndex(preview.indexUrl!),
      indexUrl: preview.indexUrl,
    );
    if (!mounted || consent == null) return;
    await _run(
      () => installed == null
          ? _manager.installFromIndex(
              manifest: chosen,
              indexUrl: preview.indexUrl!,
              approvedCapabilities: consent.approved,
              context: _context.gateContext,
              consentProfileId: _context.profileKey,
            )
          : _manager.updateFromIndex(
              manifest: chosen,
              indexUrl: preview.indexUrl!,
              approvedCapabilities: consent.approved,
              explicitConsent: consent.updateAcknowledged,
              context: _context.gateContext,
              consentProfileId: _context.profileKey,
            ),
    );
  }

  Future<void> _sideload() async {
    final l10n = context.l10n;
    final submission = await showDialog<_SideloadSubmission>(
      context: context,
      builder: (_) => const _SideloadDialog(),
    );
    if (!mounted || submission == null) return;
    final rawManifest = submission.rawManifest;
    final expectedHash = submission.expectedHash;
    final acknowledged = submission.acknowledged;
    final parsed = hutatsuPluginParseManifest(rawManifest);
    final manifest = parsed.manifest;
    if (manifest == null) {
      _showMessage(l10n.pluginManifestInvalid);
      return;
    }
    if (expectedHash.isEmpty) {
      _showMessage(l10n.pluginSideloadHashNeeded);
      return;
    }
    final installed = _state?.byId(manifest.id);
    final consent = await _askConsent(
      manifest,
      isUpdate: installed != null,
      provenance: HutatsuPluginProvenance.sideload,
      indexUrl: null,
    );
    if (!mounted || consent == null) return;
    await _run(
      () => installed == null
          ? _manager.sideload(
              manifest: manifest,
              approvedCapabilities: consent.approved,
              context: _context.gateContext,
              warningAcknowledged: acknowledged,
              explicitConsent: true,
              expectedSha256: expectedHash,
              consentProfileId: _context.profileKey,
            )
          : _manager.updateViaSideload(
              manifest: manifest,
              approvedCapabilities: consent.approved,
              context: _context.gateContext,
              warningAcknowledged: acknowledged,
              explicitConsent: consent.updateAcknowledged,
              expectedSha256: expectedHash,
              consentProfileId: _context.profileKey,
            ),
    );
  }

  Future<_Consent?> _askConsent(
    HutatsuPluginManifest manifest, {
    required bool isUpdate,
    required HutatsuPluginProvenance provenance,
    required String? indexUrl,
  }) {
    final l10n = context.l10n;
    final approved = <HutatsuPluginCapability>{};
    var updateAcknowledged = false;
    return showDialog<_Consent>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (builderContext, setDialogState) {
          final sensitive = manifest.sensitiveCapabilities;
          final canConfirm =
              approved.containsAll(sensitive) &&
              (!isUpdate || updateAcknowledged);
          return AlertDialog(
            title: Text('${l10n.pluginConsentTitle}: ${manifest.name}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'v${manifest.version} · '
                    '${_kindLabel(l10n, manifest.kind)}'
                    '${manifest.nsfw ? ' · ${l10n.pluginNsfwBadge}' : ''}',
                    style: AppText.caption,
                  ),
                  const SizedBox(height: 8),
                  // Identitas sumber persis yang disetujui:
                  // author, provenance, index, dan host
                  // artefak/entry — bukan nama plugin saja.
                  _DetailRow(
                    label: l10n.pluginDetailAuthor,
                    value: manifest.author ?? l10n.pluginUnknownAuthor,
                  ),
                  _DetailRow(
                    label: l10n.pluginDetailSource,
                    value: _provenanceLabel(l10n, provenance),
                  ),
                  if (indexUrl != null)
                    _DetailRow(
                      label: l10n.pluginDetailIndexSource,
                      value: indexUrl,
                    ),
                  if (manifest.homepageUrl != null)
                    _DetailRow(
                      label: l10n.pluginDetailHomepage,
                      value: manifest.homepageUrl!,
                    ),
                  _DetailRow(
                    label: l10n.pluginDetailArtifactHost,
                    value: _hostOf(manifest.artifactUrl),
                  ),
                  _DetailRow(
                    label: l10n.pluginDetailArtifactPath,
                    value: _pathOf(manifest.artifactUrl),
                  ),
                  _DetailRow(
                    label: l10n.pluginDetailEntryHost,
                    value: _hostOf(manifest.entryUrl),
                  ),
                  _DetailRow(
                    label: l10n.pluginDetailEntryPath,
                    value: _pathOf(manifest.entryUrl),
                  ),
                  Text(l10n.pluginConsentBody, style: AppText.caption),
                  const SizedBox(height: 8),
                  for (final capability in manifest.capabilities)
                    if (capability.isSensitive)
                      CheckboxListTile(
                        value: approved.contains(capability),
                        onChanged: (value) => setDialogState(() {
                          if (value ?? false) {
                            approved.add(capability);
                          } else {
                            approved.remove(capability);
                          }
                        }),
                        title: Text(
                          '${_capabilityLabel(l10n, capability)} '
                          '(${l10n.pluginSensitive})',
                        ),
                        subtitle: Text(
                          '${HutatsuSensitivePermissionInfo(capability).purposeId} '
                          '${HutatsuSensitivePermissionInfo(capability).riskId} '
                          '${HutatsuSensitivePermissionInfo(capability).retentionId} '
                          '${HutatsuSensitivePermissionInfo(capability).quotaId}',
                          style: AppText.caption,
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                      )
                    else
                      ListTile(
                        leading: const Icon(Icons.check_rounded),
                        title: Text(_capabilityLabel(l10n, capability)),
                        contentPadding: EdgeInsets.zero,
                      ),
                  if (isUpdate)
                    CheckboxListTile(
                      value: updateAcknowledged,
                      onChanged: (value) => setDialogState(
                        () => updateAcknowledged = value ?? false,
                      ),
                      title: Text(l10n.pluginUpdateConsentAck),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                    ),
                  if (!approved.containsAll(sensitive))
                    Text(
                      l10n.pluginConsentNeeded,
                      style: AppText.caption.copyWith(
                        color: AppColors.warning,
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                // Fokus awal D-pad di Batal (arah aman).
                autofocus: true,
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.cancel),
              ),
              TextButton(
                onPressed: canConfirm
                    ? () => Navigator.of(dialogContext).pop(
                        _Consent(
                          approved: {...approved},
                          updateAcknowledged: updateAcknowledged,
                        ),
                      )
                    : null,
                child: Text(isUpdate ? l10n.update : l10n.install),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Consent {
  const _Consent({
    required this.approved,
    required this.updateAcknowledged,
  });

  final Set<HutatsuPluginCapability> approved;
  final bool updateAcknowledged;
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: AppText.caption)),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.mono = false,
  });

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppText.caption.copyWith(
              color: AppColors.textTertiary,
            ),
          ),
          SelectableText(
            value,
            style: mono
                ? AppText.caption.copyWith(fontFamily: 'monospace')
                : AppText.body,
          ),
        ],
      ),
    );
  }
}

/// Dialog URL index; memiliki controller-nya sendiri
/// supaya dispose terjadi sesudah animasi keluar selesai.
class _IndexUrlDialog extends StatefulWidget {
  const _IndexUrlDialog();

  @override
  State<_IndexUrlDialog> createState() => _IndexUrlDialogState();
}

class _IndexUrlDialogState extends State<_IndexUrlDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.pluginAddFromIndex),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.url,
        autocorrect: false,
        decoration: InputDecoration(labelText: l10n.pluginIndexUrlLabel),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop(_controller.text.trim()),
          child: Text(l10n.pluginFetchIndex),
        ),
      ],
    );
  }
}

class _SideloadSubmission {
  const _SideloadSubmission({
    required this.rawManifest,
    required this.expectedHash,
    required this.acknowledged,
  });

  final String rawManifest;
  final String expectedHash;
  final bool acknowledged;
}

/// Dialog sideload: peringatan + tempel manifest + hash
/// eksplisit + pengakuan risiko wajib sebelum lanjut.
class _SideloadDialog extends StatefulWidget {
  const _SideloadDialog();

  @override
  State<_SideloadDialog> createState() => _SideloadDialogState();
}

class _SideloadDialogState extends State<_SideloadDialog> {
  final TextEditingController _manifestController =
      TextEditingController();
  final TextEditingController _hashController = TextEditingController();
  bool _acknowledged = false;

  @override
  void dispose() {
    _manifestController.dispose();
    _hashController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.pluginSideload),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.pluginSideloadWarning, style: AppText.caption),
            const SizedBox(height: 12),
            TextField(
              controller: _manifestController,
              autofocus: true,
              minLines: 4,
              maxLines: 8,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: l10n.pluginManifestPasteLabel,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _hashController,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: l10n.pluginExpectedHashLabel,
              ),
            ),
            CheckboxListTile(
              value: _acknowledged,
              onChanged: (value) =>
                  setState(() => _acknowledged = value ?? false),
              title: Text(l10n.pluginSideloadAck),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: _acknowledged
              ? () => Navigator.of(context).pop(
                  _SideloadSubmission(
                    rawManifest: _manifestController.text,
                    expectedHash: _hashController.text
                        .trim()
                        .toLowerCase(),
                    acknowledged: _acknowledged,
                  ),
                )
              : null,
          child: Text(l10n.next),
        ),
      ],
    );
  }
}
