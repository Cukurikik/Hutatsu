/// Fetcher produksi index Ekstensi Terkelola untuk
/// registrasi seam fetch: rantai origin publik R2
/// (`ext-index/plugins/index.json` lewat
/// [PublicAssetResolver]) → cache terakhir bagus
/// device-local → index bawaan aplikasi.
///
/// Wilayah ronde ini hanya verifier/pin + rantai
/// fetcher; hub UI (daytona2) dan loader record
/// entry (box6) tidak disentuh. Kandidat jaringan
/// dan cache wajib envelope schema v2 yang lolos
/// verifier Ed25519 terhadap pin kunci publik
/// aplikasi (`managed_extensions_index_signature.dart`)
/// sebelum payload index v1-nya divalidasi parser
/// ketat yang sudah ada (cap 1 MiB/512 entri, field
/// kredensial ditolak, blacklist manifest,
/// generatedAt tidak basi/masa depan jauh), lalu
/// entri kind=extension dipetakan
/// menjadi sumber resmi terkelola otomatis. Ia tidak
/// mengunduh artefak, tidak menjalankan kode, tidak
/// memasang apa pun — komunitas tidak pernah masuk
/// index resmi dan tidak pernah terpasang otomatis;
/// callback pasang komunitas tidak didaftarkan ronde
/// ini. Nol API key/account ID: origin adalah URL
/// publik Worker R2, tanpa Authorization/Cookie.
///
/// Kejujuran live: deploy/publish index R2 belum
/// diklaim live dari branch ini. Pin kunci publik
/// produksi masih kosong (kunci penandatangan owner
/// belum ada), jadi kandidat jaringan/cache
/// fail-closed ditolak `signatureRejected` sampai
/// owner/pipeline mengisi pin dari publish pertama
/// yang sah — index live v1 tak bertanda tangan
/// tidak dipercaya rantai ini. Index live v1 wajib
/// republish sebelum 2027-01-17 07:17 UTC; index
/// v2 tidak diklaim live. Satu-satunya kandidat
/// tanpa Ed25519 adalah asset bawaan, dikecualikan
/// EKSPLISIT karena dipercaya dari tanda tangan
/// paket aplikasi (lihat [_fallback]); jaringan
/// dan cache tidak pernah dikecualikan.
///
/// Gerbang Kids/incognito/identitas belum termuat
/// diperiksa di sini SEBELUM transport/cache/bawaan
/// disentuh (pertahanan berlapis di atas seam
/// registrasi + penjadwal boot): nol fetch, nol baca
/// cache, nol baca asset. Pembaca gerbang melempar =
/// tertutup, fail-closed.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import '../../core/public_assets/public_asset_resolver.dart';
import 'managed_extensions_fetch_registration.dart';
import 'managed_extensions_index_signature.dart';
import 'managed_extensions_offline_status.dart';
import 'managed_extensions_tv_screen.dart';
import 'managed_extensions_tv_wiring.dart';

/// Kunci origin index resmi di R2 publik. Satu-satunya
/// kunci yang fetcher produksi ini ambil.
const String managedExtensionsProductionIndexKey =
    'ext-index/plugins/index.json';

/// Asset index bawaan (pilihan terakhir offline).
/// Asset belum ada di branch ini = jujur tidak ada
/// bawaan, bukan katalog contoh; snapshot rilis
/// distempel pipeline publish saat merge/rilis.
const String managedExtensionsBundledIndexAsset =
    'assets/hutatsu_plugin_index.json';

/// Kunci cache device-local index terakhir bagus.
/// Hanya envelope bertanda tangan yang sudah lolos
/// verifier Ed25519 + parser ketat yang ditulis,
/// dan dibaca ulang lewat verifier yang sama;
/// nol kredensial/token/query.
const String managedExtensionsIndexCacheKey =
    'managed_ext_index_cache_v1';

/// Respons transport mentah untuk seam test. Body
/// sudah dibatasi cap oleh transport produksi;
/// fetcher memeriksa cap lagi sebelum parse.
class ManagedExtensionsIndexHttpResponse {
  const ManagedExtensionsIndexHttpResponse({
    required this.statusCode,
    this.headers = const {},
    this.bodyBytes = const [],
  });

  final int statusCode;
  final Map<String, String> headers;
  final List<int> bodyBytes;
}

/// Seam transport: satu GET ke [Uri] origin.
/// Implementasi produksi tidak mengikuti redirect,
/// tidak mengirim kredensial, cap aliran 1 MiB,
/// timeout total.
typedef ManagedExtensionsIndexTransport =
    Future<ManagedExtensionsIndexHttpResponse> Function(Uri uri);

typedef ManagedExtensionsIndexCacheRead =
    Future<String?> Function();
typedef ManagedExtensionsIndexCacheWrite =
    Future<void> Function(String raw);
typedef ManagedExtensionsIndexBundledRead =
    Future<String?> Function();
typedef ManagedExtensionsIndexCachePurge =
    Future<void> Function();

/// Transport produksi di atas package:http: redirect
/// mati (3xx dinyatakan gagal oleh fetcher, bukan
/// diikuti ke host lain), tanpa Authorization/Cookie,
/// body dialirkan dengan cap [hutatsuPluginIndexMaxBytes]
/// dan deadline total [timeout] (slow-drip di bawah
/// cap tidak bisa menahan fetch tanpa batas).
ManagedExtensionsIndexTransport
managedExtensionsProductionTransport({
  http.Client Function()? clientFactory,
  Duration timeout = const Duration(seconds: 15),
}) {
  return (uri) async {
    final client = (clientFactory ?? http.Client.new)();
    try {
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..maxRedirects = 0
        ..headers['accept'] = 'application/json';
      final streamed = await client.send(request).timeout(timeout);
      final bytes = <int>[];
      final deadline = DateTime.now().add(timeout);
      await for (final chunk in streamed.stream.timeout(timeout)) {
        if (DateTime.now().isAfter(deadline)) {
          throw TimeoutException('index slow-drip');
        }
        bytes.addAll(chunk);
        if (bytes.length > hutatsuPluginIndexMaxBytes) {
          throw const FormatException('index melebihi cap');
        }
      }
      return ManagedExtensionsIndexHttpResponse(
        statusCode: streamed.statusCode,
        headers: streamed.headers,
        bodyBytes: bytes,
      );
    } finally {
      client.close();
    }
  };
}

Future<String?> _productionCacheRead() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString(managedExtensionsIndexCacheKey);
}

Future<void> _productionCacheWrite(String raw) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(managedExtensionsIndexCacheKey, raw);
}

/// Hapus cache index device-local bersama dan
/// verifikasi benar-benar hilang: gagal hapus
/// melempar, purge tidak pernah mengklaim bersih
/// padahal cache profil lama masih ada.
Future<void> _productionCachePurge() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(managedExtensionsIndexCacheKey);
  if (prefs.getString(managedExtensionsIndexCacheKey) !=
      null) {
    throw StateError('cache index gagal dihapus');
  }
}

Future<String?> _productionBundledRead() async {
  try {
    return await rootBundle.loadString(
      managedExtensionsBundledIndexAsset,
    );
  } catch (_) {
    // Asset belum distempel di branch/build ini:
    // jujur tidak ada index bawaan.
    return null;
  }
}

/// Fetcher produksi sebagai [ManagedExtensionsIndexFetch]:
/// satu fetch berjalan (panggilan konkuren berbagi
/// hasil), tidak pernah melempar ke seam, status
/// kegagalan tertutup tanpa pesan mentah/URL.
class ManagedExtensionsProductionFetcher {
  ManagedExtensionsProductionFetcher({
    PublicAssetResolver resolver = const PublicAssetResolver(),
    ManagedExtensionsIndexTransport? transport,
    ManagedExtensionsIndexCacheRead? cacheRead,
    ManagedExtensionsIndexCacheWrite? cacheWrite,
    ManagedExtensionsIndexBundledRead? bundledRead,
    ManagedExtensionsIndexCachePurge? cachePurge,
    ManagedExtensionsTvGate Function()? gateReader,
    DateTime Function()? now,
    List<ManagedExtensionsIndexPin> pins =
        managedExtensionsIndexPinnedKeys,
  }) : _resolver = resolver,
       _pins = pins,
       _transport = transport ?? managedExtensionsProductionTransport(),
       _cacheRead = cacheRead ?? _productionCacheRead,
       _cacheWrite = cacheWrite ?? _productionCacheWrite,
       _bundledRead = bundledRead ?? _productionBundledRead,
       _cachePurge = cachePurge ?? _productionCachePurge,
       _gateReader = gateReader ?? managedExtensionsTvGate,
       _now = now ?? DateTime.now;

  final PublicAssetResolver _resolver;
  final ManagedExtensionsIndexTransport _transport;
  final ManagedExtensionsIndexCacheRead _cacheRead;
  final ManagedExtensionsIndexCacheWrite _cacheWrite;
  final ManagedExtensionsIndexBundledRead _bundledRead;
  final ManagedExtensionsIndexCachePurge _cachePurge;
  final ManagedExtensionsTvGate Function() _gateReader;
  final DateTime Function() _now;

  /// Pin kunci publik verifier envelope. Produksi
  /// memakai pin aplikasi (masih kosong = jaringan/
  /// cache fail-closed); seam test menyuntik pin
  /// kunci uji sendiri.
  final List<ManagedExtensionsIndexPin> _pins;

  Future<ManagedExtensionsFetchOutcome>? _inFlight;
  var _flightGeneration = -1;

  /// Generasi purge jalur profil: fetch yang mulai
  /// sebelum purge membuang hasilnya (tidak
  /// menyajikan/menulis cache untuk profil baru),
  /// dan pemanggil sesudah purge tidak bergabung
  /// flight profil lama.
  var _generation = 0;

  bool _stillCurrent(int generation) =>
      generation == _generation && _gateOpen;

  /// Purge fetcher saat transisi profil: batalkan
  /// flight berjalan lewat generasi, hapus cache
  /// index terakhir bagus bersama. Melempar bila
  /// hapus gagal — pemanggil purge wajib menahan
  /// baca fail-closed, bukan mengklaim bersih.
  Future<void> purge() async {
    _generation++;
    _inFlight = null;
    _flightGeneration = -1;
    await _cachePurge();
  }

  bool get _gateOpen {
    try {
      return _gateReader().isOpen;
    } catch (_) {
      return false;
    }
  }

  /// Panggil sebagai seam fetch. Konkuren berbagi
  /// satu rantai; gerbang tertutup nol sentuhan
  /// transport/cache/bawaan.
  Future<ManagedExtensionsFetchOutcome> call() {
    final running = _inFlight;
    if (running != null &&
        _flightGeneration == _generation) {
      return running;
    }
    final generation = _generation;
    final future = _run(generation);
    _inFlight = future;
    _flightGeneration = generation;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
  }

  Future<ManagedExtensionsFetchOutcome> _run(
    int generation,
  ) async {
    if (!_gateOpen) {
      return const ManagedExtensionsFetchOutcome(
        failure: ManagedExtensionsFetchFailure.gateBlocked,
      );
    }
    final now = _now();
    // Cache dibaca sekali: garis bawah anti-rollback
    // + kandidat offline. Baca cache gagal = tidak
    // ada cache, bukan kegagalan fetch utuh.
    String? cacheRaw;
    try {
      cacheRaw = await _cacheRead();
    } catch (_) {
      cacheRaw = null;
    }
    // Gerbang bisa tertutup / purge bisa berjalan
    // saat cache dibaca (pindah profil): transport
    // tidak boleh jalan, cache lama tidak disajikan.
    if (!_stillCurrent(generation)) {
      return const ManagedExtensionsFetchOutcome(
        failure: ManagedExtensionsFetchFailure.gateBlocked,
      );
    }
    final cacheFloor = _floorOf(cacheRaw);
    final cacheIndex = _parseVerifiedFresh(cacheRaw, now);

    final uri = _resolver.assetUrl(
      managedExtensionsProductionIndexKey,
    );
    if (uri == null) {
      // Origin tidak terkonfigurasi (base URL kosong/
      // tidak sah): cache/bawaan tetap boleh tampil
      // offline; tanpa keduanya jujur belum terbit.
      return _fallback(
        generation: generation,
        cacheIndex: cacheIndex,
        failure: ManagedExtensionsFetchFailure.noSource,
        now: now,
        notConfiguredIfEmpty: true,
      );
    }

    ManagedExtensionsIndexHttpResponse response;
    try {
      response = await _transport(uri);
    } catch (_) {
      return _fallback(
        generation: generation,
        cacheIndex: cacheIndex,
        failure: ManagedExtensionsFetchFailure.network,
        now: now,
      );
    }
    // Gerbang bisa tertutup / purge bisa berjalan
    // saat transport berjalan (pindah profil,
    // termasuk dewasa ke dewasa): hasil dibuang,
    // cache tidak ditulis, katalog tidak disajikan.
    if (!_stillCurrent(generation)) {
      return const ManagedExtensionsFetchOutcome(
        failure: ManagedExtensionsFetchFailure.gateBlocked,
      );
    }
    if (response.statusCode == 429) {
      return _fallback(
        generation: generation,
        cacheIndex: cacheIndex,
        failure: ManagedExtensionsFetchFailure.rateLimited,
        retryAt: _retryAtFrom(response.headers, now),
        now: now,
      );
    }
    if (response.statusCode != 200) {
      // Termasuk 3xx: redirect tidak diikuti.
      return _fallback(
        generation: generation,
        cacheIndex: cacheIndex,
        failure: ManagedExtensionsFetchFailure.network,
        now: now,
      );
    }
    if (response.bodyBytes.length > hutatsuPluginIndexMaxBytes) {
      return _fallback(
        generation: generation,
        cacheIndex: cacheIndex,
        failure: ManagedExtensionsFetchFailure.invalidIndex,
        now: now,
      );
    }
    String raw;
    try {
      raw = utf8.decode(response.bodyBytes);
    } on FormatException {
      return _fallback(
        generation: generation,
        cacheIndex: cacheIndex,
        failure: ManagedExtensionsFetchFailure.invalidIndex,
        now: now,
      );
    }
    // Envelope wajib lolos verifier Ed25519/pin
    // sebelum payload dipercaya parser: tak
    // bertanda tangan, kunci tak dikenal, tanda
    // tangan salah, dan pin belum diisi semuanya
    // ditolak jujur, cache bagus tidak ditimpa.
    final verified = managedExtensionsVerifySignedIndex(
      raw,
      pins: _pins,
    );
    final payloadRaw = verified.indexRaw;
    if (payloadRaw == null) {
      return _fallback(
        generation: generation,
        cacheIndex: cacheIndex,
        failure:
            ManagedExtensionsFetchFailure.signatureRejected,
        now: now,
      );
    }
    final parsed = hutatsuPluginParseIndex(
      payloadRaw,
      now: now,
    );
    final index = parsed.index;
    if (index == null) {
      return _fallback(
        generation: generation,
        cacheIndex: cacheIndex,
        failure: ManagedExtensionsFetchFailure.invalidIndex,
        now: now,
      );
    }
    // Anti-rollback terhadap cache terakhir bagus:
    // kandidat lebih tua, atau segenerasi tetapi byte
    // berbeda, ditolak dan cache/bawaan yang tampil.
    if (cacheFloor != null &&
        (index.generatedAt.isBefore(cacheFloor.generatedAt) ||
            (index.generatedAt.isAtSameMomentAs(
                  cacheFloor.generatedAt,
                ) &&
                raw != cacheRaw))) {
      return _fallback(
        generation: generation,
        cacheIndex: cacheIndex,
        failure: ManagedExtensionsFetchFailure.rollbackRejected,
        now: now,
      );
    }
    if (!_stillCurrent(generation)) {
      return const ManagedExtensionsFetchOutcome(
        failure: ManagedExtensionsFetchFailure.gateBlocked,
      );
    }
    if (raw != cacheRaw) {
      try {
        await _cacheWrite(raw);
      } catch (_) {
        // Gagal tulis cache tidak membatalkan index
        // jaringan yang sah.
      }
      if (generation != _generation) {
        // Purge menyeberangi tulis cache: byte yang
        // baru mendarat tidak boleh menghidupkan
        // lagi cache profil lama sesudah purge.
        try {
          await _cachePurge();
        } catch (_) {
          // Gerbang purge koordinator tetap tertutup
          // bila purge-nya sendiri gagal; hasil ini
          // tetap dibuang di bawah.
        }
        return const ManagedExtensionsFetchOutcome(
          failure:
              ManagedExtensionsFetchFailure.gateBlocked,
        );
      }
    }
    return _outcome(
      index,
      provenance: ManagedExtIndexProvenance.livePrimary,
      failure: ManagedExtensionsFetchFailure.none,
    );
  }

  /// Kandidat offline sesudah origin gagal: cache
  /// terakhir bagus (sudah diverifikasi Ed25519
  /// ulang saat dibaca) dulu, lalu index bawaan.
  /// Asset bawaan adalah SATU-SATUNYA kandidat yang
  /// dikecualikan eksplisit dari verifier Ed25519:
  /// ia dipercaya dari tanda tangan paket aplikasi
  /// dan tetap wajib lolos parser ketat yang sama.
  /// Kegagalan
  /// origin + retryAt (429) tetap dinyatakan jujur
  /// bersama katalog offline; tanpa kandidat apa pun
  /// semua-gagal jujur, bukan daftar karangan.
  Future<ManagedExtensionsFetchOutcome> _fallback({
    required int generation,
    required HutatsuPluginIndex? cacheIndex,
    required ManagedExtensionsFetchFailure failure,
    required DateTime now,
    DateTime? retryAt,
    bool notConfiguredIfEmpty = false,
  }) async {
    // Purge/gerbang tutup yang menyeberangi fetch
    // (termasuk jalur error transport) membuang
    // kandidat cache profil lama, bukan
    // menyajikannya ke profil baru.
    if (!_stillCurrent(generation)) {
      return const ManagedExtensionsFetchOutcome(
        failure: ManagedExtensionsFetchFailure.gateBlocked,
      );
    }
    if (cacheIndex != null) {
      return _outcome(
        cacheIndex,
        provenance: ManagedExtIndexProvenance.cache,
        failure: failure,
        retryAt: retryAt,
      );
    }
    String? bundledRaw;
    try {
      bundledRaw = await _bundledRead();
    } catch (_) {
      bundledRaw = null;
    }
    if (!_stillCurrent(generation)) {
      return const ManagedExtensionsFetchOutcome(
        failure: ManagedExtensionsFetchFailure.gateBlocked,
      );
    }
    final bundledIndex = _parseFresh(bundledRaw, now);
    if (bundledIndex != null) {
      return _outcome(
        bundledIndex,
        provenance: ManagedExtIndexProvenance.bundled,
        failure: failure,
        retryAt: retryAt,
      );
    }
    return ManagedExtensionsFetchOutcome(
      failure: notConfiguredIfEmpty
          ? ManagedExtensionsFetchFailure.notConfigured
          : failure,
      retryAt: retryAt,
    );
  }

  /// Parse kandidat bawaan (pengecualian Ed25519
  /// eksplisit, lihat [_fallback]).
  HutatsuPluginIndex? _parseFresh(String? raw, DateTime now) {
    if (raw == null || raw.isEmpty) return null;
    return hutatsuPluginParseIndex(raw, now: now).index;
  }

  /// Parse kandidat cache: envelope wajib lolos
  /// verifier Ed25519/pin ulang setiap dibaca,
  /// supaya cache yang diubah lokal tidak pernah
  /// dipercaya hanya karena pernah ditulis.
  HutatsuPluginIndex? _parseVerifiedFresh(
    String? raw,
    DateTime now,
  ) {
    if (raw == null || raw.isEmpty) return null;
    final verified = managedExtensionsVerifySignedIndex(
      raw,
      pins: _pins,
    );
    final payloadRaw = verified.indexRaw;
    if (payloadRaw == null) return null;
    return hutatsuPluginParseIndex(payloadRaw, now: now).index;
  }

  /// Garis bawah anti-rollback dari cache: hanya
  /// envelope cache yang lolos verifier Ed25519/pin
  /// yang boleh jadi lantai (cache tak bertanda
  /// tangan/diubah lokal tidak bisa memblokir index
  /// jaringan sah yang lebih baru). Index sah pada
  /// generatedAt-nya sendiri tetap jadi lantai walau
  /// sudah basi untuk disajikan (jam perangkat
  /// mundur tidak menghidupkan index lama).
  HutatsuPluginIndex? _floorOf(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final verified = managedExtensionsVerifySignedIndex(
      raw,
      pins: _pins,
    );
    final payloadRaw = verified.indexRaw;
    if (payloadRaw == null) return null;
    Object? decoded;
    try {
      decoded = jsonDecode(payloadRaw);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    final generatedRaw = decoded['generatedAt'];
    if (generatedRaw is! String) return null;
    final generatedAt = hutatsuPluginParseStrictDateTime(
      generatedRaw,
    );
    if (generatedAt == null) return null;
    return hutatsuPluginParseIndex(
      payloadRaw,
      now: generatedAt,
    ).index;
  }

  /// Retry-After 429: detik atau HTTP-date, lantai
  /// 1 menit (masa lalu/negatif bukan retry seketika).
  /// Cap atas 7 hari ditegakkan seam registrasi.
  DateTime _retryAtFrom(Map<String, String> headers, DateTime now) {
    final floor = now.add(const Duration(minutes: 1));
    String? raw;
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == 'retry-after') {
        raw = entry.value.trim();
        break;
      }
    }
    if (raw == null || raw.isEmpty) return floor;
    final seconds = int.tryParse(raw);
    if (seconds != null) {
      if (seconds <= 60) return floor;
      return now.add(Duration(seconds: seconds));
    }
    final date = _parseHttpDate(raw);
    if (date == null || !date.isAfter(floor)) return floor;
    return date;
  }

  DateTime? _parseHttpDate(String raw) {
    // IMF-fixdate: "Wed, 21 Oct 2015 07:28:00 GMT".
    final match = RegExp(
      r'^[A-Za-z]{3}, (\d{2}) ([A-Za-z]{3}) (\d{4}) '
      r'(\d{2}):(\d{2}):(\d{2}) GMT$',
    ).firstMatch(raw);
    if (match == null) return null;
    const months = {
      'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4,
      'May': 5, 'Jun': 6, 'Jul': 7, 'Aug': 8,
      'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12,
    };
    final month = months[match.group(2)];
    if (month == null) return null;
    final parsed = DateTime.utc(
      int.parse(match.group(3)!),
      month,
      int.parse(match.group(1)!),
      int.parse(match.group(4)!),
      int.parse(match.group(5)!),
      int.parse(match.group(6)!),
    );
    // Tanggal mustahil (30 Feb) dinormalisasi
    // DateTime; tolak bila komponen berubah.
    if (parsed.day != int.parse(match.group(1)!) ||
        parsed.month != month ||
        parsed.hour != int.parse(match.group(4)!)) {
      return null;
    }
    return parsed;
  }

  /// Petakan index tervalidasi ke outcome seam: hanya
  /// entri kind=extension menjadi sumber katalog
  /// resmi terkelola otomatis (index ini index resmi
  /// aplikasi; komunitas tidak masuk index ini).
  /// Kategori/bahasa tidak dikarang dari manifest —
  /// kosong sampai profil katalog entry dimuat loader
  /// record; izin dari kemampuan manifest apa adanya.
  /// NSFW tetap di outcome: layar menyaringnya dengan
  /// toggle 18+ (menghapus di sini akan mengubah sidik
  /// segenerasi seam saat toggle berpindah).
  ManagedExtensionsFetchOutcome _outcome(
    HutatsuPluginIndex index, {
    required ManagedExtIndexProvenance provenance,
    required ManagedExtensionsFetchFailure failure,
    DateTime? retryAt,
  }) {
    final sources = <HutatsuPluginExtCatalogPlanSource>[];
    final permissions = <String, Set<HutatsuPluginCapability>>{};
    for (final plugin in index.plugins) {
      if (plugin.kind != HutatsuPluginKind.extension) continue;
      sources.add(
        HutatsuPluginExtCatalogPlanSource(
          id: plugin.id,
          siteId: plugin.id,
          label: plugin.name,
          indexUrl: plugin.entryUrl,
          categories: const {},
          languages: const [],
          trustLabel:
              HutatsuPluginExtCatalogTrustLabel.officialManaged,
          nsfw: plugin.nsfw,
          autoManaged: true,
          autoUpdate: true,
          manualInstallOnly: false,
        ),
      );
      permissions[plugin.id] = plugin.capabilities.toSet();
    }
    return ManagedExtensionsFetchOutcome(
      sources: sources,
      permissionsBySourceId: permissions,
      provenance: provenance,
      failure: failure,
      indexGeneratedAt: index.generatedAt,
      retryAt: retryAt,
    );
  }
}
