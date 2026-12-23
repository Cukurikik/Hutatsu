import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/app_badge_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';

AppBadgeService svc(List<int> calls) => AppBadgeService(
      unseenCount: () => 5,
      platformUpdate: (count) async => calls.add(count),
      platform: const PlatformInfo.android(),
      isAppleTvDevice: () => false,
    );

AppBadgeGateContext gate({
  bool identityLoaded = true,
  bool isIncognito = false,
  bool adultToggle18 = false,
  bool unseenMayIncludeAdultContent = false,
  String profileScope = 'profile-a',
}) =>
    AppBadgeGateContext(
      identityLoaded: identityLoaded,
      isIncognito: isIncognito,
      adultToggle18: adultToggle18,
      unseenMayIncludeAdultContent: unseenMayIncludeAdultContent,
      profileScope: profileScope,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('siklus117 seam badge plugin tanpa gate Kids', () async {
    final calls = <int>[];
    // Konteks terbuka lolos sync tanpa field Kids.
    final open = await svc(calls).sync(gate());
    expect(open.suppression, isNull);
    expect(open.outcome, AppBadgeOutcome.requested);
    expect(calls, [5]);
    // Identity/scope/incognito/adult-hidden fail-closed utuh.
    expect(
      (await svc(<int>[]).sync(gate(identityLoaded: false))).suppression,
      AppBadgeSuppression.identityNotLoaded,
    );
    expect(
      (await svc(<int>[]).sync(gate(profileScope: '  '))).suppression,
      AppBadgeSuppression.identityNotLoaded,
    );
    expect(
      (await svc(<int>[]).sync(gate(isIncognito: true))).suppression,
      AppBadgeSuppression.incognito,
    );
    expect(
      (await svc(<int>[]).sync(gate(unseenMayIncludeAdultContent: true)))
          .suppression,
      AppBadgeSuppression.adultContentHidden,
    );
    final adultCalls = <int>[];
    final adult = await svc(adultCalls).sync(
      gate(unseenMayIncludeAdultContent: true, adultToggle18: true),
    );
    expect(adult.outcome, AppBadgeOutcome.requested);
    expect(adultCalls, [5]);
    final source =
        File('lib/core/notify/app_badge_service.dart').readAsStringSync();
    expect(source.contains('isKids'), isFalse);
    expect(source.contains('kidsProfile'), isFalse);
  });
}
