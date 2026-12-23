import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hutatsu_plugin/'
    'hutatsu_plugin.dart';

// Pin siklus102 RB6: gate Kids seam install writer
// dicabut (owner hapus gate umur total). Konteks
// isKids:true dengan identitas termuat harus bisa
// pasang; identity/incognito/adultToggle18 tetap
// fail-closed.
void main() {
  test(
      'pin102 install writer tanpa gate Kids, '
      'identity/incognito/NSFW fail-closed utuh',
      () async {
    final tempDir = await Directory.systemTemp
        .createTemp('hutatsu_pin102_');
    Hive.init(tempDir.path);
    final box = await Hive.openBox<String>(
      'test_pin102',
    );
    try {
      var identityLoaded = true;
      var isIncognito = false;
      var adultToggle = false;
      HutatsuPluginGateContext context() =>
          HutatsuPluginGateContext(
            identityLoaded: identityLoaded,
            isKids: true,
            isIncognito: isIncognito,
            adultToggle18: adultToggle,
            currentAppVersion: '2.3.7',
            approvedCapabilities: const {
              HutatsuPluginCapability.networkFetch,
            },
          );
      HutatsuInstallStoreWriter writer() =>
          HutatsuInstallStoreWriter(
            store: HutatsuInstalledRecordStore(
              box,
              profileKeyProvider: () =>
                  'owner-a:default',
            ),
            contextProvider: context,
            profileKeyProvider: () =>
                'owner-a:default',
          );
      HutatsuInstallWriteRequest request({
        bool nsfw = false,
        String version = '1.0.0',
      }) {
        final entryBytes = utf8.encode(
          jsonEncode({
            'schemaVersion': 1,
            'runtime': 'declarative',
            'hooks': {
              'catalogProvide': {
                'endpoint':
                    'https://plugins.example.com/'
                        'catalog?page={page}',
              },
            },
          }),
        );
        final manifestBytes = utf8.encode(
          jsonEncode({
            'schemaVersion': 1,
            'id': 'contoh.resmi',
            'name': 'Contoh contoh.resmi',
            'version': version,
            'kind': 'extension',
            'capabilities': [
              'catalogProvide',
              'networkFetch',
            ],
            'entry':
                'https://plugins.example.com/'
                    'entry.json',
            'artifact':
                'https://cdn.example.com/'
                    'plugin.zip',
            'sha256': hutatsuPluginSha256Hex(
              utf8.encode(
                'artefak-contoh.resmi-$version',
              ),
            ),
            'entrySha256':
                hutatsuPluginSha256Hex(entryBytes),
            'nsfw': nsfw,
            'minAppVersion': '2.3.0',
          }),
        );
        final manifest = hutatsuPluginParseManifest(
          utf8.decode(manifestBytes),
        ).manifest!;
        return HutatsuInstallWriteRequest(
          manifestBytes: manifestBytes,
          entryBytes: entryBytes,
          entrySha256Pin:
              hutatsuPluginSha256Hex(entryBytes),
          provenance:
              HutatsuExtensionProvenance.official,
          enabledForProfile: true,
          consentBinding:
              HutatsuPluginConsentBinding
                  .fromManifest(manifest),
        );
      }

      final ok = await writer().install(request());
      expect(ok.isInstalled, isTrue,
          reason: 'isKids tidak boleh memblokir');
      isIncognito = true;
      expect(
        (await writer()
                .install(request(version: '2.0.0')))
            .decision,
        HutatsuInstallWriteDecision.blockedGate,
      );
      isIncognito = false;
      identityLoaded = false;
      expect(
        (await writer()
                .install(request(version: '2.0.0')))
            .decision,
        HutatsuInstallWriteDecision.blockedGate,
      );
      identityLoaded = true;
      expect(
        (await writer().install(
          request(nsfw: true, version: '2.0.0'),
        ))
            .decision,
        HutatsuInstallWriteDecision.rejectedNsfw,
      );
      adultToggle = true;
      expect(
        (await writer().install(
          request(nsfw: true, version: '2.0.0'),
        ))
            .isInstalled,
        isTrue,
      );
    } finally {
      await Hive.close();
      await tempDir.delete(recursive: true);
    }
  });
}
