import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-tracker-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);

HutatsuPluginManifest manifest({
  String id = 'contoh.tracker',
  String version = '1.2.3',
  HutatsuPluginKind kind = HutatsuPluginKind.sync,
  bool nsfw = false,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.trackerSyncProvide,
  ],
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: 'Contoh Tracker',
    version: version,
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/tracker/entry.json',
    artifactUrl: 'https://cdn.example.com/tracker.zip',
    sha256: fixtureHash,
    entrySha256: fixtureHash,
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
    HutatsuPluginCapability.trackerSyncProvide,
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

HutatsuPluginGateRequest gateRequest(
  HutatsuPluginManifest plugin, {
  HutatsuPluginGateAction action =
      HutatsuPluginGateAction.activate,
}) {
  return HutatsuPluginGateRequest(
    manifest: plugin,
    action: action,
    artifactBytes: fixtureBytes,
    consentBinding:
        HutatsuPluginConsentBinding.fromManifest(plugin),
  );
}

Map<String, dynamic> profileJson({
  Map<String, dynamic> extra = const {},
  List<String> remove = const [],
}) {
  final map = <String, dynamic>{
    'schemaVersion': 1,
    'pluginId': 'contoh.tracker',
    'pluginVersion': '1.2.3',
    'profileId': 'anilist-dua-arah',
    'name': 'AniList Dua Arah',
    'service': 'anilist',
    'direction': 'bidirectional',
    'fields': ['status', 'progress', 'scorePercent'],
    'mediaKinds': ['anime', 'manga'],
    'conflictPolicy': 'askUser',
    ...extra,
  };
  for (final field in remove) {
    map.remove(field);
  }
  return map;
}

List<int> profileRaw(Map<String, dynamic> map) =>
    utf8.encode(jsonEncode(map));

HutatsuTrackerPluginProfile profile({
  String pluginId = 'contoh.tracker',
  String pluginVersion = '1.2.3',
  String profileId = 'anilist-dua-arah',
  HutatsuTrackerPluginService service =
      HutatsuTrackerPluginService.anilist,
  HutatsuTrackerPluginDirection direction =
      HutatsuTrackerPluginDirection.bidirectional,
  List<HutatsuTrackerPluginField> fields = const [
    HutatsuTrackerPluginField.status,
    HutatsuTrackerPluginField.progress,
    HutatsuTrackerPluginField.scorePercent,
  ],
  List<HutatsuPluginSyncMediaKind> mediaKinds = const [
    HutatsuPluginSyncMediaKind.anime,
    HutatsuPluginSyncMediaKind.manga,
  ],
  HutatsuTrackerPluginConflictPolicy conflictPolicy =
      HutatsuTrackerPluginConflictPolicy.askUser,
  bool adult = false,
}) {
  return HutatsuTrackerPluginProfile(
    pluginId: pluginId,
    pluginVersion: pluginVersion,
    profileId: profileId,
    name: 'AniList Dua Arah',
    service: service,
    direction: direction,
    fields: fields,
    mediaKinds: mediaKinds,
    conflictPolicy: conflictPolicy,
    adult: adult,
  );
}

HutatsuTrackerPluginRegistry registryWith({
  HutatsuPluginManifest? plugin,
  List<HutatsuTrackerPluginProfile>? profiles,
  HutatsuPluginGateContext? ctx,
}) {
  final registry = HutatsuTrackerPluginRegistry();
  final result = registry.register(
    context: ctx ?? context(),
    gateRequest: gateRequest(plugin ?? manifest()),
    profiles: profiles ?? [profile()],
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return registry;
}

HutatsuTrackerPluginItemSnapshot snapshot({
  String externalId = '12345',
  HutatsuPluginSyncMediaKind mediaKind =
      HutatsuPluginSyncMediaKind.anime,
  HutatsuPluginSyncTrackerStatus status =
      HutatsuPluginSyncTrackerStatus.current,
  int progress = 5,
  int? scorePercent = 80,
  int? updatedAtEpochSeconds,
  bool adult = false,
}) {
  return HutatsuTrackerPluginItemSnapshot(
    externalId: externalId,
    mediaKind: mediaKind,
    status: status,
    progress: progress,
    scorePercent: scorePercent,
    updatedAtEpochSeconds: updatedAtEpochSeconds,
    adult: adult,
  );
}

HutatsuTrackerPlanResult plan(
  HutatsuTrackerPluginRegistry registry, {
  HutatsuPluginGateContext? ctx,
  bool optIn = true,
  bool accountConnected = true,
  HutatsuTrackerPluginItemSnapshot? local,
  HutatsuTrackerPluginItemSnapshot? remote,
}) {
  return registry.planSync(
    ctx ?? context(),
    pluginId: 'contoh.tracker',
    profileId: 'anilist-dua-arah',
    optIn: optIn,
    accountConnected: accountConnected,
    local: local,
    remote: remote,
  );
}

void main() {
  group('parser profil tracker', () {
    test('profil sah terbaca utuh', () {
      final result =
          hutatsuTrackerPluginParseProfile(profileRaw(profileJson()));
      expect(result.isOk, isTrue, reason: '${result.reject}');
      expect(
        result.profile!.service,
        HutatsuTrackerPluginService.anilist,
      );
      expect(result.profile!.fields, hasLength(3));
    });

    test('field kredensial dan kunci duplikat ditolak', () {
      final credential = hutatsuTrackerPluginParseProfile(
        profileRaw(profileJson(extra: {'accessToken': 'x'})),
      );
      expect(
        credential.reject,
        HutatsuTrackerProfileReject.credentialField,
      );
      final nested = hutatsuTrackerPluginParseProfile(
        profileRaw(profileJson(extra: {
          'conflictPolicy': 'askUser',
          'adult': false,
        })),
      );
      expect(nested.isOk, isTrue);
      final duplicate = hutatsuTrackerPluginParseProfile(
        utf8.encode(
          '{"schemaVersion":1,"schemaVersion":1}',
        ),
      );
      expect(
        duplicate.reject,
        HutatsuTrackerProfileReject.duplicateKey,
      );
    });

    test('layanan/media dan kebijakan konflik ketat', () {
      final traktManga = hutatsuTrackerPluginParseProfile(
        profileRaw(profileJson(extra: {
          'service': 'trakt',
          'mediaKinds': ['manga'],
        })),
      );
      expect(
        traktManga.reject,
        HutatsuTrackerProfileReject.mediaKindNotForService,
      );
      final oneWayPolicy = hutatsuTrackerPluginParseProfile(
        profileRaw(profileJson(extra: {
          'direction': 'pushOnly',
          'conflictPolicy': 'preferLocal',
        })),
      );
      expect(
        oneWayPolicy.reject,
        HutatsuTrackerProfileReject
            .conflictPolicyNeedsBidirectional,
      );
      final noCoreField = hutatsuTrackerPluginParseProfile(
        profileRaw(profileJson(extra: {
          'fields': ['scorePercent'],
        })),
      );
      expect(
        noCoreField.reject,
        HutatsuTrackerProfileReject.badFields,
      );
      final dupField = hutatsuTrackerPluginParseProfile(
        profileRaw(profileJson(extra: {
          'fields': ['status', 'status'],
        })),
      );
      expect(dupField.reject, HutatsuTrackerProfileReject.badFields);
    });
  });

  group('registry tracker', () {
    test('kind/kemampuan/install dan identitas ditegakkan', () {
      final registry = HutatsuTrackerPluginRegistry();
      final wrongKind = registry.register(
        context: context(),
        gateRequest: gateRequest(
          manifest(kind: HutatsuPluginKind.extension),
        ),
        profiles: [profile()],
      );
      expect(
        wrongKind.reject,
        HutatsuTrackerRegisterReject.notSyncKind,
      );
      final install = registry.register(
        context: context(),
        gateRequest: gateRequest(
          manifest(),
          action: HutatsuPluginGateAction.install,
        ),
        profiles: [profile()],
      );
      expect(
        install.reject,
        HutatsuTrackerRegisterReject.installActionNotActivation,
      );
      final mismatch = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        profiles: [profile(pluginVersion: '9.9.9')],
      );
      expect(
        mismatch.reject,
        HutatsuTrackerRegisterReject.profileIdentityMismatch,
      );
    });

    test('tanpa persetujuan sensitif gate menolak', () {
      final registry = HutatsuTrackerPluginRegistry();
      final result = registry.register(
        context: context(approved: const {}),
        gateRequest: gateRequest(manifest()),
        profiles: [profile()],
      );
      expect(result.reject, HutatsuTrackerRegisterReject.gateDenied);
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
    });

    test('profil dewasa butuh plugin NSFW, layanan unik', () {
      final registry = HutatsuTrackerPluginRegistry();
      final adult = registry.register(
        context: context(adultToggle18: true),
        gateRequest: gateRequest(manifest()),
        profiles: [profile(adult: true)],
      );
      expect(
        adult.reject,
        HutatsuTrackerRegisterReject.adultProfileNeedsNsfwPlugin,
      );
      final dupService = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        profiles: [
          profile(),
          profile(profileId: 'anilist-lain'),
        ],
      );
      expect(
        dupService.reject,
        HutatsuTrackerRegisterReject.duplicateService,
      );
    });
  });

  group('rencana sync tracker', () {
    test('opt-in dan akun terhubung wajib', () {
      final registry = registryWith();
      expect(
        plan(registry, optIn: false, local: snapshot()).block,
        HutatsuTrackerPlanBlock.notOptedIn,
      );
      expect(
        plan(registry, accountConnected: false, local: snapshot())
            .block,
        HutatsuTrackerPlanBlock.accountNotConnected,
      );
    });

    test('incognito/identitas fail-closed, konteks umur terbuka',
        () {
      final registry = registryWith();
      expect(
        plan(
          registry,
          ctx: context(isKids: true),
          local: snapshot(),
        ).isPlanned,
        isTrue,
      );
      expect(
        plan(
          registry,
          ctx: context(isIncognito: true),
          local: snapshot(),
        ).block,
        HutatsuTrackerPlanBlock.incognito,
      );
      expect(
        plan(
          registry,
          ctx: context(identityLoaded: false),
          local: snapshot(),
        ).block,
        HutatsuTrackerPlanBlock.identityNotLoaded,
      );
      expect(
        registry.listProfiles(context(isKids: true)).profiles,
        hasLength(1),
      );
      expect(
        registry
            .listProfiles(context(isIncognito: true))
            .profiles,
        isEmpty,
      );
    });

    test('konflik dua arah jujur, sama = noChange', () {
      final registry = registryWith();
      final conflict = plan(
        registry,
        local: snapshot(progress: 6),
        remote: snapshot(progress: 5),
      );
      expect(conflict.isPlanned, isTrue);
      expect(
        conflict.plan!.action,
        HutatsuTrackerPlanAction.conflictNeedsUser,
      );
      expect(
        conflict.plan!.fields,
        [HutatsuTrackerPluginField.progress],
      );
      final same = plan(
        registry,
        local: snapshot(),
        remote: snapshot(),
      );
      expect(same.plan!.action, HutatsuTrackerPlanAction.noChange);
      expect(same.plan!.fields, isEmpty);
    });

    test('preferNewer tanpa cap waktu jatuh ke konflik', () {
      final registry = registryWith(
        profiles: [
          profile(
            conflictPolicy:
                HutatsuTrackerPluginConflictPolicy.preferNewer,
          ),
        ],
      );
      final undecidable = plan(
        registry,
        local: snapshot(progress: 6),
        remote: snapshot(progress: 5),
      );
      expect(
        undecidable.plan!.action,
        HutatsuTrackerPlanAction.conflictNeedsUser,
      );
      final newer = plan(
        registry,
        local: snapshot(
          progress: 6,
          updatedAtEpochSeconds: 200,
        ),
        remote: snapshot(
          progress: 5,
          updatedAtEpochSeconds: 100,
        ),
      );
      expect(newer.plan!.action, HutatsuTrackerPlanAction.push);
    });

    test('satu arah dan sisi hilang', () {
      final pushRegistry = registryWith(
        profiles: [
          profile(
            direction: HutatsuTrackerPluginDirection.pushOnly,
          ),
        ],
      );
      expect(
        plan(pushRegistry, local: snapshot()).plan!.action,
        HutatsuTrackerPlanAction.push,
      );
      expect(
        plan(pushRegistry, remote: snapshot()).plan!.action,
        HutatsuTrackerPlanAction.skipDirection,
      );
    });

    test('item dewasa fail-closed tanpa bocor id di toString',
        () {
      final registry = registryWith();
      final blocked = plan(
        registry,
        ctx: context(adultToggle18: true),
        local: snapshot(adult: true),
      );
      expect(
        blocked.block,
        HutatsuTrackerPlanBlock.adultNotInProfile,
      );
      final nsfwRegistry = registryWith(
        plugin: manifest(nsfw: true),
        profiles: [profile(adult: true)],
        ctx: context(adultToggle18: true),
      );
      final toggleOff = plan(
        nsfwRegistry,
        local: snapshot(adult: true),
      );
      expect(
        toggleOff.block,
        HutatsuTrackerPlanBlock.profileInactive,
      );
      final allowed = plan(
        nsfwRegistry,
        ctx: context(adultToggle18: true),
        local: snapshot(adult: true),
      );
      expect(allowed.isPlanned, isTrue);
      expect(allowed.plan!.adult, isTrue);
      expect(allowed.plan.toString(), isNot(contains('12345')));
      expect(
        snapshot(adult: true).toString(),
        isNot(contains('12345')),
      );
    });

    test('snapshot rusak dan media di luar profil ditolak', () {
      final registry = registryWith();
      expect(
        plan(registry, local: snapshot(progress: -1)).block,
        HutatsuTrackerPlanBlock.invalidSnapshot,
      );
      expect(
        plan(
          registry,
          local: snapshot(externalId: 'https://x.example/1'),
        ).block,
        HutatsuTrackerPlanBlock.invalidSnapshot,
      );
      expect(
        plan(
          registry,
          local: snapshot(
            mediaKind: HutatsuPluginSyncMediaKind.movie,
          ),
        ).block,
        HutatsuTrackerPlanBlock.mediaKindNotInProfile,
      );
      expect(
        plan(
          registry,
          local: snapshot(),
          remote: snapshot(externalId: '999'),
        ).block,
        HutatsuTrackerPlanBlock.invalidSnapshot,
      );
    });

    test('buat baru tidak merencanakan field null', () {
      final registry = registryWith(
        profiles: [
          profile(
            direction: HutatsuTrackerPluginDirection.pushOnly,
          ),
        ],
      );
      final result = plan(
        registry,
        local: snapshot(scorePercent: null),
      );
      expect(result.plan!.fields, [
        HutatsuTrackerPluginField.status,
        HutatsuTrackerPluginField.progress,
      ]);
    });

    test('nama profil mengklaim resmi Hutatsu ditolak', () {
      final result = hutatsuTrackerPluginParseProfile(
        profileRaw(profileJson(extra: {
          'name': 'Hutatsu Official Tracker',
        })),
      );
      expect(result.reject, HutatsuTrackerProfileReject.badName);
    });

    test('field di luar allowlist tidak ikut rencana', () {
      final registry = registryWith(
        profiles: [
          profile(
            direction: HutatsuTrackerPluginDirection.pushOnly,
            fields: const [HutatsuTrackerPluginField.progress],
          ),
        ],
      );
      final result = plan(
        registry,
        local: snapshot(progress: 6, scorePercent: 10),
        remote: snapshot(progress: 5, scorePercent: 90),
      );
      expect(
        result.plan!.fields,
        [HutatsuTrackerPluginField.progress],
      );
      expect(
        () => result.plan!.fields
            .add(HutatsuTrackerPluginField.status),
        throwsUnsupportedError,
      );
    });
  });
}
