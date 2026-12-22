import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/lnreader/novel_cloudflare.dart';
import 'package:hutatsu/core/mangayomi/mangayomi_manager.dart';
import 'package:hutatsu/core/provider/cf_solve_needed.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus76 RB2 jarum76: latch solve Cloudflare verbatim di luar definisi
// S74 normalizeCloudflareSolveUrl — CfSolveNeeded, extractor mangayomi,
// NovelCloudflare harus fail-closed satu definisi yang sama.
void main() {
  tearDown(() {
    CfSolveNeeded.clear(const HostName('good.example'));
    CfSolveNeeded.clear(const HostName('evil.example'));
    NovelCloudflare.clear();
  });

  test('CfSolveNeeded junk tidak menandai latch', () {
    for (final junk in [
      'javascript:alert(1)',
      'file:///etc/passwd',
      'https://user:pass@good.example/challenge',
      'https://good.example/challenge#frag',
      'https://good..example/challenge',
      'https://good.example:99999/challenge',
      'not a url',
      '',
    ]) {
      CfSolveNeeded.needsSolve(const HostName('good.example'), WebUrl(junk),
          sourceId: const SourceId('s76'));
      expect(CfSolveNeeded.hostFlagged(const HostName('good.example')),
          isFalse,
          reason: junk);
      expect(CfSolveNeeded.urlFor(const SourceId('s76')), isNull,
          reason: junk);
    }
  });

  test('CfSolveNeeded host kunci diikat host URL tervalidasi', () {
    CfSolveNeeded.needsSolve(
        const HostName('evil.example'),
        const WebUrl('https://good.example/challenge?x=1'),
        sourceId: const SourceId('s76'));
    expect(CfSolveNeeded.hostFlagged(const HostName('evil.example')), isFalse);
    expect(CfSolveNeeded.hostFlagged(const HostName('good.example')), isTrue);
    expect(CfSolveNeeded.urlFor(const SourceId('s76')),
        'https://good.example/challenge?x=1');
  });

  test('extractor mangayomi fail-closed', () {
    StateError err(String u) => StateError('Cloudflare challenge at $u');
    expect(
        mangayomiCloudflareChallengeUrl(
            err('https://good.example/challenge?x=1')),
        'https://good.example/challenge?x=1');
    for (final junk in [
      'javascript:alert(1)',
      'https://user:pass@good.example/challenge',
      'https://good.example/challenge#frag',
      'https://good.example/challenge some prose',
      'https://good..example/challenge',
    ]) {
      expect(mangayomiCloudflareChallengeUrl(err(junk)), isNull,
          reason: junk);
    }
  });

  test('NovelCloudflare junk dibuang, pending sah lama utuh', () {
    NovelCloudflare.needsSolve(const WebUrl('javascript:alert(1)'));
    expect(NovelCloudflare.pendingUrl, isNull);
    NovelCloudflare.needsSolve(
        const WebUrl('https://good.example/challenge'));
    expect(NovelCloudflare.pendingUrl, 'https://good.example/challenge');
    NovelCloudflare.needsSolve(
        const WebUrl('https://user@evil.example/x#frag'));
    expect(NovelCloudflare.pendingUrl, 'https://good.example/challenge');
  });
}
