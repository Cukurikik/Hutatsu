import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/encrypted_backup.dart';

// Siklus91 jarum90 RB5 plum: gate umur dicabut total (perintah
// owner) — seam encrypted_backup tidak boleh lagi menolak
// berdasar profil Kids; identity/incognito/konfirmasi tetap
// fail-closed.
void main() {
  const backup = EncryptedBackup();

  test('siklus91: seam encrypted_backup tanpa gate Kids', () {
    final src =
        File('lib/core/backup/encrypted_backup.dart').readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
  });

  test('siklus91: konteks terbuka lolos, incognito tetap menolak', () {
    backup.ensureGateOpen(
      const EncryptedBackupContext(
        identityLoaded: true,
        incognito: false,
        userConfirmed: true,
      ),
    );
    expect(
      () => backup.ensureGateOpen(
        const EncryptedBackupContext(
          identityLoaded: true,
          incognito: true,
          userConfirmed: true,
        ),
      ),
      throwsA(
        isA<EncryptedBackupException>().having(
          (e) => e.reason,
          'reason',
          EncryptedBackupReject.incognito,
        ),
      ),
    );
    expect(
      () => backup.ensureGateOpen(const EncryptedBackupContext()),
      throwsA(
        isA<EncryptedBackupException>().having(
          (e) => e.reason,
          'reason',
          EncryptedBackupReject.identityNotLoaded,
        ),
      ),
    );
  });
}
