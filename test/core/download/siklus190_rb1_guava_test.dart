import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/hls_download_journal.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('hls-journal-190');
  });

  tearDown(() async {
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  Future<File> writeEnvelope(
    String name,
    Object? savedAt,
    Map<String, dynamic> job,
  ) async {
    final file = File('${directory.path}/$name.json');
    await file.writeAsString(
      jsonEncode({'savedAt': savedAt, 'job': job}),
      flush: true,
    );
    return file;
  }

  test('siklus190 savedAt mistyped tidak menghapus job HLS sah', () async {
    final file = await writeEnvelope('a', 'kemarin', {
      'id': 'job-a',
      'url': 'https://x/a.m3u8',
    });

    final restored = await HlsDownloadJournal(directory).pending();

    expect(restored.single['id'], 'job-a');
    expect(await file.exists(), isTrue);
  });

  test('siklus190 savedAt korup urutan resume default 0, job sah utuh',
      () async {
    await writeEnvelope('b', 100, {'id': 'job-b', 'url': 'https://x/b.m3u8'});
    await writeEnvelope('a', true, {'id': 'job-a', 'url': 'https://x/a.m3u8'});
    await writeEnvelope('c', [1, 2], {
      'id': 'job-c',
      'url': 'https://x/c.m3u8',
    });

    final restored = await HlsDownloadJournal(directory).pending();

    // savedAt korup -> 0, seri dipecah id; job-b savedAt sah 100 terakhir.
    expect(restored.map((j) => j['id']), ['job-a', 'job-c', 'job-b']);
  });

  test('siklus190 entri job benar-benar korup tetap dibuang', () async {
    final bad = await writeEnvelope('bad', 5, {'url': 'https://x/no-id.m3u8'});
    await writeEnvelope('ok', 7, {'id': 'job-ok', 'url': 'https://x/ok.m3u8'});

    final restored = await HlsDownloadJournal(directory).pending();

    expect(restored.single['id'], 'job-ok');
    expect(await bad.exists(), isFalse);
  });
}
