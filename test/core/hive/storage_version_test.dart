import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hive/storage_version.dart';

void main() {
  group('StorageVersionGuard', () {
    test('fresh install stamps the current version', () {
      final d = StorageVersionGuard.evaluate(storedVersion: null);
      expect(d.action, StorageVersionAction.stampFresh);
      expect(d.mayOpen, isTrue);
    });

    test('same version opens without a stamp change', () {
      final d = StorageVersionGuard.evaluate(
        storedVersion: StorageVersionGuard.currentVersion,
      );
      expect(d.action, StorageVersionAction.open);
      expect(d.mayOpen, isTrue);
    });

    test('older version upgrades and restamps', () {
      final d = StorageVersionGuard.evaluate(storedVersion: 1, current: 2);
      expect(d.action, StorageVersionAction.upgrade);
      expect(d.mayOpen, isTrue);
    });

    test('newer stored version is a downgrade: blocked with a message', () {
      final d = StorageVersionGuard.evaluate(
        storedVersion: StorageVersionGuard.currentVersion + 1,
      );
      expect(d.action, StorageVersionAction.downgradeBlocked);
      expect(d.mayOpen, isFalse);
      expect(d.message, isNotEmpty);
      expect(d.message, contains('${StorageVersionGuard.currentVersion + 1}'));
    });

    test('corrupt stored version is blocked, never silently restamped', () {
      for (final bad in [0, -1]) {
        final d = StorageVersionGuard.evaluate(storedVersion: bad);
        expect(d.mayOpen, isFalse, reason: 'storedVersion=$bad');
        expect(d.action, StorageVersionAction.downgradeBlocked);
      }
    });
  });
}
