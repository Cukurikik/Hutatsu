import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

void main() {
  test('siklus156 Mongolian free variation selectors get no tag', () {
    for (final cp in [0x180b, 0x180c, 0x180d, 0x180f]) {
      final s = String.fromCharCode(cp);
      expect(posterHeroTag(surface: 'rail', id: 'a${s}b'), isNull,
          reason: 'U+${cp.toRadixString(16)}');
      expect(posterHeroTag(surface: 'ra${s}il', id: '42'), isNull,
          reason: 'surface U+${cp.toRadixString(16)}');
    }
    expect(posterHeroTag(surface: 'rail', id: 'abc-123'),
        'poster:rail:abc-123');
    expect(posterHeroTag(surface: 'rail', id: 'a\u{1F600}b'),
        'poster:rail:a\u{1F600}b');
    // Legitimate spaces (NBSP, ideographic, em space) and a
    // combining mark stay exactly as they are.
    expect(posterHeroTag(surface: 'rail', id: 'a\u00A0b'),
        'poster:rail:a\u00A0b');
    expect(posterHeroTag(surface: 'rail', id: 'a\u3000b'),
        'poster:rail:a\u3000b');
    expect(posterHeroTag(surface: 'rail', id: 'a\u2003b'),
        'poster:rail:a\u2003b');
    expect(posterHeroTag(surface: 'rail', id: 'cafe\u0301'),
        'poster:rail:cafe\u0301');
  });

  testWidgets('siklus156 junk tags mount no Hero', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            PosterHero(tag: 'x\u180By', child: Text('a')),
            SharedPoster(tag: 'x\u180Fy', child: Text('b')),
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
