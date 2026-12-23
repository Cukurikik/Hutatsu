import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/state/session_snapshot.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/shell/session_restore_prompt.dart';

class _FakeStore extends SessionSnapshotStore {
  _FakeStore(this.snapshot);

  final SessionSnapshot snapshot;

  @override
  SessionSnapshot? read({int? nowMs}) => snapshot;
}

SessionSnapshot _snapshot() => SessionSnapshot(
  kind: SessionKind.player,
  sourceId: const SourceId('src1'),
  showId: 'https://example.invalid/show',
  showTitle: 'Show',
  queue: [
    Episode(
      id: EntityId('ep1'),
      title: 'Episode 1',
      number: 1,
      url: WebUrl('https://example.invalid/ep1'),
    ),
  ],
  index: 0,
  updatedMs: DateTime.now().millisecondsSinceEpoch,
);

Future<void> _pumpOffer(
  WidgetTester t, {
  required Future<void> Function() clear,
  required Future<void> Function(BuildContext, SessionSnapshot) resume,
}) async {
  resetSessionRestoreOfferForTest();
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => maybeOfferSessionRestore(
              context,
              actionTimeout: const Duration(milliseconds: 100),
              storeOverride: _FakeStore(_snapshot()),
              clearOverride: clear,
              resumeOverride: resume,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  expect(find.text('Continue Watching'), findsOneWidget);
  await t.tap(find.text('Resume'));
  await t.pump();
}

void main() {
  testWidgets('hung clear hits deadline, snackbar shows, resume still runs', (
    t,
  ) async {
    var resumed = 0;
    await _pumpOffer(
      t,
      clear: () => Completer<void>().future,
      resume: (_, _) async => resumed++,
    );
    // Before the deadline the resume has not run yet.
    expect(resumed, 0);
    await t.pump(const Duration(milliseconds: 150));
    await t.pump();
    expect(resumed, 1);
    expect(find.text('Something went wrong'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('throwing clear shows snackbar and resume still runs', (
    t,
  ) async {
    var resumed = 0;
    await _pumpOffer(
      t,
      clear: () async => throw StateError('clear failed'),
      resume: (_, _) async => resumed++,
    );
    await t.pump();
    expect(resumed, 1);
    expect(find.text('Something went wrong'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('throwing resume push shows honest snackbar', (t) async {
    await _pumpOffer(
      t,
      clear: () async {},
      resume: (_, _) async => throw StateError('push failed'),
    );
    await t.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });
}
