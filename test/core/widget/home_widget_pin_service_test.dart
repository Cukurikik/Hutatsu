import 'package:flutter_test/flutter_test.dart';
import 'package:home_widget/home_widget.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/widget/home_widget_pin_service.dart';

void main() {
  group('HomeWidgetPinService.requestPin', () {
    HomeWidgetPinService service({
      bool identityLoaded = true,
      bool isKids = false,
      bool incognito = false,
      PlatformInfo? platform,
      bool isTv = false,
      bool? supported = true,
      List<String>? requested,
      bool throwOnSupport = false,
      bool throwOnRequest = false,
      void Function()? onSupport,
    }) {
      return HomeWidgetPinService(
        identityLoaded: () => identityLoaded,
        isKids: () => isKids,
        incognito: () => incognito,
        platform: platform ?? const PlatformInfo.android(),
        isTv: () => isTv,
        pinSupported: () async {
          onSupport?.call();
          if (throwOnSupport) throw StateError('launcher gone');
          return supported;
        },
        pinRequest: (name) async {
          if (throwOnRequest) throw StateError('launcher gone');
          requested?.add(name);
        },
        installed: () async => const [],
      );
    }

    test('pins the wide Continue widget by qualified name only', () async {
      final requested = <String>[];
      final result = await service(requested: requested).requestPin();
      expect(result, HomeWidgetPinResult.requested);
      expect(requested, ['com.hutatsu.app.ContinueWidgetWide']);
    });

    test('small target pins the small provider', () async {
      final requested = <String>[];
      final result = await service(
        requested: requested,
      ).requestPin(HomeWidgetPinTarget.small);
      expect(result, HomeWidgetPinResult.requested);
      expect(requested, ['com.hutatsu.app.ContinueWidgetSmall']);
    });

    test('Kids, incognito and unloaded identity are gated, '
        'plugin untouched', () async {
      var supportCalls = 0;
      for (final s in [
        service(isKids: true, onSupport: () => supportCalls++),
        service(incognito: true, onSupport: () => supportCalls++),
        service(identityLoaded: false, onSupport: () => supportCalls++),
      ]) {
        expect(await s.requestPin(), HomeWidgetPinResult.gated);
      }
      expect(supportCalls, 0);
    });

    test('gate flip during launcher check re-gates before pin', () async {
      var kids = false;
      final requested = <String>[];
      final s = HomeWidgetPinService(
        identityLoaded: () => true,
        isKids: () => kids,
        incognito: () => false,
        platform: const PlatformInfo.android(),
        pinSupported: () async {
          kids = true;
          return true;
        },
        pinRequest: (name) async => requested.add(name),
        installed: () async => const [],
      );
      expect(await s.requestPin(), HomeWidgetPinResult.gated);
      expect(requested, isEmpty);
    });

    test('iOS and TV are honestly unsupported, plugin untouched', () async {
      var calls = 0;
      HomeWidgetPinService make(PlatformInfo platform, {bool tv = false}) {
        return HomeWidgetPinService(
          identityLoaded: () => true,
          isKids: () => false,
          incognito: () => false,
          platform: platform,
          isTv: () => tv,
          pinSupported: () async {
            calls++;
            return true;
          },
          pinRequest: (_) async => calls++,
          installed: () async => const [],
        );
      }

      expect(
        await make(const PlatformInfo.ios()).requestPin(),
        HomeWidgetPinResult.unsupportedPlatform,
      );
      expect(
        await make(const PlatformInfo.android(), tv: true).requestPin(),
        HomeWidgetPinResult.unsupportedPlatform,
      );
      expect(calls, 0);
      expect(make(const PlatformInfo.ios()).pinOffered, isFalse);
      expect(make(const PlatformInfo.android()).pinOffered, isTrue);
      expect(make(const PlatformInfo.android(), tv: true).pinOffered, isFalse);
    });

    test('unsupported launcher and plugin failures are honest', () async {
      expect(
        await service(supported: false).requestPin(),
        HomeWidgetPinResult.unsupportedLauncher,
      );
      expect(
        await service(supported: null).requestPin(),
        HomeWidgetPinResult.unsupportedLauncher,
      );
      expect(
        await service(throwOnSupport: true).requestPin(),
        HomeWidgetPinResult.failed,
      );
      expect(
        await service(throwOnRequest: true).requestPin(),
        HomeWidgetPinResult.failed,
      );
    });
  });

  group('HomeWidgetPinService.installedContinueCount', () {
    HomeWidgetPinService service({
      bool isKids = false,
      PlatformInfo? platform,
      List<HomeWidgetInfo> widgets = const [],
      bool throwOnInstalled = false,
    }) {
      return HomeWidgetPinService(
        identityLoaded: () => true,
        isKids: () => isKids,
        incognito: () => false,
        platform: platform ?? const PlatformInfo.android(),
        pinSupported: () async => true,
        pinRequest: (_) async {},
        installed: () async {
          if (throwOnInstalled) throw StateError('gone');
          return widgets;
        },
      );
    }

    test('counts only the allowlisted Android providers', () async {
      final count = await service(
        widgets: [
          HomeWidgetInfo(
            androidClassName: 'com.hutatsu.app.ContinueWidgetWide',
          ),
          HomeWidgetInfo(
            androidClassName: 'com.hutatsu.app.ContinueWidgetSmall',
          ),
          HomeWidgetInfo(androidClassName: 'com.other.app.Widget'),
          HomeWidgetInfo(),
        ],
      ).installedContinueCount();
      expect(count, 2);
    });

    test('counts the shortClassName form the plugin really returns',
        () async {
      // home_widget 0.11.0 Android reports
      // ComponentName.shortClassName: '.ContinueWidgetWide' for a
      // provider in the application package. Counting only the
      // fully qualified name showed zero on real devices.
      final count = await service(
        widgets: [
          HomeWidgetInfo(androidClassName: '.ContinueWidgetWide'),
          HomeWidgetInfo(androidClassName: '.ContinueWidgetSmall'),
          HomeWidgetInfo(androidClassName: '.ContinueWidgetWide'),
        ],
      ).installedContinueCount();
      expect(count, 3);
    });

    test('lookalike class names never count', () async {
      final count = await service(
        widgets: [
          HomeWidgetInfo(
            androidClassName: 'com.other.app.ContinueWidgetWide',
          ),
          HomeWidgetInfo(androidClassName: '.ContinueWidgetWideEvil'),
          HomeWidgetInfo(androidClassName: 'ContinueWidgetWide'),
          HomeWidgetInfo(androidClassName: '.OtherWidget'),
        ],
      ).installedContinueCount();
      expect(count, 0);
    });

    test('counts the iOS Continue kind, ignores others', () async {
      final count = await service(
        platform: const PlatformInfo.ios(),
        widgets: [
          HomeWidgetInfo(iOSKind: 'HutatsuContinueWidget'),
          HomeWidgetInfo(iOSKind: 'HutatsuLiveActivity'),
        ],
      ).installedContinueCount();
      expect(count, 1);
    });

    test('gated, unsupported and failure are unknown, never zero', () async {
      expect(
        await service(isKids: true).installedContinueCount(),
        isNull,
      );
      expect(
        await service(platform: const PlatformInfo.linux())
            .installedContinueCount(),
        isNull,
      );
      expect(
        await service(throwOnInstalled: true).installedContinueCount(),
        isNull,
      );
      expect(await service().installedContinueCount(), 0);
    });
  });
}
