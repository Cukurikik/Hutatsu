/// Loader DEX in-process Ekstensi Terkelola (R2.3).
///
/// Paket resmi per-situs adalah APK apa adanya dari R2 yang index-nya
/// bertanda tangan Ed25519 (R2.2): hash di index bertanda tangan adalah
/// bukti asal, jadi instal pertama resmi boleh diam-diam
/// (`indexVerified`) dan update latar berjalan tanpa dialog selama
/// penandatangan konsisten. Paket komunitas tidak pernah otomatis:
/// user memilih sendiri (`userExplicitInstall`), label belum
/// terverifikasi (`verified:false`), karantina harus sudah lewat, dan
/// hash index hanya konsistensi unduhan — instal pertama dan setiap
/// update yang mengubah hash butuh konfirmasi eksplisit lewat gerbang
/// DEX. Semua jalur melewati gerbang yang sama ([verifyStagedHutatsuApk]
/// + pin + cermin native); loader Kotlin menghitung ulang hash tepat
/// sebelum classloader. Gagal muat = rollback satu versi (file + pin
/// lama utuh).
///
/// iOS/non-Android tidak bisa dynamic code loading: loader bawaan
/// menolak jujur sebelum unduh, tidak mengklaim jalan. Log hanya
/// ekosistem+reason lewat gerbang; judul/URL/hash tidak pernah masuk
/// log atau hasil.
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import '../dexgate/dex_install.dart';
import '../dexgate/dex_trust.dart';
import '../platform/platform_info.dart';
import '../time/clock.dart';
import 'extension_package_resolver.dart';
import 'extension_signed_index.dart';

/// Unduh [url] ke file staging. Implementasi bawaan memakai
/// [downloadDexFileCapped] (https publik saja, cap aliran); test
/// menyuntikkan penulis fixture sendiri.
typedef HutatsuExtDexDownloader =
    Future<void> Function(Uri url, File staging);

/// Muat DEX dari file final yang sudah terpin + tercermin. `true` =
/// termuat; `false`/throw = gagal dan pemanggil me-rollback file+pin.
typedef HutatsuExtDexNativeLoader =
    Future<bool> Function({
      required String identity,
      required File file,
      required String packageName,
      String? entryClassName,
    });

/// Konteks profil saat loader dievaluasi. Identitas belum termuat,
/// Kids, dan incognito memblokir total sebelum network/parse file.
class HutatsuExtDexLoadContext {
  const HutatsuExtDexLoadContext({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.adultToggleOn,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;

  /// Toggle 18+ eksplisit profil dewasa; wajib untuk entry nsfw.
  final bool adultToggleOn;
}

enum HutatsuExtDexLoadStatus { loaded, noOp, rolledBack, rejected }

enum HutatsuExtDexLoadReason {
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNotEnabled,
  officialNotVerified,
  communityClaimsVerified,
  communityNotExplicit,
  quarantineMissing,
  quarantineActive,
  confirmMissing,
  invalidEntry,
  sizeTooLarge,
  sizeMismatch,
  hashMismatch,
  downloadFailed,
  dexGateRefused,
  swapFailed,
  nativeLoadFailed,
  unsupportedPlatform,
}

/// Hasil jujur satu percobaan muat. Tanpa judul/URL/hash.
class HutatsuExtDexLoadResult {
  const HutatsuExtDexLoadResult({
    required this.status,
    required this.identity,
    this.reason,
    this.dexReason,
    this.packageName,
    this.file,
    this.pin,
  });

  final HutatsuExtDexLoadStatus status;
  final String identity;
  final HutatsuExtDexLoadReason? reason;

  /// Alasan gerbang DEX persis bila [reason] adalah dexGateRefused
  /// (mis. signerChanged, downgrade, firstInstall ditolak user).
  final DexTrustReason? dexReason;
  final String? packageName;
  final File? file;
  final DexTrustPin? pin;

  bool get loaded => status == HutatsuExtDexLoadStatus.loaded;
}

class HutatsuExtDexLoader {
  HutatsuExtDexLoader({
    required Directory baseDir,
    required DexTrustPinStore pinStore,
    required HutatsuExtPackageResolver resolver,
    Dio? dio,
    HutatsuExtDexDownloader? downloader,
    ApkTrustInfoFetcher? trustInfoFetcher,
    HutatsuExtDexNativeLoader? nativeLoader,
    Clock? clock,
    PlatformInfo? platform,
  }) : _baseDir = baseDir,
       _pinStore = pinStore,
       _resolver = resolver,
       _dio = dio,
       _downloader = downloader,
       _trustInfoFetcher = trustInfoFetcher,
       _nativeLoader = nativeLoader,
       _clock = clock ?? const SystemClock(),
       _platform = platform ?? PlatformInfo.system();

  static const MethodChannel channel = MethodChannel('hutatsu/ext_dex');

  final Directory _baseDir;
  final DexTrustPinStore _pinStore;
  final HutatsuExtPackageResolver _resolver;
  final Dio? _dio;
  final HutatsuExtDexDownloader? _downloader;
  final ApkTrustInfoFetcher? _trustInfoFetcher;
  final HutatsuExtDexNativeLoader? _nativeLoader;
  final Clock _clock;
  final PlatformInfo _platform;

  /// Unduh (bila perlu), verifikasi gerbang, swap, pin, lalu muat.
  ///
  /// Urutan gerbang konteks sebelum network/parse file: identitas
  /// belum termuat/Kids/incognito blokir total; entry nsfw butuh
  /// toggle 18+; resmi wajib `verified:true`; komunitas wajib
  /// `verified:false` + [userExplicitInstall] + karantina sudah lewat
  /// + callback [confirm] ada. Entry yang hash-nya sama persis dengan
  /// pin dan file final utuh adalah no-op tanpa unduh (update latar).
  Future<HutatsuExtDexLoadResult> load({
    required HutatsuExtSignedEntry entry,

    /// Evaluated at entry AND again after download/confirmation,
    /// before swap: a profile flip to Kids/incognito (or the adult
    /// toggle turning off) mid-download must cancel the load, not
    /// ride the stale snapshot. [entry] must come from a verified
    /// signed index (R2.2 verifier); this loader re-checks the
    /// entry key/channel/verified shape but cannot re-prove the
    /// index signature from the entry object alone.
    required HutatsuExtDexLoadContext Function() contextOf,
    bool userExplicitInstall = false,
    DexTrustConfirm? confirm,
    String? entryClassName,
    String displayName = '',
  }) {
    final identity = hutatsuIdentity(entry.channel.name, entry.siteId);
    HutatsuExtDexLoadResult reject(HutatsuExtDexLoadReason reason) =>
        HutatsuExtDexLoadResult(
          status: HutatsuExtDexLoadStatus.rejected,
          identity: identity,
          reason: reason,
        );

    final context = contextOf();
    if (!context.identityLoaded) {
      return Future.value(reject(HutatsuExtDexLoadReason.identityNotLoaded));
    }
    if (context.isKids) {
      return Future.value(reject(HutatsuExtDexLoadReason.kidsProfile));
    }
    if (context.incognito) {
      return Future.value(reject(HutatsuExtDexLoadReason.incognito));
    }
    if (entry.nsfw && !context.adultToggleOn) {
      return Future.value(reject(HutatsuExtDexLoadReason.nsfwNotEnabled));
    }
    final community = entry.channel == HutatsuExtPackageChannel.community;
    if (!community && !entry.verified) {
      return Future.value(
        reject(HutatsuExtDexLoadReason.officialNotVerified),
      );
    }
    if (community) {
      if (entry.verified) {
        return Future.value(
          reject(HutatsuExtDexLoadReason.communityClaimsVerified),
        );
      }
      if (!userExplicitInstall) {
        return Future.value(
          reject(HutatsuExtDexLoadReason.communityNotExplicit),
        );
      }
      final quarantineUntil = entry.quarantineUntil;
      if (quarantineUntil == null) {
        return Future.value(
          reject(HutatsuExtDexLoadReason.quarantineMissing),
        );
      }
      if (_clock.now().toUtc().isBefore(quarantineUntil.toUtc())) {
        // Belum lewat = tolak sekarang, bukan tunggu diam-diam.
        return Future.value(
          reject(HutatsuExtDexLoadReason.quarantineActive),
        );
      }
      if (confirm == null) {
        return Future.value(reject(HutatsuExtDexLoadReason.confirmMissing));
      }
    }
    final expectedKey =
        '${community ? 'ext-quarantine' : 'ext-packages'}/'
        '${entry.channel.name}/${entry.siteId}/${entry.version}/'
        '${entry.fileName}';
    if (!isSafeDexIdentityPart(entry.siteId) ||
        normalizeFingerprint(entry.sha256) == null ||
        entry.size <= 0 ||
        entry.key != expectedKey) {
      return Future.value(reject(HutatsuExtDexLoadReason.invalidEntry));
    }
    if (entry.size > dexMaxFileBytes) {
      return Future.value(reject(HutatsuExtDexLoadReason.sizeTooLarge));
    }
    if (_nativeLoader == null && !_platform.isAndroid) {
      // Batas jujur dynamic loading: tolak sebelum unduh apa pun.
      return Future.value(
        reject(HutatsuExtDexLoadReason.unsupportedPlatform),
      );
    }

    return DexTrustLocks.run(
      identity,
      () => _loadLocked(
        entry: entry,
        contextOf: contextOf,
        identity: identity,
        confirm: confirm,
        entryClassName: entryClassName,
        displayName: displayName.isEmpty ? entry.siteId : displayName,
      ),
    );
  }

  Future<HutatsuExtDexLoadResult> _loadLocked({
    required HutatsuExtSignedEntry entry,
    required HutatsuExtDexLoadContext Function() contextOf,
    required String identity,
    required DexTrustConfirm? confirm,
    required String? entryClassName,
    required String displayName,
  }) async {
    HutatsuExtDexLoadResult reject(
      HutatsuExtDexLoadReason reason, {
      DexTrustReason? dexReason,
    }) => HutatsuExtDexLoadResult(
      status: HutatsuExtDexLoadStatus.rejected,
      identity: identity,
      reason: reason,
      dexReason: dexReason,
    );

    final dir = Directory(
      '${_baseDir.path}/hutatsu_ext/${entry.channel.name}/${entry.siteId}',
    );
    final finalFile = File('${dir.path}/${entry.siteId}.apk');
    final staging = File('${finalFile.path}.part');
    final expectedHash = normalizeFingerprint(entry.sha256)!;

    final oldPin = await _pinStore.pinFor(identity);
    if (oldPin != null &&
        oldPin.hash == expectedHash &&
        await finalFile.exists()) {
      // Update latar versi/hash sama: no-op tanpa unduh, asal file
      // final di disk masih persis byte terpin. File berubah = jatuh
      // ke unduh ulang terverifikasi di bawah, bukan dipercaya.
      try {
        if (await sha256File(finalFile) == expectedHash) {
          return HutatsuExtDexLoadResult(
            status: HutatsuExtDexLoadStatus.noOp,
            identity: identity,
            file: finalFile,
            pin: oldPin,
          );
        }
      } catch (_) {
        // Tidak terbaca: unduh ulang lewat gerbang penuh.
      }
    }

    final Uri url;
    try {
      url = _resolver.packageUrl(
        channel: entry.channel,
        siteId: entry.siteId,
        version: entry.version,
        fileName: entry.fileName,
      );
    } on ArgumentError {
      return reject(HutatsuExtDexLoadReason.invalidEntry);
    }

    await dir.create(recursive: true);
    await _discard(staging);
    try {
      final downloader = _downloader;
      if (downloader != null) {
        await downloader(url, staging);
      } else {
        final dio = _dio;
        if (dio == null) {
          return reject(HutatsuExtDexLoadReason.downloadFailed);
        }
        await downloadDexFileCapped(
          dio,
          url.toString(),
          staging.path,
          // Cap aliran di ukuran persis index: byte berlebih berhenti
          // di tengah unduh, bukan sesudah mengisi disk.
          maxBytes: entry.size,
        );
      }
    } on DexTrustRefused catch (e) {
      await _discard(staging);
      return reject(
        e.reason == DexTrustReason.fileTooLarge
            ? HutatsuExtDexLoadReason.sizeMismatch
            : HutatsuExtDexLoadReason.downloadFailed,
        dexReason: e.reason,
      );
    } catch (_) {
      await _discard(staging);
      return reject(HutatsuExtDexLoadReason.downloadFailed);
    }

    // Ukuran + hash persis index bertanda tangan sebelum gerbang:
    // mismatch adalah hard reject, staging dibuang, pin/file lama utuh.
    try {
      final size = await staging.length();
      if (size > dexMaxFileBytes) {
        await _discard(staging);
        return reject(HutatsuExtDexLoadReason.sizeTooLarge);
      }
      if (size != entry.size) {
        await _discard(staging);
        return reject(HutatsuExtDexLoadReason.sizeMismatch);
      }
      if (await sha256File(staging) != expectedHash) {
        await _discard(staging);
        return reject(HutatsuExtDexLoadReason.hashMismatch);
      }
    } catch (_) {
      await _discard(staging);
      return reject(HutatsuExtDexLoadReason.downloadFailed);
    }

    final HutatsuVerifiedApk verified;
    try {
      verified = await verifyStagedHutatsuApk(
        channel: entry.channel.name,
        siteId: entry.siteId,
        displayName: displayName,
        indexHash: entry.sha256,
        staging: staging,
        store: _pinStore,
        confirm: confirm,
        trustInfoFetcher: _trustInfoFetcher ?? _channelTrustInfo,
      );
    } on DexTrustRefused catch (e) {
      await _discard(staging);
      return reject(
        HutatsuExtDexLoadReason.dexGateRefused,
        dexReason: e.reason,
      );
    }

    // Gate re-evaluation after download + confirmation, before any
    // swap/pin/load: a mid-flight flip to Kids/incognito, identity
    // unloading, or the adult toggle turning off cancels here with
    // the old version untouched.
    final recheck = contextOf();
    final flipReason = !recheck.identityLoaded
        ? HutatsuExtDexLoadReason.identityNotLoaded
        : recheck.isKids
        ? HutatsuExtDexLoadReason.kidsProfile
        : recheck.incognito
        ? HutatsuExtDexLoadReason.incognito
        : (entry.nsfw && !recheck.adultToggleOn)
        ? HutatsuExtDexLoadReason.nsfwNotEnabled
        : null;
    if (flipReason != null) {
      await _discard(staging);
      return reject(flipReason);
    }

    final File? backup;
    try {
      backup = await swapStagedIntoPlace(staging, finalFile);
    } catch (_) {
      await _discard(staging);
      return reject(HutatsuExtDexLoadReason.swapFailed);
    }
    // Pin + cermin native SEBELUM muat: loader Kotlin menolak file
    // yang hash-nya tidak sama pin tepat sebelum classloader.
    await _pinStore.putPin(verified.pin);
    await _pinStore.writeMirror();

    var nativeOk = false;
    var unsupported = false;
    try {
      nativeOk = await (_nativeLoader ?? _channelNativeLoad)(
        identity: identity,
        file: finalFile,
        packageName: verified.packageName,
        entryClassName: entryClassName,
      );
    } on UnsupportedError {
      unsupported = true;
    } catch (_) {
      nativeOk = false;
    }
    if (!nativeOk) {
      // Rollback satu versi pola R52: file lama kembali byte-per-byte,
      // pin lama direstore (atau dihapus pada instal pertama).
      await restoreAfterFailedLoad(finalFile, backup);
      if (oldPin != null) {
        await _pinStore.putPin(oldPin);
      } else {
        await _pinStore.removePin(identity);
      }
      await _pinStore.writeMirror();
      return HutatsuExtDexLoadResult(
        status: HutatsuExtDexLoadStatus.rolledBack,
        identity: identity,
        reason: unsupported
            ? HutatsuExtDexLoadReason.unsupportedPlatform
            : HutatsuExtDexLoadReason.nativeLoadFailed,
        packageName: verified.packageName,
      );
    }
    await discardBackup(backup);
    DexQuarantine.remove(identity);
    return HutatsuExtDexLoadResult(
      status: HutatsuExtDexLoadStatus.loaded,
      identity: identity,
      packageName: verified.packageName,
      file: finalFile,
      pin: verified.pin,
    );
  }

  Future<void> _discard(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  Future<ApkTrustInfo?> _channelTrustInfo(String path) async {
    try {
      final raw = await channel.invokeMethod<Object?>('apkTrustInfo', {
        'path': path,
      });
      return ApkTrustInfo.fromChannel(raw);
    } catch (_) {
      // Null = unreadable fail-closed di gerbang, bukan fail-open.
      return null;
    }
  }

  Future<bool> _channelNativeLoad({
    required String identity,
    required File file,
    required String packageName,
    String? entryClassName,
  }) async {
    if (!_platform.isAndroid) {
      throw UnsupportedError('dynamic code loading hanya Android');
    }
    final raw = await channel.invokeMethod<Object?>('loadDex', {
      'identity': identity,
      'path': file.path,
      'className': entryClassName,
    });
    if (raw == true) return true;
    return raw is Map && raw['loaded'] == true;
  }
}
