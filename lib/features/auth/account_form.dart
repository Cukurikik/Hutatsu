import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';

/// Inline validation + password strength + provider row for the account
/// forms (UR10). Pure logic first so phone and TV forms share ONE set of
/// rules instead of drifting copies; widgets below only render the result.
///
/// Provider sign-in itself is the S4 Supabase OAuth stack — this file only
/// owns the tidy row UI and the canonical provider list. The provider the
/// owner banned outright is deliberately absent everywhere: the list below
/// is the whole list, and a test pins its exact contents.

enum AccountFieldError {
  emptyName,
  emptyEmail,
  invalidEmail,
  emptyPassword,
  shortPassword,
}

/// Minimum signup password length — matches the existing server-side rule
/// the signup screens already enforced via snackbar.
const int kMinPasswordLength = 8;

AccountFieldError? validateAccountName(String value) =>
    value.trim().isEmpty ? AccountFieldError.emptyName : null;

final RegExp _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

AccountFieldError? validateAccountEmail(String value) {
  final email = value.trim();
  if (email.isEmpty) return AccountFieldError.emptyEmail;
  // Conservative shape check only — the server stays the authority on
  // whether the mailbox exists. Length caps follow RFC 5321 path limits.
  if (email.length > 254 ||
      email.split('@').first.length > 64 ||
      email.contains('..') ||
      !_emailShape.hasMatch(email)) {
    return AccountFieldError.invalidEmail;
  }
  return null;
}

/// Signup enforces the length policy; login must NOT (an existing account
/// created under an older policy still has to be able to sign in).
AccountFieldError? validateAccountPassword(
  String value, {
  required bool signup,
}) {
  if (value.isEmpty) return AccountFieldError.emptyPassword;
  if (signup && value.length < kMinPasswordLength) {
    return AccountFieldError.shortPassword;
  }
  return null;
}

enum PasswordStrength { empty, weak, fair, strong, veryStrong }

const Set<String> _commonPasswords = {
  'password',
  'password1',
  '12345678',
  '123456789',
  'qwerty123',
  'letmein1',
  'hutatsu1',
  'iloveyou',
};

/// Advisory strength only — never a submit gate beyond [kMinPasswordLength],
/// so a long passphrase of one character class still signs up fine.
PasswordStrength passwordStrength(String value) {
  if (value.isEmpty) return PasswordStrength.empty;
  final lower = value.toLowerCase();
  final repeated = value.split('').toSet().length == 1;
  if (_commonPasswords.contains(lower) || repeated) {
    return PasswordStrength.weak;
  }
  var score = 0;
  if (value.length >= kMinPasswordLength) score += 2;
  if (value.length >= 12) score++;
  if (value.length >= 16) score++;
  final classes = [
    RegExp(r'[a-z]').hasMatch(value),
    RegExp(r'[A-Z]').hasMatch(value),
    RegExp(r'[0-9]').hasMatch(value),
    RegExp(r'[^A-Za-z0-9]').hasMatch(value),
  ].where((c) => c).length;
  if (classes >= 2) score++;
  if (classes >= 3) score++;
  if (classes >= 4) score++;
  return switch (score) {
    <= 1 => PasswordStrength.weak,
    2 => PasswordStrength.fair,
    3 || 4 => PasswordStrength.strong,
    _ => PasswordStrength.veryStrong,
  };
}

/// Canonical account providers, in display order — the whole list.
const List<({String id, String label})> kAccountProviders = [
  (id: 'apple', label: 'Apple'),
  (id: 'discord', label: 'Discord'),
  (id: 'github', label: 'GitHub'),
  (id: 'twitch', label: 'Twitch'),
  (id: 'x', label: 'X'),
];

/// Segmented strength meter shown under the signup password field while
/// typing. Labels are passed in so this widget stays l10n-agnostic.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({
    super.key,
    required this.password,
    required this.labelFor,
  });

  final String password;
  final String Function(PasswordStrength strength) labelFor;

  @override
  Widget build(BuildContext context) {
    final strength = passwordStrength(password);
    if (strength == PasswordStrength.empty) return const SizedBox.shrink();
    final filled = strength.index; // weak=1 .. veryStrong=4
    final color = switch (strength) {
      PasswordStrength.weak => AppColors.accent,
      PasswordStrength.fair => const Color(0xFFFFB020),
      PasswordStrength.strong => const Color(0xFF7CFC00),
      _ => const Color(0xFF2ECC71),
    };
    return Semantics(
      label: labelFor(strength),
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            for (var i = 1; i <= 4; i++) ...[
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= filled ? color : AppColors.surface2,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              if (i < 4) const SizedBox(width: 6),
            ],
            const SizedBox(width: 10),
            Text(
              labelFor(strength),
              style: AppText.caption.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tidy provider button row. Rendered ONLY when a real handler is wired
/// (S4 OAuth stack at merge): with no handler the caller shows nothing —
/// fail-closed, never a dead button that pretends to sign in.
class AccountProviderRow extends StatelessWidget {
  const AccountProviderRow({
    super.key,
    required this.onProvider,
    required this.labelFor,
  });

  final void Function(String providerId) onProvider;
  final String Function(String providerLabel) labelFor;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.center,
      children: [
        for (final provider in kAccountProviders)
          OutlinedButton(
            onPressed: () => onProvider(provider.id),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              side: const BorderSide(color: AppColors.hairline),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(labelFor(provider.label)),
          ),
      ],
    );
  }
}

/// Localized inline error text for a validation result (null = valid).
String? accountFieldErrorText(
  AppLocalizations l10n,
  AccountFieldError? error,
) => switch (error) {
  null => null,
  AccountFieldError.emptyName => l10n.nameRequired,
  AccountFieldError.emptyEmail => l10n.emailRequired,
  AccountFieldError.invalidEmail => l10n.invalidEmail,
  AccountFieldError.emptyPassword => l10n.passwordRequired,
  AccountFieldError.shortPassword => l10n.passwordMustBeAtLeast8Characters,
};

/// Localized strength label for [PasswordStrengthMeter].
String passwordStrengthLabel(AppLocalizations l10n, PasswordStrength s) =>
    switch (s) {
      PasswordStrength.empty => '',
      PasswordStrength.weak => l10n.passwordWeak,
      PasswordStrength.fair => l10n.passwordFair,
      PasswordStrength.strong => l10n.passwordStrong,
      PasswordStrength.veryStrong => l10n.passwordVeryStrong,
    };
