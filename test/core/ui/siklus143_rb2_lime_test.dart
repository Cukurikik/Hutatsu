import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

void main() {
  testWidgets('siklus143 padded tags normalize to the plain tag',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              PosterHero(
                tag: ' x ',
                child: SizedBox(width: 10, height: 10),
              ),
              SharedPoster(
                tag: ' y ',
                child: SizedBox(width: 10, height: 10),
              ),
              SharedPoster(
                tag: 'y',
                child: SizedBox(width: 10, height: 10),
              ),
            ],
          ),
        ),
      ),
    );
    final heroes = find
        .byType(Hero)
        .evaluate()
        .map((e) => (e.widget as Hero).tag)
        .toList();
    // Padded duplicates share the plain identity: one claim for 'y',
    // so the plain duplicate renders without a second Hero.
    expect(heroes, ['x', 'y']);
    expect(SharedPoster.claimCountForTest, 1);
  });

  testWidgets('siklus143 plain and blank tags unchanged', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              PosterHero(
                tag: 'poster:home:42',
                child: SizedBox(width: 10, height: 10),
              ),
              SharedPoster(
                tag: '  ',
                child: SizedBox(width: 10, height: 10),
              ),
            ],
          ),
        ),
      ),
    );
    final heroes = find
        .byType(Hero)
        .evaluate()
        .map((e) => (e.widget as Hero).tag)
        .toList();
    expect(heroes, ['poster:home:42']);
    expect(SharedPoster.claimCountForTest, 0);
  });
}
