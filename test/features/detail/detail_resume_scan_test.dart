// Detail performa terukur: resumeTargetWithMark must keep the exact
// resumeTarget/resumeIndex semantics while scanning the store once.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/features/detail/detail_download_actions.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _CountingResumeStore implements ResumeStore {
  _CountingResumeStore(this.marks);

  /// episode id -> mark
  final Map<String, ResumeMark> marks;
  int gets = 0;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  ResumeMark? get(SourceId sourceId, ShowId showId, EpisodeId episodeId) {
    gets++;
    return marks[episodeId.value];
  }
}

Episode _ep(int i, {int? season}) => Episode(
  id: EntityId('ep-$i'),
  title: 'Episode ${i + 1}',
  number: (i + 1).toDouble(),
  url: WebUrl('https://example.invalid/watch/$i'),
  season: season,
);

ResumeMark _finished() => ResumeMark(
  position: const Duration(minutes: 24),
  duration: const Duration(minutes: 24),
);

ResumeMark _inProgress() => ResumeMark(
  position: const Duration(minutes: 10),
  duration: const Duration(minutes: 24),
);

void main() {
  late _CountingResumeStore store;
  int? tracker;

  DetailDownloadActions actions() {
    final item = MediaItem(
      id: const EntityId('show-1'),
      title: 'Scan Show',
      url: const WebUrl('https://example.invalid/show'),
      sourceId: const SourceId('src'),
      type: ProviderType.anime,
    );
    return DetailDownloadActions(
      contextOf: () => throw UnimplementedError(),
      mountedOf: () => true,
      setState: (_) {},
      itemOf: () => item,
      snack: (_) {},
      trackerProgress: () => tracker,
      cloudReadHistoryLookups: {},
      cloudReadHistoryChecked: {},
    );
  }

  Future<void> register(Map<String, ResumeMark> marks) async {
    store = _CountingResumeStore(marks);
    if (sl.isRegistered<ResumeStore>()) {
      await sl.unregister<ResumeStore>();
    }
    sl.registerSingleton<ResumeStore>(store);
  }

  tearDown(() async {
    tracker = null;
    if (sl.isRegistered<ResumeStore>()) {
      await sl.unregister<ResumeStore>();
    }
  });

  test('no marks, no tracker: start over, one scan only', () async {
    await register({});
    final eps = [for (var i = 0; i < 1100; i++) _ep(i)];
    final scan = actions().resumeTargetWithMark(eps);
    expect(scan, (index: 0, hasResume: false, hasAnyMark: false));
    expect(store.gets, eps.length);
  });

  test('finished run + in-progress: resume there, one scan, '
      'matches resumeIndex/resumeTarget', () async {
    await register({
      for (var i = 0; i < 540; i++) 'ep-$i': _finished(),
      'ep-540': _inProgress(),
    });
    final eps = [for (var i = 0; i < 1100; i++) _ep(i)];
    final a = actions();
    final scan = a.resumeTargetWithMark(eps);
    expect(scan, (index: 540, hasResume: true, hasAnyMark: true));
    expect(store.gets, eps.length);

    store.gets = 0;
    expect(a.resumeIndex(eps), scan.index);
    expect(store.gets, eps.length);

    store.gets = 0;
    expect(a.resumeTarget(eps), (index: 540, hasResume: true));
    expect(store.gets, eps.length);
  });

  test('highest mark finished: resume the next episode', () async {
    await register({
      for (var i = 0; i < 10; i++) 'ep-$i': _finished(),
    });
    final eps = [for (var i = 0; i < 24; i++) _ep(i)];
    expect(actions().resumeTargetWithMark(eps), (
      index: 10,
      hasResume: true,
      hasAnyMark: true,
    ));
  });

  test('every episode finished: stay on the last one', () async {
    await register({
      for (var i = 0; i < 12; i++) 'ep-$i': _finished(),
    });
    final eps = [for (var i = 0; i < 12; i++) _ep(i)];
    expect(actions().resumeTargetWithMark(eps).index, 11);
  });

  test('tracker fallback only with no local mark; hasAnyMark stays '
      'false', () async {
    tracker = 5;
    await register({});
    final eps = [for (var i = 0; i < 24; i++) _ep(i)];
    expect(actions().resumeTargetWithMark(eps), (
      index: 5,
      hasResume: true,
      hasAnyMark: false,
    ));

    await register({'ep-2': _inProgress()});
    expect(actions().resumeTargetWithMark(eps), (
      index: 2,
      hasResume: true,
      hasAnyMark: true,
    ));
  });

  test('tracker fallback does not apply across seasons', () async {
    tracker = 5;
    await register({});
    final eps = [
      for (var i = 0; i < 12; i++) _ep(i, season: 1),
      for (var i = 12; i < 24; i++) _ep(i, season: 2),
    ];
    expect(actions().resumeTargetWithMark(eps), (
      index: 0,
      hasResume: false,
      hasAnyMark: false,
    ));
  });

  test('empty list: no scan, start over', () async {
    await register({});
    expect(actions().resumeTargetWithMark(const []), (
      index: 0,
      hasResume: false,
      hasAnyMark: false,
    ));
    expect(store.gets, 0);
  });
}
