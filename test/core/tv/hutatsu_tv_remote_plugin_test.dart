import 'dart:convert';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tv/hutatsu_tv_remote_plugin.dart';

Map<String, dynamic> doc({
  Map<String, dynamic> overrides = const {},
  List<String> remove = const [],
}) {
  final base = <String, dynamic>{
    'schemaVersion': 1,
    'kind': 'tvRemote',
    'runtime': 'declarative',
    'id': 'com.example.remotemap',
    'name': 'Remote Map',
    'version': '1.0.0',
    'capabilities': ['tv.keyMap', 'tv.repeat', 'tv.focus'],
    'keyMap': [
      {'key': 'colorRed', 'action': 'toggleSubtitles'},
      {'key': 'channelUp', 'action': 'next'},
    ],
    'repeat': {'initialDelayMs': 600, 'intervalMs': 200},
    'focus': {'rememberFocus': true, 'highlightScaleFloor': 1.2},
  };
  base.addAll(overrides);
  for (final key in remove) {
    base.remove(key);
  }
  return base;
}

List<int> bytesOf(Object value) => utf8.encode(jsonEncode(value));

HutatsuTvRemotePluginContext openContext({
  bool identityLoaded = true,
  bool isKidsProfile = false,
  bool incognito = false,
  bool enabledForProfile = true,
  Set<HutatsuTvRemotePluginCapability> granted = const {
    HutatsuTvRemotePluginCapability.keyMap,
    HutatsuTvRemotePluginCapability.repeat,
    HutatsuTvRemotePluginCapability.focus,
  },
}) {
  return HutatsuTvRemotePluginContext(
    identityLoaded: identityLoaded,
    isKidsProfile: isKidsProfile,
    incognito: incognito,
    enabledForProfile: enabledForProfile,
    grantedCapabilities: granted,
  );
}

void main() {
  group('parse valid', () {
    test('accepts keyMap, repeat and focus together', () {
      final result = HutatsuTvRemotePlugin.parse(bytesOf(doc()));
      expect(result.isOk, isTrue);
      final plan = result.plan!;
      expect(
        plan.actionFor(HutatsuTvRemoteKey.colorRed),
        HutatsuTvRemoteAction.toggleSubtitles,
      );
      expect(
        plan.actionForLogicalKey(LogicalKeyboardKey.channelUp),
        HutatsuTvRemoteAction.next,
      );
      expect(plan.repeat!.initialDelayMs, 600);
      expect(plan.focus!.rememberFocus, isTrue);
      expect(plan.focus!.wrapEdges, isFalse);
    });

    test('accepts each capability on its own', () {
      final keyOnly = HutatsuTvRemotePlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['tv.keyMap'],
            },
            remove: ['repeat', 'focus'],
          ),
        ),
      );
      expect(keyOnly.isOk, isTrue);
      expect(keyOnly.plan!.repeat, isNull);
      expect(keyOnly.plan!.focus, isNull);

      final focusOnly = HutatsuTvRemotePlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['tv.focus'],
              'focus': {'wrapEdges': true},
            },
            remove: ['keyMap', 'repeat'],
          ),
        ),
      );
      expect(focusOnly.isOk, isTrue);
      expect(focusOnly.plan!.keyMap, isEmpty);
    });

    test('plan maps are immutable', () {
      final plan = HutatsuTvRemotePlugin.parse(bytesOf(doc())).plan!;
      expect(
        () => plan.keyMap[HutatsuTvRemoteKey.info] =
            HutatsuTvRemoteAction.showInfo,
        throwsUnsupportedError,
      );
      expect(
        () => plan.capabilities.add(HutatsuTvRemotePluginCapability.focus),
        throwsUnsupportedError,
      );
    });
  });

  group('core keys can never be remapped', () {
    for (final core in [
      'select',
      'enter',
      'ok',
      'goBack',
      'escape',
      'back',
      'arrowUp',
      'arrowDown',
      'arrowLeft',
      'arrowRight',
      'gameButtonA',
      'gameButtonB',
    ]) {
      test('rejects mapping core key $core', () {
        final result = HutatsuTvRemotePlugin.parse(
          bytesOf(
            doc(
              overrides: {
                'capabilities': ['tv.keyMap'],
                'keyMap': [
                  {'key': core, 'action': 'playPause'},
                ],
              },
              remove: ['repeat', 'focus'],
            ),
          ),
        );
        expect(result.reject, HutatsuTvRemotePluginReject.badKeyMap);
      });
    }

    test('core logical keys never resolve to a plugin action', () {
      final plan = HutatsuTvRemotePlugin.parse(bytesOf(doc())).plan!;
      for (final core in [
        LogicalKeyboardKey.select,
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.goBack,
        LogicalKeyboardKey.escape,
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowRight,
      ]) {
        expect(plan.actionForLogicalKey(core), isNull);
      }
    });

    test('rejects destructive or external actions', () {
      for (final action in ['exit', 'delete', 'purchase', 'openUrl', 'back']) {
        final result = HutatsuTvRemotePlugin.parse(
          bytesOf(
            doc(
              overrides: {
                'capabilities': ['tv.keyMap'],
                'keyMap': [
                  {'key': 'info', 'action': action},
                ],
              },
              remove: ['repeat', 'focus'],
            ),
          ),
        );
        expect(result.reject, HutatsuTvRemotePluginReject.badKeyMap);
      }
    });

    test('rejects duplicate key mappings and oversized maps', () {
      final duplicate = HutatsuTvRemotePlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['tv.keyMap'],
              'keyMap': [
                {'key': 'info', 'action': 'showInfo'},
                {'key': 'info', 'action': 'showGuide'},
              ],
            },
            remove: ['repeat', 'focus'],
          ),
        ),
      );
      expect(duplicate.reject, HutatsuTvRemotePluginReject.badKeyMap);

      final oversized = HutatsuTvRemotePlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['tv.keyMap'],
              'keyMap': [
                for (final key in HutatsuTvRemoteKey.values)
                  {'key': key.wireName, 'action': 'playPause'},
              ],
            },
            remove: ['repeat', 'focus'],
          ),
        ),
      );
      expect(oversized.reject, HutatsuTvRemotePluginReject.badKeyMap);
    });
  });

  group('repeat and focus only tighten', () {
    test('effective repeat never beats the user setting', () {
      final plan = HutatsuTvRemotePlugin.parse(bytesOf(doc())).plan!;
      final slowerUser = plan.effectiveRepeat(
        userInitialDelayMs: 900,
        userIntervalMs: 300,
      );
      expect(slowerUser.initialDelayMs, 900);
      expect(slowerUser.intervalMs, 300);
      final fasterUser = plan.effectiveRepeat(
        userInitialDelayMs: 100,
        userIntervalMs: 50,
      );
      expect(fasterUser.initialDelayMs, 600);
      expect(fasterUser.intervalMs, 200);
      final invalidUser = plan.effectiveRepeat(
        userInitialDelayMs: 0,
        userIntervalMs: -5,
      );
      expect(invalidUser.initialDelayMs, 600);
      expect(invalidUser.intervalMs, 200);
    });

    test('rejects out-of-range repeat timing', () {
      for (final repeat in [
        {'initialDelayMs': 100, 'intervalMs': 200},
        {'initialDelayMs': 600, 'intervalMs': 10},
        {'initialDelayMs': 600},
        {'initialDelayMs': 600.5, 'intervalMs': 200},
      ]) {
        final result = HutatsuTvRemotePlugin.parse(
          bytesOf(
            doc(
              overrides: {
                'capabilities': ['tv.repeat'],
                'repeat': repeat,
              },
              remove: ['keyMap', 'focus'],
            ),
          ),
        );
        expect(result.reject, HutatsuTvRemotePluginReject.badRepeat);
      }
    });

    test('highlight scale floor never shrinks', () {
      final plan = HutatsuTvRemotePlugin.parse(bytesOf(doc())).plan!;
      expect(plan.effectiveHighlightScale(1.4), 1.4);
      expect(plan.effectiveHighlightScale(1.0), 1.2);
      expect(plan.effectiveHighlightScale(0.5), 1.2);
      expect(plan.effectiveHighlightScale(double.nan), 1.2);

      final shrink = HutatsuTvRemotePlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['tv.focus'],
              'focus': {'highlightScaleFloor': 0.8},
            },
            remove: ['keyMap', 'repeat'],
          ),
        ),
      );
      expect(shrink.reject, HutatsuTvRemotePluginReject.badFocus);
    });

    test('rejects empty focus plan', () {
      final result = HutatsuTvRemotePlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['tv.focus'],
              'focus': {'rememberFocus': false, 'wrapEdges': false},
            },
            remove: ['keyMap', 'repeat'],
          ),
        ),
      );
      expect(result.reject, HutatsuTvRemotePluginReject.badFocus);
    });
  });

  group('strict parse', () {
    test('rejects wrong kind, runtime and schema version', () {
      expect(
        HutatsuTvRemotePlugin.parse(bytesOf(doc(overrides: {'kind': 'tv'})))
            .reject,
        HutatsuTvRemotePluginReject.badKind,
      );
      expect(
        HutatsuTvRemotePlugin.parse(
          bytesOf(doc(overrides: {'runtime': 'javascript'})),
        ).reject,
        HutatsuTvRemotePluginReject.badRuntime,
      );
      expect(
        HutatsuTvRemotePlugin.parse(
          bytesOf(doc(overrides: {'schemaVersion': 2})),
        ).reject,
        HutatsuTvRemotePluginReject.badSchemaVersion,
      );
    });

    test('rejects unknown and credential fields anywhere', () {
      expect(
        HutatsuTvRemotePlugin.parse(
          bytesOf(doc(overrides: {'url': 'https://example.invalid'})),
        ).reject,
        HutatsuTvRemotePluginReject.unknownField,
      );
      expect(
        HutatsuTvRemotePlugin.parse(
          bytesOf(
            doc(
              overrides: {
                'focus': {'rememberFocus': true, 'apiToken': 'x'},
              },
            ),
          ),
        ).reject,
        HutatsuTvRemotePluginReject.credentialField,
      );
    });

    test('rejects duplicate JSON keys', () {
      final raw = utf8.encode(
        '{"schemaVersion":1,"kind":"tvRemote","kind":"tvRemote",'
        '"runtime":"declarative","id":"com.example.remotemap",'
        '"name":"Remote Map","version":"1.0.0",'
        '"capabilities":["tv.focus"],"focus":{"wrapEdges":true}}',
      );
      expect(
        HutatsuTvRemotePlugin.parse(raw).reject,
        HutatsuTvRemotePluginReject.duplicateKey,
      );
    });

    test('rejects capability mismatch both ways', () {
      final unused = HutatsuTvRemotePlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['tv.keyMap', 'tv.repeat', 'tv.focus'],
            },
            remove: ['focus'],
          ),
        ),
      );
      expect(unused.reject, HutatsuTvRemotePluginReject.capabilityMismatch);

      final undeclared = HutatsuTvRemotePlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['tv.keyMap'],
            },
          ),
        ),
      );
      expect(
        undeclared.reject,
        HutatsuTvRemotePluginReject.capabilityMismatch,
      );
    });

    test('rejects malformed, oversized and empty documents', () {
      expect(
        HutatsuTvRemotePlugin.parse(utf8.encode('not json')).reject,
        HutatsuTvRemotePluginReject.malformed,
      );
      expect(
        HutatsuTvRemotePlugin.parse(
          List<int>.filled(HutatsuTvRemotePlugin.maxDocumentBytes + 1, 32),
        ).reject,
        HutatsuTvRemotePluginReject.tooLarge,
      );
      final empty = HutatsuTvRemotePlugin.parse(
        bytesOf(doc(remove: ['keyMap', 'repeat', 'focus'])),
      );
      expect(empty.reject, HutatsuTvRemotePluginReject.emptyPlan);
    });

    test('rejects spoofing names and bad ids', () {
      expect(
        HutatsuTvRemotePlugin.parse(
          bytesOf(doc(overrides: {'name': 'Remote\u202EMap'})),
        ).reject,
        HutatsuTvRemotePluginReject.badName,
      );
      expect(
        HutatsuTvRemotePlugin.parse(
          bytesOf(doc(overrides: {'id': 'RemoteMap'})),
        ).reject,
        HutatsuTvRemotePluginReject.badId,
      );
    });
  });

  group('gate context', () {
    test('prepare rejects closed contexts before parsing', () {
      final bytes = bytesOf(doc());
      expect(
        HutatsuTvRemotePlugin.prepare(
          bytes,
          openContext(identityLoaded: false),
        ).reject,
        HutatsuTvRemotePluginReject.identityNotLoaded,
      );
      expect(
        HutatsuTvRemotePlugin.prepare(bytes, openContext(isKidsProfile: true))
            .reject,
        HutatsuTvRemotePluginReject.kidsProfile,
      );
      expect(
        HutatsuTvRemotePlugin.prepare(bytes, openContext(incognito: true))
            .reject,
        HutatsuTvRemotePluginReject.incognito,
      );
      expect(
        HutatsuTvRemotePlugin.prepare(
          bytes,
          openContext(enabledForProfile: false),
        ).reject,
        HutatsuTvRemotePluginReject.notEnabledForProfile,
      );
      expect(
        HutatsuTvRemotePlugin.prepare(
          bytes,
          const HutatsuTvRemotePluginContext(),
        ).reject,
        HutatsuTvRemotePluginReject.identityNotLoaded,
      );
    });

    test('prepare requires every capability granted', () {
      final result = HutatsuTvRemotePlugin.prepare(
        bytesOf(doc()),
        openContext(
          granted: const {HutatsuTvRemotePluginCapability.keyMap},
        ),
      );
      expect(result.reject, HutatsuTvRemotePluginReject.capabilityNotGranted);
    });

    test('prepare accepts an open context and evaluate re-checks', () {
      final result =
          HutatsuTvRemotePlugin.prepare(bytesOf(doc()), openContext());
      expect(result.isOk, isTrue);
      expect(
        HutatsuTvRemotePlugin.evaluate(result.plan!, openContext()),
        isNull,
      );
      expect(
        HutatsuTvRemotePlugin.evaluate(
          result.plan!,
          openContext(isKidsProfile: true),
        ),
        HutatsuTvRemotePluginReject.kidsProfile,
      );
    });
  });
}
