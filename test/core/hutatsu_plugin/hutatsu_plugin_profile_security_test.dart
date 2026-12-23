import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-plugin-keamanan-fixture');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);

Map<String, dynamic> policyBlock([Map<String, Object?>? overrides]) {
  return {
    'requireLock': true,
    'requireBiometric': true,
    'minLockLength': 6,
    'autoLockMinutes': 5,
    'lockOnBackground': true,
    'lockOnSwitch': true,
    'screenCaptureBlock': true,
    'blurInRecents': true,
    'adultContentBlock': true,
    'maxUnlockAttempts': 5,
    ...?overrides,
  };
}

Map<String, dynamic> entryJson({
  String kind = 'profileSecurity',
  List<Object?> hooks = const ['lockPolicyProvide'],
  Map<String, dynamic>? lockPolicy,
  bool includePolicy = true,
}) {
  return {
    'schemaVersion': 1,
    'id': 'contoh.keamanan',
    'version': '1.0.0',
    'kind': kind,
    'runtime': 'declarative',
    'hooks': hooks,
    if (includePolicy) 'lockPolicy': lockPolicy ?? policyBlock(),
  };
}

List<int> entryBytesOf([Map<String, dynamic>? map]) =>
    utf8.encode(jsonEncode(map ?? entryJson()));

HutatsuPluginManifest manifest({
  List<int>? entry,
  bool nsfw = false,
  HutatsuPluginKind kind = HutatsuPluginKind.profileSecurity,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.lockPolicyProvide,
  ],
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.keamanan',
    name: 'Contoh Keamanan',
    version: '1.0.0',
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/keamanan/entry.json',
    artifactUrl: 'https://cdn.example.com/keamanan.zip',
    sha256: artifactHash,
    entrySha256: hutatsuPluginSha256Hex(entry ?? entryBytesOf()),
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
    HutatsuPluginCapability.lockPolicyProvide,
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

HutatsuPluginDeclarativePlan loadPlan({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? plugin,
  List<int>? entry,
}) {
  final effective = plugin ?? manifest(entry: entry);
  final result = hutatsuPluginPrepareExecution(
    ctx ?? context(),
    HutatsuPluginExecutionRequest(
      manifest: effective,
      artifactBytes: artifactBytes,
      entryBytes: entry ?? entryBytesOf(),
      consentBinding: HutatsuPluginConsentBinding.fromManifest(effective),
      enabledForProfile: true,
    ),
    phase: HutatsuPluginExecutionPhase.load,
  );
  expect(result.isAllowed, isTrue, reason: result.message);
  return result.plan!;
}

void main() {
  group('jenis dan kemampuan', () {
    test('lockPolicyProvide sensitif hanya profileSecurity', () {
      expect(HutatsuPluginCapability.values, hasLength(23));
      expect(hutatsuPluginMaxCapabilities, 23);
      const cap = HutatsuPluginCapability.lockPolicyProvide;
      expect(cap.isSensitive, isTrue);
      expect(cap.allowedKinds, {HutatsuPluginKind.profileSecurity});
      expect(hutatsuPluginKindFromWire('profileSecurity'),
          HutatsuPluginKind.profileSecurity);
      expect(hutatsuPluginCapabilityFromWire('lockPolicyProvide'), cap);
    });

    test('manifest kind lain meminta lockPolicyProvide ditolak', () {
      final bytes = jsonEncode({
        'schemaVersion': 1,
        'id': 'contoh.keamanan',
        'name': 'Contoh',
        'version': '1.0.0',
        'kind': 'cast',
        'capabilities': ['lockPolicyProvide'],
        'entry': 'https://plugins.example.com/e.json',
        'artifact': 'https://cdn.example.com/a.zip',
        'sha256': artifactHash,
        'entrySha256': artifactHash,
        'nsfw': false,
        'minAppVersion': '2.3.0',
      });
      final result = hutatsuPluginParseManifest(bytes);
      expect(result.isOk, isFalse);
      expect(result.reject,
          HutatsuPluginManifestReject.capabilityKindMismatch);
    });
  });

  group('entry lockPolicy', () {
    test('entry sah membawa kebijakan ke rencana load', () {
      final plan = loadPlan();
      expect(plan.kind, HutatsuPluginKind.profileSecurity);
      expect(plan.lockPolicy, isNotNull);
      expect(plan.lockPolicy!.requireLock, isTrue);
      expect(plan.lockPolicy!.minLockLength, 6);
      expect(plan.castProfile, isNull);
    });

    test('tanpa blok lockPolicy ditolak fail-closed', () {
      final entry = entryBytesOf(entryJson(includePolicy: false));
      final result = hutatsuPluginParseEntry(entry);
      expect(result.reject, HutatsuPluginEntryReject.badLockPolicy);
    });

    test('blok lockPolicy di kind lain ditolak', () {
      final entry = entryBytesOf(entryJson(kind: 'reader'));
      expect(hutatsuPluginParseEntry(entry).reject,
          HutatsuPluginEntryReject.badLockPolicy);
    });

    test('tanpa hook lockPolicyProvide ditolak', () {
      final entry = entryBytesOf(entryJson(hooks: const ['ownStorage']));
      expect(hutatsuPluginParseEntry(entry).reject,
          HutatsuPluginEntryReject.badLockPolicy);
    });

    test('boolean false (pelonggaran) ditolak', () {
      for (final field in [
        'requireLock',
        'requireBiometric',
        'screenCaptureBlock',
        'adultContentBlock',
      ]) {
        final entry = entryBytesOf(
          entryJson(lockPolicy: policyBlock({field: false})),
        );
        expect(hutatsuPluginParseEntry(entry).reject,
            HutatsuPluginEntryReject.badLockPolicy,
            reason: field);
      }
    });

    test('field tak dikenal penyalakan 18+/pelonggaran Kids ditolak', () {
      for (final field in [
        'adultToggle18',
        'enableAdultContent',
        'kidsMode',
        'disableKids',
        'unlockProfile',
        'skipLock',
      ]) {
        final entry = entryBytesOf(
          entryJson(lockPolicy: policyBlock({field: true})),
        );
        expect(hutatsuPluginParseEntry(entry).isOk, isFalse,
            reason: field);
      }
    });

    test('field kredensial PIN/token ditolak', () {
      for (final field in ['pin', 'token', 'password', 'biometricTemplate']) {
        final entry = entryBytesOf(
          entryJson(lockPolicy: policyBlock({field: 'x'})),
        );
        expect(hutatsuPluginParseEntry(entry).isOk, isFalse,
            reason: field);
      }
    });

    test('nilai numerik di luar batas ditolak', () {
      for (final bad in [
        {'minLockLength': 3},
        {'minLockLength': 13},
        {'minLockLength': 6.0},
        {'autoLockMinutes': -1},
        {'autoLockMinutes': 1441},
        {'maxUnlockAttempts': 2},
        {'maxUnlockAttempts': 11},
      ]) {
        final entry =
            entryBytesOf(entryJson(lockPolicy: policyBlock(bad)));
        expect(hutatsuPluginParseEntry(entry).reject,
            HutatsuPluginEntryReject.badLockPolicy,
            reason: '$bad');
      }
    });

    test('kebijakan kosong ditolak, satu pengetatan sah', () {
      final empty = entryBytesOf(entryJson(lockPolicy: {}));
      expect(hutatsuPluginParseEntry(empty).reject,
          HutatsuPluginEntryReject.badLockPolicy);
      final single = entryBytesOf(
        entryJson(lockPolicy: {'screenCaptureBlock': true}),
      );
      final parsed = hutatsuPluginParseEntry(single);
      expect(parsed.isOk, isTrue);
      expect(parsed.entry!.lockPolicy!.screenCaptureBlock, isTrue);
      expect(parsed.entry!.lockPolicy!.requireLock, isFalse);
    });

    test('hook ekstra dan provides ditolak untuk keamanan profil', () {
      final extraHook = entryBytesOf(
        entryJson(hooks: const ['lockPolicyProvide', 'notificationShow']),
      );
      expect(hutatsuPluginParseEntry(extraHook).reject,
          HutatsuPluginEntryReject.badLockPolicy);
      final withProvides = entryJson()..['provides'] = {'requireLock': false};
      expect(hutatsuPluginParseEntry(entryBytesOf(withProvides)).reject,
          HutatsuPluginEntryReject.badLockPolicy);
    });

    test('hash entry berubah sesudah install ditahan load', () {
      final good = entryBytesOf();
      final tampered = entryBytesOf(
        entryJson(lockPolicy: {'requireLock': true}),
      );
      final result = hutatsuPluginPrepareExecution(
        context(),
        HutatsuPluginExecutionRequest(
          manifest: manifest(entry: good),
          artifactBytes: artifactBytes,
          entryBytes: tampered,
          consentBinding:
              HutatsuPluginConsentBinding.fromManifest(manifest(entry: good)),
          enabledForProfile: true,
        ),
        phase: HutatsuPluginExecutionPhase.load,
      );
      expect(result.isAllowed, isFalse);
      expect(result.decision,
          HutatsuPluginExecutionDecision.entryHashMismatch);
    });
  });

  group('planner merge hanya memperketat', () {
    test('merge penuh dari baseline longgar', () {
      final result = hutatsuPluginPlanLockPolicy(
        context: context(adultToggle18: true),
        plan: loadPlan(ctx: context(adultToggle18: true)),
      );
      expect(result.isAllowed, isTrue, reason: result.message);
      final policy = result.policy!;
      expect(policy.requireLock, isTrue);
      expect(policy.requireBiometric, isTrue);
      expect(policy.minLockLength, 6);
      expect(policy.autoLockMinutes, 5);
      expect(policy.lockOnBackground, isTrue);
      expect(policy.lockOnSwitch, isTrue);
      expect(policy.screenCaptureBlock, isTrue);
      expect(policy.blurInRecents, isTrue);
      expect(policy.maxUnlockAttempts, 5);
      // adultContentBlock plugin memblokir walau toggle ON.
      expect(policy.adultContentAllowed, isFalse);
      expect(policy.lockSetupRequired, isTrue);
      expect(policy.lockLengthUpgradeRequired, isNull);
      expect(policy.biometricFallbackToLock, isTrue);
    });

    test('baseline lebih ketat tidak pernah dilonggarkan', () {
      final entry = entryBytesOf(
        entryJson(
          lockPolicy: {
            'minLockLength': 4,
            'autoLockMinutes': 60,
            'maxUnlockAttempts': 10,
          },
        ),
      );
      final result = hutatsuPluginPlanLockPolicy(
        context: context(adultToggle18: true),
        plan: loadPlan(entry: entry, ctx: context(adultToggle18: true)),
        baseline: const HutatsuPluginLockBaseline(
          requireLock: true,
          requireBiometric: true,
          minLockLength: 8,
          autoLockMinutes: 1,
          lockOnBackground: true,
          screenCaptureBlock: true,
          adultContentBlock: true,
          maxUnlockAttempts: 3,
          hasLock: true,
          currentLockLength: 8,
          biometricAvailable: true,
        ),
      );
      final policy = result.policy!;
      expect(policy.minLockLength, 8);
      expect(policy.autoLockMinutes, 1);
      expect(policy.maxUnlockAttempts, 3);
      expect(policy.requireLock, isTrue);
      expect(policy.requireBiometric, isTrue);
      expect(policy.lockOnBackground, isTrue);
      expect(policy.screenCaptureBlock, isTrue);
      expect(policy.adultContentAllowed, isFalse);
      expect(policy.lockSetupRequired, isFalse);
      expect(policy.lockLengthUpgradeRequired, isFalse);
      expect(policy.biometricFallbackToLock, isFalse);
    });

    test('plugin tidak bisa menyalakan toggle 18+', () {
      final entry = entryBytesOf(
        entryJson(lockPolicy: {'requireLock': true}),
      );
      final off = hutatsuPluginPlanLockPolicy(
        context: context(adultToggle18: false),
        plan: loadPlan(entry: entry),
      );
      expect(off.policy!.adultContentAllowed, isFalse);
      final on = hutatsuPluginPlanLockPolicy(
        context: context(adultToggle18: true),
        plan: loadPlan(entry: entry, ctx: context(adultToggle18: true)),
      );
      expect(on.policy!.adultContentAllowed, isTrue);
    });

    test('requireBiometric sekaligus wajib kunci', () {
      final entry = entryBytesOf(
        entryJson(lockPolicy: {'requireBiometric': true}),
      );
      final result = hutatsuPluginPlanLockPolicy(
        context: context(),
        plan: loadPlan(entry: entry),
        baseline: const HutatsuPluginLockBaseline(
          hasLock: true,
          biometricAvailable: true,
        ),
      );
      expect(result.policy!.requireLock, isTrue);
      expect(result.policy!.lockSetupRequired, isFalse);
    });

    test('kunci pendek terbukti wajib upgrade, cukup tidak', () {
      final short = hutatsuPluginPlanLockPolicy(
        context: context(),
        plan: loadPlan(),
        baseline: const HutatsuPluginLockBaseline(
          hasLock: true,
          currentLockLength: 4,
        ),
      );
      expect(short.policy!.lockLengthUpgradeRequired, isTrue);
      final enough = hutatsuPluginPlanLockPolicy(
        context: context(),
        plan: loadPlan(),
        baseline: const HutatsuPluginLockBaseline(
          hasLock: true,
          currentLockLength: 6,
        ),
      );
      expect(enough.policy!.lockLengthUpgradeRequired, isFalse);
    });

    test('logSummary tanpa keadaan kunci pengguna', () {
      final result = hutatsuPluginPlanLockPolicy(
        context: context(),
        plan: loadPlan(),
        baseline: const HutatsuPluginLockBaseline(
          hasLock: true,
          currentLockLength: 4,
        ),
      );
      expect(result.policy!.logSummary, contains('contoh.keamanan'));
      expect(result.policy!.logSummary, isNot(contains('hasLock')));
      expect(
          result.policy!.logSummary, isNot(contains('currentLockLength')));
    });

    test('baseline tidak sah ditolak', () {
      for (final baseline in [
        const HutatsuPluginLockBaseline(minLockLength: 2),
        const HutatsuPluginLockBaseline(autoLockMinutes: -5),
        const HutatsuPluginLockBaseline(maxUnlockAttempts: 99),
        const HutatsuPluginLockBaseline(currentLockLength: 0),
      ]) {
        final result = hutatsuPluginPlanLockPolicy(
          context: context(),
          plan: loadPlan(),
          baseline: baseline,
        );
        expect(result.decision, HutatsuPluginLockDecision.invalidBaseline);
      }
    });
  });

  group('gate planner fail-closed', () {
    test('identitas belum termuat dan incognito ditahan, '
        'profil anak tidak digerbang', () {
      final plan = loadPlan();
      expect(
        hutatsuPluginPlanLockPolicy(
          context: context(identityLoaded: false),
          plan: plan,
        ).decision,
        HutatsuPluginLockDecision.identityNotLoaded,
      );
      final anak = hutatsuPluginPlanLockPolicy(
        context: context(isKids: true),
        plan: plan,
      );
      expect(anak.decision, HutatsuPluginLockDecision.allowed);
      expect(anak.policy, isNotNull);
      expect(
        hutatsuPluginPlanLockPolicy(
          context: context(isIncognito: true),
          plan: plan,
        ).decision,
        HutatsuPluginLockDecision.incognito,
      );
    });

    test('profil anak tidak digerbang walau toggle dewasa menyala',
        () {
      final result = hutatsuPluginPlanLockPolicy(
        context: context(isKids: true, adultToggle18: true),
        plan: loadPlan(),
      );
      expect(result.decision, HutatsuPluginLockDecision.allowed);
      expect(result.policy, isNotNull);
      // Merge monotonik utuh: blokir konten dewasa dari
      // kebijakan plugin tetap menang atas toggle host.
      expect(result.policy!.adultContentAllowed, isFalse);
    });

    test('persetujuan kemampuan eksplisit wajib', () {
      final result = hutatsuPluginPlanLockPolicy(
        context: context(approved: const {}),
        plan: loadPlan(),
      );
      expect(result.decision,
          HutatsuPluginLockDecision.capabilityNotApproved);
    });

    test('rencana kind lain dan tanpa kebijakan ditahan', () {
      final other = HutatsuPluginDeclarativePlan(
        pluginId: 'contoh.lain',
        version: '1.0.0',
        kind: HutatsuPluginKind.cast,
        hooks: const {HutatsuPluginCapability.lockPolicyProvide},
        capabilities: const {HutatsuPluginCapability.lockPolicyProvide},
        provides: const {},
        lockPolicy: const HutatsuPluginLockPolicy(requireLock: true),
      );
      expect(
        hutatsuPluginPlanLockPolicy(context: context(), plan: other)
            .decision,
        HutatsuPluginLockDecision.notProfileSecurityPlugin,
      );
      final noPolicy = HutatsuPluginDeclarativePlan(
        pluginId: 'contoh.keamanan',
        version: '1.0.0',
        kind: HutatsuPluginKind.profileSecurity,
        hooks: const {HutatsuPluginCapability.lockPolicyProvide},
        capabilities: const {HutatsuPluginCapability.lockPolicyProvide},
        provides: const {},
      );
      expect(
        hutatsuPluginPlanLockPolicy(context: context(), plan: noPolicy)
            .decision,
        HutatsuPluginLockDecision.noLockPolicy,
      );
    });

    test('plugin NSFW tanpa toggle 18+ ditahan planner', () {
      final plan = HutatsuPluginDeclarativePlan(
        pluginId: 'contoh.keamanan',
        version: '1.0.0',
        kind: HutatsuPluginKind.profileSecurity,
        hooks: const {HutatsuPluginCapability.lockPolicyProvide},
        capabilities: const {HutatsuPluginCapability.lockPolicyProvide},
        provides: const {},
        lockPolicy: const HutatsuPluginLockPolicy(requireLock: true),
        nsfw: true,
      );
      expect(
        hutatsuPluginPlanLockPolicy(context: context(), plan: plan)
            .decision,
        HutatsuPluginLockDecision.pluginNsfwBlocked,
      );
    });
  });
}
