import 'package:hive/hive.dart';

/// Daun baca-saja untuk saklar auto-track tracker.
///
/// Nilai tetap tinggal di box `playback_prefs` kunci `autoTrack`
/// (ditulis `PlaybackPrefs.setAutoTrack` dari Settings) — file ini
/// hanya memindah jalur BACANYA keluar dari core/playback supaya
/// core/tracker tidak perlu mengimpor PlaybackPrefs utuh (pasangan
/// bidirectional tracker<->playback, RB6 isi ulang 25).
///
/// Default ON persis seperti sebelumnya: box belum terbuka (test /
/// startup awal) atau nilai rusak membaca true, bukan diam-diam
/// mematikan sinkronisasi tracker.
class AutoTrackPrefs {
  const AutoTrackPrefs._();

  // Bukan deklarasi pemilik: box milik PlaybackPrefs.
  static const String _prefsName = 'playback_prefs';
  static const String key = 'autoTrack';

  static bool get enabled {
    if (!Hive.isBoxOpen(_prefsName)) return true;
    final Object? value = Hive.box(_prefsName).get(key, defaultValue: true);
    return value is bool ? value : true;
  }
}
