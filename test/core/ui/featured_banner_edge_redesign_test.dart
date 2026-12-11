import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/ui/featured_banner_edge.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Hero Edge for the Home redesign (UI-UX-REF.md §2.5.A): badge row that
/// only shows the data that exists, dual Watch Now / View Details pills
/// (54dp) plus bookmark, 48dp dots that jump slides, and auto-advance
/// that pauses while the hero is touched and resumes 10 s after release.
///
/// Timers are fake time only: every advance here is driven by
/// [WidgetTester.pump] durations, so no test waits on a real clock and
/// none can hang on the 5 s periodic timer.
MediaItem _item(
  EntityId id,
  String title, {
  int? score,
  String? quality,
}) => MediaItem(
  id: EntityId(id),
  title: title,
  url: WebUrl('https://example.test/$id'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
  score: score,
  quality: quality,
);

Widget _banner({
  required List<MediaItem> items,
  void Function(MediaItem)? onInfo,
  void Function(MediaItem)? onPlay,
  void Function(MediaItem)? onToggleList,
  bool Function(MediaItem)? inList,
}) => MaterialApp(
  home: Scaffold(
    body: FeaturedBannerEdge(
      items: items,
      onInfo: onInfo ?? (_) {},
      onPlay: onPlay,
      onToggleList: onToggleList,
      inList: inList,
    ),
  ),
);

Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
}

void main() {
  testWidgets('hero badges show only the data that exists', (tester) async {
    await tester.pumpWidget(
      _banner(items: [_item(EntityId('1'), 'First Show', score: 94, quality: '4K')]),
    );
    await tester.pump();

    expect(find.text('9.4'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    expect(find.text('4K ULTRA HD'), findsOneWidget);
    expect(find.text('TRENDING #1'), findsOneWidget);
    await _dispose(tester);
  });

  testWidgets('hero badges hide the rating when no score is reported', (
    tester,
  ) async {
    await tester.pumpWidget(
      _banner(items: [_item(EntityId('1'), 'First Show', quality: '4K')]),
    );
    await tester.pump();

    expect(find.text('4K ULTRA HD'), findsOneWidget);
    expect(find.text('TRENDING #1'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsNothing);
    await _dispose(tester);
  });

  testWidgets('hero badges hide the 4K badge when quality is not 4K', (
    tester,
  ) async {
    await tester.pumpWidget(
      _banner(items: [_item(EntityId('1'), 'First Show', score: 80, quality: 'HD')]),
    );
    await tester.pump();

    expect(find.text('8.0'), findsOneWidget);
    expect(find.text('TRENDING #1'), findsOneWidget);
    expect(find.text('4K ULTRA HD'), findsNothing);
    await _dispose(tester);
  });

  testWidgets('second slide carries its own trending rank', (tester) async {
    await tester.pumpWidget(
      _banner(items: [_item(EntityId('1'), 'First Show'), _item(EntityId('2'), 'Second Show')]),
    );
    await tester.pump();
    expect(find.text('TRENDING #1'), findsOneWidget);

    await tester.fling(
      find.byKey(const ValueKey('edgeBannerGesture')),
      const Offset(-300, 0),
      2000,
    );
    await tester.pumpAndSettle();
    expect(find.text('Second Show'), findsOneWidget);
    expect(find.text('TRENDING #2'), findsOneWidget);
    await _dispose(tester);
  });

  testWidgets('Watch Now and View Details share the hero row at 54dp', (
    tester,
  ) async {
    await tester.pumpWidget(_banner(items: [_item(EntityId('1'), 'First Show')]));
    await tester.pump();

    final watchButton = find.byKey(const ValueKey('edgeBannerWatchButton'));
    final viewButton = find.byKey(const ValueKey('edgeBannerViewButton'));
    expect(find.text('Watch Now'), findsOneWidget);
    expect(find.text('View Details'), findsOneWidget);
    expect(tester.getSize(watchButton).height, 54);
    expect(tester.getSize(viewButton).height, 54);
    // Watch Now is the primary action, so it takes the wider share.
    expect(
      tester.getSize(watchButton).width,
      greaterThan(tester.getSize(viewButton).width),
    );
    expect(
      tester.getCenter(watchButton).dx,
      lessThan(tester.getCenter(viewButton).dx),
    );
    await _dispose(tester);
  });

  testWidgets('Watch Now calls onPlay when Home wires it', (tester) async {
    final item = _item(EntityId('1'), 'First Show');
    MediaItem? played;
    MediaItem? opened;
    await tester.pumpWidget(
      _banner(
        items: [item],
        onInfo: (m) => opened = m,
        onPlay: (m) => played = m,
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('edgeBannerWatchButton')));
    await tester.pump();
    expect(played, item);
    expect(opened, isNull);
    await _dispose(tester);
  });

  testWidgets('Watch Now falls back to onInfo when onPlay is not wired', (
    tester,
  ) async {
    final item = _item(EntityId('1'), 'First Show');
    MediaItem? opened;
    await tester.pumpWidget(
      _banner(items: [item], onInfo: (m) => opened = m),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('edgeBannerWatchButton')));
    await tester.pump();
    expect(opened, item);
    await _dispose(tester);
  });

  testWidgets('bookmark hides when no toggle is wired', (tester) async {
    await tester.pumpWidget(_banner(items: [_item(EntityId('1'), 'First Show')]));
    await tester.pump();

    expect(
      find.byKey(const ValueKey('edgeBannerBookmarkButton')),
      findsNothing,
    );
    await _dispose(tester);
  });

  testWidgets('bookmark shows, toggles, and reflects in-list state', (
    tester,
  ) async {
    final item = _item(EntityId('1'), 'First Show');
    final items = [item];
    final toggled = <MediaItem>[];
    Widget banner(bool inList) => _banner(
      items: items,
      onToggleList: (m) => toggled.add(m),
      inList: (_) => inList,
    );

    await tester.pumpWidget(banner(false));
    await tester.pump();
    expect(find.byIcon(Icons.bookmark_border_rounded), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('edgeBannerBookmarkButton')));
    await tester.pump();
    expect(toggled, [item]);

    await tester.pumpWidget(banner(true));
    await tester.pump();
    expect(find.byIcon(Icons.bookmark_rounded), findsOneWidget);
    await _dispose(tester);
  });

  testWidgets('dots jump to the tapped slide', (tester) async {
    await tester.pumpWidget(
      _banner(items: [_item(EntityId('1'), 'First Show'), _item(EntityId('2'), 'Second Show')]),
    );
    await tester.pump();

    // Each dot is a 48x48 cell, visual dot pinned to its bottom; the
    // second cell of two sits 24dp right of centre, 24dp above the
    // 18dp bottom inset.
    final banner = tester.getRect(
      find.byKey(const ValueKey('featuredEdgeBanner')),
    );
    await tester.tapAt(
      Offset(banner.center.dx + 24, banner.bottom - 18 - 24),
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Second Show'), findsOneWidget);
    expect(find.text('TRENDING #2'), findsOneWidget);
    await _dispose(tester);
  });

  testWidgets(
    'touch pauses auto-advance and it resumes ten seconds after release',
    (tester) async {
      final items = [_item(EntityId('1'), 'First Show'), _item(EntityId('2'), 'Second Show')];
      await tester.pumpWidget(_banner(items: items));
      await tester.pump();
      expect(find.text('First Show'), findsOneWidget);

      final gesture = await tester.press(
        find.byKey(const ValueKey('edgeBannerGesture')),
      );
      await tester.pump();
      // Five seconds of held touch: the periodic timer was cancelled
      // on tap-down, so the hero must not move.
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('First Show'), findsOneWidget);

      await gesture.up();
      await tester.pump();
      // Ten quiet seconds after release, then the five-second period.
      await tester.pump(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('Second Show'), findsOneWidget);
      await _dispose(tester);
    },
  );
}
