import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/settings/hutatsu_plugin_install_banner.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  testWidgets('banner Settings jujur deklaratif tampil', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: HutatsuPluginInstallBanner()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Managed extensions'), findsOneWidget);
    expect(
      find.textContaining('Third-party code is never run'),
      findsOneWidget,
    );
    expect(find.textContaining('Kids'), findsOneWidget);
  });
}
