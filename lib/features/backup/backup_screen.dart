import 'dart:convert';
import 'dart:io';

import '../../core/stremio/stremio_backup_cipher.dart';
import 'stremio_backup_password_dialog.dart';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/app_mode.dart';
import '../../core/backup/backup_cloud.dart';
import '../../core/backup/backup_file.dart';
import '../../core/backup/backup_payload.dart';
import '../../core/backup/backup_service.dart';
import '../../core/backup/foreign_backup_import.dart';
import '../../core/backup/foreign_import_library_sink.dart';
import '../../core/metadata/catalog_id_mapping.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/di/injector.dart';
import '../../core/profiles/profile_lock_store.dart';
import '../../core/profiles/profile_scope.dart';
import '../../core/profiles/profile_lock_remote.dart';
import '../../core/profiles/viewer_profile.dart';
import '../profiles/profile_lock_gate.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../core/ui/app_dialog.dart';
import '../../core/ui/route_observer.dart';
import '../../core/ui/settings_widgets.dart';
import '../auth/auth_cubit.dart';
import '../auth/auth_screens.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> with RouteAware {
  final Set<BackupBundle> _selected = {...BackupBundle.values};
  bool _busy = false;

  /// Keadaan gate impor (toggle 18+/incognito/profil) bisa berubah
  /// selagi layar ini hidup; subtitle tile impor harus jujur saat
  /// itu juga, bukan hanya saat layar dibuka. Toggle katalog
  /// dewasa tidak punya notifier, jadi nilainya dibaca segar pada
  /// setiap build dan pada setiap panggilan gate.
  void _onForeignGateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    PlaybackPrefs.nsfwSourcesChanges.addListener(_onForeignGateChanged);
    IncognitoMode.notifier.addListener(_onForeignGateChanged);
    if (sl.isRegistered<ViewerProfileStore>()) {
      final store = sl<ViewerProfileStore>();
      store.active.addListener(_onForeignGateChanged);
      store.contextRevision.addListener(_onForeignGateChanged);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic>) {
      appRouteObserver.subscribe(this, route);
    }
  }

  /// Kembali dari layar di atasnya (mis. Privacy, tempat toggle
  /// katalog dewasa diubah tanpa notifier): baca ulang gate agar
  /// subtitle tile tidak basi. Keamanan tidak bergantung padanya —
  /// pratinjau/terapkan selalu membaca gate segar.
  @override
  void didPopNext() => _onForeignGateChanged();

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    PlaybackPrefs.nsfwSourcesChanges.removeListener(_onForeignGateChanged);
    IncognitoMode.notifier.removeListener(_onForeignGateChanged);
    if (sl.isRegistered<ViewerProfileStore>()) {
      final store = sl<ViewerProfileStore>();
      store.active.removeListener(_onForeignGateChanged);
      store.contextRevision.removeListener(_onForeignGateChanged);
    }
    super.dispose();
  }

  BackupService get _service => sl<BackupService>();
  BackupCloud get _cloud => sl<BackupCloud>();

  bool get _isTv => sl<AppMode>().isTv;

  Future<bool> _authorizeBackup() async {
    try {
      if (sl.isRegistered<ProfileLockStore>() &&
          sl.isRegistered<ViewerProfileStore>()) {
        final locks = sl<ProfileLockStore>();
        for (final profile in sl<ViewerProfileStore>().profiles) {
          if (await locks.isLocked(ProfileId(profile.id)) &&
              !locks.isUnlocked(ProfileId(profile.id))) {
            if (!mounted || !await ensureProfileUnlocked(context, profile)) {
              return false;
            }
          }
        }
      }
      await _service.authorize();
      return mounted;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is ProfileLockException
                  ? error.message
                  : context.l10n.somethingWentWrong,
            ),
          ),
        );
      }
      return false;
    }
  }

  Future<void> _backupToCloud() async {
    if (!requireLogin(context, action: context.l10n.signInToBackUpToCloud)) {
      return;
    }
    final uid = context.read<AuthCubit>().state.user?.id;
    if (uid == null) return;
    setState(() => _busy = true);
    try {
      if (!await _authorizeBackup()) return;
      await _cloud.upload(UserId(uid), await _service.buildProtected(_selected));
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.backedUpToCloud)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.cloudBackupFailed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _addonPassword({required bool confirm}) => showDialog<String>(
    context: context,
    builder: (_) => StremioBackupPasswordDialog(confirm: confirm),
  );

  Future<void> _saveToFile() async {
    String? password;
    if (_selected.contains(BackupBundle.sources)) {
      password = await _addonPassword(confirm: true);
      if (!mounted || password == null) return;
    }
    setState(() => _busy = true);
    try {
      if (!await _authorizeBackup()) return;
      // On TV also keep an app-private copy so restore-from-file can list it
      // without a document picker (see [_restoreFromFile]).
      final path = await BackupFile().export(
        await _service.buildProtected(
          _selected,
          forFile: true,
          password: password,
        ),
        keepLocalCopy: _isTv,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            path == null
                ? context
                      .l10n
                      .couldnTSaveTheBackupFileStoragePermissionMayBeNeeded
                : context.l10n.savedToDownloadsZangetsu,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save the backup. Your current data is unchanged.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreFromCloud() async {
    if (!requireLogin(context, action: context.l10n.signInToRestoreFromCloud)) {
      return;
    }
    final uid = context.read<AuthCubit>().state.user?.id;
    if (uid == null) return;
    setState(() => _busy = true);
    late final RestoreReport report;
    try {
      if (!await _authorizeBackup()) return;
      final p = await _cloud.download(UserId(uid));
      if (!mounted) return;
      if (p == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.noCloudBackupFound)),
        );
        return;
      }
      report = await _service.restore(p, _selected);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.restoreFailed(context.l10n.somethingWentWrong),
            ),
          ),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) _showResultAfterBusy(report);
  }

  Future<void> _restoreFromFile() async {
    // On TV, prefer the SAF document picker too — Android TV's DocumentsUI is
    // D-pad-navigable, so a backup transferred from another device (e.g. the
    // phone app) can be browsed to and restored. Fall back to scanning the
    // app-readable backup files on boxes that genuinely lack a picker.
    Map<String, dynamic>? p;
    try {
      p = await BackupFile().import();
    } on FormatException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.thatFileIsnTAValidBackup)),
      );
      if (!_isTv) return;
      p = null; // on TV, fall back to the app-readable local picker below
    } catch (_) {
      p = null;
    }
    if (_isTv) p ??= await _pickLocalBackupTv();
    if (p == null || !mounted) return;
    String? password;
    final sources = (p['bundles'] as Map?)?['sources'];
    final envelope = sources is Map ? sources['stremio'] : null;
    if (_selected.contains(BackupBundle.sources) &&
        envelope is Map &&
        envelope['format'] == StremioBackupCipher.format) {
      password = await _addonPassword(confirm: false);
      if (!mounted || password == null) return;
    }
    setState(() => _busy = true);
    RestoreReport? report;
    try {
      if (!await _authorizeBackup()) return;
      report = await _service.restore(p, _selected, password: password);
    } on BackupFormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.restoreFailed('$e'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (report != null && mounted) _showResultAfterBusy(report);
  }


  /// Gate impor dibaca segar pada SETIAP panggilan — pratinjau dan
  /// terapkan memanggilnya terpisah, jadi toggle 18+ yang
  /// dimatikan (atau profil/incognito yang berubah) di antara
  /// keduanya menolak entri dewasa/tidak diketahui saat terapkan.
  /// Apa pun yang tidak terbaca (store/prefs belum terdaftar atau
  /// box belum terbuka) jatuh tertutup, tidak pernah ditebak.
  CatalogGateContext _foreignGate() {
    final store = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    var identityLoaded = false;
    var isKids = true;
    var isGuest = true;
    try {
      identityLoaded = store?.isLoadedForCurrentUser ?? false;
      isKids = store?.activeProfile.isKids ?? true;
      isGuest = store == null || store.dataProfileId == kGuestProfileId;
    } catch (_) {
      identityLoaded = false;
      isKids = true;
      isGuest = true;
    }
    var adultCatalogueToggle = false;
    var nsfwSourcesToggle = false;
    try {
      if (sl.isRegistered<PlaybackPrefs>()) {
        final prefs = sl<PlaybackPrefs>();
        adultCatalogueToggle = prefs.adultMetadata;
        nsfwSourcesToggle = prefs.nsfwSources;
      }
    } catch (_) {
      adultCatalogueToggle = false;
      nsfwSourcesToggle = false;
    }
    return catalogGateForProfile(
      identityLoaded: identityLoaded,
      isKids: isKids,
      isIncognito: IncognitoMode.on,
      isGuest: isGuest,
      adultCatalogueToggle: adultCatalogueToggle,
      nsfwSourcesToggle: nsfwSourcesToggle,
    );
  }

  /// Subtitle tile impor yang jujur soal gate saat ini: entri
  /// dewasa/tidak diketahui hanya bisa masuk untuk profil dewasa
  /// termuat dengan salah satu toggle 18+ Privacy menyala.
  String _foreignImportSubtitle(CatalogGateContext gate) {
    if (!gate.identityLoaded) {
      return 'Unavailable until a profile is loaded; '
          'guest profiles cannot import';
    }
    if (gate.isIncognito) {
      return 'Unavailable while incognito is on';
    }
    if (gate.isKids) {
      return 'Preview first; adult or unrated entries stay '
          'blocked on Kids profiles';
    }
    if (!gate.adultToggle18) {
      return 'Preview first; adult or unrated entries stay '
          'blocked until an 18+ toggle is on in Privacy';
    }
    return 'Preview first; adult entries can be added because '
        'an 18+ toggle is on';
  }

  /// Impor backup aplikasi lain: pratinjau dulu (nol tulis), pengguna
  /// mengonfirmasi hitungan persis, baru terapkan dengan sidik jari
  /// pratinjau + gate dibaca ulang (toggle 18+ termasuk).
  Future<void> _importForeignBackup() async {
    if (!await _authorizeBackup()) return;
    final picked = await FilePicker.pickFile();
    if (picked == null || !mounted) return;
    if (picked.path != null &&
        await File(picked.path!).length() > 5 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That file is too large to import.')),
      );
      return;
    }
    final profileAtPreview = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>().dataProfileId
        : null;
    String content;
    try {
      content = picked.path != null
          ? await File(picked.path!).readAsString()
          : utf8.decode(await picked.readAsBytes());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not read that file.')),
        );
      }
      return;
    }
    if (content.length > 5 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That file is too large to import.')),
        );
      }
      return;
    }
    ForeignBackupPreview preview;
    try {
      preview = const ForeignBackupImporter().preview(
        jsonDecode(content),
        gate: _foreignGate(),
      );
    } on FormatException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Import from another app?'),
        content: SingleChildScrollView(
          child: Text(
            '${preview.entries.length} entries ready to add.\n'
            '${preview.duplicates} duplicates, ${preview.invalid} invalid, '
            '${preview.unsupportedCatalog} unsupported catalog, '
            '${preview.blockedByGate} blocked by profile gate '
            'of ${preview.totalSeen} seen.\n\n'
            '${preview.entries.take(10).map((e) => e.title).join('\n')}'
            '${preview.entries.length > 10 ? '\n…' : ''}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: preview.entries.isEmpty
                ? null
                : () => Navigator.pop(ctx, true),
            child: const Text('Add entries'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final store = sl<ViewerProfileStore>();
    if (profileAtPreview == null ||
        store.dataProfileId != profileAtPreview) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile changed; preview the file again.'),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final report = await const ForeignBackupImporter().apply(
        preview,
        confirmedFingerprint: preview.fingerprint,
        gate: _foreignGate(),
        sink: ForeignImportLibrarySink(
          currentProfileId: () => profileAtPreview,
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            report.rejected
                ? (report.rejectionReason ?? 'Import was not applied.')
                : 'Added ${report.added}, already present '
                      '${report.alreadyPresent}, blocked '
                      '${report.refusedByGate}.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// TV restore: enumerate app-readable backup files and show a D-pad list.
  /// Returns the parsed backup, or null if none exist / the user backs out.
  Future<Map<String, dynamic>?> _pickLocalBackupTv() async {
    final backup = BackupFile();
    final files = await backup.listLocalBackups();
    if (!mounted) return null;
    if (files.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.noBackupFilesOnDevice)),
      );
      return null;
    }
    final chosen = await showDialog<File>(
      context: context,
      builder: (ctx) => SimpleDialog(
        backgroundColor: AppColors.surface,
        title: Text(context.l10n.pickABackup, style: AppText.headline),
        children: [
          for (var i = 0; i < files.length; i++)
            TvListFocusable(
              autofocus: i == 0,
              onTap: () => Navigator.pop(ctx, files[i]),
              semanticLabel: _backupLabel(files[i]),
              // Row focus is an accent wash over the dark surface, not a white
              // pill — keep the text and icon light or they disappear into it.
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.description_outlined,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _backupLabel(files[i]),
                        style: AppText.body.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (chosen == null) return null;
    try {
      return await backup.readBackup(chosen);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.couldnTReadThatBackupFile)),
        );
      }
      return null;
    }
  }

  /// Friendly label for a backup file, parsed from its
  /// `zangetsu-backup-YYYYMMDD-HHMM.json` name (falls back to the raw name).
  String _backupLabel(File f) {
    final name = f.uri.pathSegments.last;
    final m = RegExp(r'(\d{4})(\d{2})(\d{2})-(\d{2})(\d{2})').firstMatch(name);
    if (m == null) return name;
    return '${m[1]}-${m[2]}-${m[3]} ${m[4]}:${m[5]}';
  }

  /// Show after the busy overlay has rebuilt away — otherwise that setState
  /// can re-seed D-pad focus on a [SettingsTile] and the dialog never gets it.
  void _showResultAfterBusy(RestoreReport r) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showResult(r);
    });
  }

  void _showResult(RestoreReport r) {
    final names = r.restored
        .map(
          (b) => switch (b) {
            BackupBundle.sources => context.l10n.sourcesAndRepos,
            BackupBundle.library => context.l10n.libraryBundle,
            BackupBundle.settings => context.l10n.appSettingsBundle,
            BackupBundle.notifications => context.l10n.notificationsBundle,
          },
        )
        .join(', ');
    final l10n = context.l10n;
    AppDialog.alert(
      context,
      title: l10n.restoreComplete,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.restoredColon(names)),
          if (r.hasFailures) ...[
            const SizedBox(height: 8),
            Text(l10n.couldnTReinstall(r.failures.join('\n'))),
          ],
          const SizedBox(height: 8),
          Text(l10n.reopenZangetsuToSeeRestoredLibrarySources),
        ],
      ),
    );
  }

  Widget _bundleRow(BackupBundle bundle, String label, String subtitle) {
    final selected = _selected.contains(bundle);
    void toggle() => setState(() {
      if (_selected.contains(bundle)) {
        _selected.remove(bundle);
      } else {
        _selected.add(bundle);
      }
    });
    // On TV, SettingsTile is already D-pad focusable (white pill). Phones keep
    // the Material CheckboxListTile.
    if (_isTv) {
      return SettingsTile(
        icon: selected
            ? Icons.check_box_rounded
            : Icons.check_box_outline_blank_rounded,
        title: label,
        subtitle: subtitle,
        onTap: _busy ? null : toggle,
      );
    }
    // Transparent Material so the tile's ink/splash paints above the
    // SettingsCard's DecoratedBox background (Flutter asserts otherwise — the
    // card colour would hide the splash).
    return Material(
      type: MaterialType.transparency,
      child: CheckboxListTile(
        value: selected,
        onChanged: _busy ? null : (v) => toggle(),
        title: Text(
          label,
          style: AppText.body.copyWith(color: AppColors.textPrimary),
        ),
        subtitle: Text(subtitle, style: AppText.caption),
        activeColor: AppColors.accent,
        controlAffinity: ListTileControlAffinity.leading,
      ),
    );
  }

  String _fmtDt(DateTime dt) {
    final l = dt.toLocal();
    final mo = l.month.toString().padLeft(2, '0');
    final d = l.day.toString().padLeft(2, '0');
    final h = l.hour.toString().padLeft(2, '0');
    final mi = l.minute.toString().padLeft(2, '0');
    return '${l.year}-$mo-$d $h:$mi';
  }

  @override
  Widget build(BuildContext context) {
    final uid = context.watch<AuthCubit>().state.user?.id;
    final foreignGate = _foreignGate();
    final foreignImportOpen =
        foreignGate.identityLoaded && !foreignGate.isIncognito;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(context.l10n.backupAndRestore),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 28),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Text(
                  'Save your sources, list and settings — to a file on your '
                  'device or to your Hutatsu account. Restoring only adds '
                  'things back; it never deletes what you already have.',
                  style: AppText.caption,
                ),
              ),
              SettingsSectionLabel(context.l10n.includeInTheBackup),
              SettingsCard(
                children: [
                  _bundleRow(
                    BackupBundle.sources,
                    context.l10n.sourcesAndRepos,
                    context.l10n.installedSourcesAndRepoLinks,
                  ),
                  _bundleRow(
                    BackupBundle.library,
                    context.l10n.libraryBundle,
                    context.l10n.myListAndContinueWatching,
                  ),
                  _bundleRow(
                    BackupBundle.settings,
                    context.l10n.appSettingsBundle,
                    context.l10n.playerSubtitlesQualityPreferences,
                  ),
                  _bundleRow(
                    BackupBundle.notifications,
                    context.l10n.notificationsBundle,
                    context.l10n.subscribedShowsAndNotifications,
                  ),
                ],
              ),
              const SettingsSectionLabel('Create a backup'),
              SettingsCard(
                children: [
                  SettingsTile(
                    autofocus: true,
                    icon: Icons.save_alt_outlined,
                    title: context.l10n.saveToAFile,
                    subtitle: context.l10n.saveABackupFileToYourDownloadsFolder,
                    onTap: _busy ? null : _saveToFile,
                  ),
                  SettingsTile(
                    icon: Icons.cloud_upload_outlined,
                    title: context.l10n.backUpToCloud,
                    subtitle: context.l10n.saveACopyToYourAccountNeedsSignIn,
                    onTap: _busy ? null : _backupToCloud,
                  ),
                ],
              ),
              const SettingsSectionLabel('Restore a backup'),
              SettingsCard(
                children: [
                  SettingsTile(
                    icon: Icons.folder_open_outlined,
                    title: context.l10n.restoreFromAFile,
                    subtitle: context.l10n.pickABackupFileYouSavedEarlier,
                    onTap: _busy ? null : _restoreFromFile,
                  ),
                  SettingsTile(
                    icon: Icons.move_to_inbox_outlined,
                    title: 'Import from another app',
                    subtitle: _foreignImportSubtitle(foreignGate),
                    subtitleMaxLines: 2,
                    onTap: _busy || !foreignImportOpen
                        ? null
                        : _importForeignBackup,
                  ),
                  SettingsTile(
                    icon: Icons.cloud_download_outlined,
                    title: context.l10n.restoreFromCloud,
                    subtitle: context.l10n.bringBackYourLatestCloudBackup,
                    onTap: _busy ? null : _restoreFromCloud,
                  ),
                ],
              ),
              if (uid != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: FutureBuilder<DateTime?>(
                    future: _cloud.lastBackupAt(UserId(uid)),
                    builder: (_, snap) {
                      final dt = snap.data;
                      final label = dt == null
                          ? context.l10n.never
                          : _fmtDt(dt);
                      return Text(
                        'Last cloud backup: $label',
                        style: AppText.caption,
                      );
                    },
                  ),
                ),
            ],
          ),
          if (_busy)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0x55000000),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }
}
