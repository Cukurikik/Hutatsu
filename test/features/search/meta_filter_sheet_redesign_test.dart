// Redesign lanjutan (UI-OWNER-DESIGNS §1.12 + §4.7): Filter sheet — tombol
// Terapkan pill putih (PrimaryButton), sel terpilih border aksen 1.5pt,
// dan tombol Reset teks sekunder.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watch_app/core/theme/app_colors.dart';
import 'package:watch_app/core/ui/buttons.dart';
import 'package:watch_app/core/zmode/metadata_filters.dart';
import 'package:watch_app/core/zmode/zmode_ids.dart';
import 'package:watch_app/features/search/meta_filter_sheet.dart';
import 'package:watch_app/l10n/app_localizations.dart';

Future<void> openSheet(
  WidgetTester t, {
  bool adult = false,
  ZKind kind = ZKind.anime,
}) async {
  await t.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () =>
                  showMetaFilterSheet(ctx, kind, MetaFilters(adult: adult)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

void main() {
  setUp(() {
    // The sheet lists every genre; a chip that never laid out cannot be found.
    final v = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher
        .views
        .first;
    v.physicalSize = const Size(420 * 3, 2200 * 3);
    v.devicePixelRatio = 3;
  });

  tearDown(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.views.first
        .resetPhysicalSize();
  });

  testWidgets('sheet shows the filter title and a white Apply pill',
      (t) async {
    await openSheet(t);

    expect(find.text('Filters'), findsOneWidget);
    final apply = t.widget<PrimaryButton>(
      find.ancestor(
        of: find.text('Apply'),
        matching: find.byType(PrimaryButton),
      ),
    );
    expect(apply.label, 'Apply');
    expect(apply.pill, isTrue);
    final label = t.widget<Text>(find.text('Apply'));
    expect(label.style?.color, Colors.black);
    final fill = find.ancestor(
      of: find.text('Apply'),
      matching: find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == Colors.white,
      ),
    );
    expect(fill, findsOneWidget);
    // Reset only appears once something is non-default.
    expect(find.text('Reset'), findsNothing);
  });

  testWidgets('applying a filter returns it and shows the count',
      (t) async {
    await openSheet(t);

    // SORT BY opens the small picker sheet; pick "Top rated" (non-default).
    await t.tap(find.text('SORT BY'));
    await t.pumpAndSettle();
    await t.tap(find.text('Top rated'));
    await t.pumpAndSettle();

    // Back on the main sheet, the count is now on the Apply button.
    expect(find.text('Apply (1)'), findsOneWidget);
    expect(find.text('Reset'), findsOneWidget);

    await t.tap(find.text('Apply (1)'));
    await t.pumpAndSettle();
    expect(find.text('Filters'), findsNothing);
  });

  testWidgets('selected cell carries a full-accent 1.5pt border',
      (t) async {
    await openSheet(t);

    await t.tap(find.text('SORT BY'));
    await t.pumpAndSettle();
    await t.tap(find.text('Top rated'));
    await t.pumpAndSettle();

    // The SORT BY cell is selected now: its border is the accent at 1.5pt.
    final cell = find.ancestor(
      of: find.text('SORT BY'),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).border is Border &&
            ((w.decoration as BoxDecoration).border as Border).top.color ==
                AppColors.accent &&
            ((w.decoration as BoxDecoration).border as Border).top.width ==
                1.5,
      ),
    );
    expect(cell, findsOneWidget);
  });
}
