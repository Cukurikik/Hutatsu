/// Seam pipeline -> loader Ekstensi Terkelola:
/// satu-satunya pintu dari envelope index/paket
/// bertanda tangan ke loader deklaratif
/// ([hutatsuPluginPrepareExecution]).
///
/// Ronde sebelumnya membuktikan dua sisi terpisah:
/// verifier Ed25519 + pin kunci publik (pin produksi
/// masih kosong, fail-closed) dan pipeline envelope
/// paket (hash/cap/anti-rollback/cache terverifikasi
/// ulang). Ronde ini menyambungkannya ke loader
/// tanpa membuka jalur pintas: paket hanya diteruskan
/// ke loader sesudah pipeline menyajikan paket
/// terverifikasi DAN seam ini memeriksa ulang asal,
/// pin, umur, cap, dan hash-nya. Kandidat tak
/// bertanda tangan, kunci tak dikenal, tanda tangan
/// salah, atau pin produksi kosong berhenti di
/// pipeline dengan status jujur dan loader tidak
/// pernah dipanggil.
///
/// Aturan keras lapisan ini:
/// - gerbang Kids/incognito/identitas belum termuat
///   diperiksa sebelum pipeline disentuh dan lagi
///   sebelum loader dipanggil; pembaca gerbang
///   melempar = tertutup. Konteks gate loader wajib
///   konsisten dengan gerbang itu, bukan klaim bebas
///   pemanggil.
/// - asal jaringan/cache wajib keyId yang ada di pin
///   seam ini (bawaan pin produksi aplikasi, kosong
///   sampai kunci owner/pipeline publish pertama —
///   tidak ada kunci karangan, nol secret di
///   aplikasi). Satu-satunya pengecualian Ed25519
///   adalah asset bawaan, eksplisit, dipercaya dari
///   tanda tangan paket aplikasi dan wajib tanpa
///   keyId. Provenance none tidak pernah diteruskan.
/// - anti-rollback dipertahankan dua lapis: pipeline
///   menolak index lebih tua dari paket terakhir
///   bagus, seam menolak paket lebih tua dari lantai
///   index terpasang yang dilaporkan pemanggil.
/// - cap ukuran + hash paket/entry diverifikasi
///   ulang di seam terhadap manifest, termasuk paket
///   dari cache: byte yang diubah sesudah pipeline
///   tidak sampai ke loader.
/// - komunitas tidak pernah terpasang otomatis dan
///   tetap berlabel belum terverifikasi + karantina:
///   tanpa persetujuan manual eksplisit DAN pelepasan
///   karantina eksplisit, loader tidak dipanggil;
///   sesudah keduanya pun label belum terverifikasi
///   tetap melekat pada hasil serah-terima.
/// - kode arbitrer tidak dijalankan: hasil hanya
///   rencana deklaratif terverifikasi dari loader.
///   Tidak ada API pasang/eksekusi/DEX di file ini;
///   pencatatan terpasang milik store install
///   pemanggil, byte komunitas milik fetcher
///   pemanggil — keduanya disambungkan saat merge,
///   bukan diduplikasi di sini.
library;

import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import 'managed_extensions_index_signature.dart';
import 'managed_extensions_offline_status.dart';
import 'managed_extensions_package_envelope.dart';
import 'managed_extensions_tv_screen.dart';

/// Kegagalan seam pipeline -> loader, tertutup dan
/// jujur. Rincian pipeline/loader tetap tersedia di
/// hasil untuk status UI, pesan mentah tidak pernah
/// diteruskan.
enum ManagedExtensionsLoaderFailure {
  none,
  gateBlocked,

  /// Pipeline tidak menyajikan paket terverifikasi
  /// (termasuk tak bertanda tangan, kunci tak
  /// dikenal, tanda tangan salah, pin kosong).
  pipelineRejected,

  /// Paket tersaji tetapi asalnya tidak dipercaya
  /// seam: provenance none, keyId tidak ada di pin
  /// seam, atau bawaan mengaku ber-keyId.
  provenanceNotTrusted,

  /// Paket lebih tua dari lantai index terpasang.
  rollbackRejected,

  /// Cap/hash paket atau entry gagal diverifikasi
  /// ulang di seam terhadap manifest.
  reverifyFailed,

  /// Komunitas masih karantina: loader tidak
  /// dipanggil sampai pelepasan eksplisit.
  communityQuarantined,

  /// Loader deklaratif menolak paket (gate fondasi,
  /// entry, hook sensitif, enabled profil).
  loaderRejected,
}

/// Hasil serah-terima pipeline -> loader. [plan]
/// hanya ada bila seluruh rantai lolos; label
/// kepercayaan selalu eksplisit supaya UI tidak
/// pernah menampilkan komunitas sebagai resmi.
class ManagedExtensionsLoaderOutcome {
  const ManagedExtensionsLoaderOutcome({
    this.plan,
    this.package,
    this.failure = ManagedExtensionsLoaderFailure.none,
    this.pipelineFailure,
    this.indexSignatureReject,
    this.loaderResult,
    this.unverifiedCommunity = false,
    this.quarantined = false,
    this.bundledExempt = false,
    this.servedFromLastGood = false,
  });

  /// Rencana deklaratif terverifikasi loader.
  final HutatsuPluginDeclarativePlan? plan;

  /// Paket terverifikasi yang diteruskan (atau yang
  /// ditahan karantina komunitas).
  final ManagedExtensionsVerifiedPackage? package;
  final ManagedExtensionsLoaderFailure failure;

  /// Kegagalan pipeline apa adanya bila ada,
  /// termasuk saat paket terakhir bagus disajikan.
  final ManagedExtensionsPackageFailure? pipelineFailure;
  final ManagedExtensionsIndexSignatureReject?
  indexSignatureReject;

  /// Hasil loader apa adanya bila loader dipanggil.
  final HutatsuPluginExecutionResult? loaderResult;

  /// True untuk komunitas: label belum terverifikasi
  /// tidak pernah hilang, termasuk sesudah karantina
  /// dilepas dan loader mengizinkan.
  final bool unverifiedCommunity;

  /// True bila komunitas ditahan karantina dan
  /// loader tidak dipanggil.
  final bool quarantined;

  /// True hanya untuk asset bawaan: pengecualian
  /// Ed25519 eksplisit tanda tangan paket aplikasi.
  final bool bundledExempt;

  /// True bila paket adalah terakhir bagus karena
  /// kandidat saat ini gagal di pipeline.
  final bool servedFromLastGood;

  bool get isAllowed =>
      plan != null &&
      failure == ManagedExtensionsLoaderFailure.none;
}

class ManagedExtensionsPipelineLoader {
  ManagedExtensionsPipelineLoader({
    required ManagedExtensionsPackagePipeline pipeline,
    ManagedExtensionsTvGate Function()? gateReader,
    List<ManagedExtensionsIndexPin> pins =
        managedExtensionsIndexPinnedKeys,
  }) : _pipeline = pipeline,
       _gateReader =
           gateReader ?? (() => const ManagedExtensionsTvGate()),
       _pins = pins;

  final ManagedExtensionsPackagePipeline _pipeline;
  final ManagedExtensionsTvGate Function() _gateReader;
  final List<ManagedExtensionsIndexPin> _pins;

  ManagedExtensionsTvGate? get _gate {
    try {
      return _gateReader();
    } catch (_) {
      return null;
    }
  }

  /// Resolusi envelope [indexRaw] lewat pipeline lalu
  /// teruskan paket terverifikasinya ke loader fase
  /// [phase]. [gateContext] wajib turunan profil
  /// aktif yang sama dengan gerbang seam; ketidak-
  /// cocokan Kids/incognito/identitas/18+ ditolak
  /// tertutup. [installedIndexFloor] adalah
  /// generatedAt index paket terpasang saat ini
  /// (anti-rollback seam). Komunitas wajib
  /// [manualConsent] dan [quarantineReleased]
  /// eksplisit; tanpa salah satunya loader tidak
  /// dipanggil.
  Future<ManagedExtensionsLoaderOutcome> load({
    required String indexRaw,
    required ManagedExtIndexProvenance provenance,
    required String pluginId,
    required ManagedExtensionsPackageTrust trust,
    required HutatsuPluginGateContext gateContext,
    HutatsuPluginExecutionPhase phase =
        HutatsuPluginExecutionPhase.install,
    bool manualConsent = false,
    bool quarantineReleased = false,
    bool enabledForProfile = false,
    HutatsuPluginConsentBinding? consentBinding,
    ManagedExtensionsVerifiedPackage? lastGood,
    DateTime? installedIndexFloor,
  }) async {
    final community =
        trust ==
        ManagedExtensionsPackageTrust.communityUnverified;
    ManagedExtensionsLoaderOutcome blocked(
      ManagedExtensionsLoaderFailure failure, {
      ManagedExtensionsVerifiedPackage? package,
      ManagedExtensionsPackageFailure? pipelineFailure,
      ManagedExtensionsIndexSignatureReject? signatureReject,
      HutatsuPluginExecutionResult? loaderResult,
      bool quarantined = false,
      bool bundledExempt = false,
      bool servedFromLastGood = false,
    }) {
      return ManagedExtensionsLoaderOutcome(
        package: package,
        failure: failure,
        pipelineFailure: pipelineFailure,
        indexSignatureReject: signatureReject,
        loaderResult: loaderResult,
        unverifiedCommunity: community,
        quarantined: quarantined,
        bundledExempt: bundledExempt,
        servedFromLastGood: servedFromLastGood,
      );
    }

    // 1) Gerbang seam + konsistensi konteks loader,
    //    sebelum pipeline/cache/transport disentuh.
    final gate = _gate;
    if (gate == null ||
        !gate.isOpen ||
        gateContext.identityLoaded != gate.identityLoaded ||
        gateContext.isKids != gate.isKids ||
        gateContext.isIncognito != gate.incognito ||
        gateContext.adultToggle18 != gate.adultToggle) {
      return blocked(ManagedExtensionsLoaderFailure.gateBlocked);
    }

    // 2) Pipeline envelope: verifier Ed25519 + pin,
    //    parser ketat, anti-rollback, hash/cap,
    //    cache terverifikasi ulang. Gagal = loader
    //    tidak pernah dipanggil.
    final outcome = await _pipeline.resolve(
      indexRaw: indexRaw,
      provenance: provenance,
      pluginId: pluginId,
      trust: trust,
      manualConsent: manualConsent,
      lastGood: lastGood,
    );
    final served = outcome.served;
    if (served == null) {
      return blocked(
        outcome.failure ==
                ManagedExtensionsPackageFailure.gateBlocked
            ? ManagedExtensionsLoaderFailure.gateBlocked
            : ManagedExtensionsLoaderFailure.pipelineRejected,
        pipelineFailure: outcome.failure,
        signatureReject: outcome.indexSignatureReject,
      );
    }
    final bundledExempt =
        served.provenance == ManagedExtIndexProvenance.bundled;

    // 3) Asal diperiksa ulang di seam: jaringan/cache
    //    wajib keyId pin seam (pin produksi kosong =
    //    tertutup), bawaan eksplisit tanpa keyId,
    //    provenance none tidak pernah lolos. Asal
    //    paket wajib sama dengan yang diminta, kecuali
    //    paket terakhir bagus yang asalnya sendiri
    //    tetap wajib lolos pemeriksaan yang sama.
    final provenanceTrusted = switch (served.provenance) {
      ManagedExtIndexProvenance.bundled => served.keyId == null,
      ManagedExtIndexProvenance.livePrimary ||
      ManagedExtIndexProvenance.liveMirror ||
      ManagedExtIndexProvenance.cache =>
        served.keyId != null &&
            _pins.any((pin) => pin.keyId == served.keyId),
      ManagedExtIndexProvenance.none => false,
    };
    if (!provenanceTrusted ||
        served.manifest.id != pluginId ||
        (!outcome.servedFromLastGood &&
            served.provenance != provenance)) {
      return blocked(
        ManagedExtensionsLoaderFailure.provenanceNotTrusted,
        package: served,
        pipelineFailure: outcome.failure,
        signatureReject: outcome.indexSignatureReject,
        bundledExempt: bundledExempt,
        servedFromLastGood: outcome.servedFromLastGood,
      );
    }

    // 4) Anti-rollback seam terhadap lantai terpasang.
    if (installedIndexFloor != null &&
        served.indexGeneratedAt.isBefore(installedIndexFloor)) {
      return blocked(
        ManagedExtensionsLoaderFailure.rollbackRejected,
        package: served,
        pipelineFailure: outcome.failure,
        bundledExempt: bundledExempt,
        servedFromLastGood: outcome.servedFromLastGood,
      );
    }

    // 5) Cap + hash diverifikasi ulang di seam,
    //    termasuk paket cache/terakhir bagus: byte
    //    berubah sesudah pipeline tidak diteruskan.
    if (!_reverify(served)) {
      return blocked(
        ManagedExtensionsLoaderFailure.reverifyFailed,
        package: served,
        pipelineFailure: outcome.failure,
        bundledExempt: bundledExempt,
        servedFromLastGood: outcome.servedFromLastGood,
      );
    }

    // 6) Komunitas: karantina sampai pelepasan
    //    eksplisit; tidak pernah otomatis, label
    //    belum terverifikasi tetap melekat.
    if (community && !quarantineReleased) {
      return blocked(
        ManagedExtensionsLoaderFailure.communityQuarantined,
        package: served,
        pipelineFailure: outcome.failure,
        quarantined: true,
        bundledExempt: bundledExempt,
        servedFromLastGood: outcome.servedFromLastGood,
      );
    }

    // 7) Gerbang diperiksa lagi tepat sebelum loader:
    //    balapan ganti profil tidak meneruskan paket.
    final gateBeforeLoader = _gate;
    if (gateBeforeLoader == null ||
        !gateBeforeLoader.isOpen ||
        gateBeforeLoader.identityLoaded !=
            gateContext.identityLoaded ||
        gateBeforeLoader.isKids != gateContext.isKids ||
        gateBeforeLoader.incognito != gateContext.isIncognito ||
        gateBeforeLoader.adultToggle !=
            gateContext.adultToggle18) {
      return blocked(
        ManagedExtensionsLoaderFailure.gateBlocked,
        package: served,
        pipelineFailure: outcome.failure,
        bundledExempt: bundledExempt,
        servedFromLastGood: outcome.servedFromLastGood,
      );
    }

    // 8) Loader deklaratif: gate fondasi + hash
    //    artefak/entry + parse entry + hook sensitif
    //    diulang loader dari byte tersaji. Sumber
    //    komunitas memakai kosakata gate yang ada;
    //    label belum terverifikasi hasil seam ini
    //    yang otoritatif untuk UI (disatukan saat
    //    merge kosakata katalog komunitas).
    final loaderResult = hutatsuPluginPrepareExecution(
      gateContext,
      HutatsuPluginExecutionRequest(
        manifest: served.manifest,
        source: community
            ? HutatsuPluginSource.communityVerified
            : HutatsuPluginSource.officialIndex,
        artifactBytes: served.packageBytes,
        entryBytes: served.entryBytes,
        consentBinding: consentBinding,
        enabledForProfile: enabledForProfile,
      ),
      phase: phase,
    );
    if (!loaderResult.isAllowed) {
      return blocked(
        ManagedExtensionsLoaderFailure.loaderRejected,
        package: served,
        pipelineFailure: outcome.failure,
        loaderResult: loaderResult,
        bundledExempt: bundledExempt,
        servedFromLastGood: outcome.servedFromLastGood,
      );
    }
    return ManagedExtensionsLoaderOutcome(
      plan: loaderResult.plan,
      package: served,
      pipelineFailure: outcome.failure,
      loaderResult: loaderResult,
      unverifiedCommunity: community,
      bundledExempt: bundledExempt,
      servedFromLastGood: outcome.servedFromLastGood,
    );
  }

  bool _reverify(ManagedExtensionsVerifiedPackage served) {
    final manifest = served.manifest;
    if (manifest.kind != HutatsuPluginKind.extension) {
      return false;
    }
    if (served.packageBytes.isEmpty ||
        served.packageBytes.length >
            hutatsuPluginArtifactMaxBytes ||
        served.entryBytes.isEmpty ||
        served.entryBytes.length > hutatsuPluginEntryMaxBytes) {
      return false;
    }
    return hutatsuPluginVerifyArtifact(
          bytes: served.packageBytes,
          expectedSha256: manifest.sha256,
        ) ==
        HutatsuPluginHashVerdict.match &&
        hutatsuPluginVerifyArtifact(
          bytes: served.entryBytes,
          expectedSha256: manifest.entrySha256,
        ) ==
        HutatsuPluginHashVerdict.match;
  }
}
