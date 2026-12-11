import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/features/player/player_screen.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  PlayerScreen screen({bool? movie, bool tv = false}) => PlayerScreen(
    sourceId: SourceId('test'),
    episodes: const [
      Episode(id: EntityId('1'), title: 'Episode 1', number: 1, url: WebUrl('/1')),
    ],
    startIndex: 0,
    resume: ResumeStore(),
    resolveSources: (_) async => [],
    tmdbId: TmdbId(9),
    tmdbIsTv: tv,
    isMovie: movie,
  );

  test(
    'history/download player context recognizes an existing TMDB movie id',
    () {
      expect(screen().isMovie, isTrue);
      expect(screen(tv: true).isMovie, isFalse);
    },
  );
  test('explicit detail metadata wins over a movie fallback', () {
    expect(screen(movie: false).isMovie, isFalse);
  });
}
