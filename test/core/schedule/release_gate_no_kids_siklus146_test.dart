import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/models/release_schedule.dart";

void main() {
  test("siklus146 release gate carries no Kids leg", () {
    final src = File("lib/core/models/release_schedule.dart").readAsStringSync();
    expect(src.contains("isKids"), isFalse);
    final detail =
        File("lib/features/detail/detail_release_schedule.dart")
            .readAsStringSync();
    expect(detail.contains("isKids"), isFalse);
    expect(detail.contains("activeProfile.isKids"), isFalse);
  });

  test("siklus146 identity and incognito still fail-closed", () {
    ReleaseGate gate({
      bool signedIn = true,
      bool profileLoaded = true,
      bool incognito = false,
    }) => ReleaseGate(
      signedIn: signedIn,
      profileLoaded: profileLoaded,
      incognito: incognito,
      isAdult: false,
    );
    expect(gate().canSubscribe, isTrue);
    expect(gate(signedIn: false).canSubscribe, isFalse);
    expect(gate(profileLoaded: false).canSubscribe, isFalse);
    expect(gate(incognito: true).canSubscribe, isFalse);
    expect(gate(signedIn: false).canShow, isTrue);
    final detail =
        File("lib/features/detail/detail_release_schedule.dart")
            .readAsStringSync();
    expect(detail.contains("isLoadedForCurrentUser"), isTrue);
    expect(detail.contains("IncognitoMode.on"), isTrue);
  });
}
