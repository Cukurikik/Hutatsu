/// Fetcher byte paket komunitas produksi Ekstensi
/// Terkelola.
///
/// Satu-satunya tugas file ini: mengambil byte entry +
/// artefak kandidat komunitas yang SUDAH lolos rencana
/// seam + install wiring sesudah ketukan eksplisit user
/// dan pengakuan label belum terverifikasi, lalu
/// menyerahkan byte yang hash/pin-nya terbukti cocok ke
/// install wiring/manager. Fetcher ini tidak memasang,
/// tidak mengaktifkan, dan tidak pernah menjalankan
/// kode arbitrer JS/Dart/native/DEX (Tahap 4 tertutup);
/// byte hasil hanya data untuk gerbang manager.
///
/// Aturan fail-closed sebelum jaringan disentuh:
/// - hanya kandidat komunitas/sideload belum
///   terverifikasi; kandidat resmi ditolak jalur ini
///   (resmi terkelola otomatis lewat jalurnya sendiri,
///   label belum terverifikasi tidak pernah dicabut);
/// - ketukan eksplisit wajib sedang berjalan
///   ([HutatsuCommunityBytesFetcher] menerima gerbang
///   `explicitTapGate` dari wiring komunitas, yang hanya
///   benar di dalam `install()` sesudah rencana seam
///   siap): muat/refresh/retry/boot tidak punya jalur
///   memanggil fetcher ini, dan pemanggilan di luar
///   ketukan ditolak nol jaringan;
/// - gate profil segar: identitas belum termuat, Kids,
///   incognito, purge profil berjalan/gagal, NSFW tanpa
///   toggle 18+, atau kemampuan sensitif tanpa
///   persetujuan eksplisit konteks = nol jaringan.
///   Pembaca gate yang melempar = tertutup. Gate
///   diperiksa ulang sebelum tiap hop redirect, sebelum
///   artefak diambil, dan sesudah byte kembali;
/// - pin entry + SHA-256 artefak wajib 64 hex sah dan
///   URL entry/artefak wajib HTTPS kanonik bersih tanpa
///   query/kredensial, bukan host privat/blacklist
///   (klasifikasi URL plugin yang sama dengan gate).
///   Status tanda tangan/pindai/karantina tetap milik
///   seam/wiring sebelum fetcher dipanggil; fetcher
///   tidak menaikkan label apa pun.
///
/// Selama membaca:
/// - GET tanpa Authorization/Cookie/referer, redirect
///   TIDAK diikuti transport; hop redirect (maks
///   [hutatsuCommunityBytesMaxRedirects]) divalidasi
///   ulang satu per satu: hanya HTTPS kanonik bersih
///   tanpa query (redirect ke URL bertanda tangan
///   ber-query ditolak fail-closed, sama aturan URL
///   manifest), bukan privat/blacklist, tanpa loop;
/// - cap byte ketat selama aliran dibaca (entry
///   [hutatsuPluginInstallEntryMaxBytes], artefak
///   [hutatsuPluginInstallArtifactMaxBytes]), bukan
///   sesudahnya; `Content-Length` di atas cap atau
///   rusak ditolak sebelum body dibaca;
/// - satu deadline total untuk entry+artefak+semua hop
///   (anti slow-drip), diperiksa per chunk;
/// - 429 dihormati: `Retry-After` detik/HTTP-date
///   (parser index yang sama, lantai 1 menit, cap
///   7 hari) dicatat sebagai cooldown per host dan
///   panggilan berikutnya ke host itu ditolak nol
///   jaringan sampai waktunya lewat. Fetcher tidak
///   pernah retry otomatis: coba lagi hanya ketukan
///   eksplisit user berikutnya;
/// - satu fetch berjalan per instance; panggilan
///   konkuren ditolak jujur, tidak diantre diam-diam.
///
/// Entry diambil dan pin-nya diverifikasi lebih dulu
/// supaya pin tidak cocok tidak membuang unduhan
/// artefak; artefak lalu diverifikasi SHA-256 manifest.
/// Byte yang gagal cap/hash/pin/gate tidak pernah
/// diserahkan: hasil gagal adalah
/// [HutatsuPluginInstallFetchException] jujur tanpa URL
/// mentah, tanpa klaim bersih/terpasang.
library;

import 'dart:async';

import 'package:http/http.dart' as http;

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_index_fetch.dart';
import '../hutatsu_plugin_index_http_transport.dart';
import '../hutatsu_plugin_url.dart';
import '../install/hutatsu_plugin_install.dart';
import '../install/hutatsu_plugin_install_manager.dart';
import '../install/hutatsu_plugin_install_wiring.dart';

/// Transport byte komunitas: bentuk sama transport
/// index (GET, redirect tidak diikuti transport,
/// body aliran). Test menyuntikkan mock; produksi
/// memakai [hutatsuPluginIndexHttpTransport].
typedef HutatsuCommunityBytesTransport =
    HutatsuPluginIndexTransport;

/// Hop redirect maksimum per file (entry/artefak).
const int hutatsuCommunityBytesMaxRedirects = 3;

/// Deadline total bawaan entry+artefak+hop.
const Duration hutatsuCommunityBytesDefaultTimeout =
    Duration(seconds: 60);

/// Host cooldown 429 maksimum yang diingat; kelebihan
/// membuang yang paling cepat kedaluwarsa.
const int hutatsuCommunityBytesMaxCooldownHosts = 64;

class HutatsuCommunityBytesFetcher {
  HutatsuCommunityBytesFetcher({
    required HutatsuPluginGateContext Function()
    contextProvider,
    required bool Function() explicitTapGate,
    required HutatsuCommunityBytesTransport transport,
    bool Function()? purgeBlocked,
    DateTime Function()? now,
    Duration timeout = hutatsuCommunityBytesDefaultTimeout,
    int maxRedirects = hutatsuCommunityBytesMaxRedirects,
  }) : _contextProvider = contextProvider,
       _explicitTapGate = explicitTapGate,
       _transport = transport,
       _purgeBlocked = purgeBlocked ?? _neverPurgeBlocked,
       _now = now ?? DateTime.now,
       _timeout = timeout,
       _maxRedirects = maxRedirects {
    if (timeout <= Duration.zero) {
      throw ArgumentError.value(
        timeout,
        'timeout',
        'wajib positif',
      );
    }
    if (maxRedirects < 0 || maxRedirects > 10) {
      throw ArgumentError.value(
        maxRedirects,
        'maxRedirects',
        'wajib 0..10',
      );
    }
  }

  /// Fetcher produksi package:http: redirect mati di
  /// transport, hop divalidasi fetcher ini. [client]
  /// dimiliki pemanggil (umur aplikasi) dan tidak
  /// ditutup fetcher; tanpa client dibuat satu client
  /// umur instance ini.
  factory HutatsuCommunityBytesFetcher.production({
    required HutatsuPluginGateContext Function()
    contextProvider,
    required bool Function() explicitTapGate,
    bool Function()? purgeBlocked,
    http.Client? client,
    DateTime Function()? now,
  }) {
    return HutatsuCommunityBytesFetcher(
      contextProvider: contextProvider,
      explicitTapGate: explicitTapGate,
      transport: hutatsuPluginIndexHttpTransport(
        client ?? http.Client(),
      ),
      purgeBlocked: purgeBlocked,
      now: now,
    );
  }

  static bool _neverPurgeBlocked() => false;

  final HutatsuPluginGateContext Function()
  _contextProvider;
  final bool Function() _explicitTapGate;
  final HutatsuCommunityBytesTransport _transport;
  final bool Function() _purgeBlocked;
  final DateTime Function() _now;
  final Duration _timeout;
  final int _maxRedirects;

  bool _inFlight = false;
  final Map<String, DateTime> _cooldownUntil = {};

  /// Waktu host boleh dihubungi lagi sesudah 429,
  /// null bila tidak sedang cooldown. Untuk status
  /// jujur UI/host; bukan janji server menerima.
  DateTime? cooldownUntilFor(String host) {
    final until = _cooldownUntil[host.toLowerCase()];
    if (until == null || !_now().isBefore(until)) {
      return null;
    }
    return until;
  }

  Never _fail(String message) {
    throw HutatsuPluginInstallFetchException(message);
  }

  /// Gate segar lengkap; melempar = tertutup.
  void _requireGateOpen(
    HutatsuPluginCatalogCandidate candidate,
  ) {
    final bool explicit;
    final bool purge;
    final HutatsuPluginGateContext context;
    try {
      explicit = _explicitTapGate();
      purge = _purgeBlocked();
      context = _contextProvider();
    } catch (_) {
      _fail(
        'Keadaan profil tidak dapat dibaca; '
        'paket komunitas belum diambil.',
      );
    }
    if (!explicit) {
      _fail(
        'Paket komunitas hanya diambil sesudah '
        'ketukan pasang eksplisit; belum diambil.',
      );
    }
    if (purge ||
        !context.identityLoaded ||
        context.isKids ||
        context.isIncognito) {
      _fail(
        'Profil ini tidak boleh mengambil paket '
        'komunitas; belum diambil.',
      );
    }
    if (candidate.manifest.nsfw &&
        !context.adultToggle18) {
      _fail(
        'Paket komunitas 18+ butuh toggle 18+; '
        'belum diambil.',
      );
    }
    final sensitive =
        candidate.manifest.sensitiveCapabilities;
    if (!sensitive.every(
      context.approvedCapabilities.contains,
    )) {
      _fail(
        'Kemampuan sensitif paket komunitas belum '
        'disetujui eksplisit; belum diambil.',
      );
    }
  }

  Uri _requireCanonicalUrl(String raw, String label) {
    final canonical = hutatsuPluginCanonicalHttpsUrl(raw);
    // URL manifest wajib sudah kanonik persis (sama
    // tuntutan gate); bentuk lain ditolak, bukan
    // dinormalisasi diam-diam jadi tujuan lain.
    if (canonical == null || canonical != raw.trim()) {
      _fail(
        'Alamat $label paket komunitas tidak sah; '
        'belum diambil.',
      );
    }
    return Uri.parse(canonical);
  }

  void _requireNotCoolingDown(Uri url) {
    final until = cooldownUntilFor(url.host);
    if (until != null) {
      _fail(
        'Server paket komunitas meminta jeda '
        '(429); coba lagi sesudah '
        '${until.toUtc().toIso8601String()}. '
        'Belum diambil.',
      );
    }
  }

  void _recordRateLimit(Uri url, String? retryAfter) {
    final now = _now();
    final delay =
        hutatsuPluginIndexFetchRetryAfter(
          retryAfter,
          now,
        ) ??
        hutatsuPluginIndexFetchBackoff(0);
    _cooldownUntil.removeWhere(
      (_, until) => !now.isBefore(until),
    );
    if (_cooldownUntil.length >=
            hutatsuCommunityBytesMaxCooldownHosts &&
        !_cooldownUntil.containsKey(url.host)) {
      // Buang cooldown yang paling cepat kedaluwarsa
      // supaya peta host tidak tumbuh tanpa batas dari
      // redirect ke banyak host.
      String? earliestHost;
      DateTime? earliest;
      for (final entry in _cooldownUntil.entries) {
        if (earliest == null ||
            entry.value.isBefore(earliest)) {
          earliest = entry.value;
          earliestHost = entry.key;
        }
      }
      if (earliestHost != null) {
        _cooldownUntil.remove(earliestHost);
      }
    }
    final until = now.add(delay);
    final existing = _cooldownUntil[url.host];
    if (existing == null || until.isAfter(existing)) {
      _cooldownUntil[url.host] = until;
    }
  }

  // Deadline monotonik (Stopwatch), bukan jam dinding:
  // jam perangkat yang mundur tidak memperpanjang
  // pengambilan, jam maju tidak membunuhnya palsu.
  Duration _remaining(Stopwatch deadline) {
    final left = _timeout - deadline.elapsed;
    if (left <= Duration.zero) {
      _fail(
        'Pengambilan paket komunitas melewati batas '
        'waktu; belum diambil.',
      );
    }
    return left;
  }

  Future<List<int>> _readCapped(
    Stream<List<int>> body,
    int maxBytes,
    Stopwatch deadline,
    String label,
  ) async {
    final bytes = <int>[];
    final iterator = StreamIterator<List<int>>(body);
    try {
      while (true) {
        final bool hasNext;
        try {
          hasNext = await iterator.moveNext().timeout(
            _remaining(deadline),
          );
        } on HutatsuPluginInstallFetchException {
          rethrow;
        } on TimeoutException {
          _fail(
            'Pengambilan $label paket komunitas '
            'melewati batas waktu; belum diambil.',
          );
        } catch (_) {
          _fail(
            'Aliran $label paket komunitas terputus; '
            'belum diambil.',
          );
        }
        if (!hasNext) break;
        final chunk = iterator.current;
        // Cap ditegakkan sebelum chunk ditampung:
        // payload raksasa tidak pernah utuh di memori.
        if (chunk.length > maxBytes - bytes.length) {
          _fail(
            'Ukuran $label paket komunitas melebihi '
            'batas; belum diambil.',
          );
        }
        for (final byte in chunk) {
          if (byte < 0 || byte > 255) {
            _fail(
              'Byte $label paket komunitas tidak '
              'sah; belum diambil.',
            );
          }
        }
        bytes.addAll(chunk);
        _remaining(deadline);
      }
    } finally {
      // Pembatalan aliran yang menggantung tidak boleh
      // menahan verdict melewati deadline.
      try {
        await iterator.cancel().timeout(
          const Duration(seconds: 2),
        );
      } catch (_) {
        // Aliran ditinggalkan; verdict tetap dari atas.
      }
    }
    if (bytes.isEmpty) {
      _fail(
        'Isi $label paket komunitas kosong; '
        'belum diambil.',
      );
    }
    return bytes;
  }

  Future<void> _discardBody(Stream<List<int>> body) async {
    // Body redirect/429/gagal tidak dibaca isinya;
    // batalkan aliran supaya koneksi tidak digantung
    // payload yang tidak akan dipakai.
    try {
      await body
          .listen((_) {})
          .cancel()
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      // Pembatalan gagal tidak mengubah verdict gagal.
    }
  }

  Future<List<int>> _fetchFile(
    HutatsuPluginCatalogCandidate candidate, {
    required Uri initialUrl,
    required int maxBytes,
    required String label,
    required Stopwatch deadline,
  }) async {
    var url = initialUrl;
    final visited = <String>{url.toString()};
    for (var hop = 0; ; hop++) {
      _requireGateOpen(candidate);
      _requireNotCoolingDown(url);
      final HutatsuPluginIndexHttpResponse response;
      try {
        response = await _transport(url, const {
          'accept': 'application/octet-stream',
          // Identitas: tanpa kompresi supaya cap byte
          // dan Content-Length berarti byte yang sama;
          // server yang tetap mengompresi tetap kena
          // cap aliran sesudah dekompresi transport.
          'accept-encoding': 'identity',
        }).timeout(_remaining(deadline));
      } on HutatsuPluginInstallFetchException {
        rethrow;
      } on TimeoutException {
        _fail(
          'Pengambilan $label paket komunitas '
          'melewati batas waktu; belum diambil.',
        );
      } catch (_) {
        // Pesan mentah transport bisa memuat URL;
        // tidak diteruskan.
        _fail(
          'Server $label paket komunitas tidak '
          'terjangkau; belum diambil.',
        );
      }
      final status = response.statusCode;
      if (status == 429) {
        _recordRateLimit(
          url,
          response.header('retry-after'),
        );
        await _discardBody(response.body);
        _requireNotCoolingDown(url);
        _fail(
          'Server paket komunitas meminta jeda '
          '(429); belum diambil.',
        );
      }
      if (status == 301 ||
          status == 302 ||
          status == 303 ||
          status == 307 ||
          status == 308) {
        await _discardBody(response.body);
        if (hop >= _maxRedirects) {
          _fail(
            'Pengalihan $label paket komunitas '
            'terlalu banyak; belum diambil.',
          );
        }
        final location = response.header('location');
        if (location == null || location.trim().isEmpty) {
          _fail(
            'Pengalihan $label paket komunitas '
            'tanpa tujuan; belum diambil.',
          );
        }
        final Uri resolved;
        try {
          resolved = url.resolve(location.trim());
        } catch (_) {
          _fail(
            'Tujuan pengalihan $label paket '
            'komunitas tidak sah; belum diambil.',
          );
        }
        // Hop divalidasi persis URL manifest: HTTPS
        // kanonik bersih tanpa query/kredensial, bukan
        // privat/blacklist. Turun ke http, host
        // blacklist, dan URL bertanda tangan ber-query
        // semuanya berhenti di sini.
        final canonical = hutatsuPluginCanonicalHttpsUrl(
          resolved.toString(),
        );
        if (canonical == null) {
          _fail(
            'Tujuan pengalihan $label paket '
            'komunitas tidak sah; belum diambil.',
          );
        }
        if (!visited.add(canonical)) {
          _fail(
            'Pengalihan $label paket komunitas '
            'berputar; belum diambil.',
          );
        }
        url = Uri.parse(canonical);
        continue;
      }
      if (status != 200) {
        await _discardBody(response.body);
        _fail(
          'Server $label paket komunitas menjawab '
          '$status; belum diambil.',
        );
      }
      final declaredRaw = response.header(
        'content-length',
      );
      if (declaredRaw != null &&
          declaredRaw.trim().isNotEmpty) {
        final declared = int.tryParse(declaredRaw.trim());
        if (declared == null ||
            declared < 0 ||
            declared > maxBytes) {
          await _discardBody(response.body);
          _fail(
            'Ukuran $label paket komunitas yang '
            'dinyatakan server tidak sah atau '
            'melebihi batas; belum diambil.',
          );
        }
      }
      final bytes = await _readCapped(
        response.body,
        maxBytes,
        deadline,
        label,
      );
      // Profil bisa berubah selama aliran dibaca:
      // byte yang kembali sesudah gate tertutup
      // dibuang, tidak diserahkan.
      _requireGateOpen(candidate);
      return bytes;
    }
  }

  /// Ambil byte kandidat komunitas. Hanya sah dipanggil
  /// dari install wiring di dalam ketukan eksplisit
  /// (gerbang ketukan memeriksa); semua kegagalan
  /// melempar [HutatsuPluginInstallFetchException]
  /// jujur dan nol byte diserahkan.
  Future<HutatsuPluginInstallBytes> call(
    HutatsuPluginCatalogCandidate candidate,
  ) async {
    if (_inFlight) {
      _fail(
        'Pengambilan paket komunitas lain sedang '
        'berjalan; belum diambil.',
      );
    }
    if (!candidate.unverified) {
      _fail(
        'Kandidat resmi tidak diambil lewat jalur '
        'komunitas; belum diambil.',
      );
    }
    if (!hutatsuPluginIsSha256(
          candidate.entrySha256Pin,
        ) ||
        !hutatsuPluginIsSha256(
          candidate.manifest.sha256,
        )) {
      _fail(
        'Pin/hash paket komunitas rusak; '
        'belum diambil.',
      );
    }
    final entryUrl = _requireCanonicalUrl(
      candidate.manifest.entryUrl,
      'entry',
    );
    final artifactUrl = _requireCanonicalUrl(
      candidate.manifest.artifactUrl,
      'artefak',
    );
    if (entryUrl == artifactUrl) {
      _fail(
        'Alamat entry dan artefak paket komunitas '
        'sama; belum diambil.',
      );
    }
    _requireGateOpen(candidate);
    // Cooldown kedua host diperiksa sebelum jaringan
    // apa pun disentuh supaya tidak ada unduhan
    // separuh yang pasti gagal di file kedua.
    _requireNotCoolingDown(entryUrl);
    _requireNotCoolingDown(artifactUrl);

    _inFlight = true;
    try {
      final deadline = Stopwatch()..start();
      final entryBytes = await _fetchFile(
        candidate,
        initialUrl: entryUrl,
        maxBytes: hutatsuPluginInstallEntryMaxBytes,
        label: 'entry',
        deadline: deadline,
      );
      if (hutatsuPluginVerifyArtifact(
            bytes: entryBytes,
            expectedSha256: candidate.entrySha256Pin,
          ) !=
          HutatsuPluginHashVerdict.match) {
        _fail(
          'Pin entry paket komunitas tidak cocok; '
          'artefak tidak diambil dan belum '
          'terpasang.',
        );
      }
      final artifactBytes = await _fetchFile(
        candidate,
        initialUrl: artifactUrl,
        maxBytes: hutatsuPluginInstallArtifactMaxBytes,
        label: 'artefak',
        deadline: deadline,
      );
      if (hutatsuPluginVerifyArtifact(
            bytes: artifactBytes,
            expectedSha256: candidate.manifest.sha256,
          ) !=
          HutatsuPluginHashVerdict.match) {
        _fail(
          'Hash artefak paket komunitas tidak '
          'cocok; byte dibuang dan belum terpasang.',
        );
      }
      _requireGateOpen(candidate);
      return HutatsuPluginInstallBytes(
        artifactBytes: artifactBytes,
        entryBytes: entryBytes,
      );
    } finally {
      _inFlight = false;
    }
  }
}
