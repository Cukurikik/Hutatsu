import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/extension_dex_loader.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/extension_package_resolver.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/extension_signed_index.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/time/clock.dart';

// Fixture bytes are our own deterministic zip-magic payloads; no
// third-party DEX/APK is downloaded or executed. The downloader,
// trust-info fetcher, and native loader are injected fakes.
List<int> fixtureApk(String marker) => <int>[
  0x50, 0x4B, 0x03, 0x04,
  ...utf8.encode('HUTATSU-MANAGED-EXT-$marker'),
];

String hashOf(List<int> bytes) => sha256.convert(bytes).toString();

final signerA = 'aa' * 32;
final signerB = 'bb' * 32;

void main() {
  late Directory dir;
  late DexTrustPinStore store;
  late List<int> nextBytes;
  late ApkTrustInfo? nextInfo;
  late int downloadCalls;
  late Uri? lastUrl;
  late int nativeCalls;
  late bool nativeOk;
  late List<DexTrustChallenge> challenges;
  late bool confirmAnswer;

  final clock = FakeClock(DateTime.utc(2026, 12, 19, 12));
  const adult = HutatsuExtDexLoadContext(
    identityLoaded: true,
    isKids: false,
    incognito: false,
    adultToggleOn: true,
  );

  HutatsuExtDexLoader loader({bool withNative = true}) => HutatsuExtDexLoader(
    baseDir: dir,
    pinStore: store,
    resolver: HutatsuExtPackageResolver('https://ext.example.test'),
    clock: clock,
    platform: const PlatformInfo.android(),
    downloader: (url, staging) async {
      downloadCalls++;
      lastUrl = url;
      await staging.writeAsBytes(nextBytes, flush: true);
    },
    trustInfoFetcher: (_) async => nextInfo,
    nativeLoader: withNative
        ? ({
            required identity,
            required file,
            required packageName,
            entryClassName,
          }) async {
            nativeCalls++;
            return nativeOk;
          }
        : null,
  );

  HutatsuExtSignedEntry entry({
    HutatsuExtPackageChannel channel = HutatsuExtPackageChannel.official,
    String version = '1.0.0',
    required List<int> bytes,
    bool? verified,
    bool nsfw = false,
    DateTime? quarantineUntil,
    int? size,
    String? sha,
  }) {
    final fileName = 'site-a-$version.apk';
    final prefix = channel == HutatsuExtPackageChannel.official
        ? 'ext-packages'
        : 'ext-quarantine';
    return HutatsuExtSignedEntry(
      channel: channel,
      siteId: 'site-a',
      version: version,
      fileName: fileName,
      sha256: sha ?? hashOf(bytes),
      size: size ?? bytes.length,
      nsfw: nsfw,
      key: '$prefix/${channel.name}/site-a/$version/$fileName',
      verified:
          verified ?? channel == HutatsuExtPackageChannel.official,
      quarantineUntil: channel == HutatsuExtPackageChannel.community
          ? quarantineUntil ?? DateTime.utc(2026, 12, 18)
          : quarantineUntil,
    );
  }

  ApkTrustInfo info(int code, List<String> signers) => ApkTrustInfo(
    packageName: 'com.example.sitea',
    code: code,
    signers: signers,
    permissions: const ['android.permission.INTERNET'],
  );

  File finalFile(String channel) =>
      File('${dir.path}/hutatsu_ext/$channel/site-a/site-a.apk');
  File stagingFile(String channel) =>
      File('${finalFile(channel).path}.part');

  Future<bool> confirm(DexTrustChallenge c) async {
    challenges.add(c);
    return confirmAnswer;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('hutatsu_ext_dex_');
    Hive.init(dir.path);
    final box = await Hive.openBox<dynamic>(
      'hutatsu_ext_dex_${DateTime.now().microsecondsSinceEpoch}',
    );
    store = DexTrustPinStore(
      box: box,
      mirrorFile: File('${dir.path}/dex_trust_pins.json'),
      clock: clock,
    );
    nextBytes = fixtureApk('V1');
    nextInfo = info(1, [signerA]);
    downloadCalls = 0;
    lastUrl = null;
    nativeCalls = 0;
    nativeOk = true;
    challenges = [];
    confirmAnswer = true;
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('konteks blokir total sebelum downloader dipanggil', () async {
    final cases = <(HutatsuExtDexLoadContext, HutatsuExtDexLoadReason)>[
      (
        const HutatsuExtDexLoadContext(
          identityLoaded: false,
          isKids: false,
          incognito: false,
          adultToggleOn: true,
        ),
        HutatsuExtDexLoadReason.identityNotLoaded,
      ),
      (
        const HutatsuExtDexLoadContext(
          identityLoaded: true,
          isKids: true,
          incognito: false,
          adultToggleOn: true,
        ),
        HutatsuExtDexLoadReason.kidsProfile,
      ),
      (
        const HutatsuExtDexLoadContext(
          identityLoaded: true,
          isKids: false,
          incognito: true,
          adultToggleOn: true,
        ),
        HutatsuExtDexLoadReason.incognito,
      ),
    ];
    for (final (context, reason) in cases) {
      final result = await loader().load(
        entry: entry(bytes: nextBytes),
        contextOf: () => context,
      );
      expect(result.status, HutatsuExtDexLoadStatus.rejected);
      expect(result.reason, reason);
    }
    expect(downloadCalls, 0);
    expect(nativeCalls, 0);
    expect(await finalFile('official').exists(), isFalse);
  });

  test('nsfw tanpa toggle 18+ blokir sebelum unduh', () async {
    final result = await loader().load(
      entry: entry(bytes: nextBytes, nsfw: true),
      contextOf: () => const HutatsuExtDexLoadContext(
        identityLoaded: true,
        isKids: false,
        incognito: false,
        adultToggleOn: false,
      ),
    );
    expect(result.status, HutatsuExtDexLoadStatus.rejected);
    expect(result.reason, HutatsuExtDexLoadReason.nsfwNotEnabled);
    expect(downloadCalls, 0);
  });

  test(
    'komunitas tanpa explicit/karantina/confirm ditolak, resmi tak '
    'verified dan komunitas mengaku verified ditolak',
    () async {
      final community = entry(
        channel: HutatsuExtPackageChannel.community,
        bytes: nextBytes,
      );
      var result = await loader().load(entry: community, contextOf: () => adult);
      expect(result.reason, HutatsuExtDexLoadReason.communityNotExplicit);

      result = await loader().load(
        entry: entry(
          channel: HutatsuExtPackageChannel.community,
          bytes: nextBytes,
          quarantineUntil: DateTime.utc(2026, 12, 26),
        ),
        contextOf: () => adult,
        userExplicitInstall: true,
        confirm: confirm,
      );
      expect(result.reason, HutatsuExtDexLoadReason.quarantineActive);

      result = await loader().load(
        entry: community,
        contextOf: () => adult,
        userExplicitInstall: true,
      );
      expect(result.reason, HutatsuExtDexLoadReason.confirmMissing);

      result = await loader().load(
        entry: entry(
          channel: HutatsuExtPackageChannel.community,
          bytes: nextBytes,
          verified: true,
        ),
        contextOf: () => adult,
        userExplicitInstall: true,
        confirm: confirm,
      );
      expect(
        result.reason,
        HutatsuExtDexLoadReason.communityClaimsVerified,
      );

      result = await loader().load(
        entry: entry(bytes: nextBytes, verified: false),
        contextOf: () => adult,
      );
      expect(result.reason, HutatsuExtDexLoadReason.officialNotVerified);
      expect(downloadCalls, 0);
      expect(nativeCalls, 0);
    },
  );

  test('resmi first install diam-diam indexVerified', () async {
    final result = await loader().load(
      entry: entry(bytes: nextBytes),
      contextOf: () => adult,
    );
    expect(result.status, HutatsuExtDexLoadStatus.loaded);
    expect(result.identity, 'hutatsu:official:site-a');
    expect(result.packageName, 'com.example.sitea');
    expect(result.pin?.origin, DexTrustOrigin.indexVerified);
    expect(result.pin?.hash, hashOf(nextBytes));
    expect(challenges, isEmpty);
    expect(nativeCalls, 1);
    expect(
      lastUrl.toString(),
      'https://ext.example.test/ext-packages/official/site-a/1.0.0/'
      'site-a-1.0.0.apk',
    );
    expect(await finalFile('official').readAsBytes(), nextBytes);
    final mirror = await File('${dir.path}/dex_trust_pins.json')
        .readAsString();
    expect(mirror, contains('hutatsu:official:site-a'));
    expect(mirror, contains(hashOf(nextBytes)));
  });

  test(
    'komunitas first install butuh confirm: tolak tidak swap, '
    'terima termuat tofu',
    () async {
      final community = entry(
        channel: HutatsuExtPackageChannel.community,
        bytes: nextBytes,
      );
      confirmAnswer = false;
      var result = await loader().load(
        entry: community,
        contextOf: () => adult,
        userExplicitInstall: true,
        confirm: confirm,
      );
      expect(result.status, HutatsuExtDexLoadStatus.rejected);
      expect(result.reason, HutatsuExtDexLoadReason.dexGateRefused);
      expect(result.dexReason, DexTrustReason.firstInstall);
      expect(challenges.single.ecosystem, DexEcosystem.hutatsu);
      expect(await finalFile('community').exists(), isFalse);
      expect(await store.pinFor('hutatsu:community:site-a'), isNull);
      expect(nativeCalls, 0);

      confirmAnswer = true;
      result = await loader().load(
        entry: community,
        contextOf: () => adult,
        userExplicitInstall: true,
        confirm: confirm,
      );
      expect(result.status, HutatsuExtDexLoadStatus.loaded);
      expect(result.pin?.origin, DexTrustOrigin.tofu);
      expect(await finalFile('community').readAsBytes(), nextBytes);
    },
  );

  test('ukuran dan hash mismatch: staging dibuang, pin tak berubah',
      () async {
    var result = await loader().load(
      entry: entry(bytes: nextBytes, size: nextBytes.length + 1),
      contextOf: () => adult,
    );
    expect(result.status, HutatsuExtDexLoadStatus.rejected);
    expect(result.reason, HutatsuExtDexLoadReason.sizeMismatch);
    expect(await stagingFile('official').exists(), isFalse);
    expect(await store.pinFor('hutatsu:official:site-a'), isNull);

    final other = fixtureApk('XX');
    expect(other.length, nextBytes.length);
    result = await loader().load(
      entry: entry(bytes: nextBytes, sha: hashOf(other)),
      contextOf: () => adult,
    );
    expect(result.status, HutatsuExtDexLoadStatus.rejected);
    expect(result.reason, HutatsuExtDexLoadReason.hashMismatch);
    expect(await stagingFile('official').exists(), isFalse);
    expect(await finalFile('official').exists(), isFalse);
    expect(await store.pinFor('hutatsu:official:site-a'), isNull);
    expect(nativeCalls, 0);
  });

  test('trustInfo null fail-closed unreadable', () async {
    nextInfo = null;
    final result = await loader().load(
      entry: entry(bytes: nextBytes),
      contextOf: () => adult,
    );
    expect(result.status, HutatsuExtDexLoadStatus.rejected);
    expect(result.dexReason, DexTrustReason.unreadable);
    expect(await finalFile('official').exists(), isFalse);
    expect(await store.pinFor('hutatsu:official:site-a'), isNull);
  });

  test('update resmi signer sama allow diam-diam', () async {
    await loader().load(entry: entry(bytes: nextBytes), contextOf: () => adult);
    nextBytes = fixtureApk('V2');
    nextInfo = info(2, [signerA]);
    final result = await loader().load(
      entry: entry(version: '2.0.0', bytes: nextBytes),
      contextOf: () => adult,
    );
    expect(result.status, HutatsuExtDexLoadStatus.loaded);
    expect(result.pin?.code, 2);
    expect(result.pin?.hash, hashOf(nextBytes));
    expect(challenges, isEmpty);
    expect(await finalFile('official').readAsBytes(), nextBytes);
  });

  test('signer berubah tanpa confirm: file+pin lama utuh', () async {
    final v1 = nextBytes;
    await loader().load(entry: entry(bytes: v1), contextOf: () => adult);
    nextBytes = fixtureApk('V2');
    nextInfo = info(2, [signerB]);
    final result = await loader().load(
      entry: entry(version: '2.0.0', bytes: nextBytes),
      contextOf: () => adult,
    );
    expect(result.status, HutatsuExtDexLoadStatus.rejected);
    expect(result.dexReason, DexTrustReason.signerChanged);
    expect(await finalFile('official').readAsBytes(), v1);
    final pin = await store.pinFor('hutatsu:official:site-a');
    expect(pin?.hash, hashOf(v1));
    expect(pin?.code, 1);
    expect(pin?.signers, [signerA]);
  });

  test('downgrade ditolak gerbang, versi lama utuh', () async {
    nextBytes = fixtureApk('V2');
    nextInfo = info(2, [signerA]);
    await loader().load(
      entry: entry(version: '2.0.0', bytes: nextBytes),
      contextOf: () => adult,
    );
    final v2 = nextBytes;
    nextBytes = fixtureApk('V1');
    nextInfo = info(1, [signerA]);
    final result = await loader().load(
      entry: entry(bytes: nextBytes),
      contextOf: () => adult,
    );
    expect(result.status, HutatsuExtDexLoadStatus.rejected);
    expect(result.dexReason, DexTrustReason.downgrade);
    expect(await finalFile('official').readAsBytes(), v2);
    expect((await store.pinFor('hutatsu:official:site-a'))?.code, 2);
  });

  test(
    'native load gagal update: rollback file+pin+mirror lama',
    () async {
      final v1 = nextBytes;
      await loader().load(entry: entry(bytes: v1), contextOf: () => adult);
      nextBytes = fixtureApk('V2');
      nextInfo = info(2, [signerA]);
      nativeOk = false;
      final result = await loader().load(
        entry: entry(version: '2.0.0', bytes: nextBytes),
        contextOf: () => adult,
      );
      expect(result.status, HutatsuExtDexLoadStatus.rolledBack);
      expect(result.reason, HutatsuExtDexLoadReason.nativeLoadFailed);
      expect(await finalFile('official').readAsBytes(), v1);
      final pin = await store.pinFor('hutatsu:official:site-a');
      expect(pin?.hash, hashOf(v1));
      expect(pin?.code, 1);
      final mirror = await File('${dir.path}/dex_trust_pins.json')
          .readAsString();
      expect(mirror, contains(hashOf(v1)));
      expect(mirror, isNot(contains(hashOf(nextBytes))));
    },
  );

  test('native load gagal instal pertama: tidak ada file/pin sisa',
      () async {
    nativeOk = false;
    final result = await loader().load(
      entry: entry(bytes: nextBytes),
      contextOf: () => adult,
    );
    expect(result.status, HutatsuExtDexLoadStatus.rolledBack);
    expect(await finalFile('official').exists(), isFalse);
    expect(await store.pinFor('hutatsu:official:site-a'), isNull);
  });

  test('no-op versi+hash sama tanpa unduh', () async {
    final e = entry(bytes: nextBytes);
    await loader().load(entry: e, contextOf: () => adult);
    downloadCalls = 0;
    nativeCalls = 0;
    final result = await loader().load(entry: e, contextOf: () => adult);
    expect(result.status, HutatsuExtDexLoadStatus.noOp);
    expect(result.pin?.hash, hashOf(nextBytes));
    expect(downloadCalls, 0);
    expect(nativeCalls, 0);
  });

  test(
    'update komunitas hash berubah signer sama tetap butuh confirm',
    () async {
      await loader().load(
        entry: entry(
          channel: HutatsuExtPackageChannel.community,
          bytes: nextBytes,
        ),
        contextOf: () => adult,
        userExplicitInstall: true,
        confirm: confirm,
      );
      final v1 = nextBytes;
      nextBytes = fixtureApk('V2');
      nextInfo = info(2, [signerA]);
      confirmAnswer = false;
      final result = await loader().load(
        entry: entry(
          channel: HutatsuExtPackageChannel.community,
          version: '2.0.0',
          bytes: nextBytes,
        ),
        contextOf: () => adult,
        userExplicitInstall: true,
        confirm: confirm,
      );
      expect(result.status, HutatsuExtDexLoadStatus.rejected);
      expect(result.dexReason, DexTrustReason.hashChangedUpdate);
      expect(await finalFile('community').readAsBytes(), v1);
      expect(
        (await store.pinFor('hutatsu:community:site-a'))?.hash,
        hashOf(v1),
      );
    },
  );

  test('non-Android loader bawaan menolak jujur sebelum unduh', () async {
    final iosLoader = HutatsuExtDexLoader(
      baseDir: dir,
      pinStore: store,
      resolver: HutatsuExtPackageResolver('https://ext.example.test'),
      clock: clock,
      platform: const PlatformInfo.ios(),
      downloader: (url, staging) async {
        downloadCalls++;
        await staging.writeAsBytes(nextBytes, flush: true);
      },
      trustInfoFetcher: (_) async => nextInfo,
    );
    final result = await iosLoader.load(
      entry: entry(bytes: nextBytes),
      contextOf: () => adult,
    );
    expect(result.status, HutatsuExtDexLoadStatus.rejected);
    expect(result.reason, HutatsuExtDexLoadReason.unsupportedPlatform);
    expect(downloadCalls, 0);
  });

  test('flip ke Kids di tengah unduh membatalkan sebelum swap', () async {
    var calls = 0;
    final result = await loader().load(
      entry: entry(bytes: nextBytes),
      contextOf: () {
        calls++;
        return calls == 1
            ? adult
            : const HutatsuExtDexLoadContext(
                identityLoaded: true,
                isKids: true,
                incognito: false,
                adultToggleOn: true,
              );
      },
    );
    expect(result.status, HutatsuExtDexLoadStatus.rejected);
    expect(result.reason, HutatsuExtDexLoadReason.kidsProfile);
    expect(downloadCalls, 1);
    expect(nativeCalls, 0);
    expect(await finalFile('official').exists(), isFalse);
    expect(await stagingFile('official').exists(), isFalse);
    expect(await store.pinFor('hutatsu:official:site-a'), isNull);
  });

  test('entry key tidak konsisten ditolak sebelum unduh', () async {
    final good = entry(bytes: nextBytes);
    final forged = HutatsuExtSignedEntry(
      channel: good.channel,
      siteId: good.siteId,
      version: good.version,
      fileName: good.fileName,
      sha256: good.sha256,
      size: good.size,
      nsfw: good.nsfw,
      key: 'ext-packages/official/site-a/9.9.9/other.apk',
      verified: good.verified,
      quarantineUntil: good.quarantineUntil,
    );
    final result = await loader().load(entry: forged, contextOf: () => adult);
    expect(result.status, HutatsuExtDexLoadStatus.rejected);
    expect(result.reason, HutatsuExtDexLoadReason.invalidEntry);
    expect(downloadCalls, 0);
    expect(nativeCalls, 0);
  });
}
