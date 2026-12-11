import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  DownloadRecord base() => const DownloadRecord(
    id: EntityId('a'),
    sourceId: SourceId('s'),
    showId: ShowId('sh'),
    showTitle: 'T',
    showUrl: ShowUrl('u'),
    episodeId: EpisodeId('e'),
    episodeUrl: EpisodeUrl('eu'),
    episodeTitle: 'E1',
    category: 'sub',
    quality: '1080p',
    createdAt: 0,
  );

  test('isTorrent defaults to false and round-trips through the map', () {
    final rec = base();
    expect(rec.isTorrent, false);

    final t = rec.copyWith(isTorrent: true);
    expect(t.isTorrent, true);

    // Round-trips both ways.
    expect(DownloadRecord.fromMap(t.toMap()).isTorrent, true);
    expect(DownloadRecord.fromMap(rec.toMap()).isTorrent, false);
  });
}
