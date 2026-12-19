/// Batas remaja/18+ Hutatsu (keputusan owner 20 Des 2026).
///
/// Aplikasi ini untuk remaja: tidak ada Mode Anak. Satu-satunya
/// batas umur adalah konten/ekstensi 18+, yang hanya aktif bila
/// pengguna menyatakan 18+ lewat toggle (default mati).
/// Sumber/konten yang belum dinilai (unrated) TIDAK otomatis
/// dianggap 18+ dan tidak terkunci permanen.
library;

enum ContentAgeRating {
  /// Belum dinilai: tampil untuk remaja, bukan 18+ terselubung.
  unrated,

  /// Dinilai aman untuk remaja.
  teen,

  /// Dinilai 18+: tersembunyi/nonaktif sampai toggle 18+ menyala.
  adult18,
}

/// Apakah konten dengan [rating] boleh tampil/aktif.
bool teenContentVisible({
  required ContentAgeRating rating,
  required bool adultToggleEnabled,
}) =>
    rating != ContentAgeRating.adult18 || adultToggleEnabled;

/// Klasifikasi dari flag nsfw sumber: nsfw = 18+, selain itu
/// belum dinilai (bukan terkunci).
ContentAgeRating ratingFromNsfwFlag(bool? nsfw) =>
    nsfw == true ? ContentAgeRating.adult18 : ContentAgeRating.unrated;
