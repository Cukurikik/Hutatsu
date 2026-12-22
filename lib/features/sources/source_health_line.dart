import '../../core/playback/source_health_store.dart';

/// AY21: satu pintu teks baris kesehatan sumber bawaan
/// (film katalog+watch, novel katalog). Status tercatat
/// terlihat saat layar kosong/error; fallback ditawarkan,
/// aplikasi tidak berpindah sumber sendiri/diam-diam.
/// Teks persis pola novel AY22 supaya delegasi novel tidak
/// mengubah perilaku yang sudah terlihat pengguna.
String sourceHealthLine(String name, SourceHealthRecord? record) {
  if (record == null) {
    return 'Status kesehatan $name belum tercatat. '
        'Sumber lain bisa dipilih dari menu Sumber; '
        'aplikasi tidak berpindah sendiri.';
  }
  final status = switch (record.reason) {
    'error' => 'gagal menjawab',
    'timeout' => 'kehabisan waktu',
    'blocked' => 'terblokir',
    'slow' => 'lambat',
    _ => 'merespons',
  };
  return 'Kesehatan $name: $status. '
      'Sumber lain bisa dipilih dari menu Sumber; '
      'aplikasi tidak berpindah sendiri.';
}
