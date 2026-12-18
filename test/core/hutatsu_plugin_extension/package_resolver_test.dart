import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/hutatsu_plugin_extension.dart';

void main() {
  group('HutatsuExtPackageResolver R2.1', () {
    final r = HutatsuExtPackageResolver('https://hutatsu-ext.example/');
    test('index resmi dan komunitas', () {
      expect(r.indexUrl(HutatsuExtPackageChannel.official).toString(),
          'https://hutatsu-ext.example/ext-index/official/index.json');
      expect(r.indexUrl(HutatsuExtPackageChannel.community).toString(),
          'https://hutatsu-ext.example/ext-index/community/index.json');
    });
    test('paket apk apa adanya', () {
      expect(
          r
              .packageUrl(
                  channel: HutatsuExtPackageChannel.official,
                  siteId: 'animeku',
                  version: '1.2.3',
                  fileName: 'animeku-1.2.3.apk')
              .toString(),
          'https://hutatsu-ext.example/ext-packages/official/animeku/1.2.3/animeku-1.2.3.apk');
    });
    test('base berkredensial/http/path ditolak', () {
      for (final bad in [
        'http://x.example',
        'https://user:pass@x.example',
        'https://x.example/api?k=1',
        'bukan-url',
      ]) {
        expect(() => HutatsuExtPackageResolver(bad), throwsArgumentError);
      }
    });
    test('site/version/file liar ditolak', () {
      for (final args in [
        ('../etc', '1.0.0', 'a.apk'),
        ('Site', '1.0.0', 'a.apk'),
        ('site', '1.0', 'a.apk'),
        ('site', '1.0.0', 'a.zip'),
        ('site', '1.0.0', '..apk'),
      ]) {
        expect(
            () => r.packageUrl(
                channel: HutatsuExtPackageChannel.community,
                siteId: args.$1,
                version: args.$2,
                fileName: args.$3),
            throwsArgumentError);
      }
    });
  });
}
