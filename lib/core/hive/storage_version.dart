/// AY58: one global storage version for every Hive box, with a
/// downgrade guard that explains itself.
///
/// Before this, boxes carried no global version: installing an
/// older build over newer data opened the boxes blindly and could
/// silently misread or overwrite fields it did not understand.
/// The guard decision is pure so boot can apply it before opening
/// credential/library boxes: fresh installs stamp, older data
/// upgrades and restamps, newer data (a downgrade) and corrupt
/// stamps are blocked with a message instead of being opened or
/// silently restamped. Wiring into boot is board work owned by
/// the boot territory; this is the proven decision core.
enum StorageVersionAction {
  /// No stamp yet: fresh install, stamp [StorageVersionGuard.currentVersion].
  stampFresh,

  /// Stamp matches: open as-is.
  open,

  /// Stamp is older: run migrations, then restamp.
  upgrade,

  /// Stamp is newer or corrupt: do not open, show [StorageVersionDecision.message].
  downgradeBlocked,
}

class StorageVersionDecision {
  const StorageVersionDecision(this.action, {this.message = ''});

  final StorageVersionAction action;

  /// User-facing explanation; non-empty exactly when blocked.
  final String message;

  bool get mayOpen => action != StorageVersionAction.downgradeBlocked;
}

abstract final class StorageVersionGuard {
  /// Bump when a box schema change makes older builds unsafe.
  static const int currentVersion = 1;

  /// Hive box holding the stamp; opened before any other box.
  static const String metaBoxName = 'hutatsu_meta';

  /// Key of the stamp inside [metaBoxName].
  static const String stampKey = 'storage_version';

  static StorageVersionDecision evaluate({
    required int? storedVersion,
    int current = currentVersion,
  }) {
    if (storedVersion == null) {
      return const StorageVersionDecision(StorageVersionAction.stampFresh);
    }
    if (storedVersion == current) {
      return const StorageVersionDecision(StorageVersionAction.open);
    }
    if (storedVersion > 0 && storedVersion < current) {
      return const StorageVersionDecision(StorageVersionAction.upgrade);
    }
    return StorageVersionDecision(
      StorageVersionAction.downgradeBlocked,
      message:
          'This data was created by a newer Hutatsu '
          '(storage version $storedVersion, this build supports '
          '$current). Update Hutatsu to open it; nothing '
          'was changed.',
    );
  }
}
