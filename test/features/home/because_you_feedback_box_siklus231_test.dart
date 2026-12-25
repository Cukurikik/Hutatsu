import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/features/home/because_you_feedback.dart';

MediaItem _item(String title) => MediaItem(
  id: EntityId(title),
  title: title,
  url: WebUrl('zm://anime/$title'),
  type: ProviderType.anime,
  sourceId: const SourceId('zm'),
  genres: const ['Action'],
);

void main() {
  group('BecauseYouFeedbackStore box guard siklus231', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('by_feedback231');
      Hive.init(dir.path);
    });
    tearDown(() async {
      BecauseYouFeedbackStore.clearSession();
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('foreign typed box: read empty, record inert, box intact', () async {
      final foreign = await Hive.openBox<String>(HomeRowsPrefs.boxName);
      await foreign.put('keep', 'v');
      final rev = HomeRowsPrefs.revision.value;
      expect(
        BecauseYouFeedbackStore.read(
          kDefaultProfileId,
          BecauseYouFeedbackMode.persistent,
        ).isEmpty,
        isTrue,
      );
      expect(
        await BecauseYouFeedbackStore.record(
          kDefaultProfileId,
          BecauseYouFeedbackMode.persistent,
          _item('Cand'),
        ),
        isFalse,
      );
      expect(foreign.get('keep'), 'v');
      expect(foreign.length, 1);
      expect(HomeRowsPrefs.revision.value, rev);
    });

    test('closed box: read empty, record inert', () async {
      final rev = HomeRowsPrefs.revision.value;
      expect(
        BecauseYouFeedbackStore.read(
          kDefaultProfileId,
          BecauseYouFeedbackMode.persistent,
        ).isEmpty,
        isTrue,
      );
      expect(
        await BecauseYouFeedbackStore.record(
          kDefaultProfileId,
          BecauseYouFeedbackMode.persistent,
          _item('Cand'),
        ),
        isFalse,
      );
      expect(HomeRowsPrefs.revision.value, rev);
    });

    test('valid box round-trips and bumps revision', () async {
      await HomeRowsPrefs.init();
      final rev = HomeRowsPrefs.revision.value;
      expect(
        await BecauseYouFeedbackStore.record(
          kDefaultProfileId,
          BecauseYouFeedbackMode.persistent,
          _item('Cand'),
        ),
        isTrue,
      );
      final read = BecauseYouFeedbackStore.read(
        kDefaultProfileId,
        BecauseYouFeedbackMode.persistent,
      );
      expect(read.isEmpty, isFalse);
      expect(read.genrePenalty['action'], BecauseYouFeedbackStore.penaltyPerRejection);
      expect(HomeRowsPrefs.revision.value, rev + 1);
    });
  });
}
