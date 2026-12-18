import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/tv/tv_text_field.dart';
import '../../core/ui/app_dialog.dart';
import '../../l10n/l10n.dart';

/// Password prompt for the encrypted backup file. The password is
/// returned once to the caller, never stored, and the text fields
/// are cleared before the dialog closes. [confirm] asks twice on
/// export; import asks once.
class EncryptedBackupPasswordDialog extends StatefulWidget {
  const EncryptedBackupPasswordDialog({super.key, required this.confirm});
  final bool confirm;
  @override
  State<EncryptedBackupPasswordDialog> createState() =>
      _EncryptedBackupPasswordDialogState();
}

class _EncryptedBackupPasswordDialogState
    extends State<EncryptedBackupPasswordDialog> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  String? _error;

  void _submit() {
    final password = _password.text;
    final bytes = utf8.encode(password).length;
    final error = bytes < 8 || bytes > 1024 || password.trim().isEmpty
        ? context.l10n.passwordMustBeAtLeast8Characters
        : widget.confirm && password != _confirmation.text
        ? 'Passwords do not match.'
        : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    _password.clear();
    _confirmation.clear();
    Navigator.of(context).pop(password);
  }

  Widget _field(TextEditingController controller, String label) {
    final decoration = InputDecoration(
      labelText: label,
      errorText: controller == _password ? _error : null,
    );
    if (sl.isRegistered<AppMode>() && sl<AppMode>().isTv) {
      return TvTextField(
        controller: controller,
        decoration: decoration,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        onSubmitted: (_) => _submit(),
      );
    }
    return TextField(
      controller: controller,
      decoration: decoration,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      onSubmitted: (_) => _submit(),
    );
  }

  @override
  Widget build(BuildContext context) => TvAlertDialog(
    title: widget.confirm
        ? 'Encrypted backup password'
        : 'Unlock encrypted backup',
    body: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.confirm
              ? 'This password encrypts the whole backup file. Hutatsu '
                    'cannot recover it — without it the backup cannot '
                    'be restored.'
              : 'Enter the password used when this encrypted backup '
                    'was saved. Nothing is restored yet.',
        ),
        const SizedBox(height: 12),
        _field(_password, context.l10n.password),
        if (widget.confirm) ...[
          const SizedBox(height: 12),
          _field(_confirmation, 'Confirm password'),
        ],
      ],
    ),
    actions: [
      TvAlertAction(
        label: context.l10n.cancel,
        onTap: () {
          _password.clear();
          _confirmation.clear();
          Navigator.of(context).pop();
        },
      ),
      TvAlertAction(
        label: 'Continue',
        primary: true,
        autofocus: true,
        onTap: _submit,
      ),
    ],
  );

  @override
  void dispose() {
    _password.clear();
    _confirmation.clear();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }
}

/// Shows the decrypted candidate's SHA-256 and requires the user to
/// type/paste that exact pin before anything is applied. The pin is
/// never auto-filled from the candidate; the returned string is what
/// the user entered and the service re-checks it exactly.
class EncryptedBackupPinDialog extends StatefulWidget {
  const EncryptedBackupPinDialog({super.key, required this.sha256Hex});
  final String sha256Hex;
  @override
  State<EncryptedBackupPinDialog> createState() =>
      _EncryptedBackupPinDialogState();
}

class _EncryptedBackupPinDialogState extends State<EncryptedBackupPinDialog> {
  final _pin = TextEditingController();
  String? _error;

  void _submit() {
    final entered = _pin.text.trim().toLowerCase();
    if (entered != widget.sha256Hex) {
      setState(
        () => _error =
            'That does not match the backup fingerprint. '
            'Nothing was restored.',
      );
      return;
    }
    _pin.clear();
    Navigator.of(context).pop(entered);
  }

  @override
  Widget build(BuildContext context) {
    final decoration = InputDecoration(
      labelText: 'Type the SHA-256 fingerprint to apply',
      errorText: _error,
    );
    final field = sl.isRegistered<AppMode>() && sl<AppMode>().isTv
        ? TvTextField(
            controller: _pin,
            decoration: decoration,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _submit(),
          )
        : TextField(
            controller: _pin,
            decoration: decoration,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _submit(),
          );
    return TvAlertDialog(
      title: 'Confirm encrypted backup',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'The backup was decrypted but NOT applied. Check this '
            'SHA-256 fingerprint against the one shown when the '
            'backup was created, then type it exactly to restore.',
          ),
          const SizedBox(height: 12),
          SelectableText(widget.sha256Hex),
          const SizedBox(height: 12),
          field,
        ],
      ),
      actions: [
        TvAlertAction(
          label: context.l10n.cancel,
          onTap: () {
            _pin.clear();
            Navigator.of(context).pop();
          },
        ),
        TvAlertAction(
          label: 'Restore',
          primary: true,
          autofocus: true,
          onTap: _submit,
        ),
      ],
    );
  }

  @override
  void dispose() {
    _pin.clear();
    _pin.dispose();
    super.dispose();
  }
}
