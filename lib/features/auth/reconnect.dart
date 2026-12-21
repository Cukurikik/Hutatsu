import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/playback/my_list.dart';
import '../../core/playback/watch_history.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/buttons.dart';
import 'auth_cubit.dart';
import 'mfa_screen.dart';
import 'turnstile_widget.dart';
import '../../l10n/l10n.dart';
import '../../l10n/ui_strings.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Make sure the app has a LIVE Supabase session before a cloud write. When the
/// session has lapsed (the user is logged-in from cache only) this prompts for
/// the password and re-authenticates IN PLACE — no logout, so the local library
/// is never wiped. Returns true if we ended up with a live session.
Future<bool> ensureLiveSession(BuildContext context) async {
  final cubit = sl<AuthCubit>();
  if (cubit.state.user == null) return false; // genuinely signed out
  if (cubit.state.mfaChallengeRequired) {
    // A first-factor session is already waiting on its TOTP
    // code; a password prompt would only mint another one.
    return showMfaChallengeDialog(context);
  }
  // Verify by actually refreshing the token — the only reliable check. A stored
  // session can look valid yet 401 every write; refreshSession() proves it and
  // revives it silently when the refresh token is alive (no password needed).
  if (await cubit.ensureFreshSession()) return true;
  if (!context.mounted) return false;
  final ok = await showReconnectDialog(context);
  return ok ?? false;
}

/// Password re-entry dialog that revives the session for the current account.
/// Returns true on success, null/false if dismissed or wrong password.
Future<bool?> showReconnectDialog(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (_) => const _ReconnectDialog(),
);

Future<({int history, int list, int failed})> _pushLibrary() async {
  final (history, list) = await (
    sl<WatchHistory>().pushAllLocalToCloud(),
    sl<MyListStore>().pushAllLocalToCloud(),
  ).wait;
  return (
    history: history.pushed,
    list: list.pushed,
    failed: history.failed + list.failed,
  );
}

Future<bool> _backupForLogout(BuildContext context, UserId? userId) async {
  final auth = sl<AuthCubit>();
  // A TOTP-pending aal1 session must not push the library
  // either (AY15): the caller warns / offers the challenge
  // instead of backing up under a first-factor session.
  if (!auth.hasLiveSession ||
      !auth.state.hasUsableSession ||
      auth.state.user?.id != EntityId.fromNullable(userId)) {
    return false;
  }
  final backup = await _pushLibrary();
  if (backup.failed == 0) return true;
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.authLibraryBackupIncomplete),
      ),
    );
  }
  return false;
}

/// Log out WITHOUT losing an un-backed-up library. If there's local data and a
/// live session, push it to the cloud first; if there's local data and no live
/// session, warn (the logout-time [MyListStore.clearLocal] wipes local, and an
/// empty cloud means it can't be restored). Returns true if logout happened.
Future<bool> safeLogout(BuildContext context) async {
  final cubit = sl<AuthCubit>();
  final userId = cubit.state.user?.id;
  if (!await backupLibraryForSignOut(context)) return false;
  if (!context.mounted || cubit.state.user?.id != userId) return false;
  await cubit.logout();
  return true;
}

/// Makes sure the local library is backed up before a sign-out
/// that wipes it (plain log out, or S2 sign-out-everywhere).
/// Returns true when it is safe to proceed: nothing local, the
/// backup completed, or the user explicitly chose to log out
/// anyway. False means stop — the library would be lost.
Future<bool> backupLibraryForSignOut(BuildContext context) async {
  final cubit = sl<AuthCubit>();
  final userId = cubit.state.user?.id;
  final hasLocal =
      sl<WatchHistory>().all().isNotEmpty || sl<MyListStore>().all().isNotEmpty;
  if (hasLocal) {
    if (cubit.hasLiveSession && cubit.state.hasUsableSession) {
      // Back the library up before the logout wipes the local cache.
      if (!await _backupForLogout(context, UserId.fromNullable(userId))) return false;
    } else {
      final choice = await showDialog<String>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(
            context.l10n.backUpBeforeLoggingOut,
            style: AppText.title,
          ),
          content: Text(
            context.l10n.libraryIsntSavedReconnect,
            style: AppText.caption,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, 'cancel'),
              child: Text(context.l10n.cancel, style: AppText.button),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'anyway'),
              child: Text(
                context.l10n.logOutAnyway,
                style: AppText.button.copyWith(color: AppColors.textSecondary),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'reconnect'),
              child: Text(
                context.l10n.reconnect,
                style: AppText.button.copyWith(color: AppColors.accent),
              ),
            ),
          ],
        ),
      );
      if (choice == null || choice == 'cancel') return false;
      if (choice == 'reconnect') {
        if (!context.mounted) return false;
        final ok = await ensureLiveSession(context);
        if (!ok) return false; // couldn't reconnect → don't risk the wipe
        if (!context.mounted || !await _backupForLogout(context, UserId.fromNullable(userId))) {
          return false;
        }
      }
      // 'anyway' → fall through: the user accepted losing the local copy.
    }
  }
  return context.mounted;
}

class _ReconnectDialog extends StatefulWidget {
  const _ReconnectDialog();
  @override
  State<_ReconnectDialog> createState() => _ReconnectDialogState();
}

class _ReconnectDialogState extends State<_ReconnectDialog> {
  final _pw = TextEditingController();
  final _captchaKey = GlobalKey<TurnstileWidgetState>();
  String? _captchaToken;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _pw.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await sl<AuthCubit>().reconnect(
      _pw.text,
      captchaToken: _captchaToken,
    );
    await _captchaKey.currentState?.reset();
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else if (sl<AuthCubit>().state.mfaChallengeRequired) {
      // Password proved only the first factor: collect the
      // TOTP code before calling this reconnected. Cancelling
      // signs the first-factor session out and keeps the
      // cached identity/library with the reconnect flag.
      final signedIn = await showMfaChallengeDialog(context);
      if (mounted) Navigator.of(context).pop(signedIn);
    } else {
      setState(() {
        _busy = false;
        _error =
            localizeAuthError(context.l10n, sl<AuthCubit>().state.error) ??
            context.l10n.wrongPassword;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = sl<AuthCubit>().state.user?.email ?? '';
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.reconnectToSync, style: AppText.title),
            const SizedBox(height: 6),
            Text(
              context.l10n.authSessionExpiredReconnect(
                email.isEmpty ? context.l10n.yourAccount : email,
              ),
              style: AppText.caption,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _pw,
              obscureText: true,
              autofocus: true,
              enabled: !_busy,
              onSubmitted: (_) => _submit(),
              style: AppText.body,
              decoration: InputDecoration(
                hintText: context.l10n.password,
                hintStyle: AppText.body.copyWith(color: AppColors.textTertiary),
                filled: true,
                fillColor: AppColors.surface2,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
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
                label: _busy
                    ? context.l10n.reconnecting
                    : context.l10n.reconnect,
                onPressed: _busy ? null : _submit,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pushes the local library (history + My List) to the cloud with snackbar
/// feedback on the Account screen.
Future<void> syncLibraryNow(BuildContext context) async {
  // Re-read after awaits below: the locale may have changed meanwhile.
  var l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final auth = sl<AuthCubit>();
  final userId = auth.state.user?.id;
  if (userId == null) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.signInFirst)));
    return;
  }
  // The session may have lapsed (logged-in from cache only). Get a live one
  // first, otherwise every upsert silently no-ops ("Synced 0").
  final live = await ensureLiveSession(context);
  if (!context.mounted || auth.state.user?.id != userId) return;
  // Re-read after the await: the locale may have changed meanwhile.
  l10n = context.l10n;
  if (!live) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.reconnectToSyncLibrary)),
    );
    return;
  }
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(l10n.syncingLibraryToCloud)));
  final result = await _pushLibrary();
  if (!context.mounted || auth.state.user?.id != userId) return;
  // Re-read after the await: the locale may have changed meanwhile.
  l10n = context.l10n;
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(
          result.failed > 0
              ? l10n.authLibrarySyncIncomplete
              : result.history == 0 && result.list == 0
              ? l10n.syncLibraryAlreadySynced
              : l10n.syncLibraryPushed(result.history, result.list),
        ),
      ),
    );
}
