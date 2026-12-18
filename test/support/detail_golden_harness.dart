// Detail golden + a11y harness — one pinned surface for every Detail
// layout/geometry test.
//
// Rules this harness enforces (widget-golden-and-a11y skill, targeted
// collection 18 Dec 2026):
//  * The default widget-test surface is 800x600 logical — wider than any
//    phone. Every layout test pins a [DetailDevice] first via
//    [DetailHarness.useDevice], or it proves nothing about a real screen.
//  * `view.physicalSize` is in PHYSICAL pixels: always logical * DPR, and
//    always `addTearDown(view.reset)` so a leaked size cannot poison the
//    next test in the file.
//  * [MediaQuery] is layered ABOVE [MaterialApp] and built with `copyWith`
//    from the view-derived data. A bare `MediaQueryData()` would zero the
//    pinned size and the test would measure a 0x0 screen and pass.
//  * Overflow is never suppressed here: no `takeException` swallowing in
//    tearDown, no `FlutterError.onError` override. A RenderFlex overflow
//    fails the test, which is the point of the matrix.
//  * One `testWidgets` per (device, text scale, locale) tuple — loop
//    AROUND the `testWidgets` call, never inside it. Overflow is reported
//    once per RenderObject, so looping scales inside one test silently
//    under-reports every scale after the first.
//  * Goldens are the narrow Ahem geometry lane only (the default test
//    font): they prove layout/mirroring, not glyph shaping. The real-font
//    lane needs a pinned OS and `loadAppFonts`; it is deliberately not
//    faked here. Layout is gated by computed geometry, not by pixels.
//  * Contrast is asserted on colour VALUES in pure Dart
//    ([detailContrastRatio]), never via `textContrastGuideline`, which
//    screenshots the layer and has a known false-pass defect.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/app_theme.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// A measured surface, named by size rather than by marketing model.
class DetailDevice {
  const DetailDevice(this.name, this.logicalSize, this.dpr);

  final String name;
  final Size logicalSize;
  final double dpr;

  /// Narrowest phone still worth supporting.
  static const compact = DetailDevice('compact_320', Size(320, 640), 2.0);

  /// Mainstream phone.
  static const phone = DetailDevice('phone_360', Size(360, 800), 3.0);

  /// Tablet portrait (Detail gets the wide layout here).
  static const tablet = DetailDevice('tablet_834', Size(834, 1112), 2.0);

  /// Android TV: 1920x1080 physical at DPR 2 = 960x540 logical, which is
  /// what the TV Detail layout actually lays out against.
  static const tv = DetailDevice('tv_960x540', Size(960, 540), 2.0);

  static const all = <DetailDevice>[compact, phone, tablet, tv];
}

extension DetailHarness on WidgetTester {
  /// Pin the test view to [device]. Call before [pumpDetail].
  void useDevice(DetailDevice device) {
    view.devicePixelRatio = device.dpr;
    view.physicalSize = device.logicalSize * device.dpr;
    addTearDown(view.reset);
  }

  /// Pump [child] as the Detail body on the pinned surface, in [locale],
  /// at [textScale]. One frame only — never `pumpAndSettle` as an
  /// animation wait (it hangs on shimmer/spinner and truncates traces).
  Future<void> pumpDetail(
    Widget child, {
    Locale locale = const Locale('en'),
    double textScale = 1.0,
    bool boldText = false,
    bool accessibleNavigation = false,
  }) async {
    await pumpWidget(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            boldText: boldText,
            accessibleNavigation: accessibleNavigation,
          ),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              backgroundColor: AppColors.bg,
              body: SafeArea(child: child),
            ),
          ),
        ),
      ),
    );
    await pump();
    // Localizations load asynchronously; one more frame lets the real
    // locale (not the English fallback) reach the tree.
    await pump();
  }
}

/// WCAG 2.x contrast ratio between two opaque colours, computed on the
/// values themselves. Pure Dart — no screenshot, no false pass.
double detailContrastRatio(Color foreground, Color background) {
  double luminance(Color c) {
    double channel(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(c.r) +
        0.7152 * channel(c.g) +
        0.0722 * channel(c.b);
  }

  final a = luminance(foreground);
  final b = luminance(background);
  final lighter = math.max(a, b);
  final darker = math.min(a, b);
  return (lighter + 0.05) / (darker + 0.05);
}
