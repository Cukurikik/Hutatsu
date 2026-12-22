import 'sync_engine.dart';
import 'sync_types.dart';

/// Shared adapter helpers for the 8 sync remotes. Each remote keeps
/// its pre-C5 row interface for its store; underneath, rows are
/// sync items in the C3 collections, profile scope rides in the
/// payload (`profile_id` absent = default profile, exactly as the
/// old table rows spelled it), and reads answer from the engine's
/// effective view after a push+pull run.

/// The engine a remote talks to: the injected one, else the
/// production shared instance, else an explicit fail-closed error
/// (never a guessed backend). A disposed engine is fail-closed
/// the same way (jarum review56 #3): remotes never receive a
/// dead engine forever — DI installs a fresh shared engine
/// (revive) or every remote reports `sync_unavailable`.
SyncEngine requireSyncEngine(SyncEngine? engine) {
  // Jarum review57 #3a: remote yang masih memegang instance
  // ter-dispose hasil injeksi lama revive ke shared baru
  // yang dipasang DI, bukan fail-closed selamanya; tanpa
  // shared hidup tetap fail-closed sync_unavailable.
  // Produksi tidak pernah men-dispose engine bersama
  // (grep injector: registerSingleton sekali, nol dispose
  // SyncEngine) — jalur ini untuk revive eksplisit saja.
  if (engine != null && !engine.isDisposed) return engine;
  final shared = SyncEngine.shared;
  if (shared != null && !shared.isDisposed) return shared;
  throw const SyncException('sync_unavailable');
}

/// Hook sinkronisasi DI (jarum review59 #2): injector
/// mendaftarkan hook yang menyelaraskan singleton GetIt
/// setiap install, jadi pintu langsung
/// [installSharedSyncEngine] dan pintu `reregisterSyncEngine`
/// tidak bisa desync (shared != GetIt, dua engine hidup).
/// Tanpa hook (sebelum DI init/test) install hanya shared.
///
/// Jarum review60 #2: hook adalah DAFTAR, bukan slot
/// tunggal — pendaftar kedua (mis. gabung injector AY)
/// tidak menimpa hook DI. Daftar ulang hook yang sama
/// dedupe (reregister mendaftarkan tiap kali), urutan
/// panggilan = urutan daftar pertama, `null` membersihkan
/// semua (teardown test).
final List<void Function(SyncEngine)> _sharedInstallHooks = [];

void registerSharedSyncInstallHook(
  void Function(SyncEngine)? hook,
) {
  if (hook == null) {
    _sharedInstallHooks.clear();
    return;
  }
  if (_sharedInstallHooks.contains(hook)) return;
  // Siklus68: daftar hook luar install berbatas 64 yang
  // sama dengan batas panggilan per install — memori
  // daftar tidak tumbuh tanpa batas oleh closure berbeda
  // terus (flood registrasi di luar install). Hook DI
  // nyata segelintir; melewati batas fail-closed bernama
  // dan daftar tidak berubah, dedupe di batas tetap sah.
  if (_sharedInstallHooks.length >= 64) {
    throw const SyncException('sync_unavailable');
  }
  _sharedInstallHooks.add(hook);
}

/// Installs [fresh] as the production shared engine
/// (jarum review58 #2): the DI re-register path after a
/// dispose. A disposed engine can never be installed —
/// fail-closed [SyncException] instead of resurrecting a
/// dead engine as shared. Installing replaces any previous
/// shared instance; holders of the old instance revive to
/// [fresh] through [requireSyncEngine].
bool _installingShared = false;
SyncEngine? _pendingSharedInstall;

SyncEngine installSharedSyncEngine(SyncEngine fresh) {
  if (fresh.isDisposed) {
    throw const SyncException('sync_unavailable');
  }
  // Jarum review62 #2: install reentrancy dari dalam hook
  // ditunda sampai install luar selesai — hook berikutnya
  // tidak menerima engine basi yang sudah bukan shared
  // (desync GetIt), hasil akhir adalah install terdalam
  // terakhir. Batas tiga putaran tertunda; hook yang
  // memasang tanpa henti fail-closed bernama.
  if (_installingShared) {
    _pendingSharedInstall = fresh;
    return fresh;
  }
  _installingShared = true;
  try {
    var current = fresh;
    // Jarum review63 #2: pending reentrancy tidak terbuang
    // saat hook melempar pada putaran ber-pending — error
    // pertama disimpan, pending tetap dipasang pada
    // putaran berikut (hook menerima engine akhir =
    // shared), baru error pertama diteruskan. Pending
    // ter-dispose / melewati batas 3 dengan error hook
    // sebelumnya: error pertama yang diteruskan.
    Object? firstError;
    StackTrace? firstTrace;
    for (var round = 0; round < 3; round++) {
      final once = _installSharedOnce(current);
      current = once.engine;
      if (once.error != null) {
        // Siklus67: error sintesis dispose-di-hook bukan
        // error hook nyata — pending hidup yang
        // menggantikannya pada putaran berikut membuat
        // keadaan akhir benar (shared = pending, hook
        // tersinkron), jadi error sintesis itu gugur;
        // tanpa pending hidup ia tetap fail-closed
        // (siklus66). Error hook nyata tetap menang
        // (review63).
        final superseded = once.disposeError &&
            _pendingSharedInstall != null &&
            !_pendingSharedInstall!.isDisposed &&
            !identical(_pendingSharedInstall, current);
        if (!superseded) {
          firstError ??= once.error;
          firstTrace ??= once.trace;
        }
      }
      final pending = _pendingSharedInstall;
      _pendingSharedInstall = null;
      // Siklus66: pending identik dengan engine yang baru
      // terpasang adalah no-op — hook yang memasang ulang
      // engine yang sama tidak menghabiskan batas putaran
      // lalu fail-closed padahal shared sudah benar.
      if (pending == null || identical(pending, current)) {
        if (firstError != null) {
          Error.throwWithStackTrace(firstError, firstTrace!);
        }
        return current;
      }
      if (pending.isDisposed || round == 2) {
        if (firstError != null) {
          Error.throwWithStackTrace(firstError, firstTrace!);
        }
        throw const SyncException('sync_unavailable');
      }
      current = pending;
    }
    return current;
  } finally {
    _installingShared = false;
    _pendingSharedInstall = null;
  }
}

({SyncEngine engine, Object? error, StackTrace? trace,
    bool disposeError}) _installSharedOnce(SyncEngine fresh) {
  SyncEngine.shared = fresh;
  // Jarum review60 #2: hook yang melempar tidak boleh
  // menghentikan hook lain (GetIt tetap sinkron pada
  // fresh) dan tidak mengubah shared yang sudah terpasang
  // — semua hook dicoba, error pertama diteruskan ke
  // pemanggil sesudahnya, keadaan akhir bukan campur.
  Object? firstError;
  StackTrace? firstTrace;
  // Jarum review61 #2: daftar hidup, bukan snapshot —
  // hook yang mendaftar hook lain tengah install
  // (gabung injector AY) dipanggil pada install yang
  // sama; null tengah install membersihkan sisa daftar
  // lama, hook yang didaftarkan sesudah null tetap
  // dipanggil; hook yang sama tidak dipanggil dua kali
  // dalam satu install walau didaftar ulang sesudah
  // null (dedupe per-install).
  final called = <void Function(SyncEngine)>{};
  while (true) {
    void Function(SyncEngine)? next;
    for (final hook in _sharedInstallHooks) {
      if (!called.contains(hook)) {
        next = hook;
        break;
      }
    }
    if (next == null) break;
    // Siklus67: flood registrasi hook tengah install
    // (closure beda terus, dedupe per-install tidak
    // menolong) berbatas 64 panggilan per install —
    // hook DI nyata segelintir; melewati batas
    // fail-closed bernama, shared tetap engine
    // terpasang, install tidak berputar tanpa henti.
    if (called.length >= 64) {
      firstError ??= const SyncException('sync_unavailable');
      firstTrace ??= StackTrace.current;
      break;
    }
    called.add(next);
    try {
      next(fresh);
    } catch (e, st) {
      firstError ??= e;
      firstTrace ??= st;
    }
  }
  // Siklus66: hook yang men-dispose engine yang baru
  // terpasang tidak meninggalkan shared menunjuk engine
  // mati sambil install sukses — shared dibersihkan
  // (requireSyncEngine fail-closed/revive) dan error
  // bernama diteruskan sesudah semua hook dicoba.
  var disposeError = false;
  if (fresh.isDisposed) {
    if (identical(SyncEngine.shared, fresh)) {
      SyncEngine.shared = null;
    }
    if (firstError == null) {
      firstError = const SyncException('sync_unavailable');
      firstTrace = StackTrace.current;
      disposeError = true;
    }
  }
  return (
    engine: fresh,
    error: firstError,
    trace: firstTrace,
    disposeError: disposeError,
  );
}

/// The live engine for [engine] (reviving a disposed
/// injection to the shared instance), or null when no live
/// engine exists — for never-throws callers (trigger/sink
/// flush) that report `sync_unavailable` as a result.
SyncEngine? liveSyncEngineOrNull(SyncEngine? engine) {
  try {
    return requireSyncEngine(engine);
  } on SyncException {
    return null;
  }
}

/// True when [payload] belongs to [profileId] scope (null = the
/// default profile, whose rows carry no `profile_id`).
bool syncRowInProfile(Map<String, dynamic> payload, String? profileId) {
  final rowProfile = payload['profile_id'];
  if (profileId == null) return rowProfile == null;
  return rowProfile == profileId;
}

/// Row view of an effective item, with the change-feed fields the
/// my-list store reads (`sync_id` / `sync_version` are the item's
/// `server_seq` under the C3 contract).
Map<String, dynamic> syncRowOf(SyncEffectiveItem item) => {
  ...?item.payload,
  'sync_id': item.serverSeq,
  'sync_version': item.serverSeq,
};

/// Runs a sync (push + pull) and throws the run's error when the
/// caller needs fresh server truth rather than a stale mirror.
/// Gate blocks and sign-in failures always throw; transient
/// network failures throw too, so stores keep their local copy and
/// their pending markers instead of merging a stale snapshot as if
/// it were current. A lease held by another device does not block
/// reads.
Future<void> syncOrThrow(SyncEngine engine) async {
  final result = await engine.syncNow();
  final error = result.errorCode;
  if (error != null && error != 'lease_held') {
    throw SyncException(error, block: result.block);
  }
}
