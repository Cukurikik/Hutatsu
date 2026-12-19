import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/hutatsu_plugin_index_hub.dart';
import 'package:hutatsu/features/sources/hutatsu_plugin_boot_registration.dart';

final _artifactBytes = utf8.encode('artefak-komunitas-fixture');

List<int> _entryBytes(String id) {
  return utf8.encode(
    jsonEncode(<String, Object?>{
      'schemaVersion': 1,
      'id': id,
      'version': '1.0.0',
      'kind': 'extension',
      'runtime': 'declarative',
      'hooks': const ['catalogProvide'],
    }),
  );
}

HutatsuPluginCatalogCandidate _candidate() {
  const id = 'komunitas.satu';
  return HutatsuPluginCatalogCandidate(
    manifest: HutatsuPluginManifest(
      schemaVersion: 1,
      id: id,
      name: 'Komunitas $id',
      version: '1.0.0',
      kind: HutatsuPluginKind.extension,
      capabilities: const [
        HutatsuPluginCapability.catalogProvide,
      ],
      entryUrl: 'https://example.com/$id/entry.json',
      artifactUrl: 'https://example.com/$id/artifact.zip',
      sha256: hutatsuPluginSha256Hex(_artifactBytes),
      entrySha256: hutatsuPluginSha256Hex(_entryBytes(id)),
      nsfw: false,
      minAppVersion: '2.0.0',
    ),
    source: HutatsuPluginSource.communityVerified,
    entrySha256Pin: hutatsuPluginSha256Hex(_entryBytes(id)),
  );
}

void main() {
  group('registrasi fetcher produksi boot', () {
    test(
      'registrasi boot menyambungkan installer nol jaringan, '
      'loader tetap null jujur, boot ulang pertama menang',
      () {
        var transportCalls = 0;
        final hub = HutatsuPluginIndexHub(
          contextProvider: () => HutatsuPluginGateContext(
            identityLoaded: true,
            isKids: false,
            isIncognito: false,
            adultToggle18: false,
            currentAppVersion: '2.3.7',
          ),
        );
        expect(hub.communityInstaller, isNull);
        expect(hub.communityLoader, isNull);

        final registered =
            registerHutatsuPluginProductionFetcherAtBoot(
              hub,
              transport: (url, headers) async {
                transportCalls++;
                throw StateError('transport tidak boleh dipanggil');
              },
            );

        expect(registered, isTrue);
        expect(hub.communityInstaller, isNotNull);
        // Sumber katalog per ekosistem belum terdaftar:
        // katalog tetap jujur belum terhubung, registrasi
        // fetcher tidak mengarang entri dan tidak memasang.
        expect(hub.communityLoader, isNull);
        expect(transportCalls, 0);

        // Boot ulang: pertama menang, fetcher tidak tertukar.
        expect(
          registerHutatsuPluginProductionFetcherAtBoot(
            hub,
            transport: (url, headers) async {
              transportCalls++;
              throw StateError('transport kedua tidak dipakai');
            },
          ),
          isFalse,
        );
        expect(transportCalls, 0);
      },
    );

    test(
      'registrasi produksi tanpa transport suntikan '
      'terbentuk nol jaringan',
      () {
        final hub = HutatsuPluginIndexHub(
          contextProvider: () => HutatsuPluginGateContext(
            identityLoaded: false,
            isKids: true,
            isIncognito: false,
            adultToggle18: false,
            currentAppVersion: '2.3.7',
          ),
        );
        expect(
          registerHutatsuPluginProductionFetcherAtBoot(hub),
          isTrue,
        );
        expect(hub.communityInstaller, isNotNull);
        expect(hub.communityLoader, isNull);
      },
    );

    test(
      'gate Kids/incognito/identitas belum termuat sesudah '
      'registrasi boot nol fetch dan tidak terpasang',
      () async {
        var transportCalls = 0;
        var identityLoaded = true;
        var isKids = false;
        var isIncognito = false;
        final hub = HutatsuPluginIndexHub(
          contextProvider: () => HutatsuPluginGateContext(
            identityLoaded: identityLoaded,
            isKids: isKids,
            isIncognito: isIncognito,
            adultToggle18: false,
            currentAppVersion: '2.3.7',
          ),
        );
        expect(
          registerHutatsuPluginProductionFetcherAtBoot(
            hub,
            transport: (url, headers) async {
              transportCalls++;
              throw StateError('gate tertutup nol jaringan');
            },
          ),
          isTrue,
        );
        final candidate = _candidate();
        final confirmation =
            HutatsuPluginInstallConfirmation.fromDisplayedCandidate(
              candidate,
              unverifiedAcknowledged: true,
            );

        for (final gate in <void Function()>[
          () {
            identityLoaded = true;
            isKids = true;
            isIncognito = false;
          },
          () {
            identityLoaded = true;
            isKids = false;
            isIncognito = true;
          },
          () {
            identityLoaded = false;
            isKids = false;
            isIncognito = false;
          },
        ]) {
          gate();
          final result = await hub.communityInstaller!(
            candidate,
            confirmation,
          );
          expect(result.isInstalled, isFalse);
        }
        expect(transportCalls, 0);
      },
    );

    test(
      'fetcher yang sudah terdaftar tidak ditimpa '
      'registrasi boot',
      () {
        final hub = HutatsuPluginIndexHub(
          contextProvider: () => HutatsuPluginGateContext(
            identityLoaded: true,
            isKids: false,
            isIncognito: false,
            adultToggle18: false,
            currentAppVersion: '2.3.7',
          ),
        );
        expect(
          hub.registerCommunityBytesFetcher((candidate) async {
            throw StateError('fetcher manual');
          }),
          isTrue,
        );
        expect(
          registerHutatsuPluginProductionFetcherAtBoot(hub),
          isFalse,
        );
        expect(hub.community.hasInstaller, isTrue);
      },
    );

    test(
      'jalur boot memanggil registrasi tepat sekali '
      'sesudah profil termuat',
      () {
        final app = File(
          'lib/core/boot/hutatsu_app.dart',
        ).readAsStringSync();
        const call =
            'registerHutatsuPluginProductionFetcherAtBoot(';
        expect(call.allMatches(app).length, 1);
        expect(
          app.indexOf(call),
          greaterThan(app.indexOf('loadForUser(')),
        );
        // Registrasi boot tidak memuat katalog dan tidak
        // menunggu fetch: fungsi wiring sinkron tanpa load.
        final wiring = File(
          'lib/features/sources/'
          'hutatsu_plugin_boot_registration.dart',
        ).readAsStringSync();
        final bootFn = wiring.substring(
          wiring.indexOf(
            'bool registerHutatsuPluginProductionFetcherAtBoot',
          ),
        );
        expect(bootFn.contains('await'), isFalse);
        expect(bootFn.contains('.load('), isFalse);
      },
    );
  });
}
