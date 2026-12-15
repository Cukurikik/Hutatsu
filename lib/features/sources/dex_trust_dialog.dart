import 'package:flutter/material.dart';

import '../../core/dexgate/dex_trust.dart';
import '../../core/ui/app_dialog.dart';
import '../../l10n/l10n.dart';

/// Confirmation dialog for DEX trust challenges (phone + TV via
/// [AppDialog], which is D-pad trapped on TV). Destructive styling lands
/// initial focus on Cancel: a stray OK must never trust new code.
/// Back / tap-outside / Cancel all decline.
Future<bool> showDexTrustConfirm(
  BuildContext context,
  DexTrustChallenge challenge,
) {
  final l10n = context.l10n;
  final name = challenge.displayName;
  final reasonText = switch (challenge.reason) {
    DexTrustReason.firstInstall => l10n.dexTrustFirstInstall(name),
    DexTrustReason.signerChanged => l10n.dexTrustSignerChanged(
      name,
      '${challenge.oldCode}',
      '${challenge.newCode}',
    ),
    DexTrustReason.signerMissing => l10n.dexTrustSignerMissing(name),
    DexTrustReason.hashChangedUnsignedUpdate => l10n.dexTrustUnsignedUpdate(
      name,
      '${challenge.oldCode}',
      '${challenge.newCode}',
    ),
    DexTrustReason.hashChangedUpdate => l10n.dexTrustHashChangedUpdate(
      name,
      '${challenge.oldCode}',
      '${challenge.newCode}',
    ),
    DexTrustReason.legacyUnpinned ||
    DexTrustReason.pinStoreCorrupt => l10n.dexTrustLegacy(name),
    DexTrustReason.hashMismatchPin => l10n.dexTrustHashMismatch(name),
    // Unreadable is a hard reject and never reaches this dialog through
    // the quarantine UI; if it somehow does, say so honestly instead of
    // dressing it up as a first install (R52 review MEDIUM-3).
    DexTrustReason.unreadable => l10n.dexQuarantineReasonUnreadable,
    _ => l10n.dexTrustRefusedGeneric,
  };
  String short(String hash) =>
      hash.length > 16 ? '${hash.substring(0, 16)}…' : hash;
  final lines = <String>[
    reasonText,
    '',
    l10n.dexTrustFullAccess,
    if (challenge.repoLabel.isNotEmpty) l10n.dexTrustRepo(challenge.repoLabel),
    if (challenge.hash.isNotEmpty) l10n.dexTrustFileHash(short(challenge.hash)),
    for (final signer in challenge.signers)
      l10n.dexTrustSigner(short(signer)),
    '',
    if (challenge.permissions.isEmpty)
      l10n.dexTrustNoPermissions
    else ...[
      l10n.dexTrustPermissions,
      ...challenge.permissions.take(20),
      if (challenge.permissions.length > 20)
        '+${challenge.permissions.length - 20}',
    ],
  ];
  return AppDialog.confirm(
    context,
    title: l10n.dexTrustTitle,
    message: lines.join('\n'),
    confirmLabel: l10n.dexTrustAccept,
    destructive: true,
  );
}

/// Snackbar text for an install/update failure: a trust-gate refusal is
/// mapped per reason, anything else keeps the caller's fallback message.
/// Every DEX install/update catch uses this so no screen leaks the raw
/// English `DexTrustRefused.toString()` (R52 review MEDIUM-4).
String dexTrustFailureMessage(
  AppLocalizations l10n,
  Object error,
  String fallback,
) => error is DexTrustRefused
    ? dexTrustRefusalMessage(l10n, error)
    : fallback;

/// Localized one-line reason for a quarantined extension.
String dexQuarantineReasonText(AppLocalizations l10n, DexTrustReason reason) {
  return switch (reason) {
    DexTrustReason.legacyUnpinned => l10n.dexQuarantineReasonLegacy,
    DexTrustReason.hashMismatchPin => l10n.dexQuarantineReasonHashMismatch,
    DexTrustReason.signerChanged => l10n.dexQuarantineReasonSignerChanged,
    DexTrustReason.signerMissing => l10n.dexQuarantineReasonSignerMissing,
    DexTrustReason.pinStoreCorrupt => l10n.dexQuarantineReasonCorrupt,
    DexTrustReason.unreadable => l10n.dexQuarantineReasonUnreadable,
    _ => l10n.dexQuarantineReasonLegacy,
  };
}

/// Honest, reason-specific refusal message for snackbars.
String dexTrustRefusalMessage(AppLocalizations l10n, DexTrustRefused error) {
  return switch (error.reason) {
    DexTrustReason.hashMismatchIndex => l10n.dexTrustRefusedHash,
    DexTrustReason.indexSignerMismatch ||
    DexTrustReason.packageMismatch => l10n.dexTrustRefusedSigner,
    DexTrustReason.downgrade => l10n.dexTrustRefusedDowngrade,
    DexTrustReason.unreadable ||
    DexTrustReason.fileTooLarge ||
    DexTrustReason.malformedIntegrityField ||
    DexTrustReason.versionUnknown ||
    DexTrustReason.versionMismatch => l10n.dexTrustRefusedUnreadable,
    _ => l10n.dexTrustRefusedGeneric,
  };
}

/// Quarantined extensions section for the sources screens: present on
/// device, not loaded, each awaiting explicit verification. Shows a
/// verifying state while boot verification is still running instead of
/// pretending the list is empty.
class DexQuarantineSection extends StatefulWidget {
  const DexQuarantineSection({
    super.key,
    required this.ecosystem,
    required this.onAccept,
  });

  final DexEcosystem ecosystem;

  /// Called after the user confirms the trust dialog for [entry].
  final Future<void> Function(DexQuarantineEntry entry) onAccept;

  @override
  State<DexQuarantineSection> createState() => _DexQuarantineSectionState();
}

class _DexQuarantineSectionState extends State<DexQuarantineSection> {
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    DexQuarantine.addListener(_refresh);
  }

  @override
  void dispose() {
    DexQuarantine.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _verify(DexQuarantineEntry entry) async {
    if (entry.reason == DexTrustReason.unreadable) return;
    final challenge = DexTrustChallenge(
      identity: entry.identity,
      ecosystem: entry.ecosystem,
      displayName: entry.displayName,
      reason: entry.reason,
      oldCode: 0,
      newCode: entry.code,
      hash: entry.hash,
      signers: entry.signers,
      permissions: entry.permissions,
    );
    final accepted = await showDexTrustConfirm(context, challenge);
    if (!accepted || !mounted) return;
    setState(() => _busy.add(entry.identity));
    try {
      await widget.onAccept(entry);
    } finally {
      if (mounted) setState(() => _busy.remove(entry.identity));
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = DexQuarantine.entriesFor(widget.ecosystem);
    final verifying = DexQuarantine.isVerifying(widget.ecosystem);
    if (entries.isEmpty && !verifying) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.dexQuarantineTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(verifying ? l10n.dexVerifying : l10n.dexQuarantineBody),
            for (final entry in entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.displayName),
                subtitle: Text(dexQuarantineReasonText(l10n, entry.reason)),
                // Unreadable is a hard reject: no Verify button promising
                // a verification that cannot happen (MEDIUM-3).
                trailing: entry.reason == DexTrustReason.unreadable
                    ? null
                    : FilledButton(
                        onPressed: _busy.contains(entry.identity)
                            ? null
                            : () => _verify(entry),
                        child: Text(l10n.dexQuarantineVerify),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
