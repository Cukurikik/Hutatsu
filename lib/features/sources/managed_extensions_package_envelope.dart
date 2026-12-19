/// Pipeline envelope paket Ekstensi Terkelola:
/// index bertanda tangan -> manifest -> byte paket
/// + entry terverifikasi hash, fail-closed.
///
/// Ronde verifier sebelumnya membuktikan asal index
/// (envelope Ed25519 schema v2 + pin kunci publik,
/// pin produksi masih kosong sampai owner/pipeline
/// publish pertama). Ronde ini menutup sisi paketnya:
/// byte artefak dan entry hanya dipercaya bila
/// SHA-256-nya sama persis dengan `sha256` /
/// `entrySha256` di manifest yang lahir dari index
/// terverifikasi itu. Tidak ada jalur lain: paket
/// tanpa index bertanda tangan, hash tak cocok,
/// ukuran lewat cap, index basi/masa depan jauh,
/// atau manifest tak ada di index semuanya ditolak
/// dengan status jujur tertutup — bukan layar
/// kosong, bukan katalog/paket karangan.
///
/// Aturan keras lapisan ini:
/// - gerbang Kids/incognito/identitas belum termuat
///   diperiksa sebelum cache/transport disentuh dan
///   sesudah keduanya kembali; pembaca gerbang
///   melempar = tertutup. Gerbang tertutup tidak
///   menyajikan paket terakhir bagus sekalipun.
/// - komunitas tidak pernah otomatis: kandidat
///   komunitas tanpa persetujuan manual eksplisit
///   pengguna ditolak sebelum transport/cache;
///   dengan persetujuan pun hash/tanda tangan/cap
///   yang sama tetap wajib (pertahanan berlapis).
/// - kode arbitrer tidak dijalankan di sini: hasil
///   hanya byte terverifikasi tak bisa diubah untuk
///   loader deklaratif pemanggil. Tidak ada API
///   pasang/eksekusi/DEX di file ini.
/// - cache paket terakhir bagus hanya disajikan
///   sesudah diverifikasi ulang terhadap manifest
///   index saat ini (hash persis); cache rusak/
///   diubah lokal tidak dipercaya dan tidak
///   menimpa apa pun. Kandidat jaringan rusak tidak
///   menimpa cache bagus.
/// - kegagalan kandidat dengan paket terakhir bagus
///   yang sah menyajikan paket itu bersama status
///   gagalnya (jujur offline), bukan layar kosong.
/// - nol API key/account ID/kunci privat: pin hanya
///   kunci publik index yang sudah ada; transport
///   seam pemanggil wajib tanpa kredensial, tanpa
///   redirect, dan cap aliran sebelum byte sampai
///   sini (cap diperiksa ulang di sini).
library;

import 'dart:async';
import 'dart:typed_data';

import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import 'managed_extensions_index_signature.dart';
import 'managed_extensions_offline_status.dart';
import 'managed_extensions_tv_screen.dart';

/// Kepercayaan kandidat paket menurut rencana
/// katalog host. Pemanggil wajib menurunkannya dari
/// sumber katalog terverifikasi, bukan dari byte
/// paket/index itu sendiri.
enum ManagedExtensionsPackageTrust {
  /// Resmi terkelola otomatis dari index resmi.
  officialManaged,

  /// Komunitas belum terverifikasi: hanya manual.
  communityUnverified,
}

/// Kegagalan pipeline paket, tertutup dan jujur.
/// Hanya jenis ini yang sampai pemanggil/UI; pesan
/// mentah transport (bisa memuat URL) tidak pernah
/// diteruskan.
enum ManagedExtensionsPackageFailure {
  none,
  gateBlocked,

  /// Envelope index ditolak verifier Ed25519/pin
  /// (termasuk pin produksi belum diisi owner).
  indexSignatureRejected,

  /// Index lolos tanda tangan tetapi parser ketat
  /// menolaknya (cap/blacklist/field kredensial).
  invalidIndex,

  /// generatedAt index melewati umur maksimum.
  indexStale,

  /// generatedAt index terlalu jauh di masa depan.
  indexFromFuture,

  /// Index kandidat lebih tua dari paket terakhir
  /// bagus yang tampil (anti-rollback).
  rollbackRejected,

  /// Plugin tidak ada di index terverifikasi.
  manifestNotInIndex,

  /// Manifest bukan kind extension.
  unsupportedKind,

  /// Komunitas tanpa persetujuan manual eksplisit.
  communityRequiresManualConsent,

  /// Manifest NSFW tanpa toggle 18+ profil dewasa.
  nsfwNeedsAdultToggle,

  packageEmpty,
  packageTooLarge,
  packageHashMismatch,
  entryEmpty,
  entryTooLarge,
  entryHashMismatch,

  /// Transport gagal (jaringan/HTTP/timeout seam).
  transportFailed,
}

/// Byte paket + entry yang sudah lolos seluruh
/// verifikasi. Tak bisa diubah; mutasi byte asal
/// sesudah verifikasi tidak mengubah salinan ini.
class ManagedExtensionsVerifiedPackage {
  ManagedExtensionsVerifiedPackage({
    required this.manifest,
    required List<int> packageBytes,
    required List<int> entryBytes,
    required this.indexGeneratedAt,
    required this.provenance,
    required this.fromCache,
    this.keyId,
  }) : packageBytes = Uint8List.fromList(packageBytes),
       entryBytes = Uint8List.fromList(entryBytes);

  final HutatsuPluginManifest manifest;
  final Uint8List packageBytes;
  final Uint8List entryBytes;
  final DateTime indexGeneratedAt;
  final ManagedExtIndexProvenance provenance;

  /// True bila byte berasal dari cache terakhir
  /// bagus yang diverifikasi ulang, bukan jaringan.
  final bool fromCache;

  /// keyId pin yang memverifikasi index; null hanya
  /// untuk index bawaan aplikasi (pengecualian
  /// Ed25519 eksplisit tanda tangan paket aplikasi).
  final String? keyId;
}

/// Hasil satu resolusi paket. [served] adalah paket
/// yang boleh dipakai pemanggil: kandidat baru yang
/// lolos, cache terakhir bagus terverifikasi ulang,
/// atau paket terakhir bagus sebelumnya. Bila
/// [failure] bukan none tetapi [served] ada, UI
/// wajib menampilkan status gagal/offline itu
/// bersama paketnya — jujur, bukan layar kosong
/// dan bukan sukses karangan.
class ManagedExtensionsPackageOutcome {
  const ManagedExtensionsPackageOutcome({
    this.served,
    this.failure = ManagedExtensionsPackageFailure.none,
    this.servedFromLastGood = false,
    this.indexSignatureReject,
  });

  final ManagedExtensionsVerifiedPackage? served;
  final ManagedExtensionsPackageFailure failure;

  /// True bila [served] adalah paket sebelumnya
  /// karena kandidat saat ini gagal.
  final bool servedFromLastGood;

  /// Rincian penolakan verifier index bila
  /// [failure] adalah indexSignatureRejected.
  final ManagedExtensionsIndexSignatureReject?
  indexSignatureReject;

  bool get hasPackage => served != null;
  bool get isFreshSuccess =>
      served != null &&
      failure == ManagedExtensionsPackageFailure.none &&
      !servedFromLastGood;
}

/// Entri cache paket device-local. Hanya byte yang
/// sudah lolos verifikasi hash yang boleh ditulis
/// pipeline; dibaca ulang selalu diverifikasi lagi.
class ManagedExtensionsPackageCacheEntry {
  const ManagedExtensionsPackageCacheEntry({
    required this.packageBytes,
    required this.entryBytes,
  });

  final List<int> packageBytes;
  final List<int> entryBytes;
}

/// Seam transport byte paket/entry. Implementasi
/// produksi pemanggil wajib: HTTPS URL manifest
/// apa adanya, tanpa Authorization/Cookie, redirect
/// mati, cap aliran (artefak
/// [hutatsuPluginArtifactMaxBytes], entry
/// [hutatsuPluginEntryMaxBytes]) dan timeout total.
/// Pipeline memeriksa cap + hash lagi di sini.
typedef ManagedExtensionsPackageTransport =
    Future<List<int>> Function(Uri uri);

typedef ManagedExtensionsPackageCacheRead =
    Future<ManagedExtensionsPackageCacheEntry?> Function(
      String pluginId,
    );

typedef ManagedExtensionsPackageCacheWrite =
    Future<void> Function(
      String pluginId,
      ManagedExtensionsPackageCacheEntry entry,
    );

class ManagedExtensionsPackagePipeline {
  ManagedExtensionsPackagePipeline({
    required ManagedExtensionsPackageTransport transport,

    /// Transport entry terpisah (cap aliran entry
    /// 1 MiB di seam transport/cache). Null = pakai
    /// [transport] yang sama seperti sebelumnya;
    /// cap + hash entry tetap diperiksa di sini.
    ManagedExtensionsPackageTransport? entryTransport,
    ManagedExtensionsPackageCacheRead? cacheRead,
    ManagedExtensionsPackageCacheWrite? cacheWrite,
    ManagedExtensionsTvGate Function()? gateReader,

    /// Pembaca scope profil aktif (seam transport/
    /// cache). Bila diisi, resolusi terikat scope
    /// awal: scope tak diketahui/berganti di tengah
    /// cache/transport = gateBlocked, hasil profil
    /// lama tidak disajikan/ditulis ke profil baru.
    String? Function()? profileScopeReader,
    DateTime Function()? now,
    List<ManagedExtensionsIndexPin> pins =
        managedExtensionsIndexPinnedKeys,
  }) : _transport = transport,
       _entryTransport = entryTransport ?? transport,
       _cacheRead = cacheRead,
       _cacheWrite = cacheWrite,
       _gateReader = gateReader ?? (() => const ManagedExtensionsTvGate()),
       _profileScopeReader = profileScopeReader,
       _now = now ?? DateTime.now,
       _pins = pins;

  final ManagedExtensionsPackageTransport _transport;
  final ManagedExtensionsPackageTransport _entryTransport;
  final ManagedExtensionsPackageCacheRead? _cacheRead;
  final ManagedExtensionsPackageCacheWrite? _cacheWrite;
  final ManagedExtensionsTvGate Function() _gateReader;
  final String? Function()? _profileScopeReader;
  final DateTime Function() _now;
  final List<ManagedExtensionsIndexPin> _pins;

  final Map<String, Future<ManagedExtensionsPackageOutcome>>
  _inFlight = {};

  ManagedExtensionsTvGate? get _gate {
    try {
      return _gateReader();
    } catch (_) {
      return null;
    }
  }

  /// Scope profil aktif; null bila pembaca tidak
  /// diisi pemanggil lama, melempar, atau kosong.
  String? get _scope {
    try {
      final scope = _profileScopeReader?.call();
      if (scope == null || scope.isEmpty) return null;
      return scope;
    } catch (_) {
      return null;
    }
  }

  /// True bila tidak ada pembaca scope (pemanggil
  /// lama) atau scope aktif masih [bound] persis.
  bool _scopeStill(String? bound) =>
      _profileScopeReader == null || _scope == bound;

  /// Resolusi paket [pluginId] dari envelope index
  /// [indexRaw]. [provenance] bundled adalah satu-
  /// satunya pengecualian Ed25519 (asset dipercaya
  /// dari tanda tangan paket aplikasi, dinyatakan
  /// eksplisit); provenance lain wajib envelope
  /// bertanda tangan pin. [lastGood] adalah paket
  /// terverifikasi sebelumnya yang boleh disajikan
  /// jujur bersama status gagal kandidat.
  Future<ManagedExtensionsPackageOutcome> resolve({
    required String indexRaw,
    required ManagedExtIndexProvenance provenance,
    required String pluginId,
    required ManagedExtensionsPackageTrust trust,
    bool manualConsent = false,
    ManagedExtensionsVerifiedPackage? lastGood,
  }) {
    final key =
        '$pluginId|${trust.name}|$manualConsent|'
        '${provenance.name}|$indexRaw';
    final running = _inFlight[key];
    if (running != null) return running;
    final future = _run(
      indexRaw: indexRaw,
      provenance: provenance,
      pluginId: pluginId,
      trust: trust,
      manualConsent: manualConsent,
      lastGood: lastGood,
    );
    _inFlight[key] = future;
    return future.whenComplete(() {
      if (identical(_inFlight[key], future)) {
        _inFlight.remove(key);
      }
    });
  }

  ManagedExtensionsPackageOutcome _failed(
    ManagedExtensionsPackageFailure failure, {
    required String pluginId,
    ManagedExtensionsVerifiedPackage? lastGood,
    ManagedExtensionsIndexSignatureReject? signatureReject,
  }) {
    final gate = _gate;
    final canServeLastGood =
        gate != null &&
        gate.isOpen &&
        lastGood != null &&
        lastGood.manifest.id == pluginId &&
        !(lastGood.manifest.nsfw && !gate.adultToggle);
    return ManagedExtensionsPackageOutcome(
      served: canServeLastGood ? lastGood : null,
      failure: failure,
      servedFromLastGood: canServeLastGood,
      indexSignatureReject: signatureReject,
    );
  }

  Future<ManagedExtensionsPackageOutcome> _run({
    required String indexRaw,
    required ManagedExtIndexProvenance provenance,
    required String pluginId,
    required ManagedExtensionsPackageTrust trust,
    required bool manualConsent,
    required ManagedExtensionsVerifiedPackage? lastGood,
  }) async {
    final gate = _gate;
    final boundScope = _scope;
    if (gate == null ||
        !gate.isOpen ||
        (_profileScopeReader != null && boundScope == null)) {
      // Gerbang tertutup/identitas belum termuat:
      // nol cache/transport dan paket terakhir bagus
      // pun tidak disajikan.
      return const ManagedExtensionsPackageOutcome(
        failure: ManagedExtensionsPackageFailure.gateBlocked,
      );
    }
    if (trust ==
            ManagedExtensionsPackageTrust.communityUnverified &&
        !manualConsent) {
      return _failed(
        ManagedExtensionsPackageFailure
            .communityRequiresManualConsent,
        pluginId: pluginId,
        lastGood: lastGood,
      );
    }

    // 1) Asal index: envelope Ed25519 + pin, kecuali
    //    bawaan aplikasi yang eksplisit dikecualikan.
    String indexPayload;
    String? keyId;
    if (provenance == ManagedExtIndexProvenance.bundled) {
      indexPayload = indexRaw;
    } else {
      final verified = managedExtensionsVerifySignedIndex(
        indexRaw,
        pins: _pins,
      );
      if (!verified.isOk) {
        return _failed(
          ManagedExtensionsPackageFailure
              .indexSignatureRejected,
          pluginId: pluginId,
          lastGood: lastGood,
          signatureReject: verified.reject,
        );
      }
      indexPayload = verified.indexRaw!;
      keyId = verified.keyId;
    }

    // 2) Parser index ketat yang sudah ada: cap,
    //    blacklist, field kredensial, umur/staleness
    //    generatedAt dan skew masa depan.
    final parsed = hutatsuPluginParseIndex(
      indexPayload,
      now: _now(),
    );
    final index = parsed.index;
    if (index == null) {
      final failure = switch (parsed.reject) {
        HutatsuPluginIndexReject.generatedAtStale =>
          ManagedExtensionsPackageFailure.indexStale,
        HutatsuPluginIndexReject.generatedAtTooFarFuture =>
          ManagedExtensionsPackageFailure.indexFromFuture,
        _ => ManagedExtensionsPackageFailure.invalidIndex,
      };
      return _failed(
        failure,
        pluginId: pluginId,
        lastGood: lastGood,
      );
    }
    if (lastGood != null &&
        lastGood.manifest.id == pluginId &&
        index.generatedAt.isBefore(lastGood.indexGeneratedAt)) {
      return _failed(
        ManagedExtensionsPackageFailure.rollbackRejected,
        pluginId: pluginId,
        lastGood: lastGood,
      );
    }

    HutatsuPluginManifest? manifest;
    for (final candidate in index.plugins) {
      if (candidate.id == pluginId) {
        manifest = candidate;
        break;
      }
    }
    if (manifest == null) {
      return _failed(
        ManagedExtensionsPackageFailure.manifestNotInIndex,
        pluginId: pluginId,
        lastGood: lastGood,
      );
    }
    if (manifest.kind != HutatsuPluginKind.extension) {
      return _failed(
        ManagedExtensionsPackageFailure.unsupportedKind,
        pluginId: pluginId,
        lastGood: lastGood,
      );
    }
    if (manifest.nsfw && !gate.adultToggle) {
      return _failed(
        ManagedExtensionsPackageFailure.nsfwNeedsAdultToggle,
        pluginId: pluginId,
        lastGood: lastGood,
      );
    }

    ManagedExtensionsVerifiedPackage verifiedPackage(
      List<int> packageBytes,
      List<int> entryBytes, {
      required bool fromCache,
    }) {
      return ManagedExtensionsVerifiedPackage(
        manifest: manifest!,
        packageBytes: packageBytes,
        entryBytes: entryBytes,
        indexGeneratedAt: index.generatedAt,
        provenance: provenance,
        fromCache: fromCache,
        keyId: keyId,
      );
    }

    // 3) Cache terakhir bagus: hanya bila hash paket
    //    + entry sama persis manifest index saat ini.
    final cacheRead = _cacheRead;
    if (cacheRead != null) {
      ManagedExtensionsPackageCacheEntry? cached;
      try {
        cached = await cacheRead(pluginId);
      } catch (_) {
        cached = null;
      }
      final gateAfterCache = _gate;
      if (gateAfterCache == null ||
          !gateAfterCache.isOpen ||
          !_scopeStill(boundScope)) {
        return const ManagedExtensionsPackageOutcome(
          failure: ManagedExtensionsPackageFailure.gateBlocked,
        );
      }
      if (manifest.nsfw && !gateAfterCache.adultToggle) {
        return _failed(
          ManagedExtensionsPackageFailure
              .nsfwNeedsAdultToggle,
          pluginId: pluginId,
          lastGood: lastGood,
        );
      }
      if (cached != null &&
          _verifyBytes(manifest, cached.packageBytes,
                  cached.entryBytes) ==
              null) {
        return ManagedExtensionsPackageOutcome(
          served: verifiedPackage(
            cached.packageBytes,
            cached.entryBytes,
            fromCache: true,
          ),
        );
      }
      // Cache rusak/berbeda hash: tidak dipercaya,
      // lanjut kandidat jaringan; cache tidak ditimpa
      // kecuali kandidat jaringan lolos penuh.
    }

    // 4) Kandidat jaringan: URL manifest apa adanya
    //    (sudah HTTPS bersih + blacklist-checked oleh
    //    parser manifest), cap lalu hash fail-closed.
    List<int> packageBytes;
    List<int> entryBytes;
    try {
      packageBytes = await _transport(
        Uri.parse(manifest.artifactUrl),
      );
      final gateMid = _gate;
      if (gateMid == null ||
          !gateMid.isOpen ||
          !_scopeStill(boundScope)) {
        return const ManagedExtensionsPackageOutcome(
          failure: ManagedExtensionsPackageFailure.gateBlocked,
        );
      }
      entryBytes = await _entryTransport(
        Uri.parse(manifest.entryUrl),
      );
    } catch (_) {
      final gateOnError = _gate;
      if (gateOnError == null ||
          !gateOnError.isOpen ||
          !_scopeStill(boundScope)) {
        // Transport seam membatalkan karena gerbang/
        // scope berganti: itu gateBlocked, bukan
        // kegagalan jaringan, dan paket terakhir
        // bagus pun tidak disajikan lintas profil.
        return const ManagedExtensionsPackageOutcome(
          failure: ManagedExtensionsPackageFailure.gateBlocked,
        );
      }
      return _failed(
        ManagedExtensionsPackageFailure.transportFailed,
        pluginId: pluginId,
        lastGood: lastGood,
      );
    }
    final gateAfter = _gate;
    if (gateAfter == null ||
        !gateAfter.isOpen ||
        !_scopeStill(boundScope)) {
      return const ManagedExtensionsPackageOutcome(
        failure: ManagedExtensionsPackageFailure.gateBlocked,
      );
    }
    if (manifest.nsfw && !gateAfter.adultToggle) {
      return _failed(
        ManagedExtensionsPackageFailure.nsfwNeedsAdultToggle,
        pluginId: pluginId,
        lastGood: lastGood,
      );
    }
    final byteFailure = _verifyBytes(
      manifest,
      packageBytes,
      entryBytes,
    );
    if (byteFailure != null) {
      return _failed(
        byteFailure,
        pluginId: pluginId,
        lastGood: lastGood,
      );
    }

    final served = verifiedPackage(
      packageBytes,
      entryBytes,
      fromCache: false,
    );
    final cacheWrite = _cacheWrite;
    final gateBeforeWrite = _gate;
    if (cacheWrite != null &&
        gateBeforeWrite != null &&
        gateBeforeWrite.isOpen &&
        _scopeStill(boundScope)) {
      try {
        await cacheWrite(
          pluginId,
          ManagedExtensionsPackageCacheEntry(
            packageBytes: served.packageBytes,
            entryBytes: served.entryBytes,
          ),
        );
      } catch (_) {
        // Gagal tulis cache tidak membatalkan paket
        // jaringan yang sudah lolos verifikasi penuh.
      }
    }
    return ManagedExtensionsPackageOutcome(served: served);
  }

  /// Null bila paket + entry lolos cap dan hash
  /// manifest persis; selain itu kegagalan tertutup.
  ManagedExtensionsPackageFailure? _verifyBytes(
    HutatsuPluginManifest manifest,
    List<int> packageBytes,
    List<int> entryBytes,
  ) {
    if (packageBytes.isEmpty) {
      return ManagedExtensionsPackageFailure.packageEmpty;
    }
    if (packageBytes.length > hutatsuPluginArtifactMaxBytes) {
      return ManagedExtensionsPackageFailure.packageTooLarge;
    }
    if (entryBytes.isEmpty) {
      return ManagedExtensionsPackageFailure.entryEmpty;
    }
    if (entryBytes.length > hutatsuPluginEntryMaxBytes) {
      return ManagedExtensionsPackageFailure.entryTooLarge;
    }
    final packageVerdict = hutatsuPluginVerifyArtifact(
      bytes: packageBytes,
      expectedSha256: manifest.sha256,
    );
    if (packageVerdict != HutatsuPluginHashVerdict.match) {
      return ManagedExtensionsPackageFailure.packageHashMismatch;
    }
    final entryVerdict = hutatsuPluginVerifyArtifact(
      bytes: entryBytes,
      expectedSha256: manifest.entrySha256,
    );
    if (entryVerdict != HutatsuPluginHashVerdict.match) {
      return ManagedExtensionsPackageFailure.entryHashMismatch;
    }
    return null;
  }
}
