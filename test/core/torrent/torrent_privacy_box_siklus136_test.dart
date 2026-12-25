import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('torrentpriv136');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  TorrentPrivacy privacy() =>
      TorrentPrivacy(profileId: () => 'owner-a:default');
  const key = 'p2pConsent:owner-a:default';

  test('foreign typed box fails closed, zero writes, box intact', () async {
    final foreign = await Hive.openBox<String>(TorrentPrivacy.boxName);
    await foreign.put(key, 'true');
    expect(privacy().consented, isFalse);
    expect(() => privacy().requireConsent(),
        throwsA(isA<TorrentPrivacyConsentRequired>()));
    await privacy().setConsented(true);
    await TorrentPrivacy.init();
    expect(foreign.get(key), 'true');
    expect(foreign.length, 1);
    expect(privacy().consented, isFalse);
  });

  test('Object box is read and written, corrupt value not consent', () async {
    final box = await Hive.openBox<Object>(TorrentPrivacy.boxName);
    await box.put(key, 'yes');
    expect(privacy().consented, isFalse);
    await box.put(key, true);
    expect(privacy().consented, isTrue);
    await privacy().setConsented(false);
    expect(privacy().consented, isFalse);
  });

  test('closed box reads no consent, set no-op tanpa reopen (semantik siklus252)', () async {
    expect(privacy().consented, isFalse);
    await privacy().setConsented(true);
    expect(privacy().consented, isFalse);
    expect(Hive.isBoxOpen(TorrentPrivacy.boxName), isFalse);
    final sentinel = TorrentPrivacy(
        profileId: () => TorrentPrivacy.notLoadedProfileId);
    await sentinel.setConsented(true);
    expect(sentinel.consented, isFalse);
  });
}
