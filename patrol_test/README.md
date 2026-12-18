# Patrol E2E tests

Patrol 4.11.0 (Apache-2.0, dev-only) smoke tests. They run on a device
or emulator, not under `flutter test`.

## Run locally (Android emulator/device)

```console
dart pub global activate patrol_cli 4.10.0
patrol test --target patrol_test/boot_smoke_test.dart
```

`patrol_cli` >= 4.7.0 pairs with `patrol` >= 4.9.0 per the CLI's own
compatibility table; 4.10.0 is the latest stable CLI. The nightly CI
workflow (`.github/workflows/patrol-nightly.yml`) runs the same command
on an emulator, schedule + manual dispatch only.

## Safety contract

- Tests pump only the production boot splash seam
  (`BootSplashApp` + `BootProgressController`). No real app boot, no
  DI, no network, no storage, no credentials, no profiles, no content.
- Kids/incognito/identity gates are untouched; the splash carries no
  user data. Nothing sensitive may be added to these tests or logs.
- `.patrol.env` (dart-defines, often secrets) and the generated
  `test_bundle.dart` are gitignored; keep them that way.

## iOS

`ios/RunnerUITests/RunnerUITests.m` and the Podfile `RunnerUITests`
target are in place, but the Xcode UI-testing target itself must be
created once in Xcode (it was not hand-edited into `project.pbxproj`
from a machine without Xcode):

1. Open `ios/Runner.xcworkspace`, add a UI Testing Bundle target named
   `RunnerUITests` with bundle id `com.hutatsu.app.RunnerUITests`,
   test target `Runner`.
2. Replace the generated `RunnerUITests.swift` with the committed
   `RunnerUITests.m`.
3. Run `pod install` in `ios/`, then
   `patrol test --target patrol_test/boot_smoke_test.dart` on a
   simulator.
