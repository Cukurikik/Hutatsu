/// Seam UI ekstensi per-situs Hutatsu: katalog klaster A (anime/
/// donghua) + klaster C (film/drakor) disatukan ke satu permukaan
/// install/enable/disable/status yang jujur.
///
/// Kejujuran cakupan: modul ini TIDAK mengunduh, menjalankan, atau
/// menampilkan konten ekstensi apa pun. Install hanya mencatat
/// artefak yang lolos gate klaster asal (hash terverifikasi dari
/// byte yang diserahkan fetcher terinjeksi); enable hanya flag
/// per-profil. Belum ada index/artefak resmi yang diterbitkan,
/// jadi fetcher bawaan menolak dengan pesan jujur — UI tidak
/// pernah mengklaim ekstensi terpasang/aktif dari ketiadaan.
///
/// Gate fail-closed di setiap transisi yang menaikkan keadaan
/// (install, enable): identitas belum termuat, profil Kids,
/// incognito, sumber belum terbukti (klaster A ditahan), dan
/// NSFW/belum-dinilai tanpa toggle 18+ profil dewasa semuanya
/// menolak SEBELUM fetcher dipanggil. Disable/uninstall adalah
/// arah aman dan selalu boleh, termasuk Kids/incognito.
library;

import 'dart:convert';

import '../hutatsu_ext/hutatsu_ext.dart';
import '../hutatsu_ext_a/hutatsu_ext_a.dart';

enum HutatsuSiteExtCluster { animeDonghua, filmDrakor, novel }

/// Penilaian konten satu situs katalog. [unassessed] BUKAN 18+:
/// situsnya belum dinilai, jadi gate fail-closed memperlakukannya
/// sama seperti [assessedNsfw] sampai penilaian nyata ada —
/// tetapi UI wajib membedakan keduanya, tidak melabeli situs
/// belum-dinilai sebagai konten dewasa.
enum HutatsuSiteExtRating { assessedClean, unassessed, assessedNsfw }

/// Satu situs dari katalog resmi, dinormalisasi untuk UI.
class HutatsuSiteExtDescriptor {
  const HutatsuSiteExtDescriptor({
    required this.id,
    required this.name,
    required this.cluster,
    required this.categoryLabel,
    required this.baseHosts,
    required this.languages,
    required this.rating,
    required this.held,
    required this.validationLabel,
  });

  final String id;
  final String name;
  final HutatsuSiteExtCluster cluster;

  /// 'Anime' / 'Donghua' / 'Film' / 'Drakor'.
  final String categoryLabel;

  /// Host baseURL katalog (tampilan saja, bukan untuk fetch).
  final List<String> baseHosts;
  final List<String> languages;

  /// Penilaian konten eksplisit per situs (lihat
  /// [HutatsuSiteExtRating]).
  final HutatsuSiteExtRating rating;

  /// True bila NSFW atau belum dinilai (klaster A semuanya
  /// belum dinilai): install/enable wajib toggle 18+ eksplisit.
  bool get needsAdultToggle => rating != HutatsuSiteExtRating.assessedClean;

  /// True bila gate klaster asal menahan aktivasi (sumber belum
  /// terbukti, klaster A: animesub/animeplay).
  final bool held;

  /// Status validasi jujur dari inspeksi, untuk ditampilkan apa
  /// adanya — bukan klaim ekstensi hidup.
  final String validationLabel;
}

/// Seluruh katalog per-situs: 20 entri klaster A + 8 klaster C
/// + situs novel bawaan terbukti (NovelBin).
List<HutatsuSiteExtDescriptor> hutatsuSiteExtCatalog() {
  return List<HutatsuSiteExtDescriptor>.unmodifiable(<HutatsuSiteExtDescriptor>[
    for (final site in hutatsuExtACatalog)
      HutatsuSiteExtDescriptor(
        id: site.id,
        name: site.name,
        cluster: HutatsuSiteExtCluster.animeDonghua,
        categoryLabel:
            site.category == HutatsuExtACategory.anime ? 'Anime' : 'Donghua',
        baseHosts: <String>[
          for (final url in site.baseUrls) Uri.parse(url).host,
        ],
        languages: site.languages,
        rating: switch (site.nsfw) {
          HutatsuExtANsfw.assessedClean =>
            HutatsuSiteExtRating.assessedClean,
          HutatsuExtANsfw.unassessed => HutatsuSiteExtRating.unassessed,
          HutatsuExtANsfw.assessedNsfw =>
            HutatsuSiteExtRating.assessedNsfw,
        },
        held: site.activationHeld,
        validationLabel: site.activationHeld
            ? 'Sumber belum terbukti — aktivasi ditahan'
            : 'Rantai GET terbukti saat inspeksi',
      ),
    for (final entry in hutatsuExtClusterCCatalog)
      HutatsuSiteExtDescriptor(
        id: entry.id,
        name: entry.name,
        cluster: HutatsuSiteExtCluster.filmDrakor,
        categoryLabel:
            entry.category == HutatsuExtCategory.film ? 'Film' : 'Drakor',
        baseHosts: <String>[for (final url in entry.baseUrls) url.host],
        languages: <String>[entry.language],
        rating: entry.nsfw
            ? HutatsuSiteExtRating.assessedNsfw
            : HutatsuSiteExtRating.assessedClean,
        held: false,
        validationLabel: switch (entry.validationStatus) {
          HutatsuExtValidationStatus.chainProvenSourceUnproven =>
            'Rantai GET terbukti, URL sumber belum terbukti',
          HutatsuExtValidationStatus.embedUrlProven =>
            'URL embed terlihat saat inspeksi',
          HutatsuExtValidationStatus.directHlsProven =>
            'HLS langsung terbukti saat inspeksi',
        },
      ),
    for (final site in hutatsuNovelSites)
      HutatsuSiteExtDescriptor(
        id: site.id,
        name: site.name,
        cluster: HutatsuSiteExtCluster.novel,
        categoryLabel: 'Novel',
        baseHosts: <String>[site.baseUrl.host],
        languages: <String>[site.language],
        // Katalog situs campuran dan belum dinilai per judul:
        // dinyatakan apa adanya. Tombol katalog bawaan tetap
        // tampil tanpa install (pola film RB2).
        rating: HutatsuSiteExtRating.unassessed,
        held: false,
        validationLabel:
            'Katalog/detail/chapter/teks terbukti ke situs asli',
      ),
  ]);
}

HutatsuSiteExtDescriptor? hutatsuSiteExtById(String id) {
  for (final descriptor in hutatsuSiteExtCatalog()) {
    if (descriptor.id == id) return descriptor;
  }
  return null;
}

/// Konteks profil saat seam dievaluasi. Pemanggil UI mengisinya
/// dari sumber nyata (ViewerProfileStore, IncognitoMode, toggle
/// nsfwSources); nilai tidak pernah ditebak di sini.
class HutatsuSiteExtContext {
  const HutatsuSiteExtContext({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.adultToggleEnabled,
    required this.profileKey,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;
  final bool adultToggleEnabled;

  /// Kunci akun+profil untuk enable per-profil; null bila
  /// identitas belum termuat (enable/install ditolak).
  final String? profileKey;
}

/// Paket artefak yang diserahkan fetcher: satu entri index utuh
/// + byte artefaknya. Seam memverifikasi hash dari byte ini
/// sendiri lewat gate klaster asal, bukan percaya verdict luar.
class HutatsuSiteExtPackage {
  const HutatsuSiteExtPackage({
    required this.version,
    required this.lang,
    required this.nsfw,
    required this.artifactUrl,
    required this.sha256,
    required this.bytes,
  });

  final String version;
  final String lang;
  final bool nsfw;
  final String artifactUrl;
  final String sha256;
  final List<int> bytes;
}

class HutatsuSiteExtFetchException implements Exception {
  const HutatsuSiteExtFetchException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Sumber paket ekstensi. Implementasi nyata (index resmi)
/// belum diterbitkan; test memakai fixture sendiri.
/// Implementasi nyata WAJIB membatasi byte selama membaca
/// (cap [hutatsuSiteExtMaxArtifactBytes]), bukan sesudahnya.
abstract interface class HutatsuSiteExtFetcher {
  Future<HutatsuSiteExtPackage> fetch(HutatsuSiteExtDescriptor descriptor);
}

/// Fetcher bawaan: jujur menolak, tidak mengarang index/artefak.
class UnavailableHutatsuSiteExtFetcher implements HutatsuSiteExtFetcher {
  const UnavailableHutatsuSiteExtFetcher();

  @override
  Future<HutatsuSiteExtPackage> fetch(
    HutatsuSiteExtDescriptor descriptor,
  ) async {
    throw const HutatsuSiteExtFetchException(
      'Index ekstensi resmi belum diterbitkan, jadi ekstensi '
      'per-situs belum bisa dipasang.',
    );
  }
}

/// Record terpasang: pin versi/hash/URL dari install yang lolos
/// gate + profil mana saja yang mengaktifkan. Byte artefak tidak
/// disimpan di sini dan tidak pernah dijalankan seam ini.
class HutatsuSiteExtRecord {
  const HutatsuSiteExtRecord({
    required this.id,
    required this.version,
    required this.lang,
    required this.nsfw,
    required this.artifactUrl,
    required this.sha256,
    required this.installedAtIso,
    required this.enabledProfileKeys,
  });

  final String id;
  final String version;
  final String lang;
  final bool nsfw;
  final String artifactUrl;
  final String sha256;
  final String installedAtIso;
  final Set<String> enabledProfileKeys;

  HutatsuSiteExtRecord copyWith({Set<String>? enabledProfileKeys}) {
    return HutatsuSiteExtRecord(
      id: id,
      version: version,
      lang: lang,
      nsfw: nsfw,
      artifactUrl: artifactUrl,
      sha256: sha256,
      installedAtIso: installedAtIso,
      enabledProfileKeys: enabledProfileKeys ?? this.enabledProfileKeys,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'version': version,
        'lang': lang,
        'nsfw': nsfw,
        'artifactUrl': artifactUrl,
        'sha256': sha256,
        'installedAtIso': installedAtIso,
        'enabledProfileKeys': enabledProfileKeys.toList()..sort(),
      };
}

/// Penyimpanan dokumen record (satu string JSON). Implementasi
/// Hive ada di hutatsu_site_ext_hive.dart; box-nya sengaja tidak
/// masuk allowlist settings backup (pin artefak + enable adalah
/// keadaan device-local, restore tidak boleh menghidupkannya).
abstract interface class HutatsuSiteExtStore {
  Future<String?> read();
  Future<void> write(String document);
}

enum HutatsuSiteExtStatus {
  notInstalled,
  held,
  installedDisabled,
  enabled,
  enabledButBlocked,
}

/// Hasil satu operasi seam: sukses atau penolakan berpesan jujur.
class HutatsuSiteExtResult {
  const HutatsuSiteExtResult.ok() : error = null;
  const HutatsuSiteExtResult.rejected(this.error);

  final String? error;
  bool get ok => error == null;
}

const int hutatsuSiteExtMaxArtifactBytes = 16 * 1024 * 1024;
const int _maxRecords = 64;
const int _maxProfileKeysPerRecord = 32;
const int _maxDocumentChars = 256 * 1024;

final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');
final RegExp _semverPattern = RegExp(
  r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)'
  r'(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$',
);

class HutatsuSiteExtManager {
  HutatsuSiteExtManager({
    required HutatsuSiteExtStore store,
    HutatsuSiteExtFetcher fetcher = const UnavailableHutatsuSiteExtFetcher(),
    DateTime Function()? now,
  })  : _store = store,
        _fetcher = fetcher,
        _now = now ?? DateTime.now;

  final HutatsuSiteExtStore _store;
  final HutatsuSiteExtFetcher _fetcher;
  final DateTime Function() _now;

  Map<String, HutatsuSiteExtRecord> _records =
      <String, HutatsuSiteExtRecord>{};
  bool _loaded = false;

  /// Record rusak yang dibuang saat muat (dihitung, tidak diam).
  int corruptRecordCount = 0;

  Future<void> _tail = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() body) {
    final run = _tail.then((_) => body());
    _tail = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  bool get isLoaded => _loaded;

  HutatsuSiteExtRecord? recordFor(String id) => _records[id];

  int get installedCount => _records.length;

  Future<void> load() => _serialized(() async {
        await _loadLocked();
      });

  /// False bila penyimpanan gagal dibaca: operasi yang
  /// menaikkan keadaan wajib menolak, bukan menimpa dokumen
  /// yang mungkin masih utuh dengan keadaan kosong.
  Future<bool> _loadLocked() async {
    if (_loaded) return true;
    String? raw;
    try {
      raw = await _store.read();
    } catch (_) {
      corruptRecordCount++;
      return false;
    }
    _loaded = true;
    if (raw == null || raw.isEmpty) return true;
    if (raw.length > _maxDocumentChars) {
      corruptRecordCount++;
      return true;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      corruptRecordCount++;
      return true;
    }
    if (decoded is! List) {
      corruptRecordCount++;
      return true;
    }
    if (decoded.length > _maxRecords) {
      corruptRecordCount++;
      return true;
    }
    final records = <String, HutatsuSiteExtRecord>{};
    for (final item in decoded) {
      final record = _parseRecord(item);
      if (record == null || records.containsKey(record.id)) {
        corruptRecordCount++;
        continue;
      }
      records[record.id] = record;
    }
    _records = records;
    return true;
  }

  HutatsuSiteExtRecord? _parseRecord(Object? item) {
    if (item is! Map) return null;
    final id = item['id'];
    final version = item['version'];
    final lang = item['lang'];
    final nsfw = item['nsfw'];
    final artifactUrl = item['artifactUrl'];
    final sha256 = item['sha256'];
    final installedAtIso = item['installedAtIso'];
    final keys = item['enabledProfileKeys'];
    if (id is! String ||
        version is! String ||
        lang is! String ||
        nsfw is! bool ||
        artifactUrl is! String ||
        sha256 is! String ||
        installedAtIso is! String ||
        keys is! List) {
      return null;
    }
    if (hutatsuSiteExtById(id) == null ||
        version.length > 64 ||
        !_semverPattern.hasMatch(version) ||
        lang.length > 16 ||
        artifactUrl.length > 2048 ||
        !_sha256Pattern.hasMatch(sha256) ||
        installedAtIso.length > 64 ||
        DateTime.tryParse(installedAtIso) == null ||
        keys.length > _maxProfileKeysPerRecord) {
      return null;
    }
    final profileKeys = <String>{};
    for (final key in keys) {
      if (key is! String || key.isEmpty || key.length > 256) return null;
      profileKeys.add(key);
    }
    return HutatsuSiteExtRecord(
      id: id,
      version: version,
      lang: lang,
      nsfw: nsfw,
      artifactUrl: artifactUrl,
      sha256: sha256,
      installedAtIso: installedAtIso,
      enabledProfileKeys: profileKeys,
    );
  }

  /// Persist dengan rollback: kegagalan tulis tidak boleh
  /// meninggalkan keadaan in-memory yang mengklaim sukses.
  Future<bool> _persistOrRollbackLocked(
    Map<String, HutatsuSiteExtRecord> before,
  ) async {
    try {
      await _persistLocked();
      return true;
    } catch (_) {
      _records = before;
      return false;
    }
  }

  Future<void> _persistLocked() async {
    final list = _records.values.toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    await _store.write(jsonEncode(<Map<String, Object?>>[
      for (final record in list) record.toJson(),
    ]));
  }

  /// Penolakan konteks yang sama untuk install/enable, atau null
  /// bila konteks boleh menaikkan keadaan. Urutan: identitas →
  /// Kids → incognito → ditahan → NSFW/belum-dinilai.
  String? _contextBlock(
    HutatsuSiteExtDescriptor descriptor,
    HutatsuSiteExtContext context, {
    bool recordNsfw = false,
  }) {
    if (!context.identityLoaded || context.profileKey == null) {
      return 'Profil belum termuat, ekstensi belum bisa dipasang '
          'atau diaktifkan.';
    }
    if (context.isKids) {
      return 'Ekstensi per-situs tidak tersedia untuk profil Anak.';
    }
    if (context.incognito) {
      return 'Ekstensi tidak bisa dipasang atau diaktifkan dalam '
          'mode samaran.';
    }
    if (descriptor.held) {
      return 'Sumber video ekstensi ini belum terbukti, aktivasi '
          'ditahan.';
    }
    if ((descriptor.needsAdultToggle || recordNsfw) &&
        !context.adultToggleEnabled) {
      return descriptor.rating == HutatsuSiteExtRating.unassessed &&
              !recordNsfw
          ? 'Situs ini belum dinilai kontennya (bukan berarti '
              '18+). Demi keamanan anak, aktifkan toggle 18+ di '
              'layar ini pada profil dewasa dulu.'
          : 'Konten khusus dewasa (18+): aktifkan toggle 18+ '
              'di layar ini pada profil dewasa dulu.';
    }
    return null;
  }

  HutatsuSiteExtStatus statusFor(
    HutatsuSiteExtDescriptor descriptor,
    HutatsuSiteExtContext context,
  ) {
    final record = _records[descriptor.id];
    if (record == null) {
      return descriptor.held
          ? HutatsuSiteExtStatus.held
          : HutatsuSiteExtStatus.notInstalled;
    }
    final key = context.profileKey;
    final enabled = key != null && record.enabledProfileKeys.contains(key);
    if (!enabled) return HutatsuSiteExtStatus.installedDisabled;
    // Pin rusak/blacklist (record diubah di luar seam) tidak
    // pernah terbaca aktif, meski kunci profil tercatat.
    if (!_pinIntegrityOk(record)) {
      return HutatsuSiteExtStatus.enabledButBlocked;
    }
    return _contextBlock(descriptor, context, recordNsfw: record.nsfw) ==
            null
        ? HutatsuSiteExtStatus.enabled
        : HutatsuSiteExtStatus.enabledButBlocked;
  }

  /// Aktif sungguhan untuk konteks ini: terpasang, diaktifkan
  /// profil ini, dan gate konteks lolos sekarang juga.
  bool isActiveFor(
    HutatsuSiteExtDescriptor descriptor,
    HutatsuSiteExtContext context,
  ) =>
      statusFor(descriptor, context) == HutatsuSiteExtStatus.enabled;

  Future<HutatsuSiteExtResult> install(
    HutatsuSiteExtDescriptor descriptor,
    HutatsuSiteExtContext context,
  ) {
    return _serialized(() async {
      if (!await _loadLocked()) {
        return const HutatsuSiteExtResult.rejected(
          'Penyimpanan ekstensi gagal dibaca, pemasangan ditahan.',
        );
      }
      final block = _contextBlock(descriptor, context);
      if (block != null) return HutatsuSiteExtResult.rejected(block);
      if (_records.length >= _maxRecords &&
          !_records.containsKey(descriptor.id)) {
        return const HutatsuSiteExtResult.rejected(
          'Batas ekstensi terpasang tercapai.',
        );
      }
      HutatsuSiteExtPackage package;
      try {
        package = await _fetcher.fetch(descriptor);
      } on HutatsuSiteExtFetchException catch (e) {
        return HutatsuSiteExtResult.rejected(e.message);
      } catch (_) {
        return const HutatsuSiteExtResult.rejected(
          'Gagal mengambil paket ekstensi, pemasangan ditahan.',
        );
      }
      if (package.bytes.isEmpty) {
        return const HutatsuSiteExtResult.rejected(
          'Artefak ekstensi kosong, pemasangan ditahan.',
        );
      }
      if (package.bytes.length > hutatsuSiteExtMaxArtifactBytes) {
        return const HutatsuSiteExtResult.rejected(
          'Artefak ekstensi melebihi batas ukuran, pemasangan '
          'ditahan.',
        );
      }
      if (package.version.length > 64 ||
          !_semverPattern.hasMatch(package.version) ||
          !descriptor.languages.contains(package.lang.split('-').first)) {
        return const HutatsuSiteExtResult.rejected(
          'Data ekstensi tidak cocok katalog resmi, pemasangan '
          'ditahan.',
        );
      }
      if (package.nsfw && !context.adultToggleEnabled) {
        return const HutatsuSiteExtResult.rejected(
          'Ekstensi 18+ hanya bisa dipasang bila toggle 18+ '
          'dinyalakan eksplisit di profil dewasa.',
        );
      }
      if (!_artifactUrlClean(package.artifactUrl)) {
        return const HutatsuSiteExtResult.rejected(
          'URL artefak tidak bersih, pemasangan ditolak.',
        );
      }
      final gateError = _clusterGateError(descriptor, context, package);
      if (gateError != null) return HutatsuSiteExtResult.rejected(gateError);
      // Install/update selalu mulai nonaktif untuk semua profil:
      // aktivasi adalah langkah eksplisit terpisah sesudahnya.
      final before = Map<String, HutatsuSiteExtRecord>.of(_records);
      _records[descriptor.id] = HutatsuSiteExtRecord(
        id: descriptor.id,
        version: package.version,
        lang: package.lang,
        nsfw: package.nsfw,
        artifactUrl: package.artifactUrl,
        sha256: package.sha256,
        installedAtIso: _now().toUtc().toIso8601String(),
        enabledProfileKeys: const <String>{},
      );
      if (!await _persistOrRollbackLocked(before)) {
        return const HutatsuSiteExtResult.rejected(
          'Penyimpanan ekstensi gagal ditulis, pemasangan ditahan.',
        );
      }
      return const HutatsuSiteExtResult.ok();
    });
  }

  /// Gate klaster asal atas paket utuh; pesan penolakan atau null.
  String? _clusterGateError(
    HutatsuSiteExtDescriptor descriptor,
    HutatsuSiteExtContext context,
    HutatsuSiteExtPackage package,
  ) {
    switch (descriptor.cluster) {
      case HutatsuSiteExtCluster.animeDonghua:
        final decision = hutatsuExtAGate(
          HutatsuExtAGateContext(
            identityLoaded: context.identityLoaded,
            isKids: context.isKids,
            isIncognito: context.incognito,
            adultToggle18: context.adultToggleEnabled,
          ),
          HutatsuExtAGateRequest(
            indexEntry: HutatsuExtAIndexEntry(
              id: descriptor.id,
              name: descriptor.name,
              version: package.version,
              lang: package.lang,
              nsfw: package.nsfw,
              artifactUrl: package.artifactUrl,
              sha256: package.sha256,
            ),
            artifactBytes: package.bytes,
          ),
        );
        return decision == HutatsuExtAGateDecision.allowed
            ? null
            : hutatsuExtAGateMessage(decision);
      case HutatsuSiteExtCluster.filmDrakor:
      case HutatsuSiteExtCluster.novel:
        final uri = Uri.tryParse(package.artifactUrl);
        if (uri == null) {
          return 'URL artefak wajib https tanpa user-info, '
              'pemasangan ditolak.';
        }
        final decision = evaluateHutatsuExtGate(
          HutatsuExtGateRequest(
            context: HutatsuExtGateContext(
              identityLoaded: context.identityLoaded,
              isKids: context.isKids,
              incognito: context.incognito,
              adultToggleEnabled: context.adultToggleEnabled,
            ),
            nsfw: package.nsfw,
            artifactUrl: uri,
            hashVerdict:
                verifyHutatsuExtArtifactHash(package.bytes, package.sha256),
          ),
        );
        return decision.allowed ? null : decision.message;
    }
  }

  Future<HutatsuSiteExtResult> setEnabled(
    HutatsuSiteExtDescriptor descriptor,
    HutatsuSiteExtContext context, {
    required bool enabled,
  }) {
    return _serialized(() async {
      if (!await _loadLocked()) {
        return const HutatsuSiteExtResult.rejected(
          'Penyimpanan ekstensi gagal dibaca, perubahan ditahan.',
        );
      }
      final record = _records[descriptor.id];
      if (record == null) {
        return const HutatsuSiteExtResult.rejected(
          'Ekstensi belum terpasang.',
        );
      }
      if (!enabled) {
        // Arah aman: selalu boleh. Tanpa kunci profil yang sah,
        // matikan untuk semua profil (fail-closed).
        final key = context.profileKey;
        final keys = key == null || !context.identityLoaded
            ? const <String>{}
            : (Set<String>.of(record.enabledProfileKeys)..remove(key));
        final before = Map<String, HutatsuSiteExtRecord>.of(_records);
        _records[descriptor.id] = record.copyWith(enabledProfileKeys: keys);
        if (!await _persistOrRollbackLocked(before)) {
          return const HutatsuSiteExtResult.rejected(
            'Penyimpanan ekstensi gagal ditulis, perubahan ditahan.',
          );
        }
        return const HutatsuSiteExtResult.ok();
      }
      final block =
          _contextBlock(descriptor, context, recordNsfw: record.nsfw);
      if (block != null) return HutatsuSiteExtResult.rejected(block);
      // Integritas pin yang tercatat diperiksa ulang: record yang
      // diubah di luar seam tidak boleh mengaktifkan apa pun.
      if (!_pinIntegrityOk(record)) {
        return const HutatsuSiteExtResult.rejected(
          'Data ekstensi terpasang rusak, aktivasi ditahan. '
          'Hapus lalu pasang ulang.',
        );
      }
      final keys = Set<String>.of(record.enabledProfileKeys)
        ..add(context.profileKey!);
      if (keys.length > _maxProfileKeysPerRecord) {
        return const HutatsuSiteExtResult.rejected(
          'Batas profil pengaktif tercapai.',
        );
      }
      final before = Map<String, HutatsuSiteExtRecord>.of(_records);
      _records[descriptor.id] = record.copyWith(enabledProfileKeys: keys);
      if (!await _persistOrRollbackLocked(before)) {
        return const HutatsuSiteExtResult.rejected(
          'Penyimpanan ekstensi gagal ditulis, aktivasi ditahan.',
        );
      }
      return const HutatsuSiteExtResult.ok();
    });
  }

  bool _pinIntegrityOk(HutatsuSiteExtRecord record) {
    return _sha256Pattern.hasMatch(record.sha256) &&
        _artifactUrlClean(record.artifactUrl);
  }

  /// URL artefak bersih: https, tanpa user-info/fragment, bukan
  /// blacklist, dan tanpa kunci query berbau kredensial (pin
  /// URL tersimpan persisten, token tidak boleh ikut tersimpan).
  bool _artifactUrlClean(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        isHutatsuExtBlacklistedHost(uri.host) ||
        hutatsuExtAIsBlacklistedHost(uri.host)) {
      return false;
    }
    const credentialKeys = <String>{
      'token',
      'password',
      'passwd',
      'secret',
      'auth',
      'session',
      'cookie',
      'api_key',
      'apikey',
      'access_token',
    };
    return !uri.queryParameters.keys
        .any((key) => credentialKeys.contains(key.toLowerCase()));
  }

  /// Hapus record terpasang. Arah aman: selalu boleh, termasuk
  /// Kids/incognito/identitas belum termuat.
  Future<HutatsuSiteExtResult> uninstall(String id) {
    return _serialized(() async {
      if (!await _loadLocked()) {
        return const HutatsuSiteExtResult.rejected(
          'Penyimpanan ekstensi gagal dibaca, penghapusan ditahan.',
        );
      }
      final before = Map<String, HutatsuSiteExtRecord>.of(_records);
      if (_records.remove(id) != null &&
          !await _persistOrRollbackLocked(before)) {
        return const HutatsuSiteExtResult.rejected(
          'Penyimpanan ekstensi gagal ditulis, penghapusan ditahan.',
        );
      }
      return const HutatsuSiteExtResult.ok();
    });
  }
}
