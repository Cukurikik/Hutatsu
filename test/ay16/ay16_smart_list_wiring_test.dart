import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/home/library_bulk_smart.dart';

/// AY16 RB2: SmartListStore (box library_smart_lists, kunci
/// sl:sha256(owner:profile)) sudah punya forgetProfile tetapi
/// NOL instansiasi/registrasi produksi dan blok
/// onProfileDataDeleted injector tidak memanggilnya — sisa
/// AY15. Prefix sapuan p:id:: tidak akan pernah cocok kunci
/// hash sl:..., jadi wiring produksi + purge ter-guard wajib
/// ada, dan gate-nya identity+incognito saja: gate umur
/// (isKids) sudah dihapus owner total, jangan kembali.
void main() {
  test('injector mendaftarkan SmartListStore produksi', () {
    final injector = File('lib/core/di/injector.dart').readAsStringSync();
    expect(injector, contains('SmartListStore.init()'));
    expect(injector, contains('registerSingleton<SmartListStore>'));
  });

  test('injector onProfileDataDeleted me-wire purge smart lists', () {
    final injector = File('lib/core/di/injector.dart').readAsStringSync();
    final start = injector.indexOf('onProfileDataDeleted:');
    expect(start, greaterThanOrEqualTo(0));
    final block = injector.substring(start, start + 7000);
    expect(block, contains('SmartListStore'));
    expect(block, contains('forgetProfile(owner, id.value)'));
  });

  group('forgetProfile perilaku', () {
    late Directory dir;
    String? identity;
    var gate = true;
    late SmartListStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ay16_smart_lists');
      Hive.init(dir.path);
      await SmartListStore.init();
      identity = 'owner1:victim';
      gate = true;
      store = SmartListStore(identity: () => identity, gateOpen: () => gate);
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('purge gate-tertutup hanya identitas itu; id pakai ulang '
        'kosong, pemilik lain ber-id sama utuh', () async {
      await store.create('Punya korban', const SmartListRule());
      identity = 'owner2:victim';
      await store.create('Punya tetangga', const SmartListRule());
      identity = 'owner1:other';
      await store.create('Profil lain', const SmartListRule());
      // Sesi sekarang gate tertutup (incognito/belum loaded):
      // purge hapus-profil tidak boleh terblokir gate sesi.
      gate = false;
      await store.forgetProfile('owner1', 'victim');
      gate = true;
      identity = 'owner1:victim';
      expect(store.all(), isEmpty);
      identity = 'owner2:victim';
      expect(store.all().single.name, 'Punya tetangga');
      identity = 'owner1:other';
      expect(store.all().single.name, 'Profil lain');
    });
  });
}
