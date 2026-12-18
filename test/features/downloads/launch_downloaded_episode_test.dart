import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/playback/playback_launch_outcome.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/downloads/downloads_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  const record = DownloadRecord(
    id: EntityId('show-e1'),
    sourceId: SourceId('source'),
    showId: ShowId('show'),
    showTitle: 'Show',
    showUrl: ShowUrl('/show'),
    episodeId: EpisodeId('e1'),
    episodeUrl: EpisodeUrl('/e1'),
    episodeTitle: 'Episode 1',
    category: 'sub',
    quality: '1080p',
    status: DownloadStatus.done,
    filePath: '/downloads/e1.mp4',
    createdAt: 0,
  );

  tearDown(() async {
    await sl.reset();
  });

  testWidgets('missing file returns failed and never fires onLaunched', (
    tester,
  ) async {
    sl.registerSingleton<DownloadManager>(_MissingFileManager());
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    var launchedCalls = 0;
    final outcome = await launchDownloadedEpisode(
      context,
      record,
      onLaunched: () => launchedCalls++,
    );
    expect(outcome, PlaybackLaunchOutcome.failed);
    expect(launchedCalls, 0);
    // The viewer still gets the file-gone toast (UI unchanged).
    await tester.pump();
    expect(find.textContaining('file is gone'), findsWidgets);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('record without a file path returns failed', (tester) async {
    sl.registerSingleton<DownloadManager>(_MissingFileManager());
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    const noPath = DownloadRecord(
      id: EntityId('show-e2'),
      sourceId: SourceId('source'),
      showId: ShowId('show'),
      showTitle: 'Show',
      showUrl: ShowUrl('/show'),
      episodeId: EpisodeId('e2'),
      episodeUrl: EpisodeUrl('/e2'),
      episodeTitle: 'Episode 2',
      category: 'sub',
      quality: '1080p',
      status: DownloadStatus.done,
      createdAt: 0,
    );
    var launchedCalls = 0;
    final outcome = await launchDownloadedEpisode(
      context,
      noPath,
      onLaunched: () => launchedCalls++,
    );
    expect(outcome, PlaybackLaunchOutcome.failed);
    expect(launchedCalls, 0);
  });
}

class _MissingFileManager implements DownloadManager {
  @override
  Future<bool> filePresent(DownloadRecord record) async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
