// Siklus163: tag string langsung PosterHero/SharedPoster dulu
// bypass fail-closed posterHeroTag siklus161-162: regional-
// indicator ganjil dan mark/skin tanpa basis mount Hero dan
// klaim SharedPoster. Flag pair, e+acute dan plain sah persis.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';
void main() {
  testWidgets('siklus163 corrupt direct tag mounts no hero', (t) async {
    for (final tag in ['\u{1F1E6}', '\u0301abc', 'a \u{1F3FD}', 'a \u20E3']) {
      await t.pumpWidget(
          MaterialApp(home: PosterHero(tag: tag, child: const SizedBox())));
      expect(find.byType(Hero), findsNothing,
          reason: 'PosterHero ${tag.codeUnits}');
      await t.pumpWidget(
          MaterialApp(home: SharedPoster(tag: tag, child: const SizedBox())));
      expect(find.byType(Hero), findsNothing,
          reason: 'SharedPoster ${tag.codeUnits}');
      expect(SharedPoster.claimCountForTest, 0);
      await t.pumpWidget(const SizedBox());
    }
  });
  testWidgets('siklus163 based direct tag still flies exact', (t) async {
    for (final tag in ['\u{1F1EF}\u{1F1F5}', 'e\u0301', 'plain']) {
      await t.pumpWidget(
          MaterialApp(home: PosterHero(tag: tag, child: const SizedBox())));
      expect(find.byType(Hero), findsOneWidget,
          reason: 'PosterHero ${tag.codeUnits}');
      await t.pumpWidget(
          MaterialApp(home: SharedPoster(tag: tag, child: const SizedBox())));
      expect(find.byType(Hero), findsOneWidget,
          reason: 'SharedPoster ${tag.codeUnits}');
      await t.pumpWidget(const SizedBox());
    }
  });
}
