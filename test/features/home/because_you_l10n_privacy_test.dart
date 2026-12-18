import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const keys = [
    'becauseYou',
    'becauseYouFinished',
    'becauseYouWatching',
    'becauseYouReading',
    'becauseYouWatched',
    'becauseYouRead',
    'becauseYouToggleSubtitle',
  ];
  const langs = [
    'ar', 'de', 'en', 'es', 'fr', 'id', 'it', 'ja', 'pt', 'tr', 'zh', 'zh_TW',
  ];

  test('every because-you key exists in exactly the 12 ARB files', () {
    for (final lang in langs) {
      final arb =
          jsonDecode(File('lib/l10n/app_$lang.arb').readAsStringSync())
              as Map<String, dynamic>;
      for (final key in keys) {
        expect(arb[key], isA<String>(), reason: '$lang missing $key');
        expect((arb[key] as String).isNotEmpty, isTrue);
      }
      for (final key in keys.sublist(1, 6)) {
        final value = arb[key] as String;
        expect(value, contains('{title}'), reason: '$lang $key title');
        expect(value, contains('{genres}'), reason: '$lang $key genres');
      }
    }
  });

  test('scorer and inputs import no network or analytics', () {
    for (final path in [
      'lib/features/home/cubit/because_you_scorer.dart',
      'lib/features/home/cubit/because_you_inputs.dart',
      'lib/features/home/because_you_prefs.dart',
      'lib/features/home/because_you_row.dart',
    ]) {
      final source = File(path).readAsStringSync();
      for (final banned in [
        'package:http',
        'package:dio',
        'firebase_analytics',
        'Analytics',
        'HttpClient',
        'Socket',
      ]) {
        expect(source, isNot(contains(banned)), reason: '$path $banned');
      }
    }
  });
}
