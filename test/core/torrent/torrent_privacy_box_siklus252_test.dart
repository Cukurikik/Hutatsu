// Siklus252: TorrentPrivacy box torrent_privacy asing/tertutup
// harus fail-closed (consented=false, ConsentRequired), bukan
// throw HiveError yang melumpuhkan gate privasi P2P. Nilai
// junk termasuk double 1.0 tidak boleh jadi consent.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';

void main() {
  late Directory tmp;
  const id = 'owner1:prof1';
  const key = 'p2pConsent:owner1:prof1';
  TorrentPrivacy privacy() => TorrentPrivacy(profileId: () => id);

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('torrent252');
    Hive.init(tmp.path);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('box dynamic sah: round-trip + legacy + cleanup init persis',
      () async {
    final box = await Hive.openBox(TorrentPrivacy.boxName);
    final p = privacy();
    expect(p.consented, isFalse);
    await p.setConsented(true);
    expect(box.get(key), TorrentPrivacy.currentConsentVersion);
    expect(p.consented, isTrue);
    await p.setConsented(false);
    expect(box.get(key), isFalse);
    expect(p.consented, isFalse);
    await box.put(key, true);
    expect(p.consented, isTrue);
    await box.put('p2pConsent:__profile_not_loaded__', 1);
    await box.put('p2pConsent:legacyonly', 1);
    await TorrentPrivacy.init();
    expect(box.containsKey('p2pConsent:__profile_not_loaded__'), isFalse);
    expect(box.containsKey('p2pConsent:legacyonly'), isFalse);
    expect(box.get(key), isTrue);
  });

  test('Box<Object?> sah: round-trip', () async {
    await Hive.openBox<Object?>(TorrentPrivacy.boxName);
    final p = privacy();
    await p.setConsented(true);
    expect(p.consented, isTrue);
    await p.setConsented(false);
    expect(p.consented, isFalse);
  });

  test('Box<int> sah sebagian: versi terbaca, tulis bool ditolak utuh',
      () async {
    final box = await Hive.openBox<int>(TorrentPrivacy.boxName);
    await box.put(key, TorrentPrivacy.currentConsentVersion);
    final p = privacy();
    expect(p.consented, isTrue);
    await p.setConsented(false);
    expect(box.length, 1);
    expect(box.get(key), TorrentPrivacy.currentConsentVersion);
  });

  test('Box<bool> sah sebagian: legacy terbaca, tulis int ditolak utuh',
      () async {
    final box = await Hive.openBox<bool>(TorrentPrivacy.boxName);
    await box.put(key, true);
    final p = privacy();
    expect(p.consented, isTrue);
    await p.setConsented(true);
    expect(box.length, 1);
    expect(box.get(key), isTrue);
    await p.setConsented(false);
    expect(p.consented, isFalse);
    expect(box.get(key), isFalse);
  });

  test('box asing String: fail-closed, zero-write utuh, init aman',
      () async {
    final box = await Hive.openBox<String>(TorrentPrivacy.boxName);
    await box.put(key, 'yes');
    await box.put('p2pConsent:legacyonly', 'x');
    final p = privacy();
    expect(p.consented, isFalse);
    expect(p.requireConsent, throwsA(isA<TorrentPrivacyConsentRequired>()));
    await p.setConsented(true);
    await TorrentPrivacy.init();
    expect(box.length, 2);
    expect(box.get(key), 'yes');
    expect(box.get('p2pConsent:legacyonly'), 'x');
  });

  test('box asing double: fail-closed, zero-write utuh', () async {
    final box = await Hive.openBox<double>(TorrentPrivacy.boxName);
    await box.put(key, 1.0);
    final p = privacy();
    expect(p.consented, isFalse);
    await p.setConsented(true);
    expect(box.length, 1);
    expect(box.get(key), 1.0);
  });

  test('junk dynamic: String/int versi lain/double 1.0 bukan consent',
      () async {
    final box = await Hive.openBox(TorrentPrivacy.boxName);
    final p = privacy();
    await box.put(key, 'yes');
    expect(p.consented, isFalse);
    await box.put(key, 2);
    expect(p.consented, isFalse);
    await box.put(key, 1.0);
    expect(p.consented, isFalse);
    expect(p.requireConsent, throwsA(isA<TorrentPrivacyConsentRequired>()));
  });

  test('box tertutup: fail-closed tanpa reopen', () async {
    final box = await Hive.openBox(TorrentPrivacy.boxName);
    final p = privacy();
    await p.setConsented(true);
    expect(p.consented, isTrue);
    await box.close();
    expect(p.consented, isFalse);
    expect(p.requireConsent, throwsA(isA<TorrentPrivacyConsentRequired>()));
    await p.setConsented(true);
    await TorrentPrivacy(profileId: () => '__profile_not_loaded__')
        .setConsented(true);
    expect(Hive.isBoxOpen(TorrentPrivacy.boxName), isFalse);
  });
}
