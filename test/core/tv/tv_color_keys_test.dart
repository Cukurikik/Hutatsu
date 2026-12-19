import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tv/tv_color_key_bridge.dart';
import 'package:hutatsu/core/tv/tv_remote_gate_adapter.dart';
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
  return MaterialApp(home: Scaffold(body: child));
}

const focusChild = Focus(
  autofocus: true,
  child: SizedBox(width: 10, height: 10),
);

/// Sends one native colour-key forward exactly as MainActivity
/// does, through the real platform channel.
Future<Object?> sendColorKey(
  WidgetTester tester,
  int keyCode,
  String phase,
) async {
  final data = const StandardMethodCodec().encodeMethodCall(
    MethodCall(kTvColorKeyMethod, {'keyCode': keyCode, 'phase': phase}),
  );
  Object? reply;
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    kTvColorKeyChannelName,
    data,
    (bytes) {
      reply = bytes == null
          ? null
          : const StandardMethodCodec().decodeEnvelope(bytes);
    },
  );
  return reply;
}

void main() {
  group('native payload parsing', () {
    test('colour keycodes 183-186 parse with phase', () {
      expect(
        tvColorKeyEventFromNativeArgs({'keyCode': 183, 'phase': 'down'}),
        (action: TvRemoteAction.colorRed, phase: TvRemotePhase.down),
      );
      expect(
        tvColorKeyEventFromNativeArgs({'keyCode': 186, 'phase': 'repeat'}),
        (action: TvRemoteAction.colorBlue, phase: TvRemotePhase.repeat),
      );
    });

    test('non-colour and malformed payloads are rejected, not guessed', () {
      // 85 is media play/pause: Flutter already delivers it as a
      // logical key, the colour channel must not double-dispatch.
      expect(
        tvColorKeyEventFromNativeArgs({'keyCode': 85, 'phase': 'down'}),
        isNull,
      );
      expect(tvColorKeyEventFromNativeArgs(null), isNull);
      expect(tvColorKeyEventFromNativeArgs('red'), isNull);
      expect(
        tvColorKeyEventFromNativeArgs({'keyCode': '183', 'phase': 'down'}),
        isNull,
      );
      expect(
        tvColorKeyEventFromNativeArgs({'keyCode': 183, 'phase': 'held'}),
        isNull,
      );
      expect(tvColorKeyEventFromNativeArgs({'keyCode': 999}), isNull);
    });
  });

  group('profile gate adapter', () {
    test('unknown facts fail closed, proven facts pass through', () {
      final unknown = tvRemoteGateFromProfileFacts(
        identityLoaded: null,
        isKids: null,
        incognito: null,
      );
      expect(unknown.allows(TvRemoteAction.colorRed), isFalse);
      expect(unknown.allows(TvRemoteAction.playPause), isTrue);

      final clean = tvRemoteGateFromProfileFacts(
        identityLoaded: true,
        isKids: false,
        incognito: false,
      );
      expect(clean.allows(TvRemoteAction.colorRed), isTrue);

      final kids = tvRemoteGateFromProfileFacts(
        identityLoaded: true,
        isKids: true,
        incognito: false,
      );
      expect(kids.blockReason(TvRemoteAction.colorRed), 'kids-profile');
      expect(kids.allows(TvRemoteAction.pause), isTrue);
    });

    test('reader is fresh per call and a throw closes the gate', () {
      var kids = false;
      final reader = tvRemoteGateReader(
        identityLoaded: () => true,
        isKids: () => kids,
        incognito: () => false,
      );
      expect(reader().allows(TvRemoteAction.colorGreen), isTrue);
      kids = true;
      expect(reader().allows(TvRemoteAction.colorGreen), isFalse);

      final throwing = tvRemoteGateReader(
        identityLoaded: () => throw StateError('not registered'),
        isKids: () => false,
        incognito: () => false,
      );
      expect(throwing().allows(TvRemoteAction.colorGreen), isFalse);
      expect(throwing().allows(TvRemoteAction.playPause), isTrue);
    });
  });

  testWidgets('colour press reaches the innermost bound handler', (
    tester,
  ) async {
    final inner = <TvRemoteAction>[];
    final outer = <TvRemoteAction>[];
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => cleanGate,
          handlers: {TvRemoteAction.colorRed: outer.add},
          child: TvRemoteKeyScope(
            gateOf: () => cleanGate,
            handlers: {TvRemoteAction.colorRed: inner.add},
            child: focusChild,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(await sendColorKey(tester, 183, 'down'), isTrue);
    expect(inner, [TvRemoteAction.colorRed]);
    expect(outer, isEmpty);
    await tester.pumpWidget(const SizedBox());
    expect(TvColorKeyBridge.debugEntryCount, 0);
  });

  testWidgets('kids gate swallows colour, outer scope starved', (
    tester,
  ) async {
    final inner = <TvRemoteAction>[];
    final outer = <TvRemoteAction>[];
    var gate = cleanGate;
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => cleanGate,
          handlers: {TvRemoteAction.colorYellow: outer.add},
          child: TvRemoteKeyScope(
            gateOf: () => gate,
            handlers: {TvRemoteAction.colorYellow: inner.add},
            child: focusChild,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(await sendColorKey(tester, 185, 'down'), isTrue);
    expect(inner, [TvRemoteAction.colorYellow]);
    // Profile switch to Kids closes the very next press.
    gate = kidsGate;
    expect(await sendColorKey(tester, 185, 'down'), isTrue);
    expect(inner, [TvRemoteAction.colorYellow]);
    expect(outer, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('held colour key: repeat and up never re-fire', (
    tester,
  ) async {
    final seen = <TvRemoteAction>[];
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => cleanGate,
          handlers: {TvRemoteAction.colorBlue: seen.add},
          child: focusChild,
        ),
      ),
    );
    await tester.pump();
    expect(await sendColorKey(tester, 186, 'down'), isTrue);
    expect(await sendColorKey(tester, 186, 'repeat'), isTrue);
    expect(await sendColorKey(tester, 186, 'repeat'), isTrue);
    expect(await sendColorKey(tester, 186, 'up'), isFalse);
    expect(seen, [TvRemoteAction.colorBlue]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shielded unbound scope swallows colour over outer handler', (
    tester,
  ) async {
    final outer = <TvRemoteAction>[];
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => cleanGate,
          handlers: {TvRemoteAction.colorGreen: outer.add},
          child: TvRemoteKeyScope(
            gateOf: () => cleanGate,
            handlers: const {},
            shieldUnbound: true,
            child: focusChild,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(await sendColorKey(tester, 184, 'down'), isTrue);
    expect(outer, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('disabled scope is skipped, outer handler acts', (
    tester,
  ) async {
    final inner = <TvRemoteAction>[];
    final outer = <TvRemoteAction>[];
    await tester.pumpWidget(
      harness(
        TvRemoteKeyScope(
          gateOf: () => cleanGate,
          handlers: {TvRemoteAction.colorRed: outer.add},
          child: TvRemoteKeyScope(
            gateOf: () => cleanGate,
            handlers: {TvRemoteAction.colorRed: inner.add},
            enabled: false,
            child: focusChild,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(await sendColorKey(tester, 183, 'down'), isTrue);
    expect(inner, isEmpty);
    expect(outer, [TvRemoteAction.colorRed]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('no mounted scope: dispatch reports unhandled', (
    tester,
  ) async {
    await tester.pumpWidget(harness(focusChild));
    await tester.pump();
    expect(
      TvColorKeyBridge.dispatch(
        TvRemoteAction.colorRed,
        TvRemotePhase.down,
      ),
      isFalse,
    );
    // Non-colour actions never enter this bridge.
    expect(
      TvColorKeyBridge.dispatch(
        TvRemoteAction.playPause,
        TvRemotePhase.down,
      ),
      isFalse,
    );
  });

  testWidgets('later-mounted dialog-like scope wins over deeper screen scope', (
    tester,
  ) async {
    final screen = <TvRemoteAction>[];
    await tester.pumpWidget(
      harness(
        Stack(
          children: [
            TvRemoteKeyScope(
              gateOf: () => cleanGate,
              handlers: const {},
              child: TvRemoteKeyScope(
                gateOf: () => cleanGate,
                handlers: {TvRemoteAction.colorRed: screen.add},
                child: focusChild,
              ),
            ),
            // Dialog route analogue: separate subtree, shallower
            // than the screen's nested scope, mounted after it.
            TvRemoteKeyScope(
              gateOf: () => cleanGate,
              handlers: const {},
              shieldUnbound: true,
              child: const SizedBox(width: 10, height: 10),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(await sendColorKey(tester, 183, 'down'), isTrue);
    expect(screen, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
