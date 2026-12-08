import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watch_app/core/app_mode.dart';
import 'package:watch_app/core/di/injector.dart';
import 'package:watch_app/core/theme/app_colors.dart';
import 'package:watch_app/core/ui/content_row.dart';

/// Section header for the Home redesign (UI-UX-REF.md §2.3/§2.5.B):
/// the title uses the 21pt [AppText.sectionTitle] style, and "See All"
/// renders either as the accent text button (default, every section) or
/// as the bright pill with label + arrow (Recently Released only).
void main() {
  setUp(() async {
    await sl.reset();
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
  });

  tearDown(() async {
    await sl.reset();
  });

  Widget row({
    required String title,
    VoidCallback? onSeeAll,
    SeeAllStyle seeAllStyle = SeeAllStyle.text,
  }) => MaterialApp(
    home: Scaffold(
      body: ContentRow(
        title: title,
        onSeeAll: onSeeAll,
        seeAllStyle: seeAllStyle,
        itemCount: 0,
        itemBuilder: (context, index) => const SizedBox(),
      ),
    ),
  );

  testWidgets('section title uses the 21pt sectionTitle style', (t) async {
    await t.pumpWidget(row(title: 'Recently released'));

    final style = t.widget<Text>(find.text('Recently released')).style;
    expect(style?.fontSize, 21);
    expect(style?.fontWeight, FontWeight.w700);
    expect(style?.letterSpacing, -0.2);
  });

  testWidgets('text See All is an accent 48dp target that fires', (t) async {
    var taps = 0;
    await t.pumpWidget(row(title: 'Row', onSeeAll: () => taps++));

    final link = find.widgetWithText(TextButton, 'See All');
    expect(link, findsOneWidget);
    final size = t.getSize(link);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    // The text variant is a bare label: no bright fill, no arrow.
    final button = t.widget<TextButton>(link);
    expect(button.style?.backgroundColor?.resolve({}), isNull);
    expect(
      find.descendant(
        of: link,
        matching: find.byIcon(Icons.arrow_forward),
      ),
      findsNothing,
    );

    await t.tap(link);
    expect(taps, 1);
  });

  testWidgets('pill See All shows label plus arrow on a bright pill', (
    t,
  ) async {
    var taps = 0;
    await t.pumpWidget(
      row(
        title: 'Recently released',
        onSeeAll: () => taps++,
        seeAllStyle: SeeAllStyle.pill,
      ),
    );

    final link = find.widgetWithText(TextButton, 'See All');
    expect(link, findsOneWidget);
    final size = t.getSize(link);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    // Bright pill: white fill (the same white the hero CTA uses).
    final button = t.widget<TextButton>(link);
    expect(
      button.style?.backgroundColor?.resolve({}),
      AppColors.textPrimary,
    );
    expect(
      find.descendant(
        of: link,
        matching: find.byIcon(Icons.arrow_forward),
      ),
      findsOneWidget,
    );

    await t.tap(link);
    expect(taps, 1);
  });

  testWidgets('no See All action renders no See All control', (t) async {
    await t.pumpWidget(row(title: 'Row'));

    expect(find.text('See All'), findsNothing);
    // The title still gets the section style without a See All beside it.
    final style = t.widget<Text>(find.text('Row')).style;
    expect(style?.fontSize, 21);
    expect(style?.fontWeight, FontWeight.w700);
  });
}
