import "dart:io";

import "package:flutter_test/flutter_test.dart";

void main() {
  test("siklus143 lifecycle resume gate carries no Kids leg", () {
    final src =
        File("lib/core/boot/app_lifecycle_controller.dart")
            .readAsStringSync();
    expect(src.contains("isKids"), isFalse);
    expect(src.contains("activeProfile.isKids"), isFalse);
  });

  test("siklus143 identity incognito still fail-closed", () {
    final src =
        File("lib/core/boot/app_lifecycle_controller.dart")
            .readAsStringSync();
    expect(src.contains("isLoadedForCurrentUser"), isTrue);
    expect(src.contains("!IncognitoMode.on"), isTrue);
    expect(src.contains("recoverBackgroundHlsJobs"), isTrue);
    expect(src.contains("resumeInterrupted"), isTrue);
  });
}
