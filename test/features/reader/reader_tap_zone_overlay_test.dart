import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/reading/tap_zones.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/reader/reader_tap_zone_overlay.dart';

void main() {
  group('visibleTapZones', () {
    test('paged default draws prev / menu / next in order', () {
      final zones = visibleTapZones(
        TapZoneLayout.defaultFor(const EntityId(TapZoneLayout.paged)),
      );
      expect(zones.map((z) => z.action), [
        ReaderAction.prevPage,
        ReaderAction.toggleMenu,
        ReaderAction.nextPage,
      ]);
      expect(zones.first.bounds.left, 0);
      expect(zones.last.bounds.right, 1);
    });

    test('webtoon default draws scroll up / menu / scroll down', () {
      final zones = visibleTapZones(
        TapZoneLayout.defaultFor(const EntityId(TapZoneLayout.webtoon)),
      );
      expect(zones.map((z) => z.action), [
        ReaderAction.scrollUp,
        ReaderAction.toggleMenu,
        ReaderAction.scrollDown,
      ]);
    });

    test('RTL mirrors paging only, menu stays menu', () {
      final zones = visibleTapZones(
        TapZoneLayout.defaultFor(const EntityId(TapZoneLayout.paged)),
        rtl: true,
      );
      // Left zone now runs nextPage — the overlay must say so, matching
      // TapZoneLayout.actionAt(rtl: true) dispatch.
      expect(zones.map((z) => z.action), [
        ReaderAction.nextPage,
        ReaderAction.toggleMenu,
        ReaderAction.prevPage,
      ]);
      final layout = TapZoneLayout.defaultFor(const EntityId(TapZoneLayout.paged));
      expect(
        layout.actionAt(const Offset(0.1, 0.5), rtl: true),
        zones.first.action,
      );
    });

    test('none zones are not advertised', () {
      const layout = TapZoneLayout(
        id: EntityId('x'),
        name: 'x',
        zones: [
          TapZone(
            bounds: Rect.fromLTRB(0, 0, 0.5, 1),
            action: ReaderAction.none,
          ),
          TapZone(
            bounds: Rect.fromLTRB(0.5, 0, 1, 1),
            action: ReaderAction.nextChapter,
          ),
        ],
      );
      final zones = visibleTapZones(layout);
      expect(zones, hasLength(1));
      expect(zones.single.action, ReaderAction.nextChapter);
    });
  });

  test('every action has a distinct icon', () {
    final icons = ReaderAction.values.map(readerTapZoneIcon).toSet();
    expect(icons, hasLength(ReaderAction.values.length));
  });

  testWidgets('overlay draws labelled zones and never eats taps', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                  child: const ColoredBox(color: Colors.black),
                ),
              ),
              Positioned.fill(
                child: ReaderTapZoneOverlay(
                  layout: TapZoneLayout.defaultFor(const EntityId(TapZoneLayout.paged)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Previous page'), findsOneWidget);
    expect(find.text('Show/hide controls'), findsOneWidget);
    expect(find.text('Next page'), findsOneWidget);
    await tester.tapAt(const Offset(60, 300));
    await tester.tapAt(const Offset(700, 300));
    expect(taps, 2);
  });

  testWidgets('page counter shows clamped page/total, hidden when empty', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ReaderPageCounter(page: 3, total: 22)),
      ),
    );
    expect(find.text('3 / 22'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ReaderPageCounter(page: 99, total: 22)),
      ),
    );
    expect(find.text('22 / 22'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ReaderPageCounter(page: 1, total: 0)),
      ),
    );
    expect(find.textContaining('/'), findsNothing);
  });
}
