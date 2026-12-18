/// Executor deklaratif ekstensi (Tahap 3.1), fail-closed.
///
/// Menjalankan rencana deklaratif terverifikasi
/// ([HutatsuPluginDeclarativePlan] dari seam eksekusi fase
/// load) menjadi operasi nyata search/detail/episodes:
/// template URL diisi placeholder ter-encode, host
/// mengambil byte lewat fetch ter-injeksi, respons JSON
/// dipetakan field-nya menjadi item katalog/detail/
/// episode. Plugin tidak menyerahkan kode; runtime
/// non-deklaratif tidak pernah sampai ke sini, dan
/// gerbang kode arbitrer (Tahap 4) tidak dibuka.
///
/// Setiap panggilan memeriksa ulang konteks profil saat
/// itu juga (identitas termuat, Kids, incognito, NSFW
/// terhadap toggle 18+), capability hook operasi +
/// networkFetch pada rencana, dan persetujuan eksplisit
/// networkFetch (sensitif). Batas dasar: satu operasi
/// berjalan, timeout, cap byte respons, cap jumlah item,
/// JSON ketat (UTF-8, tanpa kunci duplikat), URL item
/// hanya HTTPS bersih. Item NSFW dibuang bila toggle 18+
/// mati; plugin NSFW ditahan utuh sebelum fetch.
library;

import 'dart:async';
import 'dart:convert';

import 'hutatsu_plugin_artifact.dart';
import 'hutatsu_plugin_execution.dart';
import 'hutatsu_plugin_gate.dart';
import 'hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_operations.dart';
import 'hutatsu_plugin_strict_json.dart';
import 'hutatsu_plugin_url.dart';

/// Fetch host: mengambil byte URL yang sudah divalidasi
/// executor. Host wajib menghormati redirect/ukuran di
/// lapisannya; executor tetap menerapkan timeout dan cap
/// byte pada hasil yang kembali.
typedef HutatsuPluginFetch = Future<List<int>> Function(Uri uri);

enum HutatsuPluginExecutorStatus {
  idle,
  running,
  succeeded,
  failed,
  blocked,
}

enum HutatsuPluginExecutorDecision {
  ok,
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNeedsAdultToggle,
  capabilityNotApproved,
  operationNotDeclared,
  invalidInput,
  busy,
  disposed,
  fetchFailed,
  timeout,
  responseTooLarge,
  responseInvalid,
}

extension HutatsuPluginExecutorDecisionInfo
    on HutatsuPluginExecutorDecision {
  bool get isBlocked => switch (this) {
        HutatsuPluginExecutorDecision.identityNotLoaded ||
        HutatsuPluginExecutorDecision.kidsProfile ||
        HutatsuPluginExecutorDecision.incognito ||
        HutatsuPluginExecutorDecision.nsfwNeedsAdultToggle ||
        HutatsuPluginExecutorDecision.capabilityNotApproved ||
        HutatsuPluginExecutorDecision.operationNotDeclared =>
          true,
        _ => false,
      };

  String get messageId => switch (this) {
        HutatsuPluginExecutorDecision.ok => 'Operasi ekstensi selesai.',
        HutatsuPluginExecutorDecision.identityNotLoaded =>
          'Identitas profil belum termuat, ekstensi ditahan.',
        HutatsuPluginExecutorDecision.kidsProfile =>
          'Ekstensi tidak berjalan pada profil Kids.',
        HutatsuPluginExecutorDecision.incognito =>
          'Ekstensi tidak berjalan pada mode incognito.',
        HutatsuPluginExecutorDecision.nsfwNeedsAdultToggle =>
          'Konten 18+ membutuhkan toggle dewasa eksplisit.',
        HutatsuPluginExecutorDecision.capabilityNotApproved =>
          'Kemampuan ekstensi belum disetujui, ditahan.',
        HutatsuPluginExecutorDecision.operationNotDeclared =>
          'Operasi tidak dideklarasikan ekstensi ini.',
        HutatsuPluginExecutorDecision.invalidInput =>
          'Masukan operasi tidak sah.',
        HutatsuPluginExecutorDecision.busy =>
          'Operasi ekstensi lain sedang berjalan.',
        HutatsuPluginExecutorDecision.disposed =>
          'Executor ekstensi sudah ditutup.',
        HutatsuPluginExecutorDecision.fetchFailed =>
          'Pengambilan data ekstensi gagal.',
        HutatsuPluginExecutorDecision.timeout =>
          'Pengambilan data ekstensi melewati batas waktu.',
        HutatsuPluginExecutorDecision.responseTooLarge =>
          'Respons ekstensi terlalu besar, ditolak.',
        HutatsuPluginExecutorDecision.responseInvalid =>
          'Respons ekstensi tidak sah, ditolak.',
      };
}

class HutatsuPluginCatalogItem {
  const HutatsuPluginCatalogItem({
    required this.id,
    required this.title,
    this.coverUrl,
    this.url,
    this.nsfw = false,
  });

  final String id;
  final String title;
  final String? coverUrl;
  final String? url;
  final bool nsfw;
}

class HutatsuPluginDetail {
  const HutatsuPluginDetail({
    required this.title,
    this.id,
    this.synopsis,
    this.coverUrl,
    this.url,
    this.nsfw = false,
  });

  final String? id;
  final String title;
  final String? synopsis;
  final String? coverUrl;
  final String? url;
  final bool nsfw;
}

class HutatsuPluginEpisodeItem {
  const HutatsuPluginEpisodeItem({
    required this.id,
    required this.title,
    this.number,
    this.url,
    this.nsfw = false,
  });

  final String id;
  final String title;
  final double? number;
  final String? url;
  final bool nsfw;
}

class HutatsuPluginExecutorResult<T> {
  const HutatsuPluginExecutorResult(
    this.decision, {
    this.value,
    this.droppedCount = 0,
    this.truncated = false,
  });

  final HutatsuPluginExecutorDecision decision;
  final T? value;

  /// Item yang dibuang (tidak sah / NSFW tanpa toggle).
  final int droppedCount;

  /// Daftar dipotong cap jumlah item.
  final bool truncated;

  bool get isOk =>
      decision == HutatsuPluginExecutorDecision.ok && value != null;
  String get message => decision.messageId;
}

const Duration hutatsuPluginExecutorDefaultTimeout =
    Duration(seconds: 10);
const Duration hutatsuPluginExecutorMaxTimeout = Duration(seconds: 30);
const int hutatsuPluginExecutorDefaultMaxResponseBytes = 2 * 1024 * 1024;
const int hutatsuPluginExecutorMaxResponseBytesCap = 8 * 1024 * 1024;
const int hutatsuPluginExecutorDefaultMaxItems = 200;
const int hutatsuPluginExecutorMaxItemsCap = 1000;
const int hutatsuPluginExecutorMaxQueryLength = 200;
const int hutatsuPluginExecutorMaxIdLength = 512;
const int hutatsuPluginExecutorMaxPage = 1000;

final RegExp _controlPattern = RegExp(r'[\x00-\x1f\x7f]');
final RegExp _bidiPattern =
    RegExp(r'[\u202a-\u202e\u2066-\u2069\ufeff]');

/// Executor satu rencana deklaratif. Status jujur untuk UI:
/// [status], [lastOperation], [lastDecision],
/// [lastItemCount] berubah hanya oleh operasi nyata, dan
/// listener diberi tahu pada setiap perubahan.
class HutatsuPluginExecutor {
  HutatsuPluginExecutor({
    required this.plan,
    required HutatsuPluginFetch fetch,
    Duration timeout = hutatsuPluginExecutorDefaultTimeout,
    int maxResponseBytes = hutatsuPluginExecutorDefaultMaxResponseBytes,
    int maxItems = hutatsuPluginExecutorDefaultMaxItems,
  })  : _fetch = fetch,
        timeout = _checkedTimeout(timeout),
        maxResponseBytes = _checkedCap(
          maxResponseBytes,
          hutatsuPluginExecutorMaxResponseBytesCap,
        ),
        maxItems = _checkedCap(maxItems, hutatsuPluginExecutorMaxItemsCap);

  final HutatsuPluginDeclarativePlan plan;
  final HutatsuPluginFetch _fetch;
  final Duration timeout;
  final int maxResponseBytes;
  final int maxItems;

  HutatsuPluginExecutorStatus _status = HutatsuPluginExecutorStatus.idle;
  HutatsuPluginOperationKind? _lastOperation;
  HutatsuPluginExecutorDecision? _lastDecision;
  int _lastItemCount = 0;
  bool _running = false;
  bool _disposed = false;
  final List<void Function()> _listeners = [];

  HutatsuPluginExecutorStatus get status => _status;
  HutatsuPluginOperationKind? get lastOperation => _lastOperation;
  HutatsuPluginExecutorDecision? get lastDecision => _lastDecision;
  int get lastItemCount => _lastItemCount;
  bool get isDisposed => _disposed;

  void addListener(void Function() listener) {
    if (_disposed) return;
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void dispose() {
    _disposed = true;
    _listeners.clear();
  }

  static Duration _checkedTimeout(Duration value) {
    if (value <= Duration.zero ||
        value > hutatsuPluginExecutorMaxTimeout) {
      throw ArgumentError.value(
        value,
        'timeout',
        'wajib >0 dan <=30 detik',
      );
    }
    return value;
  }

  static int _checkedCap(int value, int cap) {
    if (value <= 0 || value > cap) {
      throw ArgumentError.value(value, 'cap', 'wajib 1..$cap');
    }
    return value;
  }

  void _setStatus(
    HutatsuPluginExecutorStatus status, {
    HutatsuPluginOperationKind? operation,
    HutatsuPluginExecutorDecision? decision,
    int? itemCount,
  }) {
    _status = status;
    if (operation != null) _lastOperation = operation;
    if (decision != null) _lastDecision = decision;
    if (itemCount != null) _lastItemCount = itemCount;
    for (final listener in List.of(_listeners)) {
      try {
        listener();
      } catch (_) {
        // Listener UI yang melempar tidak boleh menggagalkan
        // operasi atau status executor.
      }
    }
  }

  Future<HutatsuPluginExecutorResult<List<HutatsuPluginCatalogItem>>>
      search(
    HutatsuPluginGateContext context, {
    required String query,
    int page = 1,
  }) async {
    final gate = _gate(context, HutatsuPluginOperationKind.search);
    if (gate != null) {
      return _reject(HutatsuPluginOperationKind.search, gate);
    }
    final trimmed = query.trim();
    if (trimmed.isEmpty ||
        trimmed.length > hutatsuPluginExecutorMaxQueryLength ||
        _controlPattern.hasMatch(trimmed) ||
        page < 1 ||
        page > hutatsuPluginExecutorMaxPage) {
      return _reject(
        HutatsuPluginOperationKind.search,
        HutatsuPluginExecutorDecision.invalidInput,
      );
    }
    final raw = await _run(
      context,
      HutatsuPluginOperationKind.search,
      {'query': trimmed, 'page': '$page'},
    );
    if (!raw.isOk) return _propagate(raw);
    final parsed = _parseItems<HutatsuPluginCatalogItem>(
      raw.value!,
      HutatsuPluginOperationKind.search,
      context,
    );
    return _finishList(HutatsuPluginOperationKind.search, parsed);
  }

  Future<HutatsuPluginExecutorResult<HutatsuPluginDetail>> detail(
    HutatsuPluginGateContext context, {
    required String id,
  }) async {
    final gate = _gate(context, HutatsuPluginOperationKind.detail);
    if (gate != null) {
      return _reject(HutatsuPluginOperationKind.detail, gate);
    }
    if (!_isValidId(id)) {
      return _reject(
        HutatsuPluginOperationKind.detail,
        HutatsuPluginExecutorDecision.invalidInput,
      );
    }
    final raw = await _run(
      context,
      HutatsuPluginOperationKind.detail,
      {'id': id},
    );
    if (!raw.isOk) return _propagate(raw);
    final spec = plan.operations[HutatsuPluginOperationKind.detail]!;
    final map = raw.value!;
    final title = _stringField(map, spec.fieldFor('title'), 1000);
    if (title == null) {
      return _reject(
        HutatsuPluginOperationKind.detail,
        HutatsuPluginExecutorDecision.responseInvalid,
      );
    }
    final nsfw = _nsfwField(map, spec.fieldFor('nsfw'));
    if (nsfw == null) {
      return _reject(
        HutatsuPluginOperationKind.detail,
        HutatsuPluginExecutorDecision.responseInvalid,
      );
    }
    if (nsfw && !context.adultToggle18) {
      return _reject(
        HutatsuPluginOperationKind.detail,
        HutatsuPluginExecutorDecision.nsfwNeedsAdultToggle,
      );
    }
    final returnedId = _idField(map, spec.fieldFor('id'));
    if (spec.fieldFor('id') != null &&
        returnedId != null &&
        returnedId != id) {
      // Detail untuk id lain tidak ditampilkan sebagai
      // detail yang diminta.
      return _reject(
        HutatsuPluginOperationKind.detail,
        HutatsuPluginExecutorDecision.responseInvalid,
      );
    }
    final detail = HutatsuPluginDetail(
      id: returnedId,
      title: title,
      synopsis: _stringField(map, spec.fieldFor('synopsis'), 20000),
      coverUrl: _urlField(map, spec.fieldFor('cover')),
      url: _urlField(map, spec.fieldFor('url')),
      nsfw: nsfw,
    );
    _setStatus(
      HutatsuPluginExecutorStatus.succeeded,
      operation: HutatsuPluginOperationKind.detail,
      decision: HutatsuPluginExecutorDecision.ok,
      itemCount: 1,
    );
    return HutatsuPluginExecutorResult(
      HutatsuPluginExecutorDecision.ok,
      value: detail,
    );
  }

  Future<HutatsuPluginExecutorResult<List<HutatsuPluginEpisodeItem>>>
      episodes(
    HutatsuPluginGateContext context, {
    required String id,
  }) async {
    final gate = _gate(context, HutatsuPluginOperationKind.episodes);
    if (gate != null) {
      return _reject(HutatsuPluginOperationKind.episodes, gate);
    }
    if (!_isValidId(id)) {
      return _reject(
        HutatsuPluginOperationKind.episodes,
        HutatsuPluginExecutorDecision.invalidInput,
      );
    }
    final raw = await _run(
      context,
      HutatsuPluginOperationKind.episodes,
      {'id': id},
    );
    if (!raw.isOk) return _propagate(raw);
    final parsed = _parseItems<HutatsuPluginEpisodeItem>(
      raw.value!,
      HutatsuPluginOperationKind.episodes,
      context,
    );
    return _finishList(HutatsuPluginOperationKind.episodes, parsed);
  }

  bool _isValidId(String id) =>
      id.isNotEmpty &&
      id.length <= hutatsuPluginExecutorMaxIdLength &&
      !_controlPattern.hasMatch(id) &&
      id.trim() == id;

  HutatsuPluginExecutorResult<T> _reject<T>(
    HutatsuPluginOperationKind operation,
    HutatsuPluginExecutorDecision decision,
  ) {
    // busy tidak menimpa status operasi yang sedang
    // berjalan; status tetap jujur milik operasi itu.
    if (!_disposed &&
        decision != HutatsuPluginExecutorDecision.busy) {
      _setStatus(
        decision.isBlocked
            ? HutatsuPluginExecutorStatus.blocked
            : HutatsuPluginExecutorStatus.failed,
        operation: operation,
        decision: decision,
        itemCount: 0,
      );
    }
    return HutatsuPluginExecutorResult(decision);
  }

  HutatsuPluginExecutorResult<T> _propagate<T>(
    HutatsuPluginExecutorResult<Map<String, dynamic>> raw,
  ) {
    return HutatsuPluginExecutorResult(raw.decision);
  }

  HutatsuPluginExecutorResult<List<T>> _finishList<T>(
    HutatsuPluginOperationKind operation,
    _ParsedItems<T> parsed,
  ) {
    if (parsed.invalid) {
      return _reject(
        operation,
        HutatsuPluginExecutorDecision.responseInvalid,
      );
    }
    _setStatus(
      HutatsuPluginExecutorStatus.succeeded,
      operation: operation,
      decision: HutatsuPluginExecutorDecision.ok,
      itemCount: parsed.items.length,
    );
    return HutatsuPluginExecutorResult(
      HutatsuPluginExecutorDecision.ok,
      value: List.unmodifiable(parsed.items),
      droppedCount: parsed.dropped,
      truncated: parsed.truncated,
    );
  }

  /// Gerbang + fetch + parse akar JSON. Mengembalikan map
  /// akar; pemetaan item/detail di pemanggil.
  Future<HutatsuPluginExecutorResult<Map<String, dynamic>>> _run(
    HutatsuPluginGateContext context,
    HutatsuPluginOperationKind operation,
    Map<String, String> placeholders,
  ) async {
    if (_disposed) {
      return const HutatsuPluginExecutorResult(
        HutatsuPluginExecutorDecision.disposed,
      );
    }
    if (_running) {
      return _reject(operation, HutatsuPluginExecutorDecision.busy);
    }
    final gate = _gate(context, operation);
    if (gate != null) return _reject(operation, gate);
    final spec = plan.operations[operation]!;
    var url = spec.urlTemplate;
    placeholders.forEach((name, value) {
      url = url.replaceAll('{$name}', Uri.encodeComponent(value));
    });
    // Klasifikasi ulang URL akhir + host wajib sama dengan
    // host template: placeholder ter-encode tidak boleh
    // mengubah tujuan.
    final templateHost = Uri.parse(
      spec.urlTemplate
          .replaceAll('{query}', 'hutatsu')
          .replaceAll('{id}', '123')
          .replaceAll('{page}', '1'),
    ).host;
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.host != templateHost ||
        hutatsuPluginClassifyUrl(
              url,
              role: HutatsuPluginUrlRole.homepage,
            ) !=
            HutatsuPluginUrlClass.ok) {
      return _reject(
        operation,
        HutatsuPluginExecutorDecision.invalidInput,
      );
    }
    _running = true;
    _setStatus(
      HutatsuPluginExecutorStatus.running,
      operation: operation,
      itemCount: 0,
    );
    try {
      final bytes = await _fetch(uri).timeout(timeout);
      if (_disposed) {
        return const HutatsuPluginExecutorResult(
          HutatsuPluginExecutorDecision.disposed,
        );
      }
      if (bytes.length > maxResponseBytes) {
        return _reject(
          operation,
          HutatsuPluginExecutorDecision.responseTooLarge,
        );
      }
      if (!hutatsuPluginHasValidByteValues(bytes)) {
        return _reject(
          operation,
          HutatsuPluginExecutorDecision.responseInvalid,
        );
      }
      final root = _parseRoot(bytes);
      if (root == null) {
        return _reject(
          operation,
          HutatsuPluginExecutorDecision.responseInvalid,
        );
      }
      return HutatsuPluginExecutorResult(
        HutatsuPluginExecutorDecision.ok,
        value: root,
      );
    } on TimeoutException {
      return _reject(operation, HutatsuPluginExecutorDecision.timeout);
    } catch (_) {
      // Rincian galat fetch tidak diteruskan ke UI/log:
      // bisa memuat URL/query pengguna.
      return _reject(
        operation,
        HutatsuPluginExecutorDecision.fetchFailed,
      );
    } finally {
      _running = false;
    }
  }

  HutatsuPluginExecutorDecision? _gate(
    HutatsuPluginGateContext context,
    HutatsuPluginOperationKind operation,
  ) {
    if (!context.identityLoaded) {
      return HutatsuPluginExecutorDecision.identityNotLoaded;
    }
    if (context.isKids) return HutatsuPluginExecutorDecision.kidsProfile;
    if (context.isIncognito) {
      return HutatsuPluginExecutorDecision.incognito;
    }
    if (plan.nsfw && !context.adultToggle18) {
      return HutatsuPluginExecutorDecision.nsfwNeedsAdultToggle;
    }
    if (!plan.operations.containsKey(operation)) {
      return HutatsuPluginExecutorDecision.operationNotDeclared;
    }
    if (!plan.allowsHook(operation.requiredHook) ||
        !plan.allowsHook(HutatsuPluginCapability.networkFetch) ||
        !context.approvedCapabilities
            .contains(HutatsuPluginCapability.networkFetch)) {
      return HutatsuPluginExecutorDecision.capabilityNotApproved;
    }
    if (!_specStillValid(operation)) {
      return HutatsuPluginExecutorDecision.operationNotDeclared;
    }
    return null;
  }

  /// Spec dari rencana manual (bukan seam) wajib tetap
  /// lolos parser operasi yang sama sebelum fetch apa pun.
  bool _specStillValid(HutatsuPluginOperationKind operation) {
    final spec = plan.operations[operation]!;
    final reparsed = hutatsuPluginParseOperations(
      {
        operation.wireName: {
          'url': spec.urlTemplate,
          if (spec.itemsPath != null) 'items': spec.itemsPath,
          'fields': spec.fields,
        },
      },
      plan.hooks.toList(),
    );
    return reparsed != null && reparsed.containsKey(operation);
  }

  Map<String, dynamic>? _parseRoot(List<int> bytes) {
    String raw;
    try {
      raw = utf8.decode(bytes);
    } on FormatException {
      return null;
    }
    Object? decoded;
    try {
      if (hutatsuPluginScanJsonKeys(raw) !=
          HutatsuPluginJsonKeyScan.ok) {
        return null;
      }
      decoded = jsonDecode(raw);
    } catch (_) {
      // Termasuk JSON bersarang ekstrem: respons tidak sah,
      // bukan crash executor.
      return null;
    }
    // Akar wajib objek JSON; akar daftar polos ditolak
    // fail-closed (itemsPath selalu menunjuk dari objek).
    if (decoded is Map<String, dynamic>) return decoded;
    return null;
  }

  _ParsedItems<T> _parseItems<T>(
    Map<String, dynamic> root,
    HutatsuPluginOperationKind operation,
    HutatsuPluginGateContext context,
  ) {
    final spec = plan.operations[operation]!;
    Object? node = root;
    for (final segment in spec.itemsPath!.split('.')) {
      if (node is! Map<String, dynamic> || !node.containsKey(segment)) {
        return const _ParsedItems.invalid();
      }
      node = node[segment];
    }
    if (node is! List) return const _ParsedItems.invalid();
    var dropped = 0;
    var truncated = false;
    var list = node;
    if (list.length > maxItems) {
      truncated = true;
      dropped += list.length - maxItems;
      list = list.sublist(0, maxItems);
    }
    final items = <T>[];
    final seenIds = <String>{};
    for (final rawItem in list) {
      if (rawItem is! Map<String, dynamic>) {
        dropped++;
        continue;
      }
      final id = _idField(rawItem, spec.fieldFor('id'));
      final title = _stringField(rawItem, spec.fieldFor('title'), 1000);
      if (id == null || title == null || !seenIds.add(id)) {
        dropped++;
        continue;
      }
      final nsfw = _nsfwField(rawItem, spec.fieldFor('nsfw'));
      if (nsfw == null || (nsfw && !context.adultToggle18)) {
        dropped++;
        continue;
      }
      final urlName = spec.fieldFor('url');
      final url = _urlField(rawItem, urlName);
      if (urlName != null &&
          rawItem[urlName] != null &&
          url == null) {
        // URL item dinyatakan tetapi tidak bersih: item
        // dibuang, bukan ditampilkan tanpa tujuan jujur.
        dropped++;
        continue;
      }
      if (operation == HutatsuPluginOperationKind.search) {
        items.add(
          HutatsuPluginCatalogItem(
            id: id,
            title: title,
            coverUrl: _urlField(rawItem, spec.fieldFor('cover')),
            url: url,
            nsfw: nsfw,
          ) as T,
        );
      } else {
        items.add(
          HutatsuPluginEpisodeItem(
            id: id,
            title: title,
            number: _numberField(rawItem, spec.fieldFor('number')),
            url: url,
            nsfw: nsfw,
          ) as T,
        );
      }
    }
    return _ParsedItems(
      items: items,
      dropped: dropped,
      truncated: truncated,
    );
  }

  String? _idField(Map<String, dynamic> map, String? field) {
    if (field == null) return null;
    final value = map[field];
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty ||
          trimmed.length > hutatsuPluginExecutorMaxIdLength ||
          _controlPattern.hasMatch(trimmed)) {
        return null;
      }
      return trimmed;
    }
    if (value is int) return '$value';
    return null;
  }

  String? _stringField(
    Map<String, dynamic> map,
    String? field,
    int maxLength,
  ) {
    if (field == null) return null;
    final value = map[field];
    if (value is! String) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.length > maxLength) return null;
    // Kontrol/bidi pada teks tampil bisa memalsukan judul;
    // sinopsis boleh newline/tab, judul tidak boleh kontrol
    // apa pun (batas panjang kecil = judul).
    final control = maxLength <= 1000
        ? _controlPattern
        : RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]');
    if (control.hasMatch(trimmed) || _bidiPattern.hasMatch(trimmed)) {
      return null;
    }
    return trimmed;
  }

  String? _urlField(Map<String, dynamic> map, String? field) {
    if (field == null) return null;
    final value = map[field];
    if (value is! String || value.trim().isEmpty) return null;
    return hutatsuPluginCanonicalHttpsUrl(
      value.trim(),
      role: HutatsuPluginUrlRole.homepage,
    );
  }

  /// Null berarti field NSFW dinyatakan tetapi bukan
  /// boolean: fail-closed, item/detail ditolak, bukan
  /// dianggap aman. Field tidak dinyatakan = false
  /// (plugin NSFW utuh sudah ditahan gate sebelum fetch).
  bool? _nsfwField(Map<String, dynamic> map, String? field) {
    if (field == null || !map.containsKey(field)) return false;
    final value = map[field];
    if (value is bool) return value;
    return null;
  }

  double? _numberField(Map<String, dynamic> map, String? field) {
    if (field == null) return null;
    final value = map[field];
    double? number;
    if (value is num) {
      number = value.toDouble();
    } else if (value is String) {
      number = double.tryParse(value.trim());
    }
    if (number == null ||
        !number.isFinite ||
        number < 0 ||
        number > 100000) {
      return null;
    }
    return number;
  }
}

class _ParsedItems<T> {
  const _ParsedItems({
    required this.items,
    required this.dropped,
    required this.truncated,
  }) : invalid = false;

  const _ParsedItems.invalid()
      : items = const [],
        dropped = 0,
        truncated = false,
        invalid = true;

  final List<T> items;
  final int dropped;
  final bool truncated;
  final bool invalid;
}
