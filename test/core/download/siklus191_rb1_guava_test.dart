// siklus191: satu entri volume native malformed tidak
// boleh membuang seluruh listDownloadVolumes; volume
// sah dipertahankan, field mistyped ke default existing.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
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

class _FakeTorrentSvc extends TorrentDownloadService {
  _FakeTorrentSvc()
    : super(privacy: TorrentPrivacy(profileId: () => 'test'));

  @override
  Stream<TorrentDownloadProgress> events() =>
      const Stream<TorrentDownloadProgress>.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DownloadManager manager;
  Object? channelResult;

  setUp(() {
    channelResult = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(DownloadManager.downloadChannel, (
          call,
        ) async {
          if (call.method == 'listDownloadVolumes') return channelResult;
          return null;
        });
    manager = DownloadManager(
      _EmptyCatalogue(),
      torrentSvc: _FakeTorrentSvc(),
      platform: const PlatformInfo.android(),
    );
  });

  tearDown(() {
    manager.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(DownloadManager.downloadChannel, null);
  });

  test('siklus191 entri malformed tidak membuang volume sah', () async {
    channelResult = <dynamic>[
      {'path': '/storage/emulated/0/Android/data/x', 'label': 'Internal', 'removable': false},
      {'path': null, 'label': 'Rusak', 'removable': true},
      'bukan-map',
      {'path': 42, 'label': 'Angka', 'removable': false},
      {'path': '/storage/ABCD-1234/Android/data/x', 'label': 'SD', 'removable': true},
    ];

    final volumes = await manager.listDownloadVolumes();

    expect(volumes.map((v) => v.path), [
      '/storage/emulated/0/Android/data/x',
      '/storage/ABCD-1234/Android/data/x',
    ]);
    expect(volumes.first.label, 'Internal');
    expect(volumes.last.removable, isTrue);
  });

  test('siklus191 label/removable mistyped ke default existing', () async {
    channelResult = <dynamic>[
      {'path': '/storage/emulated/0/x', 'label': 7, 'removable': 'ya'},
      {'path': '', 'label': 'Kosong', 'removable': false},
    ];

    final volumes = await manager.listDownloadVolumes();

    expect(volumes.single.path, '/storage/emulated/0/x');
    expect(volumes.single.label, 'Storage');
    expect(volumes.single.removable, isFalse);
  });

  test('siklus191 channel null tetap kosong persis', () async {
    channelResult = null;
    expect(await manager.listDownloadVolumes(), isEmpty);
  });
}
