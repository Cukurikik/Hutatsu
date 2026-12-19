import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tv/launcher_channel_plan.dart';
import 'package:hutatsu/core/tv/tv_capabilities.dart';
import 'package:hutatsu/core/tv/tv_focus_trap.dart';
import 'package:hutatsu/core/tv/tv_keys.dart';
import 'package:hutatsu/core/tv/tv_native_contract.dart';
import 'package:hutatsu/core/tv/tv_overscan.dart';
import 'package:hutatsu/core/tv/tv_remote_keys.dart';
import 'package:hutatsu/core/tv/watch_next_payload.dart';

const openGate = TvRemoteGate(
  identityLoaded: true,
  isKids: false,
  incognito: false,
);

TvRemoteDecision decide(
  TvRemoteAction? action, {
  TvRemotePhase phase = TvRemotePhase.down,
  TvRemoteGate gate = openGate,
  bool bound = true,
}) => decideTvRemoteKey(
  action: action,
  phase: phase,
  gate: gate,
  bound: bound,
);

void main() {
  group('remote key classification', () {
    test('logical media/channel/guide keys map, others do not', () {
      expect(
        TvRemoteAction.fromLogicalKey(LogicalKeyboardKey.mediaPlayPause),
        TvRemoteAction.playPause,
      );
      expect(
        TvRemoteAction.fromLogicalKey(LogicalKeyboardKey.mediaFastForward),
        TvRemoteAction.fastForward,
      );
      expect(
        TvRemoteAction.fromLogicalKey(LogicalKeyboardKey.channelUp),
        TvRemoteAction.channelUp,
      );
      expect(
        TvRemoteAction.fromLogicalKey(LogicalKeyboardKey.guide),
        TvRemoteAction.guide,
      );
      expect(
        TvRemoteAction.fromLogicalKey(LogicalKeyboardKey.arrowUp),
        isNull,
      );
      expect(
        TvRemoteAction.fromLogicalKey(LogicalKeyboardKey.select),
        isNull,
      );
      expect(
        TvRemoteAction.fromLogicalKey(LogicalKeyboardKey.audioVolumeUp),
        isNull,
      );
    });

    test('android keycodes carry the colour keys, unknown is null', () {
      expect(TvRemoteAction.fromAndroidKeyCode(183), TvRemoteAction.colorRed);
      expect(
        TvRemoteAction.fromAndroidKeyCode(184),
        TvRemoteAction.colorGreen,
      );
      expect(
        TvRemoteAction.fromAndroidKeyCode(185),
        TvRemoteAction.colorYellow,
      );
      expect(
        TvRemoteAction.fromAndroidKeyCode(186),
        TvRemoteAction.colorBlue,
      );
      expect(TvRemoteAction.fromAndroidKeyCode(85), TvRemoteAction.playPause);
      expect(TvRemoteAction.fromAndroidKeyCode(166), TvRemoteAction.channelUp);
      expect(TvRemoteAction.fromAndroidKeyCode(9999), isNull);
      expect(TvRemoteAction.fromAndroidKeyCode(-1), isNull);
    });

    test('tv_keys extension exposes the remote action', () {
      const event = KeyDownEvent(
        physicalKey: PhysicalKeyboardKey.keyA,
        logicalKey: LogicalKeyboardKey.mediaPause,
        timeStamp: Duration.zero,
      );
      expect(event.remoteAction, TvRemoteAction.pause);
      expect(tvRemotePhaseOf(event), TvRemotePhase.down);
    });
  });

  group('remote dispatch gate', () {
    test('transport always acts, even Kids/incognito/unknown', () {
      for (final gate in [
        TvRemoteGate.unknown,
        const TvRemoteGate(identityLoaded: true, isKids: true, incognito: false),
        const TvRemoteGate(identityLoaded: true, isKids: false, incognito: true),
      ]) {
        expect(decide(TvRemoteAction.pause, gate: gate), TvRemoteDecision.act);
        expect(
          decide(TvRemoteAction.fastForward, gate: gate),
          TvRemoteDecision.act,
        );
        expect(
          decide(TvRemoteAction.captions, gate: gate),
          TvRemoteDecision.act,
        );
      }
    });

    test('non-transport is swallowed fail-closed, never ignored', () {
      final cases = <(TvRemoteGate, String)>[
        (TvRemoteGate.unknown, 'identity-not-loaded'),
        (
          const TvRemoteGate(
            identityLoaded: true,
            isKids: true,
            incognito: false,
          ),
          'kids-profile',
        ),
        (
          const TvRemoteGate(
            identityLoaded: true,
            isKids: false,
            incognito: true,
          ),
          'incognito',
        ),
      ];
      for (final (gate, reason) in cases) {
        for (final action in [
          TvRemoteAction.next,
          TvRemoteAction.previous,
          TvRemoteAction.channelUp,
          TvRemoteAction.guide,
          TvRemoteAction.info,
          TvRemoteAction.record,
          TvRemoteAction.colorRed,
        ]) {
          expect(decide(action, gate: gate), TvRemoteDecision.swallow);
          expect(gate.blockReason(action), reason);
        }
      }
    });

    test('open gate acts; unbound colour swallows, unbound media ignores', () {
      expect(decide(TvRemoteAction.colorBlue), TvRemoteDecision.act);
      expect(
        decide(TvRemoteAction.colorBlue, bound: false),
        TvRemoteDecision.swallow,
      );
      expect(
        decide(TvRemoteAction.guide, bound: false),
        TvRemoteDecision.ignore,
      );
      expect(decide(null), TvRemoteDecision.ignore);
    });

    test('repeat only for seek/channel; up never acts', () {
      expect(
        decide(TvRemoteAction.fastForward, phase: TvRemotePhase.repeat),
        TvRemoteDecision.act,
      );
      expect(
        decide(TvRemoteAction.channelDown, phase: TvRemotePhase.repeat),
        TvRemoteDecision.act,
      );
      expect(
        decide(TvRemoteAction.playPause, phase: TvRemotePhase.repeat),
        TvRemoteDecision.swallow,
      );
      expect(
        decide(TvRemoteAction.colorRed, phase: TvRemotePhase.repeat),
        TvRemoteDecision.swallow,
      );
      expect(
        decide(TvRemoteAction.play, phase: TvRemotePhase.up),
        TvRemoteDecision.ignore,
      );
    });
  });

  group('overscan', () {
    test('standard margin is 5% per edge on the design canvas', () {
      final insets = TvOverscan.standard.insetsFor(const Size(960, 540));
      expect(insets.left, 48);
      expect(insets.right, 48);
      expect(insets.top, 27);
      expect(insets.bottom, 27);
    });

    test('unknown/absurd reports fall back, large reports clamp', () {
      for (final reported in [null, double.nan, double.infinity, -0.5]) {
        expect(
          TvOverscan.fromReported(reported).fraction,
          kTvOverscanDefaultFraction,
        );
      }
      expect(TvOverscan.fromReported(0.5).fraction, kTvOverscanMaxFraction);
      expect(TvOverscan.fromReported(0).fraction, 0);
      expect(TvOverscan.fromReported(0.03).fraction, 0.03);
    });

    test('degenerate size and rect containment', () {
      expect(
        TvOverscan.standard.insetsFor(Size.zero),
        EdgeInsets.zero,
      );
      const size = Size(960, 540);
      expect(
        TvOverscan.standard.containsRect(
          const Rect.fromLTRB(48, 27, 912, 513),
          size,
        ),
        isTrue,
      );
      expect(
        TvOverscan.standard.containsRect(
          const Rect.fromLTRB(0, 27, 912, 513),
          size,
        ),
        isFalse,
      );
    });
  });

  group('launcher channel plan', () {
    const caps = TvCapabilities(
      isTv: true,
      watchNextSupported: true,
      launcherChannelSupported: true,
    );
    const choices = TvPlaybackChoices(launcherChannelOptIn: true);
    LauncherChannelGate gate({
      bool identityLoaded = true,
      bool isKids = false,
      bool incognito = false,
      TvCapabilities capabilities = caps,
      TvPlaybackChoices ch = choices,
    }) => LauncherChannelGate(
      identityLoaded: identityLoaded,
      isKids: isKids,
      incognito: incognito,
      capabilities: capabilities,
      choices: ch,
    );
    const candidate = WatchNextCandidate(
      id: 'show-1',
      title: 'A Show',
      isAdult: false,
      deepLink: 'hutatsu://watch/show-1',
      progressFraction: 0.4,
    );

    test('allowed plan publishes sanitised programs', () {
      final plan = buildLauncherChannelPlan(
        gate: gate(),
        title: '  Continue\nwatching  ',
        candidates: const [candidate],
      );
      expect(plan.action, LauncherChannelAction.publish);
      expect(plan.title, 'Continue watching');
      expect(plan.programs, hasLength(1));
      expect(plan.blockReason, isNull);
      expect(plan.toNativeMap()['channelId'], kLauncherChannelId);
    });

    test('every closed gate clears with a reason, never keeps', () {
      final cases = <(LauncherChannelGate, String)>[
        (gate(identityLoaded: false), 'identity-not-loaded'),
        (gate(isKids: true), 'kids-profile'),
        (gate(incognito: true), 'incognito'),
        (gate(ch: const TvPlaybackChoices()), 'not-opted-in'),
        (
          gate(
            capabilities: const TvCapabilities(
              launcherChannelSupported: true,
            ),
          ),
          'not-known-tv',
        ),
        (
          gate(capabilities: const TvCapabilities(isTv: true)),
          'launcher-channel-unreported',
        ),
      ];
      for (final (g, reason) in cases) {
        final plan = buildLauncherChannelPlan(
          gate: g,
          title: 'Continue',
          candidates: const [candidate],
        );
        expect(plan.action, LauncherChannelAction.clear, reason: reason);
        expect(plan.programs, isEmpty, reason: reason);
        expect(plan.blockReason, reason);
      }
    });

    test('watch-next opt-in alone does not open the channel', () {
      final plan = buildLauncherChannelPlan(
        gate: gate(ch: const TvPlaybackChoices(watchNextOptIn: true)),
        title: 'Continue',
        candidates: const [candidate],
      );
      expect(plan.action, LauncherChannelAction.clear);
      expect(plan.blockReason, 'not-opted-in');
    });

    test('adult and adult-unknown never publish; empty clears', () {
      final plan = buildLauncherChannelPlan(
        gate: gate(),
        title: 'Continue',
        candidates: const [
          WatchNextCandidate(
            id: 'a',
            title: 'Adult',
            isAdult: true,
            deepLink: 'hutatsu://watch/a',
          ),
          WatchNextCandidate(
            id: 'b',
            title: 'Unknown',
            deepLink: 'hutatsu://watch/b',
          ),
        ],
      );
      expect(plan.action, LauncherChannelAction.clear);
      expect(plan.blockReason, 'no-programs');
    });

    test('capability parser reads launcher support defensively', () {
      final parsed = TvCapabilities.fromNativeMap({
        'isTv': true,
        'launcherChannelSupported': true,
      });
      expect(parsed.launcherChannelSupported, isTrue);
      final garbage = TvCapabilities.fromNativeMap({
        'launcherChannelSupported': 'yes',
      });
      expect(garbage.launcherChannelSupported, isNull);
    });

    test('native contract fails honestly without a handler', () async {
      final client = TvNativeClient(
        invoker: (method, args) async => throw StateError('no handler'),
      );
      final plan = buildLauncherChannelPlan(
        gate: gate(),
        title: 'Continue',
        candidates: const [candidate],
      );
      expect(await client.publishLauncherChannel(plan), isFalse);
      final ok = TvNativeClient(invoker: (method, args) async => true);
      expect(await ok.publishLauncherChannel(plan), isTrue);
      final lying = TvNativeClient(invoker: (method, args) async => 'ok');
      expect(await lying.publishLauncherChannel(plan), isFalse);
    });
  });

  group('focus trap', () {
    testWidgets('claims first target, reclaims steal, restores on dispose', (
      tester,
    ) async {
      final opener = FocusNode(debugLabel: 'opener');
      final inside = FocusNode(debugLabel: 'inside');
      final outside = FocusNode(debugLabel: 'outside');
      addTearDown(() {
        opener.dispose();
        inside.dispose();
        outside.dispose();
      });
      var showTrap = false;
      late StateSetter setOuter;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              setOuter = setState;
              return Scaffold(
                body: Column(
                  children: [
                    Focus(focusNode: opener, child: const Text('opener')),
                    Focus(focusNode: outside, child: const Text('outside')),
                    if (showTrap)
                      TvFocusTrap(
                        targets: [inside],
                        child: Focus(
                          focusNode: inside,
                          child: const Text('inside'),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      opener.requestFocus();
      await tester.pump();
      expect(opener.hasPrimaryFocus, isTrue);

      setOuter(() => showTrap = true);
      await tester.pump();
      await tester.pump();
      expect(inside.hasPrimaryFocus, isTrue);

      // Something underneath steals focus: the trap takes it back.
      outside.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(inside.hasPrimaryFocus, isTrue);

      setOuter(() => showTrap = false);
      await tester.pump();
      await tester.pump();
      expect(opener.hasPrimaryFocus, isTrue);
    });

    testWidgets('unmounted first target is skipped', (tester) async {
      final missing = FocusNode(debugLabel: 'missing');
      final present = FocusNode(debugLabel: 'present');
      addTearDown(() {
        missing.dispose();
        present.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TvFocusTrap(
              targets: [missing, present],
              child: Focus(focusNode: present, child: const Text('present')),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(present.hasPrimaryFocus, isTrue);
    });
  });
}
