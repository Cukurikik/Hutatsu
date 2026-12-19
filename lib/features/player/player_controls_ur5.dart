// UR5 — kontrol Player diperbarui: keputusan murni auto-hide, geometri
// thumbnail seek, dan label delta scrub. Tanpa widget/state supaya bisa
// diuji unit; pemanggil (player_screen/player_seek_bar) yang memegang timer.

/// Jeda auto-hide normal sesudah interaksi terakhir.
const Duration kPlayerAutoHideDelay = Duration(seconds: 4);

/// Saat kontrol ditahan (scrub/sheet/jeda/buffering), cek ulang sesingkat ini
/// alih-alih membiarkan timer mati — resume dari remote/sheet tutup tetap
/// berakhir auto-hide tanpa perlu ketukan baru.
const Duration kPlayerAutoHideRecheck = Duration(seconds: 1);

/// True bila kontrol TIDAK boleh disembunyikan sekarang: pengguna sedang
/// scrub (menahan thumb diam >4 detik pun), sheet pengaturan terbuka,
/// pemutaran jeda, atau buffering (spinner + kontrol harus tetap terbaca).
bool playerControlsHeld({
  required bool scrubbing,
  required bool sheetOpen,
  required bool playing,
  required bool buffering,
}) => scrubbing || sheetOpen || !playing || buffering;

/// Lebar bubble thumbnail seek: 168dp di trek lebar (perilaku lama persis),
/// menyusut proporsional di trek sempit (portrait/split-screen) supaya tidak
/// menelan >45% trek, lantai 112dp, tidak pernah melebihi trek itu sendiri.
double seekPreviewBubbleWidth(double trackWidth) {
  if (!trackWidth.isFinite || trackWidth <= 0) return 168;
  if (trackWidth < 112) return trackWidth;
  return (trackWidth * 0.45).clamp(112.0, 168.0);
}

/// Posisi kiri bubble: terpusat di thumb, dijepit utuh di dalam trek.
double seekPreviewBubbleLeft({
  required double fraction,
  required double trackWidth,
  required double bubbleWidth,
}) {
  if (!trackWidth.isFinite || trackWidth <= 0) return 0;
  final maxLeft = (trackWidth - bubbleWidth).clamp(0.0, double.infinity);
  return (fraction.clamp(0.0, 1.0) * trackWidth - bubbleWidth / 2).clamp(
    0.0,
    maxLeft,
  );
}

/// Label delta scrub dari posisi awal drag: "+1:23" / "-0:45" / "+1:02:03".
/// Kosong bila belum bergerak sekurang-kurangnya setengah detik.
String seekDeltaLabel(Duration target, Duration from) {
  final seconds = ((target - from).inMilliseconds / 1000).round();
  if (seconds == 0) return '';
  final sign = seconds > 0 ? '+' : '-';
  final abs = seconds.abs();
  final h = abs ~/ 3600;
  final m = (abs % 3600) ~/ 60;
  final s = (abs % 60).toString().padLeft(2, '0');
  return h > 0
      ? '$sign$h:${m.toString().padLeft(2, '0')}:$s'
      : '$sign$m:$s';
}
