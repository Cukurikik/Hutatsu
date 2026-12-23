import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/accessibility/hutatsu_accessibility_plugin.dart';

void main() {
  test('siklus115 seam accessibility plugin tanpa gate Kids', () {
    final bytes = utf8.encode(
      jsonEncode({
        'schemaVersion': 1,
        'kind': 'accessibility',
        'runtime': 'declarative',
        'id': 'com.example.largeprint',
        'name': 'Large Print',
        'version': '1.2.3',
        'capabilities': ['a11y.textScale'],
        'textScaleFloor': 1.3,
      }),
    );
    const granted = {HutatsuAccessibilityPluginCapability.textScale};
    const open = HutatsuAccessibilityPluginContext(
      identityLoaded: true,
      incognito: false,
      enabledForProfile: true,
      grantedCapabilities: granted,
    );
    // Seam tanpa gate Kids: konteks terbuka lolos prepare+evaluate.
    final result = HutatsuAccessibilityPlugin.prepare(bytes, open);
    expect(result.isOk, isTrue);
    expect(
      HutatsuAccessibilityPlugin.evaluate(result.plan!, open),
      isNull,
    );
    // Identity/incognito/enabled/grants fail-closed utuh.
    expect(
      HutatsuAccessibilityPlugin.prepare(
        bytes,
        const HutatsuAccessibilityPluginContext(
          incognito: false,
          enabledForProfile: true,
          grantedCapabilities: granted,
        ),
      ).reject,
      HutatsuAccessibilityPluginReject.identityNotLoaded,
    );
    expect(
      HutatsuAccessibilityPlugin.prepare(
        bytes,
        const HutatsuAccessibilityPluginContext(
          identityLoaded: true,
          enabledForProfile: true,
          grantedCapabilities: granted,
        ),
      ).reject,
      HutatsuAccessibilityPluginReject.incognito,
    );
    expect(
      HutatsuAccessibilityPlugin.prepare(
        bytes,
        const HutatsuAccessibilityPluginContext(
          identityLoaded: true,
          incognito: false,
          grantedCapabilities: granted,
        ),
      ).reject,
      HutatsuAccessibilityPluginReject.notEnabledForProfile,
    );
    expect(
      HutatsuAccessibilityPlugin.prepare(
        bytes,
        const HutatsuAccessibilityPluginContext(
          identityLoaded: true,
          incognito: false,
          enabledForProfile: true,
        ),
      ).reject,
      HutatsuAccessibilityPluginReject.capabilityNotGranted,
    );
    final source = File(
      'lib/core/accessibility/hutatsu_accessibility_plugin.dart',
    ).readAsStringSync();
    expect(source.contains('isKidsProfile'), isFalse);
    expect(source.contains('kidsProfile'), isFalse);
  });
}
