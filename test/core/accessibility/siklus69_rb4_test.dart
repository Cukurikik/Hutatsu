// RB4 siklus69 (jarum69): scanner record/null innocent +
// cascade/this positive pins (meta-gate over the gate
// block), dry-layout of zero-intrinsic proxies, intrinsic
// boundary collapse pin, skeleton node identity.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/ui/skeleton.dart';
import 'package:hutatsu/core/ui/states.dart';
import 'package:hutatsu/features/home/home_screen.dart'
    show HomeLoadedEmptyView;

void main() {
  test('scanner siklus69 block pins record/null/cascade/this',
      () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus69');
    expect(start, isNonNegative,
        reason: 'siklus69 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      'final r = (\$name: 1);',
      'W(\$name: null);',
      'obj..\$name = set;',
      'this.\$name = set;',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
  });

  testWidgets('zero-intrinsic proxies dry-layout does not throw',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const SizedBox(
                height: 200,
                child: EmptyState(
                icon: Icons.inbox_outlined,
                  message: 'Nothing here',
                ),
              ),
              SizedBox(
                height: 200,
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
    for (final type in [EmptyState, HomeLoadedEmptyView]) {
      final box = tester.renderObject<RenderBox>(
        find.byType(type),
      );
      // Dialog/table hosts may ask dry layout before real
      // layout; LayoutBuilder has no dry layout either.
      final dry = box.getDryLayout(
        const BoxConstraints(maxWidth: 400, maxHeight: 400),
      );
      expect(dry.isFinite, isTrue,
          reason: '$type dry layout must be finite');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'intrinsic boundary: IntrinsicHeight measures empty '
      'state as zero (documented collapse)', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: IntrinsicHeight(
              child: EmptyState(
                icon: Icons.inbox_outlined,
                message: 'Nothing here',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(EmptyState)).height,
      0,
      reason: 'boundary pin: never size EmptyState by '
          'IntrinsicHeight/dialog/table (siklus68 doc)',
    );
  });

  testWidgets(
      'skeleton label change keeps same semantics node id',
      (tester) async {
    final handle = tester.ensureSemantics();
    Widget host(String label) => MaterialApp(
          home: Scaffold(
            body: SkeletonPulse(
              semanticsLabel: label,
              builder: (_, color) => ColoredBox(color: color),
            ),
          ),
        );
    await tester.pumpWidget(host('Loading…'));
    final before =
        tester.getSemantics(find.bySemanticsLabel('Loading…'));
    await tester.pumpWidget(host('Loading episodes…'));
    final after = tester
        .getSemantics(find.bySemanticsLabel('Loading episodes…'));
    expect(after.id, before.id,
        reason: 'label change updates the single live node, '
            'not a new announcement node');
    handle.dispose();
  });
}
