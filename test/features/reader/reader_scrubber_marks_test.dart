import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/page_content.dart';
import 'package:hutatsu/core/reading/page_mark_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/reader/reader_scrubber_marks.dart';

// 1x1 transparent PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=',
);

void main() {
  Widget harness({
    PageMarkAccess access = PageMarkAccess.persistent,
    List<PageMark> marks = const [],
    void Function(int)? onToggle,
    void Function(int, String)? onNote,
    void Function(int)? onCommit,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: ReaderPageScrubber(
            pages: [
              for (var i = 0; i < 10; i++)
                PageImage(url: WebUrl('https://example.invalid/p$i.jpg')),
            ],
            start: 0,
            inChapter: 2,
            count: 10,
            marks: marks,
            access: access,
            thumbnailProvider: (_) => MemoryImage(_png),
            onSeek: (_) {},
            onCommit: onCommit ?? (_) {},
            onToggleBookmark: onToggle ?? (_) {},
            onSetNote: onNote ?? (_, _) {},
            onRemoveMark: (_) {},
          ),
        ),
      ),
    );
  }

  testWidgets('scrubbing shows thumbnail bubble with page label',
      (tester) async {
    await tester.pumpWidget(harness());
    expect(find.byKey(const ValueKey('scrubber-thumbnail')), findsNothing);

    final slider = find.byType(Slider);
    final gesture = await tester.startGesture(tester.getCenter(slider));
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(find.byKey(const ValueKey('scrubber-thumbnail')), findsOneWidget);
    expect(find.textContaining('/10'), findsOneWidget);

    await gesture.up();
    await tester.pump();
    expect(find.byKey(const ValueKey('scrubber-thumbnail')), findsNothing);
  });

  testWidgets('bookmark button toggles current page; ticks render',
      (tester) async {
    int? toggled;
    await tester.pumpWidget(
      harness(
        marks: const [PageMark(page: 2), PageMark(page: 5, note: 'n')],
        onToggle: (p) => toggled = p,
      ),
    );
    expect(find.byKey(const ValueKey('scrubber-tick-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('scrubber-tick-5')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('page-bookmark-toggle')));
    expect(toggled, 2);
  });

  testWidgets('blocked access hides mark buttons and ticks', (tester) async {
    await tester.pumpWidget(
      harness(
        access: PageMarkAccess.blocked,
        marks: const [PageMark(page: 2, note: 'tersembunyi')],
      ),
    );
    expect(find.byKey(const ValueKey('page-bookmark-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('page-notes-open')), findsNothing);
    expect(find.byKey(const ValueKey('scrubber-tick-2')), findsNothing);
    expect(find.text('tersembunyi'), findsNothing);
    // Scrubber itself still works.
    expect(find.byType(Slider), findsOneWidget);
  });

  testWidgets('notes sheet lists marks, jump commits, note saves',
      (tester) async {
    int? committed;
    (int, String)? saved;
    await tester.pumpWidget(
      harness(
        access: PageMarkAccess.sessionOnly,
        marks: const [PageMark(page: 5, note: 'adegan kunci')],
        onCommit: (p) => committed = p,
        onNote: (p, n) => saved = (p, n),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('page-notes-open')));
    await tester.pumpAndSettle();
    expect(find.text('This session only — nothing is saved.'), findsOneWidget);
    expect(find.text('adegan kunci'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('page-mark-5')));
    await tester.pumpAndSettle();
    expect(committed, 5);

    await tester.tap(find.byKey(const ValueKey('page-notes-open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('page-note-add-current')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('page-note-field')),
      'catatan baru',
    );
    await tester.tap(find.byKey(const ValueKey('page-note-save')));
    await tester.pumpAndSettle();
    expect(saved, (2, 'catatan baru'));
  });
}
