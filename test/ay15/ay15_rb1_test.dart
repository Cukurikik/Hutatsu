import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/storage/profile_key_value_store.dart';
import 'package:hutatsu/core/translation/translation_runtime.dart';
import 'package:hutatsu/core/translation/translation_settings.dart';

class _MemStore implements ProfileKeyValueStore {
  final Map<String, String> rows = {};
  @override
  Future<String?> read(String key) async => rows[key];
  @override
  Future<void> write(String key, String value) async => rows[key] = value;
  @override
  Future<void> delete(String key) async => rows.remove(key);
}

// AY15: epoch membedakan konteks yang nilainya sama persis
// sesudah perjalanan pulang-pergi A->B->A. Di basis c194ba0f5
// test pertama merah perilaku (record menulis, Actual true).
const _a0 = (ownerKey: 'owner-a', profileId: 'p1', incognito: false, epoch: 0);
const _b1 = (ownerKey: 'owner-a', profileId: 'p2', incognito: false, epoch: 1);
const _a2 = (ownerKey: 'owner-a', profileId: 'p1', incognito: false, epoch: 2);

TranslationRuntime _runtime(
  _MemStore mem,
  TranslationIdentity Function() identity, {
  Future<TranslationHistoryStore?> Function()? loader,
}) =>
    TranslationRuntime(
      settingsProvider: () =>
          const TranslationSettings(targetLanguage: 'id'),
      identityProvider: identity,
      historyStoreLoader: loader ?? () async => TranslationHistoryStore(mem),
      nowMs: () => 1700000000000,
    );

Future<bool> _record(
  TranslationRuntime runtime,
  TranslationIdentity captured,
) =>
    runtime.record(
      surface: TranslationSurface.novel,
      sourceLanguage: 'en',
      targetLanguage: 'id',
      sourceText: 'hello',
      translatedText: 'halo',
      provider: 'lingva',
      expectedIdentity: captured,
    );

Future<void> _seed(_MemStore mem) => TranslationHistoryStore(mem).record(
      ownerKey: 'owner-a',
      profileId: 'p1',
      incognito: false,
      settings: const TranslationSettings(targetLanguage: 'id'),
      entry: const TranslationHistoryEntry(
        surface: TranslationSurface.novel,
        sourceLanguage: 'en',
        targetLanguage: 'id',
        sourceText: 'secret of A',
        translatedText: 'rahasia A',
        provider: 'legacy',
        atEpochMs: 1,
      ),
    );

void main() {
  group('AY15 ABA epoch identity', () {
    test('record: A->B->A selama terjemahan menolak, nol baris', () async {
      final mem = _MemStore();
      var identity = _a0;
      final runtime = _runtime(mem, () => identity);
      final captured = runtime.captureIdentity();
      identity = _b1;
      identity = _a2;
      expect(await _record(runtime, captured), isFalse);
      expect(mem.rows, isEmpty);
    });

    test('record: incognito on->off (epoch +2, nilai sama) menolak',
        () async {
      final mem = _MemStore();
      var identity = _a0;
      final runtime = _runtime(mem, () => identity);
      final captured = runtime.captureIdentity();
      identity = _a2; // flip incognito dua kali, nilai akhir sama
      expect(await _record(runtime, captured), isFalse);
      expect(mem.rows, isEmpty);
    });

    test('pin: epoch sama (reload jinak) tetap mencatat', () async {
      final mem = _MemStore();
      final runtime = _runtime(mem, () => _a0);
      final captured = runtime.captureIdentity();
      expect(await _record(runtime, captured), isTrue);
      expect((await runtime.listHistory()).single.translatedText, 'halo');
    });

    test('list: ABA selama box membuka = riwayat tidak tampil', () async {
      final mem = _MemStore();
      await _seed(mem);
      var identity = _a0;
      final gate = Completer<TranslationHistoryStore?>();
      final runtime = _runtime(mem, () => identity, loader: () => gate.future);
      final pending = runtime.listHistory();
      identity = _b1;
      identity = _a2;
      gate.complete(TranslationHistoryStore(mem));
      expect(await pending, isEmpty);
    });

    test('clear: ABA selama box membuka = baris A tidak terhapus',
        () async {
      final mem = _MemStore();
      await _seed(mem);
      var identity = _a0;
      final gate = Completer<TranslationHistoryStore?>();
      final runtime = _runtime(mem, () => identity, loader: () => gate.future);
      final pending = runtime.clearHistory();
      identity = _b1;
      identity = _a2;
      gate.complete(TranslationHistoryStore(mem));
      expect(await pending, isFalse);
      expect(
        (await TranslationHistoryStore(mem)
                .list(ownerKey: 'owner-a', profileId: 'p1'))
            .length,
        1,
      );
    });
  });
}
