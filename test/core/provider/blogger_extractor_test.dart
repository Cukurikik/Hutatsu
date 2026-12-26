import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Blogger extractor (27 Dec 2026): Samehadaku/Anoboy episode pages
/// embed blogger.com/video.g; before this extractor existed,
/// extractVideo rejected the host and the providers handed the embed
/// HTML page to mpv, so built-in streaming video never started.
/// Fixture shape is the live probe of 2026-12-27 (sanitised): escaped
/// googlevideo URLs, itag 18+22 duplicated (first per itag plays,
/// duplicates 403), one URL without itag.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderManager manager;
  setUp(() => manager = ProviderManager(dio: Dio()));
  tearDown(() => manager.disposeAll());

  const fixture = r'''
<html><script>var data = [null,[["https://rr3---sn-x.googlevideo.com/videoplayback?expire\u003d1798349326\u0026itag\u003d18\u0026source\u003dblogger\u0026sig\u003dFIRST18"],["https://rr3---sn-x.googlevideo.com/videoplayback?expire\u003d1798349326\u0026itag\u003d22\u0026source\u003dblogger\u0026sig\u003dFIRST22"],["https://rr3---sn-x.googlevideo.com/videoplayback?expire\u003d1798349326\u0026itag\u003d18\u0026source\u003dblogger\u0026sig\u003dDUPE18"],["https://rr3---sn-x.googlevideo.com/videoplayback?expire\u003d1798349326\u0026source\u003dblogger"]]];</script></html>
''';

  test('blogger parse: first per itag, quality, headers, sorted desc',
      () async {
    await manager.loadExtractor(
      extractorId: ExtractorId('blogger'),
      jsSource: File('extractors/blogger.js').readAsStringSync(),
    );
    await manager.load(
      sourceId: SourceId('probe'),
      jsSource: '''
        function getInfo() { return { name: 'probe' }; }
        function getVideoSources(url) {
          return globalThis.__bloggerParse(url);
        }
      ''',
    );
    final sources = await manager
        .get(EntityId('probe'))!
        .getVideoSources(EpisodeUrl(fixture));
    expect(sources.map((s) => s.quality), ['720p', '360p']);
    expect(sources.first.url, contains('sig=FIRST22'));
    expect(sources.last.url, contains('sig=FIRST18'));
    expect(sources.first.headers?['Referer'], 'https://www.blogger.com/');
    expect(sources.first.headers?['User-Agent'], contains('Chrome'));
  });

  test('blogger extractor registers blogger.com host for extractVideo',
      () async {
    await manager.loadExtractor(
      extractorId: ExtractorId('blogger'),
      jsSource: File('extractors/blogger.js').readAsStringSync(),
    );
    await manager.load(
      sourceId: SourceId('probe2'),
      jsSource: '''
        function getInfo() { return { name: 'probe2' }; }
        function getVideoSources(url) {
          return extractVideo(url, {}).then(
            function () { return [{ url: 'https://x.test/v.mp4' }]; },
            function (e) {
              return [{ url: 'https://x.test/err', quality: String(e) }];
            });
        }
      ''',
    );
    // No network in test: fetch fails inside extract(), which must be a
    // fetch error, never "No extractor for host: blogger.com".
    final sources = await manager
        .get(EntityId('probe2'))!
        .getVideoSources(
          EpisodeUrl('https://www.blogger.com/video.g?token=TEST'),
        );
    expect(sources.single.quality, isNot(contains('No extractor')));
  });

  test('built-in streaming providers throw instead of embed fallback', () {
    for (final name in ['samehadaku', 'anoboy', 'nimegami']) {
      final js = File('providers/$name.js').readAsStringSync();
      expect(js, isNot(contains("quality: 'embed'")), reason: name);
      expect(js, contains('no playable sources'), reason: name);
    }
  });
}
