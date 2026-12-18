import 'dart:convert';
import 'dart:typed_data';

import 'package:ed25519_edwards/ed25519_edwards.dart' as ed;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/hutatsu_plugin_extension.dart';

void main() {
  final seed = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));
  final priv = ed.newKeyFromSeed(seed);
  final pub = ed.public(priv).bytes;
  final now = DateTime.utc(2026, 12, 19);

  Map<String, Object?> entry(String channel) => {
        'channel': channel,
        'siteId': 'animeku',
        'version': '1.2.3',
        'fileName': 'animeku-1.2.3.apk',
        'sha256': 'a' * 64,
        'size': 1234,
        'nsfw': false,
        'key': channel == 'official'
            ? 'ext-packages/official/animeku/1.2.3/animeku-1.2.3.apk'
            : 'ext-quarantine/community/animeku/1.2.3/animeku-1.2.3.apk',
        'verified': channel == 'official',
        'quarantineUntil':
            channel == 'official' ? null : '2026-12-26T00:00:00.000Z',
      };

  String signed(String channel,
      {String generatedAt = '2026-12-19T00:00:00.000Z',
      Map<String, Object?>? entryOverride}) {
    final payload = <String, Object?>{
      'schemaVersion': 2,
      'channel': channel,
      'generatedAt': generatedAt,
      'entries': [entryOverride ?? entry(channel)],
    };
    final sig = ed.sign(
        priv, Uint8List.fromList(utf8.encode(hutatsuExtCanonicalJson(payload))));
    return jsonEncode({
      ...payload,
      'signature': {
        'alg': 'Ed25519',
        'keyId': 'hutatsu-ext-test',
        'value': base64Encode(sig),
        'publicKey': base64Encode(pub),
      },
    });
  }

  HutatsuExtSignedIndex parse(String text, HutatsuExtPackageChannel ch,
          {List<int>? pin, String keyId = 'hutatsu-ext-test'}) =>
      parseHutatsuExtSignedIndex(text,
          expectedPublicKey: pin ?? pub,
          expectedKeyId: keyId,
          expectedChannel: ch,
          now: now);

  test('kanonik cermin publish.mjs', () {
    expect(hutatsuExtCanonicalJson({'b': 1, 'a': [2, {'d': 4, 'c': 3}]}),
        '{"a":[2,{"c":3,"d":4}],"b":1}');
  });
  test('resmi verified lolos', () {
    final idx = parse(signed('official'), HutatsuExtPackageChannel.official);
    expect(idx.entries.single.verified, isTrue);
    expect(idx.entries.single.quarantineUntil, isNull);
  });
  test('komunitas karantina belum verified', () {
    final idx =
        parse(signed('community'), HutatsuExtPackageChannel.community);
    expect(idx.entries.single.verified, isFalse);
    expect(idx.entries.single.key, startsWith('ext-quarantine/'));
    expect(idx.entries.single.quarantineUntil, DateTime.utc(2026, 12, 26));
  });
  test('tamper sesudah tanda tangan ditolak', () {
    final text = signed('official').replaceFirst('a' * 64, 'b' * 64);
    expect(
        () => parse(text, HutatsuExtPackageChannel.official),
        throwsA(isA<HutatsuExtSignedIndexException>().having(
            (e) => e.reason, 'reason', HutatsuExtSignedIndexReject.badSignature)));
  });
  test('pin kunci/keyId salah ditolak', () {
    final other = ed.public(ed.newKeyFromSeed(
            Uint8List.fromList(List<int>.generate(32, (i) => 200 - i))))
        .bytes;
    expect(() => parse(signed('official'), HutatsuExtPackageChannel.official,
        pin: other), throwsA(isA<HutatsuExtSignedIndexException>()));
    expect(
        () => parse(signed('official'), HutatsuExtPackageChannel.official,
            keyId: 'kunci-lain'),
        throwsA(isA<HutatsuExtSignedIndexException>()));
  });
  test('basi dan channel salah ditolak', () {
    expect(
        () => parse(
            signed('official', generatedAt: '2026-10-01T00:00:00.000Z'),
            HutatsuExtPackageChannel.official),
        throwsA(isA<HutatsuExtSignedIndexException>().having((e) => e.reason,
            'reason', HutatsuExtSignedIndexReject.generatedAtStale)));
    expect(() => parse(signed('official'), HutatsuExtPackageChannel.community),
        throwsA(isA<HutatsuExtSignedIndexException>()));
  });
  test('komunitas mengaku verified ditolak walau ditandatangani', () {
    final e = entry('community')..['verified'] = true;
    expect(
        () => parse(signed('community', entryOverride: e),
            HutatsuExtPackageChannel.community),
        throwsA(isA<HutatsuExtSignedIndexException>().having(
            (x) => x.reason, 'reason', HutatsuExtSignedIndexReject.badEntry)));
  });
}
