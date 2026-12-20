import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/downloads/download_center.dart';
import 'package:hutatsu/features/downloads/download_center_panel.dart';

const _allowed = DownloadCenterGateContext(
  identityLoaded: true,
  isKids: false,
  incognito: false,
  activeProfileId: 'profile-a',
);

DownloadRecord _rec(
  String id,
  String title,
  DownloadStatus status, {
  int createdAt = 1,
  int bytesTotal = 0,
  double progress = 0,
  String? error,
  String? profileId,
  int? queuePriority,
  bool isTorrent = false,
  bool deferredMetered = false,
}) => DownloadRecord(
  id: EntityId(id),
  sourceId: const SourceId('source'),
  showId: ShowId(title),
  showTitle: title,
  showUrl: ShowUrl('/$title'),
  episodeId: EpisodeId(id),
  episodeUrl: EpisodeUrl('/$id'),
  episodeNumber: 1,
  episodeTitle: 'Pilot $id',
  category: 'sub',
  quality: '1080p',
  status: status,
  progress: progress,
  bytesTotal: bytesTotal,
  error: error,
  createdAt: createdAt,
  profileId: ProfileId.fromNullable(profileId),
  queuePriority: queuePriority,
  isTorrent: isTorrent,
  deferredMetered: deferredMetered,
);

class _Manager extends ChangeNotifier implements DownloadManager {
  _Manager(this.records);

  final List<DownloadRecord> records;
  DownloadRecord? retried;
  List<EntityId>? reordered;

  @override
  List<DownloadRecord> get all => records;

  @override
  Future<void> retry(DownloadRecord record) async => retried = record;

  @override
  void reorderQueue(List<EntityId> orderedIds) => reordered = orderedIds;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('download center gate', () {
    test('order identity, then Kids, then incognito', () {
      expect(downloadCenterBlock(_allowed), DownloadCenterBlock.none);
      expect(
        downloadCenterBlock(
          const DownloadCenterGateContext(
            identityLoaded: false,
            isKids: true,
            incognito: true,
            activeProfileId: null,
          ),
        ),
        DownloadCenterBlock.identityNotLoaded,
      );
      expect(
        downloadCenterBlock(
          const DownloadCenterGateContext(
            identityLoaded: true,
            isKids: true,
            incognito: true,
            activeProfileId: 'p',
          ),
        ),
        DownloadCenterBlock.kidsProfile,
      );
      expect(
        downloadCenterBlock(
          const DownloadCenterGateContext(
            identityLoaded: true,
            isKids: false,
            incognito: true,
            activeProfileId: 'p',
          ),
        ),
        DownloadCenterBlock.incognito,
      );
    });

    test('blocked model leaks no titles, counts, or bytes', () {
      final records = [
        _rec('a', 'Secret Show', DownloadStatus.queued, bytesTotal: 100),
        _rec('b', 'Secret Show', DownloadStatus.failed, error: 'boom'),
      ];
      for (final context in const [
        DownloadCenterGateContext(
          identityLoaded: false,
          isKids: false,
          incognito: false,
          activeProfileId: null,
        ),
        DownloadCenterGateContext(
          identityLoaded: true,
          isKids: true,
          incognito: false,
          activeProfileId: 'profile-a',
        ),
        DownloadCenterGateContext(
          identityLoaded: true,
          isKids: false,
          incognito: true,
          activeProfileId: 'profile-a',
        ),
      ]) {
        final model = buildDownloadCenterModel(records, context);
        expect(model.isBlocked, isTrue);
        expect(model.queue, isEmpty);
        expect(model.groups, isEmpty);
        expect(model.failed, isEmpty);
        expect(model.space.doneBytesKnown, 0);
        expect(model.space.pendingBytesKnown, 0);
      }
    });

    test('other profile smart records hidden, manual/legacy shown', () {
      final records = [
        _rec('a', 'Mine', DownloadStatus.queued, profileId: 'profile-a'),
        _rec('b', 'Theirs', DownloadStatus.queued, profileId: 'profile-b'),
        _rec('c', 'Legacy', DownloadStatus.queued),
      ];
      final visible = visibleDownloadCenterRecords(records, _allowed);
      expect(visible.map((r) => r.id), ['a', 'c']);
    });
  });

  group('queue priority', () {
    test('stored priority first, legacy by createdAt', () {
      final records = [
        _rec('legacy2', 'S', DownloadStatus.queued, createdAt: 2),
        _rec('prio1', 'S', DownloadStatus.queued, queuePriority: 1),
        _rec('legacy1', 'S', DownloadStatus.queued, createdAt: 1),
        _rec('prio0', 'S', DownloadStatus.queued, queuePriority: 0),
        _rec('run', 'S', DownloadStatus.downloading, queuePriority: 0),
        _rec('pause', 'S', DownloadStatus.paused, queuePriority: 0),
      ];
      expect(downloadCenterQueueOrder(records).map((r) => r.id), [
        'prio0',
        'prio1',
        'legacy1',
        'legacy2',
      ]);
    });

    test('reorder ids moves, rejects bad indexes, keeps same', () {
      expect(downloadCenterReorderedIds(['a', 'b', 'c'], 0, 2), [
        'b',
        'c',
        'a',
      ]);
      expect(downloadCenterReorderedIds(['a', 'b', 'c'], 2, 0), [
        'c',
        'a',
        'b',
      ]);
      expect(downloadCenterReorderedIds(['a', 'b'], 1, 1), ['a', 'b']);
      expect(downloadCenterReorderedIds(['a'], 1, 0), isNull);
      expect(downloadCenterReorderedIds(['a'], 0, 1), isNull);
      expect(downloadCenterReorderedIds(['a'], -1, 0), isNull);
    });

    test('only queued can reorder; failed non-torrent can retry', () {
      expect(
        downloadCenterCanReorder(_rec('a', 'S', DownloadStatus.queued)),
        isTrue,
      );
      expect(
        downloadCenterCanReorder(_rec('a', 'S', DownloadStatus.downloading)),
        isFalse,
      );
      expect(
        downloadCenterCanReorder(_rec('a', 'S', DownloadStatus.paused)),
        isFalse,
      );
      expect(
        downloadCenterCanRetry(_rec('a', 'S', DownloadStatus.failed)),
        isTrue,
      );
      expect(
        downloadCenterCanRetry(
          _rec('a', 'S', DownloadStatus.failed, isTorrent: true),
        ),
        isFalse,
      );
      expect(
        downloadCenterCanRetry(_rec('a', 'S', DownloadStatus.done)),
        isFalse,
      );
    });

    test('queuePriority persists in record map roundtrip', () {
      final rec = _rec('a', 'S', DownloadStatus.queued, queuePriority: 3);
      expect(DownloadRecord.fromMap(rec.toMap()).queuePriority, 3);
      final legacy = _rec('a', 'S', DownloadStatus.queued).toMap()
        ..remove('queuePriority');
      expect(DownloadRecord.fromMap(legacy).queuePriority, isNull);
    });
  });

  group('groups, space, failure reason', () {
    test('groups unfinished per title, done excluded', () {
      final model = buildDownloadCenterModel([
        _rec('a1', 'Show A', DownloadStatus.downloading),
        _rec('a2', 'Show A', DownloadStatus.queued),
        _rec('a3', 'Show A', DownloadStatus.done),
        _rec('b1', 'Show B', DownloadStatus.failed, error: 'nope'),
      ], _allowed);
      expect(model.groups.map((g) => g.showTitle), ['Show A', 'Show B']);
      expect(model.groups.first.items.map((r) => r.id), ['a1', 'a2']);
      expect(model.failed.map((r) => r.id), ['b1']);
    });

    test('space estimate: remaining bytes, unknown never zero-counted', () {
      final model = buildDownloadCenterModel([
        _rec('d1', 'S', DownloadStatus.done, bytesTotal: 1000),
        _rec('d2', 'S', DownloadStatus.done),
        _rec(
          'q1',
          'S',
          DownloadStatus.downloading,
          bytesTotal: 1000,
          progress: .25,
        ),
        _rec('q2', 'S', DownloadStatus.queued),
        _rec('f1', 'S', DownloadStatus.failed, bytesTotal: 5000),
      ], _allowed);
      expect(model.space.doneBytesKnown, 1000);
      expect(model.space.doneUnknownSizeCount, 1);
      expect(model.space.pendingBytesKnown, 750);
      expect(model.space.pendingUnknownSizeCount, 1);
    });

    test('failure reason strips urls and truncates', () {
      final rec = _rec(
        'a',
        'S',
        DownloadStatus.failed,
        error: 'HTTP 403 from https://cdn.example/x?token=secret123 retry',
      );
      final reason = downloadCenterFailureReason(rec)!;
      expect(reason, contains('[link]'));
      expect(reason, isNot(contains('secret123')));
      expect(
        downloadCenterFailureReason(_rec('a', 'S', DownloadStatus.failed)),
        isNull,
      );
      final long = downloadCenterFailureReason(
        _rec('a', 'S', DownloadStatus.failed, error: 'x' * 300),
      )!;
      expect(long.length, 160);
      expect(long.endsWith('…'), isTrue);
    });
  });

  group('panel', () {
    late _Manager manager;

    setUp(() {
      manager = _Manager([
        _rec('q1', 'Queued Show', DownloadStatus.queued, bytesTotal: 2048),
        _rec(
          'f1',
          'Failed Show',
          DownloadStatus.failed,
          error: 'Source returned 403',
        ),
      ]);
      sl.registerSingleton<DownloadManager>(manager);
    });

    tearDown(() async {
      await GetIt.instance.reset();
    });

    Future<void> pumpPanel(
      WidgetTester tester,
      DownloadCenterGateContext context,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DownloadCenterPanel(gateContextOverride: context),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('shows queue, space, failure reason; retry per item', (
      tester,
    ) async {
      await pumpPanel(tester, _allowed);
      expect(find.text('Download queue'), findsOneWidget);
      expect(find.textContaining('Queued Show'), findsWidgets);
      expect(find.textContaining('queue needs about'), findsOneWidget);
      expect(find.text('Source returned 403'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(manager.retried?.id, 'f1');
    });

    testWidgets('kids context shows no titles and no retry', (tester) async {
      await pumpPanel(
        tester,
        const DownloadCenterGateContext(
          identityLoaded: true,
          isKids: true,
          incognito: false,
          activeProfileId: 'profile-a',
        ),
      );
      expect(find.textContaining('Queued Show'), findsNothing);
      expect(find.textContaining('Failed Show'), findsNothing);
      expect(find.text('Retry'), findsNothing);
      expect(
        find.textContaining('not available on a Kids profile'),
        findsOneWidget,
      );
    });
  });
}
