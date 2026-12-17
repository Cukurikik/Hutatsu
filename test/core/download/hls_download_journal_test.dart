import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/hls_download_journal.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('hls-download-journal');
  });

  tearDown(() async {
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  test('pending HLS jobs survive a journal restart until removed', () async {
    final job = <String, dynamic>{
      'id': 'source_show_episode',
      'url': 'https://cdn.example/video.m3u8?token=private',
      'headers': {'Referer': 'https://source.example/'},
      'outputPath': '/private/video.ts',
    };

    await HlsDownloadJournal(directory).save(job);

    final restored = await HlsDownloadJournal(directory).pending();
    expect(restored, [job]);

    await HlsDownloadJournal(directory).remove(EntityId(job['id'] as String));
    expect(await HlsDownloadJournal(directory).pending(), isEmpty);
  });

  test('fix3 HIGH2 pause kind marker: user never revives, '
      'background resumes, legacy paused fails closed', () async {
    final journal = HlsDownloadJournal(directory);
    await journal.save({'id': 'job1', 'url': 'https://x/v.m3u8'});

    // User pause: durable across a journal restart (isolate
    // death), and no recovery may auto-resume it.
    expect(await journal.markPaused(EntityId('job1'), hlsPauseKindUser),
        isTrue);
    var job = (await HlsDownloadJournal(directory).pending()).single;
    expect(hlsJobUserPaused(job), isTrue);
    expect(hlsJobMayAutoResume(job, recordPaused: true), isFalse);
    expect(hlsJobMayAutoResume(job, recordPaused: false), isFalse);

    // Background-window pause overwrites: resumes even though
    // the record parks as paused.
    expect(
        await journal.markPaused(
            EntityId('job1'), hlsPauseKindBackground),
        isTrue);
    job = (await journal.pending()).single;
    expect(hlsJobBackgroundPaused(job), isTrue);
    expect(hlsJobMayAutoResume(job, recordPaused: true), isTrue);

    // Marker consumed on resume; interrupted job resumes.
    expect(await journal.markPaused(EntityId('job1'), null), isTrue);
    job = (await journal.pending()).single;
    expect(job.containsKey('pauseKind'), isFalse);
    expect(hlsJobMayAutoResume(job, recordPaused: false), isTrue);
    // Legacy paused record, no marker: kind unprovable, fail
    // closed as a user pause instead of reviving it.
    expect(hlsJobMayAutoResume(job, recordPaused: true), isFalse);

    // No journaled job: nothing to stamp, honestly false.
    expect(await journal.markPaused(EntityId('nope'), hlsPauseKindUser),
        isFalse);
  });
}
