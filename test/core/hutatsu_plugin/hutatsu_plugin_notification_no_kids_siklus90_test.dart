import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

HutatsuPluginGateContext ctx({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
}) =>
    HutatsuPluginGateContext(
      identityLoaded: identityLoaded,
      isKids: isKids,
      isIncognito: isIncognito,
      adultToggle18: false,
      currentAppVersion: '2.3.7',
      approvedCapabilities: const {
        HutatsuPluginCapability.notificationPolicyProvide,
      },
    );

final policy = HutatsuNotificationPolicy(
  triggers: [HutatsuNotificationTrigger.episodeRelease],
  quietHoursEnabled: false,
  quietStartMinuteOfDay: 0,
  quietEndMinuteOfDay: 0,
  maxPerDay: 4,
  minIntervalMinutes: 30,
  maxPerTitlePerDay: 2,
  maxEventAgeHours: 48,
  titleVisibility: HutatsuNotificationTitleVisibility.titleAllowed,
  grouping: HutatsuNotificationGrouping.individual,
  maxBatchItems: 1,
);

HutatsuNotificationPlan plan(
  HutatsuPluginGateContext context, {
  bool optedIn = true,
  bool adult = false,
}) =>
    hutatsuPluginPlanNotifications(
      context,
      policy,
      currentScope: 'akun-a:profil-1',
      optedInForProfile: optedIn,
      events: [
        HutatsuNotificationEvent(
          eventId: 'ev-1',
          ownerScope: 'akun-a:profil-1',
          titleKey: 'judul-1',
          trigger: HutatsuNotificationTrigger.episodeRelease,
          isAdult: adult,
          ageMinutes: 10,
        ),
      ],
      userLimits: const HutatsuNotificationUserLimits(
        maxPerDay: 10,
        minIntervalMinutes: 0,
        quietHoursEnabled: false,
        quietStartMinuteOfDay: 0,
        quietEndMinuteOfDay: 0,
      ),
      localMinuteOfDay: 12 * 60,
      sentToday: 0,
    );

void main() {
  test('siklus90 seam notification nol gate Kids, sisa utuh', () {
    final src = File(
      'lib/core/hutatsu_plugin/notification/'
      'hutatsu_plugin_notification.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuNotificationPlanBlock.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );
    expect(
      HutatsuNotificationPolicyPrepareReject.values
          .map((e) => e.name),
      isNot(contains('kidsProfile')),
    );

    // Konteks umur tidak memblokir planner.
    final planned = plan(ctx(isKids: true));
    expect(planned.isBlocked, isFalse);
    expect(planned.deliver.single.eventId, 'ev-1');

    // Incognito/identitas/opt-in/NSFW tetap fail-closed
    // pada konteks itu.
    expect(
      plan(ctx(isKids: true, isIncognito: true)).block,
      HutatsuNotificationPlanBlock.incognito,
    );
    expect(
      plan(ctx(isKids: true, identityLoaded: false)).block,
      HutatsuNotificationPlanBlock.identityNotLoaded,
    );
    expect(
      plan(ctx(isKids: true), optedIn: false).block,
      HutatsuNotificationPlanBlock.notOptedIn,
    );
    final adult = plan(ctx(isKids: true), adult: true);
    expect(adult.deliver, isEmpty);
    expect(
      adult.deferred.single.reason,
      HutatsuNotificationDeferReason.adultNotAllowed,
    );
  });
}
