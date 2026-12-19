import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/share/pair_link.dart';

void main() {
  const code = 'ABCD2345';
  const nonce = 'n_s3creTN0nceValue_________pad';
  final site = Uri.parse(Environment.sitePairUrl);

  test('qrData is an http(s) URL so iPhone Camera treats it as a link', () {
    final data = PairLink.qrData(code: code, nonce: nonce);
    final uri = Uri.parse(data);

    expect(uri.scheme, anyOf('http', 'https'));
    expect(uri.host, site.host);
    expect(uri.path, site.path);
    expect(uri.queryParameters['code'], code);
    expect(uri.queryParameters['nonce'], nonce);
    expect(uri.queryParameters.containsKey('trackers'), isFalse);
  });

  test('qrData omits nonce when absent and flags the trackers-only flow', () {
    final data = PairLink.qrData(code: code, trackers: true);
    final uri = Uri.parse(data);

    expect(uri.scheme, anyOf('http', 'https'));
    expect(uri.queryParameters['code'], code);
    expect(uri.queryParameters.containsKey('nonce'), isFalse);
    expect(uri.queryParameters['trackers'], '1');
  });

  test('parse round-trips the QR URL and the hutatsu:// deep link', () {
    final web = Uri.parse(PairLink.qrData(code: code, nonce: nonce));
    final fromWeb = PairLink.parse(web);
    expect(fromWeb, isNotNull);
    expect(fromWeb!.code, code);
    expect(fromWeb.nonce, nonce);
    expect(fromWeb.trackers, isFalse);

    final deep = Uri.parse(
      PairLink.deepLink(code: code, nonce: nonce, trackers: true),
    );
    expect(deep.scheme, 'hutatsu');
    expect(deep.host, 'pair');
    final fromDeep = PairLink.parse(deep);
    expect(fromDeep, isNotNull);
    expect(fromDeep!.code, code);
    expect(fromDeep.nonce, nonce);
    expect(fromDeep.trackers, isTrue);
  });

  test('parse ignores unrelated links', () {
    expect(PairLink.parse(Uri.parse('hutatsu://open?s=x&u=y')), isNull);
    expect(
      PairLink.parse(Uri.parse('https://hutatsu.vercel.app/open/?s=x&u=y')),
      isNull,
    );
    expect(
      PairLink.parse(Uri.parse('https://example.com/pair/?code=$code')),
      isNull,
    );
  });
  test('links never carry a previous-backend authority selector', () {
    for (final value in [
      PairLink.qrData(code: code),
      PairLink.deepLink(code: code),
      PairLink.trackerWebLink(code: code, nonce: nonce, tracker: 'anilist'),
    ]) {
      expect(Uri.parse(value).queryParameters.containsKey('auth'), isFalse);
    }
  });

  test('parse keeps cloud authority and refuses the removed one', () {
    expect(
      PairLink.parse(Uri.parse('hutatsu://pair?code=$code'))!.authority,
      'cloud',
    );
    expect(
      PairLink.parse(Uri.parse('hutatsu://pair?code=$code&auth=cloud'))!
          .authority,
      'cloud',
    );
    // A link naming the removed previous-backend authority is refused,
    // never silently mapped onto the owner project.
    expect(
      PairLink.parse(Uri.parse('hutatsu://pair?code=$code&auth=vps')),
      isNull,
    );
    expect(
      PairLink.parse(
        Uri.parse('hutatsu://pair?code=$code&auth=vps&auth=cloud'),
      ),
      isNull,
    );
    expect(
      PairLink.parse(Uri.parse('hutatsu://pair?code=$code&auth=unknown')),
      isNull,
    );
  });
}
