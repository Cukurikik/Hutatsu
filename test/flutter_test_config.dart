import 'dart:async';
import 'dart:io';

import 'package:alchemist/alchemist.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:visibility_detector/visibility_detector.dart';

/// Runs before every test in the package (Flutter picks this file up by name).
///
/// `RevealItem` wraps list/grid cards in a `VisibilityDetector` so the entrance
/// animation fires when a card is actually on screen. The detector batches its
/// callbacks behind a timer — 500ms by default — and a widget test fails if a
/// timer is still pending when it ends, so any test that renders a list would
/// otherwise die with "Pending timers" through no fault of its own.
///
/// Zero makes the callbacks synchronous and schedules no timer. The app sets
/// its own interval in main.dart; this only affects tests.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  VisibilityDetectorController.instance.updateInterval = Duration.zero;
  // CachedNetworkImage's cache manager resolves its store through
  // path_provider. Without a mock, the MissingPluginException from the
  // singleton init lands asynchronously in whichever test happens to be
  // running when it fails — the first image-rendering test in a shard.
  // Answer with the system temp dir for every test; a test that needs a
  // specific directory still overrides this handler in its own setUp.
  TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => Directory.systemTemp.path,
      );
  // Alchemist: CI goldens only (Ahem font, text obscured, no shadows) so
  // goldens are host-independent; platform goldens stay off because their
  // text rendering differs per OS and would flake across machines.
  await AlchemistConfig.runWithConfig(
    config: const AlchemistConfig(
      platformGoldensConfig: PlatformGoldensConfig(enabled: false),
      ciGoldensConfig: CiGoldensConfig(
        enabled: true,
        obscureText: true,
        renderShadows: false,
      ),
    ),
    run: testMain,
  );
}
