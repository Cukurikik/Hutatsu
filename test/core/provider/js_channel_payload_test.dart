import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/provider/js_channel_payload.dart';

void main() {
  group('decodeJsChannelPayload accepts real channel shapes', () {
    test('decoded map from the in-process engine', () {
      final payload = decodeJsChannelPayload({
        'id': 'f1',
        'url': 'https://example.test/x',
        'method': 'POST',
        'headers': {'Accept': 'text/html'},
        'timeoutMs': 5000,
        'followRedirects': false,
        'body': null,
      });
      expect(payload, isNotNull);
      expect(jsString(payload!, 'id'), 'f1');
      expect(jsNum(payload, 'timeoutMs'), 5000);
      expect(jsBool(payload, 'followRedirects'), isFalse);
      expect(jsMap(payload, 'headers'), {'Accept': 'text/html'});
    });

    test('JSON string from the isolate engine / polling outbox', () {
      final payload = decodeJsChannelPayload(
        '{"id":"t1","ms":250,"nested":{"list":[1,"a",true,null]}}',
      );
      expect(payload, isNotNull);
      expect(jsString(payload!, 'id'), 't1');
      expect(jsMap(payload, 'nested'), {
        'list': [1, 'a', true, null],
      });
    });

    test('returns a copy, not the sender map', () {
      final raw = <String, Object?>{
        'headers': <String, Object?>{'A': '1'},
      };
      final payload = decodeJsChannelPayload(raw)!;
      (raw['headers'] as Map)['A'] = 'mutated';
      expect(jsMap(payload, 'headers'), {'A': '1'});
    });
  });

  group('decodeJsChannelPayload fails closed', () {
    test('non-object top levels', () {
      expect(decodeJsChannelPayload(null), isNull);
      expect(decodeJsChannelPayload(42), isNull);
      expect(decodeJsChannelPayload([1, 2]), isNull);
      expect(decodeJsChannelPayload('[1,2]'), isNull);
      expect(decodeJsChannelPayload('"text"'), isNull);
    });

    test('invalid JSON string', () {
      expect(decodeJsChannelPayload('{not json'), isNull);
      expect(decodeJsChannelPayload(''), isNull);
    });

    test('non-string keys anywhere', () {
      expect(decodeJsChannelPayload({1: 'x'}), isNull);
      expect(
        decodeJsChannelPayload({
          'headers': {2: 'x'},
        }),
        isNull,
      );
    });

    test('non-JSON leaves anywhere', () {
      expect(decodeJsChannelPayload({'when': DateTime(2026)}), isNull);
      expect(
        decodeJsChannelPayload({
          'list': [Object()],
        }),
        isNull,
      );
      expect(decodeJsChannelPayload({'ms': double.nan}), isNull);
      expect(decodeJsChannelPayload({'ms': double.infinity}), isNull);
    });

    test('nesting beyond the depth cap', () {
      Object? deep = 'leaf';
      for (var i = 0; i < kJsPayloadMaxDepth + 2; i++) {
        deep = {'n': deep};
      }
      expect(decodeJsChannelPayload(deep), isNull);
    });

    test('node count beyond the cap', () {
      final wide = {
        'list': List<int>.filled(kJsPayloadMaxNodes + 1, 0),
      };
      expect(decodeJsChannelPayload(wide), isNull);
    });
  });

  group('typed accessors read wrong types as absent', () {
    final payload = decodeJsChannelPayload({
      'id': 7,
      'ms': 'soon',
      'flag': 'yes',
      'headers': 'none',
    })!;

    test('no cast errors, just null', () {
      expect(jsString(payload, 'id'), isNull);
      expect(jsNum(payload, 'ms'), isNull);
      expect(jsBool(payload, 'flag'), isNull);
      expect(jsMap(payload, 'headers'), isNull);
      expect(jsString(payload, 'absent'), isNull);
    });
  });

  group('dynamic ratchet (Q9)', () {
    int dynamicCount(String path) =>
        RegExp(r'\bdynamic\b').allMatches(File(path).readAsStringSync()).length;

    test('JS boundary files carry no dynamic at all', () {
      expect(dynamicCount('lib/core/provider/js_engine.dart'), 0);
      expect(dynamicCount('lib/core/provider/js_channel_payload.dart'), 0);
    });

    test('provider_manager dynamic only shrinks from the Q9 baseline', () {
      // Baseline after Q9 wiring; lower it when a later round
      // removes more, never raise it to make this pass.
      expect(
        dynamicCount('lib/core/provider/provider_manager.dart'),
        lessThanOrEqualTo(27),
      );
    });
  });
}
