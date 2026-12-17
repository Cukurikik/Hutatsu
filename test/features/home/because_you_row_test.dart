import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/home_row.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/features/home/because_you_prefs.dart';
import 'package:hutatsu/features/home/because_you_row.dart';
import 'package:hutatsu/features/home/cubit/home_rows_composer.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem _item(String title) => MediaItem(
  id: EntityId(title),
  title: title,
  url: WebUrl('zm://anime/$title'),
  type: ProviderType.anime,
  sourceId: SourceId('zm'),
  genres: const ['Action'],
);

BecauseYouPick _pick(String title, String seed) => BecauseYouPick(
  item: _item(title),
  score: 3,
  reason: BecauseYouReason(
    seedTitle: seed,
    seedCompleted: true,
    genres: const ['Action'],
  ),
);

void main() {
  group('composer', () {
    final sections = [HomeSection(title: 'Trending', items: [_item('A')])];

    test('row is offered only where asked, right after Continue', () {
      final withRow = availableRowIds(
        sections,
        withTrackerRows: true,
        withBecauseYou: true,
      );
      expect(withRow[0], localContinueRowId);
      expect(withRow[1], becauseYouRowId);
      final without = availableRowIds(sections, withTrackerRows: true);
      expect(without, isNot(contains(becauseYouRowId)));
    });

    test('upgrade: saved layout gains the row visible, order untouched', () {
      final available = availableRowIds(
        sections,
        withTrackerRows: true,
        withBecauseYou: true,
      );
      final sanitized = sanitizeLayout(
        ['local:continue', 'section:Trending'],
        available,
      );
      final ids = [for (final e in sanitized) e.id];
      expect(ids.indexOf(EntityId(becauseYouRowId)), 1);
      expect(
        sanitized.firstWhere((e) => e.id == EntityId(becauseYouRowId)).hidden,
        isFalse,
      );
      expect(ids.indexOf(EntityId('section:Trending')),
          greaterThan(ids.indexOf(EntityId(becauseYouRowId))));
    });

    test('hidden in the editor stays hidden; empty picks mean absent', () {
      final available = availableRowIds(
        sections,
        withTrackerRows: true,
        withBecauseYou: true,
      );
      final row = BecauseYouHomeRow([_pick('Pick', 'Seed')]);
      final hidden = mergeHomeRows(
        layout: sanitizeLayout(
          ['local:continue', '!local:because-you', 'section:Trending'],
          available,
        ),
        rowSections: sections,
        trackerRows: const [],
        becauseYouRow: row,
      );
      expect(hidden.whereType<BecauseYouHomeRow>(), isEmpty);

      final cold = mergeHomeRows(
        layout: sanitizeLayout(
          ['local:continue', 'local:because-you', 'section:Trending'],
          available,
        ),
        rowSections: sections,
        trackerRows: const [],
      );
      expect(cold.whereType<BecauseYouHomeRow>(), isEmpty);
      expect(cold, hasLength(2));

      final shown = mergeHomeRows(
        layout: sanitizeLayout(
          ['local:continue', 'local:because-you', 'section:Trending'],
          available,
        ),
        rowSections: sections,
        trackerRows: const [],
        becauseYouRow: row,
      );
      expect(shown.whereType<BecauseYouHomeRow>(), hasLength(1));
    });

    test('default layout ships it visible after Continue', () {
      final layout = defaultLayout(
        [SectionId('section:Trending')],
        withTrackerRows: true,
        withBecauseYou: true,
      );
      expect(layout[0], localContinueRowId);
      expect(layout[1], becauseYouRowId);
    });
  });

  group('per-profile opt-out', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('because_you_prefs');
      Hive.init(dir.path);
      await HomeRowsPrefs.init();
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('off for one profile leaves the other on, keys are scoped', () async {
      const a = ProfileId('profile-a');
      const b = ProfileId('profile-b');
      expect(BecauseYouPrefs.enabledFor(a), isTrue);
      await BecauseYouPrefs.setEnabledFor(a, false);
      expect(BecauseYouPrefs.enabledFor(a), isFalse);
      expect(BecauseYouPrefs.enabledFor(b), isTrue);
      expect(BecauseYouPrefs.enabledFor(kDefaultProfileId), isTrue);
      final keys = Hive.box(HomeRowsPrefs.boxName).keys.cast<String>();
      expect(keys, contains('p:profile-a::because_you_enabled'));
      await BecauseYouPrefs.setEnabledFor(a, true);
      expect(BecauseYouPrefs.enabledFor(a), isTrue);
    });

    test('changing it bumps the home-rows revision', () async {
      final rev = HomeRowsPrefs.revision.value;
      await BecauseYouPrefs.setEnabledFor(kDefaultProfileId, false);
      expect(HomeRowsPrefs.revision.value, rev + 1);
    });
  });

  group('phone row widget', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('because_you_widget');
      Hive.init(dir.path);
      await PlaybackPrefs.init();
      await sl.reset();
      sl.registerSingleton<AppMode>(const AppMode(isTv: false));
      sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
    });
    tearDown(() async {
      await sl.reset();
      await Hive.close();
      await dir.delete(recursive: true);
    });

    testWidgets('renders title, per-item reasons, and taps the right item', (
      tester,
    ) async {
      MediaItem? tapped;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BecauseYouRow(
              picks: [_pick('First', 'SeedOne'), _pick('Second', 'SeedTwo')],
              onTap: (item) => tapped = item,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Because You…'), findsOneWidget);
      expect(
        find.textContaining('Because you finished SeedOne'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Because you finished SeedTwo'),
        findsOneWidget,
      );
      await tester.tap(find.text('First'));
      expect(tapped?.title, 'First');
    });

    testWidgets('2x text does not overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: BecauseYouRow(
                picks: [
                  _pick('A Very Long Title That Keeps Going', 'Seed'),
                  _pick('Second', 'Seed'),
                ],
                onTap: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
