import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/boot_progress.dart';
import 'package:hutatsu/core/boot/boot_splash_screen.dart';
import 'package:hutatsu/features/home/home_section_row.dart';
import 'package:hutatsu/features/onboarding/onboarding_screen.dart';
import 'package:hutatsu/l10n/l10n.dart';

Widget _app(Locale locale, Widget home) => MaterialApp(
  locale: locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

void main() {
  group('wilayah A (owner video vc23956)', () {
    testWidgets('boot splash: small status line, Penyimpanan lokal 67%', (
      tester,
    ) async {
      final controller = BootProgressController();
      for (final stage in [
        BootStage.firebase,
        BootStage.appleTv,
        BootStage.offlineProbe,
        BootStage.mediaKit,
      ]) {
        controller.markCompleted(stage);
      }
      controller.markRunning(BootStage.hiveSplashBox);
      await tester.pumpWidget(
        _app(
          const Locale('id'),
          BootSplashScreen(
            progress: controller,
            onRetry: (_) {},
            onContinue: (_) {},
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Penyimpanan lokal'), findsOneWidget);
      expect(find.text('67%'), findsOneWidget);
    });

    testWidgets('second splash shows status from the first frame', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const Locale('id'), const SplashScreen()));
      // No pumpAndSettle: the status must already be there on frame one,
      // not after the entrance animation.
      expect(find.byKey(const Key('splash-status')), findsOneWidget);
      expect(find.text('Memulai…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('home section titles read Indonesian in id locale', (
      tester,
    ) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        _app(
          const Locale('id'),
          Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(
        homeSectionDisplayTitle(ctx, 'Recently released'),
        'Baru dirilis',
      );
      expect(homeSectionDisplayTitle(ctx, 'Trending'), 'Sedang tren');
      expect(homeSectionDisplayTitle(ctx, 'Trending Now'), 'Sedang tren');
      expect(homeSectionDisplayTitle(ctx, 'Popular'), 'Popular');
    });

    testWidgets('home section titles unchanged in en locale', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        _app(
          const Locale('en'),
          Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(
        homeSectionDisplayTitle(ctx, 'Recently released'),
        'Recently released',
      );
      expect(homeSectionDisplayTitle(ctx, 'Trending'), 'Trending');
    });
  });
}
