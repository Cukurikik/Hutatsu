/// Gate toggle 18+ untuk aplikasi remaja (keputusan owner
/// 20 Des 2026: Mode Anak tidak ada, aplikasi hanya untuk remaja).
///
/// Konten/ekstensi 18+ hanya aktif bila pengguna menyatakan 18+
/// lewat toggle-nya (default mati di PlaybackPrefs). Menyalakan
/// toggle cukup butuh identitas termuat dan incognito mati:
/// tidak butuh login sehat dan tidak ada profil Kids yang
/// mengunci. Belum dinilai (rating tidak dikenal) bukan alasan
/// toggle terkunci permanen. Mematikan selalu boleh.
class SettingsAdultGate {
  const SettingsAdultGate({
    required this.identityLoaded,
    required this.signedInHealthy,
    required this.isKids,
    required this.incognito,
  });

  /// The profile store has loaded for the current user.
  final bool identityLoaded;

  /// Kept for call-site compatibility; a teen self-declaration
  /// does not require a signed-in session.
  final bool signedInHealthy;

  /// Kept for call-site compatibility; Kids mode no longer exists
  /// and a legacy flag never locks the 18+ toggle.
  final bool isKids;

  /// Incognito mode is on.
  final bool incognito;

  /// Whether the 18+ toggle may be turned ON in this state.
  bool get canEnable => identityLoaded && !incognito;

  /// Whether changing an adult setting to [value] is allowed:
  /// turning it off always is, turning it on needs [canEnable].
  bool allows(bool value) => !value || canEnable;
}
