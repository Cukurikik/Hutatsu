/// Sumber katalog komunitas produksi Ekstensi Terkelola.
///
/// Memasok entri per ekosistem (Aniyomi/Mihon,
/// CloudStream, LNReader/Shosetsu, Hayase, Shiru, lain)
/// ke hub yang sudah ada lewat kontrak
/// [HutatsuCommunitySourceLoader]: satu instance per
/// ekosistem, didaftarkan pertama-menang di wiring
/// komunitas. Katalog diambil dari endpoint HTTPS
/// konfigurasi (produksi: origin publik aplikasi
/// sendiri, `ext-index/community/<slug>.json` lewat
/// PublicAssetResolver — pipeline yang menerbitkan;
/// belum terbit = fetch gagal jujur, bukan katalog
/// karangan dan bukan kosong seolah utuh).
///
/// Aturan fail-closed, di atas seam/wiring:
/// - gate Kids/incognito/identitas belum termuat/purge
///   diperiksa segar SEBELUM jaringan disentuh dan
///   SESUDAH byte kembali; tertutup = nol jaringan /
///   hasil dibuang, nol entri dan nol hitungan bocor
///   (pembaca gate melempar = tertutup);
/// - memuat katalog tidak pernah memasang/mengunduh
///   paket/menjalankan kode: hanya GET index katalog,
///   tanpa Authorization/Cookie/referer, redirect tidak
///   diikuti (3xx = gagal jujur, bukan pindah host);
/// - URL endpoint wajib HTTPS kanonik bersih tanpa
///   query/kredensial, bukan privat/blacklist — divalidasi
///   sebelum jaringan, endpoint rusak = gagal jujur;
/// - body dibatasi selama aliran dibaca (cap 1 MiB),
///   Content-Length di atas cap/rusak ditolak sebelum
///   body, deadline total monotonik anti slow-drip;
/// - 429 dihormati per host (Retry-After detik/HTTP-date
///   parser index yang sama, lantai 1 menit, cap 7 hari):
///   panggilan berikutnya ke host cooldown nol jaringan,
///   nol retry otomatis — coba lagi hanya muat eksplisit
///   pengguna berikutnya sesudah cooldown lewat;
/// - parser ketat: kunci duplikat/field kredensial/field
///   tak dikenal ditolak, schemaVersion + ekosistem wajib
///   persis ekosistem instance ini (label jalur tidak bisa
///   dipalsukan katalog), generatedAt ketat berzona,
///   tidak jauh di masa depan, tidak basi; manifest tiap
///   entri lewat parser manifest ketat yang sama, pin
///   entry wajib 64 hex kecil, status tanda
///   tangan/pindai/NSFW enum tertutup — struktural rusak
///   satu entri = seluruh muat gagal jujur (bukan katalog
///   parsial seolah utuh), sedangkan status semantik
///   (tanda tangan berubah, pindai menunggu, karantina)
///   diteruskan apa adanya untuk ditahan seam;
/// - kandidat selalu jalur komunitas belum terverifikasi
///   ([HutatsuPluginSource.communityVerified] tetap
///   channel komunitas manual belum terverifikasi; label
///   tidak pernah dicabut sumber ini), duplikat id
///   pertama menang, jumlah entri dibatasi;
/// - satu muat berjalan per instance; konkuren ditolak
///   jujur, tidak diantre diam-diam.
///
/// Kode arbitrer JS/Dart/native/DEX tidak dijalankan di
/// sini; byte paket tetap hanya diambil fetcher byte
/// sesudah ketukan eksplisit + dialog pengakuan.
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../public_assets/public_asset_resolver.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_index.dart';
import '../hutatsu_plugin_index_fetch.dart';
import '../hutatsu_plugin_index_http_transport.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import '../hutatsu_plugin_url.dart';
import '../install/hutatsu_plugin_install_wiring.dart';
import 'hutatsu_plugin_community_hub_seam.dart';
import 'hutatsu_plugin_community_wiring.dart';

/// Cap byte body katalog selama aliran dibaca.
const int hutatsuCommunityCatalogMaxBytes = 1024 * 1024;

/// Cap entri per katalog ekosistem sekali muat.
const int hutatsuCommunityCatalogMaxEntries = 500;

const int hutatsuCommunityCatalogSchemaVersion = 1;

/// Deadline total bawaan satu muat katalog.
const Duration hutatsuCommunityCatalogDefaultTimeout =
    Duration(seconds: 15);

/// Umur maksimum generatedAt katalog (selaras index).
const Duration hutatsuCommunityCatalogMaxAge =
    Duration(days: 30);

/// Slug endpoint produksi per ekosistem di origin publik.
String hutatsuCommunityCatalogSlug(
  HutatsuCommunityEcosystem ecosystem,
) => switch (ecosystem) {
  HutatsuCommunityEcosystem.aniyomiMihon => 'aniyomi-mihon',
  HutatsuCommunityEcosystem.cloudStream => 'cloudstream',
  HutatsuCommunityEcosystem.lnReaderShosetsu =>
    'lnreader-shosetsu',
  HutatsuCommunityEcosystem.hayase => 'hayase',
  HutatsuCommunityEcosystem.shiru => 'shiru',
  HutatsuCommunityEcosystem.other => 'other',
};

/// Endpoint katalog produksi satu ekosistem, atau null
/// bila origin publik belum terkonfigurasi (jujur belum
/// terhubung, tidak dikarang).
Uri? hutatsuCommunityCatalogProductionEndpoint(
  HutatsuCommunityEcosystem ecosystem, {
  PublicAssetResolver resolver = const PublicAssetResolver(),
}) {
  return resolver.assetUrl(
    'ext-index/community/'
    '${hutatsuCommunityCatalogSlug(ecosystem)}.json',
  );
}

/// Kegagalan muat katalog komunitas: pesan jujur tanpa
/// URL mentah, tanpa entri/hitungan bocor.
class HutatsuCommunityCatalogException implements Exception {
  const HutatsuCommunityCatalogException(this.message);
  final String message;
  @override
  String toString() => message;
}

class HutatsuCommunityCatalogSource {
  HutatsuCommunityCatalogSource({
    required this.ecosystem,
    required Uri endpoint,
    required HutatsuPluginGateContext Function()
    contextProvider,
    required HutatsuPluginIndexTransport transport,
    bool Function()? purgeBlocked,
    DateTime Function()? now,
    Duration timeout = hutatsuCommunityCatalogDefaultTimeout,
  }) : _endpoint = endpoint,
       _contextProvider = contextProvider,
       _transport = transport,
       _purgeBlocked = purgeBlocked ?? _neverPurgeBlocked,
       _now = now ?? DateTime.now,
       _timeout = timeout {
    if (timeout <= Duration.zero) {
      throw ArgumentError.value(
        timeout,
        'timeout',
        'wajib positif',
      );
    }
  }

  /// Sumber produksi package:http memakai klien umur
  /// aplikasi milik hub; redirect mati di transport.
  factory HutatsuCommunityCatalogSource.production({
    required HutatsuCommunityEcosystem ecosystem,
    required Uri endpoint,
    required HutatsuPluginGateContext Function()
    contextProvider,
    bool Function()? purgeBlocked,
    http.Client? client,
    DateTime Function()? now,
  }) {
    return HutatsuCommunityCatalogSource(
      ecosystem: ecosystem,
      endpoint: endpoint,
      contextProvider: contextProvider,
      purgeBlocked: purgeBlocked,
      transport: hutatsuPluginIndexHttpTransport(
        client ?? http.Client(),
      ),
      now: now,
    );
  }

  static bool _neverPurgeBlocked() => false;

  final HutatsuCommunityEcosystem ecosystem;
  final Uri _endpoint;
  final HutatsuPluginGateContext Function() _contextProvider;
  final HutatsuPluginIndexTransport _transport;
  final bool Function() _purgeBlocked;
  final DateTime Function() _now;
  final Duration _timeout;

  bool _inFlight = false;
  DateTime? _cooldownUntil;

  /// Loader untuk didaftarkan ke wiring komunitas.
  HutatsuCommunitySourceLoader get loader => load;

  /// Waktu endpoint boleh dihubungi lagi sesudah 429.
  DateTime? get cooldownUntil {
    final until = _cooldownUntil;
    if (until == null || !_now().isBefore(until)) return null;
    return until;
  }

  Never _fail(String message) {
    throw HutatsuCommunityCatalogException(message);
  }

  void _requireGateOpen() {
    final bool purge;
    final HutatsuPluginGateContext context;
    try {
      purge = _purgeBlocked();
      context = _contextProvider();
    } catch (_) {
      _fail('Katalog komunitas belum bisa dimuat.');
    }
    if (purge ||
        !context.identityLoaded ||
        context.isKids ||
        context.isIncognito) {
      _fail('Katalog komunitas belum bisa dimuat.');
    }
  }

  Future<List<HutatsuCommunityHubEntry>> load() async {
    _requireGateOpen();
    if (_inFlight) {
      _fail('Katalog komunitas sedang dimuat.');
    }
    final cooldown = cooldownUntil;
    if (cooldown != null) {
      _fail(
        'Katalog komunitas sedang menunggu batas server; '
        'coba lagi nanti.',
      );
    }
    final canonical = hutatsuExtACanonicalHttpsUrl(
      _endpoint.toString(),
    );
    if (canonical == null ||
        hutatsuPluginClassifyUrl(canonical) !=
            HutatsuPluginUrlClass.ok) {
      _fail('Katalog komunitas belum terhubung.');
    }
    final url = Uri.parse(canonical);
    _inFlight = true;
    final watch = Stopwatch()..start();
    try {
      final HutatsuPluginIndexHttpResponse response;
      try {
        response = await _transport(url, const {
          'accept': 'application/json',
          'accept-encoding': 'identity',
        }).timeout(_remaining(watch));
      } on TimeoutException {
        _fail('Katalog komunitas kehabisan waktu.');
      } catch (e) {
        if (e is HutatsuCommunityCatalogException) rethrow;
        _fail('Katalog komunitas gagal dimuat.');
      }
      if (response.statusCode == 429) {
        final delay =
            hutatsuPluginIndexFetchRetryAfter(
              response.header('retry-after'),
              _now(),
            ) ??
            hutatsuPluginIndexFetchBackoff(0);
        _cooldownUntil = _now().add(delay);
        await _drainQuietly(response.body);
        _fail(
          'Katalog komunitas sedang menunggu batas server; '
          'coba lagi nanti.',
        );
      }
      if (response.statusCode != 200) {
        await _drainQuietly(response.body);
        _fail('Katalog komunitas gagal dimuat.');
      }
      final lengthRaw = response.header('content-length');
      if (lengthRaw != null) {
        final length = int.tryParse(lengthRaw.trim());
        if (length == null ||
            length < 0 ||
            length > hutatsuCommunityCatalogMaxBytes) {
          await _drainQuietly(response.body);
          _fail('Katalog komunitas gagal dimuat.');
        }
      }
      final bytes = await _readCapped(response.body, watch);
      // Gate sesudah hasil kembali: flip Kids/incognito/
      // purge di tengah muat membuang katalog utuh.
      _requireGateOpen();
      return _parse(bytes);
    } finally {
      _inFlight = false;
    }
  }

  Duration _remaining(Stopwatch watch) {
    final left = _timeout - watch.elapsed;
    if (left <= Duration.zero) {
      _fail('Katalog komunitas kehabisan waktu.');
    }
    return left;
  }

  Future<void> _drainQuietly(Stream<List<int>> body) async {
    try {
      await body
          .listen((_) {})
          .cancel()
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      // Verdict gagal tidak ditahan pembatalan aliran.
    }
  }

  Future<List<int>> _readCapped(
    Stream<List<int>> body,
    Stopwatch watch,
  ) async {
    final bytes = <int>[];
    final completer = Completer<List<int>>();
    late final StreamSubscription<List<int>> sub;
    Timer? timer;
    void finishError(String message) {
      timer?.cancel();
      unawaited(
        sub.cancel().timeout(
          const Duration(seconds: 2),
          onTimeout: () {},
        ),
      );
      if (!completer.isCompleted) {
        completer.completeError(
          HutatsuCommunityCatalogException(message),
        );
      }
    }

    timer = Timer(_remaining(watch), () {
      finishError('Katalog komunitas kehabisan waktu.');
    });
    sub = body.listen(
      (chunk) {
        if (completer.isCompleted) return;
        bytes.addAll(chunk);
        if (bytes.length > hutatsuCommunityCatalogMaxBytes) {
          finishError('Katalog komunitas gagal dimuat.');
        }
      },
      onError: (_) {
        finishError('Katalog komunitas gagal dimuat.');
      },
      onDone: () {
        timer?.cancel();
        if (!completer.isCompleted) {
          completer.complete(bytes);
        }
      },
      cancelOnError: true,
    );
    return completer.future;
  }

  List<HutatsuCommunityHubEntry> _parse(List<int> bytes) {
    Never bad() => _fail('Katalog komunitas gagal dimuat.');
    if (bytes.isEmpty) bad();
    final String raw;
    try {
      raw = utf8.decode(bytes);
    } on FormatException {
      bad();
    }
    if (hutatsuPluginScanJsonKeys(raw) !=
        HutatsuPluginJsonKeyScan.ok) {
      bad();
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      bad();
    }
    if (decoded is! Map<String, dynamic>) bad();
    // Field kredensial diperiksa per entri di
    // _parseEntry (pin entry sah bukan kredensial);
    // field tingkat atas sudah persis tertutup.
    const fields = {
      'schemaVersion',
      'ecosystem',
      'generatedAt',
      'entries',
    };
    if (decoded.length != fields.length ||
        !decoded.keys.every(fields.contains)) {
      bad();
    }
    if (decoded['schemaVersion'] !=
        hutatsuCommunityCatalogSchemaVersion) {
      bad();
    }
    if (decoded['ecosystem'] != ecosystem.name) bad();
    final generatedRaw = decoded['generatedAt'];
    if (generatedRaw is! String) bad();
    final generatedAt = hutatsuPluginParseStrictDateTime(
      generatedRaw,
    );
    if (generatedAt == null) bad();
    final now = _now();
    if (generatedAt.isAfter(
          now.add(hutatsuPluginIndexMaxFutureSkew),
        ) ||
        generatedAt.isBefore(
          now.subtract(hutatsuCommunityCatalogMaxAge),
        )) {
      bad();
    }
    final rawEntries = decoded['entries'];
    if (rawEntries is! List ||
        rawEntries.length > hutatsuCommunityCatalogMaxEntries) {
      bad();
    }
    final entries = <HutatsuCommunityHubEntry>[];
    final seenIds = <String>{};
    for (final rawEntry in rawEntries) {
      final entry = _parseEntry(rawEntry);
      // Duplikat id pertama menang.
      if (seenIds.add(entry.id)) entries.add(entry);
    }
    return List.unmodifiable(entries);
  }

  HutatsuCommunityHubEntry _parseEntry(Object? rawEntry) {
    Never bad() => _fail('Katalog komunitas gagal dimuat.');
    if (rawEntry is! Map<String, dynamic>) bad();
    const fields = {
      'manifest',
      'entrySha256Pin',
      'signerStatus',
      'signerFingerprint',
      'scanStatus',
      'nsfwDeclaration',
      'quarantineUntil',
    };
    const required = {
      'manifest',
      'entrySha256Pin',
      'signerStatus',
      'scanStatus',
      'nsfwDeclaration',
    };
    if (!rawEntry.keys.every(fields.contains) ||
        !required.every(rawEntry.containsKey)) {
      bad();
    }
    final credentialScan = Map<String, dynamic>.of(rawEntry)
      ..remove('entrySha256Pin');
    if (hutatsuPluginHasCredentialField(credentialScan)) {
      bad();
    }
    final rawManifest = rawEntry['manifest'];
    if (rawManifest is! Map<String, dynamic>) bad();
    final manifestResult = hutatsuPluginManifestFromMap(
      rawManifest,
    );
    final manifest = manifestResult.manifest;
    if (manifest == null) bad();
    final pin = rawEntry['entrySha256Pin'];
    if (pin is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(pin) ||
        pin != manifest.entrySha256) {
      bad();
    }
    final signerStatus = _enumByName(
      HutatsuCommunitySignerStatus.values,
      rawEntry['signerStatus'],
    );
    final scanStatus = _enumByName(
      HutatsuCommunityScanStatus.values,
      rawEntry['scanStatus'],
    );
    final nsfwDeclaration = _enumByName(
      HutatsuCommunityNsfwDeclaration.values,
      rawEntry['nsfwDeclaration'],
    );
    if (signerStatus == null ||
        scanStatus == null ||
        nsfwDeclaration == null) {
      bad();
    }
    final fingerprint = rawEntry['signerFingerprint'];
    if (fingerprint != null &&
        (fingerprint is! String ||
            fingerprint.isEmpty ||
            fingerprint.length > 128 ||
            fingerprint.trim() != fingerprint ||
            fingerprint.contains(RegExp(r'\s')))) {
      bad();
    }
    DateTime? quarantineUntil;
    final quarantineRaw = rawEntry['quarantineUntil'];
    if (quarantineRaw != null) {
      if (quarantineRaw is! String) bad();
      quarantineUntil = hutatsuPluginParseStrictDateTime(
        quarantineRaw,
      );
      if (quarantineUntil == null) bad();
    }
    return HutatsuCommunityHubEntry(
      candidate: HutatsuPluginCatalogCandidate(
        manifest: manifest,
        // Selalu jalur komunitas belum terverifikasi;
        // katalog tidak bisa mengklaim resmi.
        source: HutatsuPluginSource.communityVerified,
        entrySha256Pin: pin,
      ),
      ecosystem: ecosystem,
      signerStatus: signerStatus,
      signerFingerprint: fingerprint as String?,
      scanStatus: scanStatus,
      nsfwDeclaration: nsfwDeclaration,
      quarantineUntil: quarantineUntil,
    );
  }

  T? _enumByName<T extends Enum>(List<T> values, Object? raw) {
    if (raw is! String) return null;
    for (final value in values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}
