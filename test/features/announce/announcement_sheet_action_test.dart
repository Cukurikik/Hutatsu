import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/announce/announcement_sheet.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// P0 RB4 isi ulang 11: the announcement action button used to pop
/// the sheet first and let launchUrl throw/false into the void, so
/// a failed open looked like nothing happened. Failure must keep
/// the sheet and say so; success pops.
void main() {
  setUp(() async {
    await sl.reset();
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
  });
  tearDown(() => sl.reset());

  Future<void> pumpSheet(
    WidgetTester tester,
    Future<bool> Function(Uri uri) launcher,
  ) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (c) {
        ctx = c;
        return const Scaffold(body: SizedBox.expand());
      }),
    ));
    showAnnouncementSheet(
      ctx,
      const Announcement(
        id: EntityId('a1'),
        title: 'Update available',
        body: 'A new version is ready.',
        actionLabel: 'Open release',
        actionUrl: WebUrl('https://example.com/release'),
      ),
      actionLauncherOverride: launcher,
    );
    await tester.pumpAndSettle();
    expect(find.text('Open release'), findsOneWidget);
  }

  testWidgets('launcher throw keeps sheet and shows honest failure',
      (tester) async {
    await pumpSheet(tester, (uri) async => throw StateError('no browser'));
    await tester.tap(find.text('Open release'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Open release'), findsOneWidget);
    expect(find.text('Failed to load'), findsOneWidget);
  });

  testWidgets('launcher false keeps sheet and shows honest failure',
      (tester) async {
    await pumpSheet(tester, (uri) async => false);
    await tester.tap(find.text('Open release'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Open release'), findsOneWidget);
    expect(find.text('Failed to load'), findsOneWidget);
  });

  testWidgets('long action label shrinks instead of overflowing',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (c) {
        ctx = c;
        return const Scaffold(body: SizedBox.expand());
      }),
    ));
    showAnnouncementSheet(
      ctx,
      Announcement(
        id: const EntityId('a2'),
        title: 'Update available',
        body: 'A new version is ready.',
        actionLabel: 'Open the full release notes page right now please',
        actionUrl: WebUrl('https://example.com/release'),
      ),
      actionLauncherOverride: (uri) async => true,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('launcher success pops the sheet', (tester) async {
    Uri? opened;
    await pumpSheet(tester, (uri) async {
      opened = uri;
      return true;
    });
    await tester.tap(find.text('Open release'));
    await tester.pumpAndSettle();
    expect(opened.toString(), 'https://example.com/release');
    expect(find.text('Open release'), findsNothing);
  });
}
