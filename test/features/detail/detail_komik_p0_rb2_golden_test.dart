import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_episode_rows.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  setUp(() {
    if (!sl.isRegistered<AppMode>()) {
      sl.registerSingleton<AppMode>(const AppMode(isTv: true));
    }
  });

  testWidgets('Detail Komik chapter list screenshot', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final epochSecs =
        DateTime.now().subtract(const Duration(days: 2)).millisecondsSinceEpoch ~/ 1000;
    Episode ep(int n, {String? date, String? scanlator}) => Episode(
          id: EntityId('c$n'),
          title: 'Chapter $n',
          number: n.toDouble(),
          url: WebUrl('/c$n'),
          date: date,
          scanlator: scanlator,
        );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          appBar: AppBar(title: const Text('Detail Komik')),
          body: ListView(
            children: [
              ChapterRow(
                ep: ep(3, date: '$epochSecs', scanlator: 'Asura Scans'),
                number: 3,
                displayTitle: 'Chapter 3',
                coverUrl: ImageUrl(''),
                coverHeaders: null,
                isRead: false,
                isInProgress: true,
                fraction: 0.3,
                onTap: () {},
                onDownload: () {},
                sourceId: SourceId('s'),
                downloadSourceId: SourceId('s'),
              ),
              ChapterRow(
                ep: ep(2, date: '$epochSecs', scanlator: '​'),
                number: 2,
                displayTitle: 'Chapter 2',
                coverUrl: ImageUrl(''),
                coverHeaders: null,
                isRead: true,
                isInProgress: false,
                fraction: 1,
                onTap: () {},
                onDownload: () {},
                sourceId: SourceId('s'),
                downloadSourceId: SourceId('s'),
              ),
              ChapterRow(
                ep: ep(1),
                number: 1,
                displayTitle: 'Chapter 1',
                coverUrl: ImageUrl(''),
                coverHeaders: null,
                isRead: true,
                isInProgress: false,
                fraction: 1,
                onTap: () {},
                onDownload: () {},
                sourceId: SourceId('s'),
                downloadSourceId: SourceId('s'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('2 days ago'), findsNWidgets(2));
    await expectLater(
      find.byType(ListView),
      matchesGoldenFile('goldens/detail_komik_p0_rb2.png'),
    );
  });
}
