/// Permukaan pengguna plugin Hutatsu — seam UI deklaratif 16 jenis.
///
/// Audit P1 (19 Des 2026) pada branch ini: inti deklaratif plugin
/// ekstensi (`lib/core/hutatsu_plugin_extension/`, gate + katalog
/// entry terpin hash) sudah ada, tetapi TIDAK ada permukaan
/// pengguna plugin sama sekali — Settings hanya menyebut kata
/// "plugins" sebagai kata kunci pencarian sumber. Fondasi plugin
/// umum, seam pemasangan, seam eksekusi, dan 15 jenis plugin lain
/// hidup di branch ronde lain dan belum merge ke branch ini.
///
/// Modul ini menyatukan ke-16 jenis ke satu permukaan jujur:
/// tiap jenis tampil dengan permukaan tujuannya dan status
/// sebenarnya di branch ini. Hanya ekstensi yang intinya siap
/// deklaratif di sini; sisanya dinyatakan menunggu merge, bukan
/// diklaim aktif. Tidak ada pemasangan/aktivasi/eksekusi kode
/// pihak ketiga dari permukaan ini — plugin hanya pernah
/// deklaratif (data yang ditafsirkan host), tidak pernah kode
/// arbitrer, dan tanpa kredensial.
///
/// Gate fail-closed urutan sama dengan gate inti ekstensi:
/// identitas belum termuat → profil Kids → incognito. Saat
/// terblokir, daftar plugin tidak ditampilkan sama sekali.
library;

/// Enam belas jenis plugin yang disetujui owner.
enum PluginSurfaceKind {
  player,
  reader,
  metadata,
  extension,
  sync,
  tracker,
  lyrics,
  recommendations,
  downloads,
  cast,
  theme,
  accessibility,
  backupImport,
  notifications,
  search,
  profileSecurity,
}

/// Status sebenarnya satu jenis plugin di branch ini.
enum PluginSurfaceStatus {
  /// Inti deklaratif + gate sudah ada di branch ini; belum ada
  /// plugin terpasang yang bisa diaktifkan dari permukaan ini.
  declarativeCoreReady,

  /// Ronde jenis ini belum merge ke branch ini.
  awaitingMerge,
}

/// Satu baris permukaan plugin.
class PluginSurfaceEntry {
  const PluginSurfaceEntry({
    required this.kind,
    required this.title,
    required this.surface,
    required this.status,
  });

  final PluginSurfaceKind kind;
  final String title;

  /// Permukaan pengguna tempat jenis ini menyatu.
  final String surface;
  final PluginSurfaceStatus status;
}

/// Ke-16 jenis, urutan tetap. Hanya ekstensi siap di branch ini.
const List<PluginSurfaceEntry> pluginSurfaceEntries = [
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.player,
    title: 'Player plugins',
    surface: 'Player controls and playback options',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.reader,
    title: 'Reader plugins',
    surface: 'Reader settings and reading view',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.metadata,
    title: 'Metadata plugins',
    surface: 'Title detail and artwork',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.extension,
    title: 'Extension plugins',
    surface: 'Sources and site catalogues',
    status: PluginSurfaceStatus.declarativeCoreReady,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.sync,
    title: 'Sync plugins',
    surface: 'Library sync across devices',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.tracker,
    title: 'Tracker plugins',
    surface: 'Connected services and tracking',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.lyrics,
    title: 'Lyrics plugins',
    surface: 'Echo lyrics view',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.recommendations,
    title: 'Recommendation plugins',
    surface: 'Home recommendation rows',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.downloads,
    title: 'Download plugins',
    surface: 'Downloads queue and budgets',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.cast,
    title: 'Cast plugins',
    surface: 'Cast and TV playback',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.theme,
    title: 'Theme plugins',
    surface: 'Appearance and themes',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.accessibility,
    title: 'Accessibility plugins',
    surface: 'Text scale, contrast and semantics',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.backupImport,
    title: 'Backup and import plugins',
    surface: 'Backup, export and import',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.notifications,
    title: 'Notification plugins',
    surface: 'Release and episode notifications',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.search,
    title: 'Search plugins',
    surface: 'Search and discovery',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
  PluginSurfaceEntry(
    kind: PluginSurfaceKind.profileSecurity,
    title: 'Profile security plugins',
    surface: 'Profile lock and safety',
    status: PluginSurfaceStatus.awaitingMerge,
  ),
];

/// Konteks gate permukaan plugin. Semua wajib eksplisit dari
/// pemanggil; tidak ada default longgar.
class PluginSurfaceGateContext {
  const PluginSurfaceGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;
}

/// Alasan permukaan plugin terblokir.
enum PluginSurfaceBlock { none, identityNotLoaded, kidsProfile, incognito }

/// Evaluasi gate fail-closed: identitas, lalu Kids, lalu incognito.
PluginSurfaceBlock pluginSurfaceBlock(PluginSurfaceGateContext context) {
  if (!context.identityLoaded) {
    return PluginSurfaceBlock.identityNotLoaded;
  }
  if (context.isKids) return PluginSurfaceBlock.kidsProfile;
  if (context.incognito) return PluginSurfaceBlock.incognito;
  return PluginSurfaceBlock.none;
}

/// Baris yang boleh tampil. Terblokir = kosong, tanpa pengecualian
/// per jenis (Kids/incognito tidak melihat daftar plugin).
List<PluginSurfaceEntry> visiblePluginSurfaceEntries(
  PluginSurfaceGateContext context,
) {
  if (pluginSurfaceBlock(context) != PluginSurfaceBlock.none) {
    return const [];
  }
  return pluginSurfaceEntries;
}

/// Label status jujur untuk satu baris.
String pluginSurfaceStatusLabel(PluginSurfaceStatus status) =>
    switch (status) {
      PluginSurfaceStatus.declarativeCoreReady =>
        'Declarative core ready · none installed',
      PluginSurfaceStatus.awaitingMerge => 'Not yet available in this build',
    };

/// Pesan blokir jujur untuk permukaan.
String pluginSurfaceBlockMessage(PluginSurfaceBlock block) => switch (block) {
  PluginSurfaceBlock.none => '',
  PluginSurfaceBlock.identityNotLoaded =>
    'Plugins are unavailable until your profile has loaded.',
  PluginSurfaceBlock.kidsProfile =>
    'Plugins are not available on a Kids profile.',
  PluginSurfaceBlock.incognito =>
    'Plugins are not available while incognito mode is on.',
};
