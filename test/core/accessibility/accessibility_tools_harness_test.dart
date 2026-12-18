import 'dart:convert';
import 'dart:io';

import 'package:accessibility_tools/accessibility_tools.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';

/// Dev/test-only accessibility harness (accessibility_tools 2.8.0, MIT).
///
/// The package is a dev_dependency and must never be imported from lib/:
/// it depends on flutter_test itself, so a runtime import would pull test
/// code toward production. These tests are the integration surface: they
/// run the upstream checkers (semantic label, minimum tap area, input
/// label, image label) over representative Hutatsu widgets, with negative
/// controls proving the checkers are actually active rather than vacuous.
/// No user content, network, or storage is involved, so the
/// Kids/incognito/NSFW gates are untouched by construction.
void main() {
  // Captured before any test toggles it: checkers must be off in tests
  // unless a test explicitly opts in.
  final defaultRunCheckersInTests =
      AccessibilityTools.debugRunCheckersInTests;

  setUp(() {
    AccessibilityTools.debugRunCheckersInTests = true;
    AccessibilityTools.debugIgnoreTapAreaIssuesInTools = true;
  });

  tearDown(() {
    AccessibilityTools.debugRunCheckersInTests = false;
    AccessibilityTools.debugIgnoreTapAreaIssuesInTools = true;
  });

  Future<String> pumpWithTools(WidgetTester tester, Widget home) async {
    final log = StringBuffer();
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      log.writeln(message);
    };
    try {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => AccessibilityTools(
            logLevel: LogLevel.warning,
            child: child,
          ),
          home: Scaffold(body: Center(child: home)),
        ),
      );
      // Semantic information lands at the end of a frame; the checker
      // updates in a post-frame callback, so pump past it.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
    } finally {
      debugPrint = originalDebugPrint;
    }
    return log.toString();
  }

  testWidgets(
    'labelled TV surface is clean and D-pad OK still activates',
    (tester) async {
      var taps = 0;
      final log = await pumpWithTools(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TvFocusable(
              autofocus: true,
              semanticLabel: 'Play episode 1',
              onTap: () => taps++,
              child: const SizedBox(
                width: 160,
                height: 72,
                child: ExcludeSemantics(
                  child: Center(child: Text('Play')),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Search',
              onPressed: () {},
              icon: const Icon(Icons.search),
            ),
            const SizedBox(
              width: 240,
              child: TextField(
                decoration: InputDecoration(labelText: 'Search titles'),
              ),
            ),
            Image.memory(
              base64Decode(
                'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8'
                'Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=',
              ),
              width: 64,
              height: 64,
              semanticLabel: 'Poster',
            ),
          ],
        ),
      );

      expect(log, isNot(contains('ACCESSIBILITY ISSUES FOUND')));

      // The checker overlay must not steal D-pad focus or the OK key.
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(taps, 1);
    },
  );

  testWidgets(
    'negative control: unlabelled icon button is flagged',
    (tester) async {
      final log = await pumpWithTools(
        tester,
        IconButton(
          onPressed: () {},
          icon: const Icon(Icons.person),
        ),
      );

      expect(log, contains('ACCESSIBILITY ISSUES FOUND'));
      expect(log, contains('Tap area is missing a semantic label'));
    },
  );

  testWidgets(
    'negative control: undersized TV tap area is flagged',
    (tester) async {
      final log = await pumpWithTools(
        tester,
        TvFocusable(
          semanticLabel: 'Tiny target',
          onTap: () {},
          child: const SizedBox(width: 24, height: 24),
        ),
      );

      expect(log, contains('ACCESSIBILITY ISSUES FOUND'));
      expect(log, contains('is too small'));
    },
  );

  testWidgets(
    'negative control: unlabelled image is flagged',
    (tester) async {
      final log = await pumpWithTools(
        tester,
        Image.memory(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8'
            'Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=',
          ),
          width: 64,
          height: 64,
        ),
      );

      expect(log, contains('Image widget is missing a semantic label.'));
    },
  );

  testWidgets(
    'checker overlay stays off in tests unless explicitly enabled',
    (tester) async {
      expect(defaultRunCheckersInTests, isFalse);
      AccessibilityTools.debugRunCheckersInTests = false;

      final log = await pumpWithTools(
        tester,
        IconButton(
          onPressed: () {},
          icon: const Icon(Icons.person),
        ),
      );

      // No overlay UI is inserted and the child renders untouched.
      expect(find.byIcon(Icons.accessibility_new), findsNothing);
      expect(find.byIcon(Icons.build), findsNothing);
      expect(find.byIcon(Icons.person), findsOneWidget);
      // Characterization of an upstream quirk in 2.8.0: the State still
      // listens to semantics updates and logs issues even when the
      // overlay is disabled in tests. That is exactly why this package
      // stays a dev_dependency and is never imported from lib/ — if a
      // future pin fixes this, this expectation should be revisited.
      expect(log, contains('ACCESSIBILITY ISSUES FOUND'));
    },
  );

  testWidgets(
    'a passing private label is never echoed into the checker log',
    (tester) async {
      const privateLabel = 'Private title that must not be logged';
      final log = await pumpWithTools(
        tester,
        TvFocusable(
          semanticLabel: privateLabel,
          onTap: () {},
          child: const SizedBox(width: 160, height: 72),
        ),
      );

      expect(log, isNot(contains('ACCESSIBILITY ISSUES FOUND')));
      expect(log, isNot(contains(privateLabel)));
    },
  );

  test('package stays dev-only: exact pin, never imported from lib/', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final devStart = pubspec.indexOf('\ndev_dependencies:');
    expect(devStart, greaterThan(0));
    final runtimeSection = pubspec.substring(0, devStart);
    final devSection = pubspec.substring(devStart);
    expect(runtimeSection, isNot(contains('accessibility_tools')));
    expect(devSection, contains('accessibility_tools: 2.8.0'));

    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        if (entity.readAsStringSync().contains(
          'package:accessibility_tools/',
        )) {
          offenders.add(entity.path);
        }
      }
    }
    expect(offenders, isEmpty);
  });
}
