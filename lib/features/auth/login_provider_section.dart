import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../l10n/l10n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/buttons.dart';
import 'auth_cubit.dart';
import 'login_providers.dart';

/// "Or continue with …" provider buttons under the email form.
///
/// The buttons mirror what the app's Supabase project reports enabled
/// in `/auth/v1/settings`: enabled providers appear, disabled ones
/// never render as dead buttons. A failed settings load is shown
/// honestly with a retry — it must not look like "no providers".
class LoginProviderSection extends StatefulWidget {
  const LoginProviderSection({
    super.key,
    this.loader,
    this.onProvider,
    this.onLaunched,
    this.popOnSignIn = true,
  });

  /// Injectable for tests; defaults to the active auth route.
  final LoginProvidersLoader? loader;

  /// Injectable for tests; defaults to [AuthCubit.loginWithProvider].
  final Future<bool> Function(LoginProvider provider)? onProvider;

  /// Called when a provider launch starts, so the host screen can
  /// pop itself on the returning session (MFA included).
  final VoidCallback? onLaunched;

  /// Pop the host route when sign-in lands. True for the standalone
  /// login/signup screens; false inside onboarding, whose own auth
  /// listener advances the flow — popping there would remove the
  /// shell route itself.
  final bool popOnSignIn;

  @override
  State<LoginProviderSection> createState() => _LoginProviderSectionState();
}

class _LoginProviderSectionState extends State<LoginProviderSection> {
  late final LoginProvidersLoader _loader =
      widget.loader ??
      LoginProvidersLoader(
        () => context.read<AuthCubit>().loginProvidersResult(),
      );

  LoginProvidersResult? _result;
  bool _loading = true;
  String? _launchingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    setState(() => _loading = true);
    final result = await _loader.load(force: force);
    if (!mounted) return;
    setState(() {
      _result = result;
      _loading = false;
    });
  }

  Future<void> _tap(LoginProvider provider) async {
    if (_launchingId != null) return;
    widget.onLaunched?.call();
    setState(() => _launchingId = provider.id);
    final onProvider = widget.onProvider;
    final launched = onProvider != null
        ? await onProvider(provider)
        : await context.read<AuthCubit>().loginWithProvider(provider);
    if (!mounted) return;
    setState(() => _launchingId = null);
    if (!launched) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Could not open ${provider.label} sign-in. '
              'Check your connection and try again.',
            ),
          ),
        );
    }
    // On success the browser takes over; the session returning via
    // hutatsu://auth-callback is adopted by AuthCubit, and the
    // BlocListener below closes this screen. Cancelling in the
    // browser leaves this form exactly as it was.
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthCubit, AuthState>(
      listenWhen: (previous, current) =>
          !previous.isLoggedIn && current.isLoggedIn,
      listener: (context, state) {
        if (widget.popOnSignIn && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      },
      child: _body(),
    );
  }

  Widget _body() {
    if (_loading && _result == null) {
      return const Padding(
        padding: EdgeInsets.only(top: 20),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    final result = _result;
    if (result == null) return const SizedBox.shrink();
    if (result.failed) {
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Column(
          children: [
            Text(
              'Could not load other sign-in options.',
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _loading ? null : () => _load(force: true),
              child: const Text('Try again'),
            ),
          ],
        ),
      );
    }
    if (result.providers.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'or continue with',
                  style: AppText.body.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const Expanded(child: Divider()),
            ],
          ),
          const SizedBox(height: 14),
          for (final provider in result.providers) ...[
            SecondaryButton(
              label: context.l10n.continueWithProvider(provider.displayName),
              icon: Icons.login_rounded,
              onPressed: _launchingId == null ? () => _tap(provider) : null,
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}
