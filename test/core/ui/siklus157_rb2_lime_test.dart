import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

void main() {
  test('siklus157 unassigned tag-plane wedges get no tag', () {
    for (final cp in [0xe0080, 0xe00ff, 0xe01f0, 0xe0fff]) {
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
    expect(posterHeroTag(surface: 'rail', id: 'a\u00A0b'),
        'poster:rail:a\u00A0b');
    expect(posterHeroTag(surface: 'rail', id: 'cafe\u0301'),
        'poster:rail:cafe\u0301');
  });

  testWidgets('siklus157 junk tags mount no Hero', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            PosterHero(tag: 'x${String.fromCharCode(0xe0080)}y', child: const Text('a')),
            SharedPoster(tag: 'x${String.fromCharCode(0xe01f0)}y', child: const Text('b')),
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
