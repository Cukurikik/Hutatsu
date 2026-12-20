import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/tv_track_menu.dart';

void main() {
  testWidgets('renders section titles and options', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: TvTrackMenu(
        onClose: () {},
        sections: [
          TvMenuSection(title: 'Quality', options: [
            TvMenuOption(label: 'Auto', selected: true, onSelect: () {}),
            TvMenuOption(label: '1080p', onSelect: () {}),
          ]),
          TvMenuSection(title: 'Audio', options: [
            TvMenuOption(label: 'Japanese', onSelect: () {}),
          ]),
        ],
      ),
    ));
    expect(find.text('Quality'), findsOneWidget);
    expect(find.text('Audio'), findsOneWidget);
    expect(find.text('1080p'), findsOneWidget);
    expect(find.text('Japanese'), findsOneWidget);
  });

  testWidgets('tapping an option fires its callback', (tester) async {
    var picked = '';
    await tester.pumpWidget(MaterialApp(
      home: TvTrackMenu(
        onClose: () {},
        sections: [
          TvMenuSection(title: 'Quality', options: [
            TvMenuOption(label: '1080p', onSelect: () => picked = '1080p'),
          ]),
        ],
      ),
    ));
    await tester.tap(find.text('1080p'));
    await tester.pump();
    expect(picked, '1080p');
  });

  testWidgets('disabled info row is not focusable and autofocus skips it',
      (tester) async {
    var picked = '';
    await tester.pumpWidget(MaterialApp(
      home: TvTrackMenu(
        onClose: () {},
        options: [
          const TvMenuOption(
            label: 'Provider',
            trailing: 'cs:hiAnime',
            showCheck: false,
            enabled: false,
          ),
          TvMenuOption(label: 'Quality', onSelect: () => picked = 'quality'),
        ],
      ),
    ));
    await tester.pump();
    final focuses = tester
        .widgetList<Focus>(find.byType(Focus))
        .where((f) => f.child is GestureDetector)
        .toList();
    expect(focuses, hasLength(2));
    expect(focuses[0].canRequestFocus, isFalse);
    expect(focuses[0].skipTraversal, isTrue);
    expect(focuses[0].autofocus, isFalse);
    expect(focuses[1].autofocus, isTrue);
    // Tapping the info row does nothing; the enabled row still fires.
    await tester.tap(find.text('Provider'));
    await tester.pump();
    expect(picked, '');
    await tester.tap(find.text('Quality'));
    await tester.pump();
    expect(picked, 'quality');
  });
}
