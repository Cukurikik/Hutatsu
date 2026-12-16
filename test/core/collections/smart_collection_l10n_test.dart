import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _smartKeys = [
  'smartCollections',
  'newSmartCollection',
  'editSmartCollection',
  'smartCollectionNameHint',
  'smartLocalOnlyNote',
  'smartMatchAll',
  'smartMatchAny',
  'smartAddRule',
  'smartNoRules',
  'smartRuleGenre',
  'smartRuleWatchStatus',
  'smartRulePublicationStatus',
  'smartRuleCatalogueScore',
  'smartRuleUserScore',
  'smartRuleYear',
  'smartRuleSource',
  'smartRuleSavedFrom',
  'smartRuleMediaType',
  'smartRuleUnwatched',
  'smartRuleStaleDays',
  'smartStaleSummary',
  'smartGenreAnyNote',
  'smartYearUnknownNote',
  'smartPreviewTitle',
  'smartPreviewMatched',
  'smartPreviewUnknown',
  'smartPreviewGated',
  'smartPreviewEmpty',
  'smartPreviewAllUnknown',
  'smartDeleteCollection',
  'smartDeleteConfirm',
  'smartSaveFailed',
  'smartRuleLimit',
  'smartMin',
  'smartMax',
  'smartDays',
  'smartInvalidRange',
  'smartPickValues',
  'smartCustomValueHint',
  'smartRemoveRule',
  'smartMoreTitles',
  'smartPubOngoing',
  'smartPubCompleted',
  'smartPubHiatus',
  'smartPubCancelled',
  'smartPubUnknown',
  'smartTypeManga',
  'smartTypeNovel',
  'smartUnreadableNote',
  'smartCorruptNote',
  'smartOrderTruncated',
];

Set<String> _placeholders(String value) =>
    RegExp(r'\{(\w+)\}').allMatches(value).map((m) => m.group(1)!).toSet();

void main() {
  test('smart collection strings exist in exactly 12 ARB files', () {
    final files = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => RegExp(r'app_[^.]+\.arb$').hasMatch(f.path))
        .toList();
    expect(files, hasLength(12));
    Map<String, dynamic> read(File f) =>
        jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    final en = read(File('lib/l10n/app_en.arb'));
    for (final file in files) {
      final arb = read(file);
      for (final key in _smartKeys) {
        final value = arb[key];
        expect(value, isA<String>(), reason: '${file.path} missing $key');
        expect((value as String).isNotEmpty, isTrue, reason: key);
        expect(
          _placeholders(value),
          _placeholders(en[key] as String),
          reason: '${file.path} $key placeholders',
        );
      }
    }
  });

  test('version code rose above the ronde 69 baseline', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*[\d.]+\+(\d+)', multiLine: true)
        .firstMatch(pubspec);
    expect(match, isNotNull);
    expect(int.parse(match!.group(1)!), greaterThan(23703));
  });
}
