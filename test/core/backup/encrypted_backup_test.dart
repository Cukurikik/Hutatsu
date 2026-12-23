import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/encrypted_backup.dart';

const _open = EncryptedBackupContext(
  identityLoaded: true,
  incognito: false,
  userConfirmed: true,
);
const _password = 'correct horse battery';
const _payload = <String, dynamic>{
  'app': 'hutatsu',
  'bundles': {
    'library': {'titles': ['A', 'B'], 'count': 2},
  },
};

Future<EncryptedBackupReject> _rejectOf(Future<Object?> Function() run) async {
  try {
    await run();
  } on EncryptedBackupException catch (e) {
    return e.reason;
  }
  fail('expected EncryptedBackupException');
}

void main() {
  const backup = EncryptedBackup();

  test('siklus66 jarum66 encrypted equals-scheme scrub', () {
    final (stripped, _) = EncryptedBackup.stripCredentialFields({
      'note': 'authorization=Bearer RAHASIA9201',
      'note2': 'authorization=Negotiate RAHASIA9202',
      'keep': 'authorization required9203',
    });
    final all = stripped.values.join(' ');
    expect(all, isNot(contains('RAHASIA9201')));
    expect(all, isNot(contains('RAHASIA9202')));
    expect(all, contains('required9203'));
  });

  test('siklus67 jarum67 encrypted scrub struktur bersarang', () {
    final (stripped, _) = EncryptedBackup.stripCredentialFields({
      'outer': {
        'inner': [
          'authorization=FooScheme RAHASIA6731',
          {'note': 'proxy-authorization = Bearer RAHASIA6732'},
        ],
        'keep': 'token economy6733',
      },
      'list': [
        [
          {'x': 'x-authorization:=Bearer RAHASIA6734'},
        ],
        'secret:="Bearer RAHASIA6735"',
        'authorization required6736',
        "{'authorization': 'FooScheme RAHASIA6737'}",
      ],
    });
    final all = stripped.toString();
    expect(all, isNot(contains('RAHASIA673')));
    expect(all, contains('economy6733'));
    expect(all, contains('required6736'));
  });

  test('probe siklus69 jarum69 encrypted equals-scheme underscore', () {
    final (stripped, _) = EncryptedBackup.stripCredentialFields({
      'a': 'proxy_authorization=Bearer RAHASIA6911',
      'b': 'api_key=Bearer RAHASIA6912',
      'c': 'authorization=X RAHASIA6913',
      'keep': 'token economy6914',
    });
    final all = stripped.values.join(' ');
    expect(all, isNot(contains('RAHASIA691')));
    expect(all, contains('economy6914'));
  });

  test('probe siklus70 jarum70 encrypted CRLF camel NBSP', () {
    final (stripped, _) = EncryptedBackup.stripCredentialFields({
      'a': 'proxyAuthorization: Bearer RAHASIA701a',
      'b': 'authorization = Bearer\r\nRAHASIA701b',
      'c': 'authorization = Bearer\u00A0RAHASIA701c',
      'keep': 'token economy7014',
    });
    final all = stripped.values.join(' ');
    expect(all, isNot(contains('RAHASIA701')));
    expect(all, contains('economy7014'));
  });

test('probe siklus71 jarum71 encrypted whitespace lain', () {
    final (stripped, _) = EncryptedBackup.stripCredentialFields({
      'a': 'authorization = Bearer\u000CRAHASIA711a',
      'b': 'authorization = Bearer\u2009RAHASIA711b',
      'c': 'authorization = Bearer\u3000RAHASIA711c',
      'keep': 'token economy7114',
    });
    final all = stripped.values.join(' ');
    expect(all, isNot(contains('RAHASIA711')));
    expect(all, contains('economy7114'));
  });


test('probe siklus72 jarum72 encrypted nama bertitik', () {
    final (stripped, _) = EncryptedBackup.stripCredentialFields({
      'a': 'proxy.authorization = Bearer RAHASIA721a',
      'b': 'x.api.key = Bearer RAHASIA721b',
      'keep': 'token economy7214',
    });
    final all = stripped.values.join(' ');
    expect(all, isNot(contains('RAHASIA721')));
    expect(all, contains('economy7214'));
  });


test('probe siklus76 jarum75 encrypted double/%u/utf8', () {
    final (stripped, _) = EncryptedBackup.stripCredentialFields({
      'a': '%2561uthorization=Bearer RAHASIA76b0',
      'b': '%u0061uthorization=Bearer RAHASIA76b1',
      'c': 'authorization=%u0042earer RAHASIA76b2',
      'd': 'authorization=Bearer %u0052AHASIA76b3',
      'e': '%EF%BD%81uthorization=Bearer RAHASIA76b4',
      'keep': '%2574heme=dark7611',
    });
    final all = stripped.values.join(' ');
    expect(all, isNot(contains('RAHASIA76')));
    expect(all, contains('dark7611'));
  });

test('probe siklus75 jarum74 encrypted nama/skema/nilai ter-encode', () {
    final (stripped, _) = EncryptedBackup.stripCredentialFields({
      'a': '%61uthorization=Bearer RAHASIA75b0',
      'b': 'authorization%20=Bearer RAHASIA75b1',
      'c': 'authorization=%42earer RAHASIA75b2',
      'd': 'authorization=Bearer %52AHASIA75b3',
      'e': 'auth%6Frization=Bearer RAHASIA75b4',
      'keep': '%74heme=dark7511',
      'keep2': 'theme%20=dark7512',
    });
    final all = stripped.values.join(' ');
    expect(all, isNot(contains('RAHASIA75')));
    expect(all, contains('dark7511'));
    expect(all, contains('dark7512'));
  });

test('probe siklus74 jarum73 encrypted URL-encoded+baris-berikut', () {
    final (stripped, _) = EncryptedBackup.stripCredentialFields({
      'a': 'Authorization%3DBearer%20RAHASIA74b0',
      'b': 'authorization%3dBearer RAHASIA74b1',
      'c': 'authorization=Bearer%20RAHASIA74b2',
      'd': 'authorization=\n  Bearer RAHASIA74b3',
      'e': 'authorization=Bearer\n  RAHASIA74b4',
      'f': 'accessToken%3DBearer%20RAHASIA74b5',
      'g': 'authorization%3ABearer%20RAHASIA74b6',
      'h': 'authorization%3DBearer+RAHASIA74b7',
      'keep': 'theme%3A dark7414',
      'keep2': 'authorization=\n  theme: dark7415',
    });
    final all = stripped.values.join(' ');
    expect(all, isNot(contains('RAHASIA74')));
    expect(all, contains('dark7414'));
    expect(all, contains('dark7415'));
  });

test('probe siklus73 jarum72 encrypted nama tetangga+tak-terlihat', () {
    final (stripped, _) = EncryptedBackup.stripCredentialFields({
      'a': 'accessToken = Bearer RAHASIA731a',
      'b': 'apiSecret = Bearer RAHASIA731b',
      'c': 'xAuthToken = Bearer RAHASIA731c',
      'd': 'authorization\u200B=\uFEFFBearer RAHASIA731d',
      'e': 'authorization = Bearer\u200CRAHASIA731e',
      'keep': 'xApiKeyRotation: weekly7314',
    });
    final all = stripped.values.join(' ');
    expect(all, isNot(contains('RAHASIA731')));
    expect(all, contains('weekly7314'));
  });

    test('round trip: export then import candidate, apply needs pin', () async {
    final bytes = await backup.export(
      _payload,
      password: _password,
      context: _open,
    );
    final text = utf8.decode(bytes);
    expect(text.contains('correct horse'), isFalse);
    expect(text.contains('titles'), isFalse);
    final candidate = await backup.importCandidate(
      bytes,
      password: _password,
      context: _open,
    );
    expect(candidate.payload, _payload);
    expect(candidate.sha256Hex.length, 64);
    expect(
      () => backup.authorizeApply(
        candidate,
        freshContext: _open,
        userConfirmedSha256Hex: '0' * 64,
      ),
      throwsA(isA<EncryptedBackupException>()),
    );
    expect(
      backup.authorizeApply(
        candidate,
        freshContext: _open,
        userConfirmedSha256Hex: candidate.sha256Hex,
      ),
      _payload,
    );
  });

  test('fresh salt and nonce: two exports differ', () async {
    final a = await backup.export(_payload, password: _password, context: _open);
    final b = await backup.export(_payload, password: _password, context: _open);
    expect(a, isNot(b));
    final ea = jsonDecode(utf8.decode(a)) as Map<String, dynamic>;
    final eb = jsonDecode(utf8.decode(b)) as Map<String, dynamic>;
    expect(ea['salt'], isNot(eb['salt']));
    expect(ea['nonce'], isNot(eb['nonce']));
  });

  test('gate defaults closed and each gate rejects', () async {
    expect(
      await _rejectOf(() => backup.export(
            _payload,
            password: _password,
            context: const EncryptedBackupContext(),
          )),
      EncryptedBackupReject.identityNotLoaded,
    );
    expect(
      await _rejectOf(() => backup.export(
            _payload,
            password: _password,
            context: const EncryptedBackupContext(
              identityLoaded: true,
              userConfirmed: true,
            ),
          )),
      EncryptedBackupReject.incognito,
    );
    expect(
      await _rejectOf(() => backup.export(
            _payload,
            password: _password,
            context: const EncryptedBackupContext(
              identityLoaded: true,
              incognito: false,
            ),
          )),
      EncryptedBackupReject.notConfirmed,
    );
  });

  test('weak and overlong passwords rejected, error leaks nothing', () async {
    expect(
      await _rejectOf(
          () => backup.export(_payload, password: 'short', context: _open)),
      EncryptedBackupReject.weakPassword,
    );
    expect(
      await _rejectOf(() => backup.export(
            _payload,
            password: 'x' * 2000,
            context: _open,
          )),
      EncryptedBackupReject.passwordTooLong,
    );
  });

  test('credential-shaped keys rejected at any depth and spelling', () async {
    for (final payload in <Map<String, dynamic>>[
      {'api_key': 'v'},
      {'nested': [{'refreshToken': 'v'}]},
      {'deep': {'inner': {'Authorization': 'v'}}},
      {'session-id': 'v'},
      {'licensekey': 'v'},
      {'nested': [{'ssh_key': 'v'}]},
      {'hmac_key': 'v'},
      {'tls_key': 'v'},
      {'masterkey': 'v'},
      {'webhookkey': 'v'},
      // Siklus42 (review silang 41 jarum): fused heads the
      // needle list missed - `auth` is exact-only and
      // `sessionid` does not cover `sessionkey`.
      {'authkey': 'v'},
      {'sessionkey': 'v'},
      {'secretkey': 'v'},
      {'accesskey': 'v'},
      {'licenseKey': 'v'},
      {'licensekeys': 'v'},
      // Siklus43 (review silang 42 jarum 1): single-letter
      // remainder/prefix fused variants + camelCase and
      // segmented map-key spellings.
      {'apikeyx': 'v'},
      {'authkeyx': 'v'},
      {'sessionkeyx': 'v'},
      {'xapikeyx': 'v'},
      {'authKey': 'v'},
      {'sessionKey': 'v'},
      {'auth_key': 'v'},
      {'session_key': 'v'},
      // Siklus44 (review silang 43 jarum 1): two-letter
      // remainder variants + credential `id` tails. The
      // boundary is decided consciously: a 1-2 letter
      // remainder on a credential head is a variant, a
      // whole-word remainder (`appkeyboard`, `secretary`)
      // stands - see the innocent test below.
      {'apikeyxy': 'v'},
      {'tokenxy': 'v'},
      {'secretxy': 'v'},
      {'authxy': 'v'},
      {'apikeyid': 'v'},
      {'tokenid': 'v'},
      {'secretid': 'v'},
      // Audit siklus44: exact-only `auth` and the
      // `sessionid`/`sessionkey` needles left the same
      // short-remainder variants open on this layer,
      // and short letters wrap the needle on both sides.
      {'authx': 'v'},
      {'sessionxy': 'v'},
      {'xyapikeyxy': 'v'},
      // Audit siklus44 cross-layer: portable already
      // judges `jwt`/`pwd`/`bearer` names; this layer
      // judged none of them, and the exact-only
      // `pin`/`otp` heads left short variants open.
      {'jwt': 'v'},
      {'pwd': 'v'},
      {'bearer': 'v'},
      {'pinxy': 'v'},
      {'otpxy': 'v'},
      // Siklus45 (review silang 44 jarum 1): plural
      // credential names, 3-letter non-word remainder,
      // camel/segment spellings, 3-letter wrap.
      {'tokens': 'v'},
      {'secrets': 'v'},
      {'passwords': 'v'},
      {'sessions': 'v'},
      {'pins': 'v'},
      {'apikeyxyz': 'v'},
      {'tokenxyz': 'v'},
      {'secretxyz': 'v'},
      {'authxyz': 'v'},
      {'sessionxyz': 'v'},
      {'apiKeyXy': 'v'},
      {'token_xy': 'v'},
      {'my_token_xy': 'v'},
      {'xyzapikeyxyz': 'v'},
      // Siklus46 (review silang 45 jarum 1): prefix-saja
      // fused-key + plural+ekor.
      {'xyzapikey': 'v'},
      {'xapikey': 'v'},
      {'sessionsxyz': 'v'},
      {'tokensxyz': 'v'},
      {'tokensxy': 'v'},
      {'apikeysxyz': 'v'},
      {'secretsxyz': 'v'},
      {'pinsxyz': 'v'},
      // Siklus47 (review silang 46 jarum 1): prefix 4
      // huruf, plural+ekor 4 huruf, prefix+plural.
      {'wxyzapikey': 'v'},
      {'sessionsxyzz': 'v'},
      {'tokensxyzz': 'v'},
      {'apikeysxyzz': 'v'},
      {'secretsxyzz': 'v'},
      {'xyztokens': 'v'},
      // Siklus48 (review silang 47 jarum 1): prefix 5
      // huruf, plural+ekor 5 huruf, prefix+plural+ekor,
      // plural-tail4 head pendek non-pin.
      {'vwxyzapikey': 'v'},
      {'sessionsxyzzz': 'v'},
      {'tokensxyzzz': 'v'},
      {'apikeysxyzzz': 'v'},
      {'xyztokenszz': 'v'},
      {'otpsxyzz': 'v'},
      {'jwtsxyzz': 'v'},
      {'pwdsxyzz': 'v'},
      // Siklus49 (review silang 48 jarum 1): wrap prefix
      // 5+, plural+ekor 6+, head pendek s+6/prefix,
      // pemisah/kapital fused; audit pinsxyzz.
      {'vwxyzapikeyz': 'v'},
      {'vwxyztokenzz': 'v'},
      {'vwxyztokenszz': 'v'},
      {'sessionsxyzzzz': 'v'},
      {'otpsxyzzz': 'v'},
      {'xyzotp': 'v'},
      {'xyzotpzz': 'v'},
      {'xyotpszz': 'v'},
      {'pinsxyzz': 'v'},
      {'my_api_key': 'v'},
      {'api-key': 'v'},
      {'myApiKey': 'v'},
      {'vwxyzauthzz': 'v'},
      {'vwxyzsessionzz': 'v'},
      // Siklus50 (review silang 49 jarum 1): prefix+
      // head-pendek luar 4/4, prefix+pin, pemisah lain.
      {'vwxyzotp': 'v'},
      {'vwxyzotpzz': 'v'},
      {'vwxyzotpszz': 'v'},
      {'vwxyzjwtzz': 'v'},
      {'vwxyzpwdzz': 'v'},
      {'vwxyzpin': 'v'},
      {'userpin': 'v'},
      {'my.api.key': 'v'},
      {'my api key': 'v'},
      {'API_KEY': 'v'},
      {'ApiKey': 'v'},
      // Siklus51 (review silang 50 jarum 1): wrap pin,
      // nama majemuk ber-spasi.
      {'vwxyzpinzz': 'v'},
      {'userpin123': 'v'},
      {'mypin1234': 'v'},
      {'access token': 'v'},
      {'refresh token': 'v'},
      {'client secret': 'v'},
      {'session id': 'v'},
      {'user pin': 'v'},
      // Siklus52 (review silang 51 jarum 1): wrap
      // camel/underscore/digit + pemisah hyphen/dot.
      {'user_pin123': 'v'},
      {'myPin1234': 'v'},
      {'pin123zz': 'v'},
      {'user123pinzz': 'v'},
      {'access-token': 'v'},
      {'access.token': 'v'},
      {'token123zz': 'v'},
      {'user123tokenzz': 'v'},
      {'apikey123zz': 'v'},
      {'otp123zz': 'v'},
      {'user123otpzz': 'v'},
      // Siklus53 (review silang 52 jarum 1): head+
      // digit+ekor head lain + camel+digit+ekor.
      {'secret123zz': 'v'},
      {'auth123zz': 'v'},
      {'session123zz': 'v'},
      {'passwd123zz': 'v'},
      {'credential123zz': 'v'},
      {'myPin123zz': 'v'},
      {'userToken123zz': 'v'},
      {'apiKey123zz': 'v'},
      {'PIN123ZZ': 'v'},
      {'api_key123zz': 'v'},
      {'accessKey123zz': 'v'},
      // Siklus54 (review silang 53 jarum 1): pair head
      // lain + digit, plural/pemisah, fullwidth,
      // zero-width di dalam head, passkey judge.
      {'privateKey123zz': 'v'},
      {'secretKey123zz': 'v'},
      {'masterKey123zz': 'v'},
      {'signingKey123zz': 'v'},
      {'clientSecret123zz': 'v'},
      {'accessToken123zz': 'v'},
      {'refreshToken123zz': 'v'},
      {'apiSecret123zz': 'v'},
      {'apiKeys123zz': 'v'},
      {'apiKey_123zz': 'v'},
      {'apiKey-123zz': 'v'},
      {'token\uFF11\uFF12\uFF13zz': 'v'},
      {'\uFF54\uFF4F\uFF4B\uFF45\uFF4E': 'v'},
      {'tok\u200Ben': 'v'},
      {'passkey123': 'v'},
      {'passkey': 'v'},
      // Siklus55 (review silang 54 jarum 1): format
      // bidi/VS/tag/combining, confusable, escape.
      {'tok\u200Cen': 'v'},
      {'tok\u202Een': 'v'},
      {'tok\uFE0Fen': 'v'},
      {'tok\u{E0001}en': 'v'},
      {'tok\u0301en': 'v'},
      {'t\u043Eken': 'v'},
      {'t\u03BFken': 'v'},
      {'\u{1D42D}\u{1D428}\u{1D424}\u{1D41E}\u{1D427}': 'v'},
      {'\u24E3\u24DE\u24DA\u24D4\u24DD': 'v'},
      {'token\u2460\u2461\u2462zz': 'v'},
      {'tok\\u0065n': 'v'},
      // Siklus56 (review silang 55 jarum 1): passkey
      // varian + plural digit, VS supplement, small
      // caps/Cherokee/Armenian/keycap/math digit,
      // escape varian, keychain judge.
      {'passkeys123zz': 'v'},
      {'passKey123zz': 'v'},
      {'pass-key': 'v'},
      {'tokens123zz': 'v'},
      {'passwords123zz': 'v'},
      {'tok\u{E0100}en': 'v'},
      {'tok\u180Ben': 'v'},
      {'tok\uFFF9en': 'v'},
      {'\u1D1Boken': 'v'},
      {'\u13D6oken': 'v'},
      {'t\u0585ken': 'v'},
      {'token1\uFE0F\u20E3zz': 'v'},
      {'token\u{1D7CF}zz': 'v'},
      {r'\U00000074oken': 'v'},
      {r'\u{74}oken': 'v'},
      {'&#116;oken': 'v'},
      {'keychain123': 'v'},
      {'keychain123zz': 'v'},
      {'apiKey\uFF3F123zz': 'v'},
      // Siklus57 (review silang 56 jarum 1): head lain
      // + format/confusable/escape lain; keputusan
      // keys+digit judge, bare keys innocent di bawah.
      {'passcode123zz': 'v'},
      {'passphrase123zz': 'v'},
      {'totp123zz': 'v'},
      {'sessionid123zz': 'v'},
      {'bearer123zz': 'v'},
      {'keys123zz': 'v'},
      {'tok\u2061en': 'v'},
      {'tok\u206Aen': 'v'},
      {'\u1D57oken': 'v'},
      {'\u{1F183}oken': 'v'},
      {'\u{1F1F9}oken': 'v'},
      {'\u24AFoken': 'v'},
      {'\u017Fecret': 'v'},
      {r'\x74oken': 'v'},
      {r'\164oken': 'v'},
      {r'\74 oken': 'v'},
      {'turkey123tokenzz': 'v'},
      {'secretary123passwordzz': 'v'},
      // Siklus58 (review silang 57 jarum 1): format
      // U+2062-2064/U+206B-206F/isolate, confusable
      // Deseret/Osage/Georgian/ligatur/fullwidth,
      // head varian pemisah + plural baru.
      {'tok\u2062en': 'v'},
      {'tok\u2063en': 'v'},
      {'tok\u2064en': 'v'},
      {'tok\u206Ben': 'v'},
      {'tok\u206Fen': 'v'},
      {'tok\u180Een': 'v'},
      {'tok\u061Cen': 'v'},
      {'tok\u2066en': 'v'},
      {'\u{1043B}oken': 'v'},
      {'\u{104F0}oken': 'v'},
      {'\u10D7oken': 'v'},
      {'pa\u00DFword': 'v'},
      {'\uFF54\uFF4F\uFF4B\uFF45\uFF4E': 'v'},
      {'pass_code123zz': 'v'},
      {'pass_phrase123zz': 'v'},
      {'session_id123zz': 'v'},
      {'access_token123zz': 'v'},
      {'passcodes123zz': 'v'},
      {'totps123zz': 'v'},
      {'passphrases123zz': 'v'},
      {'sessionids123zz': 'v'},
      // Jarum59: CSS dua lapis/pendek, confusable
      // kapital, kapital sharp-s.
      {r'\5c 74oken': 'v'},
      {r'\74oken': 'v'},
      {'\u{10413}oken': 'v'},
      {'pa\u1E9Eword': 'v'},
    ]) {
      expect(
        await _rejectOf(
            () => backup.export(payload, password: _password, context: _open)),
        EncryptedBackupReject.credentialField,
      );
    }
  });

  test('innocent fused key words are not credential keys', () async {
    final bytes = await backup.export(
      {
        'monkey': 'pisang',
        'keyboard': 'qwerty',
        'hockey': 'es',
        // Siklus42: substring needle `appkey` inside the
        // innocent `appkeyboard` must not reject a legit
        // backup (review silang 41 over-reject probe).
        'appkeyboard': 'layout',
        // Siklus44: `author` (auth+or) stands - the auth
        // short-remainder rule must not eat the word.
        // (This layer's substring needles already judge
        // `secretly`/`tokenize`; portable is the layer
        // where those innocent words stand.)
        'author': 'penulis',
        // Siklus45: innocent pin-words and the explicit
        // exceptions stand on this layer too, so the
        // portable map form matches the string form
        // (secretly asymmetry decided: same both ways).
        'pine': 'pinus',
        'pined': 'merindu',
        'pinboard': 'papan',
        'secretly': 'diam',
        'secretary': 'sekretaris',
        'tokenize': 'pisah',
        'authors': 'penulis2',
        'pines': 'pinus2',
        // Siklus46: turunan innocent pengecualian eksak
        // (keputusan eksak, bukan awalan) berdiri di
        // lapis ini juga - simetris portable.
        'tokenized': 'terpisah',
        'tokenizer': 'pemilah',
        'tokenizers': 'pemilah2',
        'tokenization': 'tokenisasi',
        'secretaries': 'sekretaris2',
        'authorship': 'kepengarangan',
        'pineapple': 'nanas',
        'pinhead': 'kepalajarum',
        'sessional': 'sesional',
        // Siklus47: turunan eksak berikutnya + simetri
        // tokenisation berdiri di lapis ini juga.
        'tokenisation': 'tokenisasi2',
        'tokenizations': 'tokenisasi3',
        'authorships': 'kepengarangan2',
        'sessionally': 'sesional2',
        'tokeniser': 'pemilah3',
        'tokenisers': 'pemilah4',
        // Siklus48: turunan eksak berikutnya + pinscher
        // (pin+s+cher innocent) berdiri di lapis ini juga.
        'tokenisations': 'tokenisasi4',
        'secretaryship': 'sekretariat',
        'sessionalities': 'sesional3',
        'pinscher': 'anjing',
        // Siklus49: turunan eksak berikutnya + kata
        // innocent mengandung head pendek/auth berdiri.
        'sessionality': 'sesional4',
        'secretaryships': 'sekretariat2',
        'pinschers': 'anjing2',
        'pinstripe': 'garis',
        'pinstripes': 'garis2',
        'footpath': 'jalan',
        'footpaths': 'jalan2',
        'hotplate': 'kompor',
        'hotplates': 'kompor2',
        'hotpot': 'panci',
        'inauthentic': 'palsu',
        'procession': 'arak',
        // Siklus50: turunan/kata innocent berikutnya
        // berdiri simetris portable.
        'authenticity': 'asli',
        'authority': 'wewenang',
        'secretarial': 'sekretarial',
        'tokenistic': 'simbolik',
        'tokenism': 'simbolisme',
        'footprint': 'jejak',
        'shotput': 'peluru',
        'footpad': 'alas',
        'potpourri': 'campuran',
        'intersession': 'antarsesi',
        'hairpin': 'jepit',
        'kingpin': 'gembong',
        'shipping': 'kirim',
        // Siklus51: turunan/kata innocent berikutnya
        // (author/pineapple sudah dipin di atas).
        'authenticities': 'keaslian',
        'authorities': 'wewenang2',
        'secretarially': 'sekretarial2',
        'tokenistically': 'simbolik2',
        'terrapin': 'kura',
        'terrapins': 'kura2',
        'sculpin': 'ikan',
        'sculpins': 'ikan2',
        'happiness': 'bahagia',
        'spindle': 'gelendong',
        'opinion': 'pendapat',
        // Siklus52: innocent wrap-pin berikutnya +
        // turunan (secretaries/tokenizer/tokenization/
        // authorship/sessional/pinstripe sudah dipin).
        'spinal': 'tulang',
        'opinionated': 'pendapat2',
        'pinpoint': 'tepat',
        'shippings': 'kirim2',
        'spindles': 'gelendong2',
        'opinions': 'pendapat3',
        'spinning': 'putar',
        'spinner': 'pemutar',
        'spinach': 'bayam',
        // Siklus53: innocent berdigit + spin/pin
        // berikutnya berdiri simetris portable.
        'spinal1': 'tulang1',
        'shipping2': 'kirim3',
        'author123': 'penulis3',
        'spinster': 'perawan',
        'spinsters': 'perawan2',
        'spinnaker': 'layar',
        'spinnakers': 'layar2',
        'pincushion': 'bantalan',
        'pincushions': 'bantalan2',
        'pincer': 'capit',
        'pincers': 'capit2',
        'opinionatedly': 'pendapat4',
        // Siklus54: innocent pair/berdigit+ekor/spin
        // berikutnya berdiri simetris portable.
        'monkey123': 'monyet',
        'donkey123': 'keledai',
        'keyboard123': 'papan',
        'keystone123': 'batu',
        'hotkey123': 'pintasan',
        'publicKeys123': 'publik5',
        'spinal1zz': 'tulang1zz',
        'author123zz': 'penulis3zz',
        'secretary123': 'sekretaris3',
        'secretary123zz': 'sekretaris3zz',
        'spindrift': 'buis',
        'spineless': 'lembek',
        'spinet': 'harpsikord',
        'pinpointed': 'tepat2',
        // Siklus55: innocent ter-fold berdiri.
        'public\u200Ckey': 'publik7',
        'mon\u200Ckey123': 'monyet7',
        '\u0430uthor123zz': 'penulis7',
        's\u0435cretary123zz': 'sekretaris7',
        // Siklus56: innocent turkey/keylime + ekor
        // >3 huruf berdiri.
        'turkey123': 'kalkun8',
        'donkeys123': 'keledai8',
        'keyboards123': 'papan8',
        'keylime123': 'jeruk8',
        'secretaries123': 'sekretaris8',
        'spinal1zzzz': 'tulang8',
        'secretary123zzzz': 'sekretaris8zz',
        'tokenizer123zz': 'pemilah8',
        'secretariat123zz': 'sekretariat8',
        // Siklus57: innocent keystone/authority/
        // passwordless + digit di tengah berdiri;
        // passwordless/secretive deskriptor innocent.
        'keynote123': 'pidato9',
        'keyword123': 'kata9',
        'authority123': 'wewenang9',
        'authentic123': 'asli9',
        'secretive123': 'diam9',
        'passwordless123': 'tanpa9',
        'keystone123zz': 'batu9zz',
        'authority123zz': 'wewenang9zz',
        'secretive123zz': 'diam9zz',
        'passwordless123zz': 'tanpa9zz',
        'keys': 'kunci9',
        // Siklus58: innocent digit-di-tengah sisa +
        // frasa innocent berdiri simetris portable.
        'keynote123zz': 'pidato6zz',
        'keyword123zz': 'kata6zz',
        'authentic123zz': 'asli6zz',
        'passwordless auth': 'tanpa6auth',
        'authority figure': 'wewenang6',
        'passwordless authentication': 'tanpa7auth',
      },
      password: _password,
      context: _open,
    );
    expect(bytes, isNotEmpty);
  });

  test('wrong password and tampering both fail authentication', () async {
    final bytes = await backup.export(
      _payload,
      password: _password,
      context: _open,
    );
    expect(
      await _rejectOf(() => backup.importCandidate(
            bytes,
            password: 'wrong password here',
            context: _open,
          )),
      EncryptedBackupReject.authenticationFailed,
    );
    final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final tampered = Map<String, dynamic>.from(envelope);
    final ct = base64Decode(tampered['ciphertext'] as String);
    ct[0] ^= 1;
    tampered['ciphertext'] = base64Encode(ct);
    expect(
      await _rejectOf(() => backup.importCandidate(
            utf8.encode(jsonEncode(tampered)),
            password: _password,
            context: _open,
          )),
      EncryptedBackupReject.authenticationFailed,
    );
    // Header tamper (KDF iterations) is AAD-bound and also fails.
    final headerTampered = Map<String, dynamic>.from(envelope);
    headerTampered['kdf'] = <String, dynamic>{
      ...(envelope['kdf'] as Map<String, dynamic>),
      'iterations': 3,
    };
    expect(
      await _rejectOf(() => backup.importCandidate(
            utf8.encode(jsonEncode(headerTampered)),
            password: _password,
            context: _open,
          )),
      EncryptedBackupReject.authenticationFailed,
    );
  });

  test('malformed, foreign format/version and extra fields rejected',
      () async {
    expect(
      await _rejectOf(() => backup.importCandidate(
            utf8.encode('not json'),
            password: _password,
            context: _open,
          )),
      EncryptedBackupReject.malformedEnvelope,
    );
    final bytes = await backup.export(
      _payload,
      password: _password,
      context: _open,
    );
    final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    for (final mutation in <Map<String, dynamic>>[
      {...envelope, 'format': 'other'},
      {...envelope, 'version': 2},
      {...envelope, 'extra': true},
      {...envelope, 'cipher': 'aes-gcm'},
    ]) {
      final reason = await _rejectOf(() => backup.importCandidate(
            utf8.encode(jsonEncode(mutation)),
            password: _password,
            context: _open,
          ));
      expect(
        reason,
        isIn([
          EncryptedBackupReject.unsupportedFormat,
          EncryptedBackupReject.unsupportedVersion,
          EncryptedBackupReject.malformedEnvelope,
        ]),
      );
    }
  });

  test('weak or excessive KDF parameters refused before deriving', () async {
    final bytes = await backup.export(
      _payload,
      password: _password,
      context: _open,
    );
    final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    Map<String, dynamic> withKdf(Map<String, dynamic> kdf) =>
        {...envelope, 'kdf': kdf};
    final base = envelope['kdf'] as Map<String, dynamic>;
    expect(
      await _rejectOf(() => backup.importCandidate(
            utf8.encode(jsonEncode(withKdf({...base, 'memoryKiB': 1024}))),
            password: _password,
            context: _open,
          )),
      EncryptedBackupReject.weakKdfParameters,
    );
    expect(
      await _rejectOf(() => backup.importCandidate(
            utf8.encode(
                jsonEncode(withKdf({...base, 'memoryKiB': 999999999}))),
            password: _password,
            context: _open,
          )),
      EncryptedBackupReject.excessiveKdfParameters,
    );
  });

  test('apply re-gates on fresh context (incognito flip holds)', () async {
    final bytes = await backup.export(
      _payload,
      password: _password,
      context: _open,
    );
    final candidate = await backup.importCandidate(
      bytes,
      password: _password,
      context: _open,
    );
    expect(
      () => backup.authorizeApply(
        candidate,
        freshContext: const EncryptedBackupContext(
          identityLoaded: true,
          incognito: true,
          userConfirmed: true,
        ),
        userConfirmedSha256Hex: candidate.sha256Hex,
      ),
      throwsA(
        isA<EncryptedBackupException>().having(
          (e) => e.reason,
          'reason',
          EncryptedBackupReject.incognito,
        ),
      ),
    );
  });

  test('UTF-16/BOM re-save still routes and decrypts (isi ulang 23)',
      () async {
    final bytes = await backup.export(
      _payload,
      password: _password,
      context: _open,
    );
    final text = utf8.decode(bytes);
    List<int> utf16(bool littleEndian) => [
          if (littleEndian) ...[0xFF, 0xFE] else ...[0xFE, 0xFF],
          for (final unit in text.codeUnits)
            if (littleEndian) ...[unit & 0xFF, unit >> 8]
            else ...[unit >> 8, unit & 0xFF],
        ];
    // Sniff must route every re-save encoding to the
    // encrypted flow, never the legacy plaintext restore.
    expect(
      EncryptedBackup.looksLikeEncryptedEnvelope(utf16(true)),
      isTrue,
    );
    expect(
      EncryptedBackup.looksLikeEncryptedEnvelope(utf16(false)),
      isTrue,
    );
    expect(
      EncryptedBackup.looksLikeEncryptedEnvelope(
        [0xEF, 0xBB, 0xBF, ...bytes],
      ),
      isTrue,
    );
    // Real file chain: write the UTF-16LE re-save (Notepad
    // "Unicode"), read it back, decrypt, pin is over the
    // exact re-saved bytes, then delete and verify gone.
    final dir = await Directory.systemTemp.createTemp('hutatsu-enc23');
    try {
      final file = File('${dir.path}/hutatsu-backup-encrypted.json');
      await file.writeAsBytes(utf16(true), flush: true);
      final readBack = await file.readAsBytes();
      final candidate = await backup.importCandidate(
        readBack,
        password: _password,
        context: _open,
      );
      expect(candidate.payload, _payload);
      expect(
        candidate.sha256Hex,
        EncryptedBackup.sha256Hex(readBack),
      );
      expect(
        backup.authorizeApply(
          candidate,
          freshContext: _open,
          userConfirmedSha256Hex: candidate.sha256Hex,
        ),
        _payload,
      );
      await file.delete();
      expect(await file.exists(), isFalse);
    } finally {
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  });
}
