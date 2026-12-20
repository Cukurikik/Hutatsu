import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/media_info_sheet.dart';

void main() {
  group('info sheet reason + action', () {
    Future<void> pumpSheet(
      WidgetTester tester, {
      String? reasonText,
      VoidCallback? onLessLikeThis,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showMediaInfoSheet(
                  context,
                  title: 'Some Title',
                  detail: Future.value(null),
                  inMyList: false,
                  onPlay: () {},
                  onOpenDetail: () {},
                  onToggleMyList: () async => false,
                  reasonText: reasonText,
                  lessLikeLabel: onLessLikeThis == null
                      ? null
                      : 'Kurangi seperti ini',
                  onLessLikeThis: onLessLikeThis,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('reason and less-like action show and fire', (tester) async {
      var fired = 0;
      await pumpSheet(
        tester,
        reasonText: 'Karena kamu sedang menonton Seed · Action',
        onLessLikeThis: () => fired++,
      );
      expect(find.byKey(const ValueKey('media-info-reason')), findsOneWidget);
      expect(
        find.text('Karena kamu sedang menonton Seed · Action'),
        findsOneWidget,
      );
      await tester.tap(find.text('Kurangi seperti ini'));
      await tester.pumpAndSettle();
      expect(fired, 1);
    });

    testWidgets('no reason means no reason line and no action', (
      tester,
    ) async {
      await pumpSheet(tester);
      expect(find.byKey(const ValueKey('media-info-reason')), findsNothing);
      expect(find.text('Kurangi seperti ini'), findsNothing);
    });
  });
}
