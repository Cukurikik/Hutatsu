import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/backup_service.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  test('notification restore keys resolve in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      expect(l10n.restoreSubscribedShowFailed.trim(), isNotEmpty,
          reason: '$locale subscribed show');
      expect(l10n.restoreDeletedNotificationFailed.trim(), isNotEmpty,
          reason: '$locale deleted notification');
      expect(l10n.restoreNotificationFailed.trim(), isNotEmpty,
          reason: '$locale notification');
    }
  });

  test('en keeps the old core labels, id is Indonesian', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final id = await AppLocalizations.delegate.load(const Locale('id'));
    expect(en.restoreSubscribedShowFailed, 'A subscribed show');
    expect(en.restoreDeletedNotificationFailed, 'A deleted notification');
    expect(en.restoreNotificationFailed, 'A notification');
    expect(id.restoreSubscribedShowFailed, 'Acara yang dilanggan');
    expect(id.restoreDeletedNotificationFailed, 'Notifikasi yang dihapus');
    expect(id.restoreNotificationFailed, 'Sebuah notifikasi');
  });

  test('structured notification failures still count as failures', () {
    const clean = RestoreReport(restored: {}, failures: []);
    expect(clean.hasFailures, isFalse);
    for (final r in const [
      RestoreReport(restored: {}, failures: [], subscribedShowFailures: 2),
      RestoreReport(
          restored: {}, failures: [], deletedNotificationFailures: 1),
      RestoreReport(restored: {}, failures: [], notificationFailures: 3),
    ]) {
      expect(r.hasFailures, isTrue);
    }
  });
}
