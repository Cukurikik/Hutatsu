import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart';
import 'package:hutatsu/core/mangayomi/mangayomi_manager.dart';
import 'package:hutatsu/core/provider/cf_solve_needed.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus78 RB2 jarum77 reviewer RB3: clear(host pemanggil) tak bertemu
// kunci host URL tervalidasi, trailing-dot/uppercase tak bertemu,
// normalize verbatim tak kanonik, extractor mangayomi menelan tanda
// baca penutup ke path.
void main() {
  tearDown(() {
    for (final h in [
      'good.example',
      'evil.example',
      'caller.example',
      'other.example',
    ]) {
      CfSolveNeeded.clear(HostName(h));
    }
  });

  test('clear host pemanggil membersihkan latch host URL tervalidasi', () {
    CfSolveNeeded.needsSolve(
        const HostName('caller.example'),
        const WebUrl('https://good.example/challenge?x=1'),
        sourceId: const SourceId('s78'));
    // Pin siklus76 utuh: flag host pemanggil tetap false (anti-spoof).
    expect(CfSolveNeeded.hostFlagged(const HostName('caller.example')),
        isFalse);
    expect(
        CfSolveNeeded.hostFlagged(const HostName('good.example')), isTrue);
    CfSolveNeeded.clear(const HostName('caller.example'));
    expect(
        CfSolveNeeded.hostFlagged(const HostName('good.example')), isFalse);
    expect(CfSolveNeeded.urlFor(const SourceId('s78')), isNull);
  });

  test('alias clear basi tidak membersihkan latch baru host sama', () {
    CfSolveNeeded.needsSolve(
        const HostName('caller.example'),
        const WebUrl('https://good.example/challenge'),
        sourceId: const SourceId('s78'));
    CfSolveNeeded.clear(const HostName('good.example'));
    CfSolveNeeded.needsSolve(
        const HostName('other.example'),
        const WebUrl('https://good.example/challenge'),
        sourceId: const SourceId('s78b'));
    CfSolveNeeded.clear(const HostName('caller.example'));
    expect(
        CfSolveNeeded.hostFlagged(const HostName('good.example')), isTrue);
    expect(CfSolveNeeded.urlFor(const SourceId('s78b')),
        'https://good.example/challenge');
  });

  test('trailing-dot dan uppercase host bertemu kunci kanonik', () {
    CfSolveNeeded.needsSolve(
        const HostName('caller.example'),
        const WebUrl('https://GOOD.example./challenge'),
        sourceId: const SourceId('s78'));
    expect(
        CfSolveNeeded.hostFlagged(const HostName('good.example')), isTrue);
    expect(CfSolveNeeded.hostFlagged(const HostName('GOOD.example.')),
        isTrue);
    expect(CfSolveNeeded.urlFor(const SourceId('s78')),
        'https://good.example/challenge');
    CfSolveNeeded.clear(const HostName('Good.Example.'));
    expect(
        CfSolveNeeded.hostFlagged(const HostName('good.example')), isFalse);
  });

  test('normalizeCloudflareSolveUrl kanonik, path+query sah utuh', () {
    expect(
        normalizeCloudflareSolveUrl(
            'HTTPS://GOOD.example.:443/a/../challenge?x=1', ''),
        'https://good.example/challenge?x=1');
    expect(
        normalizeCloudflareSolveUrl('http://good.example:80/challenge', ''),
        'http://good.example/challenge');
    expect(
        normalizeCloudflareSolveUrl(
            'https://good.example:8443/challenge?x=1', ''),
        'https://good.example:8443/challenge?x=1');
    expect(normalizeCloudflareSolveUrl('javascript:alert(1)', ''), '');
  });

  test('extractor mangayomi membuang tanda baca penutup ekor URL', () {
    StateError err(String u) => StateError('Cloudflare challenge at $u');
    expect(
        mangayomiCloudflareChallengeUrl(
            err('https://good.example/challenge).')),
        'https://good.example/challenge');
    expect(
        mangayomiCloudflareChallengeUrl(
            err('https://good.example/challenge,')),
        'https://good.example/challenge');
    expect(
        mangayomiCloudflareChallengeUrl(
            err('https://good.example/challenge?x=1)')),
        'https://good.example/challenge?x=1');
    // Pin: kurung seimbang di query sah dipertahankan.
    expect(
        mangayomiCloudflareChallengeUrl(
            err('https://good.example/challenge?x=(1)')),
        'https://good.example/challenge?x=(1)');
    expect(mangayomiCloudflareChallengeUrl(err('javascript:alert(1)')),
        isNull);
  });
}
