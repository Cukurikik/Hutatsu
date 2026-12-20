// R24 karakterisasi NuvioRef parse: test lama memin
// round-trip movie/episode; di sini dipin input rusak dari
// URL luar: skema/host/versi/tipe/id salah throw, season/
// episode non-numerik jadi null tanpa menggagalkan ref, dan
// parse source id menolak bagian kosong.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/nuvio/nuvio_ref.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('foreign scheme/host/version/type/id throw FormatException', () {
    for (final bad in [
      'https://ref?v=1&t=movie&m=5',
      'nuvio://other?v=1&t=movie&m=5',
      'nuvio://ref?v=2&t=movie&m=5',
      'nuvio://ref?v=1&t=book&m=5',
      'nuvio://ref?v=1&m=5',
      'nuvio://ref?v=1&t=tv',
      'nuvio://ref?v=1&t=tv&m=0',
      'nuvio://ref?v=1&t=tv&m=-1',
      'nuvio://ref?v=1&t=tv&m=abc',
    ]) {
      expect(() => NuvioRef.parse(WebUrl(bad)), throwsFormatException,
          reason: bad);
    }
    expect(NuvioRef.isRef(const WebUrl('nuvio://ref?v=1&t=tv&m=5')), isTrue);
    expect(NuvioRef.isRef(const WebUrl('hayase://ref?v=1')), isFalse);
  });

  test('non-numeric season/episode degrade to null, ref survives', () {
    final ref = NuvioRef.parse(
      const WebUrl('nuvio://ref?v=1&t=tv&m=5&s=x&e=y'),
    );
    expect(ref.tmdbId, 5);
    expect(ref.isTv, isTrue);
    expect(ref.season, isNull);
    expect(ref.episode, isNull);
  });

  test('withEpisode keeps identity, sets season-local numbering', () {
    const movie = NuvioRef(tmdbId: 9, mediaType: 'movie');
    expect(movie.isTv, isFalse);
    final ep = const NuvioRef(tmdbId: 9, mediaType: 'tv')
        .withEpisode(season: 2, episode: 7);
    expect((ep.tmdbId, ep.mediaType, ep.season, ep.episode), (9, 'tv', 2, 7));
    expect(NuvioRef.parse(WebUrl(ep.encode())), ep);
  });

  test('source id parse rejects empty tag or scraper', () {
    final parsed = parseNuvioSourceId('nuvio:tag1/scraper_a');
    expect(parsed?.repoTag, 'tag1');
    expect(parsed?.scraperId, 'scraper_a');
    expect(parseNuvioSourceId('nuvio:/scraper_a'), isNull);
    expect(parseNuvioSourceId('nuvio:tag1/'), isNull);
    expect(parseNuvioSourceId('seanime:tag1/scraper_a'), isNull);
    expect(nuvioSourceId('tag1', 'scraper_a'), 'nuvio:tag1/scraper_a');
    expect(nuvioRepoTag('repo-a'), matches(RegExp(r'^-?[0-9a-f]{16}$')));
    expect(nuvioRepoTag('repo-a'), isNot(nuvioRepoTag('repo-b')));
  });
}
