import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/stremio/stremio_backup_cipher.dart';
import 'encrypted_backup_dialogs.dart';
import 'stremio_backup_password_dialog.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/app_mode.dart';
import '../../core/backup/backup_cloud.dart';
import '../../core/backup/backup_file.dart';
import '../../core/backup/backup_payload.dart';
import '../../core/backup/backup_service.dart';
import '../../core/backup/encrypted_backup.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/di/injector.dart';
import '../../core/profiles/profile_lock_store.dart';
import '../../core/profiles/profile_lock_remote.dart';
import '../../core/profiles/viewer_profile.dart';
import '../profiles/profile_lock_gate.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../core/ui/app_dialog.dart';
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

class _BackupScreenState extends State<BackupScreen> {
  final Set<BackupBundle> _selected = {...BackupBundle.values};
  bool _busy = false;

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

  /// Fresh gate context from the live profile/incognito state.
  /// Unregistered profile store = identity not loaded = closed.
  EncryptedBackupContext _gateContext({required bool userConfirmed}) {
    final loaded = sl.isRegistered<ViewerProfileStore>() &&
        sl<ViewerProfileStore>().isLoadedForCurrentUser;
    return EncryptedBackupContext(
      identityLoaded: loaded,
      isKidsProfile:
          !loaded || sl<ViewerProfileStore>().activeProfile.isKids,
      incognito: IncognitoMode.on,
      userConfirmed: userConfirmed,
    );
  }

  /// Null when the gate is open, else the user-facing refusal.
  /// Checked before prompting/building so a closed gate touches no
  /// backup data and never asks for a password.
  String? _gateRefusal() {
    try {
      const EncryptedBackup()
          .ensureGateOpen(_gateContext(userConfirmed: true));
      return null;
    } on EncryptedBackupException catch (e) {
      return switch (e.reason) {
        EncryptedBackupReject.kidsProfile =>
          'Backup export and restore are closed on a Kids profile.',
        EncryptedBackupReject.incognito =>
          'Turn off incognito to export or restore a backup.',
        _ => 'Your profile is still loading. Try again in a moment.',
      };
    }
  }

  bool _refuseIfGateClosed() {
    final refusal = _gateRefusal();
    if (refusal == null) return false;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(refusal)));
    return true;
  }

  String _encryptedErrorText(EncryptedBackupReject reason) =>
      switch (reason) {
        EncryptedBackupReject.authenticationFailed =>
          'Wrong password, or the backup file was changed. '
              'Nothing was restored.',
        EncryptedBackupReject.weakPassword =>
          'Use a backup password with at least 8 characters.',
        EncryptedBackupReject.pinMismatch =>
          'The fingerprint did not match. Nothing was restored.',
        EncryptedBackupReject.kidsProfile =>
          'Backup export and restore are closed on a Kids profile.',
        EncryptedBackupReject.incognito =>
          'Turn off incognito to export or restore a backup.',
        EncryptedBackupReject.credentialField =>
          'The backup contains credential fields and was refused.',
        _ => 'That encrypted backup could not be used. '
            'Nothing was changed.',
      };

  Future<void> _saveEncryptedToFile() async {
    if (_refuseIfGateClosed()) return;
    String? password = await showDialog<String>(
      context: context,
      builder: (_) => const EncryptedBackupPasswordDialog(confirm: true),
    );
    if (!mounted || password == null) return;
    setState(() => _busy = true);
    try {
      if (!await _authorizeBackup()) return;
      final exported = await _service.exportEncrypted(
        _selected,
        password: password,
        context: _gateContext(userConfirmed: true),
      );
      final path = await BackupFile().exportEncrypted(
        exported.bytes,
        keepLocalCopy: _isTv,
      );
      if (!mounted) return;
      if (path == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context
                  .l10n
                  .couldnTSaveTheBackupFileStoragePermissionMayBeNeeded,
            ),
          ),
        );
        return;
      }
      await AppDialog.alert(
        context,
        title: 'Encrypted backup saved',
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Keep this SHA-256 fingerprint with the file. '
              'Restoring will ask you to type it exactly.',
            ),
            const SizedBox(height: 12),
            SelectableText(exported.sha256Hex),
            if (exported.excludedCredentialFields > 0) ...[
              const SizedBox(height: 12),
              Text(
                '${exported.excludedCredentialFields} credential '
                'field(s) were excluded from the backup.',
              ),
            ],
          ],
        ),
      );
    } on EncryptedBackupException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_encryptedErrorText(e.reason))),
        );
      }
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
      password = null;
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Legacy plaintext export, kept only for compatibility. It is
  /// labelled as such and needs an explicit confirmation; the
  /// encrypted export above is the default path.
  Future<void> _saveToFile() async {
    if (_refuseIfGateClosed()) return;
    final confirmed = await AppDialog.confirm(
      context,
      title: 'Save legacy plaintext backup?',
      message:
          'This file is NOT encrypted: anyone who gets it can read '
          'your sources, list and settings. Use the encrypted '
          'backup unless you need the old format.',
      confirmLabel: 'Save plaintext',
    );
    if (!mounted || !confirmed) return;
    String? password;
    if (_selected.contains(BackupBundle.sources)) {
      password = await _addonPassword(confirm: true);
      if (!mounted || password == null) return;
    }
    // Re-gate after the dialogs: a Kids/incognito flip meanwhile
    // must still block the plaintext export.
    if (_refuseIfGateClosed()) return;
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
    if (_refuseIfGateClosed()) return;
    // On TV, prefer the SAF document picker too — Android TV's DocumentsUI is
    // D-pad-navigable, so a backup transferred from another device (e.g. the
    // phone app) can be browsed to and restored. Fall back to scanning the
    // app-readable backup files on boxes that genuinely lack a picker.
    Uint8List? bytes;
    try {
      bytes = await BackupFile().importRaw();
    } catch (_) {
      bytes = null;
    }
    if (_isTv && bytes == null) {
      final file = await _pickLocalBackupTv();
      if (file == null || !mounted) return;
      try {
        bytes = await BackupFile().readBackupBytes(file);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.couldnTReadThatBackupFile)),
          );
        }
        return;
      }
    }
    if (bytes == null || !mounted) return;
    if (EncryptedBackup.looksLikeEncryptedEnvelope(bytes)) {
      await _restoreEncryptedBytes(bytes);
    } else {
      await _restoreLegacyBytes(bytes);
    }
  }

  /// Encrypted restore: password -> unapplied candidate -> user
  /// types the exact SHA-256 pin -> fresh gate re-check -> apply.
  Future<void> _restoreEncryptedBytes(Uint8List bytes) async {
    String? password = await showDialog<String>(
      context: context,
      builder: (_) => const EncryptedBackupPasswordDialog(confirm: false),
    );
    if (!mounted || password == null) return;
    DecryptedBackupCandidate candidate;
    setState(() => _busy = true);
    try {
      candidate = await _service.importEncryptedCandidate(
        bytes,
        password: password,
        context: _gateContext(userConfirmed: true),
      );
    } on EncryptedBackupException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_encryptedErrorText(e.reason))),
        );
      }
      return;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.restoreFailed(
              context.l10n.somethingWentWrong,
            )),
          ),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) {
      password = null;
      return;
    }
    final pin = await showDialog<String>(
      context: context,
      builder: (_) =>
          EncryptedBackupPinDialog(sha256Hex: candidate.sha256Hex),
    );
    if (!mounted || pin == null) {
      password = null;
      return;
    }
    setState(() => _busy = true);
    RestoreReport? report;
    try {
      if (!await _authorizeBackup()) return;
      // Fresh context at apply time: a Kids/incognito/identity flip
      // since decryption blocks the restore inside the service.
      report = await _service.restoreEncryptedCandidate(
        candidate,
        _selected,
        freshContext: _gateContext(userConfirmed: true),
        userConfirmedSha256Hex: pin,
        addonPassword: password,
      );
    } on EncryptedBackupException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_encryptedErrorText(e.reason))),
        );
      }
    } on BackupFormatException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.restoreFailed('$e'))),
        );
      }
    } finally {
      password = null;
      if (mounted) setState(() => _busy = false);
    }
    if (report != null && mounted) _showResultAfterBusy(report);
  }

  /// Legacy plaintext restore: old files keep working, but only
  /// behind the same gate plus an explicit plaintext confirmation.
  Future<void> _restoreLegacyBytes(Uint8List bytes) async {
    final Map<String, dynamic> p;
    try {
      p = parseBackupJson(utf8.decode(bytes));
    } on FormatException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.thatFileIsnTAValidBackup)),
        );
      }
      return;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.thatFileIsnTAValidBackup)),
        );
      }
      return;
    }
    final confirmed = await AppDialog.confirm(
      context,
      title: 'Restore legacy plaintext backup?',
      message:
          'This is an old unencrypted backup file. Only restore it '
          'if you created it yourself and trust where it came from.',
      confirmLabel: 'Restore',
    );
    if (!mounted || !confirmed) return;
    String? password;
    final sources = (p['bundles'] as Map?)?['sources'];
    final envelope = sources is Map ? sources['stremio'] : null;
    if (_selected.contains(BackupBundle.sources) &&
        envelope is Map &&
        envelope['format'] == StremioBackupCipher.format) {
      password = await _addonPassword(confirm: false);
      if (!mounted || password == null) return;
    }
    if (_refuseIfGateClosed()) return;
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.restoreFailed('$e'))),
      );
    } finally {
      password = null;
      if (mounted) setState(() => _busy = false);
    }
    if (report != null && mounted) _showResultAfterBusy(report);
  }

  /// TV restore: enumerate app-readable backup files and show a D-pad list.
  /// Returns the chosen file, or null if none exist / the user backs out.
  Future<File?> _pickLocalBackupTv() async {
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
    return chosen;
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
                    icon: Icons.lock_outline,
                    title: 'Save encrypted backup file',
                    subtitle:
                        'Password-protected file with a SHA-256 '
                        'fingerprint to verify on restore',
                    onTap: _busy ? null : _saveEncryptedToFile,
                  ),
                  SettingsTile(
                    icon: Icons.save_alt_outlined,
                    title: 'Save legacy plaintext file',
                    subtitle:
                        'Old unencrypted format — anyone with the '
                        'file can read it',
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
