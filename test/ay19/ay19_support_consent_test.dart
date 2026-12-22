import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/support_report.dart';
import 'package:hutatsu/features/settings/support_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    );

const _context = SupportContext(
  appVersion: '2.3.7',
  build: '23870',
  device: 'Test Phone - Android 15 (SDK 35)',
  form: 'phone',
  locale: 'en',
);

SupportReportDraft _draft({String note = '', bool includeLogs = false}) =>
    SupportReportDraft(
      category: SupportCategory.bug,
      note: note,
      includeLogs: includeLogs,
      context: _context,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AY19 consent wire + note-only path', () {
    test('note-only report can upload without log consent', () {
      expect(_draft(note: 'player freezes').canUpload, isTrue);
    });

    test('empty note without consent still cannot upload', () {
      expect(_draft().canUpload, isFalse);
      expect(_draft(note: '   ').canUpload, isFalse);
    });

    test('consent alone (empty note) can upload log report', () {
      expect(_draft(includeLogs: true).canUpload, isTrue);
    });

    test('wire flags are exactly the consent switch, both ways', () {
      final off = _draft(note: 'x');
      expect(off.wireIncludeLog, isFalse);
      expect(off.wireIncludeContext, isFalse);
      final on = _draft(includeLogs: true);
      expect(on.wireIncludeLog, isTrue);
      expect(on.wireIncludeContext, isTrue);
    });

    test('send blocked fail-closed: incognito or identity unloaded', () {
      expect(
        supportSendBlocked(incognitoOn: true, identityLoaded: true),
        isTrue,
      );
      expect(
        supportSendBlocked(incognitoOn: false, identityLoaded: false),
        isTrue,
      );
      expect(
        supportSendBlocked(incognitoOn: true, identityLoaded: false),
        isTrue,
      );
      expect(
        supportSendBlocked(incognitoOn: false, identityLoaded: true),
        isFalse,
      );
    });
  });

  testWidgets('note-only send works with consent switch off',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SupportReportDraft? sentDraft;
    await tester.pumpWidget(_app(SupportScreen(
      initialContext: _context,
      sendBlockedOverride: false,
      sendOverride: (draft) async {
        sentDraft = draft;
        return 'ABC123';
      },
    )));
    await tester.pumpAndSettle();

    final sendButton = find.widgetWithText(FilledButton, 'Send report');
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'detail page is blank');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNotNull);

    await tester.ensureVisible(sendButton);
    await tester.tap(sendButton);
    await tester.pumpAndSettle();
    expect(sentDraft, isNotNull);
    expect(sentDraft!.includeLogs, isFalse);
    expect(sentDraft!.wireIncludeLog, isFalse);
    expect(find.textContaining('ABC123'), findsOneWidget);
  });

  testWidgets('blocked identity/incognito disables send even with consent',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var sent = 0;
    await tester.pumpWidget(_app(SupportScreen(
      initialContext: _context,
      sendBlockedOverride: true,
      sendOverride: (_) async {
        sent++;
        return 'ABC123';
      },
    )));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'detail page is blank');
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    final sendButton = find.widgetWithText(FilledButton, 'Send report');
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNull);
    expect(sent, 0);
  });
}
