import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  test('backup strings exist in every supported locale', () {
    expect(AppLocalizations.supportedLocales, hasLength(12));
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final strings = <String>[
        l10n.backupKidsClosed,
        l10n.backupIncognitoClosed,
        l10n.backupProfileStillLoading,
        l10n.backupWrongPasswordOrChanged,
        l10n.backupFingerprintMismatchNothingRestored,
        l10n.backupContainsCredentialFieldsRefused,
        l10n.backupEncryptedCouldNotBeUsed,
        l10n.encryptedBackupSavedTitle,
        l10n.encryptedBackupKeepFingerprint,
        l10n.backupCredentialFieldsExcluded(1),
        l10n.backupCredentialFieldsExcluded(3),
        l10n.backupCouldNotSaveUnchanged,
        l10n.saveLegacyPlaintextTitle,
        l10n.saveLegacyPlaintextWarning,
        l10n.savePlaintextLabel,
        l10n.restoreLegacyPlaintextTitle,
        l10n.restoreLegacyPlaintextWarning,
        l10n.restoreLabel,
        l10n.createBackupSection,
        l10n.saveEncryptedBackupFile,
        l10n.saveEncryptedBackupSubtitle,
        l10n.saveLegacyPlaintextFile,
        l10n.saveLegacyPlaintextSubtitle,
        l10n.restoreBackupSection,
        l10n.passwordsDoNotMatch,
        l10n.encryptedBackupPasswordTitle,
        l10n.unlockEncryptedBackupTitle,
        l10n.encryptedBackupPasswordBody,
        l10n.unlockEncryptedBackupBody,
        l10n.confirmPasswordLabel,
        l10n.backupPinMismatchError,
        l10n.backupPinFieldLabel,
        l10n.confirmEncryptedBackupTitle,
        l10n.confirmEncryptedBackupBody,
        l10n.protectAddonBackupTitle,
        l10n.unlockAddonBackupTitle,
        l10n.protectAddonBackupBody,
        l10n.unlockAddonBackupBody,
        l10n.backupFormatNotHutatsu,
        l10n.backupFormatNewerVersion,
        l10n.backupFormatAddonUnsupported,
        l10n.portableExportFile,
        l10n.portableExportSubtitle,
        l10n.portableExportTitle,
        l10n.portableExportWarning,
        l10n.portableExportSaved(2),
      ];
      for (final s in strings) {
        expect(s.trim(), isNotEmpty, reason: '$locale: $s');
      }
      // Security anchors survive translation: the fingerprint is
      // named, and the excluded-field count is interpolated.
      expect(l10n.encryptedBackupKeepFingerprint, contains('SHA-256'));
      expect(l10n.confirmEncryptedBackupBody, contains('SHA-256'));
      expect(l10n.backupCredentialFieldsExcluded(3), contains('3'));
    }
  });

  test('Indonesian backup labels are translated, not English fallback', () {
    final id = lookupAppLocalizations(const Locale('id'));
    final en = lookupAppLocalizations(const Locale('en'));
    expect(id.saveEncryptedBackupFile, isNot(en.saveEncryptedBackupFile));
    expect(id.saveLegacyPlaintextWarning, contains('TIDAK terenkripsi'));
    expect(id.encryptedBackupPasswordBody, contains('tidak menyimpannya'));
    expect(id.confirmEncryptedBackupBody, contains('TIDAK diterapkan'));
  });
}
