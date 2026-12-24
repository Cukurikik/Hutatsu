import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

void main() {
  test('siklus149 bidi/format chars in hero identity get no tag', () {
    expect(posterHeroTag(surface: 'rail\u202Ex', id: '42'), isNull);
    expect(posterHeroTag(surface: 'rail', id: '4\u20662'), isNull);
    expect(posterHeroTag(surface: 'ra\u200Bil', id: '42'), isNull);
    expect(posterHeroTag(surface: 'ra\uFEFFil', id: '42'), isNull);
    expect(posterHeroTag(surface: 'rail', id: '42'), 'poster:rail:42');
  });

  testWidgets('siklus149 bidi tags mount no Hero and claim nothing',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            PosterHero(tag: 'x\u202Ey', child: Text('a')),
            SharedPoster(tag: 'x\u200By', child: Text('b')),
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
