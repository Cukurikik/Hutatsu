import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/backup/backup_payload.dart';
import '../../core/backup/backup_service.dart';
import '../../core/di/injector.dart';
import '../../core/notify/notify_sync.dart';
import '../../core/playback/category_store.dart';
import '../../core/playback/my_list.dart';
import '../../core/playback/series_groups.dart';
import '../../core/playback/watch_history.dart';
import '../../core/privacy/account_data.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/reading/read_history.dart';
import '../../core/supabase/supabase_service.dart';
import '../../core/sync/personal_annotation_sync.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/buttons.dart';
import '../../l10n/l10n.dart';
import 'auth_cubit.dart';
import 'turnstile_widget.dart';

/// Production wiring for in-app account deletion + full data
/// export (core rules in `core/privacy/account_data.dart`).
///
/// Copy is hardcoded English for now, like the TV-pairing tile
/// on the same screen; localising these strings into every
/// locale is a follow-up, not a silent half-translation.

AccountDataGateContext accountDataGateContext() {
  final auth = sl<AuthCubit>().state;
  final profiles = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  return AccountDataGateContext(
    signedIn: auth.isLoggedIn,
    identityLoaded: profiles?.isLoadedForCurrentUser ?? false,
    isKids: profiles?.activeProfile.isKids ?? true,
    incognito: IncognitoMode.on,
    needsReconnect: auth.needsReconnect,
    mfaChallengePending: auth.mfaChallengeRequired,
    accountId: auth.user?.id.value,
    email: auth.user?.email,
  );
}

bool get accountDataGateOpen =>
    evaluateAccountDataGate(accountDataGateContext()) == null;

AccountDataService buildAccountDataService({
  String? Function()? captchaToken,
}) {
  final cubit = sl<AuthCubit>();
  return AccountDataService(
    gateContext: accountDataGateContext,
    collectExportSections: () async {
      final auth = cubit.state;
      final profiles = sl<ViewerProfileStore>();
      final backup = sl<BackupService>();
      // Same profile-lock authorisation as a backup export;
      // sources are deliberately excluded because source
      // configuration can embed credentials in URLs — the
      // export says so instead of leaking them.
      await backup.authorize();
      final payload = backup.build({
        BackupBundle.library,
        BackupBundle.settings,
        BackupBundle.notifications,
      });
      final bundles = (payload['bundles'] as Map).cast<String, dynamic>();
      return {
        'account': {
          'name': auth.user?.name,
          'email': auth.user?.email,
        },
        'profiles': [for (final p in profiles.profiles) p.toJson()],
        'library': bundles[BackupBundle.library.name],
        'settings': bundles[BackupBundle.settings.name],
        'notifications': bundles[BackupBundle.notifications.name],
        'sources':
            'omitted: source configuration can contain '
            'credentials; use Backup & Restore for sources',
      };
    },
    mfaEnabled: () async {
      final result = await cubit.mfaStatus();
      return result.status?.enabled;
    },
    reauthenticate: (password, mfaCode) async {
      // Fresh password proof for the SAME account, in place:
      // reconnect mints a new session without wiping local data.
      final ok = await cubit.reconnect(
        password,
        captchaToken: captchaToken?.call(),
      );
      if (cubit.state.mfaChallengeRequired) {
        if (mfaCode == null) return false;
        final verified = await cubit.verifyMfaChallenge(mfaCode);
        return verified.ok;
      }
      // MFA enabled but no challenge was owed after a fresh
      // password sign-in should not happen; fail closed.
      if (ok && mfaCode != null) return false;
      return ok;
    },
    requestServerDeletion: (confirmEmail) async {
      try {
        final res = await sl<SupabaseService>().client.functions.invoke(
          'delete-account',
          body: {'confirm_email': confirmEmail},
        );
        final data = res.data;
        if (data is Map && data['ok'] == true) {
          return const ServerDeletionResult.ok();
        }
        final code = data is Map ? data['error'] : null;
        return ServerDeletionResult.failed(
          code is String && RegExp(r'^[a-z_]+$').hasMatch(code)
              ? code
              : 'server_failed',
        );
      } on FunctionException catch (e) {
        // 404 = the delete-account function is not deployed
        // yet (owner gate). The account is NOT deleted and the
        // UI must say exactly that.
        return ServerDeletionResult.failed(
          e.status == 404 ? 'server_unavailable' : 'server_failed',
        );
      } catch (_) {
        return const ServerDeletionResult.failed('server_unavailable');
      }
    },
    recordTombstone: (accountId) =>
        sl<AccountTombstoneStore>().record(accountId, DateTime.now()),
    purgeLocal: () async {
      final failures = <String>[];
      Future<void> step(String name, Future<void> Function() work) async {
        try {
          await work();
        } catch (_) {
          failures.add(name);
        }
      }

      final profiles = sl<ViewerProfileStore>();
      final owner = profiles.ownerKey;
      final profileIds = [for (final p in profiles.profiles) p.id.value];
      if (sl.isRegistered<PersonalAnnotationStore>()) {
        for (final id in profileIds) {
          await step(
            'personal_annotations',
            () => sl<PersonalAnnotationStore>().purgeProfile(owner, id),
          );
        }
      }
      if (sl.isRegistered<NotifySync>()) {
        await step('notifications', () => sl<NotifySync>().forgetUser());
      }
      await step('my_list', () => sl<MyListStore>().clearLocal());
      await step('watch_history', () => sl<WatchHistory>().clearLocal());
      await step('read_history', () => sl<ReadHistory>().clearLocal());
      await step('categories', () => sl<CategoryStore>().clearLocal());
      await step('series_groups', () => sl<SeriesGroupStore>().clearLocal());
      if (sl.isRegistered<SyncEngine>()) {
        await step('sync', () => sl<SyncEngine>().clearLoadedUser());
      }
      // Profiles reset via the sign-out wipe listener: calling
      // loadForUser here would reload the still-signed-in
      // (deleted) owner's profiles instead of clearing them.
      return failures;
    },
    signOut: () => cubit.logout(),
  );
}

/// Export flow: explain, build, hand the JSON file to the
/// system share sheet. Nothing is uploaded anywhere.
Future<void> runAccountExport(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dctx) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text('Export my data', style: AppText.title),
      content: Text(
        'Creates a JSON file with your account, profiles, '
        'library, history, settings and notifications. '
        'Passwords, tokens and secrets are never included. '
        'Source configuration is left out because it can '
        'contain credentials — use Backup & Restore for that.',
        style: AppText.caption,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dctx, false),
          child: Text(dctx.l10n.cancel, style: AppText.button),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dctx, true),
          child: Text('Export', style: AppText.button),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final result = await buildAccountDataService().exportData();
  if (!context.mounted) return;
  if (!result.ok) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Export is not available right now. Nothing was exported.',
        ),
      ),
    );
    return;
  }
  try {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/hutatsu-account-export.json');
    await file.writeAsString(result.json!);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], subject: 'Hutatsu data export'),
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not share the export file.')),
      );
    }
  }
}

/// Delete flow: typed email + fresh password (+ TOTP code when
/// MFA is on). Server failure is reported as not deleted.
Future<void> runAccountDeletion(BuildContext context) async {
  final deleted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _DeleteAccountDialog(),
  );
  if (!context.mounted) return;
  if (deleted == true) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Your account has been deleted.')),
    );
    Navigator.of(context).pop();
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _typedEmail = TextEditingController();
  final _password = TextEditingController();
  final _mfaCode = TextEditingController();
  final _captchaKey = GlobalKey<TurnstileWidgetState>();
  String? _captchaToken;
  bool? _mfaEnabled;
  bool _mfaLoadDone = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMfa();
  }

  Future<void> _loadMfa() async {
    final result = await sl<AuthCubit>().mfaStatus();
    if (!mounted) return;
    setState(() {
      _mfaEnabled = result.status?.enabled;
      _mfaLoadDone = true;
    });
  }

  @override
  void dispose() {
    _typedEmail.dispose();
    _password.dispose();
    _mfaCode.dispose();
    super.dispose();
  }

  String get _email => sl<AuthCubit>().state.user?.email ?? '';

  bool get _canSubmit =>
      !_busy &&
      _mfaEnabled != null &&
      validateDeletionConfirmation(
            accountEmail: _email,
            typedEmail: _typedEmail.text,
            password: _password.text,
            mfaEnabled: _mfaEnabled!,
            mfaCode: _mfaCode.text,
          ) ==
          null;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await buildAccountDataService(
      captchaToken: () => _captchaToken,
    ).deleteAccount(
      password: _password.text,
      typedEmail: _typedEmail.text,
      mfaCode: _mfaEnabled! ? _mfaCode.text : null,
    );
    await _captchaKey.currentState?.reset();
    if (!mounted) return;
    if (result.deleted) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = switch (result.failure) {
        AccountDeletionFailure.reauthFailed =>
          'Re-authentication failed. Your account was not deleted.',
        AccountDeletionFailure.serverFailed =>
          result.serverErrorCode == 'server_unavailable'
              ? 'Account deletion is not available on the server '
                    'yet. Your account was not deleted.'
              : 'The server could not delete your account. '
                    'It was not deleted — please try again later.',
        AccountDeletionFailure.mfaStatusUnknown =>
          'Could not check two-factor status. '
              'Your account was not deleted.',
        _ =>
          'Deletion is not available in this profile or mode. '
              'Your account was not deleted.',
      };
    });
  }

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: AppText.body.copyWith(color: AppColors.textTertiary),
    filled: true,
    fillColor: AppColors.surface2,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Delete account', style: AppText.title),
            const SizedBox(height: 6),
            Text(
              'This permanently deletes your Hutatsu account '
              '($_email), all profiles, library, history and '
              'cloud data, and removes this account from this '
              'device. This cannot be undone. Export your data '
              'first if you want a copy.',
              style: AppText.caption,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _typedEmail,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              style: AppText.body,
              decoration: _decoration('Type your email to confirm'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              enabled: !_busy,
              obscureText: true,
              onChanged: (_) => setState(() {}),
              style: AppText.body,
              decoration: _decoration('Password'),
            ),
            if (_mfaEnabled == true) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _mfaCode,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                autocorrect: false,
                onChanged: (_) => setState(() {}),
                style: AppText.body,
                decoration: _decoration('Two-factor code'),
              ),
            ],
            if (_mfaLoadDone && _mfaEnabled == null) ...[
              const SizedBox(height: 12),
              Text(
                'Could not check two-factor status, so deletion '
                'is unavailable right now. Your account was not '
                'deleted.',
                style: AppText.caption.copyWith(color: AppColors.accent),
              ),
            ],
            if (sl<AuthCubit>().captchaConfigured) ...[
              const SizedBox(height: 12),
              TurnstileWidget(
                key: _captchaKey,
                config: sl<AuthCubit>().turnstileConfig,
                onTokenChanged: (token) => _captchaToken = token,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: AppText.caption.copyWith(color: AppColors.accent),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: PrimaryButton(
                label: _busy ? 'Deleting…' : 'Delete my account',
                onPressed: _canSubmit ? _submit : null,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).pop(false),
                child: Text(context.l10n.cancel, style: AppText.button),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
