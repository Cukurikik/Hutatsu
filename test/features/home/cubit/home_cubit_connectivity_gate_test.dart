import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/network/connectivity_gate.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';

// Audit-skills B2 wiring proof: HomeCubit consults the connectivity
// gate before starting the provider fetch. No transport = no fetch
// and the existing offline home (or held rows); transport present,
// probe failure, and no gate at all fetch exactly as before.
class _CountingRepo implements CatalogueRepository {
  _CountingRepo(this.sections);

  final List<HomeSection> sections;
  int homeCalls = 0;

  @override
  SourceId get sourceId => SourceId('test');

  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    homeCalls++;
    return sections;
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

MediaItem _item(String title) => MediaItem(
  id: EntityId(title),
  title: title,
  url: WebUrl('zm://anime/mal:1'),
  type: ProviderType.anime,
  sourceId: SourceId('zm'),
);

ConnectivityGate _gate(ConnectivityVerdict verdict) =>
    ConnectivityGate(probe: () async => verdict);

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('home_gate_test');
    Hive.init(dir.path);
    await ZModePrefs.init();
    await HomeRowsPrefs.init();
  });

  tearDown(() async {
    HomeRowsPrefs.revision.value = 0;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  _CountingRepo repo() => _CountingRepo([
    HomeSection(title: 'Trending', items: [_item('A show')]),
  ]);

  test('no transport: no fetch, existing offline home', () async {
    final r = repo();
    final cubit = HomeCubit(
      r,
      connectivityGate: _gate(ConnectivityVerdict.noTransport),
    );
    addTearDown(cubit.close);
    await cubit.load();
    expect(r.homeCalls, 0);
    final loaded = cubit.state as HomeLoaded;
    expect(loaded.sections, isEmpty);
    expect(loaded.offline, isTrue);
  });

  test('no transport on refresh keeps held rows, not offline', () async {
    final r = repo();
    var verdict = ConnectivityVerdict.transportPresent;
    final cubit = HomeCubit(
      r,
      connectivityGate: ConnectivityGate(probe: () async => verdict),
    );
    addTearDown(cubit.close);
    await cubit.load();
    expect(r.homeCalls, 1);
    verdict = ConnectivityVerdict.noTransport;
    await cubit.load();
    expect(r.homeCalls, 1, reason: 'gated refresh must not fetch');
    final loaded = cubit.state as HomeLoaded;
    expect(loaded.sections.single.title, 'Trending');
    expect(loaded.offline, isFalse);
  });

  test('no transport on reset drops held rows to offline home', () async {
    final r = repo();
    var verdict = ConnectivityVerdict.transportPresent;
    final cubit = HomeCubit(
      r,
      connectivityGate: ConnectivityGate(probe: () async => verdict),
    );
    addTearDown(cubit.close);
    await cubit.load();
    verdict = ConnectivityVerdict.noTransport;
    await cubit.load(reset: true);
    expect(r.homeCalls, 1);
    final loaded = cubit.state as HomeLoaded;
    expect(loaded.sections, isEmpty);
    expect(loaded.offline, isTrue);
  });

  test('transport present fetches as before', () async {
    final r = repo();
    final cubit = HomeCubit(
      r,
      connectivityGate: _gate(ConnectivityVerdict.transportPresent),
    );
    addTearDown(cubit.close);
    await cubit.load();
    expect(r.homeCalls, 1);
    expect((cubit.state as HomeLoaded).offline, isFalse);
  });

  test('probe failure fails open and fetches', () async {
    final r = repo();
    final cubit = HomeCubit(
      r,
      connectivityGate: ConnectivityGate(
        probe: () async => throw StateError('plugin gone'),
      ),
    );
    addTearDown(cubit.close);
    await cubit.load();
    expect(r.homeCalls, 1);
    expect((cubit.state as HomeLoaded).sections, isNotEmpty);
  });

  test('no gate fetches as before (legacy/tests)', () async {
    final r = repo();
    final cubit = HomeCubit(r);
    addTearDown(cubit.close);
    await cubit.load();
    expect(r.homeCalls, 1);
  });
}
