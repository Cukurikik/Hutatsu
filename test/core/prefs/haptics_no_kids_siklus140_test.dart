import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/prefs/haptics.dart";
import "package:hutatsu/core/privacy/incognito_mode.dart";

void main() {
  setUp(AppHaptics.resetForTest);
  tearDown(() {
    AppHaptics.resetForTest();
    IncognitoMode.notifier.value = false;
  });

  test("siklus140 haptics gate carries no Kids leg", () {
    final src = File("lib/core/prefs/haptics.dart").readAsStringSync();
    expect(src.contains("isKids"), isFalse);
    expect(src.contains("Kids"), isFalse);
  });

  test("siklus140 injector haptics wiring carries no Kids leg", () {
    final src = File("lib/core/di/injector.dart").readAsStringSync();
    expect(
      src.contains(
        "isKids: () => sl<ViewerProfileStore>().activeProfile.isKids",
      ),
      isFalse,
    );
  });

  test("siklus140 identity and incognito still fail-closed", () async {
    final fired = <String>[];
    AppHaptics.debugSink = fired.add;
    await AppHaptics.selectionClick();
    IncognitoMode.notifier.value = true;
    await AppHaptics.selectionClick();
    expect(fired, isEmpty);
  });
}
