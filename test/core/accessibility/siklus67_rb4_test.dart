// RB4 siklus67: live-region pola lama di wilayah RB4
// (voice sheet tanpa container/label/Exclude, skeleton
// tanpa container) + harness root_shell_tv rusak akar:
// SliverFillRemaining(hasScrollBody:false) menanya
// intrinsik HomeLoadedEmptyView yang berisi LayoutBuilder.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/ui/skeleton.dart';
import 'package:hutatsu/features/home/home_screen.dart'
    show HomeLoadedEmptyView;

void main() {
  testWidgets('skeleton live region is its own container',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SkeletonPulse(
            semanticsLabel: 'Loading…',
            builder: (_, color) => ColoredBox(color: color),
          ),
        ),
      ),
    );
    final semantics = tester.widget<Semantics>(
      find.descendant(
        of: find.byType(SkeletonPulse),
        matching: find.byType(Semantics),
      ),
    );
    expect(semantics.container, isTrue,
        reason: 'live region must not merge into neighbours');
    expect(semantics.properties.liveRegion, isTrue);
    expect(semantics.properties.label, 'Loading…');
  });

  test('voice sheet status uses container live region', () {
    final src = File('lib/core/ui/phone_voice_search_sheet.dart')
        .readAsStringSync();
    expect(src, contains('container: true'),
        reason: 'status live region needs its own container');
    expect(src, contains('label: status'),
        reason: 'status announced once as the label');
    expect(src, contains('ExcludeSemantics'),
        reason: 'visual status text excluded from semantics');
  });

  testWidgets(
      'home empty view inside SliverFillRemaining '
      'hasScrollBody false does not throw intrinsic',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: HomeLoadedEmptyView(
                  mode: ContentMode.anime,
                  sourceName: 'allanime',
                  onRetry: () {},
                  onInstallSources: () {},
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull,
        reason: 'LayoutBuilder intrinsic assertion spammed '
            'every frame and hung pumpAndSettle');
    expect(find.byType(HomeLoadedEmptyView), findsOneWidget);
  });
}
