// R24 karakterisasi SeanimeRef parse: test lama memin
// round-trip id opak + episode; di sini dipin input rusak:
// skema/host/versi/kind/id salah throw, payload episode
// rusak/bukan-map jadi null tanpa menggagalkan ref, dan
// id komposit ber-$ dipertahankan persis.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/seanime/seanime_ref.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('foreign scheme/host/version/kind/id throw FormatException', () {
    for (final bad in [
      'https://ref?v=1&k=title&id=x',
      'seanime://other?v=1&k=title&id=x',
      'seanime://ref?v=2&k=title&id=x',
      'seanime://ref?v=1&k=movie&id=x',
      'seanime://ref?v=1&id=x',
      'seanime://ref?v=1&k=title',
      'seanime://ref?v=1&k=title&id=',
    ]) {
      expect(() => SeanimeRef.parse(WebUrl(bad)), throwsFormatException,
          reason: bad);
    }
    expect(
      SeanimeRef.isRef(const WebUrl('seanime://ref?v=1&k=title&id=x')),
      isTrue,
    );
    expect(SeanimeRef.isRef(const WebUrl('nuvio://ref?v=1')), isFalse);
  });

  test('broken or non-map episode payload degrades to null', () {
    final broken = SeanimeRef.parse(
      const WebUrl('seanime://ref?v=1&k=episode&id=ep1&e=%%%rusak%%%'),
    );
    expect(broken.kind, SeanimeRefKind.episode);
    expect(broken.episode, isNull);

    final listPayload = base64Url.encode(utf8.encode(jsonEncode([1, 2])));
    final nonMap = SeanimeRef.parse(
      WebUrl('seanime://ref?v=1&k=episode&id=ep1&e=$listPayload'),
    );
    expect(nonMap.episode, isNull);
  });

  test('opaque composite id and defaults survive parse', () {
    final ref = SeanimeRef.parse(
      const WebUrl('seanime://ref?v=1&k=chapter&id=prov%24ch%2412'),
    );
    expect(ref.id, 'prov\$ch\$12');
    expect(ref.title, '');
    expect(ref.subOrDub, '');
    expect(ref.episode, isNull);
  });

  test('source id parse rejects empty tag or extension', () {
    final parsed = parseSeanimeSourceId('seanime:tag1/ext_a');
    expect(parsed?.repoTag, 'tag1');
    expect(parsed?.extensionId, 'ext_a');
    expect(parseSeanimeSourceId('seanime:/ext_a'), isNull);
    expect(parseSeanimeSourceId('seanime:tag1/'), isNull);
    expect(parseSeanimeSourceId('hayase:tag1/ext_a'), isNull);
    expect(seanimeSourceId('tag1', 'ext_a'), 'seanime:tag1/ext_a');
    expect(seanimeRepoTag('repo-a'), matches(RegExp(r'^-?[0-9a-f]{16}$')));
    expect(seanimeRepoTag('repo-a'), isNot(seanimeRepoTag('repo-b')));
  });
}
