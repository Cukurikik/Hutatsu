import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/network/bounded_stream.dart';

void main() {
  group('jarum162 bounded_stream fail-closed', () {
    test('deadline lewat: timedOut + onAbandon sekali', () async {
      var abandoned = 0;
      await expectLater(
        readStreamBounded(
          Stream<List<int>>.fromIterable([
            [1, 2, 3],
          ]),
          maxBytes: 10,
          deadline: DateTime.now().subtract(const Duration(seconds: 1)),
          onAbandon: () => abandoned++,
        ),
        throwsA(
          isA<BoundedStreamException>().having(
            (e) => e.failure,
            'failure',
            BoundedStreamFailure.timedOut,
          ),
        ),
      );
      expect(abandoned, 1);
    });

    test('maxBytes negatif stream kosong: tooLarge + onAbandon', () async {
      var abandoned = 0;
      await expectLater(
        readStreamBounded(
          const Stream<List<int>>.empty(),
          maxBytes: -1,
          deadline: DateTime.now().add(const Duration(minutes: 1)),
          onAbandon: () => abandoned++,
        ),
        throwsA(
          isA<BoundedStreamException>().having(
            (e) => e.failure,
            'failure',
            BoundedStreamFailure.tooLarge,
          ),
        ),
      );
      expect(abandoned, 1);
    });

    test('onAbandon throw tidak menggagalkan error tooLarge', () async {
      await expectLater(
        readStreamBounded(
          Stream<List<int>>.fromIterable([
            [1, 2, 3, 4],
          ]),
          maxBytes: 2,
          deadline: DateTime.now().add(const Duration(minutes: 1)),
          onAbandon: () => throw StateError('cancel gagal'),
        ),
        throwsA(isA<BoundedStreamException>()),
      );
    });

    test('nilai sah persis: cap pas lolos tanpa abandon', () async {
      var abandoned = 0;
      final bytes = await readStreamBounded(
        Stream<List<int>>.fromIterable([
          [1, 2],
          [3],
        ]),
        maxBytes: 3,
        deadline: DateTime.now().add(const Duration(minutes: 1)),
        onAbandon: () => abandoned++,
      );
      expect(bytes, [1, 2, 3]);
      expect(abandoned, 0);
    });
  });
}
