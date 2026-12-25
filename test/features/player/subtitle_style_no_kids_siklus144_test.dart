import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/features/player/subtitle_style.dart";

void main() {
  test("siklus144 subtitle style write gate carries no Kids leg", () {
    for (final path in [
      "lib/features/player/subtitle_style.dart",
      "lib/features/player/ass_live_apply.dart",
      "lib/features/player/player_sheets_style.dart",
    ]) {
      final src = File(path).readAsStringSync();
      expect(src.contains("isKids"), isFalse, reason: path);
      expect(src.contains("activeProfile.isKids"), isFalse, reason: path);
    }
  });

  test("siklus144 identity incognito still fail-closed", () {
    expect(
      subtitleStyleWriteAllowed(identityLoaded: true, incognito: false),
      isTrue,
    );
    expect(
      subtitleStyleWriteAllowed(identityLoaded: false, incognito: false),
      isFalse,
    );
    expect(
      subtitleStyleWriteAllowed(identityLoaded: true, incognito: true),
      isFalse,
    );
    expect(
      subtitleStyleWriteAllowed(identityLoaded: false, incognito: true),
      isFalse,
    );
    final ass =
        File("lib/features/player/ass_live_apply.dart").readAsStringSync();
    expect(ass.contains("isLoadedForCurrentUser"), isTrue);
    expect(ass.contains("IncognitoMode.on"), isTrue);
    final sheets =
        File("lib/features/player/player_sheets_style.dart")
            .readAsStringSync();
    expect(sheets.contains("isLoadedForCurrentUser"), isTrue);
    expect(sheets.contains("IncognitoMode.on"), isTrue);
  });
}
