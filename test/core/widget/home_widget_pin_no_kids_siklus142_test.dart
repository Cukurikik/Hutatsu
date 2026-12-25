import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/platform/platform_info.dart";
import "package:hutatsu/core/widget/home_widget_pin_service.dart";

void main() {
  test("siklus142 home widget pin gate carries no Kids leg", () {
    final src =
        File("lib/core/widget/home_widget_pin_service.dart")
            .readAsStringSync();
    expect(src.contains("isKids"), isFalse);
    expect(src.contains("Kids"), isFalse);
  });

  test("siklus142 settings pin wiring carries no Kids leg", () {
    final src =
        File("lib/features/settings/settings_privacy.dart")
            .readAsStringSync();
    expect(src.contains("isKids: () =>"), isFalse);
  });

  test("siklus142 identity incognito still fail-closed", () async {
    HomeWidgetPinService make({bool loaded = true, bool incognito = false}) {
      return HomeWidgetPinService(
        identityLoaded: () => loaded,
        incognito: () => incognito,
        platform: const PlatformInfo.android(),
        pinSupported: () async => true,
        pinRequest: (_) async {},
        installed: () async => const [],
      );
    }

    expect(await make(loaded: false).requestPin(),
        HomeWidgetPinResult.gated);
    expect(await make(incognito: true).requestPin(),
        HomeWidgetPinResult.gated);
    expect(await make().requestPin(), HomeWidgetPinResult.requested);
    expect(await make(loaded: false).installedContinueCount(), isNull);
    expect(await make(incognito: true).installedContinueCount(), isNull);
    expect(await make().installedContinueCount(), 0);
  });
}
