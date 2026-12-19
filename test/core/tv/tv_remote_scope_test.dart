import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tv/tv_remote_keys.dart';
import 'package:hutatsu/core/tv/tv_remote_scope.dart';

const cleanGate = TvRemoteGate(
  identityLoaded: true,
  isKids: false,
  incognito: false,
);
const kidsGate = TvRemoteGate(
  identityLoaded: true,
  isKids: true,
  incognito: false,
);

Widget harness(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: child,
    ),
  );
}

void main() {
  testWidgets('transport acts even when the gate is closed', (tester) async {
    final seen = <TvRemoteAction>[];
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => kidsGate,
          handlers: {TvRemoteAction.playPause: seen.add},
          child: const Focus(autofocus: true, child: SizedBox(width: 10, height: 10)),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
    expect(seen, [TvRemoteAction.playPause]);
  });

  testWidgets('blocked non-transport is swallowed, outer scope starved',
      (tester) async {
    final inner = <TvRemoteAction>[];
    final outer = <TvRemoteAction>[];
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => cleanGate,
          handlers: {TvRemoteAction.next: outer.add},
          child: TvRemoteKeyScope(
            gateOf: () => kidsGate,
            handlers: {TvRemoteAction.next: inner.add},
            child: const Focus(autofocus: true, child: SizedBox(width: 10, height: 10)),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaTrackNext);
    expect(inner, isEmpty);
    expect(outer, isEmpty, reason: 'swallowed, never falls through');
  });

  testWidgets('allowed non-transport acts; gate is read fresh per press',
      (tester) async {
    var gate = cleanGate;
    final seen = <TvRemoteAction>[];
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => gate,
          handlers: {TvRemoteAction.next: seen.add},
          child: const Focus(autofocus: true, child: SizedBox(width: 10, height: 10)),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaTrackNext);
    gate = kidsGate;
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaTrackNext);
    expect(seen, [TvRemoteAction.next], reason: 'second press blocked');
  });

  testWidgets('throwing gateOf blocks non-transport, transport survives',
      (tester) async {
    final seen = <TvRemoteAction>[];
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => throw StateError('profile store gone'),
          handlers: {
            TvRemoteAction.next: seen.add,
            TvRemoteAction.playPause: seen.add,
          },
          child: const Focus(autofocus: true, child: SizedBox(width: 10, height: 10)),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaTrackNext);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
    expect(seen, [TvRemoteAction.playPause]);
  });

  testWidgets('unbound allowed action falls through to outer scope',
      (tester) async {
    final outer = <TvRemoteAction>[];
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => cleanGate,
          handlers: {TvRemoteAction.info: outer.add},
          child: TvRemoteKeyScope(
            gateOf: () => cleanGate,
            handlers: const {},
            child: const Focus(autofocus: true, child: SizedBox(width: 10, height: 10)),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.info);
    expect(outer, [TvRemoteAction.info]);
  });

  testWidgets('repeat: toggle swallowed, seek repeats act', (tester) async {
    final seen = <TvRemoteAction>[];
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => cleanGate,
          handlers: {
            TvRemoteAction.playPause: seen.add,
            TvRemoteAction.fastForward: seen.add,
          },
          child: const Focus(autofocus: true, child: SizedBox(width: 10, height: 10)),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.mediaPlayPause);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.mediaPlayPause);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.mediaPlayPause);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.mediaFastForward);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.mediaFastForward);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.mediaFastForward);
    expect(seen, [
      TvRemoteAction.playPause,
      TvRemoteAction.fastForward,
      TvRemoteAction.fastForward,
    ]);
  });

  testWidgets('throwing handler is reported and key stays handled',
      (tester) async {
    final outer = <TvRemoteAction>[];
    final errors = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previous);
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => cleanGate,
          handlers: {TvRemoteAction.next: outer.add},
          child: TvRemoteKeyScope(
            gateOf: () => cleanGate,
            handlers: {
              TvRemoteAction.next: (_) => throw StateError('boom'),
            },
            child: const Focus(autofocus: true, child: SizedBox(width: 10, height: 10)),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaTrackNext);
    FlutterError.onError = previous;
    expect(errors, hasLength(1));
    expect(outer, isEmpty);
  });

  testWidgets('disabled scope ignores instead of swallowing', (tester) async {
    final inner = <TvRemoteAction>[];
    final outer = <TvRemoteAction>[];
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => cleanGate,
          handlers: {TvRemoteAction.next: outer.add},
          child: TvRemoteKeyScope(
            gateOf: () => kidsGate,
            handlers: {TvRemoteAction.next: inner.add},
            enabled: false,
            child: const Focus(autofocus: true, child: SizedBox(width: 10, height: 10)),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaTrackNext);
    expect(inner, isEmpty);
    expect(outer, [TvRemoteAction.next]);
  });

  testWidgets('non-remote keys are left alone', (tester) async {
    final seen = <TvRemoteAction>[];
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => cleanGate,
          handlers: {TvRemoteAction.playPause: seen.add},
          child: const Focus(autofocus: true, child: SizedBox(width: 10, height: 10)),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(seen, isEmpty);
  });

  testWidgets('TvPopupSurface traps focus and dispatches', (tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    final seen = <TvRemoteAction>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvPopupSurface(
            targets: [node],
            gateOf: () => cleanGate,
            handlers: {TvRemoteAction.playPause: seen.add},
            child: Focus(
              focusNode: node,
              child: const SizedBox(width: 10, height: 10),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(node.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
    expect(seen, [TvRemoteAction.playPause]);
  });

  testWidgets('TvSafeSurface pads into the overscan-safe area',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: TvSafeSurface(
          gateOf: () => cleanGate,
          child: const SizedBox.expand(key: Key('content')),
        ),
      ),
    );
    await tester.pump();
    final rect = tester.getRect(find.byKey(const Key('content')));
    expect(rect.left, 96);
    expect(rect.top, 54);
    expect(rect.right, 1920 - 96);
    expect(rect.bottom, 1080 - 54);
  });
}
