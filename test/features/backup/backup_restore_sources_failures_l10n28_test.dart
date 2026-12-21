import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/backup_service.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  test('source restore keys resolve in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      final lines = [
        l10n.restoreProfileSourceListsFailed,
        l10n.restoreSourceReposFailed('Aniyomi'),
        l10n.restoreSourceRepoFailed('CloudStream', 'https://x'),
        l10n.restoreProviderRepoFailed('https://x'),
        l10n.restoreSourceRepositoryFailed('Mangayomi', 'https://x'),
        l10n.restoreSourceExtensionFailed('Mihon', 'pkg'),
        l10n.restoreSourcePluginFailed('CloudStream', 'name'),
        l10n.restoreSourceItemFailed('Mangayomi', 'key'),
        l10n.restoreNovelSourceFailed('id'),
        l10n.restoreProviderFailed('name'),
        l10n.restoreSourceScraperFailed('Nuvio', 'id'),
        l10n.restoreSourceExtensionUnclaimedFailed('Echo', 'id'),
      ];
      for (final line in lines) {
        expect(line.trim(), isNotEmpty, reason: '$locale: $line');
      }
    }
  });

  test('en renders exactly the old core labels, id is Indonesian', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final id = await AppLocalizations.delegate.load(const Locale('id'));
    expect(en.restoreProfileSourceListsFailed, 'Profile source lists');
    expect(en.restoreSourceReposFailed('Aniyomi'), 'Aniyomi repos');
    expect(
      en.restoreSourceRepoFailed('CloudStream', 'https://x'),
      'CloudStream repo: https://x',
    );
    expect(en.restoreProviderRepoFailed('https://x'),
        'Provider repo: https://x');
    expect(
      en.restoreSourceRepositoryFailed('Mangayomi', 'https://x'),
      'Mangayomi repository: https://x',
    );
    expect(en.restoreSourceExtensionFailed('Mihon', 'pkg'),
        'Mihon extension: pkg');
    expect(en.restoreSourcePluginFailed('CloudStream', 'name'),
        'CloudStream plugin: name');
    expect(en.restoreSourceItemFailed('Mangayomi', 'key'),
        'Mangayomi source: key');
    expect(en.restoreNovelSourceFailed('id'), 'Novel source: id');
    expect(en.restoreProviderFailed('name'), 'Provider: name');
    expect(en.restoreSourceScraperFailed('Nuvio', 'id'),
        'Nuvio scraper: id');
    expect(
      en.restoreSourceExtensionUnclaimedFailed('Echo', 'id'),
      'Echo extension: id (profile has not claimed this repository)',
    );
    expect(id.restoreSourceReposFailed('Aniyomi'), 'Repo Aniyomi');
    expect(id.restoreProviderFailed('name'), 'Penyedia: name');
  });

  test('parser lifts every sources_backup label shape, keeps unknowns', () {
    final cases = <String, SourceRestoreFailureKind>{
      'Profile source lists': SourceRestoreFailureKind.profileSourceLists,
      'Aniyomi repos': SourceRestoreFailureKind.repos,
      'LNReader repos': SourceRestoreFailureKind.repos,
      'Provider repo: https://x': SourceRestoreFailureKind.providerRepo,
      'CloudStream repo: https://x': SourceRestoreFailureKind.repo,
      'CloudStream plugin: abc': SourceRestoreFailureKind.plugin,
      'Mangayomi repository: https://x':
          SourceRestoreFailureKind.repository,
      'Mangayomi source: key': SourceRestoreFailureKind.sourceItem,
      'Novel source: id': SourceRestoreFailureKind.novelSource,
      'Aniyomi extension: pkg': SourceRestoreFailureKind.extension,
      'Kotatsu extension: art': SourceRestoreFailureKind.extension,
      'Provider: name': SourceRestoreFailureKind.provider,
      'Nuvio repository: https://x': SourceRestoreFailureKind.repository,
      'Seanime repository: https://x': SourceRestoreFailureKind.repository,
      'Shosetsu repository: https://x': SourceRestoreFailureKind.repository,
      'Hayase repository: https://x': SourceRestoreFailureKind.repository,
      'Echo repository: https://x': SourceRestoreFailureKind.repository,
      'Seanime extension: id': SourceRestoreFailureKind.extension,
      'Shosetsu extension: id': SourceRestoreFailureKind.extension,
      'Hayase extension: id': SourceRestoreFailureKind.extension,
      'Echo extension: id': SourceRestoreFailureKind.extension,
      'Nuvio scraper: id': SourceRestoreFailureKind.scraper,
      'Echo extension: id (profile has not claimed this repository)':
          SourceRestoreFailureKind.extensionUnclaimed,
    };
    cases.forEach((label, kind) {
      expect(parseSourceRestoreFailure(label)?.kind, kind, reason: label);
    });
    // Detail with colons survives intact; proper noun is carried.
    final repo = parseSourceRestoreFailure('Provider repo: https://x:8080/a');
    expect(repo?.detail, 'https://x:8080/a');
    expect(parseSourceRestoreFailure('Mihon extension: pkg')?.name, 'Mihon');
    // Unclaimed detail keeps the extension id, name is carried.
    // Every producer of the unclaimed suffix is covered
    // individually: Echo (kind map + en render above), Seanime,
    // Shosetsu and Hayase here.
    final unclaimed = parseSourceRestoreFailure(
      'Seanime extension: abc (profile has not claimed this repository)',
    );
    expect(unclaimed?.kind, SourceRestoreFailureKind.extensionUnclaimed);
    expect(unclaimed?.name, 'Seanime');
    expect(unclaimed?.detail, 'abc');
    final shosetsuUnclaimed = parseSourceRestoreFailure(
      'Shosetsu extension: sh-1 (profile has not claimed this repository)',
    );
    expect(
      shosetsuUnclaimed?.kind,
      SourceRestoreFailureKind.extensionUnclaimed,
    );
    expect(shosetsuUnclaimed?.name, 'Shosetsu');
    expect(shosetsuUnclaimed?.detail, 'sh-1');
    final hayaseUnclaimed = parseSourceRestoreFailure(
      'Hayase extension: hy-2 (profile has not claimed this repository)',
    );
    expect(hayaseUnclaimed?.kind, SourceRestoreFailureKind.extensionUnclaimed);
    expect(hayaseUnclaimed?.name, 'Hayase');
    expect(hayaseUnclaimed?.detail, 'hy-2');
    // Unknown labels stay unstructured (shown as-is).
    expect(parseSourceRestoreFailure('Some scraper name'), isNull);
    expect(parseSourceRestoreFailure('Nuvio repo: https://x'), isNull);
  });

  test('structured source failures still count as failures', () {
    const clean = RestoreReport(restored: {}, failures: []);
    expect(clean.hasFailures, isFalse);
    const r = RestoreReport(
      restored: {},
      failures: [],
      sourceFailures: [
        SourceRestoreFailure(SourceRestoreFailureKind.repos, name: 'Mihon'),
      ],
    );
    expect(r.hasFailures, isTrue);
  });
}
