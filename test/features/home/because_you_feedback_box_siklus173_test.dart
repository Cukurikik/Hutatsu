import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/features/home/because_you_feedback.dart';
MediaItem _item() => MediaItem(id: const EntityId('x1'), title: 'X', url: const WebUrl('zm://anime/x1'), type: ProviderType.anime, sourceId: const SourceId('zm'), genres: const ['Action']);
void main() {
  late Directory dir;
  const profile = ProfileId('profile-a');
  setUp(() async { dir = await Directory.systemTemp.createTemp('byf173'); Hive.init(dir.path); BecauseYouFeedbackStore.clearSession(); });
  tearDown(() async { BecauseYouFeedbackStore.clearSession(); await Hive.close(); await dir.delete(recursive: true); });
  test('foreign int home rows box defaults zero-write', () async {
    final foreign = await Hive.openBox<int>(HomeRowsPrefs.boxName);
    await foreign.put('k', 7);
    final rev = HomeRowsPrefs.revision.value;
    expect(BecauseYouFeedbackStore.read(profile, BecauseYouFeedbackMode.persistent).isEmpty, isTrue);
    expect(await BecauseYouFeedbackStore.record(profile, BecauseYouFeedbackMode.persistent, _item()), isFalse);
    expect(foreign.length, 1); expect(foreign.get('k'), 7);
    expect(HomeRowsPrefs.revision.value, rev);
  });
  test('mistyped dynamic defaults, overwrite works', () async {
    final box = await Hive.openBox<dynamic>(HomeRowsPrefs.boxName);
    await box.put(BecauseYouFeedbackStore.keyFor(profile), 'junk');
    expect(BecauseYouFeedbackStore.read(profile, BecauseYouFeedbackMode.persistent).isEmpty, isTrue);
    expect(await BecauseYouFeedbackStore.record(profile, BecauseYouFeedbackMode.persistent, _item()), isTrue);
    expect(BecauseYouFeedbackStore.read(profile, BecauseYouFeedbackMode.persistent).isEmpty, isFalse);
  });
  test('Object home rows box read write round-trip', () async {
    final box = await Hive.openBox<Object>(HomeRowsPrefs.boxName);
    expect(await BecauseYouFeedbackStore.record(profile, BecauseYouFeedbackMode.persistent, _item()), isTrue);
    expect(box.get(BecauseYouFeedbackStore.keyFor(profile)), isA<Map>());
    expect(BecauseYouFeedbackStore.read(profile, BecauseYouFeedbackMode.persistent).genrePenalty['action'], 2);
  });
  test('Object? home rows box read write round-trip', () async {
    final box = await Hive.openBox<Object?>(HomeRowsPrefs.boxName);
    expect(await BecauseYouFeedbackStore.record(profile, BecauseYouFeedbackMode.persistent, _item()), isTrue);
    expect(box.get(BecauseYouFeedbackStore.keyFor(profile)), isA<Map>());
    expect(BecauseYouFeedbackStore.read(profile, BecauseYouFeedbackMode.persistent).isEmpty, isFalse);
  });
  test('blocked mode writes nothing even with foreign box', () async {
    final foreign = await Hive.openBox<int>(HomeRowsPrefs.boxName);
    expect(await BecauseYouFeedbackStore.record(profile, BecauseYouFeedbackMode.blocked, _item()), isFalse);
    expect(foreign.isEmpty, isTrue);
  });
}
