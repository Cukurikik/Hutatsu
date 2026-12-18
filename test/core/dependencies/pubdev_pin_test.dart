import "dart:io";

import "package:flutter_test/flutter_test.dart";

String? lockVersion(String lock, String package) {
  final lines = lock.split("\n");
  var inPackage = false;
  for (final line in lines) {
    if (line == "  $package:") inPackage = true;
    if (inPackage && line != "  $package:" && line.startsWith("    version: ")) {
      return line.split("\"")[1];
    }
    if (inPackage && line != "  $package:" && line.startsWith("  ") && !line.startsWith("    ")) {
      return null;
    }
  }
  return null;
}

void main() {
  test("pub.dev ronde 2 pins stay exact and resolved in lockfile", () {
    final pubspec = File("pubspec.yaml").readAsStringSync();
    final lock = File("pubspec.lock").readAsStringSync();

    // firebase_remote_config 7.2.0 requires firebase_core ^5.1.0, outside
    // this repo Firebase core-4 family; 6.5.5 is the exact F3 pin that
    // already merged. connectivity_plus 7.3.2 requires dbus ^0.8.0 via
    // nm, conflicting with flutter_local_notifications dbus ^0.7.8, so
    // 7.3.1 is the exact pin that resolves. Both are BSD-3-Clause.
    expect(pubspec, contains("  firebase_remote_config: 6.5.5"));
    expect(pubspec, contains("  connectivity_plus: 7.3.1"));
    expect(pubspec, isNot(contains("firebase_remote_config: ^")));
    expect(pubspec, isNot(contains("connectivity_plus: ^")));
    expect(lockVersion(lock, "firebase_remote_config"), "6.5.5");
    expect(lockVersion(lock, "connectivity_plus"), "7.3.1");
    expect(lockVersion(lock, "firebase_core"), "4.12.1");
    // Root cause of the 7.3.1 pin: dbus must stay on the 0.7 line.
    expect(lockVersion(lock, "dbus")?.startsWith("0.7."), isTrue);
  });

  test("pub.dev ronde 4 flutter_lyric pin stays exact in lockfile", () {
    final pubspec = File("pubspec.yaml").readAsStringSync();
    final lock = File("pubspec.lock").readAsStringSync();

    // flutter_lyric 4.1.0 (MIT) is pure Dart/Flutter: its only
    // runtime dependency is the Flutter SDK, it ships no native
    // code, so the universal 4-ABI APK is unaffected. It is
    // reached only through the Echo lyric-view adapter, which
    // re-checks the Kids/incognito/NSFW gate before display.
    expect(pubspec, contains("  flutter_lyric: 4.1.0"));
    expect(pubspec, isNot(contains("flutter_lyric: ^")));
    expect(lockVersion(lock, "flutter_lyric"), "4.1.0");
  });
}
