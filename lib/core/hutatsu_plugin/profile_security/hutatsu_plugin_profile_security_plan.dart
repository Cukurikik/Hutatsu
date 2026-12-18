/// Planner kebijakan keamanan profil: rencana deklaratif
/// terverifikasi + keadaan keamanan host menjadi kebijakan
/// efektif immutable yang HANYA memperketat baseline host,
/// atau penolakan fail-closed dengan alasan jujur.
///
/// Merge monotonik: boolean di-OR, panjang kunci minimum
/// diambil maksimum, auto-lock dan batas percobaan diambil
/// minimum. Tidak ada jalur merge yang melonggarkan
/// baseline, menyalakan toggle 18+, atau mengubah profil
/// Kids — Kids/incognito/identitas belum termuat ditolak
/// sebelum baseline disentuh, pola gate plugin lain.
///
/// Host yang menerapkan: prompt PIN/biometrik aplikasi
/// sendiri (ProfileLockStore/local_auth), FLAG_SECURE,
/// dan lockout. Berkas ini tidak menerima PIN/token/
/// kredensial, tidak membuka kunci, dan ringkasan lognya
/// tidak memuat keadaan kunci profil pengguna.
library;

import 'dart:math' as math;

import '../hutatsu_plugin_execution.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_profile_security.dart';

/// Keadaan keamanan baseline milik host (bukan plugin).
/// [hasLock]/[currentLockLength]/[biometricAvailable]
/// adalah fakta host untuk menentukan kewajiban setup;
/// nilai PIN tidak pernah masuk berkas ini.
class HutatsuPluginLockBaseline {
  const HutatsuPluginLockBaseline({
    this.requireLock = false,
    this.requireBiometric = false,
    this.minLockLength = hutatsuPluginLockMinLengthFloor,
    this.autoLockMinutes,
    this.lockOnBackground = false,
    this.lockOnSwitch = false,
    this.screenCaptureBlock = false,
    this.blurInRecents = false,
    this.adultContentBlock = false,
    this.maxUnlockAttempts,
    this.hasLock = false,
    this.currentLockLength,
    this.biometricAvailable = false,
  });

  final bool requireLock;
  final bool requireBiometric;
  final int minLockLength;
  final int? autoLockMinutes;
  final bool lockOnBackground;
  final bool lockOnSwitch;
  final bool screenCaptureBlock;
  final bool blurInRecents;
  final bool adultContentBlock;
  final int? maxUnlockAttempts;

  /// Host: profil sudah punya kunci tersimpan.
  final bool hasLock;

  /// Host: panjang kunci saat ini bila diketahui; null
  /// berarti belum terbukti, bukan dianggap cukup.
  final int? currentLockLength;

  /// Host: biometrik perangkat tersedia saat ini.
  final bool biometricAvailable;
}

enum HutatsuPluginLockDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  notProfileSecurityPlugin,
  capabilityNotApproved,
  pluginNsfwBlocked,
  noLockPolicy,
  invalidBaseline,
}

/// Kebijakan efektif tervalidasi untuk host terapkan.
/// Immutable; setiap field sekurang-kurangnya seketat
/// baseline host.
class HutatsuPluginEffectiveLockPolicy {
  const HutatsuPluginEffectiveLockPolicy({
    required this.pluginId,
    required this.requireLock,
    required this.requireBiometric,
    required this.minLockLength,
    required this.autoLockMinutes,
    required this.lockOnBackground,
    required this.lockOnSwitch,
    required this.screenCaptureBlock,
    required this.blurInRecents,
    required this.adultContentAllowed,
    required this.maxUnlockAttempts,
    required this.lockSetupRequired,
    required this.lockLengthUpgradeRequired,
    required this.biometricFallbackToLock,
  });

  final String pluginId;
  final bool requireLock;
  final bool requireBiometric;
  final int minLockLength;
  final int? autoLockMinutes;
  final bool lockOnBackground;
  final bool lockOnSwitch;
  final bool screenCaptureBlock;
  final bool blurInRecents;

  /// Toggle 18+ host DAN tidak diblokir kebijakan/baseline.
  /// Plugin tidak pernah bisa membuat ini true sendiri.
  final bool adultContentAllowed;
  final int? maxUnlockAttempts;

  /// Kunci wajib tetapi host belum punya kunci: host wajib
  /// meminta pengguna membuat kunci lewat UI aplikasi
  /// sendiri sebelum profil dipakai.
  final bool lockSetupRequired;

  /// True: kunci saat ini terbukti lebih pendek dari
  /// minimum efektif. False: terbukti cukup. Null: host
  /// tidak tahu panjang saat ini — belum terbukti cukup.
  final bool? lockLengthUpgradeRequired;

  /// Biometrik diminta tetapi tidak tersedia: host jatuh
  /// ke kunci PIN aplikasi, tidak pernah membuka diam-diam.
  final bool biometricFallbackToLock;

  /// Ringkasan aman log: tanpa keadaan kunci pengguna.
  String get logSummary =>
      'lockPolicy plugin=$pluginId requireLock=$requireLock '
      'requireBiometric=$requireBiometric '
      'minLockLength=$minLockLength '
      'autoLockMinutes=$autoLockMinutes '
      'screenCaptureBlock=$screenCaptureBlock '
      'adultContentAllowed=$adultContentAllowed';
}

class HutatsuPluginLockResult {
  const HutatsuPluginLockResult(this.decision, {this.policy});

  final HutatsuPluginLockDecision decision;
  final HutatsuPluginEffectiveLockPolicy? policy;

  bool get isAllowed =>
      decision == HutatsuPluginLockDecision.allowed && policy != null;

  String get message => switch (decision) {
        HutatsuPluginLockDecision.allowed =>
          'Kebijakan keamanan profil tervalidasi dan boleh '
              'diterapkan host.',
        HutatsuPluginLockDecision.identityNotLoaded =>
          'Identitas profil belum termuat, kebijakan ditahan.',
        HutatsuPluginLockDecision.kidsProfile =>
          'Profil Kids tidak boleh memakai plugin keamanan '
              'profil dan tidak bisa dilonggarkan plugin.',
        HutatsuPluginLockDecision.incognito =>
          'Mode incognito tidak boleh memakai plugin '
              'keamanan profil.',
        HutatsuPluginLockDecision.notProfileSecurityPlugin =>
          'Plugin ini bukan plugin keamanan profil, ditahan.',
        HutatsuPluginLockDecision.capabilityNotApproved =>
          'Kemampuan kebijakan kunci belum disetujui '
              'eksplisit, ditahan.',
        HutatsuPluginLockDecision.pluginNsfwBlocked =>
          'Plugin dewasa butuh toggle 18+, kebijakan ditahan.',
        HutatsuPluginLockDecision.noLockPolicy =>
          'Plugin tidak menyatakan kebijakan kunci, ditahan.',
        HutatsuPluginLockDecision.invalidBaseline =>
          'Keadaan keamanan host tidak sah, kebijakan ditahan.',
      };
}

int? _tighterMin(int? baseline, int? policy) {
  if (baseline == null) return policy;
  if (policy == null) return baseline;
  return math.min(baseline, policy);
}

/// Rencanakan kebijakan efektif. Urutan fail-closed:
/// konteks profil (identitas/Kids/incognito) sebelum
/// baseline disentuh, lalu jenis+kemampuan+persetujuan,
/// NSFW plugin, kebijakan ada, baseline sah, baru merge
/// monotonik yang hanya memperketat.
HutatsuPluginLockResult hutatsuPluginPlanLockPolicy({
  required HutatsuPluginGateContext context,
  required HutatsuPluginDeclarativePlan plan,
  HutatsuPluginLockBaseline baseline =
      const HutatsuPluginLockBaseline(),
}) {
  HutatsuPluginLockResult blocked(HutatsuPluginLockDecision decision) =>
      HutatsuPluginLockResult(decision);

  if (!context.identityLoaded) {
    return blocked(HutatsuPluginLockDecision.identityNotLoaded);
  }
  if (context.isKids) {
    return blocked(HutatsuPluginLockDecision.kidsProfile);
  }
  if (context.isIncognito) {
    return blocked(HutatsuPluginLockDecision.incognito);
  }
  if (plan.kind != HutatsuPluginKind.profileSecurity) {
    return blocked(HutatsuPluginLockDecision.notProfileSecurityPlugin);
  }
  if (!plan.allowsHook(HutatsuPluginCapability.lockPolicyProvide) ||
      !context.approvedCapabilities
          .contains(HutatsuPluginCapability.lockPolicyProvide)) {
    return blocked(HutatsuPluginLockDecision.capabilityNotApproved);
  }
  if (plan.nsfw && !context.adultToggle18) {
    return blocked(HutatsuPluginLockDecision.pluginNsfwBlocked);
  }
  final policy = plan.lockPolicy;
  if (policy == null || policy.isEmpty) {
    return blocked(HutatsuPluginLockDecision.noLockPolicy);
  }
  if (baseline.minLockLength < hutatsuPluginLockMinLengthFloor ||
      baseline.minLockLength > hutatsuPluginLockMinLengthCeiling ||
      (baseline.autoLockMinutes != null &&
          (baseline.autoLockMinutes! < 0 ||
              baseline.autoLockMinutes! >
                  hutatsuPluginLockMaxAutoLockMinutes)) ||
      (baseline.maxUnlockAttempts != null &&
          (baseline.maxUnlockAttempts! <
                  hutatsuPluginLockMinUnlockAttempts ||
              baseline.maxUnlockAttempts! >
                  hutatsuPluginLockMaxUnlockAttempts)) ||
      (baseline.currentLockLength != null &&
          baseline.currentLockLength! <= 0)) {
    return blocked(HutatsuPluginLockDecision.invalidBaseline);
  }
  final requireBiometric =
      baseline.requireBiometric || policy.requireBiometric;
  // Biometrik tanpa kunci tidak berarti: meminta biometrik
  // sekaligus memperketat menjadi wajib kunci.
  final requireLock =
      baseline.requireLock || policy.requireLock || requireBiometric;
  final minLockLength = math.max(
    baseline.minLockLength,
    policy.minLockLength ?? baseline.minLockLength,
  );
  return HutatsuPluginLockResult(
    HutatsuPluginLockDecision.allowed,
    policy: HutatsuPluginEffectiveLockPolicy(
      pluginId: plan.pluginId,
      requireLock: requireLock,
      requireBiometric: requireBiometric,
      minLockLength: minLockLength,
      autoLockMinutes:
          _tighterMin(baseline.autoLockMinutes, policy.autoLockMinutes),
      lockOnBackground:
          baseline.lockOnBackground || policy.lockOnBackground,
      lockOnSwitch: baseline.lockOnSwitch || policy.lockOnSwitch,
      screenCaptureBlock:
          baseline.screenCaptureBlock || policy.screenCaptureBlock,
      blurInRecents: baseline.blurInRecents || policy.blurInRecents,
      adultContentAllowed: context.adultToggle18 &&
          !baseline.adultContentBlock &&
          !policy.adultContentBlock,
      maxUnlockAttempts: _tighterMin(
        baseline.maxUnlockAttempts,
        policy.maxUnlockAttempts,
      ),
      lockSetupRequired: requireLock && !baseline.hasLock,
      lockLengthUpgradeRequired: baseline.currentLockLength == null
          ? null
          : baseline.currentLockLength! < minLockLength,
      biometricFallbackToLock:
          requireBiometric && !baseline.biometricAvailable,
    ),
  );
}
