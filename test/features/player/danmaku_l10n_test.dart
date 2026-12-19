import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/danmaku_quick_button.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// Danmaku sheet/settings strings: the More-sheet row, the Settings
/// toggle and the TV buttons all read these keys, so every supported
/// language must carry them — no silent English fallback while the
/// Kids/incognito/identity gate explains why danmaku is unavailable.
const _danmakuKeys = [
  'danmakuComments',
  'danmakuCommentsSubtitle',
  'danmakuCommentsUnavailableSubtitle',
  'danmakuShortLabel',
];

void main() {
  test('danmaku strings exist in exactly 12 ARB files', () {
    final files = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => RegExp(r'app_[^.]+\.arb$').hasMatch(f.path))
        .toList();
    expect(files, hasLength(12));
    for (final file in files) {
      final arb =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final key in _danmakuKeys) {
        final value = arb[key];
        expect(value, isA<String>(), reason: '${file.path} missing $key');
        expect((value as String).trim().isNotEmpty, isTrue,
            reason: '${file.path} $key empty');
      }
    }
  });

  test('every locale resolves non-empty danmaku strings', () {
    expect(AppLocalizations.supportedLocales, hasLength(12));
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      expect(l10n.danmakuComments.trim(), isNotEmpty, reason: '$locale');
      expect(l10n.danmakuCommentsSubtitle.trim(), isNotEmpty,
          reason: '$locale');
      expect(l10n.danmakuCommentsUnavailableSubtitle.trim(), isNotEmpty,
          reason: '$locale');
      expect(l10n.danmakuShortLabel.trim(), isNotEmpty, reason: '$locale');
    }
    // Non-Latin locales must not silently fall back to English.
    final ja = lookupAppLocalizations(const Locale('ja'));
    expect(ja.danmakuComments, isNot('Danmaku comments'));
    expect(ja.danmakuShortLabel, isNot('Danmaku'));
    final ar = lookupAppLocalizations(const Locale('ar'));
    expect(ar.danmakuCommentsUnavailableSubtitle,
        isNot(contains('Unavailable')));
  });

  testWidgets(
      'More-sheet row in Japanese: gate closed shows the reason in '
      'Japanese, no English leak, tap does nothing', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: DanmakuQuickButtonView(
            style: DanmakuQuickStyle.moreRow,
            value: false,
            canEnable: false,
            onToggle: () => taps++,
          ),
        ),
      ),
    );
    final ja = lookupAppLocalizations(const Locale('ja'));
    expect(find.text('${ja.danmakuComments}: ${ja.off}'), findsOneWidget);
    expect(
      find.text(ja.danmakuCommentsUnavailableSubtitle),
      findsOneWidget,
    );
    expect(find.textContaining('Danmaku comments'), findsNothing);
    expect(find.textContaining('Unavailable'), findsNothing);
    await tester.tap(find.text('${ja.danmakuComments}: ${ja.off}'));
    expect(taps, 0);
  });
}
