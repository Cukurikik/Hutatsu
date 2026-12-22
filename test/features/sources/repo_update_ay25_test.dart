import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_repo.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_update.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/repository/repo_update.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

AniyomiRepoEntry _entry(String pkg, int code) => AniyomiRepoEntry(
      name: pkg, pkg: pkg, apk: '$pkg.apk', lang: 'en',
      version: '0.0.$code', code: code, nsfw: false, sources: const [],
      repoBaseUrl: RepoUrl('https://r/x'),
    );

AniyomiUpdate _upd(String pkg) => AniyomiUpdate(
      pkg: pkg, name: pkg, installedCode: 20, availableCode: 21,
      availableVersion: '0.0.21', entry: _entry(pkg, 21),
    );

void main() {
  group('AY25 empat keadaan cek', () {
    test('derivasi jujur: gagal > unknown(stale) > ada > mutakhir', () {
      expect(
        deriveUpdateCheckState(stale: false, errored: false, updateCount: 0),
        UpdateCheckState.upToDate,
      );
      expect(
        deriveUpdateCheckState(stale: false, errored: false, updateCount: 2),
        UpdateCheckState.updatesAvailable,
      );
      // Stale berdaftar update TIDAK diklaim segar.
      expect(
        deriveUpdateCheckState(stale: true, errored: false, updateCount: 2),
        UpdateCheckState.unknown,
      );
      expect(
        deriveUpdateCheckState(stale: true, errored: false, updateCount: 0),
        UpdateCheckState.unknown,
      );
      // Gagal beda dari unknown, walau update lama dipertahankan.
      expect(
        deriveUpdateCheckState(stale: false, errored: true, updateCount: 2),
        UpdateCheckState.failed,
      );
      expect(
        deriveUpdateCheckState(stale: true, errored: true, updateCount: 0),
        UpdateCheckState.failed,
      );
    });

    test('manager: segar-ada, segar-mutakhir, throw=gagal', () async {
      final mgr = AniyomiManager();
      mgr.checkerOverride = (url, codes) async => [_upd('a')];
      await mgr.checkRepoUpdates(WebUrl('https://r/x'));
      expect(mgr.checkStateFor(WebUrl('https://r/x')),
          UpdateCheckState.updatesAvailable);
      expect(mgr.checkFailedFor(WebUrl('https://r/x')), isFalse);

      mgr.checkerOverride = (url, codes) async => const [];
      await mgr.checkRepoUpdates(WebUrl('https://r/x'));
      expect(mgr.checkStateFor(WebUrl('https://r/x')),
          UpdateCheckState.upToDate);

      mgr.checkerOverride = (url, codes) async => [_upd('a')];
      await mgr.checkRepoUpdates(WebUrl('https://r/x'));
      mgr.checkerOverride = (url, codes) async => throw StateError('net');
      await mgr.checkRepoUpdates(WebUrl('https://r/x'));
      expect(mgr.checkStateFor(WebUrl('https://r/x')),
          UpdateCheckState.failed);
      expect(mgr.checkFailedFor(WebUrl('https://r/x')), isTrue);
      // Update lama dipertahankan tapi tak boleh instal diam-diam.
      expect(mgr.updatesFor(WebUrl('https://r/x')), hasLength(1));
      expect(updateAllAllowed(mgr.checkStateFor(WebUrl('https://r/x'))),
          isFalse);
      expect(updateAllAllowed(UpdateCheckState.unknown), isFalse);
      expect(updateAllAllowed(UpdateCheckState.updatesAvailable), isTrue);
    });
  });

  group('AY25 opt-out per item + tanda terima per item', () {
    test('opt-out mengeluarkan item dari pending + hitungan', () async {
      final mgr = AniyomiManager();
      mgr.checkerOverride = (url, codes) async => [_upd('a'), _upd('b')];
      await mgr.checkRepoUpdates(WebUrl('https://r/x'));
      expect(mgr.pendingUpdatesFor(WebUrl('https://r/x')), hasLength(2));
      await mgr.setUpdateOptedOut('b', true);
      expect(mgr.isUpdateOptedOut('b'), isTrue);
      expect(
        mgr.pendingUpdatesFor(WebUrl('https://r/x')).map((u) => u.pkg),
        ['a'],
      );
      expect(mgr.updateCount, 1);
      await mgr.setUpdateOptedOut('b', false);
      expect(mgr.pendingUpdatesFor(WebUrl('https://r/x')), hasLength(2));
    });

    test('receipt menyebut nama per hasil, bukan hanya hitungan', () {
      final r = UpdateAllReceipt(const [
        UpdateReceiptItem(
            pkg: 'a', name: 'Alpha', outcome: UpdateItemOutcome.updated),
        UpdateReceiptItem(
            pkg: 'b', name: 'Beta', outcome: UpdateItemOutcome.failed),
        UpdateReceiptItem(
            pkg: 'c', name: 'Gamma', outcome: UpdateItemOutcome.refused),
        UpdateReceiptItem(
            pkg: 'd', name: 'Delta', outcome: UpdateItemOutcome.skippedOptOut),
      ]);
      expect(r.updatedCount, 1);
      expect(r.namesOf(UpdateItemOutcome.failed), ['Beta']);
      expect(r.namesOf(UpdateItemOutcome.refused), ['Gamma']);
      expect(r.namesOf(UpdateItemOutcome.skippedOptOut), ['Delta']);
      expect(r.hasFailures, isTrue);
    });
  });

  group('AY25 sibuk + hitungan kepala', () {
    test('sibuk kepala menonaktifkan tetangga konflik', () {
      for (final a in RepoHeaderAction.values) {
        expect(
          repoHeaderActionEnabled(action: a, checking: false, updating: false),
          isTrue,
        );
        expect(
          repoHeaderActionEnabled(action: a, checking: true, updating: false),
          isFalse,
        );
        expect(
          repoHeaderActionEnabled(action: a, checking: false, updating: true),
          isFalse,
        );
      }
    });

    test('hitungan kepala = baris tersaring', () {
      expect(headerRowCount(totalRows: 100, filteredRows: 3), 3);
      expect(headerRowCount(totalRows: 100, filteredRows: 100), 100);
      expect(headerRowCount(totalRows: 0, filteredRows: 0), 0);
    });
  });
}
