import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// AY15 RB2: PersonalTitleStore (personal_titles, kunci
/// `o:owner:profile::`) dan MusicLibraryStore (music_library,
/// kunci `kind:profileId`) adalah store per-profil hidup yang
/// tidak punya purge dan box-nya absen dari sapuan
/// _deleteLocalProfileData — prefix `p:id::` AY14 tidak akan
/// pernah cocok skema kunci keduanya, jadi data profil terhapus
/// bangkit bila id dipakai ulang. Wiring hapus-profil injector
/// harus memanggil purge keduanya, ter-guard isRegistered seperti
/// saudaranya (keduanya terdaftar sesudah ViewerProfileStore).
void main() {
  test('injector onProfileDataDeleted me-wire purge personal titles '
      'dan music library', () {
    final injector = File('lib/core/di/injector.dart').readAsStringSync();
    final start = injector.indexOf('onProfileDataDeleted:');
    expect(start, greaterThanOrEqualTo(0));
    final block = injector.substring(start, start + 6000);
    expect(block, contains('PersonalTitleStore'));
    expect(block, contains('MusicLibraryStore'));
  });
}
