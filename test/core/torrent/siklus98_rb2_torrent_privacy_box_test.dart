import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';

// Siklus98 RB2 lime: a closed or foreign-typed open
// 'torrent_privacy' box must fail closed (never consented,
// writes inert) instead of crashing with HiveError.
void main() {
  late Directory tempDir;

  TorrentPrivacy privacy() =>
      TorrentPrivacy(profileId: () => 'owner1:profile1');

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('torrent98_test');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('closed box: not consented, requireConsent throws consent', () {
    expect(privacy().consented, isFalse);
    expect(
      () => privacy().requireConsent(),
      throwsA(isA<TorrentPrivacyConsentRequired>()),
    );
  });

  test('closed box: setConsented inert, no reopen', () async {
    await privacy().setConsented(true);
    expect(Hive.isBoxOpen(TorrentPrivacy.boxName), isFalse);
    expect(privacy().consented, isFalse);
  });

  test('foreign-typed open box: not consented, init no crash', () async {
    await Hive.openBox<int>(TorrentPrivacy.boxName);
    expect(privacy().consented, isFalse);
    expect(
      () => privacy().requireConsent(),
      throwsA(isA<TorrentPrivacyConsentRequired>()),
    );
    await TorrentPrivacy.init();
    expect(privacy().consented, isFalse);
  });

  test('typed int open box: tulis versi int sah (semantik siklus252)', () async {
    final foreign = await Hive.openBox<int>(TorrentPrivacy.boxName);
    await foreign.put('keep', 7);
    await privacy().setConsented(true);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 2);
    expect(privacy().consented, isTrue);
  });

  test('normal box: junk not consent, real consent still works', () async {
    await TorrentPrivacy.init();
    final box = Hive.box(TorrentPrivacy.boxName);
    await box.put('p2pConsent:owner1:profile1', 'yes');
    expect(privacy().consented, isFalse);
    await privacy().setConsented(true);
    expect(privacy().consented, isTrue);
    privacy().requireConsent();
    await privacy().setConsented(false);
    expect(privacy().consented, isFalse);
  });
}
