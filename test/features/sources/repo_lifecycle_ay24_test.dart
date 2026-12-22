import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/repository/repo_lifecycle.dart';
import 'package:hutatsu/features/sources/catalog_trust.dart';
import 'package:hutatsu/features/sources/managed_extension_catalog_screen.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';

void main() {
  group('AY24 satu enum tahap instal', () {
    test('derivasi dasar jujur per keadaan', () {
      expect(
        extensionInstallStage(installed: false),
        ExtensionInstallStage.notInstalled,
      );
      expect(
        extensionInstallStage(installed: true, enabled: true),
        ExtensionInstallStage.installedEnabled,
      );
      expect(
        extensionInstallStage(installed: true, enabled: false),
        ExtensionInstallStage.installedDisabled,
      );
      // Sakelar tidak diketahui tidak boleh diklaim menyala.
      expect(
        extensionInstallStage(installed: true),
        ExtensionInstallStage.installedSwitchUnknown,
      );
      expect(
        extensionInstallStage(installed: null),
        ExtensionInstallStage.unavailable,
      );
    });

    test('precedence: unavailable > installing > update > failed', () {
      expect(
        extensionInstallStage(
          installed: true,
          enabled: true,
          installing: true,
          updateAvailable: true,
          failed: true,
          unavailable: true,
        ),
        ExtensionInstallStage.unavailable,
      );
      expect(
        extensionInstallStage(
          installed: true,
          enabled: true,
          installing: true,
          updateAvailable: true,
          failed: true,
        ),
        ExtensionInstallStage.installing,
      );
      expect(
        extensionInstallStage(
          installed: true,
          enabled: false,
          updateAvailable: true,
          failed: true,
        ),
        ExtensionInstallStage.updateAvailable,
      );
      expect(
        extensionInstallStage(installed: false, failed: true),
        ExtensionInstallStage.failed,
      );
      // Update tanpa terpasang bukan updateAvailable.
      expect(
        extensionInstallStage(installed: false, updateAvailable: true),
        ExtensionInstallStage.notInstalled,
      );
    });

    test('sifat tahap konsisten', () {
      expect(ExtensionInstallStage.installing.isBusy, isTrue);
      expect(ExtensionInstallStage.notInstalled.canInstall, isTrue);
      expect(ExtensionInstallStage.failed.canInstall, isTrue);
      expect(ExtensionInstallStage.installedEnabled.canInstall, isFalse);
      expect(ExtensionInstallStage.unavailable.canInstall, isFalse);
      expect(ExtensionInstallStage.updateAvailable.isInstalled, isTrue);
      expect(ExtensionInstallStage.notInstalled.isInstalled, isFalse);
    });

    test('katalog + TV memetakan ke enum yang sama', () {
      const entry = ManagedExtensionCatalogEntry(
        id: 'x',
        name: 'X',
        origin: ManagedExtensionOrigin.community,
        installState: ManagedExtensionInstallState.installed,
      );
      expect(
        entry.installStage,
        ExtensionInstallStage.installedSwitchUnknown,
      );
      const updating = ManagedExtensionCatalogEntry(
        id: 'x',
        name: 'X',
        origin: ManagedExtensionOrigin.community,
        installState: ManagedExtensionInstallState.available,
        installProgress: 0.5,
      );
      expect(updating.installStage, ExtensionInstallStage.installing);
      expect(
        const ManagedExtensionTvStatus(
          installState: ManagedExtensionTvInstallState.installedDisabled,
        ).installStage,
        ExtensionInstallStage.installedDisabled,
      );
      expect(
        const ManagedExtensionTvStatus(
          installState: ManagedExtensionTvInstallState.failed,
        ).installStage,
        ExtensionInstallStage.failed,
      );
    });

    test('progress katalog lewat stage, label sama', () {
      expect(
        catalogInstallProgress(installing: true, installed: false).label,
        'Memasang…',
      );
      expect(
        catalogInstallProgress(installing: false, installed: true).label,
        'Terpasang',
      );
      expect(
        catalogInstallProgress(installing: false, installed: false).label,
        'Pasang',
      );
    });
  });

  group('AY24 add duplikat + remove kepemilikan bersama', () {
    test('outcome add bernama', () {
      expect(
        repoAddOutcome(wasVisibleToProfile: true, wasStoredOnDevice: true),
        RepoAddOutcome.alreadyInProfile,
      );
      expect(
        repoAddOutcome(wasVisibleToProfile: false, wasStoredOnDevice: true),
        RepoAddOutcome.claimedExisting,
      );
      expect(
        repoAddOutcome(wasVisibleToProfile: false, wasStoredOnDevice: false),
        RepoAddOutcome.addedNew,
      );
    });

    test('impak remove bernama dari pemilik lain', () {
      expect(
        repoRemoveImpact(inProfile: true, otherOwnerCount: 0),
        RepoRemoveImpact.lastOwnerRemovedFromDevice,
      );
      expect(
        repoRemoveImpact(inProfile: true, otherOwnerCount: 2),
        RepoRemoveImpact.otherProfilesKeepOnDevice,
      );
      expect(
        repoRemoveImpact(inProfile: false, otherOwnerCount: 0),
        RepoRemoveImpact.notInProfile,
      );
    });
  });
}
