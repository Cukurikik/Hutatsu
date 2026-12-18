import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';

import '../async/single_flight.dart';
import '../hive/safe_box.dart';
import '../logging/error_reporting.dart';
import '../platform/app_paths.dart';
import '../time/clock.dart';

/// Gerbang kepercayaan DEX (ronde 52).
///
/// Model kepercayaan yang jujur:
/// * Index modern Mihon/Aniyomi menyatakan `signingKey` level-repo
///   (fingerprint SHA-256 sertifikat penandatangan). Cocok = bukti asal
///   menurut repo yang ditambahkan pengguna, bukan bukti ekstensi baik.
/// * Index legacy dan CloudStream tidak menyatakan integritas apa pun:
///   instal pertama adalah TOFU dengan konfirmasi eksplisit, lalu pin
///   hash (+ penandatangan bila terbaca) menjaga kontinuitas update/boot.
/// * Ekstensi lama tanpa pin dikarantina sampai pengguna mengonfirmasi
///   per ekstensi; tidak pernah di-pin diam-diam dan tidak diklaim
///   terverifikasi mundur.
/// * Sesudah lolos, DEX tetap kode akses penuh di proses aplikasi.
///   Gerbang ini kontinuitas, bukan sandbox dan bukan klaim "aman".
enum DexEcosystem {
  aniyomi,
  mihon,
  cloudstream,
  tsundoku,
  ireader,
  kotatsu,
  echo,
  hutatsu,
}

enum DexTrustOrigin { indexVerified, tofu, userConfirmed, legacy }

enum DexTrustVerdict { allow, needConfirm, reject }

enum DexTrustReason {
  firstInstall,
  signerChanged,
  signerMissing,
  hashMismatchIndex,
  hashChangedSameVersion,
  hashChangedUnsignedUpdate,

  /// Hash changed on update in a consistency-only ecosystem
  /// (Echo): the index proves nothing about the new bytes, so
  /// even a matching signer does not make the update silent.
  hashChangedUpdate,
  downgrade,
  legacyUnpinned,
  unreadable,
  pinStoreCorrupt,
  malformedIntegrityField,
  indexSignerMismatch,
  packageMismatch,
  versionUnknown,
  versionMismatch,
  hashMismatchPin,
  fileTooLarge,
}

class DexTrustDecision {
  const DexTrustDecision(this.verdict, {this.reason, this.origin});

  final DexTrustVerdict verdict;
  final DexTrustReason? reason;

  /// Origin recorded on the pin when an install is allowed (or confirmed).
  final DexTrustOrigin? origin;

  bool get allowed => verdict == DexTrustVerdict.allow;
  bool get needsConfirm => verdict == DexTrustVerdict.needConfirm;
  bool get rejected => verdict == DexTrustVerdict.reject;
}

/// One pinned extension identity. Identity is ecosystem + package (APK) or
/// ecosystem + repo-tag + internalName (CloudStream, whose same-named
/// plugins from different repos install independently by design).
class DexTrustPin {
  const DexTrustPin({
    required this.identity,
    required this.hash,
    required this.signers,
    required this.code,
    required this.origin,
    required this.pinnedAtMs,
  });

  final String identity;
  final String hash;
  final List<String> signers;
  final int code;
  final DexTrustOrigin origin;
  final int pinnedAtMs;

  Map<String, Object?> toJson() => {
    'hash': hash,
    'signers': signers,
    'code': code,
    'origin': origin.name,
    'pinnedAtMs': pinnedAtMs,
  };

  static DexTrustPin? fromJson(String identity, Object? raw) {
    if (raw is! Map) return null;
    final hash = normalizeFingerprint('${raw['hash'] ?? ''}');
    if (hash == null) return null;
    final signers = <String>[];
    final rawSigners = raw['signers'];
    if (rawSigners is List) {
      for (final s in rawSigners) {
        if (s is! String) return null;
        final n = normalizeFingerprint(s);
        // Signer duplikat di pin tersimpan = store korup,
        // bukan kontinuitas yang bisa dipercaya sebagian.
        if (n == null || signers.contains(n)) return null;
        signers.add(n);
      }
    } else if (rawSigners != null) {
      return null;
    }
    final code = raw['code'];
    // Kode wajib int >= 0 (0 = versi lama tak diketahui):
    // negatif/pecahan dari store korup tidak boleh
    // melumpuhkan cek downgrade (code < pin.code).
    if (code is! int || code < 0) return null;
    final origin = DexTrustOrigin.values
        .where((o) => o.name == raw['origin'])
        .firstOrNull;
    if (origin == null) return null;
    final pinnedAtMs = raw['pinnedAtMs'];
    if (pinnedAtMs != null && (pinnedAtMs is! int || pinnedAtMs < 0)) {
      return null;
    }
    return DexTrustPin(
      identity: identity,
      hash: hash,
      signers: signers..sort(),
      code: code,
      origin: origin,
      pinnedAtMs: pinnedAtMs is int ? pinnedAtMs : 0,
    );
  }
}

/// What the confirmation dialog shows. Carries no download URL; the repo
/// label is the host/name the sources UI already displays.
class DexTrustChallenge {
  const DexTrustChallenge({
    required this.identity,
    required this.ecosystem,
    required this.displayName,
    required this.reason,
    required this.oldCode,
    required this.newCode,
    required this.hash,
    required this.signers,
    required this.permissions,
    this.repoLabel = '',
  });

  final String identity;
  final DexEcosystem ecosystem;
  final String displayName;
  final DexTrustReason reason;
  final int oldCode;
  final int newCode;
  final String hash;
  final List<String> signers;
  final List<String> permissions;
  final String repoLabel;
}

typedef DexTrustConfirm = Future<bool> Function(DexTrustChallenge challenge);

/// Thrown when the gate refuses (or the user declines) an install. UI maps
/// [reason] to a localized, honest message; non-UI callers treat it as a
/// failed install and keep the old version.
class DexTrustRefused implements Exception {
  const DexTrustRefused(this.reason, {this.displayName = ''});

  final DexTrustReason reason;
  final String displayName;

  /// True when explicit user confirmation in Sources can resolve
  /// this refusal (ronde 55 auto-update classification). Hard
  /// rejects (downgrade, index mismatch, malformed integrity,
  /// unreadable, ...) are never presented as confirmable.
  bool get isDeferrable => switch (reason) {
    DexTrustReason.firstInstall ||
    DexTrustReason.signerChanged ||
    DexTrustReason.signerMissing ||
    DexTrustReason.hashChangedUnsignedUpdate ||
    DexTrustReason.hashChangedUpdate => true,
    _ => false,
  };

  @override
  String toString() => 'Extension blocked by the trust gate (${reason.name}).';
}

/// Normalizes a SHA-256 hex fingerprint: lowercase, separators stripped.
/// Returns null for anything that is not exactly 64 hex characters, so a
/// malformed integrity field can never compare equal by accident.
String? normalizeFingerprint(String raw) {
  final cleaned = raw.trim().toLowerCase().replaceAll(RegExp(r'[:\s-]'), '');
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(cleaned)) return null;
  return cleaned;
}

/// Result of reading an integrity field from an index: absent, a valid
/// normalized value, or present-but-malformed (never silently absent).
class IntegrityField {
  const IntegrityField.absent() : value = null, malformed = false;
  const IntegrityField.valid(this.value) : malformed = false;
  const IntegrityField.malformed() : value = null, malformed = true;

  final String? value;
  final bool malformed;

  static IntegrityField parse(Object? raw) {
    if (raw == null) return const IntegrityField.absent();
    if (raw is! String) return const IntegrityField.malformed();
    // Present but empty is malformed, not absent (R52 review MEDIUM-2):
    // an index that declares the field must declare a real fingerprint.
    if (raw.trim().isEmpty) return const IntegrityField.malformed();
    final normalized = normalizeFingerprint(raw);
    return normalized == null
        ? const IntegrityField.malformed()
        : IntegrityField.valid(normalized);
  }
}

bool _sameSigners(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  final sa = [...a]..sort();
  final sb = [...b]..sort();
  for (var i = 0; i < sa.length; i++) {
    if (sa[i] != sb[i]) return false;
  }
  return true;
}

/// The one decision function for install/update across all three DEX
/// ecosystems. Pure: every input is a value, so the matrix is unit-tested
/// without files, channels, or a device.
DexTrustDecision evaluateDexInstall({
  required DexTrustPin? pin,
  required String? hash,
  required List<String> signers,
  required int code,
  IntegrityField indexHash = const IntegrityField.absent(),
  IntegrityField indexSigner = const IntegrityField.absent(),
  bool pinStoreCorrupt = false,
  bool unreadable = false,

  /// Ronde 57 (Kotatsu plugin JAR) / 59 (Echo APK): the index
  /// hash is only download consistency — index and file can be
  /// replaced together — so a matching hash never makes a
  /// first install silent (explicit TOFU) and never makes a
  /// hash-changing update silent (explicit confirmation, even
  /// when the signer matches: R59 review MEDIUM-1). A
  /// mismatching/malformed hash still hard-rejects above.
  bool indexHashConsistencyOnly = false,
}) {
  if (pinStoreCorrupt) {
    return const DexTrustDecision(
      DexTrustVerdict.reject,
      reason: DexTrustReason.pinStoreCorrupt,
    );
  }
  if (indexHash.malformed || indexSigner.malformed) {
    return const DexTrustDecision(
      DexTrustVerdict.reject,
      reason: DexTrustReason.malformedIntegrityField,
    );
  }
  if (unreadable || hash == null) {
    return const DexTrustDecision(
      DexTrustVerdict.reject,
      reason: DexTrustReason.unreadable,
    );
  }
  if (indexHash.value != null && indexHash.value != hash) {
    return const DexTrustDecision(
      DexTrustVerdict.reject,
      reason: DexTrustReason.hashMismatchIndex,
    );
  }
  final indexHashVerified = indexHash.value != null;
  var indexSignerVerified = false;
  if (indexSigner.value != null) {
    if (!signers.contains(indexSigner.value)) {
      // The repo declares a signer and this file is not signed by it (or
      // its signer cannot be read). No confirmation button can make that
      // proven, so this is a hard reject, not a dialog.
      return const DexTrustDecision(
        DexTrustVerdict.reject,
        reason: DexTrustReason.indexSignerMismatch,
      );
    }
    indexSignerVerified = true;
  }
  final indexVerified =
      (indexHashVerified && !indexHashConsistencyOnly) ||
      indexSignerVerified;

  if (pin == null) {
    if (code <= 0) {
      return const DexTrustDecision(
        DexTrustVerdict.needConfirm,
        reason: DexTrustReason.firstInstall,
        origin: DexTrustOrigin.tofu,
      );
    }
    if (indexVerified) {
      return const DexTrustDecision(
        DexTrustVerdict.allow,
        origin: DexTrustOrigin.indexVerified,
      );
    }
    return const DexTrustDecision(
      DexTrustVerdict.needConfirm,
      reason: DexTrustReason.firstInstall,
      origin: DexTrustOrigin.tofu,
    );
  }

  if (code <= 0) {
    return const DexTrustDecision(
      DexTrustVerdict.reject,
      reason: DexTrustReason.versionUnknown,
    );
  }
  if (code < pin.code) {
    return const DexTrustDecision(
      DexTrustVerdict.reject,
      reason: DexTrustReason.downgrade,
    );
  }
  if (hash == pin.hash) {
    if (code == pin.code || pin.code == 0) {
      // pin.code 0 is "unknown" (a legacy quarantine accept
      // learns no version), not a real version: the same
      // already-trusted bytes may teach the gate their real
      // code, or that artifact could never be reinstalled or
      // updated from a repo again. New bytes still confirm.
      return DexTrustDecision(DexTrustVerdict.allow, origin: pin.origin);
    }
    // Identical bytes claiming a newer version: the index/manifest pair
    // disagrees with itself.
    return const DexTrustDecision(
      DexTrustVerdict.reject,
      reason: DexTrustReason.versionMismatch,
    );
  }
  if (code == pin.code) {
    // Same version, different bytes: a silent rebuild. Hard reject even
    // when the signer matches; uninstalling is the explicit reset path.
    return const DexTrustDecision(
      DexTrustVerdict.reject,
      reason: DexTrustReason.hashChangedSameVersion,
    );
  }
  // Genuine update: version up, bytes changed (normal).
  if (pin.signers.isNotEmpty && signers.isNotEmpty) {
    if (_sameSigners(pin.signers, signers)) {
      if (indexHashConsistencyOnly && !indexSignerVerified) {
        // Consistency-only index (Echo): signer continuity is
        // recorded, but the index itself proves nothing about
        // these bytes, so a changed hash still needs explicit
        // confirmation — restore/auto-update defer instead of
        // installing silently (R59 review MEDIUM-1).
        return const DexTrustDecision(
          DexTrustVerdict.needConfirm,
          reason: DexTrustReason.hashChangedUpdate,
          origin: DexTrustOrigin.userConfirmed,
        );
      }
      return DexTrustDecision(
        DexTrustVerdict.allow,
        origin: indexSignerVerified ? DexTrustOrigin.indexVerified : pin.origin,
      );
    }
    return const DexTrustDecision(
      DexTrustVerdict.needConfirm,
      reason: DexTrustReason.signerChanged,
      origin: DexTrustOrigin.userConfirmed,
    );
  }
  if (pin.signers.isNotEmpty && signers.isEmpty) {
    return const DexTrustDecision(
      DexTrustVerdict.needConfirm,
      reason: DexTrustReason.signerMissing,
      origin: DexTrustOrigin.userConfirmed,
    );
  }
  if (pin.signers.isEmpty && signers.isNotEmpty) {
    if (indexSignerVerified && !indexHashConsistencyOnly) {
      return const DexTrustDecision(
        DexTrustVerdict.allow,
        origin: DexTrustOrigin.indexVerified,
      );
    }
    return const DexTrustDecision(
      DexTrustVerdict.needConfirm,
      reason: DexTrustReason.signerChanged,
      origin: DexTrustOrigin.userConfirmed,
    );
  }
  // Unsigned continuity (CloudStream, or APKs whose signer never read):
  // only an index hash can make an update silent — and for
  // consistency-only hashes (Kotatsu) not even that.
  if (indexHashVerified && !indexHashConsistencyOnly) {
    return const DexTrustDecision(
      DexTrustVerdict.allow,
      origin: DexTrustOrigin.indexVerified,
    );
  }
  return const DexTrustDecision(
    DexTrustVerdict.needConfirm,
    reason: DexTrustReason.hashChangedUnsignedUpdate,
    origin: DexTrustOrigin.userConfirmed,
  );
}

/// Boot/load decision for a file already on disk. Anything that is not an
/// exact pin match is quarantined (needConfirm in the sources UI), never
/// loaded silently and never pinned retroactively.
DexTrustDecision evaluateDexBoot({
  required DexTrustPin? pin,
  required String? hash,
  required List<String> signers,
  bool pinStoreCorrupt = false,
  bool unreadable = false,
}) {
  if (pinStoreCorrupt) {
    return const DexTrustDecision(
      DexTrustVerdict.needConfirm,
      reason: DexTrustReason.pinStoreCorrupt,
      origin: DexTrustOrigin.legacy,
    );
  }
  if (unreadable || hash == null) {
    return const DexTrustDecision(
      DexTrustVerdict.reject,
      reason: DexTrustReason.unreadable,
    );
  }
  if (pin == null) {
    return const DexTrustDecision(
      DexTrustVerdict.needConfirm,
      reason: DexTrustReason.legacyUnpinned,
      origin: DexTrustOrigin.legacy,
    );
  }
  if (hash != pin.hash) {
    return const DexTrustDecision(
      DexTrustVerdict.needConfirm,
      reason: DexTrustReason.hashMismatchPin,
      origin: DexTrustOrigin.userConfirmed,
    );
  }
  if (pin.signers.isNotEmpty && signers.isEmpty) {
    return const DexTrustDecision(
      DexTrustVerdict.needConfirm,
      reason: DexTrustReason.signerMissing,
      origin: DexTrustOrigin.userConfirmed,
    );
  }
  if (pin.signers.isNotEmpty && !_sameSigners(pin.signers, signers)) {
    return const DexTrustDecision(
      DexTrustVerdict.needConfirm,
      reason: DexTrustReason.signerChanged,
      origin: DexTrustOrigin.userConfirmed,
    );
  }
  return DexTrustDecision(DexTrustVerdict.allow, origin: pin.origin);
}

/// Identity helpers. Package/internal names are validated before they ever
/// become a file path (path traversal probe).
bool isSafeDexIdentityPart(String value) =>
    value.isNotEmpty &&
    value.length <= 128 &&
    !value.contains('..') &&
    // Wajib mengandung alfanumerik dan diakhiri
    // alfanumerik: '.', '-', '_' tunggal dan bentuk
    // berawalan titik bukan identitas dan tidak boleh
    // menjadi komponen path. Awalan '-' tetap sah:
    // tag repo Kotatsu adalah hex bertanda yang bisa
    // berawalan '-' dan sudah tersimpan di perangkat.
    RegExp(r'[A-Za-z0-9]').hasMatch(value) &&
    RegExp(r'^[A-Za-z0-9_\-]([A-Za-z0-9_.\-]*[A-Za-z0-9])?$')
        .hasMatch(value);

String dexIdentity(DexEcosystem ecosystem, String name, {String tag = ''}) =>
    tag.isEmpty
    ? '${ecosystem.name}:$name'
    : '${ecosystem.name}:$tag:$name';

/// SHA-256 of a file, streamed (never buffered whole).
Future<String> sha256File(File file) async {
  final digest = await sha256.bind(file.openRead()).first;
  return digest.toString();
}

/// True when [file] starts with the zip local-file magic every APK/.cs3
/// carries. A truncated/non-zip download is unreadable, not TOFU material.
Future<bool> hasZipMagic(File file) async {
  try {
    final raf = await file.open();
    try {
      final head = await raf.read(4);
      return head.length == 4 &&
          head[0] == 0x50 &&
          head[1] == 0x4b &&
          head[2] == 0x03 &&
          head[3] == 0x04;
    } finally {
      await raf.close();
    }
  } catch (_) {
    return false;
  }
}

/// Native APK facts read without executing the extension: manifest package,
/// versionCode, signer certificate fingerprints, requested permissions.
class ApkTrustInfo {
  const ApkTrustInfo({
    required this.packageName,
    required this.code,
    required this.signers,
    required this.permissions,
  });

  final String packageName;
  final int code;
  final List<String> signers;
  final List<String> permissions;

  static ApkTrustInfo? fromChannel(Object? raw) {
    if (raw is! Map) return null;
    final signers = <String>[];
    final rawSigners = raw['signers'];
    if (rawSigners != null) {
      if (rawSigners is! List) return null;
      for (final s in rawSigners) {
        if (s is! String) return null;
        final n = normalizeFingerprint(s);
        // Signer malformed tidak dibuang diam-diam: info
        // yang tidak utuh wajib gagal tertutup, bukan
        // terbaca sebagai APK tak bertanda tangan.
        if (n == null || signers.contains(n)) return null;
        signers.add(n);
      }
    }
    final permissions = <String>[];
    final rawPermissions = raw['permissions'];
    if (rawPermissions != null) {
      if (rawPermissions is! List) return null;
      for (final p in rawPermissions) {
        if (p is! String) return null;
        permissions.add(p);
      }
    }
    final code = raw['versionCode'];
    if (code != null && (code is! int || code < 0)) return null;
    final packageName = raw['packageName'];
    if (packageName != null && packageName is! String) return null;
    return ApkTrustInfo(
      packageName: packageName is String ? packageName : '',
      code: code is int ? code : 0,
      signers: signers..sort(),
      permissions: permissions,
    );
  }
}

/// Pin persistence: Hive box (Dart) + a JSON mirror file the Kotlin loaders
/// read at the classloader choke point (boot/dormant/worker paths never
/// pass through Dart install code). Pins are device-local trust: they are
/// deliberately excluded from backups, so restoring a backup can never
/// import trust.
class DexTrustPinStore {
  DexTrustPinStore({Box<dynamic>? box, File? mirrorFile, Clock? clock})
    : _box = box,
      _mirrorFile = mirrorFile,
      _clock = clock ?? const SystemClock();

  static const String boxName = 'dex_trust_pins';

  Box<dynamic>? _box;
  File? _mirrorFile;
  final Clock _clock;
  bool _corrupt = false;
  final Map<String, DexTrustPin> _cache = {};
  bool _loaded = false;
  final SingleFlight<String, void> _loadFlight = SingleFlight();
  Future<void> _mirrorTail = Future<void>.value();
  int _mirrorSeq = 0;

  static DexTrustPinStore? _shared;
  static DexTrustPinStore shared() => _shared ??= DexTrustPinStore();

  /// Test seam: replace the shared store (null restores the default).
  static void debugSetShared(DexTrustPinStore? store) => _shared = store;

  bool get corrupt => _corrupt;
  Clock get clock => _clock;

  /// Loads the pin box exactly once. Concurrent boot callers (the
  /// Aniyomi/Mihon/CloudStream microtasks share this store before the pin
  /// box is opened) join the same in-flight load via [SingleFlight]
  /// instead of observing an empty cache (R52 review HIGH-2: the old
  /// `_loaded = true` before the await let racers see no pins and write
  /// an empty native mirror over the real one).
  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loadFlight.run('load', _loadOnce);
  }

  Future<void> _loadOnce() async {
    try {
      _box ??= Hive.isBoxOpen(boxName)
          ? Hive.box<dynamic>(boxName)
          : await openBoxSafely<dynamic>(boxName);
      for (final key in _box!.keys) {
        final identity = '$key';
        final pin = DexTrustPin.fromJson(identity, _box!.get(key));
        if (pin == null) {
          // One malformed record quarantines everything: a store that
          // cannot be read whole must not be trusted in part, and must
          // never be reset silently.
          _corrupt = true;
          _cache.clear();
          _loaded = true;
          await _resolveMirror();
          return;
        }
        _cache[identity] = pin;
      }
    } catch (_) {
      _corrupt = true;
      _cache.clear();
    }
    _loaded = true;
    await _resolveMirror();
  }

  Future<void> _resolveMirror() async {
    if (_mirrorFile != null) return;
    try {
      const channel = MethodChannel('zangetsu/aniyomi');
      final path = await channel.invokeMethod<String>('dexTrustMirrorPath');
      if (path != null && path.isNotEmpty) {
        _mirrorFile = File(path);
        return;
      }
    } catch (_) {
      // Host/tests: fall through to the support-dir mirror.
    }
    try {
      final dir = await getWritableAppDirectory();
      _mirrorFile = File('${dir.path}/dex_trust_pins.json');
    } catch (_) {
      _mirrorFile = null;
    }
  }

  Future<DexTrustPin?> pinFor(String identity) async {
    await ensureLoaded();
    if (_corrupt) return null;
    return _cache[identity];
  }

  Future<List<DexTrustPin>> allPins() async {
    await ensureLoaded();
    return _cache.values.toList();
  }

  /// Writes a pin (Hive + native mirror). When the store was corrupt, an
  /// explicit per-extension confirmation starts a fresh store containing
  /// only that pin; every other extension stays quarantined as legacy.
  Future<void> putPin(DexTrustPin pin) async {
    await ensureLoaded();
    if (_corrupt) {
      _cache.clear();
      _corrupt = false;
      try {
        await _box?.clear();
      } catch (_) {}
    }
    _cache[pin.identity] = pin;
    try {
      await _box?.put(pin.identity, pin.toJson());
    } catch (_) {}
    await writeMirror();
  }

  Future<void> removePin(String identity) async {
    await ensureLoaded();
    _cache.remove(identity);
    try {
      await _box?.delete(identity);
    } catch (_) {}
    await writeMirror();
  }

  /// Rewrites the native mirror from the Dart-side pins, atomically
  /// (temp file + rename in the same directory).
  Future<void> writeMirror() {
    // Serialize mirror writes and never write before the load finished:
    // a boot racer must not replace the native pins with an empty cache,
    // and concurrent putPin calls must not share one temp file.
    final run = _mirrorTail.then((_) => _writeMirrorOnce());
    _mirrorTail = run.catchError((_) {});
    return run;
  }

  Future<void> _writeMirrorOnce() async {
    await ensureLoaded();
    await _resolveMirror();
    final mirror = _mirrorFile;
    if (mirror == null) return;
    try {
      await mirror.parent.create(recursive: true);
      final payload = jsonEncode({
        'version': 1,
        'pins': {
          for (final pin in _cache.values)
            pin.identity: {
              'hash': pin.hash,
              'signers': pin.signers,
              'code': pin.code,
              'origin': pin.origin.name,
            },
        },
      });
      final tmp = File('${mirror.path}.tmp.${_mirrorSeq++}');
      await tmp.writeAsString(payload, flush: true);
      await tmp.rename(mirror.path);
    } catch (_) {
      // Mirror write failure must not crash install; the native gate then
      // refuses the load (fail-closed) and the caller restores the old file.
    }
  }
}

/// Per-identity install serialization: two installs of the same extension
/// (one honest, one signer-swapped) can never interleave pin/file writes.
abstract final class DexTrustLocks {
  static final Map<String, Future<void>> _tails = {};

  static Future<T> run<T>(String identity, Future<T> Function() body) {
    final previous = _tails[identity] ?? Future<void>.value();
    final completer = Completer<void>();
    _tails[identity] = completer.future;
    return previous.then((_) => body()).whenComplete(() {
      completer.complete();
      if (identical(_tails[identity], completer.future)) {
        _tails.remove(identity);
      }
    });
  }
}

/// One quarantined on-disk extension: present, not loaded, awaiting an
/// explicit per-extension confirmation in the sources UI.
class DexQuarantineEntry {
  const DexQuarantineEntry({
    required this.identity,
    required this.ecosystem,
    required this.displayName,
    required this.filePath,
    required this.reason,
    required this.hash,
    required this.signers,
    required this.code,
    required this.permissions,
  });

  final String identity;
  final DexEcosystem ecosystem;
  final String displayName;
  final String filePath;
  final DexTrustReason reason;
  final String hash;
  final List<String> signers;
  final int code;
  final List<String> permissions;
}

/// In-memory quarantine + verifying state, filled by boot verification and
/// read by the sources screens. Not persisted: it is recomputed from disk
/// + pins every boot, so it can never claim a stale verdict.
abstract final class DexQuarantine {
  static final Map<String, DexQuarantineEntry> _entries = {};
  static final Set<DexEcosystem> _verifying = {};
  static final List<void Function()> _listeners = [];

  static List<DexQuarantineEntry> entriesFor(DexEcosystem ecosystem) =>
      _entries.values.where((e) => e.ecosystem == ecosystem).toList();

  static bool isVerifying(DexEcosystem ecosystem) =>
      _verifying.contains(ecosystem);

  static bool isQuarantined(String identity) => _entries.containsKey(identity);

  static void setVerifying(DexEcosystem ecosystem, bool value) {
    if (value) {
      _verifying.add(ecosystem);
    } else {
      _verifying.remove(ecosystem);
    }
    _notify();
  }

  static void put(DexQuarantineEntry entry) {
    _entries[entry.identity] = entry;
    _notify();
  }

  static void remove(String identity) {
    if (_entries.remove(identity) != null) _notify();
  }

  static void clearEcosystem(DexEcosystem ecosystem) {
    _entries.removeWhere((_, e) => e.ecosystem == ecosystem);
    _notify();
  }

  static void addListener(void Function() listener) =>
      _listeners.add(listener);
  static void removeListener(void Function() listener) =>
      _listeners.remove(listener);

  static void _notify() {
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  static void debugReset() {
    _entries.clear();
    _verifying.clear();
    _notify();
  }
}

/// Observability for gate verdicts: reason + ecosystem only. Never a URL,
/// package name, file name, hash, or fingerprint.
void logDexTrustVerdict(DexEcosystem ecosystem, DexTrustReason reason) {
  ErrorReporting.debug(
    'dex gate ${ecosystem.name} ${reason.name}',
    context: 'dexgate',
  );
}
