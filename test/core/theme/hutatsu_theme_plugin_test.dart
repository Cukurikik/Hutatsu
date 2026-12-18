import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/theme/hutatsu_theme_plugin.dart';

Map<String, dynamic> doc({
  Map<String, dynamic> overrides = const {},
  List<String> remove = const [],
}) {
  final base = <String, dynamic>{
    'schemaVersion': 1,
    'kind': 'theme',
    'runtime': 'declarative',
    'id': 'com.example.midnight',
    'name': 'Midnight',
    'version': '1.2.3',
    'capabilities': ['theme.accent', 'theme.background'],
    'colors': {'accent': '#4D8DFF', 'background': '#0B0B0F'},
  };
  base.addAll(overrides);
  for (final key in remove) {
    base.remove(key);
  }
  return base;
}

List<int> bytesOf(Object value) => utf8.encode(jsonEncode(value));

HutatsuThemePluginContext openContext({
  Set<HutatsuThemePluginCapability> granted = const {
    HutatsuThemePluginCapability.accent,
    HutatsuThemePluginCapability.background,
    HutatsuThemePluginCapability.surface,
    HutatsuThemePluginCapability.textScale,
    HutatsuThemePluginCapability.cornerRadius,
  },
}) {
  return HutatsuThemePluginContext(
    identityLoaded: true,
    isKidsProfile: false,
    incognito: false,
    enabledForProfile: true,
    grantedCapabilities: granted,
  );
}

void main() {
  group('parse valid', () {
    test('accepts a minimal accent+background theme', () {
      final result = HutatsuThemePlugin.parse(bytesOf(doc()));
      expect(result.isOk, isTrue);
      expect(result.plan!.accentArgb, 0xFF4D8DFF);
      expect(result.plan!.backgroundArgb, 0xFF0B0B0F);
      expect(result.plan!.surfaceArgb, isNull);
    });

    test('accepts surface, textScale and cornerRadius within bounds', () {
      final result = HutatsuThemePlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'capabilities': [
                'theme.surface',
                'theme.textScale',
                'theme.cornerRadius',
              ],
              'colors': {'surface': '#16161C', 'surface2': '#20212A'},
              'textScale': 1.3,
              'cornerRadius': 32,
            },
          ),
        ),
      );
      expect(result.isOk, isTrue);
      expect(result.plan!.textScale, 1.3);
      expect(result.plan!.cornerRadius, 32);
    });

    test('plan capabilities are unmodifiable', () {
      final plan = HutatsuThemePlugin.parse(bytesOf(doc())).plan!;
      expect(
        () => plan.capabilities.add(HutatsuThemePluginCapability.surface),
        throwsUnsupportedError,
      );
    });
  });

  group('structural rejection', () {
    test('rejects oversized documents', () {
      final big = List<int>.filled(
        HutatsuThemePlugin.maxDocumentBytes + 1,
        0x20,
      );
      expect(
        HutatsuThemePlugin.parse(big).reject,
        HutatsuThemePluginReject.tooLarge,
      );
    });

    test('rejects invalid UTF-8 and non-object JSON', () {
      expect(
        HutatsuThemePlugin.parse([0xFF, 0xFE]).reject,
        HutatsuThemePluginReject.malformed,
      );
      expect(
        HutatsuThemePlugin.parse(bytesOf([1, 2])).reject,
        HutatsuThemePluginReject.malformed,
      );
    });

    test('rejects duplicate keys, including nested', () {
      final dupTop = utf8.encode(
        '{"schemaVersion":1,"schemaVersion":1,"kind":"theme",'
        '"runtime":"declarative","id":"com.example.x","name":"X",'
        '"version":"1.0.0","capabilities":["theme.accent"],'
        '"colors":{"accent":"#4D8DFF"}}',
      );
      expect(
        HutatsuThemePlugin.parse(dupTop).reject,
        HutatsuThemePluginReject.duplicateKey,
      );
      final dupNested = utf8.encode(
        '{"schemaVersion":1,"kind":"theme","runtime":"declarative",'
        '"id":"com.example.x","name":"X","version":"1.0.0",'
        '"capabilities":["theme.accent"],'
        '"colors":{"accent":"#4D8DFF","accent":"#FF2D55"}}',
      );
      expect(
        HutatsuThemePlugin.parse(dupNested).reject,
        HutatsuThemePluginReject.duplicateKey,
      );
    });


    test('rejects duplicate keys hidden behind unicode escapes', () {
      final dup = utf8.encode(
        '{"schemaVersion":1,"kind":"theme","runtime":"declarative",'
        '"id":"com.example.x","name":"X","version":"1.0.0",'
        '"capabilities":["theme.accent"],'
        '"colors":{"accent":"#4D8DFF","\\u0061ccent":"#FF2D55"}}',
      );
      expect(
        HutatsuThemePlugin.parse(dup).reject,
        HutatsuThemePluginReject.duplicateKey,
      );
    });

    test('rejects absurd nesting depth instead of crashing', () {
      final deep = utf8.encode('[' * 5000 + ']' * 5000);
      expect(
        HutatsuThemePlugin.parse(deep).reject,
        HutatsuThemePluginReject.malformed,
      );
    });

    test('rejects credential fields anywhere', () {
      for (final key in ['apiKey', 'access_token', 'password', 'auth']) {
        final result = HutatsuThemePlugin.parse(
          bytesOf(doc(overrides: {key: 'x'})),
        );
        expect(
          result.reject,
          HutatsuThemePluginReject.credentialField,
          reason: key,
        );
      }
      final nested = HutatsuThemePlugin.parse(
        bytesOf(
          doc(
            overrides: {
              'colors': {'accent': '#4D8DFF', 'secret': '#000000'},
            },
          ),
        ),
      );
      expect(nested.reject, HutatsuThemePluginReject.credentialField);
    });

    test('rejects unknown fields top-level and in colors', () {
      expect(
        HutatsuThemePlugin.parse(bytesOf(doc(overrides: {'homepage': 'x'})))
            .reject,
        HutatsuThemePluginReject.unknownField,
      );
      expect(
        HutatsuThemePlugin.parse(
          bytesOf(
            doc(
              overrides: {
                'colors': {'accent': '#4D8DFF', 'glow': '#FFFFFF'},
              },
            ),
          ),
        ).reject,
        HutatsuThemePluginReject.unknownField,
      );
    });

    test('rejects code runtimes and wrong kind/schema', () {
      for (final runtime in ['dart', 'js', 'native', 'Declarative']) {
        expect(
          HutatsuThemePlugin.parse(bytesOf(doc(overrides: {'runtime': runtime})))
              .reject,
          HutatsuThemePluginReject.badRuntime,
          reason: runtime,
        );
      }
      expect(
        HutatsuThemePlugin.parse(bytesOf(doc(overrides: {'kind': 'player'})))
            .reject,
        HutatsuThemePluginReject.badKind,
      );
      for (final schema in [0, 2, '1', 1.0]) {
        expect(
          HutatsuThemePlugin.parse(
            bytesOf(doc(overrides: {'schemaVersion': schema})),
          ).reject,
          HutatsuThemePluginReject.badSchemaVersion,
          reason: '$schema',
        );
      }
    });

    test('rejects bad id, spoofy name and bad version', () {
      for (final id in ['Midnight', 'com.example', 'com..x', '-com.example.x']) {
        expect(
          HutatsuThemePlugin.parse(bytesOf(doc(overrides: {'id': id}))).reject,
          HutatsuThemePluginReject.badId,
          reason: id,
        );
      }
      for (final name in ['', ' Midnight', 'Mid\u202Enight', 'a' * 65]) {
        expect(
          HutatsuThemePlugin.parse(bytesOf(doc(overrides: {'name': name})))
              .reject,
          HutatsuThemePluginReject.badName,
        );
      }
      for (final version in ['1.2', 'v1.2.3', '1.2.10000']) {
        expect(
          HutatsuThemePlugin.parse(bytesOf(doc(overrides: {'version': version})))
              .reject,
          HutatsuThemePluginReject.badVersion,
          reason: version,
        );
      }
    });

    test('rejects unknown, duplicate or empty capabilities', () {
      for (final caps in [
        <String>[],
        ['theme.accent', 'theme.accent'],
        ['theme.network'],
        ['accent'],
      ]) {
        expect(
          HutatsuThemePlugin.parse(
            bytesOf(doc(overrides: {'capabilities': caps})),
          ).reject,
          HutatsuThemePluginReject.badCapability,
          reason: '$caps',
        );
      }
    });

    test('capabilities must exactly match document use', () {
      // Declares more than it uses (consent bait).
      expect(
        HutatsuThemePlugin.parse(
          bytesOf(
            doc(
              overrides: {
                'capabilities': ['theme.accent', 'theme.background', 'theme.surface'],
              },
            ),
          ),
        ).reject,
        HutatsuThemePluginReject.capabilityMismatch,
      );
      // Uses more than it declares.
      expect(
        HutatsuThemePlugin.parse(
          bytesOf(doc(overrides: {'capabilities': ['theme.accent']})),
        ).reject,
        HutatsuThemePluginReject.capabilityMismatch,
      );
    });

    test('rejects empty theme', () {
      expect(
        HutatsuThemePlugin.parse(
          bytesOf(
            doc(
              overrides: {'capabilities': ['theme.accent']},
              remove: ['colors'],
            ),
          ),
        ).reject,
        HutatsuThemePluginReject.emptyTheme,
      );
    });
  });

  group('colour and size validation', () {
    test('rejects alpha, short, named and non-string colours', () {
      for (final color in ['#804D8DFF', '#FFF', 'blue', '4D8DFF', 0x4D8DFF]) {
        expect(
          HutatsuThemePlugin.parse(
            bytesOf(
              doc(
                overrides: {
                  'capabilities': ['theme.accent'],
                  'colors': {'accent': color},
                },
              ),
            ),
          ).reject,
          HutatsuThemePluginReject.badColor,
          reason: '$color',
        );
      }
    });

    test('rejects light background that breaks white text contrast', () {
      expect(
        HutatsuThemePlugin.parse(
          bytesOf(
            doc(
              overrides: {
                'capabilities': ['theme.background'],
                'colors': {'background': '#F5F5F5'},
              },
            ),
          ),
        ).reject,
        HutatsuThemePluginReject.lowContrast,
      );
    });

    test('rejects mid-grey surface failing secondary text 4.5:1', () {
      expect(
        HutatsuThemePlugin.parse(
          bytesOf(
            doc(
              overrides: {
                'capabilities': ['theme.surface'],
                'colors': {'surface': '#5A5A5A', 'surface2': '#6A6A6A'},
              },
            ),
          ),
        ).reject,
        HutatsuThemePluginReject.lowContrast,
      );
    });

    test('rejects inverted surface order and invisible accent', () {
      expect(
        HutatsuThemePlugin.parse(
          bytesOf(
            doc(
              overrides: {
                'capabilities': ['theme.surface'],
                'colors': {'surface': '#20212A', 'surface2': '#16161C'},
              },
            ),
          ),
        ).reject,
        HutatsuThemePluginReject.lowContrast,
      );
      expect(
        HutatsuThemePlugin.parse(
          bytesOf(
            doc(
              overrides: {
                'capabilities': ['theme.accent'],
                'colors': {'accent': '#14141A'},
              },
            ),
          ),
        ).reject,
        HutatsuThemePluginReject.lowContrast,
      );
    });

    test('rejects out-of-range and non-numeric sizes', () {
      for (final scale in [0.84, 1.31, '1.1', true]) {
        expect(
          HutatsuThemePlugin.parse(
            bytesOf(
              doc(
                overrides: {
                  'capabilities': ['theme.textScale'],
                  'textScale': scale,
                },
                remove: ['colors'],
              ),
            ),
          ).reject,
          HutatsuThemePluginReject.badSize,
          reason: '$scale',
        );
      }
      for (final radius in [-1, 33, '12']) {
        expect(
          HutatsuThemePlugin.parse(
            bytesOf(
              doc(
                overrides: {
                  'capabilities': ['theme.cornerRadius'],
                  'cornerRadius': radius,
                },
                remove: ['colors'],
              ),
            ),
          ).reject,
          HutatsuThemePluginReject.badSize,
          reason: '$radius',
        );
      }
    });
  });

  group('fail-closed gate', () {
    test('default context rejects everything', () {
      final result = HutatsuThemePlugin.prepare(
        bytesOf(doc()),
        const HutatsuThemePluginContext(),
      );
      expect(result.reject, HutatsuThemePluginReject.identityNotLoaded);
    });

    test('Kids and incognito reject even a valid theme', () {
      final kids = HutatsuThemePlugin.prepare(
        bytesOf(doc()),
        HutatsuThemePluginContext(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: false,
          enabledForProfile: true,
          grantedCapabilities: openContext().grantedCapabilities,
        ),
      );
      expect(kids.reject, HutatsuThemePluginReject.kidsProfile);

      final incognito = HutatsuThemePlugin.prepare(
        bytesOf(doc()),
        HutatsuThemePluginContext(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: true,
          enabledForProfile: true,
          grantedCapabilities: openContext().grantedCapabilities,
        ),
      );
      expect(incognito.reject, HutatsuThemePluginReject.incognito);
    });

    test('not enabled for profile rejects', () {
      final result = HutatsuThemePlugin.prepare(
        bytesOf(doc()),
        HutatsuThemePluginContext(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: false,
          enabledForProfile: false,
          grantedCapabilities: openContext().grantedCapabilities,
        ),
      );
      expect(result.reject, HutatsuThemePluginReject.notEnabledForProfile);
    });

    test('ungranted capability rejects; full grant passes', () {
      final partial = HutatsuThemePlugin.prepare(
        bytesOf(doc()),
        openContext(
          granted: const {HutatsuThemePluginCapability.accent},
        ),
      );
      expect(partial.reject, HutatsuThemePluginReject.capabilityNotGranted);

      final full = HutatsuThemePlugin.prepare(bytesOf(doc()), openContext());
      expect(full.isOk, isTrue);
    });

    test('evaluate re-checks after a profile switch to Kids', () {
      final plan = HutatsuThemePlugin.prepare(bytesOf(doc()), openContext())
          .plan!;
      expect(HutatsuThemePlugin.evaluate(plan, openContext()), isNull);
      expect(
        HutatsuThemePlugin.evaluate(
          plan,
          HutatsuThemePluginContext(
            identityLoaded: true,
            isKidsProfile: true,
            incognito: false,
            enabledForProfile: true,
            grantedCapabilities: openContext().grantedCapabilities,
          ),
        ),
        HutatsuThemePluginReject.kidsProfile,
      );
    });
  });
}
