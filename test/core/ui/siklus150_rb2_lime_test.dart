import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

void main() {
  test('siklus150 format Cf chars in hero identity get no tag', () {
    for (final cp in [
      0x200c, 0x200d, 0x00ad, 0x061c, 0x206a, 0xfff9, 0xe0001, 0x13430,
    ]) {
      final s = String.fromCharCode(cp);
      expect(posterHeroTag(surface: 'rail', id: 'a${s}b'), isNull,
          reason: 'U+${cp.toRadixString(16)}');
      expect(posterHeroTag(surface: 'ra${s}il', id: '42'), isNull,
          reason: 'surface U+${cp.toRadixString(16)}');
    }
    expect(posterHeroTag(surface: 'rail', id: 'abc-123'),
        'poster:rail:abc-123');
  });

  testWidgets('siklus150 Cf tags mount no Hero and claim nothing',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            PosterHero(tag: 'x\u200Cy', child: Text('a')),
            SharedPoster(tag: 'x\u200Dy', child: Text('b')),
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
