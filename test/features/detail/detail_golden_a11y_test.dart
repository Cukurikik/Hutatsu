@Tags(['golden'])
library;

// Detail golden + a11y harness gate.
//
// Subject is the light Detail header cluster (EpisodesHeader + RangeChips
// + ThumbnailProgressBar): its import graph compiles on a 2 GiB box,
// unlike detail_screen.dart whose graph OOMs there (proven 18 Dec,
// DETAIL-PIPELINE-GAMBAR). The full-screen Detail golden therefore stays
// a merge-wave job on a >=8 GiB machine; this file is the harness it will
// reuse (test/support/detail_golden_harness.dart) plus the matrix that
// already runs everywhere.
//
// Layout is gated by computed geometry + the overflow net, never by
// pixels. Goldens below are the Ahem geometry lane (default test font):
// they prove layout/mirroring across breakpoints, not glyph shaping.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/features/detail/detail_episodes_header.dart';
import 'package:hutatsu/features/detail/episode_filter.dart';
import 'package:hutatsu/features/detail/detail_thumbnail_progress.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

import '../../support/detail_golden_harness.dart';

Widget _subject({Key? key}) => RepaintBoundary(
      key: key,
      child: ColoredBox(
        color: AppColors.bg,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EpisodesHeader(
              hasMultipleSeasons: true,
              seasons: const [1, 2, 3],
              currentSeason: 2,
              onSelectSeason: (_) {},
              onRefresh: () async {},
              sortDirection: EpisodeSortDirection.ascending,
              onSelectSortDirection: (_) {},
              unwatchedOnly: false,
              onToggleUnwatchedOnly: () {},
              bookmarkedOnly: false,
              onToggleBookmarkFilter: () {},
              grid: false,
              onToggleView: () {},
              onJump: () {},
              isReading: true,
              onBulkDownload: () {},
            ),
            RangeChips(
              count: 4,
              selected: 1,
              labelFor: (i) => '${i * 50 + 1}–${(i + 1) * 50}',
              onSelect: (_) {},
              episodeRanges: true,
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: ThumbnailProgressBar(fraction: 0.4),
            ),
          ],
        ),
      ),
    );

void main() {
  group('overflow + fit matrix (one test per device x scale tuple)', () {
    for (final device in DetailDevice.all) {
      for (final scale in const [1.0, 1.5, 2.0]) {
        testWidgets('${device.name} x$scale', (tester) async {
          tester.useDevice(device);
          await tester.pumpDetail(_subject(), textScale: scale);
          expect(tester.takeException(), isNull,
              reason: 'overflow at ${device.name} x$scale');
          // Fit assertion: the header cluster stays inside the pinned
          // width (a clipped label reports no overflow by itself).
          final header = tester.getRect(find.byType(EpisodesHeader));
          expect(header.left, greaterThanOrEqualTo(0));
          expect(header.right,
              lessThanOrEqualTo(device.logicalSize.width + 0.5));
          final chips = tester.getRect(find.byType(RangeChips));
          expect(chips.height, 48);
          expect(chips.right,
              lessThanOrEqualTo(device.logicalSize.width + 0.5));
        });
      }
    }

    testWidgets('phone_360 x1.5 bold + accessibleNavigation', (tester) async {
      tester.useDevice(DetailDevice.phone);
      await tester.pumpDetail(_subject(),
          textScale: 1.5, boldText: true, accessibleNavigation: true);
      expect(tester.takeException(), isNull);
    });
  });

  group('12 locales (one test per locale, phone x1.3)', () {
    test('supportedLocales is exactly the 12 shipped languages', () {
      expect(AppLocalizations.supportedLocales.length, 12);
    });
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('locale ${locale.toLanguageTag()}', (tester) async {
        tester.useDevice(DetailDevice.phone);
        await tester.pumpDetail(_subject(), locale: locale, textScale: 1.3);
        expect(tester.takeException(), isNull,
            reason: 'overflow in ${locale.toLanguageTag()}');
        expect(find.byType(EpisodesHeader), findsOneWidget);
        final texts = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .where((s) => s.trim().isNotEmpty);
        expect(texts, isNotEmpty,
            reason: 'no localized text rendered in ${locale.toLanguageTag()}');
      });
    }

    testWidgets('Arabic is RTL and the header mirrors', (tester) async {
      tester.useDevice(DetailDevice.phone);
      await tester.pumpDetail(_subject(), locale: const Locale('ar'));
      final context = tester.element(find.byType(EpisodesHeader));
      expect(Directionality.of(context), TextDirection.rtl);
      // Season pill sits at the start edge: right side in RTL. The popup
      // menu (end edge) must therefore be left of the pill label.
      final popup = tester.getRect(
          find.byWidgetPredicate((w) => w is PopupMenuButton));
      final pillText = tester.getRect(find.byType(Text).first);
      expect(popup.center.dx, lessThan(pillText.center.dx));
    });
  });

  group('semantics + tap targets', () {
    testWidgets('header actions are labelled buttons, all >= 48dp',
        (tester) async {
      tester.useDevice(DetailDevice.phone);
      await tester.pumpDetail(_subject());
      for (final label in ['Download chapters', 'Find episode', 'Grid view']) {
        final finder = find.bySemanticsLabel(label);
        expect(finder, findsOneWidget, reason: label);
        expect(tester.getSemantics(finder),
            isSemantics(label: label, isButton: true, hasTapAction: true));
        final size = tester.getSize(finder);
        expect(size.width, greaterThanOrEqualTo(48), reason: label);
        expect(size.height, greaterThanOrEqualTo(48), reason: label);
      }
      final popup =
          find.byWidgetPredicate((w) => w is PopupMenuButton);
      expect(tester.getSize(popup), const Size.square(48));
      // Season pill: at least 48 tall.
      final pill = find.ancestor(
          of: find.text('Season 2'), matching: find.byType(InkWell));
      expect(tester.getSize(pill.first).height, greaterThanOrEqualTo(48));
    });

    testWidgets('range chips expose button + selected, 48dp tall',
        (tester) async {
      tester.useDevice(DetailDevice.phone);
      await tester.pumpDetail(_subject());
      final selected = find.bySemanticsLabel('51–100');
      expect(tester.getSemantics(selected),
          isSemantics(label: '51–100', isButton: true, isSelected: true, hasTapAction: true));
      expect(tester.getSize(selected).height, 48);
      final unselected = find.bySemanticsLabel('1–50');
      expect(tester.getSemantics(unselected),
          isSemantics(label: '1–50', isButton: true, isSelected: false));
    });

    testWidgets('season sheet rows are selected-aware buttons >= 48dp',
        (tester) async {
      tester.useDevice(DetailDevice.phone);
      await tester.pumpDetail(const SizedBox(
        height: 400,
        child: SeasonSheet(seasons: [1, 2, 3], currentSeason: 2),
      ));
      final current = find.bySemanticsLabel('Season 2');
      expect(tester.getSemantics(current),
          isSemantics(label: 'Season 2', isButton: true, isSelected: true, hasTapAction: true));
      expect(tester.getSize(current).height, greaterThanOrEqualTo(48));
      expect(
          tester.getSemantics(find.bySemanticsLabel('Season 1')),
          isSemantics(label: 'Season 1', isButton: true, isSelected: false));
    });

    testWidgets('built-in guidelines as advisory tripwires', (tester) async {
      tester.useDevice(DetailDevice.phone);
      await tester.pumpDetail(_subject());
      // Advisory only: the geometry assertions above are the gate (the
      // built-in tap-target guideline skips nodes flush with the edge).
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });
  });

  group('contrast on colour values (pure Dart)', () {
    test('text pairs actually used by the header cluster meet AA', () {
      expect(detailContrastRatio(AppColors.textPrimary, AppColors.surface2),
          greaterThanOrEqualTo(4.5));
      expect(detailContrastRatio(AppColors.textSecondary, AppColors.surface2),
          greaterThanOrEqualTo(4.5));
      expect(detailContrastRatio(AppColors.textSecondary, AppColors.bg),
          greaterThanOrEqualTo(4.5));
      // Non-text check icon on the sheet surface: WCAG non-text 3:1.
      expect(detailContrastRatio(AppColors.accent, AppColors.surface),
          greaterThanOrEqualTo(3.0));
    });

    test('white on the raw accent fails AA — why the chip darkens it', () {
      expect(detailContrastRatio(Colors.white, AppColors.defaultAccent),
          lessThan(4.5));
    });

    testWidgets('selected chip fill in the tree gives white >= 4.5:1',
        (tester) async {
      tester.useDevice(DetailDevice.phone);
      await tester.pumpDetail(_subject());
      final fills = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.color)
          .whereType<Color>()
          .where((c) => c != AppColors.surface2 && c.a > 0)
          .toList();
      expect(fills, isNotEmpty, reason: 'selected chip fill not found');
      for (final fill in fills) {
        expect(detailContrastRatio(Colors.white, fill),
            greaterThanOrEqualTo(4.5),
            reason: 'white on $fill');
      }
    });
  });

  group('goldens (Ahem geometry lane, one per breakpoint)', () {
    for (final device in DetailDevice.all) {
      testWidgets('detail header ${device.name}', (tester) async {
        tester.useDevice(device);
        const key = ValueKey('detail-golden-subject');
        await tester.pumpDetail(
          Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: device.logicalSize.width,
              child: _subject(key: key),
            ),
          ),
        );
        await expectLater(find.byKey(key),
            matchesGoldenFile('goldens/detail_header_${device.name}.png'));
      });
    }
  });
}
