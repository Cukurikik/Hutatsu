import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/danmaku_overlay.dart';
import 'package:hutatsu/features/settings/danmaku_toggle_row.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Widget _host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  group('danmakuOptInCanEnable', () {
    test('loaded non-incognito may enable', () {
      expect(
        danmakuOptInCanEnable(
          identityLoaded: true,
          incognito: false,
        ),
        isTrue,
      );
    });

    // Each closed factor alone blocks enabling: identity not loaded
    // and incognito are both fail-closed.
    final closed = <String, bool Function()>{
      'identity not loaded': () => danmakuOptInCanEnable(
        identityLoaded: false,
        incognito: false,
      ),
      'identity loaded but incognito on': () => danmakuOptInCanEnable(
        identityLoaded: true,
        incognito: true,
      ),
      'incognito': () => danmakuOptInCanEnable(
        identityLoaded: true,
        incognito: true,
      ),
      'nothing known yet': () => danmakuOptInCanEnable(
        identityLoaded: false,
        incognito: true,
      ),
    };
    for (final entry in closed.entries) {
      test('${entry.key}: enable blocked', () {
        expect(entry.value(), isFalse);
      });
    }
  });

  group('DanmakuToggleRow', () {
    testWidgets('off + gate open: tap row enables', (tester) async {
      bool? changed;
      await tester.pumpWidget(
        _host(
          DanmakuToggleRow(
            value: false,
            canEnable: true,
            onChanged: (v) => changed = v,
          ),
        ),
      );
      expect(find.text('Danmaku comments'), findsOneWidget);
      final sw = tester.widget<Switch>(find.byType(Switch));
      expect(sw.value, isFalse);
      expect(sw.onChanged, isNotNull);
      await tester.tap(find.text('Danmaku comments'));
      expect(changed, isTrue);
    });

    testWidgets('off + gate closed: switch disabled, tap does nothing, '
        'subtitle explains', (tester) async {
      bool? changed;
      await tester.pumpWidget(
        _host(
          DanmakuToggleRow(
            value: false,
            canEnable: false,
            onChanged: (v) => changed = v,
          ),
        ),
      );
      final sw = tester.widget<Switch>(find.byType(Switch));
      expect(sw.value, isFalse);
      expect(sw.onChanged, isNull);
      expect(
        find.textContaining('Unavailable for Kids profiles'),
        findsOneWidget,
      );
      await tester.tap(find.text('Danmaku comments'));
      await tester.pump();
      expect(changed, isNull);
    });

    testWidgets('on + gate closed: still tappable to turn off', (
      tester,
    ) async {
      bool? changed;
      await tester.pumpWidget(
        _host(
          DanmakuToggleRow(
            value: true,
            canEnable: false,
            onChanged: (v) => changed = v,
          ),
        ),
      );
      final sw = tester.widget<Switch>(find.byType(Switch));
      expect(sw.value, isTrue);
      expect(sw.onChanged, isNotNull);
      await tester.tap(find.text('Danmaku comments'));
      expect(changed, isFalse);
    });

    testWidgets('on + gate open: tap switch disables', (tester) async {
      bool? changed;
      await tester.pumpWidget(
        _host(
          DanmakuToggleRow(
            value: true,
            canEnable: true,
            onChanged: (v) => changed = v,
          ),
        ),
      );
      await tester.tap(find.byType(Switch));
      expect(changed, isFalse);
    });
  });
}
