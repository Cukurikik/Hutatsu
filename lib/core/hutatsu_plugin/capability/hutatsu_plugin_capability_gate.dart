/// Capability gate per hook untuk executor deklaratif
/// Ekstensi Terkelola tahap 3.2, fail-closed.
///
/// Satu pintu keputusan sebelum host menafsirkan SATU
/// hook deklaratif (player/reader/metadata/sync/
/// extension/download/notification/general): hook hanya
/// boleh jalan bila SEMUA lapis lolos pada konteks
/// TERKINI, bukan konteks saat pasang:
///
/// 1. identitas profil termuat, bukan Kids, bukan
///    incognito — diperiksa paling dulu, sebelum
///    manifest/hook disentuh, supaya profil terlarang
///    tidak mendapat oracle validasi apa pun;
/// 2. plugin diaktifkan untuk profil ini
///    (`enabledForProfile`, default pemanggil wajib
///    false: terpasang bukan berarti aktif);
/// 3. manifest sah struktural (termasuk format hash
///    artefak), versi aplikasi cukup, URL entry/
///    artefak/homepage HTTPS bersih bukan privat,
///    bukan blacklist, dan kanonik persis;
/// 4. manifest NSFW dan konten dewasa per panggilan
///    sama-sama butuh toggle 18+ profil dewasa;
/// 5. hook cocok jenis plugin, dinyatakan manifest,
///    dan hook pendamping yang dibutuhkan operasi
///    (mis. `networkFetch` untuk operasi pencarian
///    executor) juga dinyatakan manifest;
/// 6. pin `entrySha256` cocok SEBELUM daftar hook
///    entry dipercaya: hook wajib ada di entry yang
///    hash-nya terpin, bukan entry pengganti;
/// 7. persetujuan sensitif terikat manifest persis
///    (consent binding) dan kemampuan yang wajib
///    persetujuan eksplisit untuk hook ini sudah
///    disetujui satu per satu.
///
/// Cakupan persetujuan dibedakan jujur:
///
/// - [HutatsuPluginApprovalScope.perHook] (bawaan,
///   jalur deklaratif): hanya hook + pendampingnya
///   yang wajib disetujui. Host menafsirkan operasi
///   deklaratif terbatas, jadi pencabutan kemampuan
///   sensitif lain yang tidak dipakai operasi ini
///   tidak mematikan hook lokal yang tidak
///   membutuhkannya; operasi yang membutuhkannya
///   wajib menyatakannya sebagai pendamping.
/// - [HutatsuPluginApprovalScope.wholeManifest]
///   (registry callback player/metadata): callback
///   dalam proses tidak bisa dibuktikan hanya memakai
///   satu kemampuan, jadi SEMUA kemampuan sensitif
///   manifest wajib tetap disetujui — perilaku lama
///   registry dipertahankan, tidak dilemahkan.
///
/// Kemampuan reader `ownStorage`, `chapterProvide`,
/// `pageProvide`, dan `subtitleProvide` diperlakukan
/// wajib persetujuan eksplisit di gate ini walau
/// fondasi tidak menggolongkannya sensitif, mengikuti
/// postur gate reader yang sudah ada: penyimpanan
/// sendiri bisa menyimpan teks yang disetujui
/// melampaui satu operasi, dan penyedia isi bacaan
/// menentukan yang dilihat pengguna.
///
/// Yang TIDAK dilakukan modul ini: menjalankan kode
/// pihak ketiga dalam bentuk apa pun (tahap 4 gerbang
/// owner belum dibuka), network, membaca byte entry,
/// atau membuktikan provenance official/community
/// (klaim pemanggil, caveat fondasi). Pin entry di
/// sini adalah hash yang dinyatakan pemanggil dari
/// index/manifest terverifikasi dan hash byte entry
/// yang benar-benar dimuat; pemanggil tidak boleh
/// menghitung pin dari byte yang baru diunduh, karena
/// itu membatalkan gunanya pin.
library;

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_url.dart';

/// Keluarga hook menurut wilayah pluginnya.
enum HutatsuPluginHookFamily {
  extension,
  player,
  reader,
  metadata,
  sync,
  download,
  notification,
  cast,
  profileSecurity,
  general,
}

/// Keluarga wilayah satu hook/kemampuan. Kemampuan
/// umum (network/storage/unduh/notifikasi tampil)
/// tidak dimiliki satu wilayah: keluarga `general`,
/// dan jenis plugin yang boleh memintanya tetap
/// dibatasi `allowedKinds` fondasi.
HutatsuPluginHookFamily hutatsuPluginHookFamily(
  HutatsuPluginCapability hook, {
  HutatsuPluginKind? kind,
}) {
  // Subtitle milik player dan reader: keluarga
  // mengikuti jenis plugin bila diketahui.
  if (hook == HutatsuPluginCapability.subtitleProvide &&
      kind == HutatsuPluginKind.reader) {
    return HutatsuPluginHookFamily.reader;
  }
  return switch (hook) {
    HutatsuPluginCapability.catalogProvide ||
    HutatsuPluginCapability.searchProvide ||
    HutatsuPluginCapability.mediaResolve =>
      HutatsuPluginHookFamily.extension,
    HutatsuPluginCapability.playbackProvide =>
      HutatsuPluginHookFamily.player,
    HutatsuPluginCapability.subtitleProvide =>
      HutatsuPluginHookFamily.player,
    HutatsuPluginCapability.chapterProvide ||
    HutatsuPluginCapability.pageProvide ||
    HutatsuPluginCapability.ttsProvide ||
    HutatsuPluginCapability.dictionaryProvide ||
    HutatsuPluginCapability.readingModeProvide =>
      HutatsuPluginHookFamily.reader,
    HutatsuPluginCapability.metadataProvide =>
      HutatsuPluginHookFamily.metadata,
    HutatsuPluginCapability.syncRead ||
    HutatsuPluginCapability.syncWrite ||
    HutatsuPluginCapability.trackerSyncProvide ||
    HutatsuPluginCapability.backupProvide =>
      HutatsuPluginHookFamily.sync,
    HutatsuPluginCapability.downloadPolicyProvide =>
      HutatsuPluginHookFamily.download,
    HutatsuPluginCapability.notificationPolicyProvide =>
      HutatsuPluginHookFamily.notification,
    HutatsuPluginCapability.castProvide => HutatsuPluginHookFamily.cast,
    HutatsuPluginCapability.lockPolicyProvide =>
      HutatsuPluginHookFamily.profileSecurity,
    HutatsuPluginCapability.networkFetch ||
    HutatsuPluginCapability.ownStorage ||
    HutatsuPluginCapability.downloadWrite ||
    HutatsuPluginCapability.notificationShow =>
      HutatsuPluginHookFamily.general,
  };
}

/// Apakah [hook] wajib persetujuan eksplisit per
/// kemampuan untuk jenis [kind] di gate ini:
/// kemampuan sensitif fondasi selalu, ditambah
/// kemampuan reader yang oleh gate reader sudah
/// diperlakukan setara sensitif.
bool hutatsuPluginHookRequiresApproval(
  HutatsuPluginCapability hook,
  HutatsuPluginKind kind,
) {
  if (hook.isSensitive) return true;
  if (kind != HutatsuPluginKind.reader) return false;
  return switch (hook) {
    HutatsuPluginCapability.ownStorage ||
    HutatsuPluginCapability.chapterProvide ||
    HutatsuPluginCapability.pageProvide ||
    HutatsuPluginCapability.subtitleProvide => true,
    _ => false,
  };
}

/// Cakupan persetujuan sensitif yang dituntut gate.
enum HutatsuPluginApprovalScope {
  /// Hanya hook + pendamping operasi ini (deklaratif).
  perHook,

  /// Semua kemampuan sensitif manifest (callback).
  wholeManifest,
}

enum HutatsuPluginCapabilityGateDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  notEnabledForProfile,
  manifestInvalid,
  appVersionTooOld,
  nonHttpsUrl,
  privateHost,
  blacklistedHost,
  nonCanonicalUrl,
  nsfwNeedsAdultToggle,
  adultContentNeedsToggle,
  hookKindMismatch,
  hookNotInManifest,
  companionNotInManifest,
  entryPinMissing,
  entryPinMalformed,
  entryPinMismatch,
  hookNotInEntry,
  companionNotInEntry,
  consentBindingMissing,
  consentBindingMismatch,
  sensitiveNotApproved,

  /// Hanya keputusan keseluruhan batch kosong; gate
  /// satu hook tidak pernah mengembalikannya.
  emptyHookRequest,
}

/// Permintaan gate satu hook. Semua set disalin
/// defensif tak bisa diubah: mutasi set asal sesudah
/// permintaan dibuat tidak mengubah yang diverifikasi.
class HutatsuPluginCapabilityGateRequest {
  HutatsuPluginCapabilityGateRequest({
    required this.manifest,
    required this.hook,
    required Set<HutatsuPluginCapability> declaredEntryHooks,
    required this.enabledForProfile,
    this.consentBinding,
    this.entrySha256Pin,
    this.entrySha256Actual,
    this.requireEntryPin = true,
    this.contentIsAdult = false,
    Set<HutatsuPluginCapability> companionHooks = const {},
    this.approvalScope = HutatsuPluginApprovalScope.perHook,
  })  : declaredEntryHooks =
            Set.unmodifiable(declaredEntryHooks),
        companionHooks = Set.unmodifiable(companionHooks);

  final HutatsuPluginManifest manifest;

  /// Hook/kemampuan yang akan dijalankan host.
  final HutatsuPluginCapability hook;

  /// Hook yang dinyatakan entry deklaratif yang
  /// byte-nya menghasilkan [entrySha256Actual].
  /// Daftar dari entry lain tidak berlaku: pin
  /// diperiksa sebelum daftar ini dipercaya.
  final Set<HutatsuPluginCapability> declaredEntryHooks;

  /// Plugin diaktifkan eksplisit untuk profil ini.
  /// Pemanggil wajib meneruskan false bila belum ada
  /// opt-in per profil yang tercatat.
  final bool enabledForProfile;

  /// Ikatan persetujuan ke manifest persis; wajib
  /// bila ada kemampuan wajib-persetujuan dalam
  /// cakupan, dan bila diberikan selalu wajib cocok.
  final HutatsuPluginConsentBinding? consentBinding;

  /// Pin `entrySha256` dari index/manifest
  /// terverifikasi (bukan dari byte yang diunduh).
  final String? entrySha256Pin;

  /// Hash byte entry yang benar-benar dimuat host.
  final String? entrySha256Actual;

  /// Jalur executor deklaratif wajib pin (bawaan).
  /// Registry callback lama yang tidak memuat entry
  /// menyatakan false secara eksplisit dan tetap
  /// tunduk cakupan wholeManifest; itu bukan izin
  /// menjalankan entry tanpa pin.
  final bool requireEntryPin;

  /// Konten panggilan ini dewasa/NSFW menurut host,
  /// walau manifest plugin tidak NSFW. Tanpa toggle
  /// 18+ hook ditahan utuh.
  final bool contentIsAdult;

  /// Kemampuan pendamping yang dibutuhkan operasi
  /// ini (mis. `networkFetch` untuk pencarian
  /// executor). Pendamping tunduk pemeriksaan yang
  /// sama seperti hook utama.
  final Set<HutatsuPluginCapability> companionHooks;

  final HutatsuPluginApprovalScope approvalScope;
}

class HutatsuPluginCapabilityGateResult {
  HutatsuPluginCapabilityGateResult(
    this.decision, {
    required this.hook,
    required this.kind,
    Set<HutatsuPluginCapability> missingCapabilities =
        const {},
    this.manifestReject,
  }) : missingCapabilities =
            Set.unmodifiable(missingCapabilities);

  final HutatsuPluginCapabilityGateDecision decision;
  final HutatsuPluginCapability hook;
  final HutatsuPluginKind kind;

  /// Kemampuan wajib-persetujuan yang belum
  /// disetujui, terisi pada sensitiveNotApproved.
  final Set<HutatsuPluginCapability> missingCapabilities;

  /// Rincian kerusakan manifest pada manifestInvalid.
  final HutatsuPluginManifestReject? manifestReject;

  HutatsuPluginHookFamily get family =>
      hutatsuPluginHookFamily(hook, kind: kind);

  bool get isAllowed =>
      decision ==
      HutatsuPluginCapabilityGateDecision.allowed;

  String get message =>
      hutatsuPluginCapabilityGateMessage(decision);
}

/// Gate satu hook, fail-closed berurutan sesuai
/// dokumentasi modul. Tidak pernah melempar untuk
/// masukan rusak: manifest manual yang melewati
/// parser tetap divalidasi ulang di sini.
HutatsuPluginCapabilityGateResult
    hutatsuPluginCapabilityGate(
  HutatsuPluginGateContext context,
  HutatsuPluginCapabilityGateRequest request,
) {
  final hook = request.hook;
  HutatsuPluginCapabilityGateResult decide(
    HutatsuPluginCapabilityGateDecision decision,
  ) =>
      HutatsuPluginCapabilityGateResult(
        decision,
        hook: hook,
        kind: request.manifest.kind,
      );

  // Profil terlarang paling dulu: tanpa oracle
  // validasi manifest/hook/pin untuk Kids,
  // incognito, atau identitas belum termuat.
  if (!context.identityLoaded) {
    return decide(
      HutatsuPluginCapabilityGateDecision.identityNotLoaded,
    );
  }
  if (context.isKids) {
    return decide(
      HutatsuPluginCapabilityGateDecision.kidsProfile,
    );
  }
  if (context.isIncognito) {
    return decide(
      HutatsuPluginCapabilityGateDecision.incognito,
    );
  }
  if (!request.enabledForProfile) {
    return decide(
      HutatsuPluginCapabilityGateDecision
          .notEnabledForProfile,
    );
  }

  final manifest = request.manifest;
  final structureReject =
      hutatsuPluginValidateManifestStructure(manifest);
  if (structureReject != null) {
    return HutatsuPluginCapabilityGateResult(
      HutatsuPluginCapabilityGateDecision.manifestInvalid,
      hook: hook,
      kind: manifest.kind,
      manifestReject: structureReject,
    );
  }
  if (!hutatsuPluginIsSha256(manifest.sha256)) {
    return HutatsuPluginCapabilityGateResult(
      HutatsuPluginCapabilityGateDecision.manifestInvalid,
      hook: hook,
      kind: manifest.kind,
      manifestReject:
          HutatsuPluginManifestReject.badSha256,
    );
  }
  final versionCompare = hutatsuPluginCompareSemver(
    context.currentAppVersion,
    manifest.minAppVersion,
  );
  if (versionCompare == null) {
    return HutatsuPluginCapabilityGateResult(
      HutatsuPluginCapabilityGateDecision.manifestInvalid,
      hook: hook,
      kind: manifest.kind,
      manifestReject:
          HutatsuPluginManifestReject.badMinAppVersion,
    );
  }
  if (versionCompare < 0) {
    return decide(
      HutatsuPluginCapabilityGateDecision.appVersionTooOld,
    );
  }

  final urls = <(String, HutatsuPluginUrlRole)>[
    (manifest.entryUrl, HutatsuPluginUrlRole.entryOrArtifact),
    (
      manifest.artifactUrl,
      HutatsuPluginUrlRole.entryOrArtifact
    ),
    if (manifest.homepageUrl != null)
      (manifest.homepageUrl!, HutatsuPluginUrlRole.homepage),
  ];
  final classes = urls
      .map(
        (url) =>
            hutatsuPluginClassifyUrl(url.$1, role: url.$2),
      )
      .toList();
  for (final urlClass in classes) {
    if (urlClass ==
        HutatsuPluginUrlClass.nonHttpsOrUserinfo) {
      return decide(
        HutatsuPluginCapabilityGateDecision.nonHttpsUrl,
      );
    }
    if (urlClass ==
        HutatsuPluginUrlClass.privateOrInvalidHost) {
      return decide(
        HutatsuPluginCapabilityGateDecision.privateHost,
      );
    }
  }
  if (classes.contains(
    HutatsuPluginUrlClass.blacklistedHost,
  )) {
    return decide(
      HutatsuPluginCapabilityGateDecision.blacklistedHost,
    );
  }
  for (final url in urls) {
    if (hutatsuPluginCanonicalHttpsUrl(
          url.$1,
          role: url.$2,
        ) !=
        url.$1) {
      return decide(
        HutatsuPluginCapabilityGateDecision.nonCanonicalUrl,
      );
    }
  }

  if (manifest.nsfw && !context.adultToggle18) {
    return decide(
      HutatsuPluginCapabilityGateDecision
          .nsfwNeedsAdultToggle,
    );
  }
  if (request.contentIsAdult && !context.adultToggle18) {
    return decide(
      HutatsuPluginCapabilityGateDecision
          .adultContentNeedsToggle,
    );
  }

  // Pendamping diurutkan nama supaya keputusan
  // deterministik tidak bergantung urutan set.
  final companions = request.companionHooks.toList()
    ..sort((a, b) => a.wireName.compareTo(b.wireName));
  final manifestCapabilities = manifest.capabilities.toSet();

  if (!hook.allowedKinds.contains(manifest.kind) ||
      companions.any(
        (companion) =>
            !companion.allowedKinds.contains(manifest.kind),
      )) {
    return decide(
      HutatsuPluginCapabilityGateDecision.hookKindMismatch,
    );
  }
  if (!manifestCapabilities.contains(hook)) {
    return decide(
      HutatsuPluginCapabilityGateDecision.hookNotInManifest,
    );
  }
  if (companions.any(
    (companion) =>
        !manifestCapabilities.contains(companion),
  )) {
    return decide(
      HutatsuPluginCapabilityGateDecision
          .companionNotInManifest,
    );
  }

  // Pin sebelum daftar hook entry dipercaya. Pin
  // yang diberikan sebagian (satu sisi saja) selalu
  // ditolak walau requireEntryPin false: setengah
  // pin adalah klaim verifikasi yang tidak utuh.
  final pin = request.entrySha256Pin;
  final actual = request.entrySha256Actual;
  if (request.requireEntryPin && (pin == null || actual == null)) {
    return decide(
      HutatsuPluginCapabilityGateDecision.entryPinMissing,
    );
  }
  if ((pin == null) != (actual == null)) {
    return decide(
      HutatsuPluginCapabilityGateDecision.entryPinMissing,
    );
  }
  if (pin != null && actual != null) {
    if (!hutatsuPluginIsSha256(pin) ||
        !hutatsuPluginIsSha256(actual)) {
      return decide(
        HutatsuPluginCapabilityGateDecision.entryPinMalformed,
      );
    }
    if (pin != actual) {
      return decide(
        HutatsuPluginCapabilityGateDecision.entryPinMismatch,
      );
    }
  }

  if (!request.declaredEntryHooks.contains(hook)) {
    return decide(
      HutatsuPluginCapabilityGateDecision.hookNotInEntry,
    );
  }
  if (companions.any(
    (companion) =>
        !request.declaredEntryHooks.contains(companion),
  )) {
    return decide(
      HutatsuPluginCapabilityGateDecision.companionNotInEntry,
    );
  }

  final requiredApprovals = switch (request.approvalScope) {
    HutatsuPluginApprovalScope.perHook => <HutatsuPluginCapability>{
        for (final capability in [hook, ...companions])
          if (hutatsuPluginHookRequiresApproval(
            capability,
            manifest.kind,
          ))
            capability,
      },
    HutatsuPluginApprovalScope.wholeManifest =>
      <HutatsuPluginCapability>{
        for (final capability in manifestCapabilities)
          if (hutatsuPluginHookRequiresApproval(
            capability,
            manifest.kind,
          ))
            capability,
      },
  };

  final binding = request.consentBinding;
  if (binding == null && requiredApprovals.isNotEmpty) {
    return decide(
      HutatsuPluginCapabilityGateDecision
          .consentBindingMissing,
    );
  }
  if (binding != null && !binding.matches(manifest)) {
    return decide(
      HutatsuPluginCapabilityGateDecision
          .consentBindingMismatch,
    );
  }
  final missing = requiredApprovals.difference(
    context.approvedCapabilities,
  );
  if (missing.isNotEmpty) {
    return HutatsuPluginCapabilityGateResult(
      HutatsuPluginCapabilityGateDecision
          .sensitiveNotApproved,
      hook: hook,
      kind: manifest.kind,
      missingCapabilities: missing,
    );
  }
  return decide(
    HutatsuPluginCapabilityGateDecision.allowed,
  );
}

/// Hasil gate batch beberapa hook satu plugin.
class HutatsuPluginCapabilityBatchResult {
  HutatsuPluginCapabilityBatchResult(
    Map<
            HutatsuPluginCapability,
            HutatsuPluginCapabilityGateResult>
        results,
  ) : results = Map.unmodifiable(results);

  /// Keputusan per hook, urutan masukan pertama
  /// (duplikat digabung satu keputusan).
  final Map<HutatsuPluginCapability,
      HutatsuPluginCapabilityGateResult> results;

  Set<HutatsuPluginCapability> get allowedHooks =>
      Set.unmodifiable(
        results.entries
            .where((entry) => entry.value.isAllowed)
            .map((entry) => entry.key),
      );

  Set<HutatsuPluginCapability> get blockedHooks =>
      Set.unmodifiable(
        results.entries
            .where((entry) => !entry.value.isAllowed)
            .map((entry) => entry.key),
      );

  /// Batch kosong tidak pernah dianggap lolos.
  bool get isFullyAllowed =>
      results.isNotEmpty &&
      results.values.every((result) => result.isAllowed);

  /// Keputusan keseluruhan: allowed hanya bila semua
  /// hook lolos; selain itu blokir pertama menurut
  /// urutan masukan, atau emptyHookRequest.
  HutatsuPluginCapabilityGateDecision get decision {
    if (results.isEmpty) {
      return HutatsuPluginCapabilityGateDecision
          .emptyHookRequest;
    }
    for (final result in results.values) {
      if (!result.isAllowed) return result.decision;
    }
    return HutatsuPluginCapabilityGateDecision.allowed;
  }
}

/// Gate batch: tiap hook dinilai sendiri-sendiri
/// dengan konteks/manifest/pin yang sama, supaya
/// satu hook terblokir tidak menyembunyikan hook
/// lain yang sah dan sebaliknya. [requestFor]
/// membangun permintaan per hook (pendamping boleh
/// beda per hook); konteks terlarang memblokir
/// semua hook dengan keputusan yang sama.
HutatsuPluginCapabilityBatchResult
    hutatsuPluginCapabilityGateBatch(
  HutatsuPluginGateContext context,
  Iterable<HutatsuPluginCapability> hooks,
  HutatsuPluginCapabilityGateRequest Function(
    HutatsuPluginCapability hook,
  ) requestFor,
) {
  final results =
      <HutatsuPluginCapability,
          HutatsuPluginCapabilityGateResult>{};
  for (final hook in hooks) {
    if (results.containsKey(hook)) continue;
    final built = requestFor(hook);
    // Permintaan yang hook-nya beda dari kunci batch
    // dibangun ulang dengan hook kunci: keputusan
    // tidak pernah tercatat untuk hook lain.
    final request = built.hook == hook
        ? built
        : HutatsuPluginCapabilityGateRequest(
            manifest: built.manifest,
            hook: hook,
            declaredEntryHooks: built.declaredEntryHooks,
            enabledForProfile: built.enabledForProfile,
            consentBinding: built.consentBinding,
            entrySha256Pin: built.entrySha256Pin,
            entrySha256Actual: built.entrySha256Actual,
            requireEntryPin: built.requireEntryPin,
            contentIsAdult: built.contentIsAdult,
            companionHooks: built.companionHooks,
            approvalScope: built.approvalScope,
          );
    results[hook] =
        hutatsuPluginCapabilityGate(context, request);
  }
  return HutatsuPluginCapabilityBatchResult(results);
}

String hutatsuPluginCapabilityGateMessage(
  HutatsuPluginCapabilityGateDecision decision,
) {
  return switch (decision) {
    HutatsuPluginCapabilityGateDecision.allowed =>
      'Hook plugin boleh dijalankan.',
    HutatsuPluginCapabilityGateDecision.identityNotLoaded =>
      'Profil belum termuat, hook plugin ditahan.',
    HutatsuPluginCapabilityGateDecision.kidsProfile =>
      'Hook plugin tidak tersedia untuk profil Anak.',
    HutatsuPluginCapabilityGateDecision.incognito =>
      'Hook plugin tidak bisa dijalankan dalam mode '
          'samaran.',
    HutatsuPluginCapabilityGateDecision
          .notEnabledForProfile =>
      'Plugin belum diaktifkan untuk profil ini, hook '
          'ditahan.',
    HutatsuPluginCapabilityGateDecision.manifestInvalid =>
      'Manifest plugin tidak sah, hook ditahan.',
    HutatsuPluginCapabilityGateDecision.appVersionTooOld =>
      'Plugin butuh versi aplikasi yang lebih baru, '
          'hook ditahan.',
    HutatsuPluginCapabilityGateDecision.nonHttpsUrl =>
      'URL sumber plugin wajib HTTPS absolut tanpa '
          'user-info, hook ditahan.',
    HutatsuPluginCapabilityGateDecision.privateHost =>
      'Domain plugin menunjuk alamat privat, hook '
          'ditahan.',
    HutatsuPluginCapabilityGateDecision.blacklistedHost =>
      'Domain plugin ini diblokir, hook ditahan.',
    HutatsuPluginCapabilityGateDecision.nonCanonicalUrl =>
      'URL sumber plugin wajib bentuk kanonik persis, '
          'hook ditahan.',
    HutatsuPluginCapabilityGateDecision
          .nsfwNeedsAdultToggle =>
      'Plugin khusus dewasa: aktifkan toggle 18+ pada '
          'profil dewasa dulu.',
    HutatsuPluginCapabilityGateDecision
          .adultContentNeedsToggle =>
      'Konten dewasa: aktifkan toggle 18+ pada profil '
          'dewasa dulu.',
    HutatsuPluginCapabilityGateDecision.hookKindMismatch =>
      'Hook tidak cocok dengan jenis plugin, ditahan.',
    HutatsuPluginCapabilityGateDecision.hookNotInManifest =>
      'Hook tidak dinyatakan manifest plugin, ditahan.',
    HutatsuPluginCapabilityGateDecision
          .companionNotInManifest =>
      'Kemampuan pendamping operasi tidak dinyatakan '
          'manifest plugin, ditahan.',
    HutatsuPluginCapabilityGateDecision.entryPinMissing =>
      'Pin hash entry plugin belum lengkap, hook '
          'ditahan.',
    HutatsuPluginCapabilityGateDecision.entryPinMalformed =>
      'Pin hash entry plugin rusak, hook ditahan.',
    HutatsuPluginCapabilityGateDecision.entryPinMismatch =>
      'Hash entry plugin tidak cocok dengan pin, hook '
          'ditahan.',
    HutatsuPluginCapabilityGateDecision.hookNotInEntry =>
      'Hook tidak dinyatakan entry plugin terverifikasi, '
          'ditahan.',
    HutatsuPluginCapabilityGateDecision.companionNotInEntry =>
      'Kemampuan pendamping tidak dinyatakan entry '
          'plugin terverifikasi, ditahan.',
    HutatsuPluginCapabilityGateDecision
          .consentBindingMissing =>
      'Persetujuan hook belum terikat ke manifest '
          'persis, ditahan.',
    HutatsuPluginCapabilityGateDecision
          .consentBindingMismatch =>
      'Persetujuan hook untuk manifest lain, ditahan.',
    HutatsuPluginCapabilityGateDecision
          .sensitiveNotApproved =>
      'Kemampuan sensitif hook belum disetujui satu '
          'per satu, ditahan.',
    HutatsuPluginCapabilityGateDecision.emptyHookRequest =>
      'Tidak ada hook yang diminta, tidak ada yang '
          'dijalankan.',
  };
}
