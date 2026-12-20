import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/home/library_bulk_bar.dart';

void main() {
  group('LibraryBulkController', () {
    test('enter picks the key, toggle flips it, exit clears all', () {
      final c = LibraryBulkController();
      var notices = 0;
      c.addListener(() => notices++);
      expect(c.active, isFalse);
      c.enter('a::1');
      expect(c.active, isTrue);
      expect(c.contains('a::1'), isTrue);
      expect(c.count, 1);
      c.toggle('b::2');
      expect(c.count, 2);
      c.toggle('a::1');
      expect(c.contains('a::1'), isFalse);
      c.selectAllVisible(['x::1', 'y::2', 'z::3']);
      expect(c.count, 3);
      expect(c.contains('b::2'), isFalse);
      c.exit();
      expect(c.active, isFalse);
      expect(c.isEmpty, isTrue);
      expect(notices, 5);
      c.dispose();
    });

    test('gate flip that shuts the gate exits and drops picks', () {
      final c = LibraryBulkController();
      final source = ValueNotifier<bool>(true);
      var gateOpen = true;
      c.attachGate(gateOpen: () => gateOpen, sources: [source, null]);
      c.enter('a::1');
      source.value = false;
      expect(c.active, isTrue, reason: 'gate still open, mode stays');
      gateOpen = false;
      source.value = true;
      expect(c.active, isFalse);
      expect(c.isEmpty, isTrue);
      c.detachGate();
      c.enter('a::1');
      source.value = false;
      expect(c.active, isTrue, reason: 'detached sources no longer cancel');
      c.dispose();
      source.dispose();
    });
  });

  testWidgets('overlay shows the check only for a picked cell',
      (tester) async {
    final c = LibraryBulkController();
    await tester.pumpWidget(
      MaterialApp(
        home: BulkSelectionOverlay(
          controller: c,
          cellKey: 'a::1',
          enabled: true,
          child: const SizedBox(width: 40, height: 40),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('bulk-check-a::1')), findsNothing);
    c.enter('a::1');
    await tester.pump();
    expect(find.byKey(const ValueKey('bulk-check-a::1')), findsOneWidget);
    c.exit();
    await tester.pump();
    expect(find.byKey(const ValueKey('bulk-check-a::1')), findsNothing);
    c.dispose();
  });
}
