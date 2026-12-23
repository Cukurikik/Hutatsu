/// Penulis store install produksi Ekstensi
/// Terkelola: satu-satunya jalan record install
/// manager/index masuk
/// [HutatsuInstalledRecordStore] sesudah
/// verifikasi penuh, bukan `put` mentah.
///
/// Urutan fail-closed:
///
/// 1. Gate profil segar (identitas belum termuat/
///    incognito, penyedia melempar) + kunci
///    profil aktif segar diperiksa SEBELUM apa pun
///    ditulis. Permintaan tidak membawa kunci
///    profil: penulis hanya menulis scope profil
///    aktif saat ini, record/persetujuan profil
///    lain tidak terbaca sebagai miliknya dan
///    tidak tertimpa (flag profil lain
///    dipertahankan apa adanya saat update).
/// 2. Pin `entrySha256` diverifikasi atas byte
///    entry SEBELUM parse apa pun; pin rusak/
///    tidak cocok = ditolak tanpa JSON disentuh.
/// 3. Kandidat wajib lolos loader record produksi
///    utuh (manifest ketat, NSFW tanpa toggle 18+
///    eksplisit ditolak, minAppVersion, consent
///    binding cocok manifest persis, komunitas
///    hanya pilihan eksplisit, entry hanya runtime
///    deklaratif tertutup — JS/Dart/native/DEX
///    ditolak utuh, kode arbitrer tidak pernah
///    dijalankan). Kemampuan sensitif tambahan
///    wajib consent binding + persetujuan per
///    kemampuan eksplisit.
/// 4. Komunitas wajib eksplisit + karantina
///    wall-clock terisi (null ditolak penulis,
///    bukan disimpan lalu ditahan host) dan tetap
///    berlabel belum terverifikasi lewat
///    provenance-nya; resmi tidak membawa pilihan
///    komunitas.
/// 5. Commit atomik store (staging → verifikasi
///    baca-balik → guard gate/profil segar tepat
///    sebelum ganti → put final → verifikasi).
///    Kegagalan tulis tidak pernah mengklaim
///    terpasang dan record lama yang bagus utuh.
///    Flip gate/ganti profil sesudah commit:
///    persetujuan profil itu di-purge dan hasil
///    bukan terpasang.
///
/// Purge: [purgeForProfileSwitch],
/// [purgeForLogout], [purgeForGateFlip] mencabut
/// opt-in/pilihan eksplisit/consent konsisten
/// purge cache logout yang sudah ada; hapus
/// profil sudah terhubung `onProfileDataDeleted`
/// di DI. Listener ganti profil/logout/flip di
/// lapisan boot adalah kewajiban wiring merge
/// (di luar wilayah store/install) — API di sini
/// yang wajib dipanggilnya. Nol network, nol
/// kredensial di sini.
library;

import '../executor_host/hutatsu_plugin_declarative_record_loader.dart';
import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../runtime_quota/hutatsu_plugin_runtime_quota.dart';
import 'hutatsu_plugin_installed_record_store.dart';

enum HutatsuInstallWriteDecision {
  /// Terpasang + terbaca kembali persis.
  installed,

  /// Gate tertutup/identitas/kunci profil tidak
  /// terbaca, atau flip di tengah jalan.
  blockedGate,

  /// Pin rusak/tidak cocok, sebelum parse.
  rejectedPin,

  /// Manifest rusak/versi aplikasi/consent.
  rejectedManifest,

  /// NSFW tanpa toggle 18+ eksplisit.
  rejectedNsfw,

  /// Komunitas tanpa eksplisit/karantina.
  rejectedCommunity,

  /// Entry bukan deklaratif tertutup.
  rejectedEntry,

  /// Tulis gagal; record lama utuh, tidak
  /// diklaim terpasang.
  writeFailed,
}

class HutatsuInstallWriteResult {
  const HutatsuInstallWriteResult(
    this.decision, {
    this.pluginId,
  });

  final HutatsuInstallWriteDecision decision;

  /// Id manifest terverifikasi; null bila
  /// ditolak sebelum manifest terbaca sah.
  final String? pluginId;

  bool get isInstalled =>
      decision == HutatsuInstallWriteDecision.installed;
}

/// Permintaan pasang dari install manager/index
/// terverifikasi. Tanpa kunci profil (diturunkan
/// penulis dari profil aktif), tanpa kredensial.
class HutatsuInstallWriteRequest {
  HutatsuInstallWriteRequest({
    required List<int> manifestBytes,
    required List<int> entryBytes,
    required this.entrySha256Pin,
    required this.provenance,
    required this.enabledForProfile,
    this.consentBinding,
    this.communityExplicitlySelected = false,
    this.quarantineUntilWallClockMs,
    Set<HutatsuPluginCapability>
        approvedSensitiveCapabilities = const {},
  })  : manifestBytes = List.unmodifiable(manifestBytes),
        entryBytes = List.unmodifiable(entryBytes),
        approvedSensitiveCapabilities =
            Set.unmodifiable(
          approvedSensitiveCapabilities,
        );

  final List<int> manifestBytes;
  final List<int> entryBytes;

  /// Pin dari index terverifikasi (anti-TOFU).
  final String entrySha256Pin;
  final HutatsuExtensionProvenance provenance;

  /// Opt-in eksplisit profil aktif.
  final bool enabledForProfile;
  final HutatsuPluginConsentBinding? consentBinding;

  /// Komunitas: pilihan eksplisit pengguna.
  final bool communityExplicitlySelected;

  /// Komunitas: akhir karantina wall-clock ms,
  /// wajib terisi untuk komunitas.
  final int? quarantineUntilWallClockMs;

  /// Persetujuan eksplisit per izin sensitif dari
  /// consent UI untuk manifest persis ini
  /// (grant sesi incognito tidak pernah
  /// diserahkan ke sini: gate incognito penulis
  /// memblokir utuh). Hanya dihitung bila
  /// [consentBinding] cocok manifest persis;
  /// tanpa binding persetujuan ini tidak berarti
  /// apa-apa.
  final Set<HutatsuPluginCapability>
      approvedSensitiveCapabilities;
}

class HutatsuInstallStoreWriter {
  HutatsuInstallStoreWriter({
    required HutatsuInstalledRecordStore store,
    required HutatsuPluginGateContext Function()
        contextProvider,
    required String? Function() profileKeyProvider,
    int Function()? wallClockMs,
  })  : _store = store,
        _contextProvider = contextProvider,
        _profileKeyProvider = profileKeyProvider,
        _wallClockMs = wallClockMs ??
            (() => DateTime.now().millisecondsSinceEpoch);

  final HutatsuInstalledRecordStore _store;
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

  // Siklus102 RB6: gate Kids dicabut (owner hapus
  // gate umur total); identity/incognito tetap
  // fail-closed.
  bool _gateOpen(
    HutatsuPluginGateContext? context,
    String? profileKey,
  ) =>
      context != null &&
      context.identityLoaded &&
      !context.isIncognito &&
      profileKey != null;

  /// Pasang/update satu record untuk profil aktif.
  Future<HutatsuInstallWriteResult> install(
    HutatsuInstallWriteRequest request,
  ) async {
    HutatsuInstallWriteResult decide(
      HutatsuInstallWriteDecision decision, {
      String? pluginId,
    }) =>
        HutatsuInstallWriteResult(
          decision,
          pluginId: pluginId,
        );

    final context = _context();
    final profileKey = _profileKey();
    if (!_gateOpen(context, profileKey)) {
      return decide(
        HutatsuInstallWriteDecision.blockedGate,
      );
    }
    final isCommunity = request.provenance ==
        HutatsuExtensionProvenance.communityUnverified;
    if (isCommunity &&
        (!request.communityExplicitlySelected ||
            request.quarantineUntilWallClockMs == null ||
            request.quarantineUntilWallClockMs! <=
                _wallClockMs())) {
      return decide(
        HutatsuInstallWriteDecision.rejectedCommunity,
      );
    }
    if (!isCommunity &&
        request.communityExplicitlySelected) {
      return decide(
        HutatsuInstallWriteDecision.rejectedCommunity,
      );
    }

    // Pin SEBELUM parse apa pun.
    if (request.entryBytes.isEmpty ||
        request.entryBytes.length >
            hutatsuDeclarativeLoaderMaxEntryBytes ||
        hutatsuPluginVerifyArtifact(
              bytes: request.entryBytes,
              expectedSha256: request.entrySha256Pin,
            ) !=
            HutatsuPluginHashVerdict.match) {
      return decide(
        HutatsuInstallWriteDecision.rejectedPin,
      );
    }

    // Kandidat wajib lolos loader produksi utuh:
    // manifest ketat, NSFW, versi, binding,
    // komunitas eksplisit, entry deklaratif
    // tertutup saja.
    final load = await HutatsuDeclarativeRecordLoader(
      source: () async => [
        HutatsuInstalledExtensionRecord(
          manifestBytes: request.manifestBytes,
          entryBytes: request.entryBytes,
          entrySha256Pin: request.entrySha256Pin,
          provenance: request.provenance,
          enabledForProfile: request.enabledForProfile,
          consentBinding: request.consentBinding,
          communityExplicitlySelected:
              request.communityExplicitlySelected,
          quarantineUntilWallClockMs:
              request.quarantineUntilWallClockMs,
        ),
      ],
      contextProvider: () => context!,
    ).load();
    if (load.phase ==
        HutatsuDeclarativeRecordLoadPhase.blocked) {
      return decide(
        HutatsuInstallWriteDecision.blockedGate,
      );
    }
    if (load.records.isEmpty) {
      final drop = load.dropped.keys.isEmpty
          ? null
          : load.dropped.keys.first;
      return decide(switch (drop) {
        HutatsuDeclarativeRecordDrop.pinMismatch =>
          HutatsuInstallWriteDecision.rejectedPin,
        HutatsuDeclarativeRecordDrop
              .nsfwNeedsAdultToggle =>
          HutatsuInstallWriteDecision.rejectedNsfw,
        HutatsuDeclarativeRecordDrop
              .communityNotExplicit =>
          HutatsuInstallWriteDecision.rejectedCommunity,
        HutatsuDeclarativeRecordDrop.entryRejected ||
        HutatsuDeclarativeRecordDrop.malformedBytes =>
          HutatsuInstallWriteDecision.rejectedEntry,
        _ => HutatsuInstallWriteDecision.rejectedManifest,
      });
    }
    final manifest = load.records.single.manifest;

    // Kemampuan sensitif: consent binding cocok
    // (sudah dibuktikan loader bila ada) wajib
    // ADA + persetujuan per kemampuan eksplisit.
    final sensitive = manifest.sensitiveCapabilities;
    final approved = {
      ...context!.approvedCapabilities,
      if (request.consentBinding != null &&
          request.consentBinding!.matches(manifest))
        ...request.approvedSensitiveCapabilities,
    };
    if (sensitive.isNotEmpty &&
        (request.consentBinding == null ||
            !request.consentBinding!.matches(manifest) ||
            !sensitive.every(approved.contains))) {
      return decide(
        HutatsuInstallWriteDecision.rejectedManifest,
        pluginId: manifest.id,
      );
    }

    // Gabung scope profil: flag profil lain
    // dipertahankan apa adanya, hanya kunci
    // profil aktif yang ditulis penulis ini.
    final existing = _store.readEntry(manifest.id);
    // Provenance berubah (mis. resmi -> komunitas):
    // pilihan eksplisit/consent lama tidak boleh
    // hidup lagi untuk tingkat kepercayaan baru.
    final provenanceChanged = existing != null &&
        existing.provenance != request.provenance;
    final enabled = {
      ...?existing?.enabledProfileKeys,
    };
    final selected = provenanceChanged
        ? <String>{}
        : {
            ...?existing?.communitySelectedProfileKeys,
          };
    final consent = provenanceChanged
        ? <String, HutatsuPluginConsentBinding>{}
        : {
            ...?existing?.consentBindingsByProfile,
          };
    if (request.enabledForProfile) {
      enabled.add(profileKey!);
    } else {
      enabled.remove(profileKey);
    }
    if (isCommunity) {
      selected.add(profileKey!);
    } else {
      selected.remove(profileKey);
    }
    final binding = request.consentBinding;
    if (binding == null) {
      consent.remove(profileKey);
    } else {
      consent[profileKey!] = binding;
    }
    final entry = HutatsuManagedInstalledEntry(
      manifestBytes: request.manifestBytes,
      entryBytes: request.entryBytes,
      entrySha256Pin: request.entrySha256Pin,
      provenance: request.provenance,
      enabledProfileKeys: enabled,
      communitySelectedProfileKeys: selected,
      consentBindingsByProfile: consent,
      quarantineUntilWallClockMs:
          request.quarantineUntilWallClockMs,
    );

    final bool committed;
    try {
      committed = await _store.putAtomically(
        manifest.id,
        entry,
        commitGuard: () {
          final fresh = _context();
          return _gateOpen(fresh, _profileKey()) &&
              _profileKey() == profileKey &&
              (!manifest.nsfw || fresh!.adultToggle18);
        },
      );
    } catch (_) {
      // Gagal tulis jujur tanpa detail galat
      // (bisa memuat path); record lama utuh oleh
      // transaksi store.
      return decide(
        HutatsuInstallWriteDecision.writeFailed,
        pluginId: manifest.id,
      );
    }
    if (!committed) {
      return decide(
        HutatsuInstallWriteDecision.blockedGate,
        pluginId: manifest.id,
      );
    }

    // Flip gate/ganti profil tepat sesudah commit:
    // purge persetujuan profil itu, jangan klaim
    // terpasang untuknya.
    final freshContext = _context();
    if (!_gateOpen(freshContext, _profileKey()) ||
        _profileKey() != profileKey ||
        (manifest.nsfw && !freshContext!.adultToggle18)) {
      try {
        await _store.purgeProfileApprovals(profileKey!);
      } catch (_) {}
      return decide(
        HutatsuInstallWriteDecision.blockedGate,
        pluginId: manifest.id,
      );
    }

    // Klaim terpasang hanya atas baca-balik persis.
    final stored = _store.readEntry(manifest.id);
    if (stored == null ||
        stored.entrySha256Pin !=
            request.entrySha256Pin ||
        stored.provenance != request.provenance ||
        !_bytesEqual(
          stored.entryBytes,
          request.entryBytes,
        ) ||
        !_bytesEqual(
          stored.manifestBytes,
          request.manifestBytes,
        )) {
      return decide(
        HutatsuInstallWriteDecision.writeFailed,
        pluginId: manifest.id,
      );
    }
    return decide(
      HutatsuInstallWriteDecision.installed,
      pluginId: manifest.id,
    );
  }

  /// Uninstall untuk profil aktif saja: cabut
  /// persetujuannya; record dihapus hanya bila
  /// tidak ada profil lain yang masih memegang
  /// persetujuan apa pun padanya.
  Future<bool> uninstall(String pluginId) async {
    final profileKey = _profileKey();
    if (!_gateOpen(_context(), profileKey)) {
      return false;
    }
    final existing = _store.readEntry(pluginId);
    if (existing == null) return false;
    final enabled = {...existing.enabledProfileKeys}
      ..remove(profileKey);
    final selected = {
      ...existing.communitySelectedProfileKeys,
    }..remove(profileKey);
    final consent = {
      ...existing.consentBindingsByProfile,
    }..remove(profileKey);
    try {
      if (enabled.isEmpty &&
          selected.isEmpty &&
          consent.isEmpty) {
        await _store.remove(pluginId);
      } else {
        final committed = await _store.putAtomically(
          pluginId,
          HutatsuManagedInstalledEntry(
            manifestBytes: existing.manifestBytes,
            entryBytes: existing.entryBytes,
            entrySha256Pin: existing.entrySha256Pin,
            provenance: existing.provenance,
            enabledProfileKeys: enabled,
            communitySelectedProfileKeys: selected,
            consentBindingsByProfile: consent,
            quarantineUntilWallClockMs:
                existing.quarantineUntilWallClockMs,
          ),
          commitGuard: () =>
              _gateOpen(_context(), _profileKey()) &&
              _profileKey() == profileKey,
        );
        if (!committed) return false;
      }
    } catch (_) {
      return false;
    }
    return true;
  }

  /// Cabut consent sensitif profil aktif untuk
  /// satu plugin: binding + opt-in profil itu
  /// dihapus sehingga kemampuan terkait langsung
  /// nonaktif untuk profil aktif; profil lain
  /// utuh. Sengaja TIDAK mensyaratkan gate
  /// terbuka (incognito pun harus bisa
  /// mencabut), hanya kunci profil aktif yang
  /// terbaca — kunci tidak terbaca = false,
  /// tidak ada yang berubah.
  Future<bool> revokeSensitiveConsent(
    String pluginId,
  ) async {
    final profileKey = _profileKey();
    if (profileKey == null) return false;
    try {
      return await _store.revokeProfileConsent(
        pluginId,
        profileKey,
      );
    } catch (_) {
      return false;
    }
  }

  /// Ganti profil: persetujuan profil yang
  /// ditinggalkan tidak diwarisi siapa pun.
  Future<void> purgeForProfileSwitch(
    String previousProfileKey,
  ) =>
      _store.purgeProfileApprovals(previousProfileKey);

  /// Logout akun: seluruh persetujuan di-purge,
  /// konsisten wipe cache logout yang sudah ada.
  Future<void> purgeForLogout() =>
      _store.purgeAllApprovals();

  /// Flip incognito: persetujuan profil
  /// aktif di-purge fail-closed (opt-in ulang
  /// sesudah flip kembali); kunci tidak terbaca =
  /// purge seluruhnya.
  Future<void> purgeForGateFlip() async {
    final profileKey = _profileKey();
    if (profileKey == null) {
      await _store.purgeAllApprovals();
      return;
    }
    await _store.purgeProfileApprovals(profileKey);
  }

  bool _bytesEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
