// Deterministic golden matrix harness — TV / foldable / font scale / RTL.
//
// Extends the Detail-only harness (detail_golden_harness.dart) into one
// shared matrix every surface can reuse, under the same rules:
//  * Every case pins a named surface (logical size + DPR) before pumping;
//    the default 800x600 test surface proves nothing about a real screen.
//  * `view.physicalSize` is PHYSICAL pixels (logical * DPR) and always
//    reset in tearDown so a leaked size cannot poison the next test.
//  * One `testWidgets` per (device, text scale, locale) tuple — loop
//    AROUND the testWidgets call, never inside it. Overflow is reported
//    once per RenderObject, so looping scales inside one test silently
//    under-reports every scale after the first.
//  * MediaQuery overrides (textScaler, displayFeatures/hinge,
//    disableAnimations) are layered INSIDE MaterialApp, above the
//    subject, via copyWith from the view-derived data. A bare
//    MediaQueryData() would zero the pinned size and pass on a 0x0
//    screen; layering above MaterialApp risks WidgetsApp rebuilding
//    MediaQuery from the view and dropping the override.
//  * disableAnimations is pinned on: entrance/cross-fade animations end
//    at their final frame, so a golden never depends on pump timing.
//  * Overflow is never suppressed: no takeException swallowing, no
//    FlutterError.onError override. A RenderFlex overflow fails the
//    case, which is the point of the matrix.
//  * Goldens are the narrow Ahem geometry lane only (default test
//    font): they prove layout/mirroring, not glyph shaping. The
//    real-font lane needs a pinned OS + loadAppFonts and is not faked.
//  * Golden file names are a pure function of (subject, case) — see
//    [matrixGoldenPath] — so a rename in the matrix is a visible diff,
//    never a silently orphaned PNG.

import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/theme/app_theme.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// A measured surface, named by size rather than by marketing model.
class MatrixDevice {
  const MatrixDevice(
    this.name,
    this.logicalSize,
    this.dpr, {
    this.displayFeatures = const <DisplayFeature>[],
  });

  final String name;
  final Size logicalSize;
  final double dpr;

  /// Hinge/fold geometry reported to the subject via MediaQuery, exactly
  /// as a foldable reports it. Empty on flat devices.
  final List<DisplayFeature> displayFeatures;

  bool get isFoldable => displayFeatures.isNotEmpty;

  /// Narrowest phone still worth supporting.
  static const compact = MatrixDevice('compact_320', Size(320, 640), 2.0);

  /// Mainstream phone.
  static const phone = MatrixDevice('phone_360', Size(360, 800), 3.0);

  /// Foldable cover screen: tall and narrow, no hinge in the surface.
  static const foldClosed =
      MatrixDevice('fold_closed_344', Size(344, 882), 2.0);

  /// Foldable opened flat: near-square surface split by a vertical
  /// hinge at the centre. Content must not hide under the hinge.
  static const foldOpen = MatrixDevice(
    'fold_open_673',
    Size(673, 841),
    2.0,
    displayFeatures: <DisplayFeature>[
      DisplayFeature(
        bounds: Rect.fromLTWH(336, 0, 1, 841),
        type: DisplayFeatureType.hinge,
        state: DisplayFeatureState.postureFlat,
      ),
    ],
  );

  /// Foldable half-opened (tabletop): horizontal hinge across the
  /// middle, upper half typically content, lower half controls.
  static const foldTabletop = MatrixDevice(
    'fold_tabletop_673',
    Size(673, 841),
    2.0,
    displayFeatures: <DisplayFeature>[
      DisplayFeature(
        bounds: Rect.fromLTWH(0, 420, 673, 1),
        type: DisplayFeatureType.hinge,
        state: DisplayFeatureState.postureHalfOpened,
      ),
    ],
  );

  /// Tablet portrait.
  static const tablet = MatrixDevice('tablet_834', Size(834, 1112), 2.0);

  /// Android TV: 1920x1080 physical at DPR 2 = 960x540 logical, which
  /// is what TV layouts actually lay out against. Short height is the
  /// binding constraint here, not width.
  static const tv = MatrixDevice('tv_960x540', Size(960, 540), 2.0);

  /// TV reporting 1280x720 logical (1920x1080 at DPR 1.5).
  static const tv720 = MatrixDevice('tv_1280x720', Size(1280, 720), 1.5);

  static const all = <MatrixDevice>[
    compact,
    phone,
    foldClosed,
    foldOpen,
    foldTabletop,
    tablet,
    tv,
    tv720,
  ];
}

/// One cell of the matrix: a device at a font scale in a locale.
class MatrixCase {
  const MatrixCase(this.device, this.textScale, this.locale);

  final MatrixDevice device;
  final double textScale;
  final Locale locale;

  bool get isRtl => locale.languageCode == 'ar';

  TextDirection get direction =>
      isRtl ? TextDirection.rtl : TextDirection.ltr;

  /// Stable slug used in test names and golden file names, e.g.
  /// `fold_open_673_x2_0_ar`. Pure function of the tuple.
  String get slug {
    final scale = textScale.toStringAsFixed(1).replaceAll('.', '_');
    return '${device.name}_x${scale}_${locale.languageCode}';
  }

  @override
  String toString() => slug;
}

/// The full cross product, in a fixed order. Callers loop AROUND
/// testWidgets with this list; the count is asserted by the matrix
/// test so shrinking the matrix is a deliberate, visible change.
List<MatrixCase> matrixCases({
  required List<MatrixDevice> devices,
  required List<double> textScales,
  required List<Locale> locales,
}) {
  return <MatrixCase>[
    for (final device in devices)
      for (final scale in textScales)
        for (final locale in locales) MatrixCase(device, scale, locale),
  ];
}

/// Golden path for [subject] in [matrixCase], relative to the test
/// file. Deterministic: same tuple, same path, on every machine.
String matrixGoldenPath(String subject, MatrixCase matrixCase) =>
    'goldens/matrix_${subject}_${matrixCase.slug}.png';

extension MatrixHarness on WidgetTester {
  /// Pin the test view to [device]. Call before [pumpMatrix].
  void useMatrixDevice(MatrixDevice device) {
    view.devicePixelRatio = device.dpr;
    view.physicalSize = device.logicalSize * device.dpr;
    addTearDown(view.reset);
  }

  /// Pump [child] on the pinned surface for [matrixCase]: real app
  /// theme + localizations, font scale and hinge geometry from the
  /// case, animations pinned to their final frame. Two frames only —
  /// never pumpAndSettle as an animation wait (it hangs on
  /// shimmer/spinner and truncates traces).
  Future<void> pumpMatrix(Widget child, MatrixCase matrixCase) async {
    useMatrixDevice(matrixCase.device);
    await pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        locale: matrixCase.locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(matrixCase.textScale),
              disableAnimations: true,
              displayFeatures: matrixCase.device.displayFeatures,
            ),
            child: child,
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

/// Assert [finder]'s rect lies inside [device]'s logical surface
/// (half-pixel tolerance for rounding at odd DPRs).
void expectWithinSurface(
  WidgetTester tester,
  Finder finder,
  MatrixDevice device,
) {
  final rect = tester.getRect(finder);
  expect(rect.left, greaterThanOrEqualTo(-0.5), reason: '$finder left');
  expect(rect.top, greaterThanOrEqualTo(-0.5), reason: '$finder top');
  expect(
    rect.right,
    lessThanOrEqualTo(device.logicalSize.width + 0.5),
    reason: '$finder right on ${device.name}',
  );
  expect(
    rect.bottom,
    lessThanOrEqualTo(device.logicalSize.height + 0.5),
    reason: '$finder bottom on ${device.name}',
  );
}
