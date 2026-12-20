import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/cache/profile_cache_purge.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/network/connectivity_gate.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';

// Audit R5: a profile-cache purge landing mid-load discarded the
// fetch and returned, leaving HomeLoading(previous: null) —
// skeletons forever, with nothing owing Home a reload. And
// HomeInitial rendered neither skeleton nor empty view: a blank
// pane on the first frame (phone) / nothing to focus (TV).
// The purge now restarts the load for the new profile, and the
// initial phase presents as loading with skeletons.

MediaItem _item(String title) => MediaItem(
  id: EntityId(title),
  title: title,
  url: WebUrl('zm://anime/mal:1'),
  type: ProviderType.anime,
  sourceId: SourceId('zm'),
);

HomeSection _section(String title) =>
    HomeSection(title: title, items: [_item(title)]);

/// Repo whose fetches are scripted per call; a call can be held
/// open on a completer so a purge can land mid-load.
class _ScriptedRepo implements CatalogueRepository {
  final List<Future<List<HomeSection>> Function()> script = [];
  int homeCalls = 0;

  @override
  SourceId get sourceId => SourceId('test');

  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) {
    homeCalls++;
    return script.removeAt(0)();
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<HomeLoaded> _awaitLoaded(HomeCubit cubit) async {
  for (var i = 0; i < 300; i++) {
    final state = cubit.state;
    if (state is HomeLoaded) return state;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('Home never left ${cubit.state.runtimeType} (skeleton forever)');
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('home_purge_skeleton_test');
    Hive.init(dir.path);
    await ZModePrefs.init();
    await HomeRowsPrefs.init();
    ProfileCachePurge.shared.resetForTest();
  });

  tearDown(() async {
    ProfileCachePurge.shared.resetForTest();
    HomeRowsPrefs.revision.value = 0;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  group('initial phase presentation', () {
    test('HomeInitial is loading with skeletons, never blank', () {
      const state = HomeInitial();
      expect(state.isLoading, isTrue);
      expect(state.showsSkeleton, isTrue);
    });

    test('a fresh cubit starts in that skeleton phase', () {
      final cubit = HomeCubit(_ScriptedRepo());
      addTearDown(cubit.close);
      expect(cubit.state, isA<HomeInitial>());
      expect(cubit.state.showsSkeleton, isTrue);
      expect(cubit.state.isLoading, isTrue);
    });

    test('loading phases keep their previous presentation', () {
      expect(const HomeLoading().showsSkeleton, isTrue);
      expect(const HomeLoading().isLoading, isTrue);
      final emptyPrevious = HomeLoading(
        previous: const HomeLoaded(sections: []),
      );
      expect(emptyPrevious.showsSkeleton, isTrue);
      final rowsPrevious = HomeLoading(
        previous: HomeLoaded(sections: [_section('Trending')]),
      );
      expect(rowsPrevious.showsSkeleton, isFalse);
      expect(rowsPrevious.isLoading, isTrue);
    });

    test('a finished load never shows skeletons', () {
      expect(const HomeLoaded(sections: []).showsSkeleton, isFalse);
      expect(const HomeLoaded(sections: []).isLoading, isFalse);
      final loaded = HomeLoaded(sections: [_section('Trending')]);
      expect(loaded.showsSkeleton, isFalse);
      expect(loaded.isLoading, isFalse);
    });
  });

  group('purge mid-load', () {
    test('discards the old profile fetch and loads the new one', () async {
      final repo = _ScriptedRepo();
      final firstFetch = Completer<List<HomeSection>>();
      repo.script.addAll([
        () => firstFetch.future,
        () async => [_section('New profile')],
      ]);
      final cubit = HomeCubit(repo);
      addTearDown(cubit.close);
      final painted = <String>[];
      final sub = cubit.stream.listen((state) {
        if (state is HomeLoaded) {
          painted.addAll(state.sections.map((s) => s.title));
        }
      });
      addTearDown(sub.cancel);

      final firstLoad = cubit.load();
      expect(cubit.state, isA<HomeLoading>());
      // Profile switch: the purge gate moves while the fetch runs.
      unawaited(
        ProfileCachePurge.shared.purge(
          ProfileCachePurgeReason.profileSwitch,
        ),
      );
      firstFetch.complete([_section('Old profile')]);
      await firstLoad;

      final loaded = await _awaitLoaded(cubit);
      expect(repo.homeCalls, 2, reason: 'the new profile is owed a load');
      expect(loaded.sections.single.title, 'New profile');
      expect(painted, isNot(contains('Old profile')));
      expect(cubit.state.showsSkeleton, isFalse);
    });

    test('an empty reload still lands on the empty view', () async {
      final repo = _ScriptedRepo();
      final firstFetch = Completer<List<HomeSection>>();
      repo.script.addAll([
        () => firstFetch.future,
        () async => const <HomeSection>[],
      ]);
      final cubit = HomeCubit(repo);
      addTearDown(cubit.close);

      final firstLoad = cubit.load();
      unawaited(
        ProfileCachePurge.shared.purge(ProfileCachePurgeReason.logout),
      );
      firstFetch.complete([_section('Old profile')]);
      await firstLoad;

      final loaded = await _awaitLoaded(cubit);
      expect(repo.homeCalls, 2);
      expect(loaded.sections, isEmpty);
      expect(cubit.state.showsSkeleton, isFalse);
      expect(cubit.state.isLoading, isFalse);
    });

    test('purge during the connectivity gate drops held rows', () async {
      final repo = _ScriptedRepo();
      repo.script.add(() async => [_section('Old profile')]);
      var probe = () async => ConnectivityVerdict.transportPresent;
      final cubit = HomeCubit(
        repo,
        connectivityGate: ConnectivityGate(probe: () => probe()),
      );
      addTearDown(cubit.close);
      await cubit.load();
      expect((cubit.state as HomeLoaded).sections.single.title,
          'Old profile');

      // Refresh: the gate probe hangs, the profile switches, then
      // the probe reports no transport. The held rows are the old
      // profile's and must not paint; the restart re-checks the
      // gate and lands on the offline empty home instead.
      final probeGate = Completer<ConnectivityVerdict>();
      probe = () => probeGate.future;
      final refresh = cubit.load();
      unawaited(
        ProfileCachePurge.shared.purge(
          ProfileCachePurgeReason.profileSwitch,
        ),
      );
      probeGate.complete(ConnectivityVerdict.noTransport);
      await refresh;
      // The restart probes again; answer it the same way.
      probe = () async => ConnectivityVerdict.noTransport;

      final loaded = await _awaitLoaded(cubit);
      expect(loaded.sections, isEmpty);
      expect(loaded.offline, isTrue);
      expect(repo.homeCalls, 1, reason: 'no fetch without transport');
    });
  });
}
