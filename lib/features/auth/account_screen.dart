import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/account/account_data_service.dart';
import '../../core/app_mode.dart';
import '../../core/backup/backup_file.dart';
import '../../core/cache/app_image_cache.dart';
import '../../core/di/injector.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/settings_widgets.dart';
import '../../l10n/l10n.dart';
import 'auth_cubit.dart';
import 'reconnect.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Sign-in, cloud backup and TV pairing for the Hutatsu account.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  static const title = 'Hutatsu account';

  static String statusLabel(BuildContext context, AuthState auth) =>
      auth.needsReconnect ? context.l10n.reconnectToSyncLibrary : 'Signed in';

  static bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(title),
      body: BlocBuilder<AuthCubit, AuthState>(
        bloc: sl<AuthCubit>(),
        builder: (context, auth) => ListView(
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 36),
          children: [
            _Header(auth: auth),
            _actions(context, signedIn: auth.isLoggedIn),
          ],
        ),
      ),
    );
  }

  Widget _actions(BuildContext context, {required bool signedIn}) =>
      SettingsCard(
        radius: 26,
        children: [
          if (!signedIn)
            SettingsTile(
              icon: Icons.login_rounded,
              iconAccent: true,
              title: context.l10n.signIn,
              subtitle: context.l10n.signInSubtitle,
              autofocus: _isTv,
              onTap: () => _isTv
                  ? Navigator.of(context).pushLoginTv<void>()
                  : Navigator.of(context).pushLogin<void>(),
            ),
          if (signedIn)
            SettingsTile(
              icon: Icons.cloud_upload_outlined,
              title: context.l10n.syncLibraryToCloud,
              subtitle: context.l10n.syncLibraryToCloudSubtitle,
              subtitleMaxLines: 2,
              autofocus: _isTv,
              trailing: const SizedBox.shrink(),
              onTap: () => syncLibraryNow(context),
            ),
          SettingsTile(
            icon: Icons.cloud_sync_outlined,
            title: context.l10n.backupAndRestore,
            subtitle: context.l10n.backupAndRestoreSubtitle,
            subtitleMaxLines: 2,
            onTap: () => Navigator.of(context).pushBackup<void>(),
          ),
          if (signedIn && !_isTv)
            SettingsTile(
              icon: Icons.tv_rounded,
              title: context.l10n.pairATV,
              subtitle: 'Sign a TV into this account with a code',
              onTap: () => Navigator.of(context).pushPairTv<void>(),
            ),
          if (signedIn && sl.isRegistered<AccountDataService>())
            SettingsTile(
              icon: Icons.download_outlined,
              title: 'Export my data',
              subtitle:
                  'Account, profiles, library, settings and synced '
                  'data as one JSON file',
              subtitleMaxLines: 2,
              onTap: () => _exportData(context),
            ),
          if (signedIn && sl.isRegistered<AccountDataService>())
            SettingsTile(
              icon: Icons.delete_forever_outlined,
              title: 'Delete account',
              subtitle:
                  'Permanently deletes your account and synced data',
              subtitleMaxLines: 2,
              destructive: true,
              trailing: const SizedBox.shrink(),
              onTap: () => _deleteAccount(context),
            ),
          if (signedIn)
            SettingsTile(
              icon: Icons.logout_rounded,
              title: context.l10n.logOut,
              destructive: true,
              trailing: const SizedBox.shrink(),
              onTap: () async {
                final done = await safeLogout(context);
                if (done && context.mounted) Navigator.of(context).pop();
              },
            ),
        ],
      );

  Future<void> _exportData(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Export my data?'),
        content: const Text(
          'One JSON file with your account, profiles, library, '
          'settings and synced data will be saved to '
          'Downloads/Hutatsu. It contains personal data, so keep '
          'it somewhere private. Passwords and tokens are never '
          'included.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Export'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final export = await sl<AccountDataService>().exportAll();
      final path = await BackupFile().export(
        export.payload,
        keepLocalCopy: _isTv,
        fileName: export.fileName,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            path == null
                ? 'Export created, but it could not be saved to '
                      'Downloads.'
                : 'Data exported to $path',
          ),
        ),
      );
    } on AccountDataException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Your data export could not be created.'),
        ),
      );
    }
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final passwordController = TextEditingController();
    var busy = false;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Delete account?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently deletes your Hutatsu account, '
                'your profiles and all synced data on every '
                'device. This cannot be undone. Export your data '
                'first if you want to keep a copy.\n\n'
                'Enter your password to confirm.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: passwordController,
                obscureText: true,
                enabled: !busy,
                autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(
                  labelText: 'Password',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy
                  ? null
                  : () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setDialogState(() => busy = true);
                      try {
                        await sl<AccountDataService>().deleteAccount(
                          password: passwordController.text,
                        );
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop(true);
                        }
                      } on AccountDataException catch (e) {
                        setDialogState(() => busy = false);
                        if (dialogContext.mounted) {
                          ScaffoldMessenger.of(dialogContext)
                              .showSnackBar(
                                SnackBar(content: Text(e.message)),
                              );
                        }
                      } catch (_) {
                        setDialogState(() => busy = false);
                        if (dialogContext.mounted) {
                          ScaffoldMessenger.of(dialogContext)
                              .showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Account deletion failed. '
                                    'Try again.',
                                  ),
                                ),
                              );
                        }
                      }
                    },
              child: Text(busy ? 'Deleting...' : 'Delete account'),
            ),
          ],
        ),
      ),
    );
    passwordController.clear();
    passwordController.dispose();
    if (confirmed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your account was deleted.')),
      );
      Navigator.of(context).pop();
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.auth});

  final AuthState auth;

  @override
  Widget build(BuildContext context) {
    final signedIn = auth.isLoggedIn;
    final email = auth.user?.email;
    final name = auth.displayName;
    final defaultViewerPhoto = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>().profiles
              .where((profile) => profile.isDefault)
              .firstOrNull
              ?.photoUrl
        : null;
    final photoUrl = auth.avatarUrl?.isNotEmpty == true
        ? auth.avatarUrl
        : defaultViewerPhoto;
    final photoUri = photoUrl == null ? null : Uri.tryParse(photoUrl);
    return Card.filled(
      margin: EdgeInsets.fromLTRB(
        AccountScreen._isTv ? 28 : 16,
        0,
        AccountScreen._isTv ? 20 : 16,
        18,
      ),
      color: AppColors.surface2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            // Solid surface2 disc + secondary icon (no glass, no red glow —
            // UI-OWNER-DESIGNS §1.9); the hairline ring is the only edge.
            Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                border: Border.fromBorderSide(
                  BorderSide(color: AppColors.hairline),
                ),
              ),
              child: CircleAvatar(
                radius: 30,
                backgroundColor: AppColors.surface2,
                foregroundColor: AppColors.textSecondary,
                foregroundImage:
                    signedIn &&
                        (photoUri?.scheme == 'https' ||
                            photoUri?.scheme == 'http')
                    ? AppImageCache.imageProvider(WebUrl(photoUrl!))
                    : null,
                child: signedIn && name.isNotEmpty
                    ? Text(
                        name.characters.first.toUpperCase(),
                        style: AppText.title,
                      )
                    : const Icon(Icons.person_outline_rounded, size: 26),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    signedIn && name.isNotEmpty
                        ? name
                        : signedIn
                        ? AccountScreen.statusLabel(context, auth)
                        : context.l10n.notSignedIn,
                    style: AppText.title,
                  ),
                  if (!signedIn)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        context.l10n.noAccountConnected,
                        style: AppText.caption.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  if (signedIn &&
                      email != null &&
                      email.isNotEmpty &&
                      email != name)
                    Text(
                      email,
                      style: AppText.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (signedIn && name.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        AccountScreen.statusLabel(context, auth),
                        style: AppText.caption.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
