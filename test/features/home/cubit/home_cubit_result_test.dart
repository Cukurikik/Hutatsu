import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_network_policy.dart';
import 'package:hutatsu/core/error/exceptions.dart';
import 'package:hutatsu/core/error/network_failure.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Ronde 22 slice proof: HomeCubit.load now consumes a typed Result from
// the catalogue boundary instead of catching exceptions. Each case pins
// the state the old catch branches produced for the same failure, so the
// representation change cannot move a screen: cloudflare still offers
// the solve url, a rate limit still carries its wait, offline is still
// only claimed after the route-out confirmation, and a generic failure
// is still just an empty, non-offline home.

class _Repo implements CatalogueRepository {
  _Repo({this.sections = const [], this.error});

  final List<HomeSection> sections;
  final Object? error;

  @override
  SourceId get sourceId => SourceId('test');

  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    if (error != null) throw error!;
    return sections;
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// The finished-load phase; a load that lands anywhere else fails here.
HomeLoaded _loaded(HomeCubit cubit) => cubit.state as HomeLoaded;

MediaItem _item(String title) => MediaItem(
  id: EntityId(title),
  title: title,
  url: WebUrl('zm://anime/mal:1'),
  type: ProviderType.anime,
  sourceId: SourceId('zm'),
);

void main() {
  late Directory dir;
  final realRouteOut = hasRouteOut;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('home_cubit_result_test');
    Hive.init(dir.path);
    await ZModePrefs.init();
    await HomeRowsPrefs.init();
  });

  tearDown(() async {
    hasRouteOut = realRouteOut;
    HomeRowsPrefs.revision.value = 0;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<HomeCubit> loaded(_Repo repo) async {
    final cubit = HomeCubit(repo);
    addTearDown(cubit.close);
    await cubit.load();
    return cubit;
  }

  test('success still lands the provider sections', () async {
    final cubit = await loaded(
      _Repo(
        sections: [
          HomeSection(title: 'Trending', items: [_item('A show')]),
        ],
      ),
    );
    expect(_loaded(cubit).sections.single.title, 'Trending');
    expect(cubit.state, isA<HomeLoaded>());
    expect(_loaded(cubit).offline, isFalse);
    expect(_loaded(cubit).cloudflareUrl, isNull);
    expect(_loaded(cubit).rateLimitedSeconds, isNull);
  });

  test('cloudflare still surfaces the solve url', () async {
    final cubit = await loaded(
      _Repo(
        error: const CloudflareRequiredException(
          WebUrl('https://source.example/challenge'),
        ),
      ),
    );
    expect(_loaded(cubit).sections, isEmpty);
    expect(_loaded(cubit).cloudflareUrl, 'https://source.example/challenge');
    expect(_loaded(cubit).offline, isFalse);
    expect(_loaded(cubit).rateLimitedSeconds, isNull);
  });

  test('a rate limit still carries its wait and is not offline', () async {
    hasRouteOut = () async => fail('a rate limit must not probe for a route');
    final cubit = await loaded(
      _Repo(error: const AniListRateLimited(Duration(seconds: 42))),
    );
    expect(_loaded(cubit).sections, isEmpty);
    expect(_loaded(cubit).rateLimitedSeconds, 42);
    expect(_loaded(cubit).offline, isFalse);
    expect(_loaded(cubit).cloudflareUrl, isNull);
  });

  test('a confirmed outage is still the offline home', () async {
    hasRouteOut = () async => false;
    final cubit = await loaded(
      _Repo(error: const SocketException('no route')),
    );
    expect(_loaded(cubit).sections, isEmpty);
    expect(_loaded(cubit).offline, isTrue);
    expect(_loaded(cubit).rateLimitedSeconds, isNull);
  });

  test('a dead source domain is still not called offline', () async {
    hasRouteOut = () async => true;
    final cubit = await loaded(
      _Repo(
        error: const SocketException(
          'Failed host lookup: dead-source.example',
        ),
      ),
    );
    expect(_loaded(cubit).sections, isEmpty);
    expect(_loaded(cubit).offline, isFalse);
  });

  test('a deadline timeout is still offline with nothing to show', () async {
    final cubit = await loaded(_Repo(error: TimeoutException('slow')));
    expect(_loaded(cubit).sections, isEmpty);
    expect(_loaded(cubit).offline, isTrue);
    expect(_loaded(cubit).cloudflareUrl, isNull);
  });

  test('a generic failure is still an empty, non-offline home', () async {
    hasRouteOut = () async =>
        fail('a generic failure must not probe for a route');
    final cubit = await loaded(_Repo(error: StateError('boom')));
    expect(_loaded(cubit).sections, isEmpty);
    expect(cubit.state, isA<HomeLoaded>());
    expect(_loaded(cubit).offline, isFalse);
    expect(_loaded(cubit).cloudflareUrl, isNull);
    expect(_loaded(cubit).rateLimitedSeconds, isNull);
  });
}
