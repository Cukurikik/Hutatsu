/// Consent UI sensitif Ekstensi Terkelola/plugin:
/// model presentasi + sesi persetujuan per izin
/// sensitif, fail-closed, Dart murni.
///
/// Aturan yang ditegakkan di sini (UI hanya
/// merendernya, tidak bisa melemahkannya):
///
/// 1. Izin sensitif manifest ditampilkan jujur dan
///    spesifik satu per satu ([HutatsuSensitivePermissionInfo]
///    label + risiko konkret per kemampuan) sebelum
///    pasang/aktifkan. Persetujuan eksplisit PER izin
///    sensitif: tidak ada terima-semua, tidak ada
///    izin tercentang bawaan, konfirmasi hanya bila
///    setiap izin sensitif disetujui sendiri-sendiri.
///    Tolak = tidak ada grant = tidak terpasang/
///    tidak aktif (fail-closed di penulis store).
/// 2. Consent terikat scope akun+profil aktif
///    (`owner:profileId`) dan manifest persis lewat
///    [HutatsuPluginConsentBinding]: ganti profil/
///    akun atau manifest berubah sesudah
///    persetujuan = grant tidak berlaku; profil
///    lain wajib consent sendiri.
/// 3. Gate umur tidak ada (dihapus total owner):
///    tidak ada blok Kids/toggle 18+ di consent.
///    Hanya identitas belum termuat yang
///    menyembunyikan nama plugin dan daftar izin.
/// 4. Incognito sesi-saja: grant bertanda
///    [HutatsuSensitiveConsentGrant.sessionOnly],
///    hanya hidup di memori
///    [HutatsuSensitiveConsentSessionStore] (tidak
///    pernah ditulis ke store record), dan keluar
///    incognito di tengah sesi membatalkan
///    konfirmasi — persetujuan incognito tidak
///    boleh berubah jadi persetujuan persisten.
///    Gate pasang/aktifkan yang sudah ada tetap
///    memblokir incognito utuh; grant sesi tidak
///    membuka gate itu.
/// 5. Komunitas selalu berlabel belum
///    terverifikasi; tanpa karantina masa depan
///    konfirmasi diblokir (penulis store menolak
///    juga), karantina aktif ditampilkan apa
///    adanya.
/// 6. Cabut consent: [HutatsuSensitiveConsentSessionStore.revoke]
///    menghapus grant memori seketika; pencabutan
///    persisten lewat penulis store
///    (`revokeSensitiveConsent`) menghapus binding
///    + opt-in profil aktif sehingga kemampuan
///    terkait langsung nonaktif untuk profil itu.
/// 7. Nol secret/token ditampilkan atau dibawa:
///    presentasi hanya nama/versi/provenance/izin.
///    Kode arbitrer tidak dijalankan di sini.
library;

import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../runtime_quota/hutatsu_plugin_runtime_quota.dart';

/// Risiko konkret per kemampuan sensitif, bahasa
/// Indonesia jujur untuk layar consent. Kemampuan
/// tidak sensitif mengembalikan string kosong:
/// ia tidak butuh persetujuan per izin.
extension HutatsuSensitiveCapabilityRisk
    on HutatsuPluginCapability {
  String get sensitiveRiskId => switch (this) {
        HutatsuPluginCapability.ttsProvide =>
          'Teks bab/halaman yang kamu buka dikirim '
              'ke plugin ini untuk dibacakan keras.',
        HutatsuPluginCapability.dictionaryProvide =>
          'Kata/frasa yang kamu pilih saat membaca '
              'dikirim ke plugin ini untuk dicari '
              'artinya.',
        HutatsuPluginCapability.readingModeProvide =>
          'Teks yang sedang kamu baca diolah '
              'plugin ini untuk tampilan mode baca.',
        HutatsuPluginCapability.mediaResolve =>
          'Plugin ini menguraikan URL media dan '
              'bisa melihat judul/episode yang kamu '
              'minta putar.',
        HutatsuPluginCapability.syncRead =>
          'Plugin ini membaca data sinkronisasi '
              'profil aktif (riwayat/progres yang '
              'disinkronkan).',
        HutatsuPluginCapability.syncWrite =>
          'Plugin ini menulis/mengubah data '
              'sinkronisasi profil aktif.',
        HutatsuPluginCapability.trackerSyncProvide =>
          'Status tontonan/baca per judul yang '
              'kamu setujui dikirim ke tracker '
              'lewat plugin ini.',
        HutatsuPluginCapability.backupProvide =>
          'Plugin ini menangani ekspor/impor '
              'backup terenkripsi yang kamu setujui.',
        HutatsuPluginCapability.networkFetch =>
          'Plugin ini mengambil data dari jaringan '
              'atas nama aplikasi; server tujuan '
              'melihat alamat IP perangkatmu.',
        HutatsuPluginCapability.downloadWrite =>
          'Plugin ini menulis berkas unduhan ke '
              'penyimpanan perangkat.',
        HutatsuPluginCapability.downloadPolicyProvide =>
          'Plugin ini mengatur antrean, budget, '
              'dan konkurensi unduhanmu.',
        HutatsuPluginCapability.notificationPolicyProvide =>
          'Plugin ini mengatur pemicu, jam tenang, '
              'dan frekuensi notifikasi rilis.',
        HutatsuPluginCapability.notificationShow =>
          'Plugin ini menampilkan notifikasi di '
              'perangkatmu.',
        HutatsuPluginCapability.searchProvide =>
          'Plugin ini memengaruhi query pencarian '
              'yang kamu kirim ke provider, termasuk '
              'teks pencarianmu.',
        HutatsuPluginCapability.castProvide =>
          'Plugin ini mengirim media dan judul '
              'yang kamu putar ke perangkat lain di '
              'jaringanmu.',
        HutatsuPluginCapability.lockPolicyProvide =>
          'Plugin ini memperketat kebijakan kunci '
              'profilmu; ia tidak menerima PIN atau '
              'tokenmu.',
        _ => '',
      };
}

/// Tujuan nyata per kemampuan sensitif: untuk apa
/// izin ini dipakai host deklaratif.
extension HutatsuSensitiveCapabilityPurpose
    on HutatsuPluginCapability {
  String get sensitivePurposeId => switch (this) {
        HutatsuPluginCapability.ttsProvide =>
          'Tujuan: membacakan teks yang kamu buka.',
        HutatsuPluginCapability.dictionaryProvide =>
          'Tujuan: mencari arti kata yang kamu pilih.',
        HutatsuPluginCapability.readingModeProvide =>
          'Tujuan: tampilan mode baca teksmu.',
        HutatsuPluginCapability.mediaResolve =>
          'Tujuan: menguraikan URL media yang kamu putar.',
        HutatsuPluginCapability.syncRead =>
          'Tujuan: membaca sinkronisasi profil aktif.',
        HutatsuPluginCapability.syncWrite =>
          'Tujuan: menulis sinkronisasi profil aktif.',
        HutatsuPluginCapability.trackerSyncProvide =>
          'Tujuan: mengirim status ke tracker pilihanmu.',
        HutatsuPluginCapability.backupProvide =>
          'Tujuan: ekspor/impor backup yang kamu setujui.',
        HutatsuPluginCapability.networkFetch =>
          'Tujuan: mengambil data dari jaringan untuk '
              'konten yang kamu minta.',
        HutatsuPluginCapability.downloadWrite =>
          'Tujuan: menyimpan berkas unduhanmu.',
        HutatsuPluginCapability.downloadPolicyProvide =>
          'Tujuan: mengatur antrean unduhanmu.',
        HutatsuPluginCapability.notificationPolicyProvide =>
          'Tujuan: mengatur notifikasi rilis untukmu.',
        HutatsuPluginCapability.notificationShow =>
          'Tujuan: menampilkan notifikasi rilis untukmu.',
        HutatsuPluginCapability.searchProvide =>
          'Tujuan: membantu pencarian yang kamu kirim.',
        HutatsuPluginCapability.castProvide =>
          'Tujuan: mengirim media ke perangkat pilihanmu.',
        HutatsuPluginCapability.lockPolicyProvide =>
          'Tujuan: memperketat kunci profilmu.',
        _ => '',
      };
}

/// Satu izin sensitif siap render: label + risiko +
/// tujuan + retensi + kuota nyata, tanpa
/// URL/hash/kredensial.
class HutatsuSensitivePermissionInfo {
  const HutatsuSensitivePermissionInfo(this.capability);

  final HutatsuPluginCapability capability;

  String get labelId => capability.labelId;
  String get riskId => capability.sensitiveRiskId;
  String get purposeId => capability.sensitivePurposeId;

  /// Retensi persetujuan apa adanya: tercatat per
  /// profil + manifest persis ini sampai kamu cabut
  /// atau update mengubah binding (wajib consent
  /// ulang, mulai nonaktif). Incognito sesi-saja,
  /// tidak disimpan.
  String get retentionId =>
      'Persetujuan tercatat untuk profil aktif dan '
      'versi manifest ini saja, sampai kamu cabut '
      'atau update mengubah izin (consent ulang, '
      'mulai nonaktif). Profil lain tidak mewarisi.';

  /// Kuota runtime nyata dari plafon host
  /// [HutatsuRuntimeQuotaPolicy] yang ditegakkan
  /// executor deklaratif; bukan angka karangan UI.
  String get quotaId {
    const policy = HutatsuRuntimeQuotaPolicy();
    final mib = policy.maxResponseBytes ~/ (1024 * 1024);
    return 'Kuota host: maks '
        '${policy.maxCallsPerWindow} panggilan per '
        '${policy.windowMs ~/ 1000} detik, respons '
        'maks $mib MiB, timeout '
        '${policy.timeoutMs ~/ 1000} detik, '
        '${policy.maxConcurrent} panggilan bersamaan.';
  }
}

/// Alasan layar consent diblokir fail-closed.
enum HutatsuSensitiveConsentBlock {
  /// Identitas profil belum termuat / kunci profil
  /// tidak terbaca: nama + izin disembunyikan.
  identityNotLoaded,

  /// Komunitas tanpa karantina masa depan:
  /// label + izin tampil, konfirmasi diblokir.
  communityQuarantineMissing,
}

/// Presentasi consent untuk satu manifest pada
/// konteks profil saat ini. Dibangun segar tiap
/// layar dibuka / gate flip; tidak disimpan.
class HutatsuSensitiveConsentPresentation {
  HutatsuSensitiveConsentPresentation._({
    required this.manifest,
    required this.provenance,
    required this.quarantineUntilWallClockMs,
    required this.block,
    required this.sessionOnly,
    required this.profileKey,
    required this.quarantineSatisfied,
  });

  factory HutatsuSensitiveConsentPresentation.evaluate({
    required HutatsuPluginManifest manifest,
    required HutatsuExtensionProvenance provenance,
    required int? quarantineUntilWallClockMs,
    required HutatsuPluginGateContext context,
    required String? profileKey,
    required int nowWallClockMs,
    bool quarantineSatisfied = false,
  }) {
    final key = _validProfileKey(profileKey);
    HutatsuSensitiveConsentBlock? block;
    if (!context.identityLoaded || key == null) {
      block = HutatsuSensitiveConsentBlock.identityNotLoaded;
    } else if (provenance ==
            HutatsuExtensionProvenance
                .communityUnverified &&
        !quarantineSatisfied &&
        (quarantineUntilWallClockMs == null ||
            quarantineUntilWallClockMs <= nowWallClockMs)) {
      block = HutatsuSensitiveConsentBlock
          .communityQuarantineMissing;
    }
    return HutatsuSensitiveConsentPresentation._(
      manifest: manifest,
      provenance: provenance,
      quarantineUntilWallClockMs:
          quarantineUntilWallClockMs,
      block: block,
      sessionOnly: context.isIncognito,
      profileKey: key,
      quarantineSatisfied: quarantineSatisfied,
    );
  }

  final HutatsuPluginManifest manifest;
  final HutatsuExtensionProvenance provenance;
  final int? quarantineUntilWallClockMs;
  final HutatsuSensitiveConsentBlock? block;

  /// Incognito: persetujuan hanya untuk sesi ini,
  /// tidak pernah persist.
  final bool sessionOnly;

  /// Scope akun+profil aktif (`owner:profileId`);
  /// null = tidak terbaca = fail-closed.
  final String? profileKey;

  /// Karantina komunitas sudah terbukti lewat oleh
  /// seam katalog pemanggil (hub); label belum
  /// terverifikasi tetap tampil.
  final bool quarantineSatisfied;

  bool get isBlocked => block != null;

  bool get isCommunityUnverified =>
      provenance ==
      HutatsuExtensionProvenance.communityUnverified;

  /// Label provenance jujur, sama dengan hub.
  String get provenanceLabel => isCommunityUnverified
      ? 'Belum terverifikasi'
      : 'Resmi · dikelola otomatis';

  /// Nama hanya tampil bila identitas termuat;
  /// identitas belum termuat tidak melihat nama
  /// plugin sama sekali.
  bool get _hidesDetails =>
      block ==
      HutatsuSensitiveConsentBlock.identityNotLoaded;

  String? get visibleName =>
      _hidesDetails ? null : manifest.name;

  /// Izin sensitif yang wajib disetujui satu per
  /// satu; kosong saat detail disembunyikan gate.
  List<HutatsuSensitivePermissionInfo>
      get sensitivePermissions => _hidesDetails
          ? const []
          : [
              for (final capability
                  in manifest.capabilities)
                if (capability.isSensitive)
                  HutatsuSensitivePermissionInfo(
                    capability,
                  ),
            ];

  /// Izin tidak sensitif, ditampilkan sebagai
  /// informasi jujur (tanpa toggle persetujuan).
  List<HutatsuPluginCapability>
      get nonSensitiveCapabilities => _hidesDetails
          ? const []
          : [
              for (final capability
                  in manifest.capabilities)
                if (!capability.isSensitive) capability,
            ];

  bool get requiresConsent =>
      manifest.sensitiveCapabilities.isNotEmpty;
}

String? _validProfileKey(String? key) {
  if (key == null || key.isEmpty || key.length > 256) {
    return null;
  }
  for (final unit in key.codeUnits) {
    if (unit <= 0x20 || unit == 0x7f) return null;
  }
  return key;
}

/// Grant hasil konfirmasi eksplisit per izin:
/// binding manifest persis + kemampuan sensitif
/// yang disetujui + scope profil. Diserahkan ke
/// penulis store lewat permintaan pasang
/// (`approvedSensitiveCapabilities` +
/// `consentBinding`); grant sesi incognito tidak
/// pernah diserahkan untuk persist.
class HutatsuSensitiveConsentGrant {
  HutatsuSensitiveConsentGrant({
    required this.binding,
    required Set<HutatsuPluginCapability>
        approvedCapabilities,
    required this.profileKey,
    required this.sessionOnly,
  }) : approvedCapabilities =
            Set.unmodifiable(approvedCapabilities);

  final HutatsuPluginConsentBinding binding;
  final Set<HutatsuPluginCapability>
      approvedCapabilities;
  final String profileKey;
  final bool sessionOnly;

  String get pluginId => binding.pluginId;

  /// Grant hanya berlaku untuk manifest persis
  /// yang ditampilkan saat persetujuan dan scope
  /// profil yang sama.
  bool appliesTo(
    HutatsuPluginManifest manifest, {
    required String? profileKey,
  }) =>
      profileKey != null &&
      profileKey == this.profileKey &&
      binding.matches(manifest) &&
      manifest.sensitiveCapabilities
          .every(approvedCapabilities.contains);
}

/// Sesi persetujuan satu layar consent. Approvals
/// mulai kosong (nol tercentang bawaan), hanya
/// izin sensitif manifest ini yang bisa diubah,
/// dan konfirmasi memeriksa ulang konteks segar
/// supaya flip gate/ganti profil di tengah layar
/// tidak menghasilkan grant basi.
class HutatsuSensitiveConsentSession {
  HutatsuSensitiveConsentSession({
    required this.presentation,
    required HutatsuPluginGateContext Function()
        contextProvider,
    required String? Function() profileKeyProvider,
    required int Function() wallClockMs,
  })  : _contextProvider = contextProvider,
        _profileKeyProvider = profileKeyProvider,
        _wallClockMs = wallClockMs;

  final HutatsuSensitiveConsentPresentation
      presentation;
  final HutatsuPluginGateContext Function()
      _contextProvider;
  final String? Function() _profileKeyProvider;
  final int Function() _wallClockMs;

  final Set<HutatsuPluginCapability> _approved = {};
  bool _closed = false;

  Set<HutatsuPluginCapability> get approved =>
      Set.unmodifiable(_approved);

  bool get isClosed => _closed;

  bool isApproved(HutatsuPluginCapability capability) =>
      _approved.contains(capability);

  /// Ubah persetujuan satu izin sensitif. Izin
  /// tidak sensitif / bukan milik manifest /
  /// layar terblokir / sesi tertutup ditolak
  /// (false, tidak ada perubahan).
  bool setApproved(
    HutatsuPluginCapability capability,
    bool approved,
  ) {
    if (_closed || presentation.isBlocked) return false;
    if (!capability.isSensitive ||
        !presentation.manifest.capabilities
            .contains(capability)) {
      return false;
    }
    if (approved) {
      _approved.add(capability);
    } else {
      _approved.remove(capability);
    }
    return true;
  }

  /// Konfirmasi hanya bila tidak terblokir dan
  /// SETIAP izin sensitif disetujui sendiri-
  /// sendiri. Manifest tanpa izin sensitif boleh
  /// lanjut tanpa toggle apa pun.
  bool get canConfirm =>
      !_closed &&
      !presentation.isBlocked &&
      presentation.profileKey != null &&
      presentation.manifest.sensitiveCapabilities
          .every(_approved.contains);

  /// Tolak: approvals dibuang, sesi tertutup,
  /// tidak ada grant — pemanggil tidak memasang/
  /// mengaktifkan apa pun.
  void reject() {
    _approved.clear();
    _closed = true;
  }

  /// Konfirmasi eksplisit. Konteks diperiksa ulang
  /// segar: identitas lepas, ganti profil/akun,
  /// karantina komunitas yang
  /// kedaluwarsa, atau keluar incognito (grant
  /// sesi tidak boleh jadi persisten) semuanya
  /// membatalkan grant (null, fail-closed).
  /// Masuk incognito di tengah sesi menurunkan
  /// grant menjadi sesi-saja.
  HutatsuSensitiveConsentGrant? confirm() {
    if (!canConfirm) return null;
    HutatsuPluginGateContext fresh;
    String? freshKey;
    try {
      fresh = _contextProvider();
      freshKey = _validProfileKey(_profileKeyProvider());
    } catch (_) {
      return null;
    }
    if (freshKey == null ||
        freshKey != presentation.profileKey) {
      return null;
    }
    if (presentation.sessionOnly && !fresh.isIncognito) {
      // Persetujuan diberikan di incognito; tidak
      // boleh diam-diam menjadi persisten.
      return null;
    }
    final reevaluated =
        HutatsuSensitiveConsentPresentation.evaluate(
      manifest: presentation.manifest,
      provenance: presentation.provenance,
      quarantineUntilWallClockMs:
          presentation.quarantineUntilWallClockMs,
      context: fresh,
      profileKey: freshKey,
      nowWallClockMs: _wallClockMs(),
      quarantineSatisfied:
          presentation.quarantineSatisfied,
    );
    if (reevaluated.isBlocked) return null;
    _closed = true;
    return HutatsuSensitiveConsentGrant(
      binding: HutatsuPluginConsentBinding.fromManifest(
        presentation.manifest,
      ),
      approvedCapabilities: {..._approved},
      profileKey: freshKey,
      sessionOnly: reevaluated.sessionOnly,
    );
  }
}

/// Penyimpanan grant di MEMORI saja: grant sesi
/// incognito hidup di sini dan tidak pernah
/// ditulis ke disk/store record; grant persisten
/// juga hanya singgah sampai install manager
/// menyerahkannya ke penulis store (binding
/// persisten sesudah itu milik record store).
/// Cabut/ganti profil/logout menghapus seketika.
class HutatsuSensitiveConsentSessionStore {
  final Map<String, HutatsuSensitiveConsentGrant>
      _grants = {};

  String _key(String profileKey, String pluginId) =>
      '$profileKey\u0000$pluginId';

  void remember(HutatsuSensitiveConsentGrant grant) {
    _grants[_key(grant.profileKey, grant.pluginId)] =
        grant;
  }

  /// Grant yang masih berlaku untuk manifest +
  /// scope profil ini; manifest berubah / profil
  /// lain = null (wajib consent ulang).
  HutatsuSensitiveConsentGrant? grantFor(
    HutatsuPluginManifest manifest, {
    required String? profileKey,
  }) {
    if (profileKey == null) return null;
    final grant = _grants[_key(profileKey, manifest.id)];
    if (grant == null ||
        !grant.appliesTo(
          manifest,
          profileKey: profileKey,
        )) {
      return null;
    }
    return grant;
  }

  /// Cabut grant satu plugin untuk satu profil:
  /// kemampuan terkait langsung tidak lagi punya
  /// persetujuan sesi. Mengembalikan true bila
  /// ada yang dicabut.
  bool revoke({
    required String? profileKey,
    required String pluginId,
  }) {
    if (profileKey == null) return false;
    return _grants.remove(_key(profileKey, pluginId)) !=
        null;
  }

  /// Ganti profil / flip incognito: seluruh grant
  /// profil itu dibuang.
  void clearProfile(String? profileKey) {
    if (profileKey == null) return;
    _grants.removeWhere(
      (key, grant) => grant.profileKey == profileKey,
    );
  }

  /// Logout: tidak ada grant yang diwarisi akun
  /// berikutnya.
  void clearAll() => _grants.clear();

  int get length => _grants.length;
}
