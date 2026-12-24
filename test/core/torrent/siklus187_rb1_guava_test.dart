import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/torrent/torrent_download_service.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const eventChannel =
      MethodChannel('com.hutatsu.app/torrent_download/events');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(eventChannel, null);
  });

  test('siklus187 non-Map download event dropped, stream stays alive',
      () async {
    messenger.setMockMethodCallHandler(eventChannel, (call) async => null);
    final received = <TorrentDownloadProgress>[];
    final errors = <Object>[];
    final svc = TorrentDownloadService(
      privacy: TorrentPrivacy(profileId: () => 'test187'),
    );
    final sub = svc.events().listen(received.add, onError: errors.add);
    await Future<void>.delayed(Duration.zero);
    for (final payload in <Object?>[
      'junk',
      42,
      null,
      {
        'id': 'dl1',
        'status': 'downloading',
        'progress': 0.5,
        'peers': 3,
        'downSpeedBps': 99,
      },
    ]) {
      await messenger.handlePlatformMessage(
        eventChannel.name,
        const StandardMethodCodec().encodeSuccessEnvelope(payload),
        (_) {},
      );
      await Future<void>.delayed(Duration.zero);
    }
    expect(errors, isEmpty);
    expect(received.single.id, 'dl1');
    expect(received.single.status, 'downloading');
    expect(received.single.progress, 0.5);
    expect(received.single.peers, 3);
    expect(received.single.downSpeedBps, 99);
    await sub.cancel();
  });
}
