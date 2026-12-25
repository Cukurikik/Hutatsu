import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/features/home/because_you_feedback.dart';

MediaItem _item() => MediaItem(
  id: const EntityId('x1'),
  title: 'X One',
  url: WebUrl('zm://anime/x1'),
  type: ProviderType.anime,
  sourceId: const SourceId('zm'),
  genres: const ['Action'],
);

void main() {
  late Directory dir;
  const profile = ProfileId('default');
  const mode = BecauseYouFeedbackMode.persistent;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('byf181');
    Hive.init(dir.path);
    BecauseYouFeedbackStore.clearSession();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed box reads empty and record zero-write', () async {
    final foreign = await Hive.openBox<String>(HomeRowsPrefs.boxName);
    await foreign.put('k', 'v');
    expect(BecauseYouFeedbackStore.read(profile, mode).isEmpty, isTrue);
    expect(
      await BecauseYouFeedbackStore.record(profile, mode, _item()),
      isFalse,
    );
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('Object box stored feedback read and overwritten', () async {
    final box = await Hive.openBox<Object>(HomeRowsPrefs.boxName);
    await box.put(BecauseYouFeedbackStore.keyFor(profile), {
      'v': 1,
      'hidden': ['seed:old'],
      'genres': {'drama': 2},
    });
    final read = BecauseYouFeedbackStore.read(profile, mode);
    expect(read.genrePenalty['drama'], 2);
    expect(
      await BecauseYouFeedbackStore.record(profile, mode, _item()),
      isTrue,
    );
    expect(
      BecauseYouFeedbackStore.read(profile, mode).genrePenalty['action'],
      BecauseYouFeedbackStore.penaltyPerRejection,
    );
  });
  test('Object? box written and read back', () async {
    final box = await Hive.openBox<Object?>(HomeRowsPrefs.boxName);
    expect(
      await BecauseYouFeedbackStore.record(profile, mode, _item()),
      isTrue,
    );
    expect(box.get(BecauseYouFeedbackStore.keyFor(profile)), isA<Map>());
    expect(BecauseYouFeedbackStore.read(profile, mode).isEmpty, isFalse);
  });
  test('mistyped dynamic value reads empty then overwritten', () async {
    final box = await Hive.openBox<dynamic>(HomeRowsPrefs.boxName);
    await box.put(BecauseYouFeedbackStore.keyFor(profile), 'oops');
    expect(BecauseYouFeedbackStore.read(profile, mode).isEmpty, isTrue);
    expect(
      await BecauseYouFeedbackStore.record(profile, mode, _item()),
      isTrue,
    );
    expect(BecauseYouFeedbackStore.read(profile, mode).isEmpty, isFalse);
  });
  test('closed box reads empty and record false', () async {
    expect(BecauseYouFeedbackStore.read(profile, mode).isEmpty, isTrue);
    expect(
      await BecauseYouFeedbackStore.record(profile, mode, _item()),
      isFalse,
    );
  });
}
