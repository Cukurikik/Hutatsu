import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/ui/spoiler_shield.dart";

void main() {
  test("siklus145 spoiler shield reveal gate carries no Kids leg", () {
    final src = File("lib/core/ui/spoiler_shield.dart").readAsStringSync();
    expect(src.contains("isKids"), isFalse);
    expect(src.contains("activeProfile.isKids"), isFalse);
    final appearance =
        File("lib/features/settings/appearance_screen.dart")
            .readAsStringSync();
    expect(appearance.contains("spoilerShieldNow(isAdultTitle"), isFalse);
  });

  test("siklus145 identity still fail-closed for reveal and toggle", () {
    expect(spoilerShieldCanReveal(identityLoaded: true), isTrue);
    expect(spoilerShieldCanReveal(identityLoaded: false), isFalse);
    expect(spoilerShieldCanToggle(identityLoaded: true), isTrue);
    expect(spoilerShieldCanToggle(identityLoaded: false), isFalse);
    final src = File("lib/core/ui/spoiler_shield.dart").readAsStringSync();
    expect(src.contains("isLoadedForCurrentUser"), isTrue);
    expect(src.contains("IncognitoMode.on"), isTrue);
  });
}
