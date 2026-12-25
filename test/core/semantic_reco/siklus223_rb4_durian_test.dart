import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus223 upsert batch rejects corrupt embedding text', () {
    expect(
      SemanticRecoPolicy.isValidUpsertBatch(
        const {'a1': 'Judul\u0000\u202EJahat'},
      ),
      isFalse,
    );
    expect(
      SemanticRecoPolicy.isValidUpsertBatch(
        const {'a1': 'lihat https://x.example/y'},
      ),
      isFalse,
    );
    expect(
      SemanticRecoPolicy.isValidUpsertBatch(const {'a1': 'abc\uD83D'}),
      isFalse,
    );
    expect(
      SemanticRecoPolicy.isValidUpsertBatch(const {'a1': 'abc\uDE00'}),
      isFalse,
    );
  });

  test('siklus223 plain catalog text with synopsis newline stays valid', () {
    expect(
      SemanticRecoPolicy.isValidUpsertBatch(
        const {'a1': 'Judul Biasa\nbaris dua', 'b2': 'action drama'},
      ),
      isTrue,
    );
  });
}
