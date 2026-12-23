import '../prefs/data_saver_prefs.dart';
import 'low_end_device.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

final RegExp _tmdbSize = RegExp(r'image\.tmdb\.org/t/p/[^/]+/');

/// [url] asked from TMDB at the smallest size that still covers [pixelWidth]
/// screen pixels. TMDB backdrops come as "original" (usually 3840 px wide),
/// which a 720p TV had to download, shrink and upload for every title,
/// stalling the screen for up to a second. Low-end TVs never go past w1280.
/// Art from anywhere else is returned unchanged.
ImageUrl tvArtUrl(WebUrl url, double pixelWidth) {
  if (!url.contains('image.tmdb.org/t/p/')) return ImageUrl(url);
  final String size;
  if (pixelWidth <= 300) {
    size = 'w300';
  } else if (pixelWidth <= 780) {
    size = 'w780';
  } else if (pixelWidth <= 1280 || LowEndDevice.isLowEnd) {
    size = 'w1280';
  } else {
    size = 'original';
  }
  final effective = DataSaverPrefs.effectiveTmdbSize(size);
  return ImageUrl(
    url.replaceFirst(_tmdbSize, 'image.tmdb.org/t/p/$effective/'),
  );
}
