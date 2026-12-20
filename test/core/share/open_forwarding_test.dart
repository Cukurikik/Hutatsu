import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share/share_inbox.dart';
import 'package:hutatsu/core/share/share_link.dart';

/// Kontrak forwarding deep link /open/ (ronde daytona3): halaman web
/// site/open/open.js meneruskan s/u/t/y/c/p + pin episode se/ep/eid
/// dan bukti dewasa ad ke hutatsu://open. Di branch ini parse judul
/// belum membawa pin episode (ShareTarget ronde Detail deep link
/// belum ter-merge), jadi yang dipin di sini adalah degrade amannya:
/// tautan ber-pin tetap membuka judul yang benar, tidak ditolak dan
/// tidak salah judul. Saat ShareTarget ter-merge, test ini diperketat
/// menjadi assert pin episode persis.
void main() {
  group('forwarding /open/ se/ep/eid/ad', () {
    test('https /open/ ber-pin episode tetap membuka judulnya', () {
      final item = hutatsuLinkItem(
        'https://hutatsu.vercel.app/open/?s=ani%3A123&u=%2Fanime%2Fabc'
        '&t=Pin+Episode&y=a&se=2&ep=7&eid=ep-xyz-7&ad=1',
      );
      expect(item, isNotNull);
      expect(item!.sourceId.toString(), 'ani:123');
      expect(item.url.toString(), '/anime/abc');
      expect(item.title, 'Pin Episode');
    });

    test('hutatsu://open hasil forwarding halaman web ter-parse', () {
      final item = ShareLink.parse(
        Uri.parse(
          'hutatsu://open?s=cs%3Acontoh&u=https%3A%2F%2Fsumber.example%2F1'
          '&t=Judul&y=m&se=1&ep=7.5&eid=e7&ad=1',
        ),
      );
      expect(item, isNotNull);
      expect(item!.title, 'Judul');
    });

    test('tautan lama tanpa pin tetap ter-parse persis seperti dulu', () {
      final item = hutatsuLinkItem(
        'https://hutatsu.vercel.app/open/?s=x&u=%2Fa&t=Lama&y=a',
      );
      expect(item, isNotNull);
      expect(item!.title, 'Lama');
    });
  });
}
