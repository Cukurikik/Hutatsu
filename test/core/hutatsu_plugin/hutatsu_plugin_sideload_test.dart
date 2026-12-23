import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/core/hutatsu_plugin/sideload/hutatsu_plugin_sideload_io.dart';

final artifactBytes = utf8.encode('artefak-sideload-fixture');
final entryBytes = utf8.encode(
  jsonEncode({
    'id': 'contoh.player',
    'version': '1.2.3',
    'kind': 'player',
    'runtime': 'declarative',
    'hooks': ['playbackProvide'],
    'provides': {'subtitle': true},
  }),
);

Map<String, dynamic> manifestJson({
  String id = 'contoh.player',
  String? sha256,
  bool nsfw = false,
  Map<String, dynamic> extra = const {},
}) {
  return {
    'schemaVersion': 1,
    'id': id,
    'name': 'Contoh Player',
    'version': '1.2.3',
    'kind': 'player',
    'capabilities': ['playbackProvide', 'networkFetch'],
    'entry': 'https://plugins.example.com/player/entry.json',
    'artifact': 'https://cdn.example.com/player.zip',
    'sha256': sha256 ?? hutatsuPluginSha256Hex(artifactBytes),
    'entrySha256': hutatsuPluginSha256Hex(entryBytes),
    'nsfw': nsfw,
    'minAppVersion': '2.3.0',
    ...extra,
  };
}

Map<String, dynamic> fileEntry(
  String path,
  List<int> bytes, {
  String? sha256,
  String? base64,
}) {
  return {
    'path': path,
    'sha256': sha256 ?? hutatsuPluginSha256Hex(bytes),
    'base64': base64 ?? base64Encode(bytes),
  };
}

List<int> bundleBytes({
  Map<String, dynamic>? manifest,
  List<int>? artifact,
  List<int>? entry,
  List<Map<String, dynamic>>? files,
  Map<String, dynamic> extra = const {},
  Object? bundleVersion = 1,
}) {
  final manifestRaw = utf8.encode(jsonEncode(manifest ?? manifestJson()));
  return utf8.encode(
    jsonEncode({
      'bundleVersion': bundleVersion,
      'files': files ??
          [
            fileEntry('manifest.json', manifestRaw),
            fileEntry('artifact.bin', artifact ?? artifactBytes),
            fileEntry('entry.json', entry ?? entryBytes),
          ],
      ...extra,
    }),
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  Set<HutatsuPluginCapability> approved = const {
    HutatsuPluginCapability.networkFetch,
  },
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: approved,
  );
}

HutatsuPluginSideloadInspectResult inspect(
  List<int> bytes, {
  HutatsuPluginGateContext? ctx,
  String fileName = 'contoh.hplugin.json',
}) {
  return hutatsuPluginSideloadInspect(
    context: ctx ?? context(),
    fileName: fileName,
    bundleBytes: bytes,
  );
}

HutatsuPluginSideloadPreview previewOk([List<int>? bytes]) {
  final result = inspect(bytes ?? bundleBytes());
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return result.preview!;
}

HutatsuPluginSideloadConsent consent(
  HutatsuPluginSideloadPreview preview, {
  bool warning = true,
  bool explicit = true,
  String? expectedHash,
  bool useExpectedHash = true,
  HutatsuPluginConsentBinding? binding,
  bool useBinding = true,
  HutatsuPluginSideloadPin? existingPin,
  bool allowRepin = false,
}) {
  return HutatsuPluginSideloadConsent(
    warningAcknowledged: warning,
    explicitConsent: explicit,
    expectedArtifactSha256: useExpectedHash
        ? (expectedHash ?? preview.manifest.sha256)
        : null,
    consentBinding: useBinding
        ? (binding ??
            HutatsuPluginConsentBinding.fromManifest(preview.manifest))
        : null,
    existingPin: existingPin,
    allowRepin: allowRepin,
  );
}

void main() {
  group('inspect bundle sah', () {
    test('preview memuat manifest, byte, dan pin kandidat', () {
      final preview = previewOk();
      expect(preview.manifest.id, 'contoh.player');
      expect(preview.artifactBytes, artifactBytes);
      expect(preview.entryBytes, entryBytes);
      expect(
        preview.pinCandidate.artifactSha256,
        preview.manifest.sha256,
      );
      expect(
        preview.pinCandidate.entrySha256,
        hutatsuPluginSha256Hex(entryBytes),
      );
      expect(preview.fileName, 'contoh.hplugin.json');
    });

    test('byte preview tidak bisa diubah dan salinan defensif', () {
      final source = bundleBytes();
      final preview = previewOk(source);
      source[0] = 0;
      expect(
        () => preview.artifactBytes[0] = 0,
        throwsUnsupportedError,
      );
      expect(preview.artifactBytes, artifactBytes);
    });
  });

  group('gate konteks sebelum parse', () {
    test('incognito/identitas menolak bundle rusak sekalipun',
        () {
      final rusak = utf8.encode('bukan json');
      // Konteks umur tidak lagi memblokir seam: bundle rusak
      // ditolak karena isinya, bundle sah lolos inspect.
      expect(
        inspect(rusak, ctx: context(isKids: true)).reject,
        HutatsuPluginSideloadReject.bundleNotJsonObject,
      );
      expect(inspect(bundleBytes(), ctx: context(isKids: true)).isOk,
          isTrue);
      expect(
        inspect(rusak, ctx: context(isIncognito: true)).reject,
        HutatsuPluginSideloadReject.incognito,
      );
      expect(
        inspect(rusak, ctx: context(identityLoaded: false)).reject,
        HutatsuPluginSideloadReject.identityNotLoaded,
      );
    });

    test('nama berkas path traversal ditolak', () {
      for (final name in [
        '../evil.json',
        '/tmp/evil.json',
        r'..\evil.json',
        'a/b.json',
        '',
        'nama\u202Ejson',
      ]) {
        expect(
          inspect(bundleBytes(), fileName: name).reject,
          HutatsuPluginSideloadReject.badFileName,
          reason: name,
        );
      }
    });
  });

  group('struktur bundle rusak', () {
    test('kosong, bukan UTF-8, bukan JSON, byte invalid', () {
      expect(
        inspect(const []).reject,
        HutatsuPluginSideloadReject.bundleEmpty,
      );
      expect(
        inspect(const [0xff, 0xfe]).reject,
        HutatsuPluginSideloadReject.bundleNotUtf8,
      );
      expect(
        inspect(utf8.encode('[1,2]')).reject,
        HutatsuPluginSideloadReject.bundleNotJsonObject,
      );
      expect(
        inspect(const [256]).reject,
        HutatsuPluginSideloadReject.bundleInvalidBytes,
      );
    });

    test('bundle oversize ditolak sebelum parse', () {
      final big = List<int>.filled(
        hutatsuPluginSideloadBundleMaxBytes + 1,
        0x20,
      );
      expect(
        inspect(big).reject,
        HutatsuPluginSideloadReject.bundleTooLarge,
      );
    });

    test('kunci ganda, field kredensial, field asing, versi salah',
        () {
      expect(
        inspect(
          utf8.encode(
            '{"bundleVersion":1,"bundleVersion":1,"files":[]}',
          ),
        ).reject,
        HutatsuPluginSideloadReject.duplicateKey,
      );
      expect(
        inspect(bundleBytes(extra: {'apiToken': 'x'})).reject,
        HutatsuPluginSideloadReject.credentialField,
      );
      expect(
        inspect(bundleBytes(extra: {'catatan': 'x'})).reject,
        HutatsuPluginSideloadReject.unknownField,
      );
      expect(
        inspect(bundleBytes(bundleVersion: 2)).reject,
        HutatsuPluginSideloadReject.badBundleVersion,
      );
      expect(
        inspect(bundleBytes(bundleVersion: '1')).reject,
        HutatsuPluginSideloadReject.badBundleVersion,
      );
    });

    test('path traversal/absolut/backslash/drive ditolak', () {
      final manifestRaw = utf8.encode(jsonEncode(manifestJson()));
      for (final path in [
        '../manifest.json',
        '/manifest.json',
        r'..\manifest.json',
        'C:/manifest.json',
        'sub/manifest.json',
        './manifest.json',
      ]) {
        final bytes = bundleBytes(
          files: [
            fileEntry(path, manifestRaw),
            fileEntry('artifact.bin', artifactBytes),
            fileEntry('entry.json', entryBytes),
          ],
        );
        expect(
          inspect(bytes).reject,
          HutatsuPluginSideloadReject.badPath,
          reason: path,
        );
      }
    });

    test('path asing, ganda, dan berkas kurang ditolak', () {
      final manifestRaw = utf8.encode(jsonEncode(manifestJson()));
      expect(
        inspect(
          bundleBytes(
            files: [
              fileEntry('manifest.json', manifestRaw),
              fileEntry('artifact.bin', artifactBytes),
              fileEntry('payload.js', entryBytes),
            ],
          ),
        ).reject,
        HutatsuPluginSideloadReject.unexpectedPath,
      );
      expect(
        inspect(
          bundleBytes(
            files: [
              fileEntry('manifest.json', manifestRaw),
              fileEntry('manifest.json', manifestRaw),
              fileEntry('entry.json', entryBytes),
            ],
          ),
        ).reject,
        HutatsuPluginSideloadReject.duplicatePath,
      );
      expect(
        inspect(
          bundleBytes(
            files: [
              fileEntry('manifest.json', manifestRaw),
              fileEntry('artifact.bin', artifactBytes),
            ],
          ),
        ).reject,
        HutatsuPluginSideloadReject.badFiles,
      );
    });

    test('base64 rusak/non-kanonik dan hash berkas tidak cocok', () {
      final manifestRaw = utf8.encode(jsonEncode(manifestJson()));
      List<int> withArtifact(Map<String, dynamic> artifactEntry) {
        return bundleBytes(
          files: [
            fileEntry('manifest.json', manifestRaw),
            artifactEntry,
            fileEntry('entry.json', entryBytes),
          ],
        );
      }

      expect(
        inspect(
          withArtifact(
            fileEntry('artifact.bin', artifactBytes, base64: '!!!'),
          ),
        ).reject,
        HutatsuPluginSideloadReject.badBase64,
      );
      // Whitespace di base64 tidak kanonik.
      final spaced = base64Encode(artifactBytes);
      expect(
        inspect(
          withArtifact(
            fileEntry(
              'artifact.bin',
              artifactBytes,
              base64: '${spaced.substring(0, 4)} ${spaced.substring(4)}',
            ),
          ),
        ).reject,
        HutatsuPluginSideloadReject.badBase64,
      );
      expect(
        inspect(
          withArtifact(
            fileEntry(
              'artifact.bin',
              artifactBytes,
              sha256: 'b' * 64,
            ),
          ),
        ).reject,
        HutatsuPluginSideloadReject.fileHashMismatch,
      );
      expect(
        inspect(
          withArtifact(
            fileEntry('artifact.bin', artifactBytes, sha256: 'xyz'),
          ),
        ).reject,
        HutatsuPluginSideloadReject.fileHashMalformed,
      );
    });

    test('berkas oversize ditolak dari panjang base64', () {
      final manifestRaw = utf8.encode(jsonEncode(manifestJson()));
      final hugeEntry = List<int>.filled(
        hutatsuPluginSideloadEntryMaxBytes + 1,
        0x61,
      );
      final bytes = bundleBytes(
        files: [
          fileEntry('manifest.json', manifestRaw),
          fileEntry('artifact.bin', artifactBytes),
          fileEntry('entry.json', hugeEntry),
        ],
      );
      expect(
        inspect(bytes).reject,
        HutatsuPluginSideloadReject.fileTooLarge,
      );
    });

    test('manifest rusak dan hash artefak beda manifest ditolak', () {
      final official = inspect(
        bundleBytes(manifest: manifestJson(id: 'hutatsu.player')),
      );
      expect(
        official.reject,
        HutatsuPluginSideloadReject.manifestInvalid,
      );
      expect(
        official.manifestReject,
        HutatsuPluginManifestReject.badId,
      );
      expect(
        inspect(
          bundleBytes(manifest: manifestJson(sha256: 'c' * 64)),
        ).reject,
        HutatsuPluginSideloadReject.artifactHashMismatch,
      );
      final credentialManifest = inspect(
        bundleBytes(
          manifest: manifestJson(extra: {'password': 'x'}),
        ),
      );
      expect(
        credentialManifest.reject,
        HutatsuPluginSideloadReject.manifestInvalid,
      );
      expect(
        credentialManifest.manifestReject,
        HutatsuPluginManifestReject.credentialField,
      );
    });
  });

  group('identitas entry', () {
    List<int> entryBundle(Map<String, dynamic> entry) {
      return bundleBytes(entry: utf8.encode(jsonEncode(entry)));
    }

    test('id/versi/kind beda manifest ditolak', () {
      for (final entry in [
        {'id': 'lain.player', 'version': '1.2.3'},
        {'id': 'contoh.player', 'version': '9.9.9'},
        {
          'id': 'contoh.player',
          'version': '1.2.3',
          'kind': 'reader',
        },
        {'version': '1.2.3'},
      ]) {
        expect(
          inspect(entryBundle(entry)).reject,
          HutatsuPluginSideloadReject.entryIdentityMismatch,
          reason: '$entry',
        );
      }
    });

    test('runtime non-deklaratif dan hooks melebihi manifest', () {
      expect(
        inspect(
          entryBundle({
            'id': 'contoh.player',
            'version': '1.2.3',
            'runtime': 'js',
          }),
        ).reject,
        HutatsuPluginSideloadReject.entryRuntimeNotDeclarative,
      );
      expect(
        inspect(
          entryBundle({
            'id': 'contoh.player',
            'version': '1.2.3',
            'runtime': 'declarative',
            'hooks': ['networkFetch', 'downloadWrite'],
          }),
        ).reject,
        HutatsuPluginSideloadReject.entryHooksNotSubset,
      );
      expect(
        inspect(
          entryBundle({
            'id': 'contoh.player',
            'version': '1.2.3',
            'hooks': ['playbackProvide', 'playbackProvide'],
          }),
        ).reject,
        HutatsuPluginSideloadReject.entryHooksNotSubset,
      );
    });

    test('entry bukan JSON / kredensial ditolak', () {
      expect(
        inspect(bundleBytes(entry: utf8.encode('[]'))).reject,
        HutatsuPluginSideloadReject.entryNotJsonObject,
      );
      expect(
        inspect(
          entryBundle({
            'id': 'contoh.player',
            'version': '1.2.3',
            'authToken': 'x',
          }),
        ).reject,
        HutatsuPluginSideloadReject.credentialField,
      );
    });
  });

  group('prepare + gate + pin TOFU', () {
    test('sah pertama kali: paket siap, pin firstUse', () {
      final preview = previewOk();
      final result = hutatsuPluginSideloadPrepare(
        context: context(),
        preview: preview,
        consent: consent(preview),
      );
      expect(result.isOk, isTrue, reason: '${result.message}');
      expect(
        result.package!.pinVerdict,
        HutatsuPluginSideloadPinVerdict.firstUse,
      );
      expect(result.package!.source, HutatsuPluginSource.manualSideload);
      expect(result.package!.artifactBytes, artifactBytes);
    });

    test('pin sama lolos, pin beda ditolak, re-pin eksplisit lolos',
        () {
      final preview = previewOk();
      final same = hutatsuPluginSideloadPrepare(
        context: context(),
        preview: preview,
        consent: consent(preview, existingPin: preview.pinCandidate),
      );
      expect(
        same.package!.pinVerdict,
        HutatsuPluginSideloadPinVerdict.matchesPin,
      );

      final otherPin = HutatsuPluginSideloadPin(
        pluginId: 'contoh.player',
        manifestSha256: 'd' * 64,
        artifactSha256: 'd' * 64,
        entrySha256: 'd' * 64,
      );
      final changed = hutatsuPluginSideloadPrepare(
        context: context(),
        preview: preview,
        consent: consent(preview, existingPin: otherPin),
      );
      expect(changed.reject, HutatsuPluginSideloadReject.pinMismatch);

      final repinned = hutatsuPluginSideloadPrepare(
        context: context(),
        preview: preview,
        consent: consent(
          preview,
          existingPin: otherPin,
          allowRepin: true,
        ),
      );
      expect(repinned.isOk, isTrue);
      expect(
        repinned.package!.pinVerdict,
        HutatsuPluginSideloadPinVerdict.pinMismatch,
      );
    });

    test('tanpa peringatan/consent/hash eksplisit gate menolak', () {
      final preview = previewOk();
      for (final c in [
        consent(preview, warning: false),
        consent(preview, explicit: false),
        consent(preview, useExpectedHash: false),
        consent(preview, expectedHash: 'e' * 64),
        consent(preview, useBinding: false),
      ]) {
        final result = hutatsuPluginSideloadPrepare(
          context: context(),
          preview: preview,
          consent: c,
        );
        expect(result.isOk, isFalse);
        expect(
          result.reject,
          HutatsuPluginSideloadReject.gateRejected,
        );
        expect(result.gateResult!.isAllowed, isFalse);
      }
    });

    test('kemampuan sensitif belum disetujui dan NSFW tanpa toggle',
        () {
      final preview = previewOk();
      final noApproval = hutatsuPluginSideloadPrepare(
        context: context(approved: const {}),
        preview: preview,
        consent: consent(preview),
      );
      expect(
        noApproval.gateResult!.decision,
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );

      final nsfwPreview = previewOk(
        bundleBytes(manifest: manifestJson(nsfw: true)),
      );
      final nsfw = hutatsuPluginSideloadPrepare(
        context: context(),
        preview: nsfwPreview,
        consent: consent(nsfwPreview),
      );
      expect(
        nsfw.gateResult!.decision,
        HutatsuPluginGateDecision.nsfwNeedsAdultToggle,
      );
      final nsfwAllowed = hutatsuPluginSideloadPrepare(
        context: context(adultToggle18: true),
        preview: nsfwPreview,
        consent: consent(nsfwPreview),
      );
      expect(nsfwAllowed.isOk, isTrue);
    });

    test('pindah konteks sesudah preview tetap ditolak', () {
      final preview = previewOk();
      // Seam tidak lagi menolak konteks umur; gate fondasi
      // bersama masih menolaknya (residual stack).
      final kidsPrepare = hutatsuPluginSideloadPrepare(
        context: context(isKids: true),
        preview: preview,
        consent: consent(preview),
      );
      expect(
        kidsPrepare.reject,
        HutatsuPluginSideloadReject.gateRejected,
      );
      expect(
        kidsPrepare.gateResult!.decision,
        HutatsuPluginGateDecision.kidsProfile,
      );
      expect(
        hutatsuPluginSideloadPrepare(
          context: context(isIncognito: true),
          preview: preview,
          consent: consent(preview),
        ).reject,
        HutatsuPluginSideloadReject.incognito,
      );
    });

    test('pin JSON roundtrip ketat', () {
      final preview = previewOk();
      final parsed = HutatsuPluginSideloadPin.tryParseJson(
        preview.pinCandidate.toJson(),
      );
      expect(parsed!.matches(preview.pinCandidate), isTrue);
      for (final raw in [
        '{"pluginId":"contoh.player"}',
        '{"pluginId":"hutatsu.x","manifestSha256":"${'a' * 64}",'
            '"artifactSha256":"${'a' * 64}",'
            '"entrySha256":"${'a' * 64}"}',
        '{"pluginId":"contoh.player","manifestSha256":"xyz",'
            '"artifactSha256":"${'a' * 64}",'
            '"entrySha256":"${'a' * 64}","token":"x"}',
        'bukan json',
      ]) {
        expect(HutatsuPluginSideloadPin.tryParseJson(raw), isNull);
      }
    });
  });

  group('seam file picker', () {
    test('batal, oversize sebelum baca, dan sah', () async {
      final cancelled = await hutatsuPluginSideloadPickBundle(
        picker: () async => null,
      );
      expect(cancelled.cancelled, isTrue);

      var read = false;
      final tooLarge = await hutatsuPluginSideloadPickBundle(
        picker: () async => HutatsuPluginSideloadPickedFile(
          name: 'besar.json',
          length: () async =>
              hutatsuPluginSideloadBundleMaxBytes + 1,
          readBytes: () async {
            read = true;
            return const [];
          },
        ),
      );
      expect(
        tooLarge.reject,
        HutatsuPluginSideloadPickReject.tooLarge,
      );
      expect(read, isFalse);

      final bytes = bundleBytes();
      final picked = await hutatsuPluginSideloadPickBundle(
        picker: () async => HutatsuPluginSideloadPickedFile(
          name: 'contoh.hplugin.json',
          length: () async => bytes.length,
          readBytes: () async => bytes,
        ),
      );
      expect(picked.isPicked, isTrue);
      expect(inspect(picked.bundleBytes!).isOk, isTrue);
    });

    test('tumbuh sesudah cek ukuran dan error baca ditolak',
        () async {
      final grown = await hutatsuPluginSideloadPickBundle(
        picker: () async => HutatsuPluginSideloadPickedFile(
          name: 'tumbuh.json',
          length: () async => 10,
          readBytes: () async => List<int>.filled(
            hutatsuPluginSideloadBundleMaxBytes + 1,
            0x20,
          ),
        ),
      );
      expect(grown.reject, HutatsuPluginSideloadPickReject.tooLarge);

      final failed = await hutatsuPluginSideloadPickBundle(
        picker: () async => throw StateError('picker gagal'),
      );
      expect(
        failed.reject,
        HutatsuPluginSideloadPickReject.readFailed,
      );
    });
  });

  group('probe adversarial', () {
    test('binding manifest lain, pin plugin lain, kunci ganda entry',
        () {
      final preview = previewOk();
      final foreignBinding = HutatsuPluginConsentBinding(
        pluginId: 'lain.player',
        name: preview.manifest.name,
        author: preview.manifest.author,
        version: preview.manifest.version,
        minAppVersion: preview.manifest.minAppVersion,
        sha256: preview.manifest.sha256,
        entrySha256: preview.manifest.entrySha256,
        kind: preview.manifest.kind,
        capabilities: preview.manifest.capabilities,
        entryUrl: preview.manifest.entryUrl,
        artifactUrl: preview.manifest.artifactUrl,
        homepageUrl: preview.manifest.homepageUrl,
        nsfw: preview.manifest.nsfw,
      );
      final bound = hutatsuPluginSideloadPrepare(
        context: context(),
        preview: preview,
        consent: consent(preview, binding: foreignBinding),
      );
      expect(
        bound.gateResult!.decision,
        HutatsuPluginGateDecision.consentBindingMismatch,
      );

      final foreignPin = HutatsuPluginSideloadPin(
        pluginId: 'lain.player',
        manifestSha256: preview.pinCandidate.manifestSha256,
        artifactSha256: preview.pinCandidate.artifactSha256,
        entrySha256: preview.pinCandidate.entrySha256,
      );
      expect(
        hutatsuPluginSideloadPrepare(
          context: context(),
          preview: preview,
          consent: consent(preview, existingPin: foreignPin),
        ).reject,
        HutatsuPluginSideloadReject.pinMismatch,
      );

      final dupEntry = bundleBytes(
        entry: utf8.encode(
          '{"id":"contoh.player","id":"contoh.player",'
          '"version":"1.2.3"}',
        ),
      );
      expect(
        inspect(dupEntry).reject,
        HutatsuPluginSideloadReject.duplicateKey,
      );
      expect(
        inspect(bundleBytes(bundleVersion: true)).reject,
        HutatsuPluginSideloadReject.badBundleVersion,
      );
    });
  });
}
