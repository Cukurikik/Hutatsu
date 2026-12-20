import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/core/hutatsu_site_ext/hutatsu_site_ext.dart';

class _MemoryStore implements HutatsuSiteExtStore {
  String? document;
  int writes = 0;

  @override
  Future<String?> read() async => document;

  @override
  Future<void> write(String value) async {
    document = value;
    writes++;
  }
}

class _FailingStore implements HutatsuSiteExtStore {
  _FailingStore({this.readFails = false, this.writeFails = false});
  final bool readFails;
  final bool writeFails;

  @override
  Future<String?> read() async {
    if (readFails) throw StateError('read boom');
    return null;
  }

  @override
  Future<void> write(String value) async {
    if (writeFails) throw StateError('write boom');
  }
}

class _FixtureFetcher implements HutatsuSiteExtFetcher {
  _FixtureFetcher(this.package);
  final HutatsuSiteExtPackage package;
  int calls = 0;

  @override
  Future<HutatsuSiteExtPackage> fetch(
    HutatsuSiteExtDescriptor descriptor,
  ) async {
    calls++;
    return package;
  }
}

HutatsuSiteExtPackage _package({
  List<int>? bytes,
  String? sha256,
  bool nsfw = false,
  String artifactUrl = 'https://example.com/ext.json',
  String version = '1.0.0',
  String lang = 'id',
}) {
  final artifact = bytes ?? utf8.encode('fixture-artifact');
  return HutatsuSiteExtPackage(
    version: version,
    lang: lang,
    nsfw: nsfw,
    artifactUrl: artifactUrl,
    sha256: sha256 ?? hutatsuExtSha256Hex(artifact),
    bytes: artifact,
  );
}

HutatsuSiteExtContext _context({
  bool identityLoaded = true,
  bool isKids = false,
  bool incognito = false,
  bool adultToggleEnabled = true,
  String? profileKey = 'owner:adult',
}) {
  return HutatsuSiteExtContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    incognito: incognito,
    adultToggleEnabled: adultToggleEnabled,
    profileKey: profileKey,
  );
}

void main() {
  final samehadaku = hutatsuSiteExtById('samehadaku')!;
  final animesub = hutatsuSiteExtById('animesub')!;
  final drakorid = hutatsuSiteExtById('drakorid')!;

  test('katalog menyatukan 20 klaster A + 8 klaster C + 1 novel, id unik', () {
    final catalog = hutatsuSiteExtCatalog();
    expect(catalog.length, 29);
    expect(catalog.map((d) => d.id).toSet().length, 29);
    expect(
      catalog.where((d) => d.cluster == HutatsuSiteExtCluster.animeDonghua),
      hasLength(20),
    );
    expect(
      catalog.where((d) => d.cluster == HutatsuSiteExtCluster.filmDrakor),
      hasLength(8),
    );
    // Novel bawaan P0 RB2: NovelBin terbukti katalog->teks.
    expect(
      catalog.where((d) => d.cluster == HutatsuSiteExtCluster.novel),
      hasLength(1),
    );
    expect(hutatsuSiteExtById('novelbin')!.categoryLabel, 'Novel');
    // Klaster A belum dinilai NSFW: wajib toggle 18+, tetapi
    // rating-nya unassessed, BUKAN assessedNsfw.
    expect(samehadaku.rating, HutatsuSiteExtRating.unassessed);
    expect(samehadaku.needsAdultToggle, isTrue);
    expect(
      catalog.where((d) => d.rating == HutatsuSiteExtRating.unassessed),
      hasLength(21),
    );
    expect(
      catalog.where((d) => d.rating == HutatsuSiteExtRating.assessedNsfw),
      isEmpty,
    );
    expect(drakorid.rating, HutatsuSiteExtRating.assessedClean);
    expect(animesub.held, isTrue);
    expect(drakorid.needsAdultToggle, isFalse);
    // Blacklist tidak masuk katalog.
    expect(
      catalog.any((d) => d.baseHosts.any((h) => h.contains('animeindo'))),
      isFalse,
    );
    expect(
      catalog.any((d) => d.baseHosts.any((h) => h.contains('myanimeku'))),
      isFalse,
    );
  });

  test('install fixture lolos gate, mulai nonaktif, enable per profil',
      () async {
    final store = _MemoryStore();
    final manager = HutatsuSiteExtManager(
      store: store,
      fetcher: _FixtureFetcher(_package()),
    );
    expect(
      manager.statusFor(samehadaku, _context()),
      HutatsuSiteExtStatus.notInstalled,
    );
    final installed = await manager.install(samehadaku, _context());
    expect(installed.ok, isTrue, reason: installed.error);
    expect(
      manager.statusFor(samehadaku, _context()),
      HutatsuSiteExtStatus.installedDisabled,
    );
    expect(manager.isActiveFor(samehadaku, _context()), isFalse);

    final enabled = await manager.setEnabled(
      samehadaku,
      _context(),
      enabled: true,
    );
    expect(enabled.ok, isTrue, reason: enabled.error);
    expect(manager.isActiveFor(samehadaku, _context()), isTrue);
    // Profil lain tidak ikut aktif.
    expect(
      manager.isActiveFor(samehadaku, _context(profileKey: 'owner:lain')),
      isFalse,
    );
    // Konteks berubah (Kids/incognito/toggle mati): aktif tetapi
    // terblokir, isActiveFor fail-closed.
    for (final blocked in <HutatsuSiteExtContext>[
      _context(isKids: true),
      _context(incognito: true),
      _context(adultToggleEnabled: false),
      _context(identityLoaded: false, profileKey: null),
    ]) {
      expect(manager.isActiveFor(samehadaku, blocked), isFalse);
    }
    expect(
      manager.statusFor(samehadaku, _context(isKids: true)),
      HutatsuSiteExtStatus.enabledButBlocked,
    );

    // Persistensi: manager baru membaca record yang sama.
    final reloaded = HutatsuSiteExtManager(store: store);
    await reloaded.load();
    expect(reloaded.isActiveFor(samehadaku, _context()), isTrue);
    expect(reloaded.corruptRecordCount, 0);
  });

  test('install klaster C lewat gate C, hash salah ditolak', () async {
    final ok = HutatsuSiteExtManager(
      store: _MemoryStore(),
      fetcher: _FixtureFetcher(_package()),
    );
    expect((await ok.install(drakorid, _context())).ok, isTrue);

    final badHash = HutatsuSiteExtManager(
      store: _MemoryStore(),
      fetcher: _FixtureFetcher(_package(sha256: '0' * 64)),
    );
    final rejected = await badHash.install(drakorid, _context());
    expect(rejected.ok, isFalse);
    expect(rejected.error, contains('tidak cocok'));
    expect(badHash.recordFor('drakorid'), isNull);
  });

  test('gate konteks menolak sebelum fetcher dipanggil', () async {
    for (final context in <HutatsuSiteExtContext>[
      _context(identityLoaded: false, profileKey: null),
      _context(isKids: true),
      _context(incognito: true),
      _context(adultToggleEnabled: false), // samehadaku belum dinilai
    ]) {
      final fetcher = _FixtureFetcher(_package());
      final manager = HutatsuSiteExtManager(
        store: _MemoryStore(),
        fetcher: fetcher,
      );
      final result = await manager.install(samehadaku, context);
      expect(result.ok, isFalse);
      expect(fetcher.calls, 0);
    }
    // Ditahan (sumber belum terbukti) juga sebelum fetch.
    final fetcher = _FixtureFetcher(_package());
    final manager = HutatsuSiteExtManager(
      store: _MemoryStore(),
      fetcher: fetcher,
    );
    expect(
      manager.statusFor(animesub, _context()),
      HutatsuSiteExtStatus.held,
    );
    expect((await manager.install(animesub, _context())).ok, isFalse);
    expect(fetcher.calls, 0);
  });

  test('paket NSFW, blacklist, kosong, dan bahasa asing ditolak',
      () async {
    Future<HutatsuSiteExtResult> attempt(HutatsuSiteExtPackage package) {
      final manager = HutatsuSiteExtManager(
        store: _MemoryStore(),
        fetcher: _FixtureFetcher(package),
      );
      return manager.install(drakorid, _context(adultToggleEnabled: false));
    }

    expect((await attempt(_package(nsfw: true))).ok, isFalse);
    expect(
      (await attempt(
        _package(artifactUrl: 'https://animeindo.cloud/ext.json'),
      ))
          .ok,
      isFalse,
    );
    expect(
      (await attempt(_package(bytes: const <int>[], sha256: '0' * 64))).ok,
      isFalse,
    );
    expect((await attempt(_package(lang: 'fr'))).ok, isFalse);
    expect((await attempt(_package(version: 'bukan-semver'))).ok, isFalse);
    // URL artefak berbau kredensial/fragment tidak boleh ter-pin.
    expect(
      (await attempt(
        _package(artifactUrl: 'https://example.com/ext.json?token=abc'),
      ))
          .ok,
      isFalse,
    );
    expect(
      (await attempt(
        _package(artifactUrl: 'https://example.com/ext.json#frag'),
      ))
          .ok,
      isFalse,
    );
  });

  test('kegagalan baca/tulis penyimpanan menolak dan rollback', () async {
    final readFail = _MemoryStore();
    final manager = HutatsuSiteExtManager(
      store: _FailingStore(readFails: true),
      fetcher: _FixtureFetcher(_package()),
    );
    expect((await manager.install(drakorid, _context())).ok, isFalse);
    expect(manager.installedCount, 0);
    expect(readFail.writes, 0);

    final writeFail = HutatsuSiteExtManager(
      store: _FailingStore(writeFails: true),
      fetcher: _FixtureFetcher(_package()),
    );
    expect((await writeFail.install(drakorid, _context())).ok, isFalse);
    // Rollback: tidak mengklaim terpasang di memori.
    expect(writeFail.recordFor('drakorid'), isNull);
  });

  test('fetcher bawaan jujur: index belum diterbitkan', () async {
    final manager = HutatsuSiteExtManager(store: _MemoryStore());
    final result = await manager.install(drakorid, _context());
    expect(result.ok, isFalse);
    expect(result.error, contains('belum diterbitkan'));
    expect(manager.installedCount, 0);
  });

  test('disable/uninstall selalu boleh, termasuk Kids/incognito',
      () async {
    final manager = HutatsuSiteExtManager(
      store: _MemoryStore(),
      fetcher: _FixtureFetcher(_package()),
    );
    await manager.install(samehadaku, _context());
    await manager.setEnabled(samehadaku, _context(), enabled: true);
    // Enable dari Kids ditolak...
    expect(
      (await manager.setEnabled(
        samehadaku,
        _context(isKids: true, profileKey: 'owner:kids'),
        enabled: true,
      ))
          .ok,
      isFalse,
    );
    // ...tetapi disable tanpa identitas sah mematikan semua.
    expect(
      (await manager.setEnabled(
        samehadaku,
        _context(identityLoaded: false, profileKey: null, incognito: true),
        enabled: false,
      ))
          .ok,
      isTrue,
    );
    expect(manager.isActiveFor(samehadaku, _context()), isFalse);
    expect((await manager.uninstall('samehadaku')).ok, isTrue);
    expect(manager.recordFor('samehadaku'), isNull);
  });

  test('record rusak dihitung dan tidak mengaktifkan apa pun', () async {
    final store = _MemoryStore()
      ..document = jsonEncode(<Object?>[
        <String, Object?>{
          'id': 'samehadaku',
          'version': '1.0.0',
          'lang': 'id',
          'nsfw': false,
          'artifactUrl': 'https://animeindo.cloud/ext.json',
          'sha256': 'a' * 64,
          'installedAtIso': '2026-12-18T00:00:00.000Z',
          'enabledProfileKeys': <String>['owner:adult'],
        },
        <String, Object?>{'id': 'tidak-ada'},
        'sampah',
      ]);
    final manager = HutatsuSiteExtManager(store: store);
    await manager.load();
    expect(manager.corruptRecordCount, 2);
    // Record blacklist yang lolos parse tetap tidak bisa enable:
    // integritas pin diperiksa ulang saat aktivasi.
    final result = await manager.setEnabled(
      samehadaku,
      _context(),
      enabled: true,
    );
    expect(result.ok, isFalse);
    // Meski kunci profil tercatat di record utak-atik, pin
    // blacklist membuat status terblokir dan tidak aktif.
    expect(manager.isActiveFor(samehadaku, _context()), isFalse);
    expect(
      manager.statusFor(samehadaku, _context()),
      HutatsuSiteExtStatus.enabledButBlocked,
    );
    expect((await manager.uninstall('samehadaku')).ok, isTrue);
    expect(manager.isActiveFor(samehadaku, _context()), isFalse);
  });

  test('dokumen korup total tidak crash', () async {
    final store = _MemoryStore()..document = '{bukan json';
    final manager = HutatsuSiteExtManager(store: store);
    await manager.load();
    expect(manager.corruptRecordCount, 1);
    expect(manager.installedCount, 0);
  });
}
