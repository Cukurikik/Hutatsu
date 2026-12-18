/// Kebijakan keamanan profil deklaratif plugin Hutatsu.
///
/// Kebijakan adalah DATA di dalam entry terverifikasi hash
/// yang HANYA boleh MEMPERKETAT keamanan profil: meminta
/// kunci profil, biometrik, kunci otomatis, blokir tangkap
/// layar (FLAG_SECURE), dan blokir konten dewasa. Plugin
/// tidak pernah menerima PIN, token, atau kredensial apa
/// pun, tidak membuka kunci, dan tidak menjalankan prompt
/// biometrik — kunci profil/PIN/biometrik tetap diminta dan
/// diverifikasi aplikasi sendiri (ProfileLockStore/
/// local_auth bawaan). Field boolean hanya boleh `true`
/// (memperketat); `false` ditolak parser supaya deklarasi
/// pelonggaran tidak pernah ada, dan tidak ada field untuk
/// menyalakan toggle 18+ atau melonggarkan profil Kids.
///
/// Fail-closed: hanya kind=profileSecurity dengan hook
/// lockPolicyProvide (sensitif, persetujuan eksplisit per
/// kemampuan), field tertutup, tanpa field kredensial,
/// nilai numerik dibatasi parser.
library;

import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';

const int hutatsuPluginLockMinLengthFloor = 4;
const int hutatsuPluginLockMinLengthCeiling = 12;
const int hutatsuPluginLockMaxAutoLockMinutes = 1440;
const int hutatsuPluginLockMinUnlockAttempts = 3;
const int hutatsuPluginLockMaxUnlockAttempts = 10;

/// Kebijakan pengetat terverifikasi dari entry; immutable.
/// Semua boolean berarti "diminta diperketat"; tidak ada
/// nilai yang berarti melonggarkan.
class HutatsuPluginLockPolicy {
  const HutatsuPluginLockPolicy({
    this.requireLock = false,
    this.requireBiometric = false,
    this.minLockLength,
    this.autoLockMinutes,
    this.lockOnBackground = false,
    this.lockOnSwitch = false,
    this.screenCaptureBlock = false,
    this.blurInRecents = false,
    this.adultContentBlock = false,
    this.maxUnlockAttempts,
  });

  /// Profil wajib punya kunci (PIN aplikasi sendiri).
  final bool requireLock;

  /// Buka kunci wajib biometrik aplikasi sendiri; PIN
  /// aplikasi tetap fallback, plugin tidak melihat hasil
  /// prompt selain keputusan host menerapkan kebijakan.
  final bool requireBiometric;

  /// Panjang kunci minimum yang diminta (4..12).
  final int? minLockLength;

  /// Kunci otomatis sesudah menit ini (0 = segera).
  final int? autoLockMinutes;
  final bool lockOnBackground;
  final bool lockOnSwitch;

  /// Minta host memasang FLAG_SECURE / perlindungan
  /// tangkap layar setara di platform lain.
  final bool screenCaptureBlock;
  final bool blurInRecents;

  /// Konten dewasa diblokir walau toggle 18+ menyala;
  /// kebalikannya (menyalakan 18+) tidak bisa dinyatakan.
  final bool adultContentBlock;

  /// Batas percobaan buka kunci sebelum lockout host.
  final int? maxUnlockAttempts;

  bool get isEmpty =>
      !requireLock &&
      !requireBiometric &&
      minLockLength == null &&
      autoLockMinutes == null &&
      !lockOnBackground &&
      !lockOnSwitch &&
      !screenCaptureBlock &&
      !blurInRecents &&
      !adultContentBlock &&
      maxUnlockAttempts == null;
}

const Set<String> _lockPolicyFields = {
  'requireLock',
  'requireBiometric',
  'minLockLength',
  'autoLockMinutes',
  'lockOnBackground',
  'lockOnSwitch',
  'screenCaptureBlock',
  'blurInRecents',
  'adultContentBlock',
  'maxUnlockAttempts',
};

/// Parse blok `lockPolicy` entry. Null bila bentuk apa pun
/// tidak sah (pemanggil memetakan ke reject entry).
/// [hooks] wajib memuat lockPolicyProvide.
HutatsuPluginLockPolicy? hutatsuPluginParseLockPolicy(
  Object? raw,
  List<HutatsuPluginCapability> hooks,
) {
  if (!hooks.contains(HutatsuPluginCapability.lockPolicyProvide)) {
    return null;
  }
  if (raw is! Map<String, dynamic> || raw.isEmpty) return null;
  if (hutatsuPluginHasCredentialField(raw)) return null;
  for (final key in raw.keys) {
    if (!_lockPolicyFields.contains(key)) return null;
  }
  bool? tighteningBool(String key) {
    if (!raw.containsKey(key)) return false;
    // Hanya true: false adalah deklarasi pelonggaran/
    // no-op yang tidak boleh dinyatakan plugin.
    return raw[key] == true ? true : null;
  }

  final requireLock = tighteningBool('requireLock');
  final requireBiometric = tighteningBool('requireBiometric');
  final lockOnBackground = tighteningBool('lockOnBackground');
  final lockOnSwitch = tighteningBool('lockOnSwitch');
  final screenCaptureBlock = tighteningBool('screenCaptureBlock');
  final blurInRecents = tighteningBool('blurInRecents');
  final adultContentBlock = tighteningBool('adultContentBlock');
  if (requireLock == null ||
      requireBiometric == null ||
      lockOnBackground == null ||
      lockOnSwitch == null ||
      screenCaptureBlock == null ||
      blurInRecents == null ||
      adultContentBlock == null) {
    return null;
  }
  int? boundedInt(String key, int min, int max) {
    if (!raw.containsKey(key)) return -1;
    final value = raw[key];
    if (value is! int || value < min || value > max) return null;
    return value;
  }

  final minLockLength = boundedInt(
    'minLockLength',
    hutatsuPluginLockMinLengthFloor,
    hutatsuPluginLockMinLengthCeiling,
  );
  final autoLockMinutes = boundedInt(
    'autoLockMinutes',
    0,
    hutatsuPluginLockMaxAutoLockMinutes,
  );
  final maxUnlockAttempts = boundedInt(
    'maxUnlockAttempts',
    hutatsuPluginLockMinUnlockAttempts,
    hutatsuPluginLockMaxUnlockAttempts,
  );
  if (minLockLength == null ||
      autoLockMinutes == null ||
      maxUnlockAttempts == null) {
    return null;
  }
  final policy = HutatsuPluginLockPolicy(
    requireLock: requireLock,
    requireBiometric: requireBiometric,
    minLockLength: minLockLength < 0 ? null : minLockLength,
    autoLockMinutes: autoLockMinutes < 0 ? null : autoLockMinutes,
    lockOnBackground: lockOnBackground,
    lockOnSwitch: lockOnSwitch,
    screenCaptureBlock: screenCaptureBlock,
    blurInRecents: blurInRecents,
    adultContentBlock: adultContentBlock,
    maxUnlockAttempts: maxUnlockAttempts < 0 ? null : maxUnlockAttempts,
  );
  return policy.isEmpty ? null : policy;
}
