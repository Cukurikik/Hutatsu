import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/series_screen.dart';

class _Store implements SeriesGroupStore {
  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  @override
  List<SeriesGroup> all() => const [_group];

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _group = SeriesGroup(
  id: EntityId('g1'),
  title: 'Merged',
  position: 0,
  memberKeys: ['s::1'],
);

const _members = [
  MediaItem(
    id: EntityId('1'),
    title: 'Season 1',
    url: WebUrl('s::1'),
    type: ProviderType.anime,
    sourceId: SourceId('s'),
  ),
];

Future<void> _pumpEpisodes(
  WidgetTester t, {
  required Future<List<Episode>> Function(MediaItem) loader,
  Duration loadTimeout = const Duration(seconds: 30),
}) async {
  await sl.reset();
  addTearDown(() => sl.reset());
  sl.registerSingleton<SeriesGroupStore>(_Store());
  await t.pumpWidget(
    MaterialApp(
      home: SeriesScreen(
        group: _group,
        members: _members,
        episodesLoader: loader,
        loadTimeout: loadTimeout,
      ),
    ),
  );
  await t.pump();
  await t.tap(find.text('Episodes'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('hanging episode fetch times out to Retry, tap reloads',
      (t) async {
    var calls = 0;
    await _pumpEpisodes(
      t,
      loadTimeout: const Duration(milliseconds: 100),
      loader: (_) {
        calls++;
        return calls == 1
            ? Completer<List<Episode>>().future
            : Future.value(const <Episode>[]);
      },
    );
    await t.pump(const Duration(milliseconds: 150));
    await t.pump();
    expect(find.text('No episodes found'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await t.tap(find.text('Retry'));
    await t.pump();
    await t.pump();
    expect(calls, 2);
  });

  testWidgets('failed episode fetch shows Retry instead of dead end',
      (t) async {
    var calls = 0;
    await _pumpEpisodes(
      t,
      loader: (_) {
        calls++;
        return Future<List<Episode>>.error(StateError('boom'));
      },
    );
    await t.pump();
    expect(find.text('Retry'), findsOneWidget);
    await t.tap(find.text('Retry'));
    await t.pump();
    expect(calls, 2);
  });
}
