/// Ekstensi Terkelola — wiring katalog adapter ke katalog
/// gabungan (hub).
///
/// Parser katalog ketat per ekosistem (Mangayomi/LNReader
/// dan Shosetsu di branch ini; Aniyomi/Mihon dan
/// CloudStream PASS di plum branch `parallel/box6` mesin
/// lain dan belum ter-merge ke branch ini) sebelumnya
/// berdiri sendiri: tidak ada satu pintu fetch katalog,
/// tidak ada katalog gabungan resmi+komunitas, dan tidak
/// ada aturan tampil bersama. Lapisan ini menyambungkan
/// parser yang ada ke satu hub deklaratif:
///
/// * Fetch katalog hanya lewat fetcher terinjeksi, satu
///   percobaan tanpa retry otomatis, dengan cap byte,
///   timeout total, allowlist host index, dan blacklist
///   animeindo.cloud + myanimeku.com yang ditolak SEBELUM
///   fetcher dipanggil (tidak pernah di-retry).
/// * Entri resmi Hutatsu otomatis + terverifikasi; entri
///   komunitas selalu belum terverifikasi dan tidak
///   pernah otomatis (keputusan owner 18 Des 2026).
/// * NSFW fail-closed: entri dewasa (termasuk flag tidak
///   dinyatakan, yang parser sudah baca sebagai dewasa)
///   hanya tampil dengan toggle 18+ di luar profil
///   Kids/incognito.
///
/// Lapisan ini tidak mengunduh, memasang, atau menjalankan
/// kode/konten pihak ketiga: yang diambil hanya berkas
/// index katalog, dan isinya hanya dicatat sebagai entri
/// deklaratif. Pemasangan tetap wilayah install manager,
/// tampilan TV wilayah UI katalog, eksekusi tetap di
/// belakang gerbang sandbox/DEX Tahap 4.
library;

import 'dart:async';

import '../hutatsu_ext/hutatsu_ext_catalog.dart';
import '../hutatsu_plugin/hutatsu_plugin_url.dart';
import 'mangayomi_lnreader_community_catalog.dart';
import 'shosetsu_catalog.dart';

/// Ekosistem yang dikenal hub. [aniyomi] dan [cloudstream]
/// parsernya belum ada di branch ini (PASS di plum, belum
/// merge): fetch untuk keduanya ditolak jujur sebagai
/// [AdapterHubReject.unsupportedEcosystem] sampai parser
/// ter-merge, bukan diam-diam memakai parser longgar lama.
enum AdapterHubEcosystem {
  official,
  mangayomi,
  lnreader,
  shosetsu,
  aniyomi,
  cloudstream,
}

enum AdapterHubReject {
  blacklisted,
  hostNotAllowed,
  urlInvalid,
  tooLarge,
  timedOut,
  httpStatus,
  rateLimited,
  redirectNotAllowed,
  unsupportedEcosystem,
  duplicateIdentity,
  trustClaimInvalid,
  tooManyRepositories,
}

class AdapterHubException implements Exception {
  const AdapterHubException(
    this.reject, {
    this.statusCode,
    this.retryAfter,
  });

  final AdapterHubReject reject;

  /// Kode HTTP bila penolakan berasal dari respons fetch.
  final int? statusCode;

  /// Jeda yang diminta server pada 429, bila dinyatakan.
  /// Hub tidak pernah retry sendiri; pemanggil yang
  /// menjadwalkan ulang sesudah jeda ini.
  final Duration? retryAfter;

  @override
  String toString() =>
      'AdapterHubException($reject, statusCode: $statusCode)';
}

/// Respons mentah satu fetch index katalog. [finalUrl]
/// adalah URL sesudah redirect yang diikuti fetcher, bila
/// ada; hub memvalidasinya ulang terhadap blacklist +
/// allowlist, jadi redirect tidak bisa menyelundup keluar.
class AdapterCatalogFetchResponse {
  const AdapterCatalogFetchResponse({
    required this.statusCode,
    required this.bytes,
    this.finalUrl,
    this.retryAfter,
  });

  final int statusCode;
  final List<int> bytes;
  final String? finalUrl;
  final Duration? retryAfter;
}

/// Fetcher index katalog terinjeksi. Implementasi nyata
/// wajib membaca stream berbatas (mis. `readStreamBounded`
/// dengan CancelToken) memakai [timeout] dan [maxBytes]
/// yang diberikan hub; hub tetap menegakkan keduanya dari
/// luar, jadi fetcher yang lalai tidak meloloskan katalog
/// raksasa atau menggantung selamanya. Satu panggilan =
/// satu percobaan; retry bukan urusan fetcher.
typedef AdapterCatalogFetcher =
    Future<AdapterCatalogFetchResponse> Function(
      Uri url, {
      required Duration timeout,
      required int maxBytes,
    });

/// Host index katalog yang diizinkan di-fetch hub, dari
/// daftar repo owner (`EXTENSION-REPOSITORIES.md`).
/// Di luar daftar ini fetch ditolak fail-closed walau
/// URL-nya HTTPS bersih: repo komunitas baru masuk lewat
/// penambahan allowlist yang disengaja, bukan otomatis.
const Set<String> adapterHubAllowedIndexHosts = <String>{
  'raw.githubusercontent.com',
  'cdn.jsdelivr.net',
  'codeberg.org',
  'gitlab.com',
  'git.disroot.org',
  'repo.shosetsu.app',
  'exten.pages.dev',
  'kotatsu-83g.pages.dev',
};

/// Akhiran host index yang diizinkan (subdomain persis
/// satu label di bawahnya tetap harus lolos klasifikasi
/// URL kanonik; akhiran ini hanya untuk hosting statis
/// repo yang memang per-pengguna).
const Set<String> adapterHubAllowedIndexHostSuffixes = <String>{
  '.github.io',
};

bool adapterHubHostAllowed(String host) {
  final normalized = host.toLowerCase();
  if (adapterHubAllowedIndexHosts.contains(normalized)) {
    return true;
  }
  for (final suffix in adapterHubAllowedIndexHostSuffixes) {
    if (normalized.endsWith(suffix) &&
        normalized.length > suffix.length) {
      return true;
    }
  }
  return false;
}

/// Satu entri katalog gabungan. [verified] dan
/// [automatic] hanya true untuk entri resmi Hutatsu;
/// entri komunitas selalu berlabel belum terverifikasi
/// dan tidak pernah terpasang otomatis.
class AdapterHubEntry {
  const AdapterHubEntry({
    required this.ecosystem,
    required this.identity,
    required this.name,
    required this.lang,
    required this.version,
    required this.repositoryUrl,
    required this.nsfw,
    required this.nsfwDeclared,
    required this.verified,
    required this.automatic,
  });

  final AdapterHubEcosystem ecosystem;

  /// Identitas stabil berawalan ekosistem, unik di hub:
  /// `official:<id>`, identitas parser komunitas apa
  /// adanya (`mg:...`/`lnr:...`), dan Shosetsu
  /// `sho:<repo>:<id>` karena id Shosetsu hanya unik di
  /// dalam repo-nya.
  final String identity;
  final String name;
  final String lang;
  final String version;

  /// URL index repo asal entri (resmi: URL dasar situs).
  final String repositoryUrl;

  /// Fail-closed: true kecuali katalog menyatakan
  /// eksplisit bukan dewasa.
  final bool nsfw;
  final bool nsfwDeclared;
  final bool verified;
  final bool automatic;

  bool get unverifiedLabelRequired => !verified;
}

/// Hasil satu fetch+parse katalog adapter: entri gabungan
/// siap hub plus hitungan entri rusak yang dibuang parser
/// (dinyatakan jujur, bukan diklaim utuh).
class AdapterHubCatalog {
  AdapterHubCatalog({
    required this.ecosystem,
    required this.repositoryUrl,
    required List<AdapterHubEntry> entries,
    required this.droppedCount,
  }) : entries = List.unmodifiable(entries);

  final AdapterHubEcosystem ecosystem;
  final String repositoryUrl;
  final List<AdapterHubEntry> entries;
  final int droppedCount;
}

/// Katalog gabungan resmi + komunitas. Identitas ganda
/// antar katalog menolak SELURUH gabungan: dua repo yang
/// mengklaim identitas sama tidak boleh diam-diam
/// menimpa satu sama lain.
class AdapterCatalogHub {
  AdapterCatalogHub({
    required List<AdapterHubEntry> entries,
    required this.droppedCount,
    required this.repositoryCount,
  }) : entries = List.unmodifiable(entries);

  final List<AdapterHubEntry> entries;
  final int droppedCount;
  final int repositoryCount;

  List<AdapterHubEntry> get officialEntries => entries
      .where((e) => e.ecosystem == AdapterHubEcosystem.official)
      .toList(growable: false);

  List<AdapterHubEntry> get communityEntries => entries
      .where((e) => e.ecosystem != AdapterHubEcosystem.official)
      .toList(growable: false);

  /// Entri yang boleh tampil untuk konteks profil ini.
  /// Dewasa hanya dengan toggle 18+ DAN bukan Kids DAN
  /// bukan incognito; selain itu disembunyikan seluruhnya
  /// (fail-closed, termasuk flag tidak dinyatakan).
  List<AdapterHubEntry> visibleEntries({
    required bool adultToggle18,
    required bool isKids,
    required bool isIncognito,
  }) {
    final adultVisible = adultToggle18 && !isKids && !isIncognito;
    return entries
        .where((e) => adultVisible || !e.nsfw)
        .toList(growable: false);
  }
}

const int _maxCatalogBytes = 16 * 1024 * 1024;
const int _maxRepositories = 64;
const Duration _defaultFetchTimeout = Duration(seconds: 30);

/// Entri resmi Hutatsu sebagai entri hub: otomatis +
/// terverifikasi, NSFW eksplisit per entri katalog resmi
/// (tidak ada default diam-diam).
List<AdapterHubEntry> officialHubEntries(
  List<HutatsuExtCatalogEntry> catalog,
) {
  return catalog
      .map(
        (e) => AdapterHubEntry(
          ecosystem: AdapterHubEcosystem.official,
          identity: 'official:${e.id}',
          name: e.name,
          lang: e.language,
          version: '',
          repositoryUrl: e.primaryBaseUrl.toString(),
          nsfw: e.nsfw,
          nsfwDeclared: true,
          verified: true,
          automatic: true,
        ),
      )
      .toList(growable: false);
}

List<AdapterHubEntry> _communityHubEntries(CommunityCatalog catalog) {
  final ecosystem = switch (catalog.ecosystem) {
    CommunityCatalogEcosystem.mangayomi =>
      AdapterHubEcosystem.mangayomi,
    CommunityCatalogEcosystem.lnreader => AdapterHubEcosystem.lnreader,
  };
  return catalog.entries
      .map(
        (e) => AdapterHubEntry(
          ecosystem: ecosystem,
          identity: e.identity,
          name: e.name,
          lang: e.lang,
          version: e.version,
          repositoryUrl: catalog.repositoryUrl,
          nsfw: e.nsfw,
          nsfwDeclared: e.nsfwDeclared,
          verified: false,
          automatic: false,
        ),
      )
      .toList(growable: false);
}

List<AdapterHubEntry> _shosetsuHubEntries(ShosetsuCatalog catalog) {
  return catalog.entries
      .map(
        (e) => AdapterHubEntry(
          ecosystem: AdapterHubEcosystem.shosetsu,
          identity: 'sho:${catalog.repositoryUrl}#${e.id}',
          name: e.name,
          lang: e.lang,
          version: e.version,
          repositoryUrl: catalog.repositoryUrl,
          nsfw: e.nsfw,
          nsfwDeclared: e.nsfwDeclared,
          verified: false,
          automatic: false,
        ),
      )
      .toList(growable: false);
}

/// Validasi URL index sebelum fetch: klasifikasi kanonik
/// plugin (HTTPS bersih, bukan privat, bukan blacklist
/// termasuk varian ternormalisasi) lalu allowlist host.
/// Blacklist dibedakan labelnya dan tidak pernah sampai
/// ke fetcher, jadi tidak ada retry ke host blacklist.
String _validatedIndexUrl(String rawUrl) {
  final classification = hutatsuPluginClassifyUrl(
    rawUrl,
    role: HutatsuPluginUrlRole.homepage,
  );
  switch (classification) {
    case HutatsuPluginUrlClass.blacklistedHost:
      throw const AdapterHubException(AdapterHubReject.blacklisted);
    case HutatsuPluginUrlClass.ok:
      break;
    case HutatsuPluginUrlClass.nonHttpsOrUserinfo:
    case HutatsuPluginUrlClass.privateOrInvalidHost:
      throw const AdapterHubException(AdapterHubReject.urlInvalid);
  }
  final canonical = hutatsuPluginCanonicalHttpsUrl(
    rawUrl,
    role: HutatsuPluginUrlRole.homepage,
  );
  if (canonical == null) {
    throw const AdapterHubException(AdapterHubReject.urlInvalid);
  }
  if (!adapterHubHostAllowed(Uri.parse(canonical).host)) {
    throw const AdapterHubException(
      AdapterHubReject.hostNotAllowed,
    );
  }
  return canonical;
}

/// Fetch satu index katalog adapter + parse ketat menjadi
/// entri hub. Satu percobaan, tanpa retry: 429 menjadi
/// [AdapterHubReject.rateLimited] beserta jeda server,
/// status lain bukan 200 menjadi
/// [AdapterHubReject.httpStatus], byte melebihi cap
/// [AdapterHubReject.tooLarge], melewati [timeout]
/// [AdapterHubReject.timedOut], dan redirect keluar
/// allowlist/blacklist [AdapterHubReject.redirectNotAllowed]
/// / [AdapterHubReject.blacklisted]. Galat parser ketat
/// diteruskan apa adanya (katalog rusak tidak ditelan).
Future<AdapterHubCatalog> fetchAdapterCatalog({
  required AdapterHubEcosystem ecosystem,
  required String repositoryUrl,
  required AdapterCatalogFetcher fetcher,
  Duration timeout = _defaultFetchTimeout,
  int maxBytes = _maxCatalogBytes,
}) async {
  if (ecosystem == AdapterHubEcosystem.official ||
      ecosystem == AdapterHubEcosystem.aniyomi ||
      ecosystem == AdapterHubEcosystem.cloudstream) {
    throw const AdapterHubException(
      AdapterHubReject.unsupportedEcosystem,
    );
  }
  if (timeout <= Duration.zero || maxBytes <= 0) {
    throw const AdapterHubException(AdapterHubReject.urlInvalid);
  }
  final cap = maxBytes > _maxCatalogBytes ? _maxCatalogBytes : maxBytes;
  final canonical = _validatedIndexUrl(repositoryUrl);
  final AdapterCatalogFetchResponse response;
  try {
    response = await fetcher(
      Uri.parse(canonical),
      timeout: timeout,
      maxBytes: cap,
    ).timeout(timeout);
  } on TimeoutException {
    throw const AdapterHubException(AdapterHubReject.timedOut);
  }
  if (response.statusCode == 429) {
    throw AdapterHubException(
      AdapterHubReject.rateLimited,
      statusCode: 429,
      retryAfter: response.retryAfter,
    );
  }
  if (response.statusCode != 200) {
    throw AdapterHubException(
      AdapterHubReject.httpStatus,
      statusCode: response.statusCode,
    );
  }
  final finalUrl = response.finalUrl;
  if (finalUrl != null && finalUrl != canonical) {
    try {
      _validatedIndexUrl(finalUrl);
    } on AdapterHubException catch (e) {
      if (e.reject == AdapterHubReject.blacklisted) rethrow;
      throw const AdapterHubException(
        AdapterHubReject.redirectNotAllowed,
      );
    }
  }
  if (response.bytes.length > cap) {
    throw const AdapterHubException(AdapterHubReject.tooLarge);
  }
  switch (ecosystem) {
    case AdapterHubEcosystem.mangayomi:
      final catalog = parseMangayomiCatalog(
        response.bytes,
        repositoryUrl: canonical,
      );
      return AdapterHubCatalog(
        ecosystem: ecosystem,
        repositoryUrl: catalog.repositoryUrl,
        entries: _communityHubEntries(catalog),
        droppedCount: catalog.droppedCount,
      );
    case AdapterHubEcosystem.lnreader:
      final catalog = parseLnReaderCatalog(
        response.bytes,
        repositoryUrl: canonical,
      );
      return AdapterHubCatalog(
        ecosystem: ecosystem,
        repositoryUrl: catalog.repositoryUrl,
        entries: _communityHubEntries(catalog),
        droppedCount: catalog.droppedCount,
      );
    case AdapterHubEcosystem.shosetsu:
      // Index Shosetsu adalah `<repo>/index.json`, parser
      // menerima URL dasar direktori repo-nya.
      if (!canonical.endsWith('/index.json')) {
        throw const AdapterHubException(
          AdapterHubReject.urlInvalid,
        );
      }
      final catalog = parseShosetsuCatalog(
        response.bytes,
        repositoryUrl: canonical.substring(
          0,
          canonical.length - 'index.json'.length,
        ),
      );
      return AdapterHubCatalog(
        ecosystem: ecosystem,
        repositoryUrl: catalog.repositoryUrl,
        entries: _shosetsuHubEntries(catalog),
        droppedCount: catalog.droppedCount,
      );
    case AdapterHubEcosystem.official:
    case AdapterHubEcosystem.aniyomi:
    case AdapterHubEcosystem.cloudstream:
      throw const AdapterHubException(
        AdapterHubReject.unsupportedEcosystem,
      );
  }
}

/// Gabungkan katalog resmi + hasil fetch adapter menjadi
/// satu hub. Urutan stabil: resmi dulu, lalu komunitas
/// sesuai urutan katalog masuk. Identitas ganda menolak
/// seluruh gabungan.
AdapterCatalogHub mergeAdapterCatalogHub({
  required List<AdapterHubEntry> official,
  required List<AdapterHubCatalog> community,
}) {
  if (community.length > _maxRepositories) {
    throw const AdapterHubException(
      AdapterHubReject.tooManyRepositories,
    );
  }
  final seen = <String>{};
  final entries = <AdapterHubEntry>[];
  var dropped = 0;
  for (final entry in official) {
    if (entry.ecosystem != AdapterHubEcosystem.official ||
        !entry.verified ||
        !entry.automatic) {
      throw const AdapterHubException(
        AdapterHubReject.trustClaimInvalid,
      );
    }
    if (!seen.add(entry.identity)) {
      throw const AdapterHubException(
        AdapterHubReject.duplicateIdentity,
      );
    }
    entries.add(entry);
  }
  for (final catalog in community) {
    dropped += catalog.droppedCount;
    for (final entry in catalog.entries) {
      // Entri komunitas yang mengklaim terverifikasi/
      // otomatis tidak pernah masuk hub, dari mana pun
      // katalog itu dibangun.
      if (entry.ecosystem == AdapterHubEcosystem.official ||
          entry.verified ||
          entry.automatic) {
        throw const AdapterHubException(
          AdapterHubReject.trustClaimInvalid,
        );
      }
      if (!seen.add(entry.identity)) {
        throw const AdapterHubException(
          AdapterHubReject.duplicateIdentity,
        );
      }
      entries.add(entry);
    }
  }
  return AdapterCatalogHub(
    entries: entries,
    droppedCount: dropped,
    repositoryCount: community.length,
  );
}
