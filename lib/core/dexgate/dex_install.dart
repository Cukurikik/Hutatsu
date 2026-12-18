import 'dart:io';
import 'dart:isolate';

import 'package:dio/dio.dart';

import '../network/bounded_stream.dart';
import '../network/public_https_url.dart';
import 'dex_trust.dart';

/// Shared install/boot verification for the DEX trust gate (ronde 52).
/// The Aniyomi/Mihon services and the CloudStream manager all funnel
/// through these helpers so there is exactly one decision implementation.

/// Download size cap for extension code. Extensions are multi-MB; anything
/// beyond this is refused before hashing/loading.
const int dexMaxFileBytes = 128 * 1024 * 1024;

typedef ApkTrustInfoFetcher = Future<ApkTrustInfo?> Function(String path);

/// Streams an extension download to [savePath] enforcing the trust gate's
/// limits DURING the transfer (R52 review MEDIUM-5): only public https,
/// every redirect hop validated before it is followed (a redirect to a
/// private/LAN host is refused before any request reaches it, R59 review
/// LOW-4 — this helper is shared by every DEX ecosystem), and the
/// [dexMaxFileBytes] cap aborts the stream instead of filling the disk
/// first. A refused/failed download leaves no partial file behind.
Future<void> downloadDexFileCapped(
  Dio dio,
  String url,
  String savePath, {
  Options? options,
  int maxBytes = dexMaxFileBytes,
}) async {
  var uri = Uri.tryParse(url);
  Response<ResponseBody>? resp;
  for (var hop = 0; ; hop++) {
    if (uri == null || !isPublicHttpsUrl(uri)) {
      throw DioException(
        requestOptions: RequestOptions(path: url),
        message: 'extension download URL is not public https',
      );
    }
    final opts = (options ?? Options()).copyWith(
      responseType: ResponseType.stream,
      followRedirects: false,
      validateStatus: (_) => true,
    );
    resp = await dio.get<ResponseBody>(uri.toString(), options: opts);
    // Adapter-level redirect records (a transport that followed
    // redirects itself) are still checked: no hop may leave
    // public https.
    if (resp.redirects.any((r) => !isPublicHttpsUrl(r.location))) {
      await cancelStream(resp.data?.stream);
      throw DioException(
        requestOptions: resp.requestOptions,
        message: 'download redirected outside public https',
      );
    }
    final status = resp.statusCode ?? 0;
    if (status >= 300 && status < 400) {
      final location = resp.headers.value('location');
      await cancelStream(resp.data?.stream);
      if (location == null || hop >= 5) {
        throw DioException(
          requestOptions: resp.requestOptions,
          message: 'extension download redirect refused',
        );
      }
      uri = uri.resolve(location);
      continue;
    }
    if (status != 200) {
      await cancelStream(resp.data?.stream);
      throw DioException(
        requestOptions: resp.requestOptions,
        response: resp,
        type: DioExceptionType.badResponse,
        message: 'extension download answered HTTP $status',
      );
    }
    break;
  }
  final body = resp.data;
  if (body == null) {
    throw DioException(
      requestOptions: resp.requestOptions,
      message: 'extension download returned no body',
    );
  }
  final file = File(savePath);
  final sink = file.openWrite();
  var total = 0;
  try {
    await for (final chunk in body.stream) {
      total += chunk.length;
      if (total > maxBytes) {
        throw const DexTrustRefused(DexTrustReason.fileTooLarge);
      }
      sink.add(chunk);
    }
    await sink.flush();
  } catch (_) {
    await sink.close();
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
    rethrow;
  }
  await sink.close();
}

Future<String> _hashFile(File file) async {
  final size = await file.length();
  if (size > 1024 * 1024) {
    final path = file.path;
    return Isolate.run(() => sha256File(File(path)));
  }
  return sha256File(file);
}

/// Verifies a staged APK download and returns the pin to record.
/// Throws [DexTrustRefused] on any reject, on a missing confirmation
/// callback, or when the user declines. The staged file is never loaded
/// by this function and the previously installed file is untouched.
Future<DexTrustPin> verifyStagedApk({
  required DexEcosystem ecosystem,
  required String pkg,
  required String displayName,
  required int entryCode,
  required IntegrityField signingKey,
  required IntegrityField apkHash,
  required File staging,
  required DexTrustPinStore store,
  DexTrustConfirm? confirm,
  ApkTrustInfoFetcher? trustInfoFetcher,
  bool requireTrustInfo = false,
  String repoLabel = '',
}) async {
  final identity = dexIdentity(ecosystem, pkg);
  if (!isSafeDexIdentityPart(pkg)) {
    throw const DexTrustRefused(DexTrustReason.unreadable);
  }
  await store.ensureLoaded();
  final pin = await store.pinFor(identity);

  String? hash;
  var unreadable = false;
  try {
    final size = await staging.length();
    if (size == 0 || size > dexMaxFileBytes) {
      throw DexTrustRefused(
        size > dexMaxFileBytes
            ? DexTrustReason.fileTooLarge
            : DexTrustReason.unreadable,
        displayName: displayName,
      );
    }
    if (!await hasZipMagic(staging)) unreadable = true;
    hash = await _hashFile(staging);
  } on DexTrustRefused {
    rethrow;
  } catch (_) {
    unreadable = true;
  }

  ApkTrustInfo? info;
  if (trustInfoFetcher != null && !unreadable) {
    try {
      info = await trustInfoFetcher(staging.path);
    } catch (_) {
      info = null;
    }
  }
  if (requireTrustInfo && info == null) unreadable = true;
  if (info != null && info.packageName.isNotEmpty && info.packageName != pkg) {
    logDexTrustVerdict(ecosystem, DexTrustReason.packageMismatch);
    throw DexTrustRefused(
      DexTrustReason.packageMismatch,
      displayName: displayName,
    );
  }
  final code = (info != null && info.code > 0) ? info.code : entryCode;
  if (info != null &&
      info.code > 0 &&
      entryCode > 0 &&
      info.code != entryCode) {
    logDexTrustVerdict(ecosystem, DexTrustReason.versionMismatch);
    throw DexTrustRefused(
      DexTrustReason.versionMismatch,
      displayName: displayName,
    );
  }

  final decision = evaluateDexInstall(
    pin: pin,
    hash: hash,
    signers: info?.signers ?? const [],
    code: code,
    indexHash: apkHash,
    indexSigner: signingKey,
    pinStoreCorrupt: store.corrupt,
    unreadable: unreadable,
  );
  if (decision.rejected) {
    logDexTrustVerdict(ecosystem, decision.reason!);
    throw DexTrustRefused(decision.reason!, displayName: displayName);
  }
  if (decision.needsConfirm) {
    logDexTrustVerdict(ecosystem, decision.reason!);
    final challenge = DexTrustChallenge(
      identity: identity,
      ecosystem: ecosystem,
      displayName: displayName,
      reason: decision.reason!,
      oldCode: pin?.code ?? 0,
      newCode: code,
      hash: hash!,
      signers: info?.signers ?? const [],
      permissions: info?.permissions ?? const [],
      repoLabel: repoLabel,
    );
    final accepted = confirm != null && await confirm(challenge);
    if (!accepted) {
      throw DexTrustRefused(decision.reason!, displayName: displayName);
    }
  }
  return DexTrustPin(
    identity: identity,
    hash: hash!,
    signers: info?.signers ?? const [],
    code: code,
    origin: decision.origin ?? DexTrustOrigin.tofu,
    pinnedAtMs: store.clock.now().millisecondsSinceEpoch,
  );
}

/// Verifies a staged .cs3 download (no signer exists to read; continuity
/// is the pinned hash plus explicit confirmation on every change).
Future<DexTrustPin> verifyStagedCs3({
  required String identity,
  required String displayName,
  required int version,
  required IntegrityField indexHash,
  required File staging,
  required DexTrustPinStore store,
  DexTrustConfirm? confirm,
  String repoLabel = '',
}) async {
  await store.ensureLoaded();
  final pin = await store.pinFor(identity);
  String? hash;
  var unreadable = false;
  try {
    final size = await staging.length();
    if (size == 0 || size > dexMaxFileBytes) {
      throw DexTrustRefused(
        size > dexMaxFileBytes
            ? DexTrustReason.fileTooLarge
            : DexTrustReason.unreadable,
        displayName: displayName,
      );
    }
    if (!await hasZipMagic(staging)) unreadable = true;
    hash = await _hashFile(staging);
  } on DexTrustRefused {
    rethrow;
  } catch (_) {
    unreadable = true;
  }
  final decision = evaluateDexInstall(
    pin: pin,
    hash: hash,
    signers: const [],
    code: version,
    indexHash: indexHash,
    pinStoreCorrupt: store.corrupt,
    unreadable: unreadable,
  );
  if (decision.rejected) {
    logDexTrustVerdict(DexEcosystem.cloudstream, decision.reason!);
    throw DexTrustRefused(decision.reason!, displayName: displayName);
  }
  if (decision.needsConfirm) {
    logDexTrustVerdict(DexEcosystem.cloudstream, decision.reason!);
    final challenge = DexTrustChallenge(
      identity: identity,
      ecosystem: DexEcosystem.cloudstream,
      displayName: displayName,
      reason: decision.reason!,
      oldCode: pin?.code ?? 0,
      newCode: version,
      hash: hash!,
      signers: const [],
      permissions: const [],
      repoLabel: repoLabel,
    );
    final accepted = confirm != null && await confirm(challenge);
    if (!accepted) {
      throw DexTrustRefused(decision.reason!, displayName: displayName);
    }
  }
  return DexTrustPin(
    identity: identity,
    hash: hash!,
    signers: const [],
    code: version,
    origin: decision.origin ?? DexTrustOrigin.tofu,
    pinnedAtMs: store.clock.now().millisecondsSinceEpoch,
  );
}

/// Atomically swaps a verified staging file into place, keeping the old
/// file as `<final>.bak` until the caller confirms the load worked.
/// Returns the backup file (null when there was no previous file).
Future<File?> swapStagedIntoPlace(File staging, File finalFile) async {
  final backup = File('${finalFile.path}.bak');
  var hadOld = false;
  if (await finalFile.exists()) {
    if (await backup.exists()) await backup.delete();
    await finalFile.rename(backup.path);
    hadOld = true;
  }
  try {
    await staging.rename(finalFile.path);
  } catch (_) {
    if (hadOld && await backup.exists() && !await finalFile.exists()) {
      await backup.rename(finalFile.path);
    }
    rethrow;
  }
  return hadOld ? backup : null;
}

/// Undoes [swapStagedIntoPlace] after a failed load: new file removed,
/// old file restored byte-for-byte.
Future<void> restoreAfterFailedLoad(File finalFile, File? backup) async {
  try {
    if (await finalFile.exists()) await finalFile.delete();
  } catch (_) {}
  if (backup != null && await backup.exists()) {
    try {
      await backup.rename(finalFile.path);
    } catch (_) {}
  }
}

Future<void> discardBackup(File? backup) async {
  if (backup == null) return;
  try {
    if (await backup.exists()) await backup.delete();
  } catch (_) {}
}

/// Boot verification for an APK extension directory. Returns the files
/// that may load; everything else is quarantined (legacy, hash mismatch,
/// unreadable) and surfaced via [DexQuarantine]. Never blocks on a dialog.
Future<List<File>> verifyInstalledApkDir({
  required DexEcosystem ecosystem,
  required Directory dir,
  required DexTrustPinStore store,
  ApkTrustInfoFetcher? trustInfoFetcher,
  bool requireTrustInfo = false,
}) async {
  DexQuarantine.setVerifying(ecosystem, true);
  try {
    await store.ensureLoaded();
    await store.writeMirror();
    if (!await dir.exists()) return const [];
    final files = await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.apk'))
        .cast<File>()
        .toList();

    // Crash recovery: a swap interrupted after the old file was moved to
    // .bak but before the new one landed (or before its pin was written)
    // restores the pinned old file instead of losing the extension.
    for (final bak in await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.apk.bak'))
        .cast<File>()
        .toList()) {
      final finalPath = bak.path.substring(0, bak.path.length - 4);
      final pkg = finalPath.split('/').last.replaceAll('.apk', '');
      final pin = await store.pinFor(dexIdentity(ecosystem, pkg));
      final finalFile = File(finalPath);
      if (!await finalFile.exists()) {
        // Interrupted swap: restore the old file so boot verification can
        // load it (pin match) or quarantine it visibly (legacy) instead
        // of the extension silently vanishing (R52 review MEDIUM-6).
        await bak.rename(finalPath);
        if (!files.any((f) => f.path == finalPath)) files.add(File(finalPath));
        continue;
      }
      if (pin == null) continue;
      final finalOk = await _hashFile(finalFile) == pin.hash;
      if (!finalOk && await _hashFile(bak) == pin.hash) {
        if (await finalFile.exists()) await finalFile.delete();
        await bak.rename(finalPath);
        if (!files.any((f) => f.path == finalPath)) files.add(File(finalPath));
      }
    }

    final verified = <File>[];
    // Bounded parallelism: hashing must not stall boot, and one slow or
    // broken file must not block the rest.
    const chunk = 4;
    for (var i = 0; i < files.length; i += chunk) {
      final slice = files.skip(i).take(chunk);
      final results = await Future.wait(
        slice.map(
          (file) => _verifyBootApk(
            ecosystem: ecosystem,
            file: file,
            store: store,
            trustInfoFetcher: trustInfoFetcher,
            requireTrustInfo: requireTrustInfo,
          ),
        ),
      );
      verified.addAll(results.whereType<File>());
    }
    return verified;
  } finally {
    DexQuarantine.setVerifying(ecosystem, false);
  }
}

Future<File?> _verifyBootApk({
  required DexEcosystem ecosystem,
  required File file,
  required DexTrustPinStore store,
  ApkTrustInfoFetcher? trustInfoFetcher,
  bool requireTrustInfo = false,
}) async {
  final pkg = file.path.split('/').last.replaceAll('.apk', '');
  final identity = dexIdentity(ecosystem, pkg);
  String? hash;
  var unreadable = false;
  try {
    if (!await hasZipMagic(file)) unreadable = true;
    hash = await _hashFile(file);
  } catch (_) {
    unreadable = true;
  }
  ApkTrustInfo? info;
  if (trustInfoFetcher != null && !unreadable) {
    try {
      info = await trustInfoFetcher(file.path);
    } catch (_) {
      info = null;
    }
  }
  if (requireTrustInfo && info == null) unreadable = true;
  if (info != null && info.packageName.isNotEmpty && info.packageName != pkg) {
    unreadable = true;
  }
  final pin = await store.pinFor(identity);
  final decision = evaluateDexBoot(
    pin: pin,
    hash: hash,
    signers: info?.signers ?? const [],
    pinStoreCorrupt: store.corrupt,
    unreadable: unreadable,
  );
  if (decision.allowed) {
    DexQuarantine.remove(identity);
    return file;
  }
  logDexTrustVerdict(ecosystem, decision.reason!);
  DexQuarantine.put(
    DexQuarantineEntry(
      identity: identity,
      ecosystem: ecosystem,
      displayName: pkg,
      filePath: file.path,
      reason: decision.reason!,
      hash: hash ?? '',
      signers: info?.signers ?? const [],
      code: info?.code ?? pin?.code ?? 0,
      permissions: info?.permissions ?? const [],
    ),
  );
  return null;
}

/// Boot verification for the CloudStream .cs3 cache directory. Same
/// quarantine contract as [verifyInstalledApkDir]; identity includes the
/// repo tag from the file name.
Future<List<File>> verifyInstalledCs3Dir({
  required Directory dir,
  required DexTrustPinStore store,
}) async {
  DexQuarantine.setVerifying(DexEcosystem.cloudstream, true);
  try {
    await store.ensureLoaded();
    await store.writeMirror();
    if (!await dir.exists()) return const [];
    final files = await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.cs3'))
        .cast<File>()
        .toList();

    // Crash recovery, same contract as the APK dirs (R52 review
    // MEDIUM-6): an interrupted .cs3 swap must not lose the old version.
    for (final bak in await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.cs3.bak'))
        .cast<File>()
        .toList()) {
      final finalPath = bak.path.substring(0, bak.path.length - 4);
      final name = finalPath.split('/').last;
      final pin = await store.pinFor(cloudStreamIdentity(name));
      final finalFile = File(finalPath);
      if (!await finalFile.exists()) {
        await bak.rename(finalPath);
        if (!files.any((f) => f.path == finalPath)) files.add(File(finalPath));
        continue;
      }
      if (pin == null) continue;
      final finalOk = await _hashFile(finalFile) == pin.hash;
      if (!finalOk && await _hashFile(bak) == pin.hash) {
        await finalFile.delete();
        await bak.rename(finalPath);
        if (!files.any((f) => f.path == finalPath)) files.add(File(finalPath));
      }
    }

    final verified = <File>[];
    const chunk = 4;
    for (var i = 0; i < files.length; i += chunk) {
      final slice = files.skip(i).take(chunk);
      final results = await Future.wait(
        slice.map((file) async {
          final name = file.path.split('/').last;
          final identity = cloudStreamIdentity(name);
          String? hash;
          var unreadable = false;
          try {
            if (!await hasZipMagic(file)) unreadable = true;
            hash = await _hashFile(file);
          } catch (_) {
            unreadable = true;
          }
          final pin = await store.pinFor(identity);
          final decision = evaluateDexBoot(
            pin: pin,
            hash: hash,
            signers: const [],
            pinStoreCorrupt: store.corrupt,
            unreadable: unreadable,
          );
          if (decision.allowed) {
            DexQuarantine.remove(identity);
            return file;
          }
          logDexTrustVerdict(DexEcosystem.cloudstream, decision.reason!);
          final parts = name.replaceAll('.cs3', '').split('@');
          DexQuarantine.put(
            DexQuarantineEntry(
              identity: identity,
              ecosystem: DexEcosystem.cloudstream,
              displayName: parts.isEmpty ? name : parts.first,
              filePath: file.path,
              reason: decision.reason!,
              hash: hash ?? '',
              signers: const [],
              code: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
              permissions: const [],
            ),
          );
          return null;
        }),
      );
      verified.addAll(results.whereType<File>());
    }
    return verified;
  } finally {
    DexQuarantine.setVerifying(DexEcosystem.cloudstream, false);
  }
}

/// CloudStream pin identity from a cached file name `name@version@tag.cs3`
/// (legacy untagged files use the `legacy` tag). Mirrors the Kotlin
/// `DexTrustMirror.cloudStreamIdentity`.
String cloudStreamIdentity(String fileName) {
  final base = fileName.replaceAll('.cs3', '');
  final parts = base.split('@');
  final name = parts.isEmpty ? '' : parts.first;
  final tag = parts.length > 2 ? parts.sublist(2).join('@') : 'legacy';
  return dexIdentity(DexEcosystem.cloudstream, name, tag: tag);
}

/// Kotatsu pin identity from an artifact key `<repoTag>@<pkg>`
/// (ronde 57): repo-scoped like CloudStream, because the same
/// plugin package from two repos is two artifacts and a JAR has
/// no signer/package proof of its own.
String kotatsuIdentity(String artifactKey) {
  final at = artifactKey.indexOf('@');
  if (at <= 0) return dexIdentity(DexEcosystem.kotatsu, artifactKey);
  return dexIdentity(
    DexEcosystem.kotatsu,
    artifactKey.substring(at + 1),
    tag: artifactKey.substring(0, at),
  );
}

/// Verifies a staged Kotatsu plugin JAR (ronde 57). The JAR is
/// unsigned; the index `sha256` is consistency only, so the
/// first install is explicit TOFU even when the hash matches
/// and every hash-changing update needs explicit confirmation
/// (auto-update/restore defer). Mismatch/malformed hard-reject.
Future<DexTrustPin> verifyStagedJar({
  required String artifactKey,
  required String displayName,
  required int code,
  required IntegrityField indexHash,
  required File staging,
  required DexTrustPinStore store,
  DexTrustConfirm? confirm,
  String repoLabel = '',
}) async {
  final identity = kotatsuIdentity(artifactKey);
  final at = artifactKey.indexOf('@');
  if (at <= 0 ||
      !isSafeDexIdentityPart(artifactKey.substring(0, at)) ||
      !isSafeDexIdentityPart(artifactKey.substring(at + 1))) {
    throw const DexTrustRefused(DexTrustReason.unreadable);
  }
  await store.ensureLoaded();
  final pin = await store.pinFor(identity);
  String? hash;
  var unreadable = false;
  try {
    final size = await staging.length();
    if (size == 0 || size > dexMaxFileBytes) {
      throw DexTrustRefused(
        size > dexMaxFileBytes
            ? DexTrustReason.fileTooLarge
            : DexTrustReason.unreadable,
        displayName: displayName,
      );
    }
    if (!await hasZipMagic(staging)) unreadable = true;
    hash = await _hashFile(staging);
  } on DexTrustRefused {
    rethrow;
  } catch (_) {
    unreadable = true;
  }
  final decision = evaluateDexInstall(
    pin: pin,
    hash: hash,
    signers: const [],
    code: code,
    indexHash: indexHash,
    pinStoreCorrupt: store.corrupt,
    unreadable: unreadable,
    indexHashConsistencyOnly: true,
  );
  if (decision.rejected) {
    logDexTrustVerdict(DexEcosystem.kotatsu, decision.reason!);
    throw DexTrustRefused(decision.reason!, displayName: displayName);
  }
  if (decision.needsConfirm) {
    logDexTrustVerdict(DexEcosystem.kotatsu, decision.reason!);
    final challenge = DexTrustChallenge(
      identity: identity,
      ecosystem: DexEcosystem.kotatsu,
      displayName: displayName,
      reason: decision.reason!,
      oldCode: pin?.code ?? 0,
      newCode: code,
      hash: hash!,
      signers: const [],
      permissions: const [],
      repoLabel: repoLabel,
    );
    final accepted = confirm != null && await confirm(challenge);
    if (!accepted) {
      throw DexTrustRefused(decision.reason!, displayName: displayName);
    }
  }
  return DexTrustPin(
    identity: identity,
    hash: hash!,
    signers: const [],
    code: code,
    origin: decision.origin ?? DexTrustOrigin.tofu,
    pinnedAtMs: store.clock.now().millisecondsSinceEpoch,
  );
}

/// File-name stem of a Kotatsu JAR: strips only the trailing
/// ".jar", so a package that itself ends in ".jar" survives
/// boot verification intact (review R57 LOW).
String _jarStem(String path) {
  final name = path.split('/').last;
  return name.endsWith('.jar')
      ? name.substring(0, name.length - '.jar'.length)
      : name;
}

/// Boot verification for the Kotatsu JAR directory. Same
/// quarantine contract as [verifyInstalledCs3Dir]; file names
/// are `<repoTag>@<pkg>.jar`, identity `kotatsu:<repoTag>:<pkg>`.
Future<List<File>> verifyInstalledJarDir({
  required Directory dir,
  required DexTrustPinStore store,
}) async {
  DexQuarantine.setVerifying(DexEcosystem.kotatsu, true);
  try {
    await store.ensureLoaded();
    await store.writeMirror();
    if (!await dir.exists()) return const [];
    final files = await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.jar'))
        .cast<File>()
        .toList();

    // Crash recovery, same contract as the APK/.cs3 dirs.
    for (final bak in await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.jar.bak'))
        .cast<File>()
        .toList()) {
      final finalPath = bak.path.substring(0, bak.path.length - 4);
      final name = _jarStem(finalPath);
      final pin = await store.pinFor(kotatsuIdentity(name));
      final finalFile = File(finalPath);
      if (!await finalFile.exists()) {
        await bak.rename(finalPath);
        if (!files.any((f) => f.path == finalPath)) files.add(File(finalPath));
        continue;
      }
      if (pin == null) continue;
      final finalOk = await _hashFile(finalFile) == pin.hash;
      if (!finalOk && await _hashFile(bak) == pin.hash) {
        await finalFile.delete();
        await bak.rename(finalPath);
        if (!files.any((f) => f.path == finalPath)) files.add(File(finalPath));
      }
    }

    final verified = <File>[];
    const chunk = 4;
    for (var i = 0; i < files.length; i += chunk) {
      final slice = files.skip(i).take(chunk);
      final results = await Future.wait(
        slice.map((file) async {
          final name = _jarStem(file.path);
          final identity = kotatsuIdentity(name);
          String? hash;
          var unreadable = false;
          try {
            if (!await hasZipMagic(file)) unreadable = true;
            hash = await _hashFile(file);
          } catch (_) {
            unreadable = true;
          }
          final pin = await store.pinFor(identity);
          final decision = evaluateDexBoot(
            pin: pin,
            hash: hash,
            signers: const [],
            pinStoreCorrupt: store.corrupt,
            unreadable: unreadable,
          );
          if (decision.allowed) {
            DexQuarantine.remove(identity);
            return file;
          }
          logDexTrustVerdict(DexEcosystem.kotatsu, decision.reason!);
          DexQuarantine.put(
            DexQuarantineEntry(
              identity: identity,
              ecosystem: DexEcosystem.kotatsu,
              displayName: name,
              filePath: file.path,
              reason: decision.reason!,
              hash: hash ?? '',
              signers: const [],
              code: pin?.code ?? 0,
              permissions: const [],
            ),
          );
          return null;
        }),
      );
      verified.addAll(results.whereType<File>());
    }
    return verified;
  } finally {
    DexQuarantine.setVerifying(DexEcosystem.kotatsu, false);
  }
}

/// Echo pin identity from an artifact key `<repoTag>@<id>`
/// (ronde 59): repo-scoped like Kotatsu, because the same
/// extension id from two indexes is two artifacts and the
/// index declares no signer or hash of its own.
String echoIdentity(String artifactKey) {
  final at = artifactKey.indexOf('@');
  if (at <= 0) return dexIdentity(DexEcosystem.echo, artifactKey);
  return dexIdentity(
    DexEcosystem.echo,
    artifactKey.substring(at + 1),
    tag: artifactKey.substring(0, at),
  );
}

/// Verifies a staged Echo extension APK (ronde 59). The index
/// declares no hash or signer; a GitHub release `digest`, when
/// present, is download consistency only (index and asset can
/// be replaced together), so the first install is explicit
/// TOFU even when the digest matches and every hash-changing
/// update needs explicit confirmation (auto-update/restore
/// defer). A mismatching/malformed digest hard-rejects. The
/// APK signer, when readable, is pinned for continuity.
Future<DexTrustPin> verifyStagedEchoApk({
  required String artifactKey,
  required String displayName,
  required int code,
  required IntegrityField indexHash,
  required File staging,
  required DexTrustPinStore store,
  DexTrustConfirm? confirm,
  ApkTrustInfoFetcher? trustInfoFetcher,
  String repoLabel = '',
}) async {
  final identity = echoIdentity(artifactKey);
  final at = artifactKey.indexOf('@');
  if (at <= 0 ||
      !isSafeDexIdentityPart(artifactKey.substring(0, at)) ||
      !isSafeDexIdentityPart(artifactKey.substring(at + 1))) {
    throw const DexTrustRefused(DexTrustReason.unreadable);
  }
  await store.ensureLoaded();
  final pin = await store.pinFor(identity);
  String? hash;
  var unreadable = false;
  try {
    final size = await staging.length();
    if (size == 0 || size > dexMaxFileBytes) {
      throw DexTrustRefused(
        size > dexMaxFileBytes
            ? DexTrustReason.fileTooLarge
            : DexTrustReason.unreadable,
        displayName: displayName,
      );
    }
    if (!await hasZipMagic(staging)) unreadable = true;
    hash = await _hashFile(staging);
  } on DexTrustRefused {
    rethrow;
  } catch (_) {
    unreadable = true;
  }
  ApkTrustInfo? info;
  if (trustInfoFetcher != null && !unreadable) {
    try {
      info = await trustInfoFetcher(staging.path);
    } catch (_) {
      info = null;
    }
  }
  if (info == null) unreadable = true;
  final effectiveCode = (info != null && info.code > 0) ? info.code : code;
  final decision = evaluateDexInstall(
    pin: pin,
    hash: hash,
    signers: info?.signers ?? const [],
    code: effectiveCode,
    indexHash: indexHash,
    pinStoreCorrupt: store.corrupt,
    unreadable: unreadable,
    indexHashConsistencyOnly: true,
  );
  if (decision.rejected) {
    logDexTrustVerdict(DexEcosystem.echo, decision.reason!);
    throw DexTrustRefused(decision.reason!, displayName: displayName);
  }
  if (decision.needsConfirm) {
    logDexTrustVerdict(DexEcosystem.echo, decision.reason!);
    final challenge = DexTrustChallenge(
      identity: identity,
      ecosystem: DexEcosystem.echo,
      displayName: displayName,
      reason: decision.reason!,
      oldCode: pin?.code ?? 0,
      newCode: effectiveCode,
      hash: hash!,
      signers: info?.signers ?? const [],
      permissions: info?.permissions ?? const [],
      repoLabel: repoLabel,
    );
    final accepted = confirm != null && await confirm(challenge);
    if (!accepted) {
      throw DexTrustRefused(decision.reason!, displayName: displayName);
    }
  }
  return DexTrustPin(
    identity: identity,
    hash: hash!,
    signers: info?.signers ?? const [],
    code: effectiveCode,
    origin: decision.origin ?? DexTrustOrigin.tofu,
    pinnedAtMs: store.clock.now().millisecondsSinceEpoch,
  );
}

/// Boot verification for the Echo APK directory. Same
/// quarantine contract as [verifyInstalledJarDir]; file names
/// are `<repoTag>@<id>.apk`, identity `echo:<repoTag>:<id>`.
Future<List<File>> verifyInstalledEchoDir({
  required Directory dir,
  required DexTrustPinStore store,
  ApkTrustInfoFetcher? trustInfoFetcher,
}) async {
  DexQuarantine.setVerifying(DexEcosystem.echo, true);
  try {
    await store.ensureLoaded();
    await store.writeMirror();
    if (!await dir.exists()) return const [];
    final files = await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.apk'))
        .cast<File>()
        .toList();
    for (final bak in await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.apk.bak'))
        .cast<File>()
        .toList()) {
      final finalPath = bak.path.substring(0, bak.path.length - 4);
      final name = _echoStem(finalPath);
      final pin = await store.pinFor(echoIdentity(name));
      final finalFile = File(finalPath);
      if (!await finalFile.exists()) {
        await bak.rename(finalPath);
        if (!files.any((f) => f.path == finalPath)) files.add(File(finalPath));
        continue;
      }
      if (pin == null) continue;
      final finalOk = await _hashFile(finalFile) == pin.hash;
      if (!finalOk && await _hashFile(bak) == pin.hash) {
        await finalFile.delete();
        await bak.rename(finalPath);
        if (!files.any((f) => f.path == finalPath)) files.add(File(finalPath));
      }
    }
    final verified = <File>[];
    const chunk = 4;
    for (var i = 0; i < files.length; i += chunk) {
      final slice = files.skip(i).take(chunk);
      final results = await Future.wait(
        slice.map((file) async {
          final name = _echoStem(file.path);
          final identity = echoIdentity(name);
          String? hash;
          var unreadable = false;
          try {
            if (!await hasZipMagic(file)) unreadable = true;
            hash = await _hashFile(file);
          } catch (_) {
            unreadable = true;
          }
          ApkTrustInfo? info;
          if (trustInfoFetcher != null && !unreadable) {
            try {
              info = await trustInfoFetcher(file.path);
            } catch (_) {
              info = null;
            }
          }
          if (info == null) unreadable = true;
          final pin = await store.pinFor(identity);
          final decision = evaluateDexBoot(
            pin: pin,
            hash: hash,
            signers: info?.signers ?? const [],
            pinStoreCorrupt: store.corrupt,
            unreadable: unreadable,
          );
          if (decision.allowed) {
            DexQuarantine.remove(identity);
            return file;
          }
          logDexTrustVerdict(DexEcosystem.echo, decision.reason!);
          DexQuarantine.put(
            DexQuarantineEntry(
              identity: identity,
              ecosystem: DexEcosystem.echo,
              displayName: name,
              filePath: file.path,
              reason: decision.reason!,
              hash: hash ?? '',
              signers: info?.signers ?? const [],
              code: info?.code ?? pin?.code ?? 0,
              permissions: info?.permissions ?? const [],
            ),
          );
          return null;
        }),
      );
      verified.addAll(results.whereType<File>());
    }
    return verified;
  } finally {
    DexQuarantine.setVerifying(DexEcosystem.echo, false);
  }
}

String _echoStem(String path) {
  final name = path.split('/').last;
  return name.endsWith('.apk')
      ? name.substring(0, name.length - '.apk'.length)
      : name;
}

/// Hutatsu pin identity (R2.3): channel-scoped like CloudStream,
/// because the same site id in the official and community channels is
/// two artifacts with different trust. Mirrors the identity the
/// Kotlin loader checks against the pin mirror.
String hutatsuIdentity(String channel, String siteId) =>
    dexIdentity(DexEcosystem.hutatsu, siteId, tag: channel);

/// A staged Hutatsu package that passed the gate: the pin to record
/// plus the manifest package name the native loader needs.
class HutatsuVerifiedApk {
  const HutatsuVerifiedApk({required this.pin, required this.packageName});

  final DexTrustPin pin;
  final String packageName;
}

/// Verifies a staged Hutatsu managed-extension APK (R2.3), Echo
/// pattern with the channel deciding what the index hash proves:
///
/// * official: the hash comes from the Ed25519-signed index (R2.2),
///   so a match is index-verified origin — first install may be
///   silent and signer-consistent updates run in the background.
/// * community: the hash is download consistency only — first
///   install is explicit TOFU and every hash-changing update needs
///   explicit confirmation, even with a matching signer.
///
/// Trust info is mandatory: a null/unreadable manifest (no package,
/// no versionCode) is fail-closed unreadable, never TOFU material.
/// Signer continuity across updates is the pin's job, exactly as in
/// [evaluateDexInstall] (changed/missing signer = confirmation,
/// downgrade/same-version rebuild = hard reject).
Future<HutatsuVerifiedApk> verifyStagedHutatsuApk({
  required String channel,
  required String siteId,
  required String displayName,
  required String indexHash,
  required File staging,
  required DexTrustPinStore store,
  required ApkTrustInfoFetcher trustInfoFetcher,
  DexTrustConfirm? confirm,
  String repoLabel = '',
}) async {
  final identity = hutatsuIdentity(channel, siteId);
  if ((channel != 'official' && channel != 'community') ||
      !isSafeDexIdentityPart(siteId)) {
    throw const DexTrustRefused(DexTrustReason.unreadable);
  }
  await store.ensureLoaded();
  final pin = await store.pinFor(identity);
  String? hash;
  var unreadable = false;
  try {
    final size = await staging.length();
    if (size == 0 || size > dexMaxFileBytes) {
      throw DexTrustRefused(
        size > dexMaxFileBytes
            ? DexTrustReason.fileTooLarge
            : DexTrustReason.unreadable,
        displayName: displayName,
      );
    }
    if (!await hasZipMagic(staging)) unreadable = true;
    hash = await _hashFile(staging);
  } on DexTrustRefused {
    rethrow;
  } catch (_) {
    unreadable = true;
  }
  ApkTrustInfo? info;
  if (!unreadable) {
    try {
      info = await trustInfoFetcher(staging.path);
    } catch (_) {
      info = null;
    }
  }
  if (info == null ||
      info.packageName.isEmpty ||
      !isSafeDexIdentityPart(info.packageName) ||
      info.code <= 0) {
    unreadable = true;
  }
  final code = info?.code ?? 0;
  final decision = evaluateDexInstall(
    pin: pin,
    hash: hash,
    signers: info?.signers ?? const [],
    code: code,
    indexHash: IntegrityField.parse(indexHash),
    pinStoreCorrupt: store.corrupt,
    unreadable: unreadable,
    indexHashConsistencyOnly: channel == 'community',
  );
  if (decision.rejected) {
    logDexTrustVerdict(DexEcosystem.hutatsu, decision.reason!);
    throw DexTrustRefused(decision.reason!, displayName: displayName);
  }
  if (decision.needsConfirm) {
    logDexTrustVerdict(DexEcosystem.hutatsu, decision.reason!);
    final challenge = DexTrustChallenge(
      identity: identity,
      ecosystem: DexEcosystem.hutatsu,
      displayName: displayName,
      reason: decision.reason!,
      oldCode: pin?.code ?? 0,
      newCode: code,
      hash: hash!,
      signers: info?.signers ?? const [],
      permissions: info?.permissions ?? const [],
      repoLabel: repoLabel,
    );
    final accepted = confirm != null && await confirm(challenge);
    if (!accepted) {
      throw DexTrustRefused(decision.reason!, displayName: displayName);
    }
  }
  return HutatsuVerifiedApk(
    pin: DexTrustPin(
      identity: identity,
      hash: hash!,
      signers: info?.signers ?? const [],
      code: code,
      origin: decision.origin ?? DexTrustOrigin.tofu,
      pinnedAtMs: store.clock.now().millisecondsSinceEpoch,
    ),
    packageName: info!.packageName,
  );
}
