/// Pemanggil UI interpreter deklaratif Ekstensi
/// Terkelola: satu pintu layar aplikasi menuju
/// executor host produksi.
///
/// Layar tidak pernah membuat rencana mentah, tidak
/// pernah mengetik URL fetch, dan tidak pernah
/// menjalankan kode ekstensi: layar menyerahkan
/// record install terverifikasi (manifest, hook entry
/// terdeklarasi, pin `entrySha256`, provenance,
/// opt-in profil, consent binding, karantina
/// komunitas, template endpoint dari entry
/// terverifikasi) plus permintaan katalog/pencarian/
/// metadata/bab/halaman/subtitle, lalu pemanggil ini
/// membangun rencana immutable dan menyerahkannya ke
/// [HutatsuExecutorHost] produksi. Seluruh gate yang
/// sudah PASS tetap di host: Kids/incognito/identitas
/// belum termuat/NSFW fail-closed, pin sebelum hook
/// entry dipercaya, komunitas hanya pilihan eksplisit
/// + karantina + label belum terverifikasi, resmi
/// otomatis hanya klaim index terverifikasi install
/// manager, kuota runtime, fetch ter-proxy ter-cap
/// host persis manifest, dan interpreter host
/// deklaratif. Kode pihak ketiga arbitrer
/// (JS/Dart/native/DEX komunitas) tidak dijalankan di
/// sini dalam bentuk apa pun; gerbang owner Tahap 4
/// tidak dibuka.
///
/// Template endpoint adalah data entry terverifikasi,
/// bukan masukan pengguna: placeholder tertutup
/// `{query}`/`{id}`/`{page}` saja, nilai selalu
/// di-encode komponen URI, placeholder tak dikenal/
/// dobel/kurung rusak ditolak sebelum host dipanggil
/// (tanpa fetch, tanpa konsumsi kuota). Host tetap
/// memeriksa target fetch persis host manifest,
/// HTTPS kanonik, tanpa kredensial/redirect.
///
/// Keadaan UI jujur dan hemat bocor: status enum +
/// pesan Indonesia tetap dari host + item hasil +
/// hitungan dibuang/terpotong/hasNext + label belum
/// terverifikasi + sisa tunggu. Query/id permintaan
/// tidak pernah masuk keadaan yang diekspos; hanya
/// disimpan privat untuk retry/halaman berikut dan
/// dibersihkan saat dispose/reset. Permintaan baru
/// menggantikan yang berjalan (generasi): hasil basi
/// tidak pernah menimpa keadaan layar.
library;

import '../runtime_quota/hutatsu_plugin_runtime_quota.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_executor_host.dart';
import 'hutatsu_plugin_production_interpreters.dart';

/// Cap panjang query pencarian dari UI, sama dengan
/// cap parameter interpreter produksi.
const int hutatsuDeclarativeUiMaxQueryLength = 200;

/// Cap panjang id buram dari UI, sama dengan cap
/// parameter interpreter produksi.
const int hutatsuDeclarativeUiMaxIdLength = 512;

/// Cap nomor halaman dari UI, sama dengan cap
/// parameter interpreter produksi.
const int hutatsuDeclarativeUiMaxPage = 1000;

/// Record install terverifikasi yang diserahkan
/// lapisan aplikasi (install manager/index) ke UI.
/// Semua set/map disalin defensif; mutasi asal
/// sesudah record dibuat tidak mengubah yang
/// diverifikasi gate/kuota.
class HutatsuDeclarativeUiRecord {
  HutatsuDeclarativeUiRecord({
    required this.manifest,
    required Set<HutatsuPluginCapability> declaredEntryHooks,
    required this.entrySha256Pin,
    required this.entrySha256Actual,
    required this.enabledForProfile,
    required this.provenance,
    required Map<HutatsuPluginCapability, String>
        endpointTemplates,
    this.consentBinding,
    this.communityExplicitlySelected = false,
    this.quarantineUntilWallClockMs,
  })  : declaredEntryHooks =
            Set.unmodifiable(declaredEntryHooks),
        endpointTemplates =
            Map.unmodifiable(endpointTemplates);

  final HutatsuPluginManifest manifest;

  /// Hook entry deklaratif yang byte-nya menghasilkan
  /// [entrySha256Actual]; pin diperiksa gate host
  /// sebelum daftar ini dipercaya.
  final Set<HutatsuPluginCapability> declaredEntryHooks;

  /// Pin `entrySha256` dari index/manifest
  /// terverifikasi (anti-TOFU), bukan hash unduhan.
  final String entrySha256Pin;
  final String entrySha256Actual;

  /// Opt-in eksplisit per profil; terpasang saja
  /// tidak cukup.
  final bool enabledForProfile;

  /// Resmi terkelola otomatis vs komunitas manual
  /// belum terverifikasi (klaim install manager).
  final HutatsuExtensionProvenance provenance;

  /// Template endpoint per hook dari entry
  /// terverifikasi. Bukan masukan pengguna; hook
  /// tanpa template tidak bisa dipanggil UI.
  final Map<HutatsuPluginCapability, String>
      endpointTemplates;

  final HutatsuPluginConsentBinding? consentBinding;

  /// Komunitas hanya jalan atas pilihan eksplisit
  /// pengguna; resmi terkelola tidak membutuhkannya.
  final bool communityExplicitlySelected;

  /// Akhir karantina komunitas dalam wall-clock ms
  /// install manager. Pemanggil mengonversinya ke
  /// jam monotonik host saat rencana dibuat.
  /// Komunitas tanpa catatan (null) diteruskan null:
  /// host menahan fail-closed.
  final int? quarantineUntilWallClockMs;

  bool get isCommunityUnverified =>
      provenance ==
      HutatsuExtensionProvenance.communityUnverified;

  /// Hook deklaratif yang benar-benar bisa dipanggil
  /// dari record ini: punya interpreter produksi,
  /// terdeklarasi manifest DAN entry, dan punya
  /// template endpoint. Urutan enum stabil untuk UI.
  List<HutatsuPluginCapability> get callableHooks {
    final manifestHooks = manifest.capabilities.toSet();
    return [
      for (final hook in HutatsuPluginCapability.values)
        if (hutatsuProductionInterpreterHooks
                .contains(hook) &&
            manifestHooks.contains(hook) &&
            declaredEntryHooks.contains(hook) &&
            endpointTemplates.containsKey(hook))
          hook,
    ];
  }
}

enum HutatsuDeclarativeUiPhase {
  idle,
  loading,
  ready,
  blocked,
  failed,
  disposed,
}

/// Keadaan layar deklaratif. Tidak membawa query,
/// id permintaan, URL, token, atau kredensial.
class HutatsuDeclarativeUiState {
  HutatsuDeclarativeUiState({
    required this.phase,
    this.hook,
    List<HutatsuDeclarativeCatalogItem> items = const [],
    this.droppedCount = 0,
    this.truncated = false,
    this.hasNext = false,
    this.page = 1,
    this.unverifiedCommunityLabel = false,
    this.messageId = '',
    this.retryAfterMs,
  }) : items = List.unmodifiable(items);

  final HutatsuDeclarativeUiPhase phase;
  final HutatsuPluginCapability? hook;
  final List<HutatsuDeclarativeCatalogItem> items;

  /// Item dibuang jujur di antara entri terpindai.
  final int droppedCount;

  /// Hasil bukan daftar utuh (cap pindai/item).
  final bool truncated;
  final bool hasNext;

  /// Halaman terakhir yang berhasil dimuat.
  final int page;

  /// True untuk komunitas: UI wajib menampilkan
  /// label belum terverifikasi.
  final bool unverifiedCommunityLabel;

  /// Pesan Indonesia tetap dari host/pemanggil.
  final String messageId;

  /// Sisa tunggu rate-limit/karantina/429 bila ada.
  final int? retryAfterMs;

  bool get isLoading =>
      phase == HutatsuDeclarativeUiPhase.loading;
  bool get isReady =>
      phase == HutatsuDeclarativeUiPhase.ready;
}

typedef HutatsuDeclarativeUiListener = void Function(
  HutatsuDeclarativeUiState state,
);

class _Request {
  const _Request({
    required this.hook,
    required this.parameters,
    required this.contentIsAdult,
    required this.page,
  });

  final HutatsuPluginCapability hook;
  final Map<String, Object> parameters;
  final bool contentIsAdult;
  final int page;
}

/// Pemanggil UI satu record ekstensi deklaratif.
/// Satu pemanggil melayani satu layar/record; host
/// produksi boleh dipakai bersama antar layar
/// (kuota per ekstensi ditegakkan host).
class HutatsuDeclarativeUiCaller {
  HutatsuDeclarativeUiCaller({
    required HutatsuExecutorHost host,
    required HutatsuDeclarativeUiRecord record,
    int Function()? wallClockMs,
  })  : _host = host,
        _record = record,
        _wallClockMs = wallClockMs ??
            (() => DateTime.now().millisecondsSinceEpoch) {
    _state = HutatsuDeclarativeUiState(
      phase: HutatsuDeclarativeUiPhase.idle,
      unverifiedCommunityLabel:
          record.isCommunityUnverified,
    );
  }

  final HutatsuExecutorHost _host;
  final HutatsuDeclarativeUiRecord _record;
  final int Function() _wallClockMs;

  /// Jam monotonik bersama host: satu asal untuk
  /// karantina + sisa tunggu, tidak pernah jam
  /// pemanggil sendiri.
  int _monotonicMs() => _host.nowMs();

  final List<HutatsuDeclarativeUiListener> _listeners = [];
  late HutatsuDeclarativeUiState _state;
  int _generation = 0;
  bool _disposed = false;
  _Request? _lastRequest;
  int? _retryNotBeforeMonotonicMs;

  HutatsuDeclarativeUiRecord get record => _record;
  HutatsuDeclarativeUiState get state => _state;
  bool get isDisposed => _disposed;

  void addListener(HutatsuDeclarativeUiListener listener) {
    if (_disposed) return;
    _listeners.add(listener);
  }

  void removeListener(
    HutatsuDeclarativeUiListener listener,
  ) {
    _listeners.remove(listener);
  }

  /// Tutup pemanggil: listener dilepas, permintaan
  /// privat dibersihkan, hasil berjalan yang datang
  /// sesudahnya dibuang. Host tidak ikut ditutup
  /// (milik lapisan aplikasi, bisa dipakai layar
  /// lain).
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _lastRequest = null;
    _listeners.clear();
    _state = HutatsuDeclarativeUiState(
      phase: HutatsuDeclarativeUiPhase.disposed,
      unverifiedCommunityLabel:
          _record.isCommunityUnverified,
      messageId: 'Pemanggil ekstensi sudah ditutup.',
    );
  }

  /// Kembali ke idle dan lupakan permintaan terakhir
  /// (query/id privat dibersihkan).
  void reset() {
    if (_disposed) return;
    _generation++;
    _lastRequest = null;
    _retryNotBeforeMonotonicMs = null;
    _emit(
      HutatsuDeclarativeUiState(
        phase: HutatsuDeclarativeUiPhase.idle,
        unverifiedCommunityLabel:
            _record.isCommunityUnverified,
      ),
    );
  }

  Future<HutatsuDeclarativeUiState> loadCatalog({
    int page = 1,
    bool contentIsAdult = false,
  }) {
    return _load(
      HutatsuPluginCapability.catalogProvide,
      {'page': page},
      page: page,
      contentIsAdult: contentIsAdult,
    );
  }

  Future<HutatsuDeclarativeUiState> search(
    String query, {
    int page = 1,
    bool contentIsAdult = false,
  }) {
    return _load(
      HutatsuPluginCapability.searchProvide,
      {'query': query.trim(), 'page': page},
      page: page,
      contentIsAdult: contentIsAdult,
    );
  }

  Future<HutatsuDeclarativeUiState> loadMetadata(
    String id, {
    bool contentIsAdult = false,
  }) {
    return _load(
      HutatsuPluginCapability.metadataProvide,
      {'id': id},
      page: 1,
      contentIsAdult: contentIsAdult,
    );
  }

  Future<HutatsuDeclarativeUiState> loadChapters(
    String id, {
    bool contentIsAdult = false,
  }) {
    return _load(
      HutatsuPluginCapability.chapterProvide,
      {'id': id},
      page: 1,
      contentIsAdult: contentIsAdult,
    );
  }

  Future<HutatsuDeclarativeUiState> loadPages(
    String id, {
    int page = 1,
    bool contentIsAdult = false,
  }) {
    return _load(
      HutatsuPluginCapability.pageProvide,
      {'id': id, 'page': page},
      page: page,
      contentIsAdult: contentIsAdult,
    );
  }

  Future<HutatsuDeclarativeUiState> loadSubtitles(
    String id, {
    bool contentIsAdult = false,
  }) {
    return _load(
      HutatsuPluginCapability.subtitleProvide,
      {'id': id},
      page: 1,
      contentIsAdult: contentIsAdult,
    );
  }

  /// Muat halaman berikut permintaan terakhir bila
  /// hasil terakhir menyatakan hasNext dan hook-nya
  /// berpaginasi. Tanpa itu keadaan tidak berubah
  /// dan host tidak dipanggil.
  Future<HutatsuDeclarativeUiState> loadNextPage() {
    final last = _lastRequest;
    if (_disposed ||
        last == null ||
        !_state.isReady ||
        !_state.hasNext ||
        !_isPaged(last.hook)) {
      return Future.value(_state);
    }
    final nextPage = last.page + 1;
    if (nextPage > hutatsuDeclarativeUiMaxPage) {
      return Future.value(_state);
    }
    final parameters = {...last.parameters};
    parameters['page'] = nextPage;
    return _load(
      last.hook,
      parameters,
      page: nextPage,
      contentIsAdult: last.contentIsAdult,
    );
  }

  /// Ulangi permintaan terakhir sesudah blocked/
  /// failed. Sisa tunggu host dihormati: sebelum
  /// waktunya host tidak dipanggil sama sekali.
  Future<HutatsuDeclarativeUiState> retry() {
    final last = _lastRequest;
    if (_disposed || last == null) {
      return Future.value(_state);
    }
    final notBefore = _retryNotBeforeMonotonicMs;
    if (notBefore != null) {
      final remaining = notBefore - _monotonicMs();
      if (remaining > 0) {
        _emit(
          HutatsuDeclarativeUiState(
            phase: HutatsuDeclarativeUiPhase.blocked,
            hook: last.hook,
            page: last.page,
            unverifiedCommunityLabel:
                _record.isCommunityUnverified,
            messageId:
                'Batas runtime ekstensi tercapai, '
                'coba lagi nanti.',
            retryAfterMs: remaining,
          ),
        );
        return Future.value(_state);
      }
    }
    return _load(
      last.hook,
      last.parameters,
      page: last.page,
      contentIsAdult: last.contentIsAdult,
    );
  }

  bool _isPaged(HutatsuPluginCapability hook) =>
      hook == HutatsuPluginCapability.catalogProvide ||
      hook == HutatsuPluginCapability.searchProvide ||
      hook == HutatsuPluginCapability.pageProvide;

  void _emit(HutatsuDeclarativeUiState next) {
    _state = next;
    for (final listener
        in List.of(_listeners)) {
      try {
        listener(next);
      } catch (_) {
        // Listener UI yang melempar tidak boleh
        // menggagalkan operasi ekstensi.
      }
    }
  }

  HutatsuDeclarativeUiState _blockedLocal(
    HutatsuPluginCapability hook,
    int page,
    String messageId,
  ) {
    final next = HutatsuDeclarativeUiState(
      phase: HutatsuDeclarativeUiPhase.blocked,
      hook: hook,
      page: page,
      unverifiedCommunityLabel:
          _record.isCommunityUnverified,
      messageId: messageId,
    );
    _emit(next);
    return next;
  }

  /// Parameter UI divalidasi sebelum host dipanggil,
  /// cermin cap interpreter produksi: query bersih
  /// 1..200, id buram tanpa whitespace 1..512,
  /// halaman 1..1000, kunci tertutup per hook.
  bool _parametersValid(
    HutatsuPluginCapability hook,
    Map<String, Object> parameters,
  ) {
    bool clean(String value, int max) {
      if (value.isEmpty || value.length > max) {
        return false;
      }
      if (value.trim() != value) return false;
      for (var i = 0; i < value.length; i++) {
        final unit = value.codeUnitAt(i);
        if (unit >= 0xd800 && unit <= 0xdbff) {
          if (i + 1 >= value.length) return false;
          final low = value.codeUnitAt(i + 1);
          if (low < 0xdc00 || low > 0xdfff) {
            return false;
          }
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

    bool pageOk(Object? value) =>
        value is int &&
        value >= 1 &&
        value <= hutatsuDeclarativeUiMaxPage;
    bool idOk(Object? value) =>
        value is String &&
        clean(value, hutatsuDeclarativeUiMaxIdLength) &&
        !value.contains(RegExp(r'\s'));

    return switch (hook) {
      HutatsuPluginCapability.catalogProvide =>
        parameters.length == 1 &&
            pageOk(parameters['page']),
      HutatsuPluginCapability.searchProvide =>
        parameters.length == 2 &&
            parameters['query'] is String &&
            clean(
              parameters['query']! as String,
              hutatsuDeclarativeUiMaxQueryLength,
            ) &&
            pageOk(parameters['page']),
      HutatsuPluginCapability.metadataProvide ||
      HutatsuPluginCapability.chapterProvide ||
      HutatsuPluginCapability.subtitleProvide =>
        parameters.length == 1 && idOk(parameters['id']),
      HutatsuPluginCapability.pageProvide =>
        parameters.length == 2 &&
            idOk(parameters['id']) &&
            pageOk(parameters['page']),
      _ => false,
    };
  }

  /// Bangun URL fetch dari template entry
  /// terverifikasi. Placeholder tertutup per hook,
  /// masing-masing paling banyak sekali, kurung
  /// rusak/tak dikenal ditolak, nilai di-encode
  /// komponen URI. Null = template tidak sah;
  /// host tetap memeriksa host persis/HTTPS/
  /// kredensial sesudahnya.
  String? _buildFetchUrl(
    HutatsuPluginCapability hook,
    Map<String, Object> parameters,
  ) {
    final template = _record.endpointTemplates[hook];
    if (template == null ||
        template.isEmpty ||
        template.length > 2048 ||
        template.contains('#') ||
        template.contains(RegExp(r'[\s\x00-\x1f\x7f]'))) {
      return null;
    }
    final allowed = switch (hook) {
      HutatsuPluginCapability.catalogProvide => {'page'},
      HutatsuPluginCapability.searchProvide =>
        {'query', 'page'},
      HutatsuPluginCapability.metadataProvide ||
      HutatsuPluginCapability.chapterProvide ||
      HutatsuPluginCapability.subtitleProvide =>
        {'id'},
      HutatsuPluginCapability.pageProvide =>
        {'id', 'page'},
      _ => const <String>{},
    };
    final seen = <String>{};
    final buffer = StringBuffer();
    var i = 0;
    while (i < template.length) {
      final char = template[i];
      if (char == '{') {
        final close = template.indexOf('}', i + 1);
        if (close < 0) return null;
        final name = template.substring(i + 1, close);
        if (!allowed.contains(name) ||
            !seen.add(name) ||
            !parameters.containsKey(name)) {
          return null;
        }
        buffer.write(
          Uri.encodeComponent('${parameters[name]}'),
        );
        i = close + 1;
      } else if (char == '}') {
        return null;
      } else {
        buffer.write(char);
        i++;
      }
    }
    // Placeholder wajib hook: query/id tidak boleh
    // hilang dari template (fetch tanpa maksud
    // permintaan adalah rencana tidak sah).
    if ((allowed.contains('query') &&
            !seen.contains('query')) ||
        (allowed.contains('id') &&
            !seen.contains('id'))) {
      return null;
    }
    return buffer.toString();
  }

  int? _quarantineUntilMonotonicMs() {
    final untilWall = _record.quarantineUntilWallClockMs;
    if (untilWall == null) return null;
    final remaining = untilWall - _wallClockMs();
    return _monotonicMs() + (remaining > 0 ? remaining : 0);
  }

  Future<HutatsuDeclarativeUiState> _load(
    HutatsuPluginCapability hook,
    Map<String, Object> parameters, {
    required int page,
    required bool contentIsAdult,
  }) async {
    if (_disposed) return _state;
    final generation = ++_generation;
    _lastRequest = _Request(
      hook: hook,
      parameters: Map.unmodifiable(parameters),
      contentIsAdult: contentIsAdult,
      page: page,
    );
    _retryNotBeforeMonotonicMs = null;

    if (!_record.callableHooks.contains(hook) ||
        !_parametersValid(hook, parameters)) {
      return _blockedLocal(
        hook,
        page,
        'Rencana operasi ekstensi tidak sah.',
      );
    }
    final fetchUrl = _buildFetchUrl(hook, parameters);
    if (fetchUrl == null) {
      return _blockedLocal(
        hook,
        page,
        'Rencana operasi ekstensi tidak sah.',
      );
    }

    final previous = _state;
    _emit(
      HutatsuDeclarativeUiState(
        phase: HutatsuDeclarativeUiPhase.loading,
        hook: hook,
        items: previous.hook == hook
            ? previous.items
            : const [],
        page: page,
        unverifiedCommunityLabel:
            _record.isCommunityUnverified,
        messageId: 'Memuat data ekstensi…',
      ),
    );

    final plan = HutatsuExecutorHostPlan(
      manifest: _record.manifest,
      hook: hook,
      declaredEntryHooks: _record.declaredEntryHooks,
      entrySha256Pin: _record.entrySha256Pin,
      entrySha256Actual: _record.entrySha256Actual,
      enabledForProfile: _record.enabledForProfile,
      provenance: _record.provenance,
      consentBinding: _record.consentBinding,
      companionHooks: const {
        HutatsuPluginCapability.networkFetch,
      },
      contentIsAdult: contentIsAdult,
      communityExplicitlySelected:
          _record.communityExplicitlySelected,
      quarantineUntilMs: _quarantineUntilMonotonicMs(),
      fetchUrl: fetchUrl,
      parameters: parameters,
    );

    final result = await _host
        .execute<HutatsuDeclarativeCatalogResult>(plan);

    // Hasil basi (permintaan lebih baru, reset, atau
    // dispose di tengah jalan) tidak menimpa layar.
    if (_disposed || generation != _generation) {
      return _state;
    }

    if (result.retryAfterMs != null &&
        result.retryAfterMs! > 0) {
      _retryNotBeforeMonotonicMs =
          _monotonicMs() + result.retryAfterMs!;
    }

    final HutatsuDeclarativeUiState next;
    if (result.succeeded && result.value != null) {
      final value = result.value!;
      // Halaman berikut menambah daftar halaman
      // sebelumnya (dedup id antar halaman dihitung
      // dibuang jujur); halaman 1 selalu mengganti.
      var items = value.items;
      var dropped = value.droppedCount;
      if (page > 1 &&
          previous.hook == hook &&
          previous.items.isNotEmpty) {
        final seen = {
          for (final item in previous.items) item.id,
        };
        final merged = [...previous.items];
        for (final item in value.items) {
          if (seen.add(item.id)) {
            merged.add(item);
          } else {
            dropped++;
          }
        }
        items = merged;
      }
      next = HutatsuDeclarativeUiState(
        phase: HutatsuDeclarativeUiPhase.ready,
        hook: hook,
        items: items,
        droppedCount: dropped,
        truncated: value.truncated,
        hasNext: value.hasNext,
        page: page,
        unverifiedCommunityLabel:
            value.unverifiedCommunityLabel ||
                result.unverifiedCommunityLabel,
        messageId: result.messageId,
      );
    } else if (result.decision ==
        HutatsuExecutorHostDecision.blocked) {
      next = HutatsuDeclarativeUiState(
        phase: HutatsuDeclarativeUiPhase.blocked,
        hook: hook,
        items: previous.hook == hook
            ? previous.items
            : const [],
        page: page,
        unverifiedCommunityLabel:
            result.unverifiedCommunityLabel,
        messageId: result.messageId,
        retryAfterMs: result.retryAfterMs,
      );
    } else {
      next = HutatsuDeclarativeUiState(
        phase: HutatsuDeclarativeUiPhase.failed,
        hook: hook,
        items: previous.hook == hook
            ? previous.items
            : const [],
        page: page,
        unverifiedCommunityLabel:
            result.unverifiedCommunityLabel,
        messageId: result.messageId,
        retryAfterMs: result.retryAfterMs,
      );
    }
    _emit(next);
    return next;
  }
}
