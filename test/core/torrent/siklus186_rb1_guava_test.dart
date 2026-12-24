import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';
import 'package:hutatsu/core/torrent/torrent_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.hutatsu.app/torrent');
  const eventChannel = MethodChannel('com.hutatsu.app/torrent/events');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  TorrentService makeService() =>
      TorrentService(privacy: TorrentPrivacy(profileId: () => 'test186'));

  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('torrent186');
    Hive.init(dir.path);
    await TorrentPrivacy.init();
    await TorrentPrivacy(profileId: () => 'test186').setConsented(true);
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(eventChannel, null);
  });

  test('siklus186 startStream mistyped id/localUrl fail closed', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'startStream') {
        return {'id': 123, 'localUrl': 456};
      }
      return null;
    });
    final r = await makeService().startStream(ResourceUri('magnet:x'));
    expect(r.id, '');
    expect(r.localUrl, '');
  });

  test('siklus186 startStream valid id/localUrl preserved exactly', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'startStream') {
        return {'id': 'abc', 'localUrl': 'http://127.0.0.1:9/stream'};
      }
      return null;
    });
    final r = await makeService().startStream(ResourceUri('magnet:x'));
    expect(r.id, 'abc');
    expect(r.localUrl, 'http://127.0.0.1:9/stream');
  });

  test('siklus186 non-Map event dropped, stream stays alive', () async {
    messenger.setMockMethodCallHandler(eventChannel, (call) async => null);
    final received = <TorrentProgress>[];
    final errors = <Object>[];
    final sub = makeService().events().listen(
      received.add,
      onError: errors.add,
    );
    await Future<void>.delayed(Duration.zero);
    for (final payload in <Object?>[
      'junk',
      42,
      {'id': 'new', 'state': 'ready', 'bufferPct': 0.5},
    ]) {
      await messenger.handlePlatformMessage(
        eventChannel.name,
        const StandardMethodCodec().encodeSuccessEnvelope(payload),
        (_) {},
      );
      await Future<void>.delayed(Duration.zero);
    }
    expect(errors, isEmpty);
    expect(received.single.id, 'new');
    expect(received.single.state, TorrentState.ready);
    expect(received.single.bufferPct, 0.5);
    await sub.cancel();
  });
}
