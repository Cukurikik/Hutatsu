import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus222 embedding text strips control and bidi format chars', () {
    final text = SemanticRecoPolicy.embeddingText(
      const <String, Object?>{
        'title': 'A\u0000B\u202EC\u200BD\uFEFFE',
        'synopsis': 'x\u0007y\u2066z',
      },
    );
    expect(text, 'A B C D E\nx y z');
  });

  test('siklus222 plain catalog text and synopsis newline unchanged', () {
    final text = SemanticRecoPolicy.embeddingText(
      const <String, Object?>{
        'title': 'Judul Biasa',
        'genres': <String>['action', 'drama'],
        'synopsis': 'baris satu\nbaris dua',
      },
    );
    expect(text, 'Judul Biasa\naction\ndrama\nbaris satu\nbaris dua');
  });
}
