import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

List<int> artifact() => utf8.encode('artefak-notifikasi-1.0.0');

Map<String, dynamic> policyMap({
  Map<String, dynamic> overrides = const {},
}) {
  return {
    'triggers': ['episodeRelease', 'chapterRelease'],
    'quietHoursEnabled': true,
    'quietStartMinuteOfDay': 22 * 60,
    'quietEndMinuteOfDay': 7 * 60,
    'maxPerDay': 4,
    'minIntervalMinutes': 30,
    'maxPerTitlePerDay': 2,
    'maxEventAgeHours': 48,
    'titleVisibility': 'titleAllowed',
    'grouping': 'individual',
    'maxBatchItems': 1,
    ...overrides,
  };
}

List<int> entry({
  String id = 'contoh.notifikasi',
  String version = '1.0.0',
  String kind = 'notification',
  String runtime = 'declarative',
  List<String> hooks = const ['notificationPolicyProvide'],
  Map<String, dynamic>? policy,
  Map<String, dynamic> extra = const {},
  int schemaVersion = 1,
}) {
  return utf8.encode(
    jsonEncode({
      'schemaVersion': schemaVersion,
      'id': id,
      'version': version,
      'kind': kind,
      'runtime': runtime,
      'hooks': hooks,
      'policy': policy ?? policyMap(),
      ...extra,
    }),
  );
}

HutatsuPluginManifest manifest({
  HutatsuPluginKind kind = HutatsuPluginKind.notification,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.notificationPolicyProvide,
  ],
  bool nsfw = false,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.notifikasi',
    name: 'Contoh Notifikasi',
    version: '1.0.0',
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/notif/entry.json',
    artifactUrl: 'https://cdn.example.com/notif.zip',
    sha256: hutatsuPluginSha256Hex(artifact()),
    entrySha256: hutatsuPluginSha256Hex(entry()),
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  Set<HutatsuPluginCapability> approved = const {
    HutatsuPluginCapability.notificationPolicyProvide,
  },
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: approved,
  );
}

HutatsuNotificationPolicyPrepareResult prepare({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? manifestOverride,
  HutatsuNotificationPolicyPhase phase =
      HutatsuNotificationPolicyPhase.install,
  List<int>? entryBytes,
  String? entrySha256,
  bool omitBinding = false,
  bool enabledForProfile = false,
}) {
  final m = manifestOverride ?? manifest();
  final e = entryBytes ?? entry();
  return hutatsuPluginPrepareNotificationPolicy(
    ctx ?? context(),
    m,
    phase: phase,
    artifactBytes: artifact(),
    entryBytes: e,
    entrySha256: entrySha256 ?? hutatsuPluginSha256Hex(e),
    consentBinding: omitBinding
        ? null
        : HutatsuPluginConsentBinding.fromManifest(m),
    enabledForProfile: enabledForProfile,
  );
}

HutatsuNotificationPolicy policy({
  List<HutatsuNotificationTrigger> triggers = const [
    HutatsuNotificationTrigger.episodeRelease,
    HutatsuNotificationTrigger.chapterRelease,
  ],
  bool quietHoursEnabled = true,
  int quietStartMinuteOfDay = 22 * 60,
  int quietEndMinuteOfDay = 7 * 60,
  int maxPerDay = 4,
  int minIntervalMinutes = 30,
  int maxPerTitlePerDay = 2,
  int maxEventAgeHours = 48,
  HutatsuNotificationTitleVisibility titleVisibility =
      HutatsuNotificationTitleVisibility.titleAllowed,
  HutatsuNotificationGrouping grouping =
      HutatsuNotificationGrouping.individual,
  int maxBatchItems = 1,
}) {
  return HutatsuNotificationPolicy(
    triggers: triggers,
    quietHoursEnabled: quietHoursEnabled,
    quietStartMinuteOfDay: quietStartMinuteOfDay,
    quietEndMinuteOfDay: quietEndMinuteOfDay,
    maxPerDay: maxPerDay,
    minIntervalMinutes: minIntervalMinutes,
    maxPerTitlePerDay: maxPerTitlePerDay,
    maxEventAgeHours: maxEventAgeHours,
    titleVisibility: titleVisibility,
    grouping: grouping,
    maxBatchItems: maxBatchItems,
  );
}

HutatsuNotificationEvent event(
  String eventId, {
  String ownerScope = 'akun-a:profil-1',
  String titleKey = 'judul-1',
  HutatsuNotificationTrigger trigger =
      HutatsuNotificationTrigger.episodeRelease,
  bool isAdult = false,
  int ageMinutes = 10,
}) {
  return HutatsuNotificationEvent(
    eventId: eventId,
    ownerScope: ownerScope,
    titleKey: titleKey,
    trigger: trigger,
    isAdult: isAdult,
    ageMinutes: ageMinutes,
  );
}

HutatsuNotificationPlan plan(
  List<HutatsuNotificationEvent> events, {
  HutatsuPluginGateContext? ctx,
  HutatsuNotificationPolicy? policyOverride,
  String currentScope = 'akun-a:profil-1',
  bool optedInForProfile = true,
  HutatsuNotificationUserLimits userLimits =
      const HutatsuNotificationUserLimits(
    maxPerDay: 10,
    minIntervalMinutes: 0,
    quietHoursEnabled: false,
    quietStartMinuteOfDay: 0,
    quietEndMinuteOfDay: 0,
  ),
  int localMinuteOfDay = 12 * 60,
  int sentToday = 0,
  Map<String, int> sentTodayByTitle = const {},
  int? minutesSinceLastNotification,
}) {
  return hutatsuPluginPlanNotifications(
    ctx ?? context(),
    policyOverride ?? policy(),
    currentScope: currentScope,
    optedInForProfile: optedInForProfile,
    events: events,
    userLimits: userLimits,
    localMinuteOfDay: localMinuteOfDay,
    sentToday: sentToday,
    sentTodayByTitle: sentTodayByTitle,
    minutesSinceLastNotification: minutesSinceLastNotification,
  );
}

void main() {
  group('manifest kind/capability notifikasi', () {
    test('kind notification + capability sensitif khusus', () {
      expect(
        hutatsuPluginKindFromWire('notification'),
        HutatsuPluginKind.notification,
      );
      const cap = HutatsuPluginCapability.notificationPolicyProvide;
      expect(cap.isSensitive, isTrue);
      expect(cap.allowedKinds, {HutatsuPluginKind.notification});
      expect(hutatsuPluginMaxCapabilities, 23);
    });

    test('kind notification tanpa network/storage/show sendiri',
        () {
      for (final cap in [
        HutatsuPluginCapability.networkFetch,
        HutatsuPluginCapability.ownStorage,
        HutatsuPluginCapability.notificationShow,
      ]) {
        expect(
          cap.allowedKinds,
          isNot(contains(HutatsuPluginKind.notification)),
          reason: cap.name,
        );
      }
    });

    test('manifest notification+networkFetch ditolak parser', () {
      final raw = jsonEncode({
        'schemaVersion': 1,
        'id': 'contoh.notifikasi',
        'name': 'Contoh Notifikasi',
        'version': '1.0.0',
        'kind': 'notification',
        'capabilities': [
          'notificationPolicyProvide',
          'networkFetch',
        ],
        'entry': 'https://plugins.example.com/notif/entry.json',
        'artifact': 'https://cdn.example.com/notif.zip',
        'sha256': hutatsuPluginSha256Hex(artifact()),
        'entrySha256': hutatsuPluginSha256Hex(entry()),
        'nsfw': false,
        'minAppVersion': '2.3.0',
      });
      final result = hutatsuPluginParseManifest(raw);
      expect(result.isOk, isFalse);
      expect(
        result.reject,
        HutatsuPluginManifestReject.capabilityKindMismatch,
      );
    });
  });

  group('parse entry kebijakan', () {
    test('entry sah ter-parse immutable', () {
      final result = hutatsuPluginParseNotificationPolicyEntry(
        entry(),
        manifest(),
      );
      expect(result.isOk, isTrue);
      expect(result.policy!.maxPerDay, 4);
      expect(
        () => result.policy!.triggers
            .add(HutatsuNotificationTrigger.episodeRelease),
        throwsUnsupportedError,
      );
    });

    test('runtime non-deklaratif ditolak', () {
      for (final runtime in ['dart', 'js', 'native']) {
        final result = hutatsuPluginParseNotificationPolicyEntry(
          entry(runtime: runtime),
          manifest(),
        );
        expect(
          result.reject,
          HutatsuNotificationPolicyReject.badRuntime,
          reason: runtime,
        );
      }
    });

    test('identitas entry beda manifest ditolak', () {
      final result = hutatsuPluginParseNotificationPolicyEntry(
        entry(id: 'contoh.lain'),
        manifest(),
      );
      expect(
        result.reject,
        HutatsuNotificationPolicyReject.identityMismatch,
      );
    });

    test('pemicu di luar allowlist/duplikat/kosong ditolak', () {
      for (final triggers in [
        ['downloadDone'],
        ['episodeRelease', 'episodeRelease'],
        <String>[],
        ['https://example.com/hook'],
      ]) {
        final result = hutatsuPluginParseNotificationPolicyEntry(
          entry(policy: policyMap(overrides: {'triggers': triggers})),
          manifest(),
        );
        expect(result.isOk, isFalse, reason: '$triggers');
      }
    });

    test('field kredensial/judul/URL ditolak di kedalaman mana pun',
        () {
      for (final extra in [
        {'token': 'x'},
        {'title': 'Judul Rahasia'},
      ]) {
        final result = hutatsuPluginParseNotificationPolicyEntry(
          entry(extra: extra),
          manifest(),
        );
        expect(result.isOk, isFalse, reason: '$extra');
      }
      final nested = hutatsuPluginParseNotificationPolicyEntry(
        entry(
          policy: policyMap(overrides: {'apiKey': 'x'}),
        ),
        manifest(),
      );
      expect(
        nested.reject,
        HutatsuNotificationPolicyReject.credentialField,
      );
    });

    test('tipe menyamar dan field hilang ditolak', () {
      final asDouble = hutatsuPluginParseNotificationPolicyEntry(
        entry(policy: policyMap(overrides: {'maxPerDay': 4.0})),
        manifest(),
      );
      expect(
        asDouble.reject,
        HutatsuNotificationPolicyReject.badPolicy,
      );
      final asBool = hutatsuPluginParseNotificationPolicyEntry(
        entry(policy: policyMap(overrides: {'maxPerDay': true})),
        manifest(),
      );
      expect(asBool.isOk, isFalse);
      final missing = policyMap()..remove('maxPerDay');
      final result = hutatsuPluginParseNotificationPolicyEntry(
        entry(policy: missing),
        manifest(),
      );
      expect(
        result.reject,
        HutatsuNotificationPolicyReject.missingField,
      );
    });

    test('jam tenang tidak koheren ditolak', () {
      for (final overrides in [
        {
          'quietHoursEnabled': false,
          'quietStartMinuteOfDay': 60,
          'quietEndMinuteOfDay': 0,
        },
        {
          'quietHoursEnabled': true,
          'quietStartMinuteOfDay': 600,
          'quietEndMinuteOfDay': 600,
        },
        {
          'quietHoursEnabled': true,
          'quietStartMinuteOfDay': 1440,
          'quietEndMinuteOfDay': 60,
        },
      ]) {
        final result = hutatsuPluginParseNotificationPolicyEntry(
          entry(policy: policyMap(overrides: overrides)),
          manifest(),
        );
        expect(result.isOk, isFalse, reason: '$overrides');
      }
    });

    test('cap di luar rentang/koherensi batch ditolak', () {
      for (final overrides in [
        {'maxPerDay': 0},
        {'maxPerDay': 25},
        {'minIntervalMinutes': 1441},
        {'maxPerTitlePerDay': 5},
        {'maxBatchItems': 2},
        {'grouping': 'digest', 'maxBatchItems': 1},
        {'maxEventAgeHours': 169},
      ]) {
        final result = hutatsuPluginParseNotificationPolicyEntry(
          entry(policy: policyMap(overrides: overrides)),
          manifest(),
        );
        expect(result.isOk, isFalse, reason: '$overrides');
      }
    });

    test('hooks tanpa policyProvide / di luar manifest ditolak',
        () {
      for (final hooks in [
        ['notificationShow'],
        ['networkFetch'],
        <String>[],
        ['notificationPolicyProvide', 'notificationPolicyProvide'],
      ]) {
        final result = hutatsuPluginParseNotificationPolicyEntry(
          entry(hooks: hooks),
          manifest(),
        );
        expect(
          result.reject,
          HutatsuNotificationPolicyReject.badHooks,
          reason: '$hooks',
        );
      }
    });

    test('kunci ganda bersarang di policy ditolak', () {
      final raw = utf8.decode(entry()).replaceFirst(
        '"maxPerDay":4',
        '"maxPerDay":4,"maxPerDay":4',
      );
      final result = hutatsuPluginParseNotificationPolicyEntry(
        utf8.encode(raw),
        manifest(),
      );
      expect(
        result.reject,
        HutatsuNotificationPolicyReject.duplicateKey,
      );
    });

    test('schemaVersion boolean dan byte rusak ditolak', () {
      final raw = utf8.decode(entry()).replaceFirst(
        '"schemaVersion":1',
        '"schemaVersion":true',
      );
      final result = hutatsuPluginParseNotificationPolicyEntry(
        utf8.encode(raw),
        manifest(),
      );
      expect(
        result.reject,
        HutatsuNotificationPolicyReject.badSchemaVersion,
      );
      final badBytes = hutatsuPluginParseNotificationPolicyEntry(
        [0xff, 0xfe],
        manifest(),
      );
      expect(badBytes.isOk, isFalse);
    });
  });

  group('prepare dua fase', () {
    test('install sah menghasilkan rencana', () {
      final result = prepare();
      expect(result.isOk, isTrue);
      expect(result.plan!.pluginId, 'contoh.notifikasi');
      expect(result.plan!.policy.maxPerDay, 4);
    });

    test('load wajib opt-in per profil', () {
      final denied = prepare(
        phase: HutatsuNotificationPolicyPhase.load,
      );
      expect(
        denied.reject,
        HutatsuNotificationPolicyPrepareReject.notEnabledForProfile,
      );
      final allowed = prepare(
        phase: HutatsuNotificationPolicyPhase.load,
        enabledForProfile: true,
      );
      expect(allowed.isOk, isTrue);
    });

    test('incognito/identitas fail-closed sebelum entry, '
        'konteks umur ke gate fondasi', () {
      for (final ctx in [
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        // Entry sengaja rusak: konteks tetap alasan pertama.
        final result = prepare(
          ctx: ctx,
          entryBytes: utf8.encode('bukan json'),
        );
        expect(result.isOk, isFalse);
        expect(
          result.reject,
          isNot(
            HutatsuNotificationPolicyPrepareReject.entryInvalid,
          ),
        );
      }
    });

    test('konteks umur prepare ditolak gate fondasi saja', () {
      final result = prepare(ctx: context(isKids: true));
      expect(result.isOk, isFalse);
      expect(
        result.reject,
        HutatsuNotificationPolicyPrepareReject.gateRejected,
      );
    });

    test('pin hash mismatch ditolak sebelum parse', () {
      final result = prepare(
        entrySha256: hutatsuPluginSha256Hex(
          utf8.encode('entry lain'),
        ),
      );
      expect(
        result.reject,
        HutatsuNotificationPolicyPrepareReject.entryPinMismatch,
      );
    });

    test('binding hilang/tidak cocok ditolak', () {
      expect(
        prepare(omitBinding: true).reject,
        HutatsuNotificationPolicyPrepareReject
            .consentBindingMissing,
      );
      final other = manifest(nsfw: true);
      final result = hutatsuPluginPrepareNotificationPolicy(
        context(adultToggle18: true),
        manifest(),
        phase: HutatsuNotificationPolicyPhase.install,
        artifactBytes: artifact(),
        entryBytes: entry(),
        entrySha256: hutatsuPluginSha256Hex(entry()),
        consentBinding:
            HutatsuPluginConsentBinding.fromManifest(other),
      );
      expect(
        result.reject,
        HutatsuNotificationPolicyPrepareReject
            .consentBindingMismatch,
      );
    });

    test('kind/capability salah ditolak', () {
      expect(
        prepare(
          manifestOverride: manifest(
            kind: HutatsuPluginKind.download,
            capabilities: const [
              HutatsuPluginCapability.downloadPolicyProvide,
            ],
          ),
        ).reject,
        HutatsuNotificationPolicyPrepareReject.notNotificationKind,
      );
      expect(
        prepare(
          manifestOverride: manifest(capabilities: const []),
        ).reject,
        HutatsuNotificationPolicyPrepareReject.capabilityMissing,
      );
    });

    test('manifest NSFW hanya lolos toggle 18+ ON', () {
      final denied = prepare(manifestOverride: manifest(nsfw: true));
      expect(denied.isOk, isFalse);
      expect(
        denied.reject,
        HutatsuNotificationPolicyPrepareReject.gateRejected,
      );
      final allowed = prepare(
        ctx: context(adultToggle18: true),
        manifestOverride: manifest(nsfw: true),
      );
      expect(allowed.isOk, isTrue);
    });

    test('capability sensitif tanpa persetujuan ditolak gate', () {
      final result = prepare(ctx: context(approved: const {}));
      expect(
        result.reject,
        HutatsuNotificationPolicyPrepareReject.gateRejected,
      );
    });
  });

  group('planner', () {
    test('event sah terkirim, judul boleh untuk non-dewasa', () {
      final result = plan([event('ev-1')]);
      expect(result.isBlocked, isFalse);
      expect(result.deliver.single.eventId, 'ev-1');
      expect(
        result.deliver.single.presentation,
        HutatsuNotificationPresentation.titleAllowed,
      );
      expect(result.notificationsToSend, 1);
    });

    test('opt-in mati memblokir tanpa mengungkap event', () {
      final result = plan(
        [event('ev-1')],
        optedInForProfile: false,
      );
      expect(
        result.block,
        HutatsuNotificationPlanBlock.notOptedIn,
      );
      expect(result.deliver, isEmpty);
      expect(result.deferred, isEmpty);
    });

    test('incognito/identitas memblokir tanpa event, '
        'konteks umur terbuka', () {
      for (final ctx in [
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        final result = plan([event('ev-1')], ctx: ctx);
        expect(result.isBlocked, isTrue);
        expect(result.deferred, isEmpty);
      }
      final open = plan(
        [event('ev-1')],
        ctx: context(isKids: true),
      );
      expect(open.isBlocked, isFalse);
      expect(open.deliver.single.eventId, 'ev-1');
      final stillBlocked = plan(
        [event('ev-1')],
        ctx: context(isKids: true, isIncognito: true),
      );
      expect(
        stillBlocked.block,
        HutatsuNotificationPlanBlock.incognito,
      );
      expect(stillBlocked.deliver, isEmpty);
      expect(stillBlocked.deferred, isEmpty);
    });

    test('jam tenang melewati tengah malam menunda', () {
      for (final minute in [23 * 60, 3 * 60, 22 * 60]) {
        final result = plan(
          [event('ev-1')],
          localMinuteOfDay: minute,
        );
        expect(result.inQuietHours, isTrue, reason: '$minute');
        expect(
          result.deferred.single.reason,
          HutatsuNotificationDeferReason.quietHours,
        );
      }
      // Akhir jendela eksklusif: 07:00 sudah boleh.
      final morning = plan(
        [event('ev-1')],
        localMinuteOfDay: 7 * 60,
      );
      expect(morning.deliver, hasLength(1));
    });

    test('jam tenang pengguna ikut mengikat (gabungan)', () {
      final result = plan(
        [event('ev-1')],
        policyOverride: policy(
          quietHoursEnabled: false,
          quietStartMinuteOfDay: 0,
          quietEndMinuteOfDay: 0,
        ),
        userLimits: const HutatsuNotificationUserLimits(
          maxPerDay: 10,
          minIntervalMinutes: 0,
          quietHoursEnabled: true,
          quietStartMinuteOfDay: 12 * 60,
          quietEndMinuteOfDay: 13 * 60,
        ),
      );
      expect(result.inQuietHours, isTrue);
      expect(result.deliver, isEmpty);
    });

    test('cap harian efektif minimum kebijakan/pengguna', () {
      final result = plan(
        [event('ev-1')],
        sentToday: 2,
        userLimits: const HutatsuNotificationUserLimits(
          maxPerDay: 2,
          minIntervalMinutes: 0,
          quietHoursEnabled: false,
          quietStartMinuteOfDay: 0,
          quietEndMinuteOfDay: 0,
        ),
      );
      expect(result.effectiveMaxPerDay, 2);
      expect(
        result.deferred.single.reason,
        HutatsuNotificationDeferReason.dailyCap,
      );
    });

    test('interval minimum efektif maksimum, menunda', () {
      final result = plan(
        [event('ev-1')],
        minutesSinceLastNotification: 10,
        userLimits: const HutatsuNotificationUserLimits(
          maxPerDay: 10,
          minIntervalMinutes: 60,
          quietHoursEnabled: false,
          quietStartMinuteOfDay: 0,
          quietEndMinuteOfDay: 0,
        ),
      );
      expect(result.effectiveMinIntervalMinutes, 60);
      expect(
        result.deferred.single.reason,
        HutatsuNotificationDeferReason.minInterval,
      );
      final ok = plan(
        [event('ev-1')],
        minutesSinceLastNotification: 30,
      );
      expect(ok.deliver, hasLength(1));
    });

    test('dewasa tanpa toggle 18+ ditolak, dengan toggle generik',
        () {
      final denied = plan([event('ev-1', isAdult: true)]);
      expect(
        denied.deferred.single.reason,
        HutatsuNotificationDeferReason.adultNotAllowed,
      );
      expect(denied.deliver, isEmpty);
      final allowed = plan(
        [event('ev-1', isAdult: true)],
        ctx: context(adultToggle18: true),
      );
      expect(
        allowed.deliver.single.presentation,
        HutatsuNotificationPresentation.generic,
      );
    });

    test('kebijakan genericOnly memaksa generik non-dewasa', () {
      final result = plan(
        [event('ev-1')],
        policyOverride: policy(
          titleVisibility:
              HutatsuNotificationTitleVisibility.genericOnly,
        ),
      );
      expect(
        result.deliver.single.presentation,
        HutatsuNotificationPresentation.generic,
      );
    });

    test('pemicu di luar allowlist kebijakan ditunda', () {
      final result = plan(
        [
          event(
            'ev-1',
            trigger: HutatsuNotificationTrigger.chapterRelease,
          ),
        ],
        policyOverride: policy(
          triggers: const [
            HutatsuNotificationTrigger.episodeRelease,
          ],
        ),
      );
      expect(
        result.deferred.single.reason,
        HutatsuNotificationDeferReason.triggerNotAllowed,
      );
    });

    test('event basi ditunda, batas umur persis boleh', () {
      final stale = plan([event('ev-1', ageMinutes: 48 * 60 + 1)]);
      expect(
        stale.deferred.single.reason,
        HutatsuNotificationDeferReason.staleEvent,
      );
      final edge = plan([event('ev-1', ageMinutes: 48 * 60)]);
      expect(edge.deliver, hasLength(1));
    });

    test('scope lain senyap: tidak dihitung/tidak muncul', () {
      final result = plan([
        event('ev-lain', ownerScope: 'akun-b:profil-9'),
        event('ev-1'),
      ]);
      expect(result.deliver.single.eventId, 'ev-1');
      expect(result.deferred, isEmpty);
    });

    test('duplikat dan event tidak sah ditunda per event', () {
      final result = plan(
        [
          event('ev-1'),
          event('ev-1'),
          event('ev buruk!', titleKey: 'judul-2'),
          event('ev-2', ageMinutes: -1),
        ],
        policyOverride: policy(
          grouping: HutatsuNotificationGrouping.digest,
          maxBatchItems: 10,
          maxPerTitlePerDay: 10,
        ),
      );
      expect(result.deliver, hasLength(1));
      expect(
        result.deferred.map((d) => d.reason),
        containsAll([
          HutatsuNotificationDeferReason.duplicateEventId,
          HutatsuNotificationDeferReason.invalidEvent,
        ]),
      );
    });

    test('digest: satu notifikasi, cap per judul/batch mengikat',
        () {
      final digestPolicy = policy(
        grouping: HutatsuNotificationGrouping.digest,
        maxBatchItems: 3,
        maxPerTitlePerDay: 2,
        maxPerDay: 1,
      );
      final result = plan(
        [
          event('ev-1'),
          event('ev-2'),
          event('ev-3'),
          event('ev-4', titleKey: 'judul-2'),
        ],
        policyOverride: digestPolicy,
      );
      // Cap harian 1 cukup untuk satu digest; per judul
      // membatasi judul-1 ke 2, batch ke 3.
      expect(result.notificationsToSend, 1);
      expect(result.deliver, hasLength(3));
      // ev-3 judul-1 ketiga kena cap per judul sebelum
      // batch penuh; ev-4 judul lain mengisi slot batch.
      expect(
        result.deferred.single.eventId,
        'ev-3',
      );
      expect(
        result.deferred.single.reason,
        HutatsuNotificationDeferReason.perTitleCap,
      );
    });

    test('cap per judul menghitung kiriman hari ini', () {
      final result = plan(
        [event('ev-1')],
        sentTodayByTitle: const {'judul-1': 2},
      );
      expect(
        result.deferred.single.reason,
        HutatsuNotificationDeferReason.perTitleCap,
      );
    });

    test('digest tanpa sisa cap harian ditunda dailyCap', () {
      final result = plan(
        [event('ev-1'), event('ev-2', titleKey: 'judul-2')],
        policyOverride: policy(
          grouping: HutatsuNotificationGrouping.digest,
          maxBatchItems: 10,
          maxPerTitlePerDay: 10,
        ),
        sentToday: 4,
      );
      expect(result.deliver, isEmpty);
      expect(
        result.deferred.map((d) => d.reason).toSet(),
        {HutatsuNotificationDeferReason.dailyCap},
      );
    });

    test('input planner tidak sah fail-closed', () {
      expect(
        plan([event('ev-1')], localMinuteOfDay: 1440).block,
        HutatsuNotificationPlanBlock.invalidClock,
      );
      expect(
        plan([event('ev-1')], currentScope: 'scope buruk').block,
        HutatsuNotificationPlanBlock.invalidScope,
      );
      expect(
        plan(
          [event('ev-1')],
          sentTodayByTitle: const {'judul-1': -1},
        ).block,
        HutatsuNotificationPlanBlock.invalidSentCounts,
      );
      expect(
        plan(
          List.generate(
            hutatsuNotificationMaxEventsPerPlan + 1,
            (i) => event('ev-$i'),
          ),
        ).block,
        HutatsuNotificationPlanBlock.tooManyEvents,
      );
      expect(
        plan(
          [event('ev-1')],
          policyOverride: policy(maxPerDay: 0),
        ).block,
        HutatsuNotificationPlanBlock.invalidPolicy,
      );
    });

    test('batch penuh sesudah cap per judul lolos', () {
      final result = plan(
        [
          event('ev-1'),
          event('ev-2', titleKey: 'judul-2'),
          event('ev-3', titleKey: 'judul-3'),
        ],
        policyOverride: policy(
          grouping: HutatsuNotificationGrouping.digest,
          maxBatchItems: 2,
          maxPerTitlePerDay: 2,
        ),
      );
      expect(result.deliver, hasLength(2));
      expect(
        result.deferred.single.reason,
        HutatsuNotificationDeferReason.batchFull,
      );
    });

    test('dewasa dalam digest tetap generik, campuran aman', () {
      final result = plan(
        [
          event('ev-1', isAdult: true),
          event('ev-2', titleKey: 'judul-2'),
        ],
        ctx: context(adultToggle18: true),
        policyOverride: policy(
          grouping: HutatsuNotificationGrouping.digest,
          maxBatchItems: 10,
          maxPerTitlePerDay: 10,
        ),
      );
      expect(result.notificationsToSend, 1);
      expect(
        result.deliver.first.presentation,
        HutatsuNotificationPresentation.generic,
      );
      expect(
        result.deliver.last.presentation,
        HutatsuNotificationPresentation.titleAllowed,
      );
    });

    test('sentToday melebihi cap (pengguna menurunkan) ditunda',
        () {
      final result = plan([event('ev-1')], sentToday: 99);
      expect(result.deliver, isEmpty);
      expect(
        result.deferred.single.reason,
        HutatsuNotificationDeferReason.dailyCap,
      );
    });

    test('hasil rencana immutable', () {
      final result = plan([event('ev-1')]);
      expect(
        () => result.deliver.add(
          const HutatsuNotificationDelivery(
            eventId: 'ev-x',
            presentation: HutatsuNotificationPresentation.generic,
          ),
        ),
        throwsUnsupportedError,
      );
    });
  });
}
