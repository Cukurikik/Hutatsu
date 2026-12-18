/// Registry interpreter deklaratif host (integrasi
/// Ekstensi Terkelola): satu-satunya pintu pendaftaran
/// penafsir hook deklaratif untuk executor host.
///
/// Batas keras modul ini:
/// - yang terdaftar hanya fungsi HOST (kode aplikasi
///   sendiri yang terkompilasi), per hook enum tertutup
///   [HutatsuPluginCapability]; tidak ada pendaftaran
///   dari manifest/index/entry ekstensi, tidak ada
///   kode pihak ketiga arbitrer (QuickJS/DEX/native
///   tetap gerbang owner), dan tidak ada refleksi/
///   pemuatan dinamis;
/// - hook pendamping murni (`networkFetch`,
///   `ownStorage`, `downloadWrite`,
///   `notificationShow`) adalah izin, bukan operasi:
///   tidak bisa didaftarkan sebagai interpreter;
/// - pendaftaran dobel ditolak dan interpreter asal
///   dipertahankan (tidak ada overwrite diam-diam
///   yang bisa membajak hook);
/// - registry dibekukan executor host saat konstruksi;
///   sesudah beku pendaftaran apa pun ditolak, jadi
///   permukaan interpreter tidak berubah selama host
///   hidup;
/// - deskriptor hanya bisa MEMPERKETAT rencana:
///   mode fetch, pendamping wajib, cap parameter di
///   bawah plafon host, dan opt-in konten dewasa
///   eksplisit per interpreter. Deskriptor tidak
///   pernah melonggarkan capability gate, pin
///   `entrySha256`, kuota, atau gate
///   Kids/incognito/identitas/NSFW — semua itu tetap
///   diperiksa executor host sebelum interpreter
///   dipanggil;
/// - status registry hanya membawa hook terdaftar +
///   keadaan beku, tanpa referensi fungsi/isi apa pun.
library;

import '../hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_executor_host.dart';

/// Kebutuhan fetch ter-proxy satu interpreter host.
enum HutatsuInterpreterFetchMode {
  /// Interpreter tidak pernah menerima byte fetch;
  /// rencana dengan `fetchUrl` ditahan.
  never,

  /// Fetch boleh ada atau tidak; bila ada, seluruh
  /// aturan fetch executor host tetap berlaku.
  optional,

  /// Interpreter wajib menerima byte fetch; rencana
  /// tanpa `fetchUrl` ditahan sebelum kuota.
  required,
}

/// Hasil satu percobaan pendaftaran interpreter.
enum HutatsuInterpreterRegisterResult {
  registered,
  duplicateHook,
  frozen,
  invalidHook,
  invalidDescriptor,
}

/// Plafon parameter rencana executor host; deskriptor
/// hanya boleh memperketat di bawah nilai ini.
const int hutatsuInterpreterMaxParametersCeiling = 16;

/// Hook pendamping murni: izin pendamping operasi,
/// bukan operasi yang ditafsirkan host.
const Set<HutatsuPluginCapability>
    hutatsuInterpreterCompanionOnlyHooks = {
  HutatsuPluginCapability.networkFetch,
  HutatsuPluginCapability.ownStorage,
  HutatsuPluginCapability.downloadWrite,
  HutatsuPluginCapability.notificationShow,
};

/// Deskriptor immutable satu interpreter host.
/// Semua set disalin defensif.
class HutatsuInterpreterDescriptor {
  HutatsuInterpreterDescriptor({
    required this.hook,
    required this.fetchMode,
    Set<HutatsuPluginCapability> requiredCompanions =
        const {},
    this.maxParameters =
        hutatsuInterpreterMaxParametersCeiling,
    this.allowsAdultContent = false,
  }) : requiredCompanions =
            Set.unmodifiable(requiredCompanions);

  final HutatsuPluginCapability hook;
  final HutatsuInterpreterFetchMode fetchMode;

  /// Pendamping yang wajib dinyatakan rencana (dan
  /// lolos capability gate di manifest + entry).
  /// Hanya hook pendamping murni yang sah di sini;
  /// mode `required` wajib menyertakan
  /// `networkFetch` secara eksplisit, mode `never`
  /// tidak boleh menyatakannya, mode `optional`
  /// bebas (executor host tetap menegakkan pendamping
  /// `networkFetch` pada rencana yang membawa fetch).
  final Set<HutatsuPluginCapability> requiredCompanions;

  /// Cap jumlah parameter rencana untuk hook ini,
  /// 0..[hutatsuInterpreterMaxParametersCeiling].
  final int maxParameters;

  /// Opt-in eksplisit interpreter menerima rencana
  /// konten dewasa (gate 18+/NSFW/Kids/incognito
  /// tetap diperiksa executor host lebih dulu).
  final bool allowsAdultContent;

  /// Deskriptor kompatibilitas untuk peta interpreter
  /// lama: perilaku persis sebelum registry ada
  /// (fetch opsional, tanpa pendamping tambahan,
  /// plafon parameter host, dewasa mengikuti gate).
  factory HutatsuInterpreterDescriptor.compatibility(
    HutatsuPluginCapability hook,
  ) {
    return HutatsuInterpreterDescriptor(
      hook: hook,
      fetchMode: HutatsuInterpreterFetchMode.optional,
      allowsAdultContent: true,
    );
  }

  bool get isValid {
    if (hutatsuInterpreterCompanionOnlyHooks
        .contains(hook)) {
      return false;
    }
    if (maxParameters < 0 ||
        maxParameters >
            hutatsuInterpreterMaxParametersCeiling) {
      return false;
    }
    for (final companion in requiredCompanions) {
      if (!hutatsuInterpreterCompanionOnlyHooks
          .contains(companion)) {
        return false;
      }
    }
    final declaresFetch = requiredCompanions
        .contains(HutatsuPluginCapability.networkFetch);
    // Kontradiksi ditolak: fetch wajib tanpa
    // pendamping networkFetch eksplisit, atau
    // pendamping networkFetch untuk interpreter yang
    // menyatakan tidak pernah fetch. Optional bebas:
    // rencana ber-fetch tetap wajib pendamping
    // networkFetch di executor host.
    if (fetchMode == HutatsuInterpreterFetchMode.required &&
        !declaresFetch) {
      return false;
    }
    if (fetchMode == HutatsuInterpreterFetchMode.never &&
        declaresFetch) {
      return false;
    }
    return true;
  }
}

/// Status jujur registry untuk UI/diagnostik: hook
/// terdaftar terurut enum + keadaan beku saja.
class HutatsuInterpreterRegistryStatus {
  const HutatsuInterpreterRegistryStatus({
    required this.frozen,
    required this.hooks,
  });

  final bool frozen;
  final List<HutatsuPluginCapability> hooks;

  int get count => hooks.length;
}

class _Entry {
  const _Entry(this.descriptor, this.interpreter);

  final HutatsuInterpreterDescriptor descriptor;
  final HutatsuExecutorHostInterpreter<dynamic> interpreter;
}

/// Registry interpreter host. Dibangun kode host saat
/// startup, dibekukan executor host, lalu hanya
/// dibaca. Satu registry boleh dipakai ulang host
/// berikutnya sesudah beku (isi tidak berubah).
class HutatsuInterpreterRegistry {
  HutatsuInterpreterRegistry();

  /// Registry kosong yang sudah beku: semua hook
  /// `unsupportedHook` di executor host.
  factory HutatsuInterpreterRegistry.empty() {
    return HutatsuInterpreterRegistry()..freeze();
  }

  /// Salin peta interpreter lama menjadi registry
  /// beku dengan deskriptor kompatibilitas. Entri
  /// hook pendamping murni pada peta lama tidak
  /// pernah bisa terpanggil sebagai operasi dan
  /// dibuang fail-closed, bukan didaftarkan.
  factory HutatsuInterpreterRegistry.fromInterpreters(
    Map<HutatsuPluginCapability,
            HutatsuExecutorHostInterpreter<dynamic>>
        interpreters,
  ) {
    final registry = HutatsuInterpreterRegistry();
    for (final entry in interpreters.entries) {
      registry.register(
        HutatsuInterpreterDescriptor.compatibility(
          entry.key,
        ),
        entry.value,
      );
    }
    registry.freeze();
    return registry;
  }

  final Map<HutatsuPluginCapability, _Entry> _entries =
      {};
  bool _frozen = false;

  bool get isFrozen => _frozen;

  /// Bekukan registry. Idempoten; sesudah ini
  /// [register] selalu ditolak `frozen`.
  void freeze() {
    _frozen = true;
  }

  /// Daftarkan interpreter HOST untuk satu hook.
  /// Penolakan tidak mengubah isi registry.
  HutatsuInterpreterRegisterResult register(
    HutatsuInterpreterDescriptor descriptor,
    HutatsuExecutorHostInterpreter<dynamic> interpreter,
  ) {
    if (_frozen) {
      return HutatsuInterpreterRegisterResult.frozen;
    }
    if (hutatsuInterpreterCompanionOnlyHooks
        .contains(descriptor.hook)) {
      return HutatsuInterpreterRegisterResult.invalidHook;
    }
    if (!descriptor.isValid) {
      return HutatsuInterpreterRegisterResult
          .invalidDescriptor;
    }
    if (_entries.containsKey(descriptor.hook)) {
      return HutatsuInterpreterRegisterResult
          .duplicateHook;
    }
    _entries[descriptor.hook] =
        _Entry(descriptor, interpreter);
    return HutatsuInterpreterRegisterResult.registered;
  }

  HutatsuInterpreterDescriptor? descriptorFor(
    HutatsuPluginCapability hook,
  ) =>
      _entries[hook]?.descriptor;

  HutatsuExecutorHostInterpreter<dynamic>? interpreterFor(
    HutatsuPluginCapability hook,
  ) =>
      _entries[hook]?.interpreter;

  bool supports(HutatsuPluginCapability hook) =>
      _entries.containsKey(hook);

  HutatsuInterpreterRegistryStatus get status {
    final hooks = _entries.keys.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    return HutatsuInterpreterRegistryStatus(
      frozen: _frozen,
      hooks: List.unmodifiable(hooks),
    );
  }
}
