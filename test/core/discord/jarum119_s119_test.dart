// S119 jarum119: discord _externalAsset cast mentah
// r.data as List + list.first as Map +
// external_asset_path as String; path kosong/spasi
// jadi key mp: ter-cache permanen, bukan fallback.
// Satu definisi discordExternalAssetKeyOrNull.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_rpc.dart';

void main() {
  group('jarum119 discord external asset cast mentah', () {
    test('bentuk salah/path kosong-spasi jadi null fail-closed', () {
      expect(discordExternalAssetKeyOrNull(null), isNull);
      expect(discordExternalAssetKeyOrNull('x'), isNull);
      expect(discordExternalAssetKeyOrNull(const []), isNull);
      expect(discordExternalAssetKeyOrNull(const ['x']), isNull);
      expect(discordExternalAssetKeyOrNull(const [{}]), isNull);
      expect(
        discordExternalAssetKeyOrNull([
          {'external_asset_path': 42}
        ]),
        isNull,
      );
      for (final bad in ['', '   ', 'external/a b.png', 'a\tb']) {
        expect(
          discordExternalAssetKeyOrNull([
            {'external_asset_path': bad}
          ]),
          isNull,
          reason: bad,
        );
      }
    });

    test('path sah utuh jadi mp:path ter-trim', () {
      expect(
        discordExternalAssetKeyOrNull([
          {'external_asset_path': 'external/abc/poster.png'}
        ]),
        'mp:external/abc/poster.png',
      );
      expect(
        discordExternalAssetKeyOrNull([
          {'external_asset_path': '  external/abc/poster.png  '}
        ]),
        'mp:external/abc/poster.png',
      );
    });
  });
}
