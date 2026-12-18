/// Planner katalog ekstensi: profil deklaratif
/// terverifikasi + verifikasi resmi milik host menjadi
/// rencana sumber katalog immutable, penolakan
/// fail-closed, atau kosong jujur bila tidak ada sumber
/// yang lolos.
///
/// Aturan kepercayaan inti P13: resmi per-situs target
/// aplikasi terkelola otomatis, komunitas tidak
/// otomatis. Plugin hanya MENGAJUKAN klaim
/// `officialManaged` di entry; sumber hanya
/// diperlakukan resmi (terverifikasi, terkelola
/// otomatis, auto-update sesuai deklarasi) bila host
/// menyerahkan id sumber itu di
/// [hostVerifiedOfficialSourceIds] dari index resmi
/// terkelola milik aplikasi. Klaim resmi tanpa
/// verifikasi host dibuang dengan alasan eksplisit,
/// tidak pernah diturunkan diam-diam menjadi komunitas
/// dan tidak pernah tampil berlabel resmi. Sumber
/// komunitas yang lolos selalu manual (pengguna
/// unduh/pasang sendiri dari aplikasi), berlabel belum
/// terverifikasi, dan auto-update-nya dipaksa mati apa
/// pun isi profil yang sampai ke planner.
///
/// Plugin tidak mengambil index dan tidak menyerahkan
/// kredensial: rencana adalah deskriptor sumber untuk
/// jalur fetch tepercaya host. Kids/incognito/
/// identitas belum termuat ditolak sebelum sumber
/// disentuh, dan sumber NSFW disaring bila toggle 18+
/// mati sebelum alasan buang lain dihitung, supaya
/// keberadaan katalog dewasa tidak bocor lewat
/// hitungan.
library;

import '../hutatsu_plugin_execution.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_extension_catalog.dart';

/// Batas jumlah id resmi terverifikasi yang host boleh
/// serahkan; lebih dari ini keadaan host dianggap
/// rusak dan planner menolak, bukan memproses daftar
/// tak terbatas.
const int hutatsuPluginExtCatalogMaxHostVerifiedIds = 256;

/// Batas host untuk katalog ekstensi. Nilai di luar
/// rentang profil dianggap keadaan host rusak dan
/// planner menolak, bukan menebak batas aman sendiri.
class HutatsuPluginExtCatalogHostCaps {
  const HutatsuPluginExtCatalogHostCaps({
    this.allowCommunitySources = true,
    this.maxSources,
  });

  /// Host mematikan sumber komunitas seluruhnya
  /// (mis. kebijakan distribusi); profil tidak bisa
  /// menyalakannya kembali.
  final bool allowCommunitySources;

  /// Jumlah sumber maksimum dalam satu rencana;
  /// sumber lolos selebihnya dibuang terhitung, bukan
  /// dipotong diam-diam. Null berarti batas profil.
  final int? maxSources;
}

/// Ikatan verifikasi resmi milik host: plugin, id
/// sumber, dan URL index kanonik wajib sama persis
/// dengan deklarasi entry. Id sumber saja tidak cukup:
/// plugin lain yang meniru id resmi tetapi menunjuk
/// URL index sendiri tidak pernah lolos sebagai resmi.
class HutatsuPluginExtCatalogOfficialBinding {
  const HutatsuPluginExtCatalogOfficialBinding({
    required this.pluginId,
    required this.sourceId,
    required this.indexUrl,
  });

  final String pluginId;
  final String sourceId;
  final String indexUrl;

  @override
  bool operator ==(Object other) =>
      other is HutatsuPluginExtCatalogOfficialBinding &&
      other.pluginId == pluginId &&
      other.sourceId == sourceId &&
      other.indexUrl == indexUrl;

  @override
  int get hashCode => Object.hash(pluginId, sourceId, indexUrl);
}

enum HutatsuPluginExtCatalogDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  notExtensionPlugin,
  capabilityNotApproved,
  pluginNsfwBlocked,
  noCatalogProfile,
  invalidRequest,

  /// Tidak ada sumber yang lolos saringan: katalog
  /// kosong jujur. Ini bukan penolakan keamanan; host
  /// menampilkan keadaan kosong, bukan sumber karangan.
  noSources,
}

/// Alasan sumber dibuang; hanya hitungan yang disimpan,
/// URL/label tidak pernah masuk diagnostik.
enum HutatsuPluginExtCatalogDrop {
  nsfwFiltered,
  unverifiedOfficialClaim,
  communityDisabledByHost,
  categoryNotDeclared,
  overHostSourceCap,
}

/// Label kepercayaan efektif sumber dalam rencana,
/// untuk permukaan tampil host. Komunitas selalu
/// [unverifiedCommunity]; resmi hanya lahir dari
/// verifikasi host.
enum HutatsuPluginExtCatalogTrustLabel {
  officialManaged,
  unverifiedCommunity,
}

/// Satu sumber katalog dalam rencana tervalidasi;
/// immutable. Bendera efektif di sini adalah keputusan
/// planner, bukan klaim plugin.
class HutatsuPluginExtCatalogPlanSource {
  HutatsuPluginExtCatalogPlanSource({
    required this.id,
    required this.siteId,
    required this.label,
    required this.indexUrl,
    required Set<HutatsuPluginExtCatalogCategory> categories,
    required List<String> languages,
    required this.trustLabel,
    required this.nsfw,
    required this.autoManaged,
    required this.autoUpdate,
    required this.manualInstallOnly,
    this.refreshIntervalHours,
  })  : categories = Set.unmodifiable(categories),
        languages = List.unmodifiable(languages);

  final String id;
  final String siteId;
  final String label;
  final String indexUrl;
  final Set<HutatsuPluginExtCatalogCategory> categories;
  final List<String> languages;
  final HutatsuPluginExtCatalogTrustLabel trustLabel;

  /// True hanya bila toggle 18+ menyala saat rencana
  /// dibuat; host tetap wajib gerbang tampilnya sendiri
  /// bila profil berubah sesudah rencana dibuat.
  final bool nsfw;

  /// Terkelola otomatis oleh host (unduh/pasang/update
  /// latar). Hanya true untuk resmi terverifikasi host.
  final bool autoManaged;

  /// Auto-update efektif; selalu false untuk komunitas.
  final bool autoUpdate;

  /// Pengguna wajib unduh/pasang sendiri dari aplikasi.
  /// Selalu true untuk komunitas, false untuk resmi
  /// terkelola.
  final bool manualInstallOnly;

  /// Interval refresh otomatis efektif; hanya resmi
  /// terverifikasi yang boleh membawanya.
  final int? refreshIntervalHours;

  bool get isVerifiedOfficial =>
      trustLabel ==
      HutatsuPluginExtCatalogTrustLabel.officialManaged;
}

/// Rencana katalog ekstensi tervalidasi; immutable.
class HutatsuPluginExtCatalogPlan {
  HutatsuPluginExtCatalogPlan({
    required this.pluginId,
    required List<HutatsuPluginExtCatalogPlanSource> sources,
    required Map<HutatsuPluginExtCatalogDrop, int> dropped,
  })  : sources = List.unmodifiable(sources),
        dropped = Map.unmodifiable(dropped);

  final String pluginId;

  /// Sumber lolos, urutan deklarasi profil
  /// (deterministik, bukan urutan klaim kepercayaan).
  final List<HutatsuPluginExtCatalogPlanSource> sources;

  /// Hitungan sumber dibuang per alasan, tanpa URL.
  final Map<HutatsuPluginExtCatalogDrop, int> dropped;

  int get officialCount =>
      sources.where((source) => source.isVerifiedOfficial).length;

  int get communityCount => sources.length - officialCount;

  /// Ringkasan aman log: tanpa URL/label apa pun.
  String get logSummary =>
      'extCatalogPlan plugin=$pluginId '
      'official=$officialCount community=$communityCount '
      'dropped=${dropped.values.fold<int>(0, (a, b) => a + b)}';
}

class HutatsuPluginExtCatalogResult {
  const HutatsuPluginExtCatalogResult(
    this.decision, {
    this.plan,
    this.dropped = const {},
  });

  final HutatsuPluginExtCatalogDecision decision;
  final HutatsuPluginExtCatalogPlan? plan;

  /// Hitungan sumber dibuang per alasan (juga saat
  /// noSources), tanpa URL sumber.
  final Map<HutatsuPluginExtCatalogDrop, int> dropped;

  bool get isAllowed =>
      decision == HutatsuPluginExtCatalogDecision.allowed &&
      plan != null;

  /// True bila katalog kosong jujur sesudah saringan.
  bool get isEmpty =>
      decision == HutatsuPluginExtCatalogDecision.noSources;

  String get message => switch (decision) {
        HutatsuPluginExtCatalogDecision.allowed =>
          'Rencana katalog ekstensi tervalidasi dan boleh '
              'dipakai host.',
        HutatsuPluginExtCatalogDecision.identityNotLoaded =>
          'Identitas profil belum termuat, katalog ekstensi '
              'ditahan.',
        HutatsuPluginExtCatalogDecision.kidsProfile =>
          'Profil Kids tidak boleh memakai plugin katalog '
              'ekstensi.',
        HutatsuPluginExtCatalogDecision.incognito =>
          'Mode incognito tidak boleh memakai plugin katalog '
              'ekstensi.',
        HutatsuPluginExtCatalogDecision.notExtensionPlugin =>
          'Plugin ini bukan plugin ekstensi, katalog ditahan.',
        HutatsuPluginExtCatalogDecision.capabilityNotApproved =>
          'Kemampuan katalog belum disetujui eksplisit, '
              'katalog ditahan.',
        HutatsuPluginExtCatalogDecision.pluginNsfwBlocked =>
          'Plugin dewasa butuh toggle 18+, katalog ditahan.',
        HutatsuPluginExtCatalogDecision.noCatalogProfile =>
          'Plugin tidak menyatakan profil katalog ekstensi, '
              'katalog ditahan.',
        HutatsuPluginExtCatalogDecision.invalidRequest =>
          'Permintaan katalog ekstensi host tidak sah, '
              'ditahan.',
        HutatsuPluginExtCatalogDecision.noSources =>
          'Tidak ada sumber katalog yang lolos saringan; '
              'katalog kosong, bukan sumber karangan.',
      };
}

bool _capsValid(HutatsuPluginExtCatalogHostCaps caps) {
  return caps.maxSources == null ||
      (caps.maxSources! >= 1 &&
          caps.maxSources! <= hutatsuPluginExtCatalogMaxSources);
}

/// Rencanakan sumber katalog ekstensi. Urutan
/// fail-closed: konteks profil (identitas/Kids/
/// incognito) sebelum sumber disentuh, lalu
/// jenis+kemampuan+persetujuan eksplisit, NSFW plugin,
/// profil ada, permintaan sah, baru penyaringan sumber
/// (NSFW, klaim resmi tanpa verifikasi host, komunitas
/// dimatikan host, kategori, cap jumlah host).
/// [hostVerifiedOfficialSources] adalah satu-satunya
/// jalan sumber menjadi resmi: isinya milik index
/// resmi terkelola aplikasi, tidak pernah dari plugin,
/// dan terikat persis plugin+id sumber+URL index
/// supaya plugin lain tidak bisa meniru id sumber
/// resmi dengan URL index-nya sendiri.
HutatsuPluginExtCatalogResult hutatsuPluginPlanExtCatalog({
  required HutatsuPluginGateContext context,
  required HutatsuPluginDeclarativePlan plan,
  required Set<HutatsuPluginExtCatalogOfficialBinding>
      hostVerifiedOfficialSources,
  HutatsuPluginExtCatalogCategory? requestedCategory,
  HutatsuPluginExtCatalogHostCaps hostCaps =
      const HutatsuPluginExtCatalogHostCaps(),
}) {
  HutatsuPluginExtCatalogResult blocked(
    HutatsuPluginExtCatalogDecision decision,
  ) =>
      HutatsuPluginExtCatalogResult(decision);

  if (!context.identityLoaded) {
    return blocked(
      HutatsuPluginExtCatalogDecision.identityNotLoaded,
    );
  }
  if (context.isKids) {
    return blocked(HutatsuPluginExtCatalogDecision.kidsProfile);
  }
  if (context.isIncognito) {
    return blocked(HutatsuPluginExtCatalogDecision.incognito);
  }
  if (plan.kind != HutatsuPluginKind.extension) {
    return blocked(
      HutatsuPluginExtCatalogDecision.notExtensionPlugin,
    );
  }
  // catalogProvide bukan kemampuan sensitif fondasi,
  // tapi sumber katalog pihak ketiga masuk permukaan
  // pasang/unduh: planner tetap mewajibkan persetujuan
  // eksplisit tercatat, fail-closed (pola poster/rating).
  if (!plan.allowsHook(HutatsuPluginCapability.catalogProvide) ||
      !context.approvedCapabilities
          .contains(HutatsuPluginCapability.catalogProvide)) {
    return blocked(
      HutatsuPluginExtCatalogDecision.capabilityNotApproved,
    );
  }
  if (plan.nsfw && !context.adultToggle18) {
    return blocked(
      HutatsuPluginExtCatalogDecision.pluginNsfwBlocked,
    );
  }
  final profile = plan.extensionCatalogProfile;
  if (profile == null || profile.sources.isEmpty) {
    return blocked(
      HutatsuPluginExtCatalogDecision.noCatalogProfile,
    );
  }
  if (hostVerifiedOfficialSources.length >
          hutatsuPluginExtCatalogMaxHostVerifiedIds ||
      !_capsValid(hostCaps)) {
    return blocked(
      HutatsuPluginExtCatalogDecision.invalidRequest,
    );
  }

  final dropped = <HutatsuPluginExtCatalogDrop, int>{};
  void drop(HutatsuPluginExtCatalogDrop reason) =>
      dropped[reason] = (dropped[reason] ?? 0) + 1;

  final maxSources =
      hostCaps.maxSources ?? hutatsuPluginExtCatalogMaxSources;
  final accepted = <HutatsuPluginExtCatalogPlanSource>[];
  for (final source in profile.sources) {
    if (source.nsfw && !context.adultToggle18) {
      // Disaring paling dulu: keberadaan katalog dewasa
      // tidak bocor lewat alasan buang lain saat toggle
      // 18+ mati.
      drop(HutatsuPluginExtCatalogDrop.nsfwFiltered);
      continue;
    }
    final claimsOfficial = source.declaredTrust ==
        HutatsuPluginExtCatalogTrust.officialManaged;
    if (claimsOfficial &&
        !hostVerifiedOfficialSources.contains(
          HutatsuPluginExtCatalogOfficialBinding(
            pluginId: plan.pluginId,
            sourceId: source.id,
            indexUrl: source.indexUrl,
          ),
        )) {
      // Klaim resmi plugin tanpa verifikasi host dibuang
      // utuh: tidak tampil resmi, tidak turun diam-diam
      // menjadi komunitas.
      drop(HutatsuPluginExtCatalogDrop.unverifiedOfficialClaim);
      continue;
    }
    if (!claimsOfficial && !hostCaps.allowCommunitySources) {
      drop(HutatsuPluginExtCatalogDrop.communityDisabledByHost);
      continue;
    }
    if (requestedCategory != null &&
        !source.categories.contains(requestedCategory)) {
      drop(HutatsuPluginExtCatalogDrop.categoryNotDeclared);
      continue;
    }
    if (accepted.length >= maxSources) {
      drop(HutatsuPluginExtCatalogDrop.overHostSourceCap);
      continue;
    }
    accepted.add(
      HutatsuPluginExtCatalogPlanSource(
        id: source.id,
        siteId: source.siteId,
        label: source.label,
        indexUrl: source.indexUrl,
        categories: source.categories,
        languages: source.languages,
        trustLabel: claimsOfficial
            ? HutatsuPluginExtCatalogTrustLabel.officialManaged
            : HutatsuPluginExtCatalogTrustLabel
                .unverifiedCommunity,
        nsfw: source.nsfw,
        // Resmi terverifikasi host terkelola otomatis;
        // komunitas tidak pernah otomatis apa pun isi
        // profilnya.
        autoManaged: claimsOfficial,
        autoUpdate: claimsOfficial && source.autoUpdate,
        manualInstallOnly: !claimsOfficial,
        refreshIntervalHours:
            claimsOfficial ? source.refreshIntervalHours : null,
      ),
    );
  }

  if (accepted.isEmpty) {
    return HutatsuPluginExtCatalogResult(
      HutatsuPluginExtCatalogDecision.noSources,
      dropped: Map.unmodifiable(dropped),
    );
  }
  return HutatsuPluginExtCatalogResult(
    HutatsuPluginExtCatalogDecision.allowed,
    plan: HutatsuPluginExtCatalogPlan(
      pluginId: plan.pluginId,
      sources: accepted,
      dropped: dropped,
    ),
    dropped: Map.unmodifiable(dropped),
  );
}
