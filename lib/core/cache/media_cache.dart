import 'dart:io';

import '../platform/apple_tv.dart';
import 'app_image_cache.dart';
import '../../features/detail/detail_image_pipeline.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';
import '../logging/error_reporting.dart';

/// Sizes and clears the app's transient media caches — the CachedNetworkImage
/// disk cache plus Flutter's in-memory image cache. It NEVER touches downloads,
/// Hive boxes, or any user data: `clear()` only empties the image cache manager
/// and the in-memory image cache, so offline downloads and settings are safe.
class MediaCache {
  const MediaCache._();

  /// Approximate on-disk cache size in bytes (the OS temp/cache area, where the
  /// image cache lives). Read-only — safe to call anytime.
  static Future<int> sizeBytes() async {
    try {
      final dir = await getTemporaryDirectory();
      return await _dirSize(dir);
    } catch (_) {
      return 0;
    }
  }

  /// Clears the app's disposable caches: the CachedNetworkImage store, Flutter's
  /// in-memory image cache, AND everything else in the OS cache dir (native
  /// image/HTTP caches from Aniyomi/CloudStream, temp subtitle/backup/APK files).
  /// Downloads live in the DOCUMENTS dir, so they are never touched.
  static Future<void> clear() async {
    // 1. CachedNetworkImage disk cache — clears its store index cleanly first.
    try {
      await AppImageCache.manager.emptyCache();
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in manager.emptyCache', context: 'media-cache'); }
    try {
      await DefaultCacheManager().emptyCache();
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in DefaultCacheManager.emptyCache', context: 'media-cache'); }
    // Detail poster/backdrop tiers are separate stores; clear them too
    // or "clear cache" would leave Detail art behind.
    try {
      await DetailImageCache.clear();
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in DetailImageCache.clear', context: 'media-cache'); }
    // 2. In-memory image cache.
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in imageCache.clearLiveImages', context: 'media-cache'); }
    // 3. Remaining cache-dir contents (native caches are the bulk of the size).
    try {
      final dir = await getTemporaryDirectory();
      await for (final e in dir.list(followLinks: false)) {
        try {
          await e.delete(recursive: true);
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in e.delete', context: 'media-cache'); }
      }
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in getTemporaryDirectory', context: 'media-cache'); }
  }

  /// Profile-transition purge of the image caches only (disk
  /// managers + in-memory), without wiping the whole temp dir
  /// the way the Settings action does. Every manager is
  /// attempted; failures are collected and thrown so the purge
  /// coordinator stays blocked instead of claiming the previous
  /// profile's art is gone when it may not be.
  static Future<void> purgeImagesStrict() async {
    final failures = <String>[];
    Future<void> step(String name, Future<void> Function() work) async {
      try {
        await work();
      } catch (_) {
        failures.add(name);
      }
    }

    await step('appImage', () => AppImageCache.manager.emptyCache());
    if (!isAppleTv) {
      await step('defaultImage', () => DefaultCacheManager().emptyCache());
    }
    await step('detailImage', DetailImageCache.clear);
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } catch (_) {
      failures.add('memoryImage');
    }
    if (failures.isNotEmpty) {
      throw StateError('image cache purge failed: ${failures.join(',')}');
    }
  }

  static Future<int> _dirSize(Directory dir) async {
    var total = 0;
    try {
      await for (final e in dir.list(recursive: true, followLinks: false)) {
        if (e is File) {
          try {
            total += await e.length();
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in e.length', context: 'media-cache'); }
        }
      }
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in e.length', context: 'media-cache'); }
    return total;
  }

  /// Human-readable size, e.g. "4.8 MB" / "512 KB" / "0 B".
  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
