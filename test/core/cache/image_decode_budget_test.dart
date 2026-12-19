import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/cache/image_decode_budget.dart';
import 'package:hutatsu/core/performance/performance_monitor.dart';

void main() {
  group('decodeWidthFor', () {
    test('buckets up to display need, never below it', () {
      // 120 logical at DPR 3 = 360 physical -> next bucket 384.
      expect(
        decodeWidthFor(
          logicalWidth: 120,
          devicePixelRatio: 3,
          surface: ImageSurface.cover,
        ),
        384,
      );
      // Exact bucket stays exact.
      expect(
        decodeWidthFor(
          logicalWidth: 128,
          devicePixelRatio: 2,
          surface: ImageSurface.cover,
        ),
        256,
      );
    });

    test('small geometry changes reuse the same bucket (no churn)', () {
      final a = decodeWidthFor(
        logicalWidth: 115,
        devicePixelRatio: 2.625,
        surface: ImageSurface.cover,
      );
      final b = decodeWidthFor(
        logicalWidth: 120,
        devicePixelRatio: 2.625,
        surface: ImageSurface.cover,
      );
      expect(a, b);
    });

    test('surface cap bounds a huge source shown small-surface', () {
      expect(
        decodeWidthFor(
          logicalWidth: 3840,
          devicePixelRatio: 2,
          surface: ImageSurface.cover,
        ),
        ImageSurface.cover.maxDecodeWidth,
      );
      expect(
        decodeWidthFor(
          logicalWidth: 1920,
          devicePixelRatio: 2,
          surface: ImageSurface.banner,
        ),
        1920,
      );
      expect(
        decodeWidthFor(
          logicalWidth: 500,
          devicePixelRatio: 3,
          surface: ImageSurface.avatar,
        ),
        384,
      );
    });

    test('invalid geometry yields no hint instead of a guess', () {
      for (final bad in [0.0, -10.0, double.nan, double.infinity]) {
        expect(
          decodeWidthFor(
            logicalWidth: bad,
            devicePixelRatio: 2,
            surface: ImageSurface.cover,
          ),
          isNull,
        );
        expect(
          decodeWidthFor(
            logicalWidth: 100,
            devicePixelRatio: bad,
            surface: ImageSurface.cover,
          ),
          isNull,
        );
      }
    });

    test('decodedBytes is width x height x 4, zero for invalid', () {
      expect(decodedBytes(384, 576), 384 * 576 * 4);
      expect(decodedBytes(0, 576), 0);
      // A 4K backdrop decoded whole vs banner-capped: the cap is the win.
      expect(
        decodedBytes(1920, 1080),
        lessThan(decodedBytes(3840, 2160) ~/ 3),
      );
    });
  });

  group('image cache budget', () {
    test('2% of RAM clamped 80..200, unknown gets the floor', () {
      expect(imageCacheBudgetMbForRamMb(null), 80);
      expect(imageCacheBudgetMbForRamMb(0), 80);
      expect(imageCacheBudgetMbForRamMb(2048), 80);
      expect(imageCacheBudgetMbForRamMb(6144), 123);
      expect(imageCacheBudgetMbForRamMb(16384), 200);
    });

    test('entry ceiling pairs with byte budget', () {
      expect(imageCacheMaxEntriesForBudgetMb(80), 300);
      expect(imageCacheMaxEntriesForBudgetMb(119), 300);
      expect(imageCacheMaxEntriesForBudgetMb(120), 600);
    });

    test('disk bounds are finite on both managers', () {
      expect(ImageDiskCacheBudget.defaultMaxObjects, greaterThan(0));
      expect(ImageDiskCacheBudget.tvMaxObjects, 400);
      expect(ImageDiskCacheBudget.tvStalePeriod, const Duration(days: 14));
      // The TV manager in source must keep matching the budget constants.
      final src = File('lib/core/cache/app_image_cache.dart')
          .readAsStringSync();
      expect(src, contains('maxNrOfCacheObjects: 400'));
      expect(src, contains('stalePeriod: const Duration(days: 14)'));
    });
  });

  group('frame budget classification', () {
    test('no frames measured is not a pass', () {
      final s = summarizeFrames(const []);
      expect(s.frames, 0);
      expect(s.withinBudget, isFalse);
    });

    test('smooth frames pass, jank and severe are counted', () {
      final smooth = summarizeFrames(
        List.filled(100, const Duration(milliseconds: 8)),
      );
      expect(smooth.jankyFrames, 0);
      expect(smooth.withinBudget, isTrue);

      final mixed = summarizeFrames([
        ...List.filled(90, const Duration(milliseconds: 8)),
        ...List.filled(9, const Duration(milliseconds: 25)),
        const Duration(milliseconds: 80),
      ]);
      expect(mixed.frames, 100);
      expect(mixed.jankyFrames, 10);
      expect(mixed.severeFrames, 1);
      expect(mixed.worst, const Duration(milliseconds: 80));
      expect(mixed.withinBudget, isFalse);
    });

    test('startup window budget mirrors the performance monitor', () {
      expect(
        PerfBudgets.startupTraceWindow,
        PerformanceMonitor.startupTraceWindow,
      );
    });
  });

  group('R8 / release budget guard', () {
    test('minification stays off with the DEX-plugin reason recorded', () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      // External DEX plugins link by name against bundled classes; R8
      // renaming breaks them. Flipping this on requires re-proving
      // plugin loading on device, not just a green build.
      expect(gradle, contains('isMinifyEnabled = false'));
      expect(gradle, contains('isShrinkResources = false'));
    });

    test('proguard keeps cover native, enum and plugin linkage', () {
      final rules = File('android/app/proguard-rules.pro').readAsStringSync();
      expect(rules, contains('native <methods>'));
      expect(rules, contains('enum *'));
      expect(rules, contains('io.flutter.embedding.**'));
    });
  });
}
