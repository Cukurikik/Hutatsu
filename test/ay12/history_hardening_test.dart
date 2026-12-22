import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/storage/profile_key_value_store.dart';
import 'package:hutatsu/core/translation/translation_settings.dart';
import 'package:hutatsu/features/settings/translation_settings_sheet.dart';

/// AY12 RB1: translation-history hardening. Clear/purge must
/// scrub the plaintext row even when the delete itself fails,
/// a hand-edited/restored row must not resurrect unbounded
/// history on read, and a failed clear in the settings sheet
/// must be visible instead of silent.
class _MemStore implements ProfileKeyValueStore {
  final Map<String, String> rows = {};
  bool deleteThrows = false;
  bool writeThrows = false;

  @override
  Future<String?> read(String key) async => rows[key];

  @override
  Future<void> write(String key, String value) async {
    if (writeThrows) throw StateError('write failed');
    rows[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (deleteThrows) throw StateError('delete failed');
    rows.remove(key);
  }
}

TranslationHistoryEntry _entry(String source, {int at = 1700000000000}) =>
    TranslationHistoryEntry(
      surface: TranslationSurface.novel,
      sourceLanguage: 'ja',
      targetLanguage: 'id',
      sourceText: source,
      translatedText: 'terjemahan $source',
      provider: 'lingva',
      atEpochMs: at,
    );

Future<void> _seed(_MemStore mem) => TranslationHistoryStore(mem).record(
      ownerKey: 'owner-a',
      profileId: 'p1',
      incognito: false,
      settings: const TranslationSettings(targetLanguage: 'id'),
      entry: _entry('rahasia bab satu'),
    );

void main() {
  test('clear scrubs plaintext even when delete fails', () async {
    final mem = _MemStore();
    await _seed(mem);
    expect(mem.rows.values.single, contains('rahasia'));
    mem.deleteThrows = true;
    // Scrubbed history is gone even though the key delete failed:
    // clear must not throw the plaintext back to life.
    await TranslationHistoryStore(mem)
        .clear(ownerKey: 'owner-a', profileId: 'p1');
    expect(mem.rows.values.join(), isNot(contains('rahasia')));
    expect(
      await TranslationHistoryStore(mem)
          .list(ownerKey: 'owner-a', profileId: 'p1'),
      isEmpty,
    );
  });

  test('purge scrubs plaintext even when delete fails', () async {
    final mem = _MemStore();
    await _seed(mem);
    mem.deleteThrows = true;
    await TranslationHistoryStore(mem)
        .purgeProfile(ownerKey: 'owner-a', profileId: 'p1');
    expect(mem.rows.values.join(), isNot(contains('rahasia')));
    expect(
      await TranslationHistoryStore(mem)
          .list(ownerKey: 'owner-a', profileId: 'p1'),
      isEmpty,
    );
  });

  test('clear still deletes when scrub write fails', () async {
    final mem = _MemStore();
    await _seed(mem);
    mem.writeThrows = true;
    await TranslationHistoryStore(mem)
        .clear(ownerKey: 'owner-a', profileId: 'p1');
    expect(mem.rows, isEmpty);
  });

  test('list caps restored rows: count and text length', () async {
    final mem = _MemStore();
    final big = 'x' * 900;
    final key = profileScopedKey(
      namespace: 'translation_history',
      ownerKey: 'owner-a',
      profileId: 'p1',
    );
    mem.rows[key] = jsonEncode([
      for (var i = 0; i < 60; i++)
        _entry('$big$i', at: 1700000000000 + i).toMap(),
    ]);
    final listed = await TranslationHistoryStore(mem)
        .list(ownerKey: 'owner-a', profileId: 'p1');
    expect(listed.length, 50);
    for (final e in listed) {
      expect(e.sourceText.length, lessThanOrEqualTo(500));
      expect(e.translatedText.length, lessThanOrEqualTo(500));
    }
  });

  testWidgets('settings sheet shows failed clear instead of silence',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var history = [_entry('rahasia bab satu')];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TranslationSettingsSheet(
            initial: const TranslationSettings(targetLanguage: 'id'),
            onSave: (_) async {},
            loadHistory: () async => history,
            onClearHistory: () async => false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('translation-history-clear')), findsOneWidget);
    await tester.tap(find.byKey(const Key('translation-history-clear')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('translation-history-clear-failed')),
      findsOneWidget,
    );
    // History still shown honestly after the failed clear.
    expect(history, isNotEmpty);
  });
}
