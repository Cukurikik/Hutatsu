import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/trailer/trailer_screen.dart';

Widget _app(TrailerScreen screen) => MaterialApp(home: screen);

void main() {
  testWidgets('extractor throw lands on failed with Retry, retry recovers',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(TrailerScreen(
      videoId: VideoId('abc123'),
      hdEnabled: false,
      resolve: () async {
        calls++;
        if (calls == 1) throw StateError('extractor down');
        return 'https://x.test/trailer.mp4';
      },
      openStream: (_) async {},
      stageBuilder: (_) => const Text('playing'),
    )));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('trailer-retry')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('trailer-retry')));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(find.text('playing'), findsOneWidget);
  });

  testWidgets('hung resolve times out into Retry, no spinner forever',
      (tester) async {
    final never = Completer<String?>();
    await tester.pumpWidget(_app(TrailerScreen(
      videoId: VideoId('abc123'),
      hdEnabled: false,
      loadTimeout: const Duration(milliseconds: 100),
      resolve: () => never.future,
      openStream: (_) async {},
      stageBuilder: (_) => const Text('playing'),
    )));
    await tester.pump();
    expect(find.byKey(const ValueKey('trailer-retry')), findsNothing);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('trailer-retry')), findsOneWidget);
  });

  testWidgets('HD resolve throw falls through to the muxed stream',
      (tester) async {
    await tester.pumpWidget(_app(TrailerScreen(
      videoId: VideoId('abc123'),
      hdEnabled: true,
      resolveHd: () async => throw StateError('hd down'),
      resolve: () async => 'https://x.test/trailer.mp4',
      openStream: (_) async {},
      stageBuilder: (_) => const Text('playing'),
    )));
    await tester.pump();
    await tester.pump();
    expect(find.text('playing'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('open throw lands on failed with Retry', (tester) async {
    await tester.pumpWidget(_app(TrailerScreen(
      videoId: VideoId('abc123'),
      hdEnabled: false,
      resolve: () async => 'https://x.test/trailer.mp4',
      openStream: (_) async => throw StateError('player refused'),
      stageBuilder: (_) => const Text('playing'),
    )));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('trailer-retry')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
