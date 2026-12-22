/// Siklus repo/ekstensi AY24: satu kosakata keadaan bersama
/// semua ekosistem untuk tahap instal per baris, hasil tambah
/// repo, dan impak hapus repo berkepemilikan bersama.
///
/// Murni tanpa Flutter supaya keputusan keadaan teruji tanpa
/// graf widget. Setiap permukaan (katalog terkelola, TV,
/// progress katalog, layar repo per ekosistem) memetakan
/// keadaan lokalnya ke enum ini; tidak ada permukaan yang
/// mengarang tahap sendiri-sendiri lagi. Keadaan yang tidak
/// diketahui dinyatakan apa adanya (sakelar tak diketahui,
/// unavailable) — tidak pernah dinaikkan jadi klaim menyala
/// atau terpasang.
library;

/// Tahap instal satu baris ekstensi/sumber, semua ekosistem.
enum ExtensionInstallStage {
  /// Keadaan tidak bisa dibuktikan (index belum ada, entri
  /// tak tersedia, status instal tak diketahui).
  unavailable,

  /// Belum terpasang dan bisa dipasang.
  notInstalled,

  /// Pemasangan/pembaruan sedang berjalan untuk baris ini.
  installing,

  /// Terpasang dan sakelarnya menyala untuk profil aktif.
  installedEnabled,

  /// Terpasang tapi sakelarnya mati untuk profil aktif.
  installedDisabled,

  /// Terpasang, tapi keadaan sakelar tidak diketahui
  /// permukaan ini — jangan diklaim menyala.
  installedSwitchUnknown,

  /// Terpasang dan versi lebih baru tersedia.
  updateAvailable,

  /// Percobaan pasang terakhir gagal; boleh dicoba lagi.
  failed,
}

extension ExtensionInstallStageFacts on ExtensionInstallStage {
  bool get isInstalled => switch (this) {
    ExtensionInstallStage.installedEnabled ||
    ExtensionInstallStage.installedDisabled ||
    ExtensionInstallStage.installedSwitchUnknown ||
    ExtensionInstallStage.updateAvailable => true,
    _ => false,
  };

  bool get isBusy => this == ExtensionInstallStage.installing;

  /// Baris boleh menawarkan aksi Pasang/Coba lagi.
  bool get canInstall => switch (this) {
    ExtensionInstallStage.notInstalled ||
    ExtensionInstallStage.failed => true,
    _ => false,
  };
}

/// Derivasi satu pintu dari fakta mentah permukaan mana pun.
///
/// Precedence jujur: [unavailable] mengalahkan segalanya
/// (keadaan tak terbukti tidak boleh tampil sebagai tahap
/// nyata), lalu [installing] (kerja berjalan adalah fakta
/// terkuat saat ini), lalu update (hanya bila terpasang),
/// lalu gagal, lalu keadaan terpasang/sakelar.
/// [installed] null berarti status instal tidak diketahui.
ExtensionInstallStage extensionInstallStage({
  required bool? installed,
  bool? enabled,
  bool installing = false,
  bool updateAvailable = false,
  bool failed = false,
  bool unavailable = false,
}) {
  if (unavailable || installed == null) {
    return ExtensionInstallStage.unavailable;
  }
  if (installing) return ExtensionInstallStage.installing;
  if (installed && updateAvailable) {
    return ExtensionInstallStage.updateAvailable;
  }
  if (failed) return ExtensionInstallStage.failed;
  if (!installed) return ExtensionInstallStage.notInstalled;
  return switch (enabled) {
    true => ExtensionInstallStage.installedEnabled,
    false => ExtensionInstallStage.installedDisabled,
    null => ExtensionInstallStage.installedSwitchUnknown,
  };
}

/// Hasil tambah repo bernama: duplikat tidak boleh dilaporkan
/// sebagai tambahan baru.
enum RepoAddOutcome {
  /// Repo baru diambil dari jaringan dan ditambahkan.
  addedNew,

  /// Repo sudah ada di perangkat milik profil lain dan kini
  /// diklaim profil aktif tanpa fetch ulang.
  claimedExisting,

  /// Repo sudah ada di profil aktif; tambah adalah no-op.
  alreadyInProfile,
}

RepoAddOutcome repoAddOutcome({
  required bool wasVisibleToProfile,
  required bool wasStoredOnDevice,
}) {
  if (wasVisibleToProfile) return RepoAddOutcome.alreadyInProfile;
  if (wasStoredOnDevice) return RepoAddOutcome.claimedExisting;
  return RepoAddOutcome.addedNew;
}

/// Impak hapus repo terhadap kepemilikan bersama antar-profil.
enum RepoRemoveImpact {
  /// Profil aktif pemilik terakhir: repo dihapus dari
  /// perangkat (ekstensi terpasangnya ikut dilepas).
  lastOwnerRemovedFromDevice,

  /// Profil lain masih memakai repo ini: repo dan ekstensi
  /// terpasangnya tetap di perangkat untuk mereka; hanya
  /// klaim/sakelar profil aktif yang pergi.
  otherProfilesKeepOnDevice,

  /// Repo tidak ada di profil aktif; hapus adalah no-op.
  notInProfile,
}

RepoRemoveImpact repoRemoveImpact({
  required bool inProfile,
  required int otherOwnerCount,
}) {
  if (!inProfile) return RepoRemoveImpact.notInProfile;
  return otherOwnerCount > 0
      ? RepoRemoveImpact.otherProfilesKeepOnDevice
      : RepoRemoveImpact.lastOwnerRemovedFromDevice;
}
