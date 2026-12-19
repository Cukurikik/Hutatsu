/// Interpreter produksi deklaratif Ekstensi Terkelola:
/// menyambungkan seam executor/sandbox deklaratif yang
/// sudah PASS (executor host + registry interpreter +
/// transport Dio terisolasi) ke penafsir host nyata.
///
/// Yang ditafsirkan HANYA data deklaratif: byte respons
/// JSON ketat dari fetch ter-proxy host, dipetakan ke
/// item katalog immutable. Kode pihak ketiga arbitrer
/// (JS/Dart/native/DEX komunitas) TIDAK dijalankan di
/// sini dalam bentuk apa pun — runtime non-deklaratif
/// tetap gerbang owner Tahap 4 yang belum dibuka, dan
/// tidak ada refleksi/pemuatan dinamis/registrasi dari
/// manifest/index/entry: interpreter di bawah adalah
/// fungsi host terkompilasi yang didaftarkan kode host.
///
/// Urutan pertahanan berlapis (host tetap pintu utama):
/// executor host memeriksa konteks profil segar
/// (Kids/incognito/identitas belum termuat/NSFW
/// fail-closed), capability gate, pin `entrySha256`,
/// pilihan eksplisit + karantina komunitas, deskriptor
/// registry, dan kuota runtime (timeout/cap respons/
/// rate/konkurensi) SEBELUM fetch dan sebelum
/// interpreter dipanggil, lalu memeriksa ulang konteks
/// sesudah fetch. Interpreter ini memeriksa ulang
/// invarian rencana yang bisa ia lihat (pin cocok
/// sebelum byte respons di-parse, hook terdeklarasi di
/// manifest DAN entry, pendamping `networkFetch`,
/// opt-in profil, komunitas hanya pilihan eksplisit)
/// supaya pemanggilan langsung yang melewati host
/// tetap fail-closed, bukan jalan pintas.
///
/// Resmi otomatis hanya dari index terverifikasi dan
/// komunitas hanya pilihan eksplisit pengguna + label
/// belum terverifikasi adalah klaim install manager/
/// index yang dibawa rencana; interpreter tidak
/// membuktikan provenance, tetapi menolak rencana
/// komunitas tanpa pilihan eksplisit/catatan karantina
/// dan meneruskan label belum terverifikasi pada hasil.
library;

import 'dart:convert';

import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import '../hutatsu_plugin_url.dart';
import '../runtime_quota/hutatsu_plugin_runtime_quota.dart';
import 'hutatsu_plugin_executor_dio_transport.dart';
import 'hutatsu_plugin_executor_host.dart';
import 'hutatsu_plugin_interpreter_registry.dart';

/// Hook yang punya interpreter produksi deklaratif.
/// Hook lain jujur `unsupportedHook` di executor host:
/// playback/mediaResolve/sync/tracker/backup/kebijakan
/// punya kontrak planner sendiri dan tidak ditafsirkan
/// dari respons katalog generik ini.
const Set<HutatsuPluginCapability>
    hutatsuProductionInterpreterHooks = {
  HutatsuPluginCapability.catalogProvide,
  HutatsuPluginCapability.searchProvide,
  HutatsuPluginCapability.metadataProvide,
  HutatsuPluginCapability.chapterProvide,
  HutatsuPluginCapability.pageProvide,
  HutatsuPluginCapability.subtitleProvide,
};

/// Cap item yang dikembalikan satu invokasi.
const int hutatsuProductionMaxItems = 200;

/// Cap entri respons yang dipindai; selebihnya
/// dinyatakan `truncated`, tidak diproses diam-diam.
const int hutatsuProductionMaxScannedItems = 1000;

enum HutatsuProductionInterpreterErrorKind {
  invalidPlan,
  invalidParameters,
  invalidResponse,
}

/// Galat interpreter tersanitasi: enum + pesan tetap,
/// tidak pernah membawa judul/query/URL/isi respons.
class HutatsuProductionInterpreterException
    implements Exception {
  const HutatsuProductionInterpreterException(this.kind);

  final HutatsuProductionInterpreterErrorKind kind;

  String get messageId => switch (kind) {
        HutatsuProductionInterpreterErrorKind.invalidPlan =>
          'Rencana operasi ekstensi tidak sah.',
        HutatsuProductionInterpreterErrorKind
            .invalidParameters =>
          'Parameter operasi ekstensi tidak sah.',
        HutatsuProductionInterpreterErrorKind
            .invalidResponse =>
          'Respons ekstensi tidak sah.',
      };

  @override
  String toString() =>
      'HutatsuProductionInterpreterException($kind): '
      '$messageId';
}

/// Satu item katalog deklaratif immutable hasil
/// penafsiran host. URL sudah HTTPS kanonik bersih
/// (bukan blacklist/kredensial); cover tidak bersih
/// menjadi null, URL item tidak bersih membuang item.
class HutatsuDeclarativeCatalogItem {
  const HutatsuDeclarativeCatalogItem({
    required this.id,
    required this.title,
    this.coverUrl,
    this.url,
    this.nsfw = false,
    this.number,
    this.language,
  });

  /// Id buram dari sumber: host tidak boleh
  /// menafsirkannya sebagai URL/jalur/perintah.
  final String id;
  final String title;
  final String? coverUrl;
  final String? url;
  final bool nsfw;

  /// Nomor episode/bab/halaman bila dinyatakan sumber.
  final num? number;

  /// Kode bahasa subtitle/metadata bila dinyatakan.
  final String? language;
}

/// Hasil penafsiran satu invokasi deklaratif.
class HutatsuDeclarativeCatalogResult {
  HutatsuDeclarativeCatalogResult({
    required this.hook,
    required List<HutatsuDeclarativeCatalogItem> items,
    required this.droppedCount,
    required this.truncated,
    required this.hasNext,
    required this.unverifiedCommunityLabel,
  }) : items = List.unmodifiable(items);

  final HutatsuPluginCapability hook;
  final List<HutatsuDeclarativeCatalogItem> items;

  /// Item yang dibuang jujur (tidak sah/duplikat/NSFW
  /// tanpa rencana dewasa) di antara entri terpindai.
  final int droppedCount;

  /// True bila respons punya entri melebihi cap pindai/
  /// cap item sehingga hasil bukan daftar utuh.
  final bool truncated;
  final bool hasNext;

  /// True untuk komunitas: UI wajib label belum
  /// terverifikasi.
  final bool unverifiedCommunityLabel;
}

final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');
final RegExp _languagePattern =
    RegExp(r'^[a-z]{2,3}(-[A-Za-z]{2,4})?$');

bool _cleanText(String value, int maxLength) {
  if (value.isEmpty || value.length > maxLength) {
    return false;
  }
  if (value.trim() != value) return false;
  for (var i = 0; i < value.length; i++) {
    final unit = value.codeUnitAt(i);
    if (unit >= 0xd800 && unit <= 0xdbff) {
      if (i + 1 >= value.length) return false;
      final low = value.codeUnitAt(i + 1);
      if (low < 0xdc00 || low > 0xdfff) return false;
      i++;
      continue;
    }
    if (unit < 0x20 ||
        unit == 0x7f ||
        (unit >= 0x202a && unit <= 0x202e) ||
        (unit >= 0x2066 && unit <= 0x2069) ||
        unit == 0x200b ||
        unit == 0xfeff ||
        (unit >= 0xdc00 && unit <= 0xdfff)) {
      return false;
    }
  }
  return true;
}

Never _fail(HutatsuProductionInterpreterErrorKind kind) =>
    throw HutatsuProductionInterpreterException(kind);

/// Parameter tertutup per hook: kunci tak dikenal,
/// tipe salah, atau nilai di luar batas ditolak
/// sebelum respons di-parse.
void _validateParameters(HutatsuExecutorHostPlan plan) {
  final params = plan.parameters;
  bool pageOk(Object? value) =>
      value == null ||
      (value is int && value >= 1 && value <= 1000);
  bool idOk(Object? value) =>
      value is String &&
      _cleanText(value, 512) &&
      !value.contains(RegExp(r'\s'));
  final ok = switch (plan.hook) {
    HutatsuPluginCapability.catalogProvide =>
      params.keys.every((k) => k == 'page') &&
          pageOk(params['page']),
    HutatsuPluginCapability.searchProvide =>
      params.keys.every((k) => k == 'query' || k == 'page') &&
          params['query'] is String &&
          _cleanText(params['query']! as String, 200) &&
          pageOk(params['page']),
    HutatsuPluginCapability.metadataProvide ||
    HutatsuPluginCapability.chapterProvide ||
    HutatsuPluginCapability.subtitleProvide =>
      params.length == 1 && idOk(params['id']),
    HutatsuPluginCapability.pageProvide =>
      params.keys.every((k) => k == 'id' || k == 'page') &&
          idOk(params['id']) &&
          pageOk(params['page']),
    _ => false,
  };
  if (!ok) {
    _fail(
      HutatsuProductionInterpreterErrorKind.invalidParameters,
    );
  }
}

/// Invarian rencana diperiksa ulang sebelum parse:
/// pin `entrySha256` cocok (hash diverifikasi host
/// sebelum entry dipercaya; di sini pin vs aktual
/// wajib sama persis sebelum byte respons ditafsirkan),
/// hook+pendamping terdeklarasi manifest DAN entry,
/// opt-in profil, fetch ada, komunitas eksplisit +
/// catatan karantina ada (waktu karantina ditegakkan
/// host dengan jam monotoniknya).
void _validatePlan(
  HutatsuPluginCapability hook,
  HutatsuExecutorHostPlan plan,
) {
  final manifestHooks = plan.manifest.capabilities.toSet();
  final ok = plan.hook == hook &&
      hutatsuProductionInterpreterHooks.contains(hook) &&
      plan.enabledForProfile &&
      _sha256Pattern.hasMatch(plan.entrySha256Pin) &&
      plan.entrySha256Pin == plan.entrySha256Actual &&
      (!plan.manifest.nsfw || plan.contentIsAdult) &&
      manifestHooks.contains(hook) &&
      manifestHooks
          .contains(HutatsuPluginCapability.networkFetch) &&
      plan.declaredEntryHooks.contains(hook) &&
      plan.declaredEntryHooks
          .contains(HutatsuPluginCapability.networkFetch) &&
      plan.companionHooks
          .contains(HutatsuPluginCapability.networkFetch) &&
      plan.fetchUrl != null &&
      (!plan.isCommunityUnverified ||
          (plan.communityExplicitlySelected &&
              plan.quarantineUntilMs != null));
  if (!ok) {
    _fail(HutatsuProductionInterpreterErrorKind.invalidPlan);
  }
}

HutatsuDeclarativeCatalogItem? _parseItem(
  Object? raw,
  HutatsuExecutorHostPlan plan,
  Set<String> seenIds,
) {
  if (raw is! Map<String, dynamic>) return null;
  const fields = {
    'id',
    'title',
    'coverUrl',
    'url',
    'nsfw',
    'number',
    'language',
  };
  if (!raw.keys.every(fields.contains)) return null;
  final id = raw['id'];
  final title = raw['title'];
  if (id is! String ||
      !_cleanText(id, 512) ||
      id.contains(RegExp(r'\s')) ||
      seenIds.contains(id)) {
    return null;
  }
  if (title is! String || !_cleanText(title, 300)) {
    return null;
  }
  // NSFW non-boolean fail-closed; item dewasa dibuang
  // bila rencana bukan rencana dewasa (gate toggle
  // 18+/Kids/incognito tetap milik host, lebih dulu).
  final nsfwRaw = raw['nsfw'];
  if (nsfwRaw != null && nsfwRaw is! bool) return null;
  final nsfw = nsfwRaw == true;
  if (nsfw && !plan.contentIsAdult) return null;
  String? cleanUrl(Object? value) {
    if (value is! String || value.length > 2048) {
      return null;
    }
    return hutatsuPluginCanonicalHttpsUrl(
      value,
      role: HutatsuPluginUrlRole.homepage,
    );
  }

  String? url;
  if (raw.containsKey('url')) {
    url = cleanUrl(raw['url']);
    if (url == null) return null;
  }
  final coverUrl =
      raw.containsKey('coverUrl') ? cleanUrl(raw['coverUrl']) : null;
  num? number;
  if (raw.containsKey('number')) {
    final value = raw['number'];
    if (value is! num ||
        !value.isFinite ||
        value < 0 ||
        value > 100000) {
      return null;
    }
    number = value;
  }
  String? language;
  if (raw.containsKey('language')) {
    final value = raw['language'];
    if (value is! String || !_languagePattern.hasMatch(value)) {
      return null;
    }
    language = value;
  }
  // Id hanya ditandai terlihat sesudah seluruh item
  // sah: item rusak tidak boleh meracuni id yang sama
  // untuk item sah berikutnya.
  seenIds.add(id);
  return HutatsuDeclarativeCatalogItem(
    id: id,
    title: title,
    coverUrl: coverUrl,
    url: url,
    nsfw: nsfw,
    number: number,
    language: language,
  );
}

/// Interpreter produksi sinkron: data deklaratif saja,
/// tanpa I/O sendiri (fetch milik host terkuota).
typedef HutatsuProductionInterpreter
    = HutatsuDeclarativeCatalogResult Function(
  HutatsuExecutorHostInvocation invocation,
);

/// Interpreter host satu hook deklaratif. Dipakai lewat
/// [hutatsuProductionInterpreterRegistry]; pemanggilan
/// langsung tetap fail-closed lewat [_validatePlan].
HutatsuProductionInterpreter hutatsuProductionInterpreter(
  HutatsuPluginCapability hook,
) {
  if (!hutatsuProductionInterpreterHooks.contains(hook)) {
    throw ArgumentError.value(
      hook,
      'hook',
      'hook tanpa interpreter produksi deklaratif',
    );
  }
  return (invocation) {
    final plan = invocation.plan;
    _validatePlan(hook, plan);
    _validateParameters(plan);
    final bytes = invocation.responseBytes;
    if (bytes.isEmpty ||
        bytes.length > hutatsuExecutorHostMaxFetchBytes) {
      _fail(
        HutatsuProductionInterpreterErrorKind.invalidResponse,
      );
    }
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      _fail(
        HutatsuProductionInterpreterErrorKind.invalidResponse,
      );
    }
    if (text.startsWith('\ufeff') ||
        hutatsuPluginScanJsonKeys(text) !=
            HutatsuPluginJsonKeyScan.ok) {
      _fail(
        HutatsuProductionInterpreterErrorKind.invalidResponse,
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      _fail(
        HutatsuProductionInterpreterErrorKind.invalidResponse,
      );
    }
    if (decoded is! Map<String, dynamic> ||
        hutatsuPluginHasCredentialField(decoded) ||
        !decoded.keys.every(
          (k) => k == 'items' || k == 'hasNext',
        )) {
      _fail(
        HutatsuProductionInterpreterErrorKind.invalidResponse,
      );
    }
    final rawItems = decoded['items'];
    final hasNextRaw = decoded['hasNext'];
    if (rawItems is! List<dynamic> ||
        (hasNextRaw != null && hasNextRaw is! bool)) {
      _fail(
        HutatsuProductionInterpreterErrorKind.invalidResponse,
      );
    }
    final items = <HutatsuDeclarativeCatalogItem>[];
    final seenIds = <String>{};
    var dropped = 0;
    var scanned = 0;
    for (final raw in rawItems) {
      if (scanned >= hutatsuProductionMaxScannedItems ||
          items.length >= hutatsuProductionMaxItems) {
        break;
      }
      scanned++;
      final item = _parseItem(raw, plan, seenIds);
      if (item == null) {
        dropped++;
      } else {
        items.add(item);
      }
    }
    return HutatsuDeclarativeCatalogResult(
      hook: hook,
      items: items,
      droppedCount: dropped,
      truncated: scanned < rawItems.length,
      hasNext: hasNextRaw == true,
      unverifiedCommunityLabel: plan.isCommunityUnverified,
    );
  };
}

int _maxParametersFor(HutatsuPluginCapability hook) =>
    switch (hook) {
      HutatsuPluginCapability.searchProvide ||
      HutatsuPluginCapability.pageProvide =>
        2,
      _ => 1,
    };

/// Registry produksi: interpreter host terdaftar per
/// hook deklaratif dengan deskriptor yang hanya
/// memperketat (fetch wajib + pendamping
/// `networkFetch`, cap parameter per hook). Konten
/// dewasa boleh hanya karena gate host (toggle 18+/
/// Kids/incognito/NSFW) memeriksa lebih dulu dan
/// interpreter membuang item NSFW pada rencana
/// non-dewasa. Registry dibekukan executor host.
HutatsuInterpreterRegistry
    hutatsuProductionInterpreterRegistry() {
  final registry = HutatsuInterpreterRegistry();
  for (final hook in hutatsuProductionInterpreterHooks) {
    final result = registry.register(
      HutatsuInterpreterDescriptor(
        hook: hook,
        fetchMode: HutatsuInterpreterFetchMode.required,
        requiredCompanions: const {
          HutatsuPluginCapability.networkFetch,
        },
        maxParameters: _maxParametersFor(hook),
        allowsAdultContent: true,
      ),
      hutatsuProductionInterpreter(hook),
    );
    if (result != HutatsuInterpreterRegisterResult.registered) {
      // Galat pemrogram host: permukaan produksi tidak
      // boleh diam-diam kehilangan hook.
      throw StateError(
        'registrasi interpreter produksi gagal: $result',
      );
    }
  }
  return registry;
}

/// Host executor produksi satu pintu untuk pemanggil
/// aplikasi: registry interpreter produksi + transport
/// Dio terisolasi (tanpa kredensial aplikasi) sebagai
/// bawaan. [transport] hanya diganti test/fake;
/// [contextProvider] wajib penyedia konteks profil
/// segar aplikasi (Kids/incognito/identitas/toggle/
/// persetujuan) — tanpa itu host tidak dibuat.
HutatsuExecutorHost hutatsuProductionExecutorHost({
  required HutatsuPluginGateContext Function() contextProvider,
  HutatsuExecutorHostTransport? transport,
  HutatsuRuntimeQuotaGuard? quotaGuard,
  HutatsuRuntimeQuotaPolicy policy =
      const HutatsuRuntimeQuotaPolicy(),
  int Function()? nowMs,
}) {
  return HutatsuExecutorHost(
    contextProvider: contextProvider,
    transport: transport ?? hutatsuExecutorDioTransport(),
    interpreterRegistry:
        hutatsuProductionInterpreterRegistry(),
    quotaGuard: quotaGuard,
    policy: policy,
    nowMs: nowMs,
  );
}
