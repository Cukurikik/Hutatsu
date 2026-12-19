import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_back_button.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/tv/tv_text_field.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/settings_widgets.dart';
import '../../l10n/l10n.dart';
import 'auth_cubit.dart';
import 'mfa_totp.dart';
import 'turnstile_widget.dart';

bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

/// Localized copy for an MFA failure. No server text, code or
/// secret is ever shown.
String mfaFailureMessage(BuildContext context, MfaFailure failure) {
  final l10n = context.l10n;
  return switch (failure) {
    MfaFailure.gateBlocked => l10n.mfaGateBlocked,
    MfaFailure.notSignedIn => l10n.mfaUnavailable,
    MfaFailure.alreadyEnabled => l10n.mfaAlreadyEnabled,
    MfaFailure.notEnabledOnAccount => l10n.mfaNotEnabledOnAccount,
    MfaFailure.malformedCode => l10n.mfaMalformedCode,
    MfaFailure.invalidCode => l10n.mfaInvalidCode,
    MfaFailure.cooldown => l10n.mfaCooldown,
    MfaFailure.rateLimited => l10n.tooManyAuthAttempts,
    MfaFailure.notEnabledOnServer => l10n.mfaNotEnabledOnServer,
    MfaFailure.wrongPassword => l10n.mfaWrongPassword,
    MfaFailure.captchaRequired => l10n.completeVerification,
    MfaFailure.unavailable => l10n.mfaUnavailable,
  };
}

InputDecoration _fieldDecoration(String hint, IconData icon) =>
    InputDecoration(
      hintText: hint,
      hintStyle: AppText.body.copyWith(color: AppColors.textTertiary),
      prefixIcon: Icon(icon, color: AppColors.textTertiary, size: 20),
      filled: true,
      fillColor: AppColors.surface2,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 16,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.hairline, width: 0.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.accent, width: 1.5),
      ),
    );

/// Six-digit code entry that works with a TV remote (the
/// [TvTextField] D-pad pattern from the TV login screen) as
/// well as touch. The code lives only in this controller and
/// is cleared on submit; it is never logged or persisted.
class MfaCodeField extends StatelessWidget {
  const MfaCodeField({
    super.key,
    required this.controller,
    required this.enabled,
    this.autofocus = false,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final bool enabled;
  final bool autofocus;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final decoration = _fieldDecoration(
      context.l10n.mfaCodeHint,
      Icons.pin_outlined,
    );
    final formatters = <TextInputFormatter>[
      FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
      LengthLimitingTextInputFormatter(7),
    ];
    if (_isTv) {
      return TvTextField(
        controller: controller,
        autofocus: autofocus,
        enabled: enabled,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        inputFormatters: formatters,
        onSubmitted: (_) => onSubmitted?.call(),
        decoration: decoration,
      );
    }
    return TextField(
      controller: controller,
      autofocus: autofocus,
      enabled: enabled,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      inputFormatters: formatters,
      onSubmitted: (_) => onSubmitted?.call(),
      style: AppText.body.copyWith(color: AppColors.textPrimary),
      decoration: decoration,
    );
  }
}

/// Primary action that stays D-pad reachable on TV, where the
/// touch [PrimaryButton] has no focus target.
class _MfaButton extends StatelessWidget {
  const _MfaButton({
    required this.label,
    required this.onPressed,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    if (!_isTv) {
      return destructive
          ? SecondaryButton(label: label, onPressed: onPressed)
          : PrimaryButton(label: label, onPressed: onPressed);
    }
    return TvFocusable(
      onTap: onPressed ?? () {},
      child: SizedBox(
        height: 56,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: onPressed == null
                ? AppColors.surface2
                : destructive
                ? AppColors.surface2
                : AppColors.textPrimary,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.hairline),
          ),
          child: Center(
            child: Text(
              label,
              style: AppText.button.copyWith(
                color: destructive || onPressed == null
                    ? AppColors.textPrimary
                    : Colors.black,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Collects the TOTP code a sign-in still owes. Not
/// dismissible by tapping outside: the only ways out are a
/// correct code or cancelling, which signs the first-factor
/// session out (fail-closed). Returns true when signed in.
Future<bool> showMfaChallengeDialog(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _MfaChallengeDialog(),
  );
  return ok ?? false;
}

class _MfaChallengeDialog extends StatefulWidget {
  const _MfaChallengeDialog();

  @override
  State<_MfaChallengeDialog> createState() => _MfaChallengeDialogState();
}

class _MfaChallengeDialogState extends State<_MfaChallengeDialog> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await sl<AuthCubit>().verifyMfaChallenge(_code.text);
    _code.clear();
    if (!mounted) return;
    if (result.ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _error = mfaFailureMessage(context, result.failure!);
      });
    }
  }

  Future<void> _cancel() async {
    if (_busy) return;
    setState(() => _busy = true);
    await sl<AuthCubit>().cancelMfaChallenge();
    if (mounted) Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final unsupported =
        sl<AuthCubit>().state.mfaPendingFactorId?.isEmpty ?? false;
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.mfaChallengeTitle, style: AppText.title),
            const SizedBox(height: 6),
            Text(
              unsupported
                  ? context.l10n.mfaChallengeUnsupported
                  : context.l10n.mfaChallengeBody,
              style: AppText.caption,
            ),
            if (!unsupported) ...[
              const SizedBox(height: 16),
              MfaCodeField(
                controller: _code,
                enabled: !_busy,
                autofocus: true,
                onSubmitted: _submit,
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
            if (!unsupported)
              SizedBox(
                width: double.infinity,
                child: _MfaButton(
                  label: context.l10n.mfaVerify,
                  onPressed: _busy ? null : _submit,
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: _MfaButton(
                label: context.l10n.cancel,
                destructive: true,
                onPressed: _busy ? null : _cancel,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Manage TOTP for the signed-in account: status, enroll
/// (QR + one-time secret + first code), and disable
/// (password + code). Kids/incognito/unloaded-identity
/// refusals come from the cubit gate and are shown plainly.
class MfaSettingsScreen extends StatefulWidget {
  const MfaSettingsScreen({super.key});

  @override
  State<MfaSettingsScreen> createState() => _MfaSettingsScreenState();
}

class _MfaSettingsScreenState extends State<MfaSettingsScreen> {
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _captchaKey = GlobalKey<TurnstileWidgetState>();
  String? _captchaToken;

  MfaStatus? _status;
  TotpEnrollmentInfo? _enrollment;
  bool _loading = true;
  bool _busy = false;
  bool _disabling = false;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await sl<AuthCubit>().mfaStatus();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _status = result.status;
      _error = result.ok
          ? null
          : mfaFailureMessage(context, result.failure!);
    });
  }

  Future<void> _startEnroll() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    final result = await sl<AuthCubit>().startTotpEnroll();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _enrollment = result.enrollment;
      _error = result.ok
          ? null
          : mfaFailureMessage(context, result.failure!);
    });
  }

  Future<void> _verifyEnroll() async {
    final enrollment = _enrollment;
    if (_busy || enrollment == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await sl<AuthCubit>().verifyTotpEnroll(
      enrollment.factorId,
      _code.text,
    );
    _code.clear();
    if (!mounted) return;
    if (result.ok) {
      setState(() {
        _busy = false;
        _enrollment = null;
        _notice = context.l10n.mfaEnabledMessage;
      });
      await _load();
    } else {
      setState(() {
        _busy = false;
        _error = mfaFailureMessage(context, result.failure!);
      });
    }
  }

  Future<void> _cancelEnroll() async {
    final enrollment = _enrollment;
    if (_busy || enrollment == null) return;
    setState(() => _busy = true);
    final result = await sl<AuthCubit>().cancelTotpEnroll(
      enrollment.factorId,
    );
    _code.clear();
    if (!mounted) return;
    setState(() {
      _busy = false;
      // The secret screen goes away either way; a failed
      // unenroll leaves an unverified (inactive) factor the
      // next enrollment cleans up, and the error says so.
      _enrollment = null;
      _error = result.ok
          ? null
          : mfaFailureMessage(context, result.failure!);
    });
  }

  Future<void> _disable() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    final result = await sl<AuthCubit>().disableTotp(
      password: _password.text,
      code: _code.text,
      captchaToken: _captchaToken,
    );
    _password.clear();
    _code.clear();
    await _captchaKey.currentState?.reset();
    if (!mounted) return;
    if (result.ok) {
      setState(() {
        _busy = false;
        _disabling = false;
        _notice = context.l10n.mfaDisabledMessage;
      });
      await _load();
    } else if (sl<AuthCubit>().state.mfaChallengeRequired) {
      // Re-auth succeeded but the code did not: the session
      // now owes a challenge. Collect it here; cancelling
      // signs this device out, fail-closed.
      setState(() => _busy = false);
      final signedIn = await showMfaChallengeDialog(context);
      if (!mounted) return;
      if (!signedIn) {
        Navigator.of(context).maybePop();
        return;
      }
      setState(() {
        _disabling = false;
        _error = mfaFailureMessage(context, result.failure!);
      });
      await _load();
    } else {
      setState(() {
        _busy = false;
        _error = mfaFailureMessage(context, result.failure!);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final enrollment = _enrollment;
    final body = ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
      children: [
        Text(l10n.mfaTitle, style: AppText.largeTitle),
        const SizedBox(height: 8),
        Text(l10n.mfaSubtitle, style: AppText.body),
        const SizedBox(height: 20),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (sl<AuthCubit>().state.mfaChallengeRequired) ...[
          // Restored/reconnected session still owes its code:
          // this screen is a way to complete it (cancelling
          // signs the first-factor session out).
          Text(l10n.mfaChallengeBody, style: AppText.body),
          const SizedBox(height: 16),
          _MfaButton(
            label: l10n.mfaChallengeTitle,
            onPressed: _busy
                ? null
                : () async {
                    final navigator = Navigator.of(context);
                    final signedIn = await showMfaChallengeDialog(context);
                    if (!mounted) return;
                    if (signedIn) {
                      await _load();
                    } else {
                      navigator.maybePop();
                    }
                  },
          ),
        ] else ...[
          Text(
            _status == null
                ? l10n.mfaStatusUnknown
                : _status!.enabled
                ? l10n.mfaStatusOn
                : l10n.mfaStatusOff,
            style: AppText.title,
          ),
          if (_notice != null) ...[
            const SizedBox(height: 8),
            Text(_notice!, style: AppText.caption),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: AppText.caption.copyWith(color: AppColors.accent),
            ),
          ],
          const SizedBox(height: 20),
          if (enrollment != null) ...[
            Text(l10n.mfaScanQr, style: AppText.body),
            const SizedBox(height: 16),
            Center(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.textPrimary,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: QrImageView(
                  data: enrollment.uri,
                  size: 220,
                  gapless: true,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(l10n.mfaManualSecret, style: AppText.caption),
            const SizedBox(height: 4),
            SelectableText(enrollment.secret, style: AppText.body),
            const SizedBox(height: 16),
            Text(l10n.mfaEnableWarning, style: AppText.caption),
            const SizedBox(height: 16),
            MfaCodeField(
              controller: _code,
              enabled: !_busy,
              autofocus: _isTv,
              onSubmitted: _verifyEnroll,
            ),
            const SizedBox(height: 16),
            _MfaButton(
              label: l10n.mfaVerify,
              onPressed: _busy ? null : _verifyEnroll,
            ),
            const SizedBox(height: 8),
            _MfaButton(
              label: l10n.mfaCancelEnrollment,
              destructive: true,
              onPressed: _busy ? null : _cancelEnroll,
            ),
          ] else if (_status?.enabled == true && !_disabling)
            _MfaButton(
              label: l10n.mfaDisable,
              destructive: true,
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _disabling = true;
                      _error = null;
                    }),
            )
          else if (_disabling) ...[
            Text(l10n.mfaDisableBody, style: AppText.body),
            const SizedBox(height: 16),
            if (_isTv)
              TvTextField(
                controller: _password,
                autofocus: true,
                enabled: !_busy,
                obscureText: true,
                decoration: _fieldDecoration(
                  l10n.password,
                  Icons.lock_outline,
                ),
              )
            else
              TextField(
                controller: _password,
                enabled: !_busy,
                obscureText: true,
                style: AppText.body.copyWith(color: AppColors.textPrimary),
                decoration: _fieldDecoration(
                  l10n.password,
                  Icons.lock_outline,
                ),
              ),
            const SizedBox(height: 12),
            MfaCodeField(controller: _code, enabled: !_busy),
            if (sl<AuthCubit>().captchaConfigured) ...[
              const SizedBox(height: 12),
              TurnstileWidget(
                key: _captchaKey,
                config: sl<AuthCubit>().turnstileConfig,
                onTokenChanged: (token) => _captchaToken = token,
              ),
            ],
            const SizedBox(height: 16),
            _MfaButton(
              label: l10n.mfaDisable,
              destructive: true,
              onPressed: _busy ? null : _disable,
            ),
            const SizedBox(height: 8),
            _MfaButton(
              label: l10n.cancel,
              destructive: true,
              onPressed: _busy
                  ? null
                  : () {
                      _password.clear();
                      _code.clear();
                      setState(() => _disabling = false);
                    },
            ),
          ] else if (_status != null)
            _MfaButton(
              label: l10n.mfaEnable,
              onPressed: _busy ? null : _startEnroll,
            ),
        ],
      ],
    );
    if (_isTv) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TvBackHeader(),
              Expanded(child: body),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(l10n.mfaTitle),
      body: body,
    );
  }
}
