// P0 regression: Home's empty/offline view overflowed (69px at
// 320x568/textScale 1.3, 483px at 2.0) and pushed Retry off-screen
// on small phones / large system fonts. It must scroll instead.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/features/home/home_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('home empty offline fits 320dp scale $scale', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      var retries = 0;
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          backgroundColor: AppColors.bg,
          body: HomeLoadedEmptyView(
            mode: ContentMode.anime,
            sourceName: 'allanime',
            onRetry: () => retries++,
            onInstallSources: () {},
            offline: true,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final retry = find.byType(ElevatedButton);
      expect(retry, findsOneWidget);
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      expect(retries, 1);
    });
  }
}
