// Siklus162: combining mark/skin-tone/keycap tanpa basis dulu
// mencetak posterHeroTag utuh di id dan surface. Fail-closed sama
// regional-indicator ganjil siklus161; e+acute, emoji+skin,
// keycap berdigit dan flag pair sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';
void main() {
  test('siklus162 baseless mark skin keycap get no hero tag', () {
    for (final s in ['\u0301abc', 'a \u0301', '\u{1F3FD}abc', 'a \u{1F3FB}', '\u20E3abc', 'a \u20E3']) {
      expect(posterHeroTag(surface: 'home', id: s), isNull,
          reason: s.codeUnits.toString());
      expect(posterHeroTag(surface: s, id: '1'), isNull,
          reason: s.codeUnits.toString());
    }
  });
  test('siklus162 based mark skin keycap flag stay exact', () {
    expect(posterHeroTag(surface: 'home', id: 'e\u0301'), 'poster:home:e\u0301');
    expect(posterHeroTag(surface: 'home', id: '\u{1F44D}\u{1F3FD}'),
        'poster:home:\u{1F44D}\u{1F3FD}');
    expect(posterHeroTag(surface: 'home', id: '1\u20E3'), 'poster:home:1\u20E3');
    expect(posterHeroTag(surface: 'home', id: '\u{1F1EF}\u{1F1F5}'),
        'poster:home:\u{1F1EF}\u{1F1F5}');
    expect(posterHeroTag(surface: 'home', id: 'plain'), 'poster:home:plain');
  });
}
