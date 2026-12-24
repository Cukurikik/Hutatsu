import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

void main() {
  test('siklus153 variation selectors get no tag', () {
    for (final cp in [0xfe00, 0xfe0f, 0xe0100, 0xe01ef]) {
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
  });

  testWidgets('siklus153 variation selector tags mount no Hero',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            PosterHero(tag: 'x\uFE0Fy', child: Text('a')),
            SharedPoster(tag: 'x\u{E0100}y', child: Text('b')),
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
