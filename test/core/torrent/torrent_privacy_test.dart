// Ronde 58: per-profile P2P privacy consent gate. Without
// consent, streaming and download entry points throw before
// any native call — zero peer/tracker/DHT contact. The method
// channels are mocked; no torrent or magnet is real.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/torrent/torrent_download_service.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';
import 'package:hutatsu/core/torrent/torrent_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _magnet =
    'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  var profile = 'a';
  final calls = <MethodCall>[];

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('torrent_privacy');
    Hive.init(tempDir.path);
    await TorrentPrivacy.init();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    profile = 'a';
    calls.clear();
    await Hive.box<dynamic>(TorrentPrivacy.boxName).clear();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in [
      'com.spyou.watch_app/torrent',
      'com.spyou.watch_app/torrent_download',
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
        calls.add(call);
        if (call.method == 'startStream') {
          return {'id': 't1', 'localUrl': 'http://127.0.0.1:9/stream'};
        }
        return null;
      });
    }
  });

  TorrentPrivacy privacy() => TorrentPrivacy(profileId: () => profile);

  test('default is no consent; stream throws, zero native calls', () async {
    final service = TorrentService(privacy: privacy());
    expect(privacy().consented, isFalse);
    await expectLater(
      service.startStream(const ResourceUri(_magnet)),
      throwsA(isA<TorrentPrivacyConsentRequired>()),
    );
    expect(calls, isEmpty);
  });

  test('download enqueue throws without consent, zero native calls',
      () async {
    final downloads = TorrentDownloadService(privacy: privacy());
    await expectLater(
      downloads.enqueue(
        const EntityId('d1'),
        const ResourceUri(_magnet),
        allowMobileData: false,
        episode: 7,
      ),
      throwsA(isA<TorrentPrivacyConsentRequired>()),
    );
    expect(calls, isEmpty);
  });

  test('consent is per profile and forwards episode/fileIndex', () async {
    await privacy().setConsented(true);
    final service = TorrentService(privacy: privacy());
    final started = await service.startStream(
      const ResourceUri(_magnet),
      fileIndex: 3,
      episode: 7,
    );
    expect(started.localUrl.toString(), contains('127.0.0.1'));
    final start = calls.singleWhere((c) => c.method == 'startStream');
    expect((start.arguments as Map)['fileIndex'], 3);
    expect((start.arguments as Map)['episode'], 7);

    // Another profile has not consented: blocked again.
    profile = 'b';
    expect(privacy().consented, isFalse);
    await expectLater(
      service.startStream(const ResourceUri(_magnet)),
      throwsA(isA<TorrentPrivacyConsentRequired>()),
    );

    // Revoking stops consent immediately.
    profile = 'a';
    await privacy().setConsented(false);
    await expectLater(
      service.startStream(const ResourceUri(_magnet)),
      throwsA(isA<TorrentPrivacyConsentRequired>()),
    );
  });

  test('clearCache reaches native clear', () async {
    final service = TorrentService(privacy: privacy());
    await service.clearCache();
    expect(calls.map((c) => c.method), contains('clearCache'));
  });
}
