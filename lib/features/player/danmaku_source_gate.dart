/// Gerbang audit sumber danmaku — fail-closed, fakta saja, tanpa secret.
///
/// Overlay dan toggle danmaku sudah ada (seam fail-closed, opt-in
/// default OFF, gate Anak/incognito/identitas/NSFW), tetapi registry
/// provider produksi masih kosong jujur: belum ada sumber komentar
/// nyata yang terbukti layak. Modul ini mengunci syarat yang harus
/// dibuktikan SEBELUM provider pertama boleh didaftarkan, supaya
/// "sumbernya jalan" tidak pernah dianggap cukup.
///
/// Aturan yang dikunci:
/// - Hanya API publik yang terdokumentasi resmi. Endpoint web tak
///   terdokumentasi, scraping, dan meniru tanda tangan anti-bot
///   platform lain memblokir, seberapa pun stabil kelihatannya.
/// - Ketentuan layanan/lisensi sumber harus mengizinkan penampilan
///   di aplikasi pihak ketiga, dan itu wajib diverifikasi dari
///   sumber resmi penyedia — bukan blog, bukan repo komunitas.
/// - Kredensial tidak pernah tertanam di aplikasi. Secret yang
///   dienkripsi/obfuscated di klien tetap bisa diekstrak; model yang
///   lolos hanya: tanpa kredensial, kredensial milik user sendiri,
///   atau secret di server proxy milik kita yang sudah live.
/// - Privasi: provider tidak menerima identitas user/profil/akun,
///   dan tidak menerima riwayat tontonan melebihi identitas episode
///   yang sedang diputar.
/// - Gate sebelum panggilan, bukan sekadar overlay tersembunyi:
///   opt-in default OFF, profil Anak/incognito/identitas belum
///   termuat berarti nol panggilan provider, judul belum terbukti
///   aman butuh toggle 18+.
/// - Rate limit sumber diketahui dan dihormati klien (backoff,
///   berhenti saat 429, tanpa retry storm / rotasi identitas).
/// - Teks tak termoderasi disanitasi + dibatasi cap di seam, filter
///   kata tersedia, atribusi ditampilkan bila lisensi mewajibkan,
///   dan kegagalan sumber berarti overlay kosong — tidak pernah
///   komentar sintetis.
/// - Setiap sumber butuh persetujuan owner eksplisit per sumber.
library;

/// Jenis sumber danmaku yang dinilai gerbang ini.
enum DanmakuSourceKind {
  /// API eksternal milik pihak ketiga.
  externalApi,

  /// Berkas danmaku milik user sendiri yang diimpor lokal.
  userImportedFile,

  /// Danmaku komunitas Hutatsu sendiri (backend kita).
  hutatsuCommunity,
}

/// Model kredensial sumber. [embeddedSecret] tidak pernah lolos.
enum DanmakuCredentialModel {
  none,
  userSupplied,
  serverProxy,
  embeddedSecret,
}

/// Fakta kandidat sumber yang diverifikasi di luar aplikasi.
/// Semua bool adalah bukti/keputusan, bukan nilai secret.
/// Default kosong = belum layak, dan itu keadaan jujur hari ini
/// untuk semua kandidat yang sudah diaudit.
class DanmakuSourceSnapshot {
  const DanmakuSourceSnapshot({
    this.sourceId,
    this.kind = DanmakuSourceKind.externalApi,
    this.documentedPublicApi = false,
    this.termsAllowThirdPartyDisplay = false,
    this.termsVerifiedFromOfficialSource = false,
    this.credentialModel = DanmakuCredentialModel.embeddedSecret,
    this.serverProxyLive = false,
    this.httpsOnly = false,
    this.rateLimitKnown = false,
    this.clientRespectsRateLimit = false,
    this.sendsUserIdentity = true,
    this.sendsWatchHistoryBeyondEpisode = true,
    this.optInDefaultOff = false,
    this.kidsIncognitoGateBeforeCall = false,
    this.nsfwProvenSafeGate = false,
    this.textSanitizedAndCapped = false,
    this.keywordFilteringAvailable = false,
    this.attributionRequired = true,
    this.attributionImplemented = false,
    this.noSyntheticFallback = false,
    this.ownerApprovedSource = false,
    this.userRightsAcknowledged = false,
    this.localOnlyNoUpload = false,
    this.moderationPlanReady = false,
    this.abuseHandlingReady = false,
    this.kidsSafetyPlanReady = false,
  });

  /// Id sumber stabil (mis. nama provider), bukan URL endpoint.
  final String? sourceId;
  final DanmakuSourceKind kind;

  /// API publik terdokumentasi resmi oleh penyedia.
  final bool documentedPublicApi;

  /// ToS/lisensi mengizinkan penampilan di aplikasi pihak ketiga.
  final bool termsAllowThirdPartyDisplay;

  /// Izin di atas diverifikasi dari dokumen resmi penyedia.
  final bool termsVerifiedFromOfficialSource;

  final DanmakuCredentialModel credentialModel;

  /// Untuk [DanmakuCredentialModel.serverProxy]: proxy milik kita
  /// yang memegang secret sudah live dan terverifikasi.
  final bool serverProxyLive;

  final bool httpsOnly;
  final bool rateLimitKnown;

  /// Klien backoff dan berhenti saat 429; tanpa rotasi identitas.
  final bool clientRespectsRateLimit;

  /// Privasi: keduanya wajib false untuk lolos.
  final bool sendsUserIdentity;
  final bool sendsWatchHistoryBeyondEpisode;

  /// Gate produk yang sudah dibangun di seam overlay/provider.
  final bool optInDefaultOff;
  final bool kidsIncognitoGateBeforeCall;
  final bool nsfwProvenSafeGate;

  final bool textSanitizedAndCapped;
  final bool keywordFilteringAvailable;
  final bool attributionRequired;
  final bool attributionImplemented;

  /// Kegagalan sumber = overlay kosong, bukan komentar karangan.
  final bool noSyntheticFallback;

  /// Keputusan owner eksplisit untuk sumber ini.
  final bool ownerApprovedSource;

  /// Khusus berkas impor user: user mengakui hak atas berkasnya dan
  /// berkas tidak pernah diunggah ke mana pun.
  final bool userRightsAcknowledged;
  final bool localOnlyNoUpload;

  /// Khusus komunitas Hutatsu: moderasi, penanganan abuse, dan
  /// rencana keamanan Anak siap sebelum komentar pertama tampil.
  final bool moderationPlanReady;
  final bool abuseHandlingReady;
  final bool kidsSafetyPlanReady;
}

enum DanmakuSourceBlocker {
  sourceIdMissing,
  undocumentedOrScrapedApi,
  termsForbidOrUnproven,
  termsNotVerifiedOfficially,
  embeddedSecret,
  serverProxyNotLive,
  notHttpsOnly,
  rateLimitUnknown,
  rateLimitNotRespected,
  sendsUserIdentity,
  sendsWatchHistory,
  optInNotDefaultOff,
  kidsIncognitoGateMissing,
  nsfwGateMissing,
  textNotSanitizedOrCapped,
  keywordFilteringMissing,
  attributionMissing,
  syntheticFallbackPossible,
  ownerApprovalMissing,
  userRightsNotAcknowledged,
  importedFileLeavesDevice,
  moderationPlanMissing,
  abuseHandlingMissing,
  kidsSafetyPlanMissing,
}

class DanmakuSourceVerdict {
  const DanmakuSourceVerdict(this.blockers);

  final List<DanmakuSourceBlocker> blockers;

  /// Satu-satunya jalan mendaftarkan provider produksi: nol pemblokir.
  bool get mayRegisterProductionProvider => blockers.isEmpty;
}

DanmakuSourceVerdict evaluateDanmakuSource(DanmakuSourceSnapshot s) {
  final blockers = <DanmakuSourceBlocker>[];
  void block(bool condition, DanmakuSourceBlocker blocker) {
    if (condition) blockers.add(blocker);
  }

  final isExternal = s.kind == DanmakuSourceKind.externalApi;
  final isImport = s.kind == DanmakuSourceKind.userImportedFile;
  final isCommunity = s.kind == DanmakuSourceKind.hutatsuCommunity;

  block(
    s.sourceId == null || s.sourceId!.trim().isEmpty,
    DanmakuSourceBlocker.sourceIdMissing,
  );

  // Sumber eksternal: API resmi + izin tampil terverifikasi resmi.
  // Berkas milik user dan komunitas sendiri tidak dinilai dari ToS
  // pihak ketiga, tetapi punya syaratnya sendiri di bawah.
  if (isExternal) {
    block(!s.documentedPublicApi, DanmakuSourceBlocker.undocumentedOrScrapedApi);
    block(
      !s.termsAllowThirdPartyDisplay,
      DanmakuSourceBlocker.termsForbidOrUnproven,
    );
    block(
      !s.termsVerifiedFromOfficialSource,
      DanmakuSourceBlocker.termsNotVerifiedOfficially,
    );
    block(!s.rateLimitKnown, DanmakuSourceBlocker.rateLimitUnknown);
    block(
      !s.clientRespectsRateLimit,
      DanmakuSourceBlocker.rateLimitNotRespected,
    );
  }

  // Semua sumber berjaringan wajib HTTPS; hanya berkas lokal bebas.
  block(!isImport && !s.httpsOnly, DanmakuSourceBlocker.notHttpsOnly);

  // Kredensial tertanam tidak pernah lolos, jenis sumber apa pun.
  block(
    s.credentialModel == DanmakuCredentialModel.embeddedSecret,
    DanmakuSourceBlocker.embeddedSecret,
  );
  block(
    s.credentialModel == DanmakuCredentialModel.serverProxy &&
        !s.serverProxyLive,
    DanmakuSourceBlocker.serverProxyNotLive,
  );

  // Privasi dan gate produk berlaku untuk semua jenis sumber.
  block(s.sendsUserIdentity, DanmakuSourceBlocker.sendsUserIdentity);
  block(
    s.sendsWatchHistoryBeyondEpisode,
    DanmakuSourceBlocker.sendsWatchHistory,
  );
  block(!s.optInDefaultOff, DanmakuSourceBlocker.optInNotDefaultOff);
  block(
    !s.kidsIncognitoGateBeforeCall,
    DanmakuSourceBlocker.kidsIncognitoGateMissing,
  );
  block(!s.nsfwProvenSafeGate, DanmakuSourceBlocker.nsfwGateMissing);
  block(
    !s.textSanitizedAndCapped,
    DanmakuSourceBlocker.textNotSanitizedOrCapped,
  );
  block(
    !s.keywordFilteringAvailable,
    DanmakuSourceBlocker.keywordFilteringMissing,
  );
  block(
    s.attributionRequired && !s.attributionImplemented,
    DanmakuSourceBlocker.attributionMissing,
  );
  block(
    !s.noSyntheticFallback,
    DanmakuSourceBlocker.syntheticFallbackPossible,
  );
  block(!s.ownerApprovedSource, DanmakuSourceBlocker.ownerApprovalMissing);

  if (isImport) {
    block(
      !s.userRightsAcknowledged,
      DanmakuSourceBlocker.userRightsNotAcknowledged,
    );
    block(!s.localOnlyNoUpload, DanmakuSourceBlocker.importedFileLeavesDevice);
  }
  if (isCommunity) {
    block(!s.moderationPlanReady, DanmakuSourceBlocker.moderationPlanMissing);
    block(!s.abuseHandlingReady, DanmakuSourceBlocker.abuseHandlingMissing);
    block(!s.kidsSafetyPlanReady, DanmakuSourceBlocker.kidsSafetyPlanMissing);
  }

  return DanmakuSourceVerdict(blockers);
}

/// Kandidat yang sudah diaudit, dengan fakta apa adanya per audit
/// provider danmaku 19 Desember 2026 (lihat DANMAKU-SOURCE-AUDIT.md).
/// Tidak satu pun lolos hari ini; registry produksi tetap kosong
/// sampai fakta berubah dan owner menyetujui sumbernya.
const List<DanmakuSourceSnapshot> auditedDanmakuCandidates =
    <DanmakuSourceSnapshot>[
  // Platform video besar tanpa API danmaku publik resmi: endpoint
  // web tak terdokumentasi + tanda tangan anti-bot, perjanjian
  // developer melarang pengumpulan otomatis tanpa izin tertulis.
  DanmakuSourceSnapshot(sourceId: 'bilibili-web-endpoints'),
  // API danmaku terdokumentasi komunitas dan wajib appId/secret
  // bertanda tangan; ToS resmi belum terverifikasi dari sumber
  // resmi, secret tidak boleh tertanam, proxy server belum ada,
  // owner belum menyetujui sumber ini.
  DanmakuSourceSnapshot(
    sourceId: 'dandanplay-api',
    documentedPublicApi: true,
    credentialModel: DanmakuCredentialModel.serverProxy,
    httpsOnly: true,
  ),
  // Aggregator self-hosted yang mengambil danmaku dari platform
  // upstream: lisensi copyleft kuat + masalah ToS upstream.
  DanmakuSourceSnapshot(sourceId: 'danmu-api-aggregator'),
  // Berkas danmaku milik user: parser lokal fail-closed + gate
  // pengakuan hak per impor sudah dibangun (danmaku_local_import.dart,
  // sesi saja, nol unggahan/jaringan, sanitasi+cap+filter kata).
  // Tetap belum lolos sebagai provider terdaftar: seam opt-in/gate
  // Anak-incognito/NSFW ada di stack overlay box1 yang belum ter-merge
  // ke branch ini, pengakuan hak bersifat per impor (bukan fakta
  // global), dan owner belum menyetujui pendaftaran sumber ini.
  DanmakuSourceSnapshot(
    sourceId: 'user-imported-file',
    kind: DanmakuSourceKind.userImportedFile,
    credentialModel: DanmakuCredentialModel.none,
    httpsOnly: true,
    sendsUserIdentity: false,
    sendsWatchHistoryBeyondEpisode: false,
    textSanitizedAndCapped: true,
    keywordFilteringAvailable: true,
    attributionRequired: false,
    noSyntheticFallback: true,
    localOnlyNoUpload: true,
  ),
  // Komunitas Hutatsu sendiri: kita yang memegang ToS, tetapi
  // moderasi/abuse/keamanan Anak belum siap.
  DanmakuSourceSnapshot(
    sourceId: 'hutatsu-community',
    kind: DanmakuSourceKind.hutatsuCommunity,
    credentialModel: DanmakuCredentialModel.none,
    httpsOnly: true,
    sendsUserIdentity: false,
    sendsWatchHistoryBeyondEpisode: false,
    attributionRequired: false,
  ),
];
