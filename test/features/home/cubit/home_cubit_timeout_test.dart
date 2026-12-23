// P0 regression: Home on the phone had no fetch deadline (only
// Apple TV timed out at 20s), so a hung source left loading
// skeletons up forever on fresh install. A deadline must land the
// honest offline/empty state with Retry instead.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';

class _HangingRepo implements CatalogueRepository {
  @override
  SourceId get sourceId => SourceId('test');
  @override
  Future<List<HomeSection>> home({String category = 'sub', SourceId? sourceId}) =>
      Completer<List<HomeSection>>().future; // never answers
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('home_cubit_timeout_test');
    Hive.init(dir.path);
    await ZModePrefs.init();
    await HomeRowsPrefs.init();
  });
  tearDown(() async {
    HomeRowsPrefs.revision.value = 0;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('a hung source times out into the offline empty home', () async {
    final cubit = HomeCubit(
      _HangingRepo(),
      homeTimeout: const Duration(milliseconds: 50),
    );
    addTearDown(cubit.close);
    await cubit.load().timeout(const Duration(seconds: 5));
    expect(cubit.state, isA<HomeLoaded>());
    final loaded = cubit.state as HomeLoaded;
    expect(loaded.sections, isEmpty);
    expect(loaded.offline, isTrue);
  });
}
