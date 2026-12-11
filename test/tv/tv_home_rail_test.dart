import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/features/home/home_screen_tv.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  const section = HomeSection(
    title: 'Trending Now',
    items: [
      MediaItem(
        id: EntityId('1'),
        title: 'Frieren',
        url: WebUrl('u1'),
        type: ProviderType.anime,
        sourceId: SourceId('s'),
      ),
    ],
  );

  testWidgets('poster rail shows the section title and item titles', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TvRail(section: section, onTap: (_) {})),
      ),
    );
    await tester.pump();
    expect(find.text('Trending Now'), findsOneWidget);
    expect(find.text('Frieren'), findsWidgets); // title now rendered below the poster
  });

  testWidgets(
    'poster rail wires onLongPress onto the card TvFocusable so held OK works',
    (tester) async {
      MediaItem? longPressed;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TvRail(
              section: section,
              onTap: (_) {},
              onLongPress: (item) => longPressed = item,
            ),
          ),
        ),
      );
      await tester.pump();

      // First focusable is the poster card; See all (if present) is last.
      final poster = tester
          .widgetList<TvFocusable>(find.byType(TvFocusable))
          .first;
      expect(poster.onLongPress, isNotNull);
      poster.onLongPress!();
      expect(longPressed?.title, 'Frieren');
    },
  );
}
