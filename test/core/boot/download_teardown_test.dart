// S6: DownloadManager.dispose() must actually be called on the
// final teardown (detached), and must NOT fire on paused/hidden
// where background downloads keep running.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/app_lifecycle_controller.dart';
import 'package:hutatsu/core/boot/app_sync_controller.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/torrent/torrent_download_service.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';

class _EmptyCatalogue implements CatalogueRepository {
  @override
  noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #sources) {
      return Future.value(const <VideoSource>[]);
    }
    return super.noSuchMethod(invocation);
  }
}

class _CountingManager extends DownloadManager {
  _CountingManager(super.catalogue, {required super.torrentSvc});
  var disposeCalls = 0;
  @override
  void dispose() {
    disposeCalls++;
    super.dispose();
  }
}


class _FakeTorrentSvc extends TorrentDownloadService {
  _FakeTorrentSvc()
    : super(privacy: TorrentPrivacy(profileId: () => 'test'));
  @override
  Stream<TorrentDownloadProgress> events() =>
      const Stream<TorrentDownloadProgress>.empty();
}

class _SpySync extends HutatsuAppSyncController {
  @override
  void syncOnResume() {}
  @override
  Future<void> checkSubscriptions({bool syncCloudStream = false}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('detached disposes DownloadManager, paused does not', () async {
    final manager =
        _CountingManager(_EmptyCatalogue(), torrentSvc: _FakeTorrentSvc());
    sl.registerSingleton<DownloadManager>(
      manager,
      dispose: (m) => m.dispose(),
    );
    addTearDown(() => sl.reset());
    final controller = HutatsuAppLifecycleController(sync: _SpySync());
    addTearDown(controller.dispose);

    controller.didChangeAppLifecycleState(AppLifecycleState.paused);
    controller.didChangeAppLifecycleState(AppLifecycleState.hidden);
    expect(manager.disposeCalls, 0,
        reason: 'background downloads must survive paused/hidden');

    controller.didChangeAppLifecycleState(AppLifecycleState.detached);
    expect(manager.disposeCalls, 1,
        reason: 'S6: final teardown must call dispose()');
  });

  test('detached with no DownloadManager registered is a no-op', () {
    final controller = HutatsuAppLifecycleController(sync: _SpySync());
    addTearDown(controller.dispose);
    controller.didChangeAppLifecycleState(AppLifecycleState.detached);
  });
}
