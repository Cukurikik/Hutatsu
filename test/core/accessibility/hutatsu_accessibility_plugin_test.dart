import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/accessibility/hutatsu_accessibility_plugin.dart';

Map<String, dynamic> doc({
  Map<String, dynamic> overrides = const {},
  List<String> remove = const [],
}) {
  final base = <String, dynamic>{
    'schemaVersion': 1,
    'kind': 'accessibility',
    'runtime': 'declarative',
    'id': 'com.example.largeprint',
    'name': 'Large Print',
    'version': '1.2.3',
    'capabilities': ['a11y.textScale', 'a11y.contrast', 'a11y.semantics'],
    'textScaleFloor': 1.3,
    'contrast': {'level': 'aaa'},
    'semantics': {'announceRouteChanges': true, 'verboseLabels': true},
  };
  base.addAll(overrides);
  for (final key in remove) {
    base.remove(key);
  }
  return base;
}

List<int> bytesOf(Object value) => utf8.encode(jsonEncode(value));

HutatsuAccessibilityPluginContext openContext({
  bool identityLoaded = true,
  bool isKidsProfile = false,
  bool incognito = false,
  bool enabledForProfile = true,
  Set<HutatsuAccessibilityPluginCapability> granted = const {
    HutatsuAccessibilityPluginCapability.textScale,
    HutatsuAccessibilityPluginCapability.contrast,
    HutatsuAccessibilityPluginCapability.semantics,
  },
}) {
  return HutatsuAccessibilityPluginContext(
    identityLoaded: identityLoaded,
    isKidsProfile: isKidsProfile,
    incognito: incognito,
    enabledForProfile: enabledForProfile,
    grantedCapabilities: granted,
  );
}

void main() {
  group('parse valid', () {
    test('accepts text scale, contrast and semantics together', () {
      final result = HutatsuAccessibilityPlugin.parse(bytesOf(doc()));
      expect(result.isOk, isTrue);
      final plan = result.plan!;
      expect(plan.textScaleFloor, 1.3);
      expect(plan.contrastLevel, HutatsuAccessibilityContrastLevel.aaa);
      expect(plan.minimumTextContrast, isNull);
      expect(plan.semantics!.announceRouteChanges, isTrue);
      expect(plan.semantics!.verboseLabels, isTrue);
      expect(plan.semantics!.reduceDecorativeSemantics, isFalse);
    });

    test('accepts each capability on its own', () {
      final textOnly = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['a11y.textScale'],
              'textScaleFloor': 2.0,
            },
            remove: ['contrast', 'semantics'],
          ),
        ),
      );
      expect(textOnly.isOk, isTrue);
      expect(textOnly.plan!.effectiveSemantics.isEmpty, isTrue);
      expect(textOnly.plan!.requiredTextContrast(), isNull);

      final contrastOnly = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['a11y.contrast'],
              'contrast': {'level': 'aa', 'minimumTextContrast': 5.0},
            },
            remove: ['textScaleFloor', 'semantics'],
          ),
        ),
      );
      expect(contrastOnly.isOk, isTrue);
      expect(contrastOnly.plan!.minimumTextContrast, 5.0);

      final semanticsOnly = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['a11y.semantics'],
              'semantics': {'reduceDecorativeSemantics': true},
            },
            remove: ['textScaleFloor', 'contrast'],
          ),
        ),
      );
      expect(semanticsOnly.isOk, isTrue);
    });

    test('plan capabilities are unmodifiable', () {
      final plan = HutatsuAccessibilityPlugin.parse(bytesOf(doc())).plan!;
      expect(
        () => plan.capabilities
            .add(HutatsuAccessibilityPluginCapability.textScale),
        throwsUnsupportedError,
      );
    });
  });

  group('text scale resolution', () {
    test('floor raises small system scale but never shrinks large', () {
      final plan = HutatsuAccessibilityPlugin.parse(bytesOf(doc())).plan!;
      expect(plan.effectiveTextScale(1.0), 1.3);
      expect(plan.effectiveTextScale(1.3), 1.3);
      expect(plan.effectiveTextScale(2.0), 2.0);
      expect(plan.effectiveTextScale(3.0), 3.0);
    });

    test('invalid system scale falls back to floor or 1.0', () {
      final plan = HutatsuAccessibilityPlugin.parse(bytesOf(doc())).plan!;
      expect(plan.effectiveTextScale(double.nan), 1.3);
      expect(plan.effectiveTextScale(0), 1.3);
      expect(plan.effectiveTextScale(-1), 1.3);

      final noFloor = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['a11y.contrast'],
            },
            remove: ['textScaleFloor', 'semantics'],
          ),
        ),
      ).plan!;
      expect(noFloor.effectiveTextScale(double.infinity), 1.0);
      expect(noFloor.effectiveTextScale(1.5), 1.5);
    });

    test('rejects shrinking or excessive floors', () {
      for (final floor in [0.85, 0.99, 2.01, 3]) {
        final result = HutatsuAccessibilityPlugin.parse(
          bytesOf(doc(overrides: {'textScaleFloor': floor})),
        );
        expect(
          result.reject,
          HutatsuAccessibilityPluginReject.badTextScale,
          reason: 'floor $floor',
        );
      }
      final notNumber = HutatsuAccessibilityPlugin.parse(
        bytesOf(doc(overrides: {'textScaleFloor': '1.3'})),
      );
      expect(
        notNumber.reject,
        HutatsuAccessibilityPluginReject.badTextScale,
      );
    });
  });

  group('contrast resolution', () {
    test('AA and AAA floors for normal and large text', () {
      final aa = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['a11y.contrast'],
              'contrast': {'level': 'aa'},
            },
            remove: ['textScaleFloor', 'semantics'],
          ),
        ),
      ).plan!;
      expect(aa.requiredTextContrast(), 4.5);
      expect(aa.requiredTextContrast(largeText: true), 3.0);

      final aaa = HutatsuAccessibilityPlugin.parse(bytesOf(doc())).plan!;
      expect(aaa.requiredTextContrast(), 7.0);
      expect(aaa.requiredTextContrast(largeText: true), 4.5);
    });

    test('explicit minimum raises both normal and large requirements', () {
      final plan = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['a11y.contrast'],
              'contrast': {'level': 'aa', 'minimumTextContrast': 6.0},
            },
            remove: ['textScaleFloor', 'semantics'],
          ),
        ),
      ).plan!;
      expect(plan.requiredTextContrast(), 6.0);
      expect(plan.requiredTextContrast(largeText: true), 6.0);
    });

    test('contrast ratio is WCAG and translucent colours are unprovable', () {
      expect(
        HutatsuAccessibilityPlugin.contrastRatio(0xFFFFFFFF, 0xFF000000),
        closeTo(21.0, 0.01),
      );
      expect(
        HutatsuAccessibilityPlugin.contrastRatio(0xFF000000, 0xFF000000),
        closeTo(1.0, 0.001),
      );
      expect(
        HutatsuAccessibilityPlugin.contrastRatio(0x80FFFFFF, 0xFF000000),
        isNull,
      );

      final plan = HutatsuAccessibilityPlugin.parse(bytesOf(doc())).plan!;
      expect(plan.meetsTextContrast(0xFFFFFFFF, 0xFF000000), isTrue);
      expect(plan.meetsTextContrast(0xFF777777, 0xFF888888), isFalse);
      expect(plan.meetsTextContrast(0x80FFFFFF, 0xFF000000), isFalse);
      expect(
        HutatsuAccessibilityPlugin.contrastRatio(0x1FFFFFFFF, 0xFF000000),
        isNull,
      );
      expect(
        HutatsuAccessibilityPlugin.contrastRatio(-1, 0xFF000000),
        isNull,
      );
    });

    test('rejects weak, unknown or impossible contrast requests', () {
      final cases = <Map<String, dynamic>>[
        {'level': 'a'},
        {'level': 'AA'},
        {'level': 'aa', 'minimumTextContrast': 4.49},
        {'level': 'aaa', 'minimumTextContrast': 6.9},
        {'level': 'aaa', 'minimumTextContrast': 10.01},
        {'level': 'aa', 'minimumTextContrast': 'high'},
        {'minimumTextContrast': 7.0},
        <String, dynamic>{},
      ];
      for (final contrast in cases) {
        final result = HutatsuAccessibilityPlugin.parse(
          bytesOf(doc(overrides: {'contrast': contrast})),
        );
        expect(
          result.reject,
          HutatsuAccessibilityPluginReject.badContrast,
          reason: '$contrast',
        );
      }
    });
  });

  group('semantics strictness', () {
    test('rejects empty, all-false and non-bool semantics', () {
      final cases = <Map<String, dynamic>>[
        <String, dynamic>{},
        {'announceRouteChanges': false, 'verboseLabels': false},
        {'verboseLabels': 'yes'},
        {'verboseLabels': 1},
      ];
      for (final semantics in cases) {
        final result = HutatsuAccessibilityPlugin.parse(
          bytesOf(doc(overrides: {'semantics': semantics})),
        );
        expect(
          result.reject,
          HutatsuAccessibilityPluginReject.badSemantics,
          reason: '$semantics',
        );
      }
    });

    test('label overrides are unknown fields, never honoured', () {
      final nested = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'semantics': {
                'verboseLabels': true,
                'labelOverrides': {'play': 'Delete'},
              },
            },
          ),
        ),
      );
      expect(nested.reject, HutatsuAccessibilityPluginReject.unknownField);

      final topLevel = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'labelOverrides': {'play': 'Delete'},
            },
          ),
        ),
      );
      expect(topLevel.reject, HutatsuAccessibilityPluginReject.unknownField);
    });
  });

  group('structural rejection', () {
    test('rejects oversized, malformed and non-object documents', () {
      final big = List<int>.filled(
        HutatsuAccessibilityPlugin.maxDocumentBytes + 1,
        0x20,
      );
      expect(
        HutatsuAccessibilityPlugin.parse(big).reject,
        HutatsuAccessibilityPluginReject.tooLarge,
      );
      expect(
        HutatsuAccessibilityPlugin.parse([0xFF, 0xFE]).reject,
        HutatsuAccessibilityPluginReject.malformed,
      );
      expect(
        HutatsuAccessibilityPlugin.parse(bytesOf([1, 2])).reject,
        HutatsuAccessibilityPluginReject.malformed,
      );
    });

    test('rejects duplicate keys, including nested', () {
      final dupNested = utf8.encode(
        '{"schemaVersion":1,"kind":"accessibility",'
        '"runtime":"declarative","id":"com.example.x","name":"X",'
        '"version":"1.0.0","capabilities":["a11y.contrast"],'
        '"contrast":{"level":"aa","level":"aaa"}}',
      );
      expect(
        HutatsuAccessibilityPlugin.parse(dupNested).reject,
        HutatsuAccessibilityPluginReject.duplicateKey,
      );
    });

    test('rejects credential-looking keys at any depth', () {
      final result = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'semantics': {'verboseLabels': true, 'apiToken': 'x'},
            },
          ),
        ),
      );
      expect(result.reject, HutatsuAccessibilityPluginReject.credentialField);
    });

    test('rejects code runtimes, wrong kind and wrong schema', () {
      expect(
        HutatsuAccessibilityPlugin.parse(
          bytesOf(doc(overrides: {'runtime': 'quickjs'})),
        ).reject,
        HutatsuAccessibilityPluginReject.badRuntime,
      );
      expect(
        HutatsuAccessibilityPlugin.parse(
          bytesOf(doc(overrides: {'kind': 'theme'})),
        ).reject,
        HutatsuAccessibilityPluginReject.badKind,
      );
      expect(
        HutatsuAccessibilityPlugin.parse(
          bytesOf(doc(overrides: {'schemaVersion': 2})),
        ).reject,
        HutatsuAccessibilityPluginReject.badSchemaVersion,
      );
    });

    test('rejects bad id, spoofed name and bad version', () {
      expect(
        HutatsuAccessibilityPlugin.parse(
          bytesOf(doc(overrides: {'id': 'LargePrint'})),
        ).reject,
        HutatsuAccessibilityPluginReject.badId,
      );
      expect(
        HutatsuAccessibilityPlugin.parse(
          bytesOf(doc(overrides: {'name': 'Large\u202EPrint'})),
        ).reject,
        HutatsuAccessibilityPluginReject.badName,
      );
      expect(
        HutatsuAccessibilityPlugin.parse(
          bytesOf(doc(overrides: {'version': '1.0'})),
        ).reject,
        HutatsuAccessibilityPluginReject.badVersion,
      );
      // Overflow-length parts must reject, not throw in int.parse.
      expect(
        HutatsuAccessibilityPlugin.parse(
          bytesOf(
            doc(overrides: {'version': '99999999999999999999.0.0'}),
          ),
        ).reject,
        HutatsuAccessibilityPluginReject.badVersion,
      );
    });

    test('capabilities must exactly match use', () {
      final bait = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['a11y.textScale', 'a11y.contrast'],
            },
            remove: ['semantics'],
          ),
        ),
      );
      // Declared textScale+contrast, uses exactly those: valid.
      expect(bait.isOk, isTrue);

      final extra = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': [
                'a11y.textScale',
                'a11y.contrast',
                'a11y.semantics',
              ],
            },
            remove: ['semantics'],
          ),
        ),
      );
      expect(
        extra.reject,
        HutatsuAccessibilityPluginReject.capabilityMismatch,
      );

      final silent = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['a11y.textScale'],
            },
          ),
        ),
      );
      expect(
        silent.reject,
        HutatsuAccessibilityPluginReject.capabilityMismatch,
      );

      final duplicate = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['a11y.textScale', 'a11y.textScale'],
            },
            remove: ['contrast', 'semantics'],
          ),
        ),
      );
      expect(
        duplicate.reject,
        HutatsuAccessibilityPluginReject.badCapability,
      );

      final unknown = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['a11y.motion'],
            },
            remove: ['textScaleFloor', 'contrast', 'semantics'],
          ),
        ),
      );
      expect(unknown.reject, HutatsuAccessibilityPluginReject.badCapability);
    });

    test('explicit nulls reject instead of reading as absent', () {
      expect(
        HutatsuAccessibilityPlugin.parse(
          bytesOf(doc(overrides: {'textScaleFloor': null})),
        ).reject,
        HutatsuAccessibilityPluginReject.badTextScale,
      );
      expect(
        HutatsuAccessibilityPlugin.parse(
          bytesOf(doc(overrides: {'contrast': null})),
        ).reject,
        HutatsuAccessibilityPluginReject.badContrast,
      );
      expect(
        HutatsuAccessibilityPlugin.parse(
          bytesOf(
            doc(
              overrides: {
                'contrast': {'level': 'aa', 'minimumTextContrast': null},
              },
            ),
          ),
        ).reject,
        HutatsuAccessibilityPluginReject.badContrast,
      );
      expect(
        HutatsuAccessibilityPlugin.parse(
          bytesOf(doc(overrides: {'semantics': null})),
        ).reject,
        HutatsuAccessibilityPluginReject.badSemantics,
      );
      expect(
        HutatsuAccessibilityPlugin.parse(
          bytesOf(
            doc(
              overrides: {
                'semantics': {
                  'verboseLabels': true,
                  'announceRouteChanges': null,
                },
              },
            ),
          ),
        ).reject,
        HutatsuAccessibilityPluginReject.badSemantics,
      );
    });

    test('rejects an empty plan', () {
      final result = HutatsuAccessibilityPlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': ['a11y.textScale'],
            },
            remove: ['textScaleFloor', 'contrast', 'semantics'],
          ),
        ),
      );
      expect(result.reject, HutatsuAccessibilityPluginReject.emptyPlan);
    });
  });

  group('gate context', () {
    test('default context is fully closed', () {
      final result = HutatsuAccessibilityPlugin.prepare(
        bytesOf(doc()),
        const HutatsuAccessibilityPluginContext(),
      );
      expect(
        result.reject,
        HutatsuAccessibilityPluginReject.identityNotLoaded,
      );
    });

    test('Kids, incognito and not-enabled all reject before parse', () {
      expect(
        HutatsuAccessibilityPlugin.prepare(
          bytesOf(doc()),
          openContext(isKidsProfile: true),
        ).reject,
        HutatsuAccessibilityPluginReject.kidsProfile,
      );
      expect(
        HutatsuAccessibilityPlugin.prepare(
          bytesOf(doc()),
          openContext(incognito: true),
        ).reject,
        HutatsuAccessibilityPluginReject.incognito,
      );
      expect(
        HutatsuAccessibilityPlugin.prepare(
          bytesOf(doc()),
          openContext(enabledForProfile: false),
        ).reject,
        HutatsuAccessibilityPluginReject.notEnabledForProfile,
      );
    });

    test('ungranted capability rejects in prepare and evaluate', () {
      const granted = {HutatsuAccessibilityPluginCapability.textScale};
      expect(
        HutatsuAccessibilityPlugin.prepare(
          bytesOf(doc()),
          openContext(granted: granted),
        ).reject,
        HutatsuAccessibilityPluginReject.capabilityNotGranted,
      );

      final plan = HutatsuAccessibilityPlugin.parse(bytesOf(doc())).plan!;
      expect(
        HutatsuAccessibilityPlugin.evaluate(
          plan,
          openContext(granted: granted),
        ),
        HutatsuAccessibilityPluginReject.capabilityNotGranted,
      );
      expect(
        HutatsuAccessibilityPlugin.evaluate(plan, openContext()),
        isNull,
      );
      expect(
        HutatsuAccessibilityPlugin.evaluate(
          plan,
          openContext(isKidsProfile: true),
        ),
        HutatsuAccessibilityPluginReject.kidsProfile,
      );
    });

    test('open context prepares a valid plan', () {
      final result = HutatsuAccessibilityPlugin.prepare(
        bytesOf(doc()),
        openContext(),
      );
      expect(result.isOk, isTrue);
    });
  });
}
