import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/mangayomi/mangayomi_source_id.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:zangetsu_source_bridge/zangetsu_source_bridge.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test(
    'reads the declared Mangayomi content type from a stable source key',
    () {
      expect(
        mangayomiContentTypeOf(SourceId('mg:repo:0:0:17')),
        MangayomiContentType.manga,
      );
      expect(
        mangayomiContentTypeOf(SourceId('mg:repo:1:1:23')),
        MangayomiContentType.video,
      );
      expect(
        mangayomiContentTypeOf(SourceId('mg:repo:1:1:-228451656')),
        MangayomiContentType.video,
      );
      expect(
        mangayomiContentTypeOf(SourceId('mg:repo:2:0:31')),
        MangayomiContentType.novel,
      );
    },
  );

  test('does not classify unrelated or malformed source ids', () {
    expect(mangayomiContentTypeOf(SourceId('mihon:17')), isNull);
    expect(mangayomiContentTypeOf(SourceId('mg:repo:9:0:17')), isNull);
    expect(mangayomiContentTypeOf(SourceId('mg:repo:0')), isNull);
  });

  test('matches each source only to its declared content mode', () {
    expect(
      sourceIdMatchesContentMode(SourceId('mg:repo:0:0:17'), ContentMode.manga),
      isTrue,
    );
    expect(
      sourceIdMatchesContentMode(SourceId('mg:repo:0:0:17'), ContentMode.anime),
      isFalse,
    );
    expect(
      sourceIdMatchesContentMode(SourceId('mg:repo:1:1:23'), ContentMode.anime),
      isTrue,
    );
    expect(
      sourceIdMatchesContentMode(SourceId('mg:repo:2:0:31'), ContentMode.novel),
      isTrue,
    );
    expect(sourceIdMatchesContentMode(SourceId('mihon:17'), ContentMode.manga), isTrue);
    expect(sourceIdMatchesContentMode(SourceId('lnr:17'), ContentMode.novel), isTrue);
    expect(sourceIdMatchesContentMode(SourceId('legacy-js'), ContentMode.anime), isTrue);
  });
}
