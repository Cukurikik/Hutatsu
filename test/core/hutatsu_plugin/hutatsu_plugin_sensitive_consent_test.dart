import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hutatsu_plugin/'
    'hutatsu_plugin.dart';

const _profileA = 'owner-a:default';
const _profileB = 'owner-b:default';
const _now = 1000000;

HutatsuPluginManifest _manifest({
  bool nsfw = false,
  String version = '1.0.0',
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.catalogProvide,
    HutatsuPluginCapability.networkFetch,
    HutatsuPluginCapability.downloadWrite,
  ],
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.resmi',
    name: 'Contoh Resmi',
    version: version,
    kind: HutatsuPluginKind.extension,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/entry.json',
    artifactUrl: 'https://cdn.example.com/plugin.zip',
    sha256: hutatsuPluginSha256Hex(
      utf8.encode('artefak-$version'),
    ),
    entrySha256: hutatsuPluginSha256Hex(
      utf8.encode("entry"),
    ),
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext _context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
  );
}

void main() {
  group('presentasi consent sensitif', () {
    test('risiko spesifik tiap kemampuan sensitif, '
        'kosong untuk tidak sensitif', () {
      final risks = <String>{};
      for (final capability
          in HutatsuPluginCapability.values) {
        if (capability.isSensitive) {
          expect(capability.sensitiveRiskId, isNotEmpty);
          risks.add(capability.sensitiveRiskId);
        } else {
          expect(capability.sensitiveRiskId, isEmpty);
        }
      }
      // Risiko tidak generik sama rata.
      expect(risks.length, greaterThan(8));
    });

    test('Kids tidak melihat nama/izin sensitif', () {
      final presentation =
          HutatsuSensitiveConsentPresentation.evaluate(
        manifest: _manifest(nsfw: true),
        provenance: HutatsuExtensionProvenance.official,
        quarantineUntilWallClockMs: null,
        context: _context(isKids: true),
        profileKey: _profileA,
        nowWallClockMs: _now,
      );
      expect(
        presentation.block,
        HutatsuSensitiveConsentBlock.kidsProfile,
      );
      expect(presentation.visibleName, isNull);
      expect(presentation.sensitivePermissions, isEmpty);
      expect(
        presentation.nonSensitiveCapabilities,
        isEmpty,
      );
    });

    test('identitas belum termuat / kunci profil '
        'hilang fail-closed tanpa detail', () {
      for (final presentation in [
        HutatsuSensitiveConsentPresentation.evaluate(
          manifest: _manifest(),
          provenance: HutatsuExtensionProvenance.official,
          quarantineUntilWallClockMs: null,
          context: _context(identityLoaded: false),
          profileKey: _profileA,
          nowWallClockMs: _now,
        ),
        HutatsuSensitiveConsentPresentation.evaluate(
          manifest: _manifest(),
          provenance: HutatsuExtensionProvenance.official,
          quarantineUntilWallClockMs: null,
          context: _context(),
          profileKey: null,
          nowWallClockMs: _now,
        ),
      ]) {
        expect(
          presentation.block,
          HutatsuSensitiveConsentBlock
              .identityNotLoaded,
        );
        expect(presentation.visibleName, isNull);
        expect(
          presentation.sensitivePermissions,
          isEmpty,
        );
      }
    });

    test('NSFW tanpa toggle 18+ disembunyikan, '
        'dengan toggle tampil spesifik', () {
      final hidden =
          HutatsuSensitiveConsentPresentation.evaluate(
        manifest: _manifest(nsfw: true),
        provenance: HutatsuExtensionProvenance.official,
        quarantineUntilWallClockMs: null,
        context: _context(),
        profileKey: _profileA,
        nowWallClockMs: _now,
      );
      expect(
        hidden.block,
        HutatsuSensitiveConsentBlock
            .nsfwNeedsAdultToggle,
      );
      expect(hidden.visibleName, isNull);
      expect(hidden.sensitivePermissions, isEmpty);

      final shown =
          HutatsuSensitiveConsentPresentation.evaluate(
        manifest: _manifest(nsfw: true),
        provenance: HutatsuExtensionProvenance.official,
        quarantineUntilWallClockMs: null,
        context: _context(adultToggle18: true),
        profileKey: _profileA,
        nowWallClockMs: _now,
      );
      expect(shown.block, isNull);
      expect(shown.visibleName, 'Contoh Resmi');
      expect(
        shown.sensitivePermissions
            .map((p) => p.capability),
        [
          HutatsuPluginCapability.networkFetch,
          HutatsuPluginCapability.downloadWrite,
        ],
      );
      expect(
        shown.nonSensitiveCapabilities,
        [HutatsuPluginCapability.catalogProvide],
      );
    });

    test('komunitas selalu belum terverifikasi; '
        'karantina hilang/lampau memblokir, '
        'karantina aktif boleh consent', () {
      HutatsuSensitiveConsentPresentation evaluate(
        int? quarantine,
      ) =>
          HutatsuSensitiveConsentPresentation.evaluate(
            manifest: _manifest(),
            provenance: HutatsuExtensionProvenance
                .communityUnverified,
            quarantineUntilWallClockMs: quarantine,
            context: _context(),
            profileKey: _profileA,
            nowWallClockMs: _now,
          );
      for (final quarantine in [null, _now - 1, _now]) {
        final presentation = evaluate(quarantine);
        expect(presentation.isCommunityUnverified, isTrue);
        expect(
          presentation.provenanceLabel,
          'Belum terverifikasi',
        );
        expect(
          presentation.block,
          HutatsuSensitiveConsentBlock
              .communityQuarantineMissing,
        );
        // Izin tetap jujur tampil, konfirmasi saja
        // yang diblokir.
        expect(
          presentation.sensitivePermissions,
          hasLength(2),
        );
      }
      final active = evaluate(_now + 1000);
      expect(active.block, isNull);
      expect(active.isCommunityUnverified, isTrue);
    });
  });

  group('sesi persetujuan per izin', () {
    HutatsuSensitiveConsentSession session({
      HutatsuPluginGateContext Function()? context,
      String? Function()? profileKey,
      HutatsuPluginManifest? manifest,
    }) {
      final ctx = context ?? _context;
      final key = profileKey ?? () => _profileA;
      return HutatsuSensitiveConsentSession(
        presentation:
            HutatsuSensitiveConsentPresentation.evaluate(
          manifest: manifest ?? _manifest(),
          provenance: HutatsuExtensionProvenance.official,
          quarantineUntilWallClockMs: null,
          context: ctx(),
          profileKey: key(),
          nowWallClockMs: _now,
        ),
        contextProvider: ctx,
        profileKeyProvider: key,
        wallClockMs: () => _now,
      );
    }

    test('nol tercentang bawaan; konfirmasi hanya '
        'sesudah tiap izin sensitif disetujui '
        'sendiri-sendiri', () {
      final s = session();
      expect(s.approved, isEmpty);
      expect(s.canConfirm, isFalse);
      expect(s.confirm(), isNull);
      expect(
        s.setApproved(
          HutatsuPluginCapability.networkFetch,
          true,
        ),
        isTrue,
      );
      // Satu dari dua belum cukup: tidak ada
      // terima-semua yang menyembunyikan sisanya.
      expect(s.canConfirm, isFalse);
      expect(
        s.setApproved(
          HutatsuPluginCapability.downloadWrite,
          true,
        ),
        isTrue,
      );
      expect(s.canConfirm, isTrue);
      final grant = s.confirm();
      expect(grant, isNotNull);
      expect(grant!.profileKey, _profileA);
      expect(grant.sessionOnly, isFalse);
      expect(
        grant.approvedCapabilities,
        {
          HutatsuPluginCapability.networkFetch,
          HutatsuPluginCapability.downloadWrite,
        },
      );
      expect(
        grant.binding.matches(_manifest()),
        isTrue,
      );
      // Konfirmasi sekali saja.
      expect(s.confirm(), isNull);
    });

    test('izin tidak sensitif / bukan manifest '
        'tidak bisa disetujui lewat sesi', () {
      final s = session();
      expect(
        s.setApproved(
          HutatsuPluginCapability.catalogProvide,
          true,
        ),
        isFalse,
      );
      expect(
        s.setApproved(
          HutatsuPluginCapability.syncWrite,
          true,
        ),
        isFalse,
      );
      expect(s.approved, isEmpty);
    });

    test('tolak membuang approvals, tanpa grant', () {
      final s = session();
      s.setApproved(
        HutatsuPluginCapability.networkFetch,
        true,
      );
      s.setApproved(
        HutatsuPluginCapability.downloadWrite,
        true,
      );
      s.reject();
      expect(s.approved, isEmpty);
      expect(s.canConfirm, isFalse);
      expect(s.confirm(), isNull);
    });

    test('flip Kids / ganti profil di tengah sesi '
        'membatalkan konfirmasi', () {
      var kids = false;
      final s1 = session(
        context: () => _context(isKids: kids),
      );
      s1.setApproved(
        HutatsuPluginCapability.networkFetch,
        true,
      );
      s1.setApproved(
        HutatsuPluginCapability.downloadWrite,
        true,
      );
      kids = true;
      expect(s1.confirm(), isNull);

      String? key = _profileA;
      final s2 = session(profileKey: () => key);
      s2.setApproved(
        HutatsuPluginCapability.networkFetch,
        true,
      );
      s2.setApproved(
        HutatsuPluginCapability.downloadWrite,
        true,
      );
      key = _profileB;
      expect(s2.confirm(), isNull);
    });

    test('incognito grant sesi-saja; keluar '
        'incognito membatalkan, masuk incognito '
        'menurunkan jadi sesi', () {
      var incognito = true;
      final s1 = session(
        context: () => _context(isIncognito: incognito),
      );
      expect(s1.presentation.sessionOnly, isTrue);
      s1.setApproved(
        HutatsuPluginCapability.networkFetch,
        true,
      );
      s1.setApproved(
        HutatsuPluginCapability.downloadWrite,
        true,
      );
      final grant = s1.confirm();
      expect(grant, isNotNull);
      expect(grant!.sessionOnly, isTrue);

      incognito = true;
      final s2 = session(
        context: () => _context(isIncognito: incognito),
      );
      s2.setApproved(
        HutatsuPluginCapability.networkFetch,
        true,
      );
      s2.setApproved(
        HutatsuPluginCapability.downloadWrite,
        true,
      );
      incognito = false;
      expect(s2.confirm(), isNull);

      var incognito3 = false;
      final s3 = session(
        context: () =>
            _context(isIncognito: incognito3),
      );
      s3.setApproved(
        HutatsuPluginCapability.networkFetch,
        true,
      );
      s3.setApproved(
        HutatsuPluginCapability.downloadWrite,
        true,
      );
      incognito3 = true;
      expect(s3.confirm()!.sessionOnly, isTrue);
    });

    test('manifest tanpa izin sensitif boleh '
        'lanjut tanpa toggle', () {
      final s = session(
        manifest: _manifest(
          capabilities: const [
            HutatsuPluginCapability.catalogProvide,
          ],
        ),
      );
      expect(s.presentation.requiresConsent, isFalse);
      expect(s.canConfirm, isTrue);
      expect(s.confirm()!.approvedCapabilities, isEmpty);
    });
  });

  group('session store + cabut', () {
    HutatsuSensitiveConsentGrant grant({
      String profileKey = _profileA,
      bool sessionOnly = false,
    }) {
      final manifest = _manifest();
      return HutatsuSensitiveConsentGrant(
        binding:
            HutatsuPluginConsentBinding.fromManifest(
          manifest,
        ),
        approvedCapabilities:
            manifest.sensitiveCapabilities,
        profileKey: profileKey,
        sessionOnly: sessionOnly,
      );
    }

    test('grant terikat profil + manifest persis; '
        'profil lain / manifest berubah wajib '
        'consent ulang', () {
      final store =
          HutatsuSensitiveConsentSessionStore();
      store.remember(grant(sessionOnly: true));
      expect(
        store.grantFor(
          _manifest(),
          profileKey: _profileA,
        ),
        isNotNull,
      );
      expect(
        store.grantFor(
          _manifest(),
          profileKey: _profileB,
        ),
        isNull,
      );
      expect(
        store.grantFor(
          _manifest(version: '1.0.1'),
          profileKey: _profileA,
        ),
        isNull,
      );
      expect(
        store.grantFor(_manifest(), profileKey: null),
        isNull,
      );
    });

    test('cabut / clear profil / clear semua '
        'langsung menghapus grant', () {
      final store =
          HutatsuSensitiveConsentSessionStore();
      store.remember(grant());
      store.remember(grant(profileKey: _profileB));
      expect(
        store.revoke(
          profileKey: _profileA,
          pluginId: 'contoh.resmi',
        ),
        isTrue,
      );
      expect(
        store.grantFor(
          _manifest(),
          profileKey: _profileA,
        ),
        isNull,
      );
      expect(
        store.grantFor(
          _manifest(),
          profileKey: _profileB,
        ),
        isNotNull,
      );
      store.clearProfile(_profileB);
      expect(store.length, 0);
      store.remember(grant());
      store.clearAll();
      expect(store.length, 0);
    });
  });

  group('grant ke penulis store + cabut persisten',
      () {
    late Directory tempDir;
    late Box<String> box;
    String? profileKey = _profileA;
    var isKids = false;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp(
        'consent-box6-',
      );
      Hive.init(tempDir.path);
      box = await Hive.openBox<String>('consent-test');
      profileKey = _profileA;
      isKids = false;
    });

    tearDown(() async {
      await box.close();
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    HutatsuInstalledRecordStore store() =>
        HutatsuInstalledRecordStore(
          box,
          profileKeyProvider: () => profileKey,
        );

    HutatsuInstallStoreWriter writer(
      HutatsuInstalledRecordStore recordStore,
    ) =>
        HutatsuInstallStoreWriter(
          store: recordStore,
          // Konteks DI nyata: nol persetujuan
          // bawaan; grant UI yang menyerahkan.
          contextProvider: () =>
              _context(isKids: isKids),
          profileKeyProvider: () => profileKey,
          wallClockMs: () => _now,
        );

    HutatsuInstallWriteRequest request({
      Set<HutatsuPluginCapability> approved = const {},
      bool binding = true,
    }) {
      final manifest = _manifest(
        capabilities: const [
          HutatsuPluginCapability.catalogProvide,
          HutatsuPluginCapability.networkFetch,
        ],
      );
      final entryBytes = utf8.encode(
        jsonEncode({
          'schemaVersion': 1,
          'runtime': 'declarative',
          'hooks': {
            'catalogProvide': {
              'endpoint':
                  'https://plugins.example.com/catalog'
                      '?page={page}',
            },
          },
        }),
      );
      final manifestBytes = utf8.encode(
        jsonEncode({
          'schemaVersion': 1,
          'id': manifest.id,
          'name': manifest.name,
          'version': manifest.version,
          'kind': 'extension',
          'capabilities': [
            'catalogProvide',
            'networkFetch',
          ],
          'entry': manifest.entryUrl,
          'artifact': manifest.artifactUrl,
          'sha256': manifest.sha256,
          'entrySha256':
              hutatsuPluginSha256Hex(entryBytes),
          'nsfw': false,
          'minAppVersion': '2.3.0',
        }),
      );
      final parsedManifest = hutatsuPluginParseManifest(
        utf8.decode(manifestBytes),
      ).manifest!;
      return HutatsuInstallWriteRequest(
        manifestBytes: manifestBytes,
        entryBytes: entryBytes,
        entrySha256Pin:
            hutatsuPluginSha256Hex(entryBytes),
        provenance: HutatsuExtensionProvenance.official,
        enabledForProfile: true,
        consentBinding: binding
            ? HutatsuPluginConsentBinding.fromManifest(
                parsedManifest,
              )
            : null,
        approvedSensitiveCapabilities: approved,
      );
    }

    test('tanpa grant UI ditolak fail-closed; '
        'dengan grant per izin terpasang; '
        'persetujuan tanpa binding tidak berarti',
        () async {
      final recordStore = store();
      final w = writer(recordStore);

      final noGrant = await w.install(request());
      expect(noGrant.isInstalled, isFalse);
      expect(recordStore.storedCount, 0);

      final noBinding = await w.install(
        request(
          binding: false,
          approved: const {
            HutatsuPluginCapability.networkFetch,
          },
        ),
      );
      expect(noBinding.isInstalled, isFalse);
      expect(recordStore.storedCount, 0);

      final granted = await w.install(
        request(
          approved: const {
            HutatsuPluginCapability.networkFetch,
          },
        ),
      );
      expect(granted.isInstalled, isTrue);
      final records = await recordStore.loadRecords();
      expect(records, hasLength(1));
      expect(records.single.enabledForProfile, isTrue);
      expect(records.single.consentBinding, isNotNull);
    });

    test('cabut consent langsung menonaktifkan '
        'profil aktif, profil lain utuh, dan '
        'bisa dicabut saat Kids', () async {
      final recordStore = store();
      final w = writer(recordStore);
      await w.install(
        request(
          approved: const {
            HutatsuPluginCapability.networkFetch,
          },
        ),
      );
      // Profil B ikut menyetujui record yang sama.
      profileKey = _profileB;
      await w.install(
        request(
          approved: const {
            HutatsuPluginCapability.networkFetch,
          },
        ),
      );
      profileKey = _profileA;
      isKids = true;
      expect(
        await w.revokeSensitiveConsent('contoh.resmi'),
        isTrue,
      );
      isKids = false;
      var records = await recordStore.loadRecords();
      expect(records.single.enabledForProfile, isFalse);
      expect(records.single.consentBinding, isNull);

      profileKey = _profileB;
      records = await recordStore.loadRecords();
      expect(records.single.enabledForProfile, isTrue);
      expect(records.single.consentBinding, isNotNull);

      // Cabut ulang = tidak ada yang berubah.
      profileKey = _profileA;
      expect(
        await w.revokeSensitiveConsent('contoh.resmi'),
        isFalse,
      );
      // Kunci profil tidak terbaca = false.
      profileKey = null;
      expect(
        await w.revokeSensitiveConsent('contoh.resmi'),
        isFalse,
      );
    });
  });
}
