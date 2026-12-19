import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/share/share_link.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('ShareLink.watchUrl', () {
    test('builds the https open link for the Discord button', () {
      final url = ShareLink.watchUrl(
        sourceId: SourceId('cs:hiAnime'),
        url: WebUrl('https://hianime.to/watch/one-piece-100'),
        title: 'One Piece',
        type: ProviderType.anime,
      );
      expect(url, startsWith('https://hutatsu.vercel.app/open/'));
      expect(url, contains('s=cs%3AhiAnime'));
      expect(url, contains('One+Piece'));
    });

    test('null when the title identity is incomplete', () {
      expect(
        ShareLink.watchUrl(
          sourceId: SourceId(''),
          url: WebUrl('https://hianime.to/watch/x'),
          title: 'X',
          type: ProviderType.anime,
        ),
        isNull,
      );
      expect(
        ShareLink.watchUrl(
          sourceId: SourceId('cs:hiAnime'),
          url: null,
          title: 'X',
          type: ProviderType.anime,
        ),
        isNull,
      );
      expect(
        ShareLink.watchUrl(
          sourceId: SourceId('cs:hiAnime'),
          url: WebUrl(''),
          title: 'X',
          type: ProviderType.anime,
        ),
        isNull,
      );
    });
  });
}
