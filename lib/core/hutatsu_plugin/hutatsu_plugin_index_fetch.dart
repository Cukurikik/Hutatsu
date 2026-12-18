/// Wiring fetch index R2 produksi Ekstensi Terkelola.
///
/// Menyambungkan origin publik yang sudah ada (Worker
/// `hutatsu-assets` di atas R2, kunci
/// `ext-index/plugins/index.json` lewat [PublicAssetResolver])
/// ke rantai ketahanan offline: origin utama -> cermin
/// cadangan -> cache index terakhir bagus -> index bawaan
/// aplikasi. Setiap kandidat (termasuk cache/bawaan) lolos
/// parser index ketat yang sama sebelum dipercaya, dan
/// kandidat jaringan yang lebih tua dari index lokal
/// terakhir bagus ditolak (anti-rollback).
///
/// Batas jujur ronde ini:
/// - Belum ada cermin cadangan nyata dan belum ada pin
///   kunci publik Ed25519 di branch ini (envelope
///   bertanda tangan R2.2 belum merge), jadi cermin kosong
///   secara bawaan dan verifikasi tanda tangan hanya lewat
///   seam [HutatsuPluginIndexVerifier] yang disuntikkan
///   pemanggil saat merge. Tanpa verifier, kepercayaan
///   index resmi bertumpu pada origin HTTPS ter-pin +
///   parser ketat; itu dinyatakan, bukan diklaim
///   bertanda tangan.
/// - Cache device-local disediakan
///   `hutatsu_plugin_index_cache.dart` (di luar backup,
///   atomik, hash+garis bawah anti-rollback); asset
///   index bawaan, penjadwalan retry latar, dan UI
///   status tetap seam pemanggil. Modul ini sendiri
///   tidak menyentuh disk/UI.
/// - Aplikasi hanya memegang alamat API publik; tidak ada
///   API key/account ID Cloudflare di sini. Nol unduh/
///   eksekusi ekstensi atau konten nyata: hanya index.
library;

import 'dart:async';
import 'dart:convert';

import '../public_assets/public_asset_resolver.dart';
import 'hutatsu_plugin_artifact.dart';
import 'hutatsu_plugin_gate.dart';
import 'hutatsu_plugin_index.dart';
import 'hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_url.dart';

/// Cap aliran body index sebelum parse: 2 MiB. Parser
/// index sendiri lebih ketat (1 MiB); cap aliran mencegah
/// body raksasa memenuhi memori sebelum parser menolak.
const int hutatsuPluginIndexFetchMaxStreamBytes = 2 * 1024 * 1024;

/// Cermin cadangan maksimum; host wajib beda dari utama
/// dan antar cermin.
const int hutatsuPluginIndexFetchMaxMirrors = 4;

/// Backoff retry latar: 1 menit berlipat, cap 6 jam.
/// `Retry-After` server dihormati dengan cap 7 hari.
const Duration hutatsuPluginIndexFetchBackoffBase =
    Duration(minutes: 1);
const Duration hutatsuPluginIndexFetchBackoffCap =
    Duration(hours: 6);
const Duration hutatsuPluginIndexFetchRetryAfterCap =
    Duration(days: 7);

enum HutatsuPluginIndexSource { primary, mirror, cache, bundled }

enum HutatsuPluginIndexFetchStatus {
  /// Index sah tersedia (lihat sumbernya).
  ok,

  /// Origin utama belum terkonfigurasi dan tidak ada
  /// cache/bawaan sah.
  notConfigured,

  /// Konteks profil memblokir (identitas belum termuat,
  /// Kids, atau incognito); nol fetch dilakukan.
  gateBlocked,

  /// Server menjawab 429; hormati [retryAt], jangan
  /// menghantam origin/cermin lain ronde ini.
  rateLimited,

  /// Semua origin jaringan gagal dihubungi/timeout/status
  /// tak terduga dan tidak ada fallback sah.
  networkFailed,

  /// Origin menjawab tetapi body bukan index sah
  /// (termasuk melebihi cap aliran) dan tidak ada
  /// fallback sah.
  invalidIndex,

  /// Index jaringan lebih tua dari (atau segenerasi
  /// tetapi beda isi dengan) index lokal terakhir bagus,
  /// dan tidak ada fallback sah lain.
  rollbackRejected,

  /// Cache ada tetapi basi/rusak dan tidak ada sumber
  /// sah lain.
  staleOrInvalidCache,

  /// Tidak ada sumber index sama sekali.
  noSource,
}

/// Respons transport mentah: status, header (kunci
/// dinormalisasi huruf kecil), dan body sebagai aliran
/// agar cap byte ditegakkan selama membaca, bukan
/// sesudah body utuh di memori.
class HutatsuPluginIndexHttpResponse {
  HutatsuPluginIndexHttpResponse({
    required this.statusCode,
    Map<String, String> headers = const {},
    required this.body,
  }) : headers = Map.unmodifiable({
          for (final e in headers.entries)
            e.key.toLowerCase(): e.value,
        });

  final int statusCode;
  final Map<String, String> headers;
  final Stream<List<int>> body;

  String? header(String name) => headers[name.toLowerCase()];
}

/// Transport GET index. Implementasi produksi wajib
/// tidak mengikuti redirect (3xx adalah kegagalan
/// kandidat, bukan undangan ke host lain) dan tidak
/// mengirim kredensial/cookie apa pun.
typedef HutatsuPluginIndexTransport =
    Future<HutatsuPluginIndexHttpResponse> Function(
      Uri url,
      Map<String, String> headers,
    );

/// Cache index terakhir bagus device-local. Baca
/// mengembalikan byte persis + ETag bila ada; tulis hanya
/// dipanggil dengan index jaringan sah yang lebih baru.
typedef HutatsuPluginIndexCacheRead =
    Future<({List<int> bytes, String? etag})?> Function();
typedef HutatsuPluginIndexCacheWrite =
    Future<void> Function(List<int> bytes, String? etag);

/// Garis bawah anti-rollback cache: `generatedAt` +
/// SHA-256 byte index terakhir bagus. Diserahkan walau
/// index cache sudah basi untuk disajikan parser (atau
/// tampak dari masa depan karena jam perangkat mundur),
/// agar index jaringan yang lebih tua dari cache tetap
/// ditolak, bukan hanya tidak menimpa cache.
typedef HutatsuPluginIndexCacheFloor = ({
  DateTime generatedAt,
  String sha256Hex,
});
typedef HutatsuPluginIndexCacheFloorRead =
    Future<HutatsuPluginIndexCacheFloor?> Function();

/// Index bawaan aplikasi (asset), byte persis atau null
/// bila belum dibundel.
typedef HutatsuPluginIndexBundledRead =
    Future<List<int>?> Function();

/// Verifikasi tanda tangan index (Ed25519 + pin kunci
/// publik) atas byte persis. Disuntikkan saat seam
/// envelope bertanda tangan merge; null berarti belum
/// ada verifikasi tanda tangan di branch ini.
typedef HutatsuPluginIndexVerifier =
    bool Function(List<int> bytes);

class HutatsuPluginIndexFetchConfig {
  const HutatsuPluginIndexFetchConfig({
    this.primaryUrl,
    this.mirrorUrls = const [],
    this.timeout = const Duration(seconds: 15),
  });

  /// Konfigurasi produksi dari origin publik yang sudah
  /// ada di repo. Cermin kosong: belum ada origin cermin
  /// nyata, tidak dikarang.
  factory HutatsuPluginIndexFetchConfig.production({
    PublicAssetResolver resolver = const PublicAssetResolver(),
  }) {
    return HutatsuPluginIndexFetchConfig(
      primaryUrl:
          resolver.assetUrl('ext-index/plugins/index.json'),
    );
  }

  final Uri? primaryUrl;
  final List<Uri> mirrorUrls;
  final Duration timeout;
}

class HutatsuPluginIndexFetchResult {
  const HutatsuPluginIndexFetchResult({
    required this.status,
    this.index,
    this.source,
    this.retryAt,
  });

  final HutatsuPluginIndexFetchStatus status;
  final HutatsuPluginIndex? index;
  final HutatsuPluginIndexSource? source;

  /// Kapan retry latar boleh mencoba lagi. Terisi pada
  /// kegagalan jaringan/429, termasuk saat fallback
  /// cache/bawaan tetap disajikan (status ok).
  final DateTime? retryAt;

  bool get isOk => index != null;

  /// Entri yang boleh tampil untuk konteks segar
  /// pemanggil: identitas belum termuat/Kids/incognito
  /// = kosong total, nsfw hanya dengan toggle 18+.
  List<HutatsuPluginManifest> visiblePlugins(
    HutatsuPluginGateContext context,
  ) {
    final current = index;
    if (current == null ||
        !context.identityLoaded ||
        context.isKids ||
        context.isIncognito) {
      return const [];
    }
    return List.unmodifiable(
      current.plugins.where(
        (plugin) => !plugin.nsfw || context.adultToggle18,
      ),
    );
  }
}

/// Backoff percobaan ke-[attempt] (0-based): 1 menit
/// berlipat cap 6 jam.
Duration hutatsuPluginIndexFetchBackoff(int attempt) {
  final clamped = attempt.clamp(0, 20);
  var delay = hutatsuPluginIndexFetchBackoffBase;
  for (var i = 0; i < clamped; i++) {
    delay *= 2;
    if (delay >= hutatsuPluginIndexFetchBackoffCap) {
      return hutatsuPluginIndexFetchBackoffCap;
    }
  }
  return delay;
}

/// Parse `Retry-After` (detik atau HTTP-date), cap
/// 7 hari, tidak pernah negatif. Null bila tak terbaca.
Duration? hutatsuPluginIndexFetchRetryAfter(
  String? raw,
  DateTime now,
) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  final seconds = int.tryParse(trimmed);
  Duration? delay;
  if (seconds != null) {
    delay = Duration(seconds: seconds);
  } else {
    final date = _parseHttpDate(trimmed);
    if (date != null) delay = date.difference(now);
  }
  if (delay == null) return null;
  // Nilai masa lalu/negatif tidak boleh berarti retry
  // seketika menghantam server yang baru menjawab 429.
  if (delay < hutatsuPluginIndexFetchBackoffBase) {
    return hutatsuPluginIndexFetchBackoffBase;
  }
  if (delay > hutatsuPluginIndexFetchRetryAfterCap) {
    return hutatsuPluginIndexFetchRetryAfterCap;
  }
  return delay;
}

const Map<String, int> _httpMonths = {
  'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5,
  'Jun': 6, 'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10,
  'Nov': 11, 'Dec': 12,
};

/// IMF-fixdate ketat: `Wed, 21 Oct 2015 07:28:00 GMT`.
DateTime? _parseHttpDate(String raw) {
  final match = RegExp(
    r'^[A-Za-z]{3}, (\d{2}) ([A-Za-z]{3}) (\d{4}) '
    r'(\d{2}):(\d{2}):(\d{2}) GMT$',
  ).firstMatch(raw);
  if (match == null) return null;
  final month = _httpMonths[match.group(2)];
  if (month == null) return null;
  final day = int.parse(match.group(1)!);
  final year = int.parse(match.group(3)!);
  final hour = int.parse(match.group(4)!);
  final minute = int.parse(match.group(5)!);
  final second = int.parse(match.group(6)!);
  if (day < 1 || day > 31 || hour > 23 || minute > 59 ||
      second > 60) {
    return null;
  }
  final parsed = DateTime.utc(
    year, month, day, hour, minute, second,
  );
  // DateTime menormalisasi tanggal mustahil (31 Feb);
  // tolak bila komponen bergeser.
  if (parsed.day != day || parsed.month != month) {
    return null;
  }
  return parsed;
}

class _LocalCandidate {
  const _LocalCandidate(this.index, this.bytes, this.etag);
  final HutatsuPluginIndex index;
  final List<int> bytes;
  final String? etag;
}

class HutatsuPluginIndexFetcher {
  HutatsuPluginIndexFetcher({
    required this.config,
    required this.transport,
    this.cacheRead,
    this.cacheWrite,
    this.cacheFloorRead,
    this.bundledRead,
    this.verifier,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final HutatsuPluginIndexFetchConfig config;
  final HutatsuPluginIndexTransport transport;
  final HutatsuPluginIndexCacheRead? cacheRead;
  final HutatsuPluginIndexCacheWrite? cacheWrite;
  final HutatsuPluginIndexCacheFloorRead? cacheFloorRead;
  final HutatsuPluginIndexBundledRead? bundledRead;
  final HutatsuPluginIndexVerifier? verifier;
  final DateTime Function() _now;
  Future<HutatsuPluginIndexFetchResult>? _inFlight;

  /// Origin sah berurutan: utama lalu cermin. Origin
  /// tidak bersih HTTPS/blacklist/query/userinfo, host
  /// duplikat, dan cermin melebihi cap dibuang
  /// fail-closed sebelum fetch apa pun.
  List<({Uri url, HutatsuPluginIndexSource source})>
  _origins() {
    final origins =
        <({Uri url, HutatsuPluginIndexSource source})>[];
    final seenHosts = <String>{};
    void add(Uri? url, HutatsuPluginIndexSource source) {
      if (url == null) return;
      if (!hutatsuExtAIsCleanHttpsUrl(url.toString())) return;
      if (url.hasQuery || url.hasFragment) return;
      if (hutatsuPluginIsBlacklistedHost(url.host)) return;
      if (!seenHosts.add(url.host.toLowerCase())) return;
      origins.add((url: url, source: source));
    }

    add(config.primaryUrl, HutatsuPluginIndexSource.primary);
    for (final mirror in config.mirrorUrls.take(
      hutatsuPluginIndexFetchMaxMirrors,
    )) {
      add(mirror, HutatsuPluginIndexSource.mirror);
    }
    return origins;
  }

  _LocalCandidate? _parseLocal(
    List<int>? bytes,
    String? etag,
    DateTime now, {
    Duration? maxAge,
  }) {
    if (bytes == null ||
        bytes.length > hutatsuPluginIndexFetchMaxStreamBytes) {
      return null;
    }
    final verify = verifier;
    if (verify != null) {
      var verified = false;
      try {
        verified = verify(bytes);
      } catch (_) {
        verified = false;
      }
      if (!verified) return null;
    }
    final String raw;
    try {
      raw = utf8.decode(bytes);
    } on FormatException {
      return null;
    }
    final result = hutatsuPluginParseIndex(
      raw,
      now: now,
      maxAge: maxAge,
    );
    final index = result.index;
    if (index == null) return null;
    return _LocalCandidate(index, bytes, etag);
  }

  Future<List<int>?> _readCapped(
    Stream<List<int>> body,
  ) async {
    final chunks = <int>[];
    final watch = Stopwatch()..start();
    await for (final chunk in body.timeout(config.timeout)) {
      // Deadline total, bukan hanya idle antar-chunk:
      // slow-drip di bawah cap tidak boleh menahan fetch
      // tanpa batas.
      if (watch.elapsed > config.timeout) return null;
      chunks.addAll(chunk);
      if (chunks.length >
          hutatsuPluginIndexFetchMaxStreamBytes) {
        // Keluar dari await-for membatalkan langganan:
        // sisa aliran tidak dibaca ke memori.
        return null;
      }
    }
    return chunks;
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Jalankan rantai fetch. [attempt] adalah nomor
  /// percobaan retry latar (0-based) untuk backoff.
  Future<HutatsuPluginIndexFetchResult> fetch(
    HutatsuPluginGateContext context, {
    int attempt = 0,
  }) {
    if (!context.identityLoaded ||
        context.isKids ||
        context.isIncognito) {
      return Future.value(
        const HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.gateBlocked,
        ),
      );
    }
    // Satu fetch berjalan per fetcher: panggilan konkuren
    // berbagi hasil yang sama agar cache tidak ditimpa
    // index lebih tua oleh fetch yang selesai belakangan.
    // Gate konteks tetap diperiksa per pemanggil di atas,
    // dan visiblePlugins menyaring per konteks segar.
    final running = _inFlight;
    if (running != null) return running;
    final future = _fetchOnce(attempt: attempt);
    _inFlight = future;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
  }

  Future<HutatsuPluginIndexFetchResult> _fetchOnce({
    required int attempt,
  }) async {
    final now = _now();

    // Kandidat lokal dimuat dulu sebagai garis dasar
    // anti-rollback, tetapi jaringan tetap dicoba lebih
    // dulu sesuai rantai primary->mirror->cache->bawaan.
    _LocalCandidate? cache;
    var cachePresentButInvalid = false;
    final readCache = cacheRead;
    if (readCache != null) {
      try {
        final stored = await readCache();
        if (stored != null) {
          cache = _parseLocal(stored.bytes, stored.etag, now);
          cachePresentButInvalid = cache == null;
        }
      } catch (_) {
        cachePresentButInvalid = true;
      }
    }
    HutatsuPluginIndexCacheFloor? cacheFloor;
    final readFloor = cacheFloorRead;
    if (readFloor != null) {
      try {
        cacheFloor = await readFloor();
      } catch (_) {
        // Garis bawah rusak tidak dipercaya; cacheRead di
        // atas sudah mencatat cache tidak sah bila ada.
        cacheFloor = null;
      }
    }
    _LocalCandidate? bundled;
    final readBundled = bundledRead;
    if (readBundled != null) {
      try {
        // Asset bawaan dipercaya dari tanda tangan paket
        // aplikasi dan hanya pilihan terakhir, jadi umur
        // maksimumnya lebih panjang; semua pemeriksaan
        // lain (masa depan, blacklist, kredensial,
        // manifest, kosong) tetap sama.
        bundled = _parseLocal(
          await readBundled(),
          null,
          now,
          maxAge: hutatsuPluginIndexBundledMaxAge,
        );
      } catch (_) {
        bundled = null;
      }
    }
    // Garis dasar = index lokal sah terbaru; bawaan yang
    // lebih baru dari cache (sesudah update aplikasi)
    // menang atas cache.
    final baseline = switch ((cache, bundled)) {
      (final c?, final b?) =>
        b.index.generatedAt.isAfter(c.index.generatedAt)
            ? b
            : c,
      (final c?, null) => c,
      (null, final b?) => b,
      (null, null) => null,
    };
    final baselineSource = baseline == null
        ? null
        : identical(baseline, bundled) &&
                !identical(baseline, cache)
            ? HutatsuPluginIndexSource.bundled
            : HutatsuPluginIndexSource.cache;

    HutatsuPluginIndexFetchResult fallback(
      HutatsuPluginIndexFetchStatus failure, {
      DateTime? retryAt,
    }) {
      final local = baseline;
      if (local != null) {
        return HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.ok,
          index: local.index,
          source: baselineSource,
          retryAt: retryAt,
        );
      }
      return HutatsuPluginIndexFetchResult(
        status: failure,
        retryAt: retryAt,
      );
    }

    final origins = _origins();
    if (origins.isEmpty) {
      return fallback(
        config.primaryUrl == null
            ? HutatsuPluginIndexFetchStatus.notConfigured
            : HutatsuPluginIndexFetchStatus.noSource,
      );
    }

    var sawNetworkFailure = false;
    var sawInvalid = false;
    var sawRollback = false;

    for (final origin in origins) {
      final etag = cache?.etag;
      final headers = <String, String>{
        'accept': 'application/json',
        // ETag cache hanya dikirim bila bentuknya sah;
        // nilai rusak/ber-CRLF tidak masuk header.
        if (etag != null &&
            RegExp(r'^(W/)?"[^"\r\n]*"$').hasMatch(etag))
          'if-none-match': etag,
      };
      final HutatsuPluginIndexHttpResponse response;
      try {
        response = await transport(origin.url, headers)
            .timeout(config.timeout);
      } catch (_) {
        sawNetworkFailure = true;
        continue;
      }

      if (response.statusCode == 429) {
        // Hormati 429: berhenti menghantam jaringan
        // (termasuk cermin) sampai retryAt.
        final delay = hutatsuPluginIndexFetchRetryAfter(
              response.header('retry-after'),
              now,
            ) ??
            hutatsuPluginIndexFetchBackoff(attempt);
        return fallback(
          HutatsuPluginIndexFetchStatus.rateLimited,
          retryAt: now.add(delay),
        );
      }
      if (response.statusCode == 304) {
        // 304 berarti origin sama dengan cache; sajikan
        // garis dasar lokal terbaru (bisa bawaan yang
        // lebih baru dari cache).
        final local = baseline;
        if (local != null) {
          return HutatsuPluginIndexFetchResult(
            status: HutatsuPluginIndexFetchStatus.ok,
            index: local.index,
            source: baselineSource,
          );
        }
        sawInvalid = true;
        continue;
      }
      if (response.statusCode != 200) {
        sawNetworkFailure = true;
        continue;
      }
      final declared = int.tryParse(
        response.header('content-length') ?? '',
      );
      if (declared != null &&
          declared >
              hutatsuPluginIndexFetchMaxStreamBytes) {
        sawInvalid = true;
        continue;
      }
      final List<int>? bytes;
      try {
        bytes = await _readCapped(response.body);
      } catch (_) {
        sawNetworkFailure = true;
        continue;
      }
      if (bytes == null) {
        sawInvalid = true;
        continue;
      }
      final candidate = _parseLocal(
        bytes,
        response.header('etag'),
        now,
      );
      if (candidate == null) {
        sawInvalid = true;
        continue;
      }
      final local = baseline;
      final generated = candidate.index.generatedAt;
      // Garis bawah efektif: yang terbaru antara index
      // lokal sah yang bisa disajikan dan metadata cache
      // terakhir bagus (yang mungkin sudah basi untuk
      // disajikan tetapi tetap melarang rollback).
      final floor = cacheFloor;
      final floorIsNewer = floor != null &&
          (local == null ||
              floor.generatedAt.isAfter(local.index.generatedAt));
      if (floorIsNewer) {
        if (generated.isBefore(floor.generatedAt)) {
          sawRollback = true;
          continue;
        }
        if (generated.isAtSameMomentAs(floor.generatedAt)) {
          if (hutatsuPluginSha256Hex(bytes) != floor.sha256Hex) {
            sawRollback = true;
            continue;
          }
          // Byte persis sama dengan cache terakhir bagus:
          // sajikan tanpa menulis ulang cache.
          return HutatsuPluginIndexFetchResult(
            status: HutatsuPluginIndexFetchStatus.ok,
            index: candidate.index,
            source: origin.source,
          );
        }
      }
      if (local != null) {
        final localGenerated = local.index.generatedAt;
        if (generated.isBefore(localGenerated) ||
            (generated.isAtSameMomentAs(localGenerated) &&
                !_sameBytes(bytes, local.bytes))) {
          sawRollback = true;
          continue;
        }
        if (generated.isAtSameMomentAs(localGenerated)) {
          return HutatsuPluginIndexFetchResult(
            status: HutatsuPluginIndexFetchStatus.ok,
            index: candidate.index,
            source: origin.source,
          );
        }
      }
      // Index jaringan sah dan lebih baru: satu-satunya
      // yang boleh menimpa cache. Gagal tulis cache tidak
      // membatalkan index sah.
      final writeCache = cacheWrite;
      if (writeCache != null) {
        try {
          await writeCache(bytes, candidate.etag);
        } catch (_) {
          // Cache tetap yang lama; index sah tetap dipakai.
        }
      }
      return HutatsuPluginIndexFetchResult(
        status: HutatsuPluginIndexFetchStatus.ok,
        index: candidate.index,
        source: origin.source,
      );
    }

    final retryAt =
        now.add(hutatsuPluginIndexFetchBackoff(attempt));
    if (sawRollback) {
      return fallback(
        HutatsuPluginIndexFetchStatus.rollbackRejected,
        retryAt: retryAt,
      );
    }
    if (sawInvalid) {
      return fallback(
        HutatsuPluginIndexFetchStatus.invalidIndex,
        retryAt: retryAt,
      );
    }
    if (sawNetworkFailure) {
      return fallback(
        HutatsuPluginIndexFetchStatus.networkFailed,
        retryAt: retryAt,
      );
    }
    return fallback(
      cachePresentButInvalid
          ? HutatsuPluginIndexFetchStatus.staleOrInvalidCache
          : HutatsuPluginIndexFetchStatus.noSource,
      retryAt: retryAt,
    );
  }
}
