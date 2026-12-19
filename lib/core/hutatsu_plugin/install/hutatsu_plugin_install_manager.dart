/// Install manager Ekstensi Terkelola: jalur nyata
/// pasang/aktifkan kandidat index/katalog ke penulis
/// store, dengan consent izin sensitif di depan.
///
/// Urutan fail-closed:
///
/// 1. Pin `entrySha256` diverifikasi atas byte entry
///    SEBELUM manifest di-parse; pin rusak = ditolak
///    tanpa layar consent dan tanpa penulis dipanggil.
/// 2. Manifest di-parse ketat hanya untuk tahu izin
///    sensitifnya; manifest rusak = ditolak tanpa
///    consent/penulis. Byte kandidat tidak pernah
///    dijalankan: entry hanya diteruskan ke penulis,
///    yang menolak runtime selain deklaratif tertutup.
/// 3. Komunitas wajib pilihan eksplisit + karantina
///    masa depan sebelum consent diminta — consent
///    tidak menggantikan pilihan eksplisit, dan label
///    belum terverifikasi + karantina diteruskan apa
///    adanya ke layar consent dan penulis. Resmi yang
///    membawa pilihan komunitas ditolak. Resmi TIDAK
///    melewati consent sensitif.
/// 4. Manifest berkemampuan sensitif WAJIB lewat
///    consent segar dulu ([HutatsuInstallConsentRequester]
///    wajib diserahkan pemanggil; wiring produksi
///    mengikatnya ke layar consent). Tolak/batal =
///    nol pasang, nol aktif, nol grant baru. Grant
///    lama di memori tidak pernah dipakai ulang untuk
///    melewati layar.
/// 5. Grant diperiksa ulang terhadap konteks segar:
///    flip profil/akun, Kids, identitas, toggle 18+
///    untuk NSFW, karantina yang kedaluwarsa, atau
///    grant yang tidak terikat scope+manifest persis
///    ini membatalkan pemasangan sebelum penulis
///    dipanggil. Grant sesi incognito tidak pernah
///    diserahkan untuk persist.
/// 6. Manifest tanpa kemampuan sensitif tidak
///    dipaksa consent; langsung ke penulis tanpa
///    binding/persetujuan karangan.
/// 7. Penulis store tetap satu-satunya jalan record
///    masuk (pin, loader deklaratif tertutup, gate,
///    komunitas, commit atomik). Flip gate/profil/
///    toggle yang terdeteksi sesudah penulis mengaku
///    terpasang mem-purge persetujuan scope yang
///    ditangkap dan hasil bukan terpasang.
///
/// Cabut consent dari layar consent mencabut scope
/// profil yang ditangkap saat permintaan dibuat
/// (bukan profil yang kebetulan aktif sesudah flip),
/// dan tidak memasang apa pun. Nol network, nol
/// kredensial, nol unduhan di sini: kandidat byte
/// datang dari index/katalog terverifikasi pemanggil.
library;

import 'dart:convert';

import '../consent/hutatsu_plugin_sensitive_consent.dart';
import '../executor_host/hutatsu_plugin_declarative_record_loader.dart'
    show hutatsuDeclarativeLoaderMaxEntryBytes;
import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../runtime_quota/hutatsu_plugin_runtime_quota.dart';
import 'hutatsu_plugin_install_writer.dart';
import 'hutatsu_plugin_installed_record_store.dart';

/// Maksud kandidat: pasang (opt-in mengikuti
/// [HutatsuInstallCandidate.enabledForProfile]) atau
/// aktifkan (opt-in profil aktif selalu menyala).
enum HutatsuInstallAction { install, activate }

enum HutatsuInstallManagerDecision {
  /// Terpasang/aktif + terbaca kembali penulis.
  installed,

  /// Pengguna menolak/menutup consent: nol pasang,
  /// nol aktif, nol grant baru.
  consentRejected,

  /// Persetujuan lama dicabut dari layar consent:
  /// kemampuan langsung nonaktif scope itu, nol
  /// pasang baru.
  consentRevoked,

  /// Flip profil/Kids/toggle/karantina di tengah
  /// consent, atau grant tidak terikat scope+
  /// manifest persis: batal fail-closed, penulis
  /// tidak dipanggil.
  consentCancelled,

  /// Gate tertutup (identitas/Kids/incognito/kunci
  /// profil), grant sesi incognito yang tidak boleh
  /// persist, atau flip sesudah commit.
  blockedGate,

  /// Aktifkan record yang tidak ada/rusak.
  notInstalled,

  /// Pin rusak/tidak cocok, sebelum parse.
  rejectedPin,

  /// Manifest rusak/versi aplikasi/consent penulis.
  rejectedManifest,

  /// NSFW tanpa toggle 18+ eksplisit.
  rejectedNsfw,

  /// Komunitas tanpa eksplisit/karantina masa depan.
  rejectedCommunity,

  /// Entry bukan deklaratif tertutup.
  rejectedEntry,

  /// Tulis gagal; record lama utuh penulis.
  writeFailed,
}

class HutatsuInstallManagerResult {
  const HutatsuInstallManagerResult(
    this.decision, {
    this.pluginId,
    this.action = HutatsuInstallAction.install,
    this.consentRequested = false,
  });

  final HutatsuInstallManagerDecision decision;
  final String? pluginId;
  final HutatsuInstallAction action;

  /// Layar consent benar-benar diminta pada jalur
  /// ini (manifest sensitif yang lolos pin+komunitas).
  final bool consentRequested;

  bool get isInstalled =>
      decision == HutatsuInstallManagerDecision.installed;
}

/// Kandidat pasang/aktifkan dari index/katalog
/// terverifikasi pemanggil. Tanpa kunci profil
/// (diturunkan dari profil aktif), tanpa kredensial.
class HutatsuInstallCandidate {
  HutatsuInstallCandidate({
    required List<int> manifestBytes,
    required List<int> entryBytes,
    required this.entrySha256Pin,
    required this.provenance,
    this.action = HutatsuInstallAction.install,
    this.enabledForProfile = true,
    this.communityExplicitlySelected = false,
    this.quarantineUntilWallClockMs,
  })  : manifestBytes = List.unmodifiable(manifestBytes),
        entryBytes = List.unmodifiable(entryBytes);

  final List<int> manifestBytes;
  final List<int> entryBytes;

  /// Pin dari index terverifikasi (anti-TOFU).
  final String entrySha256Pin;
  final HutatsuExtensionProvenance provenance;
  final HutatsuInstallAction action;

  /// Opt-in eksplisit profil aktif untuk pasang;
  /// aktifkan selalu menyalakannya.
  final bool enabledForProfile;

  /// Komunitas: pilihan eksplisit pengguna. Consent
  /// sensitif tidak menggantikannya.
  final bool communityExplicitlySelected;

  /// Komunitas: akhir karantina wall-clock ms.
  final int? quarantineUntilWallClockMs;

  bool get effectiveEnabledForProfile =>
      action == HutatsuInstallAction.activate ||
      enabledForProfile;
}

/// Permintaan consent segar untuk satu manifest
/// persis. [onRevoke] mencabut persetujuan lama
/// scope yang ditangkap; layar consent memanggilnya
/// hanya atas ketukan cabut eksplisit.
class HutatsuInstallConsentRequest {
  const HutatsuInstallConsentRequest({
    required this.manifest,
    required this.provenance,
    required this.quarantineUntilWallClockMs,
    required this.action,
    required this.initiallyConsented,
    required this.onRevoke,
  });

  final HutatsuPluginManifest manifest;
  final HutatsuExtensionProvenance provenance;
  final int? quarantineUntilWallClockMs;
  final HutatsuInstallAction action;

  /// Profil aktif sudah menyetujui manifest persis
  /// ini: tombol cabut layak ditampilkan.
  final bool initiallyConsented;

  /// Cabut persetujuan persisten scope tertangkap.
  final Future<bool> Function() onRevoke;
}

/// Hasil consent: grant eksplisit, tolak/batal, atau
/// cabut persetujuan lama.
class HutatsuInstallConsentOutcome {
  const HutatsuInstallConsentOutcome._({
    this.grant,
    this.revoked = false,
  });

  const HutatsuInstallConsentOutcome.granted(
    HutatsuSensitiveConsentGrant grant,
  ) : this._(grant: grant);

  const HutatsuInstallConsentOutcome.rejected()
      : this._();

  const HutatsuInstallConsentOutcome.revoked()
      : this._(revoked: true);

  final HutatsuSensitiveConsentGrant? grant;
  final bool revoked;
}

/// Seam layar consent. Wiring produksi mengikatnya
/// ke layar consent sensitif; manager tidak punya
/// jalur bawaan tanpa consent untuk manifest
/// sensitif.
typedef HutatsuInstallConsentRequester =
    Future<HutatsuInstallConsentOutcome> Function(
      HutatsuInstallConsentRequest request,
    );

class HutatsuInstallManager {
  HutatsuInstallManager({
    required HutatsuInstallStoreWriter writer,
    required HutatsuInstalledRecordStore store,
    required HutatsuSensitiveConsentSessionStore
        sessionStore,
    required HutatsuPluginGateContext Function()
        contextProvider,
    required String? Function() profileKeyProvider,
    int Function()? wallClockMs,
  })  : _writer = writer,
        _store = store,
        _sessionStore = sessionStore,
        _contextProvider = contextProvider,
        _profileKeyProvider = profileKeyProvider,
        _wallClockMs = wallClockMs ??
            (() => DateTime.now().millisecondsSinceEpoch);

  final HutatsuInstallStoreWriter _writer;
  final HutatsuInstalledRecordStore _store;
  final HutatsuSensitiveConsentSessionStore
      _sessionStore;
  final HutatsuPluginGateContext Function()
      _contextProvider;
  final String? Function() _profileKeyProvider;
  final int Function() _wallClockMs;

  HutatsuPluginGateContext? _context() {
    try {
      return _contextProvider();
    } catch (_) {
      return null;
    }
  }

  String? _profileKey() {
    String? key;
    try {
      key = _profileKeyProvider();
    } catch (_) {
      return null;
    }
    if (key == null ||
        key.isEmpty ||
        key.length >
            hutatsuManagedRecordMaxProfileKeyLength) {
      return null;
    }
    for (final unit in key.codeUnits) {
      if (unit <= 0x20 || unit == 0x7f) return null;
    }
    return key;
  }

  /// Pasang/aktifkan satu kandidat. Manifest
  /// sensitif wajib lewat [consentRequester] segar;
  /// manifest tanpa sensitif tidak memanggilnya.
  Future<HutatsuInstallManagerResult> install(
    HutatsuInstallCandidate candidate, {
    required HutatsuInstallConsentRequester
        consentRequester,
  }) async {
    HutatsuInstallManagerResult decide(
      HutatsuInstallManagerDecision decision, {
      String? pluginId,
      bool consentRequested = false,
    }) =>
        HutatsuInstallManagerResult(
          decision,
          pluginId: pluginId,
          action: candidate.action,
          consentRequested: consentRequested,
        );

    // Pin SEBELUM parse apa pun: manifest kandidat
    // yang pin-nya rusak tidak pernah dibaca, apalagi
    // ditampilkan di layar consent.
    if (candidate.entryBytes.isEmpty ||
        candidate.entryBytes.length >
            hutatsuDeclarativeLoaderMaxEntryBytes ||
        hutatsuPluginVerifyArtifact(
              bytes: candidate.entryBytes,
              expectedSha256: candidate.entrySha256Pin,
            ) !=
            HutatsuPluginHashVerdict.match) {
      return decide(
        HutatsuInstallManagerDecision.rejectedPin,
      );
    }
    final manifest = _parseManifest(
      candidate.manifestBytes,
    );
    if (manifest == null) {
      return decide(
        HutatsuInstallManagerDecision.rejectedManifest,
      );
    }

    // Komunitas: eksplisit + karantina masa depan
    // adalah syarat sebelum consent, bukan diganti
    // consent. Resmi tidak membawa pilihan komunitas
    // dan tidak melewati consent sensitif di bawah.
    final isCommunity = candidate.provenance ==
        HutatsuExtensionProvenance.communityUnverified;
    final quarantine = candidate.quarantineUntilWallClockMs;
    if (isCommunity &&
        (!candidate.communityExplicitlySelected ||
            quarantine == null ||
            quarantine <= _wallClockMs())) {
      return decide(
        HutatsuInstallManagerDecision.rejectedCommunity,
        pluginId: manifest.id,
      );
    }
    if (!isCommunity &&
        candidate.communityExplicitlySelected) {
      return decide(
        HutatsuInstallManagerDecision.rejectedCommunity,
        pluginId: manifest.id,
      );
    }

    if (manifest.sensitiveCapabilities.isEmpty) {
      // Tanpa izin sensitif: tidak dipaksa consent,
      // tanpa binding/persetujuan karangan.
      return _write(
        candidate,
        manifest,
        consentBinding: null,
        approvedSensitiveCapabilities: const {},
        consentRequested: false,
      );
    }

    // Scope ditangkap sebelum layar dibuka: cabut
    // dan pemeriksaan grant terikat scope ini, bukan
    // profil yang kebetulan aktif sesudah flip.
    final capturedProfileKey = _profileKey();
    final existing = _store.readEntry(manifest.id);
    final initiallyConsented =
        capturedProfileKey != null &&
            existing != null &&
            existing.provenance == candidate.provenance &&
            (existing.consentBindingsByProfile[
                        capturedProfileKey]
                    ?.matches(manifest) ??
                false);

    Future<bool> revokeCaptured() async {
      final key = capturedProfileKey;
      if (key == null) return false;
      _sessionStore.revoke(
        profileKey: key,
        pluginId: manifest.id,
      );
      try {
        return await _store.revokeProfileConsent(
          manifest.id,
          key,
        );
      } catch (_) {
        return false;
      }
    }

    HutatsuInstallConsentOutcome outcome;
    try {
      outcome = await consentRequester(
        HutatsuInstallConsentRequest(
          manifest: manifest,
          provenance: candidate.provenance,
          quarantineUntilWallClockMs: quarantine,
          action: candidate.action,
          initiallyConsented: initiallyConsented,
          onRevoke: revokeCaptured,
        ),
      );
    } catch (_) {
      // Layar consent gagal/batal di tengah jalan:
      // fail-closed, penulis tidak dipanggil.
      return decide(
        HutatsuInstallManagerDecision.consentCancelled,
        pluginId: manifest.id,
        consentRequested: true,
      );
    }

    if (outcome.revoked) {
      // Layar mungkin sudah memanggil onRevoke;
      // ulangi scope tertangkap yang sama (idempoten)
      // supaya hasil cabut tidak bergantung wiring.
      await revokeCaptured();
      return decide(
        HutatsuInstallManagerDecision.consentRevoked,
        pluginId: manifest.id,
        consentRequested: true,
      );
    }
    final grant = outcome.grant;
    if (grant == null) {
      // Tolak/batal: nol pasang, nol aktif, nol
      // grant baru; record lama tidak disentuh.
      return decide(
        HutatsuInstallManagerDecision.consentRejected,
        pluginId: manifest.id,
        consentRequested: true,
      );
    }

    // Grant segar diperiksa ulang terhadap keadaan
    // sekarang: flip apa pun di tengah layar
    // membatalkan sebelum penulis dipanggil.
    final freshContext = _context();
    final freshProfileKey = _profileKey();
    if (grant.sessionOnly ||
        (freshContext?.isIncognito ?? false)) {
      // Persetujuan incognito sesi-saja: diingat di
      // memori sesi hanya selama incognito masih
      // menyala (keluar incognito sudah menghapus
      // grant memori lewat listener DI; jangan
      // hidupkan lagi), tidak pernah diserahkan
      // untuk persist, pemasangan persisten tetap
      // diblokir.
      if (freshContext?.isIncognito ?? false) {
        _sessionStore.remember(grant);
      }
      return decide(
        HutatsuInstallManagerDecision.blockedGate,
        pluginId: manifest.id,
        consentRequested: true,
      );
    }
    final grantStillValid = freshContext != null &&
        freshContext.identityLoaded &&
        !freshContext.isKids &&
        freshProfileKey != null &&
        grant.profileKey == freshProfileKey &&
        grant.appliesTo(
          manifest,
          profileKey: freshProfileKey,
        ) &&
        (!manifest.nsfw || freshContext.adultToggle18) &&
        (!isCommunity ||
            (quarantine != null &&
                quarantine > _wallClockMs()));
    if (!grantStillValid) {
      _sessionStore.revoke(
        profileKey: grant.profileKey,
        pluginId: manifest.id,
      );
      return decide(
        HutatsuInstallManagerDecision.consentCancelled,
        pluginId: manifest.id,
        consentRequested: true,
      );
    }

    final result = await _write(
      candidate,
      manifest,
      consentBinding: grant.binding,
      approvedSensitiveCapabilities:
          grant.approvedCapabilities,
      consentRequested: true,
    );
    if (result.isInstalled) {
      _sessionStore.remember(grant);
    }
    return result;
  }

  /// Aktifkan record yang sudah terpasang untuk
  /// profil aktif, memakai byte/pin/provenance/
  /// karantina tersimpan (bukan klaim pemanggil).
  /// Manifest sensitif tetap wajib consent segar;
  /// komunitas yang belum dipilih eksplisit profil
  /// ini tidak dipilihkan otomatis.
  Future<HutatsuInstallManagerResult> activateInstalled(
    String pluginId, {
    required HutatsuInstallConsentRequester
        consentRequester,
  }) async {
    final entry = _store.readEntry(pluginId);
    if (entry == null) {
      return HutatsuInstallManagerResult(
        HutatsuInstallManagerDecision.notInstalled,
        pluginId: pluginId,
        action: HutatsuInstallAction.activate,
      );
    }
    final profileKey = _profileKey();
    return install(
      HutatsuInstallCandidate(
        manifestBytes: entry.manifestBytes,
        entryBytes: entry.entryBytes,
        entrySha256Pin: entry.entrySha256Pin,
        provenance: entry.provenance,
        action: HutatsuInstallAction.activate,
        communityExplicitlySelected:
            profileKey != null &&
                entry.communitySelectedProfileKeys
                    .contains(profileKey),
        quarantineUntilWallClockMs:
            entry.quarantineUntilWallClockMs,
      ),
      consentRequester: consentRequester,
    );
  }

  Future<HutatsuInstallManagerResult> _write(
    HutatsuInstallCandidate candidate,
    HutatsuPluginManifest manifest, {
    required HutatsuPluginConsentBinding? consentBinding,
    required Set<HutatsuPluginCapability>
        approvedSensitiveCapabilities,
    required bool consentRequested,
  }) async {
    final capturedProfileKey = _profileKey();
    final write = await _writer.install(
      HutatsuInstallWriteRequest(
        manifestBytes: candidate.manifestBytes,
        entryBytes: candidate.entryBytes,
        entrySha256Pin: candidate.entrySha256Pin,
        provenance: candidate.provenance,
        enabledForProfile:
            candidate.effectiveEnabledForProfile,
        consentBinding: consentBinding,
        communityExplicitlySelected:
            candidate.communityExplicitlySelected,
        quarantineUntilWallClockMs:
            candidate.quarantineUntilWallClockMs,
        approvedSensitiveCapabilities:
            approvedSensitiveCapabilities,
      ),
    );
    final decision = switch (write.decision) {
      HutatsuInstallWriteDecision.installed =>
        HutatsuInstallManagerDecision.installed,
      HutatsuInstallWriteDecision.blockedGate =>
        HutatsuInstallManagerDecision.blockedGate,
      HutatsuInstallWriteDecision.rejectedPin =>
        HutatsuInstallManagerDecision.rejectedPin,
      HutatsuInstallWriteDecision.rejectedManifest =>
        HutatsuInstallManagerDecision.rejectedManifest,
      HutatsuInstallWriteDecision.rejectedNsfw =>
        HutatsuInstallManagerDecision.rejectedNsfw,
      HutatsuInstallWriteDecision.rejectedCommunity =>
        HutatsuInstallManagerDecision.rejectedCommunity,
      HutatsuInstallWriteDecision.rejectedEntry =>
        HutatsuInstallManagerDecision.rejectedEntry,
      HutatsuInstallWriteDecision.writeFailed =>
        HutatsuInstallManagerDecision.writeFailed,
    };
    if (!write.isInstalled) {
      return HutatsuInstallManagerResult(
        decision,
        pluginId: write.pluginId ?? manifest.id,
        action: candidate.action,
        consentRequested: consentRequested,
      );
    }

    // Flip tepat sesudah penulis mengaku terpasang:
    // purge persetujuan scope tertangkap saja (profil
    // lain utuh), jangan klaim terpasang untuknya.
    final freshContext = _context();
    final flipped = freshContext == null ||
        !freshContext.identityLoaded ||
        freshContext.isKids ||
        freshContext.isIncognito ||
        capturedProfileKey == null ||
        _profileKey() != capturedProfileKey ||
        (manifest.nsfw && !freshContext.adultToggle18);
    if (flipped) {
      if (capturedProfileKey != null) {
        _sessionStore.clearProfile(capturedProfileKey);
        try {
          await _store.purgeProfileApprovals(
            capturedProfileKey,
          );
        } catch (_) {}
      }
      return HutatsuInstallManagerResult(
        HutatsuInstallManagerDecision.blockedGate,
        pluginId: manifest.id,
        action: candidate.action,
        consentRequested: consentRequested,
      );
    }
    return HutatsuInstallManagerResult(
      decision,
      pluginId: write.pluginId ?? manifest.id,
      action: candidate.action,
      consentRequested: consentRequested,
    );
  }

  HutatsuPluginManifest? _parseManifest(
    List<int> manifestBytes,
  ) {
    if (manifestBytes.isEmpty ||
        manifestBytes.length >
            hutatsuPluginManifestMaxBytes) {
      return null;
    }
    // UTF-8 ketat tanpa BOM, sama seperti loader.
    if (manifestBytes.length >= 3 &&
        manifestBytes[0] == 0xef &&
        manifestBytes[1] == 0xbb &&
        manifestBytes[2] == 0xbf) {
      return null;
    }
    String raw;
    try {
      raw = utf8.decode(manifestBytes);
    } on FormatException {
      return null;
    }
    return hutatsuPluginParseManifest(raw).manifest;
  }
}
