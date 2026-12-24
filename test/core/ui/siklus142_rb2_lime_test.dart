import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/ui/motion_system.dart";

void main() {
  testWidgets("siklus142 blank hero tags mount no Hero and claim nothing",
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            PosterHero(tag: "", child: Text("a")),
            PosterHero(tag: "  ", child: Text("b")),
            SharedPoster(tag: "", child: Text("c")),
            SharedPoster(tag: " \t ", child: Text("d")),
          ],
        ),
      ),
    );
    expect(find.byType(Hero), findsNothing);
    expect(SharedPoster.claimCountForTest, 0);
    expect(find.text("a"), findsOneWidget);
    expect(find.text("d"), findsOneWidget);
  });

  testWidgets("siklus142 a real tag still flies and claims", (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SharedPoster(tag: "poster:anilist:42", child: Text("x")),
      ),
    );
    expect(find.byType(Hero), findsOneWidget);
    expect(SharedPoster.claimCountForTest, 1);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(SharedPoster.claimCountForTest, 0);
  });
}
