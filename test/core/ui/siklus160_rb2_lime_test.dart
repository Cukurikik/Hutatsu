import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

void main() {
  test('siklus160 private-use chars get no tag in any plane', () {
    // BMP PUA plus both supplementary private-use planes, at
    // both boundaries of each range.
    for (final cp in [
      0xe000,
      0xe001,
      0xf8ff,
      0xf0000,
      0xffffd,
      0x100000,
      0x10fffd,
    ]) {
      final s = String.fromCharCode(cp);
      expect(posterHeroTag(surface: 'rail', id: 'a${s}b'), isNull,
          reason: 'id U+${cp.toRadixString(16)}');
      expect(posterHeroTag(surface: 'ra${s}il', id: '42'), isNull,
          reason: 'surface U+${cp.toRadixString(16)}');
    }
  });

  test('siklus160 legitimate identities stay exact', () {
    expect(posterHeroTag(surface: 'rail', id: 'abc-123'),
        'poster:rail:abc-123');
    expect(posterHeroTag(surface: 'rail', id: 'a\u{1F600}b'),
        'poster:rail:a\u{1F600}b');
    // Assigned neighbours of the PUA ranges are real characters:
    // Hangul jamo below U+E000, CJK compatibility ideograph
    // above U+F8FF, CJK extension ideograph in plane 2.
    expect(posterHeroTag(surface: 'rail', id: 'a\u{D7FF}b'),
        'poster:rail:a\u{D7FF}b');
    expect(posterHeroTag(surface: 'rail', id: 'a\u{F900}b'),
        'poster:rail:a\u{F900}b');
    expect(posterHeroTag(surface: 'rail', id: 'a\u{20000}b'),
        'poster:rail:a\u{20000}b');
  });

  testWidgets('siklus160 PUA tags mount no Hero', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            PosterHero(tag: 'x\uE000y', child: Text('a')),
            SharedPoster(tag: 'x\u{F0000}y', child: Text('b')),
          ],
        ),
      ),
    );
    expect(find.byType(Hero), findsNothing);
    expect(SharedPoster.claimCountForTest, 0);
    await tester.pumpWidget(
      const MaterialApp(
        home: SharedPoster(tag: 'poster:rail:42', child: Text('c')),
      ),
    );
    expect(find.byType(Hero), findsOneWidget);
    expect(SharedPoster.claimCountForTest, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(SharedPoster.claimCountForTest, 0);
  });
}
