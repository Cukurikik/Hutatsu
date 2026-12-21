import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import '../../core/stremio/stremio_ref.dart';

/// Tag pojok kartu hasil pencarian. Dipindah dari search_screen
/// (god file, ratchet vc23875); logika persis sama.
List<String> searchCardTags(
  MediaItem m, {
  required bool stremioSearch,
}) {
  // Quality is NOT here — it has its own top-right corner on the card.
  final t = <String>[];
  if ((m.dubCount ?? 0) > 0) t.add('DUB');
  if ((m.subCount ?? 0) > 0 && t.length < 2) t.add('SUB');
  // Stremio rows skip the MOVIE/SERIES type pills.
  if (stremioSearch && m.sourceId == stremioSourceId) return t;
  if (t.isEmpty && m.type == ProviderType.movie) {
    t.add('MOVIE');
  }
  return t;
}
