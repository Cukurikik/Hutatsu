import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share/pair_link.dart';

void main() {
  const code = 'ABCD2345';
  const nonce = 'n_s3creTN0nceValue_________pad';

  test('pin182 duplicate pair params fail closed', () {
    expect(
      PairLink.parse(Uri.parse('hutatsu://pair?code=$code&code=EVIL9999')),
      isNull,
    );
    expect(
      PairLink.parse(
        Uri.parse('hutatsu://pair?code=$code&nonce=$nonce&nonce=evil'),
      ),
      isNull,
    );
    expect(
      PairLink.parse(
        Uri.parse('hutatsu://pair?code=$code&trackers=1&trackers=0'),
      ),
      isNull,
    );
  });

  test('pin182 userinfo and port fail closed', () {
    expect(
      PairLink.parse(Uri.parse('hutatsu://user@pair?code=$code')),
      isNull,
    );
    expect(
      PairLink.parse(Uri.parse('hutatsu://pair:8443?code=$code')),
      isNull,
    );
    expect(
      PairLink.parse(
        Uri.parse('https://user@hutatsu.vercel.app/pair/?code=$code'),
      ),
      isNull,
    );
    expect(
      PairLink.parse(
        Uri.parse('https://hutatsu.vercel.app:8443/pair/?code=$code'),
      ),
      isNull,
    );
  });

  test('pin182 valid single values preserved exactly', () {
    final parsed = PairLink.parse(
      Uri.parse('hutatsu://pair?code=$code&nonce=$nonce&trackers=1'),
    );
    expect(parsed, isNotNull);
    expect(parsed!.code, code);
    expect(parsed.nonce, nonce);
    expect(parsed.trackers, isTrue);
    expect(parsed.authority, 'cloud');
    final web = PairLink.parse(
      Uri.parse('https://hutatsu.vercel.app/pair/?code=$code'),
    );
    expect(web!.code, code);
  });
}
