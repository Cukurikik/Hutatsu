import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/extension_adapter/mangayomi_lnreader_unified_catalog.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/extension_gate.dart';
import 'package:hutatsu/core/lnreader/lnreader_extension_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

UnifiedCatalogEntry _mg({
  int id = 1,
  String name = 'Alpha',
  String lang = 'en',
  String version = '1.0.0',
  bool nsfw = false,
  String code = 'https://cdn.example/alpha.js',
  UnifiedCatalogKind kind = UnifiedCatalogKind.manga,
}) => UnifiedCatalogEntry(
  ecosystem: UnifiedCatalogEcosystem.mangayomi,
  id: '$id',
  name: name,
  lang: lang,
  version: version,
  kind: kind,
  siteUrl: 'https://alpha.example',
  codeUrl: code,
  repositoryUrl: 'https://repo.example/index.json',
  nsfw: nsfw,
  nsfwDeclared: true,
);

LnReaderPluginMeta _lnr({
  String id = 'beta',
  String name = 'Beta',
  String lang = 'English',
  String version = '2.0.0',
  String url = 'https://cdn.example/beta.js',
  String site = 'https://beta.example',
}) => LnReaderPluginMeta(
  id: EntityId(id),
  name: name,
  site: site,
  lang: lang,
  version: version,
  url: WebUrl(url),
  iconUrl: ImageUrl(''),
);

const _adult = HutatsuExtPluginGateContext(
  identityLoaded: true,
  isKids: false,
  incognito: false,
  adultToggleEnabled: true,
  appVersion: '2.3.7',
);
const _noAdult = HutatsuExtPluginGateContext(
  identityLoaded: true,
  isKids: false,
  incognito: false,
  adultToggleEnabled: false,
  appVersion: '2.3.7',
);
const _kids = HutatsuExtPluginGateContext(
  identityLoaded: true,
  isKids: true,
  incognito: false,
  adultToggleEnabled: true,
  appVersion: '2.3.7',
);

void main() {
  test('menyatukan dua ekosistem jadi satu daftar terurut', () {
    final catalog = unifyMangayomiLnReaderCatalogs(
      mangayomi: [_mg(name: 'Zulu'), _mg(id: 2, name: 'Alpha')],
      lnReader: [_lnr(name: 'Mid')],
    );
    expect(catalog.entries.map((e) => e.name), ['Alpha', 'Mid', 'Zulu']);
    expect(catalog.droppedCount, 0);
    expect(catalog.entries.every((e) => !e.verified), isTrue);
  });

  test('LNReader tanpa sinyal NSFW fail-closed di balik toggle 18+', () {
    final catalog = unifyMangayomiLnReaderCatalogs(
      mangayomi: [_mg()],
      lnReader: [_lnr()],
    );
    expect(
      catalog.visibleEntries(_noAdult).map((e) => e.name),
      ['Alpha'],
    );
    expect(catalog.visibleEntries(_adult), hasLength(2));
    final lnr = catalog.entries.singleWhere(
      (e) => e.ecosystem == UnifiedCatalogEcosystem.lnReader,
    );
    expect(lnr.nsfw, isTrue);
    expect(lnr.nsfwDeclared, isFalse);
    expect(lnr.kind, UnifiedCatalogKind.novel);
  });

  test('gate Kids/incognito/belum termuat melihat nol entri', () {
    final catalog = unifyMangayomiLnReaderCatalogs(mangayomi: [_mg()]);
    expect(catalog.visibleEntries(_kids), isEmpty);
    expect(
      catalog.visibleEntries(
        const HutatsuExtPluginGateContext(
          identityLoaded: false,
          isKids: false,
          incognito: false,
          adultToggleEnabled: true,
          appVersion: '2.3.7',
        ),
      ),
      isEmpty,
    );
    expect(
      catalog.visibleEntries(
        const HutatsuExtPluginGateContext(
          identityLoaded: true,
          isKids: false,
          incognito: true,
          adultToggleEnabled: true,
          appVersion: '2.3.7',
        ),
      ),
      isEmpty,
    );
  });

  test('duplikat persis digabung versi tertinggi menang', () {
    final catalog = unifyMangayomiLnReaderCatalogs(
      mangayomi: [_mg(version: '1.2.0'), _mg(version: '1.10.0')],
    );
    expect(catalog.entries, hasLength(1));
    expect(catalog.entries.single.version, '1.10.0');
    expect(catalog.mergedDuplicates, 1);
  });

  test('identitas sama kode berbeda konflik, keduanya dibuang', () {
    final catalog = unifyMangayomiLnReaderCatalogs(
      lnReader: [
        _lnr(),
        _lnr(url: 'https://evil.example/beta.js'),
        _lnr(id: 'gamma', name: 'Gamma', url: 'https://cdn.example/g.js'),
      ],
    );
    expect(catalog.entries.map((e) => e.name), ['Gamma']);
    expect(catalog.dropped[UnifiedCatalogDrop.identityConflict], 2);
  });

  test('id sama beda ekosistem bukan duplikat', () {
    final catalog = unifyMangayomiLnReaderCatalogs(
      mangayomi: [_mg(id: 7)],
      lnReader: [_lnr(id: '7')],
    );
    expect(catalog.entries, hasLength(2));
  });

  test('blacklist dan URL tidak aman dibuang terhitung', () {
    final catalog = unifyMangayomiLnReaderCatalogs(
      lnReader: [
        _lnr(id: 'a', site: 'https://sub.animeindo.cloud'),
        _lnr(id: 'b', url: 'http://cdn.example/b.js'),
        _lnr(id: 'c', url: 'https://cdn.example/c.js?token=x'),
        _lnr(id: 'd', site: 'https://127.0.0.1'),
        _lnr(id: 'e', name: 'Hutatsu Official Beta'),
      ],
    );
    expect(catalog.entries, isEmpty);
    expect(catalog.dropped[UnifiedCatalogDrop.blacklistedHost], 1);
    expect(catalog.dropped[UnifiedCatalogDrop.unsafeUrl], 3);
    expect(catalog.dropped[UnifiedCatalogDrop.invalidName], 1);
  });

  test('kurung siku multisrc LNReader diterima', () {
    final catalog = unifyMangayomiLnReaderCatalogs(
      lnReader: [_lnr(url: 'https://cdn.example/[madara]/beta.js')],
    );
    expect(catalog.entries, hasLength(1));
  });

  test('rencana pasang hanya pilihan eksplisit + pengakuan', () {
    final catalog = unifyMangayomiLnReaderCatalogs(lnReader: [_lnr()]);
    final key = catalog.entries.single.identityKey;
    expect(
      catalog.installPlan(
        _adult,
        identityKey: key,
        explicitUserChoice: false,
        unverifiedAcknowledged: true,
      ),
      isNull,
    );
    expect(
      catalog.installPlan(
        _adult,
        identityKey: key,
        explicitUserChoice: true,
        unverifiedAcknowledged: false,
      ),
      isNull,
    );
    expect(
      catalog.installPlan(
        _noAdult,
        identityKey: key,
        explicitUserChoice: true,
        unverifiedAcknowledged: true,
      ),
      isNull,
    );
    final plan = catalog.installPlan(
      _adult,
      identityKey: key,
      explicitUserChoice: true,
      unverifiedAcknowledged: true,
    )!;
    expect(plan.automatic, isFalse);
    expect(plan.verified, isFalse);
    expect(plan.requiresSandboxGate, isTrue);
    expect(plan.executionAllowed, isFalse);
    expect(plan.capabilityDeclared, isFalse);
  });

  test('bahasa tampil non-Latin dan versi bersuffix diterima', () {
    final catalog = unifyMangayomiLnReaderCatalogs(
      lnReader: [_lnr(lang: 'العربية', version: '1.2.3-beta.1')],
    );
    expect(catalog.entries, hasLength(1));
  });

  test('duplikat tidak menurunkan NSFW jadi bersih', () {
    final catalog = unifyMangayomiLnReaderCatalogs(
      mangayomi: [
        _mg(version: '2.0.0', nsfw: false),
        _mg(version: '1.0.0', nsfw: true),
      ],
    );
    expect(catalog.entries.single.nsfw, isTrue);
    expect(catalog.visibleEntries(_noAdult), isEmpty);
  });

  test('pencarian dan filter jenis sesudah gate', () {
    final catalog = unifyMangayomiLnReaderCatalogs(
      mangayomi: [
        _mg(name: 'Alpha Manga'),
        _mg(
          id: 2,
          name: 'Alpha Anime',
          kind: UnifiedCatalogKind.anime,
        ),
      ],
      lnReader: [_lnr(name: 'Alpha Novel')],
    );
    expect(
      catalog.visibleEntries(_adult, query: 'alpha'),
      hasLength(3),
    );
    expect(
      catalog.visibleEntries(_adult, kind: UnifiedCatalogKind.anime),
      hasLength(1),
    );
    expect(catalog.visibleEntries(_kids, query: 'alpha'), isEmpty);
  });
}
