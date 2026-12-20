import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/features/home/home_screen_tv.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem _item(String title, {bool isAdult = false}) => MediaItem(
  id: EntityId(title),
  title: title,
  url: WebUrl('zm://anime/$title'),
  type: ProviderType.anime,
  sourceId: SourceId('zm'),
  genres: const ['Action'],
  isAdult: isAdult,
);

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('because_you_tv');
    Hive.init(dir.path);
    await PlaybackPrefs.init();
    await sl.reset();
    sl.registerSingleton<AppMode>(const AppMode(isTv: true));
    sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
  });
  tearDown(() async {
    await sl.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  testWidgets('because-you rail: reasons show, D-pad walks, OK opens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    MediaItem? tapped;
    final section = HomeSection(
      title: 'Because You…',
      items: [_item('First'), _item('Second'), _item('Third')],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvRail(
            section: section,
            onTap: (item) => tapped = item,
            plainPosters: true,
            firstAutofocus: true,
            subtitleOf: (item) =>
                'Because you finished Seed · Action (${item.title})',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Because You…'), findsOneWidget);
    expect(
      find.textContaining('Because you finished Seed'),
      findsWidgets,
    );
    // The reason rides in the card's semantic label, not just paint.
    final focusables = tester
        .widgetList<TvFocusable>(find.byType(TvFocusable))
        .toList();
    expect(
      focusables.first.semanticLabel,
      contains('Because you finished Seed'),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(tapped?.title, 'Second');
    expect(tester.takeException(), isNull);
  });

  testWidgets('because-you rail at 2x text does not overflow', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final section = HomeSection(
      title: 'Because You…',
      items: [_item('First'), _item('Second')],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(1920, 1080),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            body: TvRail(
              section: section,
              onTap: (_) {},
              plainPosters: true,
              subtitleOf: (_) =>
                  'Because you finished A Very Long Seed Title · Action, Fantasy',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('M20 screensaver pool: catalogue only, adult filtered fail-closed',
      () {
    final sections = [
      HomeSection(
        title: 'Trending',
        items: [_item('Safe'), _item('AdultPick', isAdult: true), _item('Safe')],
      ),
      HomeSection(title: 'Popular', items: [_item('Safe'), _item('Other')]),
    ];
    final kidsPool = tvScreensaverPoolFor(sections, isKids: true);
    expect(
      [for (final item in kidsPool) item.title],
      ['Safe', 'Other'],
      reason: 'adult title the row filtered must not reach screensaver',
    );
    // T10: ambient artwork is only ever safe artwork — an adult
    // profile (and the adult-metadata toggle) no longer admits an
    // adult title into the room-visible screensaver.
    final adultPool = tvScreensaverPoolFor(sections);
    expect(
      [for (final item in adultPool) item.title],
      ['Safe', 'Other'],
    );
  });

  test('M20 screensaver pool never reads the because-you rail', () {
    // Structural lock: injecting picks into the pool (or into the
    // sections it reads) must turn this red, not silently leak
    // personal picks into the screensaver/backdrop pool.
    final source =
        File('lib/features/home/home_screen_tv.dart').readAsStringSync();
    final start = source.indexOf('List<MediaItem> _screensaverPool()');
    expect(start, greaterThanOrEqualTo(0));
    final poolBody = source.substring(start, source.indexOf('\n  }', start));
    expect(poolBody, contains('tvScreensaverPoolFor'));
    expect(poolBody, isNot(contains('becauseYou')));
    expect(poolBody, isNot(contains('becausePicks')));
    expect(poolBody, isNot(contains('becauseSection')));
  });
}
