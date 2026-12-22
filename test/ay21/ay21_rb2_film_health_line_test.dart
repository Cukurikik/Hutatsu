import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/features/sources/source_health_line.dart';

SourceHealthRecord rec(String reason) => SourceHealthRecord(
      status: SourceHealth.dead,
      reason: reason,
      checkedAtMs: 1,
    );

void main() {
  test('belum tercatat: teks persis novel lama', () {
    expect(
      sourceHealthLine('ReadNovelFull', null),
      'Status kesehatan ReadNovelFull belum tercatat. '
      'Sumber lain bisa dipilih dari menu Sumber; '
      'aplikasi tidak berpindah sendiri.',
    );
  });

  test('semua reason: teks persis novel lama', () {
    final cases = <String, String>{
      'error': 'gagal menjawab',
      'timeout': 'kehabisan waktu',
      'blocked': 'terblokir',
      'slow': 'lambat',
      'ok': 'merespons',
      'asing': 'merespons',
    };
    for (final e in cases.entries) {
      expect(
        sourceHealthLine('DrakorID', rec(e.key)),
        'Kesehatan DrakorID: ${e.value}. '
        'Sumber lain bisa dipilih dari menu Sumber; '
        'aplikasi tidak berpindah sendiri.',
        reason: e.key,
      );
    }
  });

  test('film katalog+watch dan novel delegasi memakai helper sama', () {
    final film =
        File('lib/features/sources/film_catalog_screen.dart')
            .readAsStringSync();
    final novel =
        File('lib/features/sources/novel_catalog_screen.dart')
            .readAsStringSync();
    expect('sourceHealthLine('.allMatches(film).length,
        greaterThanOrEqualTo(2));
    expect(novel, contains('sourceHealthLine('));
    // Duplikasi switch reason di novel hilang (satu pintu helper).
    expect(novel, isNot(contains("'gagal menjawab'")));
  });
}
