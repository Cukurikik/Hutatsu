import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/stremio/stremio_backup_cipher.dart';
import 'encrypted_backup_dialogs.dart';
import 'stremio_backup_password_dialog.dart';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/app_mode.dart';
import '../../core/backup/backup_cloud.dart';
import '../../core/backup/backup_file.dart';
import '../../core/backup/backup_payload.dart';
import '../../core/backup/backup_service.dart';
import '../../core/backup/encrypted_backup.dart';
import '../../core/backup/portable_export.dart';
import '../../core/backup/foreign_backup_import.dart';
import '../../core/backup/foreign_import_library_sink.dart';
import '../../core/metadata/catalog_id_mapping.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/di/injector.dart';
import '../../core/error/human_error.dart';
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
                  : humanErrorMessage(context.l10n, error),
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
        EncryptedBackupReject.incognito =>
          context.l10n.backupIncognitoClosed,
        _ => context.l10n.backupProfileStillLoading,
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
          context.l10n.backupWrongPasswordOrChanged,
        EncryptedBackupReject.weakPassword =>
          context.l10n.passwordMustBeAtLeast8Characters,
        EncryptedBackupReject.pinMismatch =>
          context.l10n.backupFingerprintMismatchNothingRestored,
        EncryptedBackupReject.incognito =>
          context.l10n.backupIncognitoClosed,
        EncryptedBackupReject.credentialField =>
          context.l10n.backupContainsCredentialFieldsRefused,
        _ => context.l10n.backupEncryptedCouldNotBeUsed,
      };

  /// Localized text for a [BackupFormatException]; the English
  /// message stays in the exception for logs, the code drives UI.
  String _backupFormatText(BackupFormatException e) => switch (e.code) {
        BackupFormatException.notHutatsu =>
          context.l10n.backupFormatNotHutatsu,
        BackupFormatException.newerVersion =>
          context.l10n.backupFormatNewerVersion,
        BackupFormatException.addonUnsupported =>
          context.l10n.backupFormatAddonUnsupported,
        _ => context.l10n.somethingWentWrong,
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
        title: context.l10n.encryptedBackupSavedTitle,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.encryptedBackupKeepFingerprint),
            const SizedBox(height: 12),
            SelectableText(exported.sha256Hex),
            if (exported.excludedCredentialFields > 0) ...[
              const SizedBox(height: 12),
              Text(
                context.l10n.backupCredentialFieldsExcluded(
                  exported.excludedCredentialFields,
                ),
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
          SnackBar(content: Text(context.l10n.backupCouldNotSaveUnchanged)),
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
      title: context.l10n.saveLegacyPlaintextTitle,
      message: context.l10n.saveLegacyPlaintextWarning,
      confirmLabel: context.l10n.savePlaintextLabel,
    );
    if (!mounted || !confirmed) return;
    String? password;
    if (_selected.contains(BackupBundle.sources)) {
      password = await _addonPassword(confirm: true);
      if (!mounted || password == null) return;
    }
    // Re-gate after the dialogs: an incognito/identity flip meanwhile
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
                : context.l10n.savedToDownloadsHutatsu,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.backupCouldNotSaveUnchanged)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Open portable export (D5): JSON + CSV tables anyone can read,
  /// so it needs the same gate and an explicit confirmation as the
  /// legacy plaintext export. Credential fields are excluded and
  /// the count is reported, never silently carried.
  Future<void> _savePortableToFile() async {
    if (_refuseIfGateClosed()) return;
    final confirmed = await AppDialog.confirm(
      context,
      title: context.l10n.portableExportTitle,
      message: context.l10n.portableExportWarning,
      confirmLabel: context.l10n.export,
    );
    if (!mounted || !confirmed) return;
    if (_refuseIfGateClosed()) return;
    setState(() => _busy = true);
    try {
      if (!await _authorizeBackup()) return;
      final exported = _service.exportPortable(
        _selected,
        context: _gateContext(userConfirmed: true),
      );
      final saved = await BackupFile().exportPortable(
        [
          for (final f in exported.files)
            (name: f.name, contents: f.contents),
        ],
        keepLocalCopy: _isTv,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved.isEmpty
                ? context
                      .l10n
                      .couldnTSaveTheBackupFileStoragePermissionMayBeNeeded
                : context.l10n.portableExportSaved(saved.length),
          ),
        ),
      );
    } on EncryptedBackupException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_encryptedErrorText(e.reason))),
        );
      }
    } on PortableExportException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.backupCouldNotSaveUnchanged)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.backupCouldNotSaveUnchanged)),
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
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.restoreFailed(
                humanErrorMessage(context.l10n, e),
              ),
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
      // A picker/read failure is not a cancel: say so, instead of
      // silently doing nothing (which reads as "restore is broken").
      bytes = null;
      if (!_isTv && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.couldnTReadThatBackupFile)),
        );
        return;
      }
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
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.restoreFailed(
              humanErrorMessage(context.l10n, e),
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
      // Fresh context at apply time: an incognito/identity flip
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
        ).showSnackBar(SnackBar(content: Text(_backupFormatText(e))));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.restoreFailed(humanErrorMessage(context.l10n, e)))),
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
      p = {...parseBackupBytes(bytes)};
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
      title: context.l10n.restoreLegacyPlaintextTitle,
      message: context.l10n.restoreLegacyPlaintextWarning,
      confirmLabel: context.l10n.restoreLabel,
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
      ).showSnackBar(SnackBar(content: Text(_backupFormatText(e))));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.restoreFailed(humanErrorMessage(context.l10n, e)))),
      );
    } finally {
      password = null;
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
    var isGuest = true;
    try {
      identityLoaded = store?.isLoadedForCurrentUser ?? false;
      isGuest = store == null || store.dataProfileId == kGuestProfileId;
    } catch (_) {
      identityLoaded = false;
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
      isIncognito: IncognitoMode.on,
      isGuest: isGuest,
      adultCatalogueToggle: adultCatalogueToggle,
      nsfwSourcesToggle: nsfwSourcesToggle,
    );
  }

  /// Subtitle tile impor yang jujur soal gate saat ini: entri
  /// dewasa/tidak diketahui hanya bisa masuk untuk profil termuat
  /// termuat dengan salah satu toggle 18+ Privacy menyala.
  String _foreignImportSubtitle(
    CatalogGateContext gate,
    AppLocalizations l10n,
  ) {
    if (!gate.identityLoaded) {
      return l10n.foreignImportUnavailableNoProfile;
    }
    if (gate.isIncognito) {
      return l10n.foreignImportUnavailableIncognito;
    }
    if (!gate.adultToggle18) {
      return l10n.foreignImportSubtitleToggleOff;
    }
    return l10n.foreignImportSubtitleToggleOn;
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
        SnackBar(
          content: Text(context.l10n.backupFileTooLargeToImport),
        ),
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
          SnackBar(
            content: Text(context.l10n.backupCouldNotReadThatFile),
          ),
        );
      }
      return;
    }
    if (content.length > 5 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
          content: Text(context.l10n.backupFileTooLargeToImport),
        ),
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
        title: Text(ctx.l10n.importFromAnotherAppQuestion),
        content: SingleChildScrollView(
          child: Text(
            '${ctx.l10n.foreignImportPreviewCounts(preview.entries.length, preview.duplicates, preview.invalid, preview.unsupportedCatalog, preview.blockedByGate, preview.totalSeen)}\n\n'
            '${preview.entries.take(10).map((e) => e.title).join('\n')}'
            '${preview.entries.length > 10 ? '\n…' : ''}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.l10n.cancel),
          ),
          TextButton(
            onPressed: preview.entries.isEmpty
                ? null
                : () => Navigator.pop(ctx, true),
            child: Text(ctx.l10n.addEntriesLabel),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final store = sl<ViewerProfileStore>();
    if (profileAtPreview == null ||
        store.dataProfileId != profileAtPreview) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.backupProfileChangedPreviewAgain),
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
                ? (report.rejectionReason ??
                      context.l10n.importWasNotApplied)
                : context.l10n.foreignImportAddedReport(
                    report.added,
                    report.alreadyPresent,
                    report.refusedByGate,
                  ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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

  /// Friendly label for a backup file (seconds, unique
  /// suffix and encrypted marker included, so same-minute
  /// rows stay distinguishable in the TV restore list).
  String _backupLabel(File f) =>
      backupFileLabel(f.uri.pathSegments.last);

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
      // Nothing restored is not "complete", however the file looked.
      title: r.restored.isEmpty
          ? l10n.thatFileIsnTAValidBackup
          : l10n.restoreComplete,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (r.restored.isNotEmpty) Text(l10n.restoredColon(names)),
          if (r.hasFailures) ...[
            const SizedBox(height: 8),
            Text(
              l10n.couldnTReinstall(
                [
                  ...r.failures,
                  for (final f in r.sourceFailures)
                    switch (f.kind) {
                      SourceRestoreFailureKind.profileSourceLists =>
                        l10n.restoreProfileSourceListsFailed,
                      SourceRestoreFailureKind.repos =>
                        l10n.restoreSourceReposFailed(f.name),
                      SourceRestoreFailureKind.repo =>
                        l10n.restoreSourceRepoFailed(f.name, f.detail),
                      SourceRestoreFailureKind.providerRepo =>
                        l10n.restoreProviderRepoFailed(f.detail),
                      SourceRestoreFailureKind.repository =>
                        l10n.restoreSourceRepositoryFailed(f.name, f.detail),
                      SourceRestoreFailureKind.extension =>
                        l10n.restoreSourceExtensionFailed(f.name, f.detail),
                      SourceRestoreFailureKind.plugin =>
                        l10n.restoreSourcePluginFailed(f.name, f.detail),
                      SourceRestoreFailureKind.sourceItem =>
                        l10n.restoreSourceItemFailed(f.name, f.detail),
                      SourceRestoreFailureKind.novelSource =>
                        l10n.restoreNovelSourceFailed(f.detail),
                      SourceRestoreFailureKind.provider =>
                        l10n.restoreProviderFailed(f.detail),
                      SourceRestoreFailureKind.scraper =>
                        l10n.restoreSourceScraperFailed(f.name, f.detail),
                      SourceRestoreFailureKind.extensionUnclaimed =>
                        l10n.restoreSourceExtensionUnclaimedFailed(
                          f.name,
                          f.detail,
                        ),
                    },
                  if (r.stremioAddonsFailed)
                    l10n.restoreStremioAddonsFailed,
                  if (r.sourcesLockedFailed)
                    l10n.restoreSourcesLockedFailed,
                  for (var i = 0; i < r.subscribedShowFailures; i++)
                    l10n.restoreSubscribedShowFailed,
                  for (var i = 0; i < r.deletedNotificationFailures; i++)
                    l10n.restoreDeletedNotificationFailed,
                  for (var i = 0; i < r.notificationFailures; i++)
                    l10n.restoreNotificationFailed,
                  if ((r.smartCollections?.refused ?? 0) > 0)
                    l10n.restoreSmartCollectionsRefused(
                      r.smartCollections?.imported ?? 0,
                      r.smartCollections?.refused ?? 0,
                    ),
                ].join('\n'),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(l10n.reopenHutatsuToSeeRestoredLibrarySources),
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
                  context.l10n.backupScreenBlurb,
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
              SettingsSectionLabel(context.l10n.createBackupSection),
              SettingsCard(
                children: [
                  SettingsTile(
                    autofocus: true,
                    icon: Icons.lock_outline,
                    title: context.l10n.saveEncryptedBackupFile,
                    subtitle: context.l10n.saveEncryptedBackupSubtitle,
                    onTap: _busy ? null : _saveEncryptedToFile,
                  ),
                  SettingsTile(
                    icon: Icons.save_alt_outlined,
                    title: context.l10n.saveLegacyPlaintextFile,
                    subtitle: context.l10n.saveLegacyPlaintextSubtitle,
                    onTap: _busy ? null : _saveToFile,
                  ),
                  SettingsTile(
                    icon: Icons.table_chart_outlined,
                    title: context.l10n.portableExportFile,
                    subtitle: context.l10n.portableExportSubtitle,
                    onTap: _busy ? null : _savePortableToFile,
                  ),
                  SettingsTile(
                    icon: Icons.cloud_upload_outlined,
                    title: context.l10n.backUpToCloud,
                    subtitle: context.l10n.saveACopyToYourAccountNeedsSignIn,
                    onTap: _busy ? null : _backupToCloud,
                  ),
                ],
              ),
              SettingsSectionLabel(context.l10n.restoreBackupSection),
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
                    title: context.l10n.importFromAnotherApp,
                    subtitle: _foreignImportSubtitle(foreignGate, context.l10n),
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
                        context.l10n.lastCloudBackup(label),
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
