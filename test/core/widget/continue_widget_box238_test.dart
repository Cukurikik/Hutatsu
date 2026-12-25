// Siklus238 RB5 box1: continue widget watch box tipe asing inert
// (cermin plum siklus230, belum ada di lineage box1).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/widget/continue_widget_service.dart';
import 'package:hutatsu/core/widget/continue_widget_snapshot.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late int sends;

  ContinueWidgetService service() => ContinueWidgetService(
        gate: () => const ContinueWidgetGate(),
        entry: () => null,
        labels: () => ContinueWidgetLabels.english,
        androidSender: (_) async => sends++,
        iosSender: (_) async => sends++,
        platform: const PlatformInfo.ios(),
        coverFetcher: (_, _) async => null,
        debounceDuration: const Duration(milliseconds: 10),
        throttleDuration: Duration.zero,
      );

  setUp(() async {
    sends = 0;
    dir = await Directory.systemTemp.createTemp('cw_box238');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('foreign int box: init inert, foreign row untouched', () async {
    final box = await Hive.openBox<int>(WatchHistory.boxName);
    await box.put('keep', 7);
    await service().init();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(Hive.box<int>(WatchHistory.boxName).get('keep'), 7);
    expect(sends, greaterThan(0));
  });

  test('foreign String box: init inert, foreign row untouched', () async {
    final box = await Hive.openBox<String>(WatchHistory.boxName);
    await box.put('keep', 'v');
    await service().init();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(Hive.box<String>(WatchHistory.boxName).get('keep'), 'v');
  });

  test('dynamic box: watch still refreshes on put', () async {
    final box = await Hive.openBox<dynamic>(WatchHistory.boxName);
    await service().init();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final before = sends;
    await box.put('row', <String, Object?>{'t': 'x'});
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(sends, greaterThan(before));
  });

  test('Object box: watch still refreshes on put', () async {
    final box = await Hive.openBox<Object>(WatchHistory.boxName);
    await service().init();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final before = sends;
    await box.put('row', <String, Object?>{'t': 'x'});
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(sends, greaterThan(before));
  });

  test('closed box: init completes without reopening', () async {
    await service().init();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(Hive.isBoxOpen(WatchHistory.boxName), isFalse);
  });
}
