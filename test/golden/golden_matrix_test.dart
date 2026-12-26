@Tags(['golden'])
library;

// Deterministic golden matrix: TV / foldable / font scale / RTL.
//
// Subjects are the two light clusters whose import graphs compile on a
// 2 GiB box: the boot splash in its failed state (Retry/Continue — the
// most layout-critical boot surface; boot never auto-continues, so
// these buttons must stay reachable at every size/scale/direction)
// and the Detail header cluster. Full-screen goldens stay a
// merge-wave job on a >=8 GiB machine reusing this harness.
//
// Geometry + the overflow net gate every matrix cell; goldens cover a
// named subset (one per device class, both directions, font 200% on
// the foldable) in the Ahem lane — layout/mirroring proof, not glyph
// shaping. Golden paths are a pure function of the case tuple.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/boot_progress.dart';
import 'package:hutatsu/core/boot/boot_splash_screen.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/features/detail/detail_episodes_header.dart';
import 'package:hutatsu/core/models/episode_filter.dart';
import 'package:hutatsu/features/detail/detail_thumbnail_progress.dart';
import 'package:hutatsu/features/onboarding/hutatsu_splash.dart';

import '../support/golden_matrix_harness.dart';

const _en = Locale('en');
const _ar = Locale('ar');

/// Boot splash with one failed stage: Retry + Continue on screen.
Widget _bootFailed({Key? key}) {
  final controller = BootProgressController()
    ..markCompleted(BootStage.firebase)
    ..markCompleted(BootStage.mediaKit)
    ..markFailed(BootStage.supabase);
  return RepaintBoundary(
    key: key,
    child: BootSplashScreen(
      progress: controller,
      onRetry: (_) {},
      onContinue: (_) {},
    ),
  );
}

Widget _detailCluster({Key? key}) => Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: RepaintBoundary(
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
        ),
      ),
    );

void main() {
  group('matrix harness determinism', () {
    test('case count and slugs are a pure function of the tuple', () {
      final cases = matrixCases(
        devices: MatrixDevice.all,
        textScales: const [1.0, 2.0],
        locales: const [_en, _ar],
      );
      expect(cases, hasLength(32));
      expect(cases.map((c) => c.slug).toSet(), hasLength(32));
      expect(
        const MatrixCase(MatrixDevice.foldOpen, 2.0, _ar).slug,
        'fold_open_673_x2_0_ar',
      );
      expect(
        matrixGoldenPath(
          'boot',
          const MatrixCase(MatrixDevice.tv, 1.0, _en),
        ),
        'goldens/matrix_boot_tv_960x540_x1_0_en.png',
      );
    });

    testWidgets('hinge geometry and font scale reach the subject',
        (tester) async {
      MediaQueryData? seen;
      await tester.pumpMatrix(
        Builder(
          builder: (context) {
            seen = MediaQuery.of(context);
            return const SizedBox.expand();
          },
        ),
        const MatrixCase(MatrixDevice.foldOpen, 2.0, _ar),
      );
      expect(seen, isNotNull);
      expect(seen!.size, MatrixDevice.foldOpen.logicalSize);
      expect(seen!.textScaler.scale(10), 20);
      expect(seen!.disableAnimations, isTrue);
      expect(seen!.displayFeatures, hasLength(1));
      expect(
        seen!.displayFeatures.single.bounds,
        const Rect.fromLTWH(336, 0, 1, 841),
      );
      expect(
        Directionality.of(tester.element(find.byType(SizedBox))),
        TextDirection.rtl,
      );
    });
  });

  // The binding matrix: 5 device classes x font 100/200% x LTR/RTL.
  final binding = matrixCases(
    devices: const [
      MatrixDevice.phone,
      MatrixDevice.foldClosed,
      MatrixDevice.foldOpen,
      MatrixDevice.tablet,
      MatrixDevice.tv,
    ],
    textScales: const [1.0, 2.0],
    locales: const [_en, _ar],
  );

  group('boot splash failed state matrix', () {
    for (final matrixCase in binding) {
      testWidgets('boot ${matrixCase.slug}', (tester) async {
        await tester.pumpMatrix(_bootFailed(), matrixCase);
        // No overflow is implicit: the framework fails this test on
        // any RenderFlex overflow, at any cell of the matrix.
        expect(
          find.byKey(const Key('boot-progress-percent')),
          findsOneWidget,
        );
        for (final key in const ['boot-retry-button', 'boot-continue-button']) {
          final finder = find.byKey(Key(key));
          expect(finder, findsOneWidget, reason: key);
          // Reachable, not merely present: on short surfaces the
          // body scrolls, so bring the button into view first —
          // exactly what a D-pad focus move or a swipe would do.
          await tester.ensureVisible(finder);
          await tester.pump();
          expectWithinSurface(tester, finder, matrixCase.device);
          expect(
            tester.getSize(finder).height,
            greaterThanOrEqualTo(48),
            reason: '$key touch target on ${matrixCase.slug}',
          );
        }
        expect(
          Directionality.of(
            tester.element(find.byKey(const Key('boot-retry-button'))),
          ),
          matrixCase.direction,
        );
      });
    }
  });

  group('detail header cluster matrix', () {
    for (final matrixCase in binding) {
      testWidgets('detail ${matrixCase.slug}', (tester) async {
        await tester.pumpMatrix(_detailCluster(), matrixCase);
        expect(find.byType(EpisodesHeader), findsOneWidget);
        expect(find.byType(RangeChips), findsOneWidget);
        expectWithinSurface(
          tester,
          find.byType(RangeChips),
          matrixCase.device,
        );
        expect(
          Directionality.of(tester.element(find.byType(RangeChips))),
          matrixCase.direction,
        );
      });
    }
  });

  // Remaining device classes at the corners the binding matrix does
  // not cover: narrowest phone, tabletop hinge, 720p-logical TV.
  group('corner devices', () {
    for (final matrixCase in const [
      MatrixCase(MatrixDevice.compact, 2.0, _ar),
      MatrixCase(MatrixDevice.foldTabletop, 1.0, _en),
      MatrixCase(MatrixDevice.foldTabletop, 2.0, _ar),
      MatrixCase(MatrixDevice.tv720, 2.0, _ar),
    ]) {
      testWidgets('boot ${matrixCase.slug}', (tester) async {
        await tester.pumpMatrix(_bootFailed(), matrixCase);
        final continueButton = find.byKey(const Key('boot-continue-button'));
        await tester.ensureVisible(continueButton);
        await tester.pump();
        expectWithinSurface(tester, continueButton, matrixCase.device);
      });
      testWidgets('detail ${matrixCase.slug}', (tester) async {
        await tester.pumpMatrix(_detailCluster(), matrixCase);
        expectWithinSurface(
          tester,
          find.byType(RangeChips),
          matrixCase.device,
        );
      });
    }
  });

  group('goldens (Ahem geometry lane)', () {
    const bootGoldens = <MatrixCase>[
      MatrixCase(MatrixDevice.phone, 1.0, _en),
      MatrixCase(MatrixDevice.phone, 1.0, _ar),
      MatrixCase(MatrixDevice.phone, 2.0, _en),
      MatrixCase(MatrixDevice.foldOpen, 1.0, _en),
      MatrixCase(MatrixDevice.foldOpen, 2.0, _ar),
      MatrixCase(MatrixDevice.tv, 1.0, _en),
      MatrixCase(MatrixDevice.tv, 1.0, _ar),
    ];
    for (final matrixCase in bootGoldens) {
      testWidgets('golden boot ${matrixCase.slug}', (tester) async {
        const key = Key('matrix-golden-boot');
        await tester.pumpMatrix(_bootFailed(key: key), matrixCase);
        // Artwork asset harus ter-decode sebelum capture: golden
        // pertama di isolate (irisan shard bisa menjadikannya
        // fold_open) menangkap torii kosong, diff 3,80% vc23923.
        await tester.runAsync(
          () => precacheImage(
            const AssetImage(HutatsuSplash.artworkAsset),
            tester.element(find.byKey(key)),
          ),
        );
        await tester.pump();
        await expectLater(
          find.byKey(key),
          matchesGoldenFile(matrixGoldenPath('boot', matrixCase)),
        );
      });
    }

    const detailGoldens = <MatrixCase>[
      MatrixCase(MatrixDevice.foldClosed, 2.0, _en),
      MatrixCase(MatrixDevice.foldOpen, 1.0, _en),
      MatrixCase(MatrixDevice.foldOpen, 2.0, _ar),
      MatrixCase(MatrixDevice.tv, 1.0, _ar),
    ];
    for (final matrixCase in detailGoldens) {
      testWidgets('golden detail ${matrixCase.slug}', (tester) async {
        const key = Key('matrix-golden-detail');
        await tester.pumpMatrix(_detailCluster(key: key), matrixCase);
        await expectLater(
          find.byKey(key),
          matchesGoldenFile(matrixGoldenPath('detail', matrixCase)),
        );
      });
    }
  });
}
