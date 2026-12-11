import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/features/downloads/episode_download_source_sheet.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test(
    'download identity uses the detail ID when history only has a URL',
    () async {
      expect(
        await resolveEpisodeDownloadShowId(
          sourceId: SourceId('source'),
          showUrl: ShowUrl('https://show.test/123'),
          downloads: const [],
          loadShowId: () async => '123',
        ),
        '123',
      );
      expect(
        await resolveEpisodeDownloadShowId(
          sourceId: SourceId('source'),
          showUrl: ShowUrl('https://show.test/123'),
          knownId: EntityId('123'),
          downloads: const [],
          loadShowId: () => throw StateError('must not fetch'),
        ),
        '123',
      );
    },
  );
  test(
    'existing download group is reused without another metadata request',
    () async {
      const record = DownloadRecord(
        id: EntityId('download'),
        sourceId: SourceId('source'),
        showId: ShowId('saved-group'),
        showTitle: 'Title',
        showUrl: ShowUrl('https://show.test/title'),
        episodeId: EpisodeId('1'),
        episodeUrl: EpisodeUrl('ep-1'),
        episodeTitle: 'First',
        category: 'sub',
        quality: '1080p',
        createdAt: 0,
      );
      expect(
        await resolveEpisodeDownloadShowId(
          sourceId: SourceId('source'),
          showUrl: record.showUrl,
          downloads: const [record],
          loadShowId: () => throw StateError('must not fetch'),
        ),
        'saved-group',
      );
    },
  );
  test(
    'missing canonical ID fails instead of creating a URL-named group',
    () async {
      expect(
        resolveEpisodeDownloadShowId(
          sourceId: SourceId('source'),
          showUrl: ShowUrl('https://show.test/123'),
          downloads: const [],
          loadShowId: () async => '',
        ),
        throwsStateError,
      );
    },
  );

  const original = Episode(
    id: EntityId('sub'),
    title: 'Episode 2',
    url: WebUrl('sub'),
    number: 2,
    season: 1,
  );
  const dub = Episode(
    id: EntityId('dub'),
    title: 'Episode 2 dubbed',
    url: WebUrl('dub'),
    number: 2,
    season: 1,
  );
  test(
    'alternate cut matches season and episode instead of its list position',
    () {
      expect(
        matchDownloadEpisode(original, const [
          Episode(
            id: EntityId('other'),
            title: 'Other season',
            url: WebUrl('other'),
            number: 2,
            season: 2,
          ),
          dub,
        ]),
        same(dub),
      );
    },
  );
  test(
    'ambiguous or missing alternate cut never downloads a different episode',
    () {
      expect(matchDownloadEpisode(original, const [dub, dub]), isNull);
      expect(matchDownloadEpisode(original, const []), isNull);
    },
  );
}
