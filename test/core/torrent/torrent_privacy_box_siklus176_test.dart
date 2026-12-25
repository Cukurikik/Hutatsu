import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';

void main() {
  late Directory dir;
  late TorrentPrivacy privacy;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tp176');
    Hive.init(dir.path);
    privacy = TorrentPrivacy(profileId: () => 'owner1:default');
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('typed int box: tulis versi int sah, init aman (semantik siklus252)', () async {
    final foreign = await Hive.openBox<int>(TorrentPrivacy.boxName);
    await foreign.put('k', 7);
    expect(privacy.consented, isFalse);
    await TorrentPrivacy.init();
    await privacy.setConsented(true);
    expect(foreign.length, 2);
    expect(foreign.get('k'), 7);
    expect(privacy.consented, isTrue);
  });
  test('mistyped dynamic defaults, overwrite works', () async {
    final box = await Hive.openBox<dynamic>(TorrentPrivacy.boxName);
    await box.put('p2pConsent:owner1:default', 'junk');
    expect(privacy.consented, isFalse);
    await privacy.setConsented(true);
    expect(privacy.consented, isTrue);
    await privacy.setConsented(false);
    expect(privacy.consented, isFalse);
  });
  test('Object box round-trip', () async {
    await Hive.openBox<Object>(TorrentPrivacy.boxName);
    await privacy.setConsented(true);
    expect(privacy.consented, isTrue);
  });
  test('Object? box round-trip', () async {
    await Hive.openBox<Object?>(TorrentPrivacy.boxName);
    await privacy.setConsented(true);
    expect(privacy.consented, isTrue);
  });
  test('not-loaded identity never consents, sentinel cleaned', () async {
    final box = await Hive.openBox<dynamic>(TorrentPrivacy.boxName);
    await box.put('p2pConsent:${TorrentPrivacy.notLoadedProfileId}', true);
    final anon = TorrentPrivacy(
      profileId: () => TorrentPrivacy.notLoadedProfileId,
    );
    expect(anon.consented, isFalse);
    await anon.setConsented(true);
    expect(anon.consented, isFalse);
    expect(
      box.containsKey('p2pConsent:${TorrentPrivacy.notLoadedProfileId}'),
      isFalse,
    );
  });
  test('init cleans legacy keys, keeps owner-scoped', () async {
    final box = await Hive.openBox<dynamic>(TorrentPrivacy.boxName);
    await box.put('p2pConsent:default', true);
    await box.put('p2pConsent:owner1:default', true);
    await TorrentPrivacy.init();
    expect(box.containsKey('p2pConsent:default'), isFalse);
    expect(privacy.consented, isTrue);
  });
}
