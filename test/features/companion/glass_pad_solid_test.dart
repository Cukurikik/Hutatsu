// Redesign lanjutan (UI-OWNER-DESIGNS §0 C4): kaca hanya di dock —
// GlassPad (touchpad remote) permukaannya solid surface + hairline, tanpa
// blur. Nama "glass" di file ini historis; implementasinya wajib solid.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watch_app/core/theme/app_colors.dart';
import 'package:watch_app/features/companion/glass_pad.dart';

void main() {
  testWidgets('GlassPad renders a solid surface, never a blur', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GlassPad(
            navigation: true,
            onStep: (_) {},
            onHold: (_) {},
            onRelease: (_) {},
            onTap: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(GlassPad), findsOneWidget);
    // No backdrop blur anywhere inside the pad.
    expect(
      find.descendant(
        of: find.byType(GlassPad),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );
    // The pad body is a solid surface container with a hairline border.
    final surface = find.descendant(
      of: find.byType(GlassPad),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == AppColors.surface &&
            (w.decoration as BoxDecoration).border is Border &&
            ((w.decoration as BoxDecoration).border as Border).top.color ==
                AppColors.hairline,
      ),
    );
    expect(surface, findsOneWidget);
  });
}
