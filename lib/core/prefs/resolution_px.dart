// Daun murni (RB6 isi ulang 19): resolutionPx pindah dari
// core/playback/source_selection agar prefs/data_saver_prefs tidak
// mengimpor playback (pasangan playback<->prefs tidak lahir saat
// playback_prefs mengimpor prefs/haptics langsung).

/// Approximate vertical resolution (px) named by a quality label. Handles the
/// 4K/2K/FHD shorthand as well as bare numbers. Null when the label names no
/// resolution at all — 'auto', 'highest', or a bare server name like
/// 'Doodstream'.
int? resolutionPx(String? label) {
  if (label == null) return null;
  final l = label.toLowerCase();
  if (l.contains('2160') || l.contains('4k') || l.contains('uhd')) return 2160;
  if (l.contains('1440') || l.contains('2k')) return 1440;
  if (l.contains('1080') || l.contains('fhd')) return 1080;
  if (l.contains('720')) return 720;
  if (l.contains('480')) return 480;
  if (l.contains('360')) return 360;
  if (l.contains('240')) return 240;
  final m = RegExp(r'(\d{3,4})').firstMatch(l);
  return m != null ? int.tryParse(m.group(1)!) : null;
}
