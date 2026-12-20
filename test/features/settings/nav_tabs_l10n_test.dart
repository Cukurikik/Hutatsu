// L10n sapu permukaan Navigation bar settings (nav_tabs_screen):
// seluruh label gaya/kaca cair/perilaku/visibilitas/tint yang dulu
// hardcoded Inggris kini dari ARB 12 bahasa.
import 'dart:io';

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  test('23 kunci nav bar non-kosong di 12 lokal + placeholder persen', () {
    const locales = [
      Locale('ar'),
      Locale('de'),
      Locale('en'),
      Locale('es'),
      Locale('fr'),
      Locale('id'),
      Locale('it'),
      Locale('ja'),
      Locale('pt'),
      Locale('tr'),
      Locale('zh'),
      Locale('zh', 'TW'),
    ];
    for (final locale in locales) {
      final l = lookupAppLocalizations(locale);
      final values = [
        l.navStyleSection,
        l.navStyleDock,
        l.navStyleLiquidGlass,
        l.navGlassQualitySection,
        l.navGlassQualityPremium,
        l.navGlassQualityStandard,
        l.navGlassQualityPremiumSubtitle,
        l.navGlassQualityStandardSubtitle,
        l.navGlassBlurBackground,
        l.navGlassBlurBackgroundSubtitle,
        l.navLiquidBehavior,
        l.navKeepExpanded,
        l.navKeepExpandedSubtitle,
        l.navNavbarVisibility,
        l.navVisibilityOffDefault,
        l.navVisibilityOff,
        l.navVisibilitySubtitle,
        l.navChangeContentMode,
        l.navGlassTint,
        l.navGlassTintSubtitle,
        l.navGlassTintWhite,
        l.navGlassTintBlack,
        l.navGlassTintBlackPercent(65),
      ];
      expect(values, hasLength(23), reason: '$locale');
      for (final v in values) {
        expect(v.trim(), isNotEmpty, reason: '$locale: $v');
      }
      expect(l.navGlassTintBlackPercent(65), contains('65'),
          reason: '$locale placeholder persen');
    }
  });

  test('resolusi Indonesia dan Jepang bukan Inggris', () {
    final id = lookupAppLocalizations(const Locale('id'));
    expect(id.navStyleSection, 'Gaya navigasi');
    expect(id.navKeepExpanded, 'Jaga navigasi tetap terbuka');
    expect(id.navVisibilityOffDefault, 'Mati (bawaan)');
    final ja = lookupAppLocalizations(const Locale('ja'));
    expect(ja.navGlassQualitySection, 'ガラスの品質');
    expect(ja.navGlassTintWhite, '白');
    expect(ja.navGlassTintBlack, '黒');
  });

  test('guard: nol label Inggris hardcoded di nav_tabs_screen', () {
    final src =
        File('lib/features/settings/nav_tabs_screen.dart').readAsStringSync();
    for (final label in [
      'Navigation style',
      'Liquid glass',
      'Glass quality',
      'Blur background',
      'Navigation behaviour',
      'Keep navigation expanded',
      'Navbar visibility',
      'Off (default)',
      'Change content mode',
      'Most detailed glass effect',
      'Glass tint',
      'black tint',
    ]) {
      expect(src, isNot(contains("'$label'")), reason: label);
      expect(src, isNot(contains(label)), reason: label);
    }
  });

}
