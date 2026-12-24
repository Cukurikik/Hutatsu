import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/ui/motion_system.dart";

void main() {
  test("siklus141 colon in surface or id cannot collide", () {
    final colonSurface = posterHeroTag(surface: "a:b", id: "c");
    final colonId = posterHeroTag(surface: "a", id: "b:c");
    expect(colonSurface, isNotNull);
    expect(colonId, isNotNull);
    expect(colonSurface, isNot(colonId));
  });

  test("siklus141 plain tag unchanged and percent cannot forge escape", () {
    expect(posterHeroTag(surface: "anilist", id: "42"), "poster:anilist:42");
    expect(
      posterHeroTag(surface: "a%3Ab", id: "c"),
      isNot(posterHeroTag(surface: "a:b", id: "c")),
    );
    expect(posterHeroTag(surface: "  ", id: "42"), isNull);
  });
}
