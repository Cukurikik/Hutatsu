import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/player_controls_config.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// Arrangeable player-control labels: every control in kPlayerControls
/// and every slot must resolve in all 12 app languages, so the
/// arrange-controls screen never leaks the English data labels.
const _newKeys = [
  'aspectRatio',
  'portrait',
  'controlSlotTop',
  'controlSlotLeft',
  'controlSlotRight',
  'controlSlotHidden',
];

void main() {
  test('new control-label keys exist in exactly 12 ARB files', () {
    final files = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => RegExp(r'app_[^.]+\.arb$').hasMatch(f.path))
        .toList();
    expect(files, hasLength(12));
    for (final file in files) {
      final arb =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final key in _newKeys) {
        final value = arb[key];
        expect(value, isA<String>(), reason: '${file.path} missing $key');
        expect((value as String).trim().isNotEmpty, isTrue,
            reason: '${file.path} $key empty');
      }
    }
  });

  test('every control and slot label is non-empty in every locale', () {
    expect(AppLocalizations.supportedLocales, hasLength(12));
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      for (final c in kPlayerControls) {
        expect(c.localizedLabel(l10n).trim(), isNotEmpty,
            reason: '$locale ${c.id}');
      }
      for (final s in ControlSlot.values) {
        expect(s.localizedLabel(l10n).trim(), isNotEmpty,
            reason: '$locale $s');
      }
    }
  });

  test('Japanese labels are not the English data labels', () {
    final ja = lookupAppLocalizations(const Locale('ja'));
    for (final c in kPlayerControls) {
      // Anime4K is a proper noun and may keep its name.
      if (c.id.value == 'enhance') continue;
      expect(c.localizedLabel(ja), isNot(c.label), reason: '${c.id}');
    }
    for (final s in ControlSlot.values) {
      expect(s.localizedLabel(ja), isNot(s.label), reason: '$s');
    }
    final ar = lookupAppLocalizations(const Locale('ar'));
    expect(ControlSlot.hidden.localizedLabel(ar), isNot('Hidden'));
    expect(controlById(kPlayerControls.first.id)!
        .localizedLabel(ar), isNot('Speed'));
  });

  test('English labels keep the shipped wording', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final byId = {for (final c in kPlayerControls) c.id.value: c};
    expect(byId['fit']!.localizedLabel(en), 'Aspect ratio');
    expect(byId['rotate']!.localizedLabel(en), 'Portrait');
    expect(ControlSlot.top.localizedLabel(en), 'Top bar');
    expect(ControlSlot.left.localizedLabel(en), 'Left side');
    expect(ControlSlot.right.localizedLabel(en), 'Right side');
    expect(ControlSlot.hidden.localizedLabel(en), 'Hidden');
  });
}
