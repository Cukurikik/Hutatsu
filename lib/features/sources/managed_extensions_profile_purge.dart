/// Purge jalur profil Ekstensi Terkelola (sisi
/// fetcher/envelope/cache/seam box7).
///
/// Setiap perubahan identitas/profil — ganti profil,
/// logout/ganti akun, flip Kids, masuk/keluar
/// incognito, cold-start langsung Kids/incognito,
/// hapus profil non-aktif — wajib membersihkan atau
/// menutup akses data profil lama sebelum profil
/// baru membaca apa pun:
///
/// - gerbang purge ditutup SINKRON di giliran yang
///   sama dengan perubahan identitas (snapshot
///   katalog dikosongkan saat itu juga), jadi tidak
///   ada jendela baca cache/index profil lama;
/// - langkah purge berjalan serial, semua langkah
///   tetap jalan walau satu gagal, kegagalan
///   dinamai, dan hasil tidak pernah mengklaim
///   bersih bila ada langkah gagal;
/// - purge gagal/pending = baca tetap tertutup
///   fail-closed; hanya purge terbaru yang bersih
///   membuka lagi;
/// - hasil fetch yang menyeberangi purge dibuang
///   lewat generasi di fetcher/seam/sumber katalog
///   (lihat masing-masing), pemanggil profil baru
///   tidak bergabung flight profil lama;
/// - timer retry/boot profil lama dibatalkan dan
///   dijadwal ulang di belakang gerbang baru.
///
/// Koordinator purge cache umum daytona2
/// (HomeCache/gambar/IndexCache) tidak diduplikasi
/// di sini; file ini hanya menutup data Ekstensi
/// Terkelola milik rantai box7. Consent/record
/// terikat profil milik store box6 — saat merge,
/// langkah purge store/consent ditambahkan sebagai
/// langkah koordinator ini (atau koordinator
/// daytona2) supaya satu transisi membersihkan
/// semuanya; sampai itu consent tidak diklaim
/// ter-purge dari sini. Komunitas tidak pernah
/// pasang otomatis, kode arbitrer tidak dijalankan,
/// pin produksi kosong tetap fail-closed.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/di/injector.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import 'managed_extensions_transport_cache.dart';
import 'managed_extensions_tv_screen.dart';
import 'managed_extensions_tv_wiring.dart';

/// Potret identitas yang menentukan kepemilikan
/// data Ekstensi Terkelola. [scope] adalah
/// `owner:dataProfileId` hanya bila identitas
/// termuat untuk pengguna saat ini; selain itu
/// null (fail-closed, bukan scope tamu karangan).
class ManagedExtensionsProfileIdentity {
  const ManagedExtensionsProfileIdentity({
    required this.loaded,
    required this.scope,
    required this.owner,
    required this.isKids,
    required this.incognito,
    this.profileIds = const {},
  });

  final bool loaded;
  final String? scope;
  final String? owner;
  final bool isKids;
  final bool incognito;

  /// Id profil milik [owner] yang terlihat saat ini
  /// (deteksi hapus profil non-aktif lewat selisih
  /// himpunan pada owner yang sama).
  final Set<String> profileIds;

  /// Gerbang dasar tertutup: Kids/incognito/belum
  /// termuat tidak pernah membaca cache/fetch.
  bool get gated => !loaded || isKids || incognito;

  String get key =>
      '$loaded|${scope ?? ''}|$isKids|$incognito';
}

typedef ManagedExtensionsProfileIdentityReader =
    ManagedExtensionsProfileIdentity Function();

/// Satu langkah purge bernama. Melempar = gagal;
/// koordinator tetap menjalankan langkah lain dan
/// tidak mengklaim bersih.
class ManagedExtensionsPurgeStep {
  const ManagedExtensionsPurgeStep({
    required this.name,
    required this.run,
  });

  final String name;

  /// [oldScope] scope profil lama yang diketahui
  /// (null bila tidak diketahui, mis. cold-start
  /// gated — langkah cache paket wajib purge
  /// semua), [newIdentity] identitas sesudah
  /// transisi.
  final Future<void> Function(
    String? oldScope,
    ManagedExtensionsProfileIdentity newIdentity,
  )
  run;
}

/// Hasil jujur satu purge. [clean] hanya true
/// bila semua langkah selesai tanpa lemparan.
class ManagedExtensionsPurgeResult {
  const ManagedExtensionsPurgeResult({
    required this.clean,
    required this.failedSteps,
    required this.generation,
  });

  final bool clean;
  final List<String> failedSteps;
  final int generation;
}

/// Koordinator purge jalur profil. Satu instance
/// produksi (dipegang [production]); test membuat
/// instance sendiri dengan langkah suntikan.
class ManagedExtensionsProfilePurgeCoordinator {
  ManagedExtensionsProfilePurgeCoordinator({
    required ManagedExtensionsProfileIdentityReader
    identityReader,
    required List<ManagedExtensionsPurgeStep> steps,
    List<void Function()> syncClears = const [],
  }) : _identityReader = identityReader,
       _steps = List.unmodifiable(steps),
       _syncClears = List.unmodifiable(syncClears);

  /// Instance produksi yang dipasang wiring DI;
  /// merge memakai seam/fetcher yang sama lewat
  /// koordinator ini, bukan instance kedua.
  static ManagedExtensionsProfilePurgeCoordinator?
  production;

  /// Seam transport/cache paket produksi yang
  /// di-purge koordinator ini; wiring merge memakai
  /// instance ini untuk pipeline/loader.
  ManagedExtensionsTransportCacheSeam?
  transportCacheSeam;

  final ManagedExtensionsProfileIdentityReader
  _identityReader;
  final List<ManagedExtensionsPurgeStep> _steps;
  final List<void Function()> _syncClears;

  ManagedExtensionsProfileIdentity? _last;
  var _generation = 0;

  /// Generasi transisi saja: hanya purge transisi
  /// terbaru yang membuka gerbang. Purge hapus
  /// profil tidak menaikkan ini, jadi hapus profil
  /// di tengah transisi tidak mengunci gerbang
  /// selamanya.
  var _transitionGeneration = 0;

  /// Scope lama purge transisi terakhir yang gagal,
  /// untuk retry saat identitas mendarat lagi.
  String? _failedOldScope;
  var _purgeFailed = false;
  var _readsAllowed = true;
  List<String> _lastFailedSteps = const [];
  Future<void> _queue = Future<void>.value();
  final List<(Listenable, VoidCallback)> _attached = [];

  /// Baca cache/index hanya boleh bila tidak ada
  /// purge pending/gagal. Gerbang Kids/incognito/
  /// identitas tetap diperiksa terpisah di tiap
  /// lapis; ini gerbang tambahan transisi.
  bool get readsAllowed => _readsAllowed;

  int get generation => _generation;

  /// Langkah yang gagal pada purge terakhir
  /// (kosong bila bersih). Tidak pernah berisi
  /// pesan mentah/scope.
  List<String> get lastFailedSteps => _lastFailedSteps;

  /// Gerbang TV yang sudah dilipat gerbang purge:
  /// purge pending/gagal menutup identitas, jadi
  /// fetcher/sumber/boot nol fetch nol baca cache.
  ManagedExtensionsTvGate gateWithPurge(
    ManagedExtensionsTvGate base,
  ) {
    if (_readsAllowed) return base;
    return ManagedExtensionsTvGate(
      identityLoaded: false,
      isKids: base.isKids,
      incognito: base.incognito,
      adultToggle: base.adultToggle,
    );
  }

  /// Pasang listener jalur profil nyata:
  /// [ViewerProfileStore.contextRevision] (ganti
  /// profil, logout/transisi akun, flip Kids),
  /// [ViewerProfileStore.identityRevision] (setiap
  /// identitas mendarat, termasuk cold-start
  /// pertama Kids/incognito), revisi daftar profil
  /// (hapus profil non-aktif), dan
  /// [IncognitoMode.notifier] (masuk DAN keluar).
  /// Idempoten per koordinator.
  void attachProductionListeners() {
    if (_attached.isNotEmpty) return;
    // Baseline saat pasang: produksi memasang
    // sebelum profil termuat, jadi pendaratan
    // pertama adalah transisi yang di-purge.
    _last ??= _readIdentity();
    void onChange() => handleIdentityMaybeChanged();
    if (sl.isRegistered<ViewerProfileStore>()) {
      final store = sl<ViewerProfileStore>();
      for (final listenable in <Listenable>[
        store.contextRevision,
        store.identityRevision,
        store.revision,
      ]) {
        listenable.addListener(onChange);
        _attached.add((listenable, onChange));
      }
    }
    IncognitoMode.notifier.addListener(onChange);
    _attached.add((IncognitoMode.notifier, onChange));
    // Incognito bisa sudah menyala sebelum listener
    // terpasang (cold-start incognito): nilai
    // baseline di atas sudah memuatnya dan
    // pendaratan identitas berikutnya memicu purge.
  }

  void detach() {
    for (final (listenable, callback) in _attached) {
      listenable.removeListener(callback);
    }
    _attached.clear();
  }

  ManagedExtensionsProfileIdentity _readIdentity() {
    try {
      return _identityReader();
    } catch (_) {
      // Pembaca identitas rusak = belum termuat,
      // fail-closed; transisi ke keadaan ini
      // memicu purge seperti logout.
      return const ManagedExtensionsProfileIdentity(
        loaded: false,
        scope: null,
        owner: null,
        isKids: true,
        incognito: false,
      );
    }
  }

  /// Titik masuk semua jalur perubahan identitas.
  /// Sinkron menutup gerbang + mengosongkan
  /// snapshot bila identitas benar-benar berubah;
  /// purge async berjalan serial sesudahnya.
  /// Mengembalikan future hasil purge yang dipicu
  /// (atau null bila tidak ada perubahan), supaya
  /// test/merge bisa menunggu tanpa menebak.
  Future<ManagedExtensionsPurgeResult>?
  handleIdentityMaybeChanged() {
    final next = _readIdentity();
    final previous = _last;
    _last = next;
    if (previous == null) {
      // Observasi pertama tanpa baseline pasang:
      // hanya keadaan gated yang wajib purge
      // (data sesi/profil sebelumnya tidak boleh
      // tertinggal terbaca); dewasa termuat jadi
      // baseline tanpa menghapus cache-nya sendiri.
      if (!next.gated) return null;
      return _beginPurge(oldScope: null, next: next);
    }
    // Hapus profil non-aktif: owner sama, id
    // hilang dari daftar. Purge scope terhapus
    // tanpa menutup baca profil aktif (kecuali
    // yang terhapus adalah scope aktif — itu
    // tertangkap transisi identitas di bawah).
    if (previous.key == next.key &&
        _purgeFailed &&
        !_readsAllowed) {
      // Identitas mendarat lagi sesudah purge gagal
      // (reload/revisi): coba purge lagi dengan
      // scope lama yang sama, bukan tetap terkunci
      // tanpa jalur pulih. Selama retry pending
      // gerbang tetap tertutup.
      return _beginPurge(
        oldScope: _failedOldScope,
        next: next,
      );
    }
    final deleted = <String>{};
    if (previous.loaded &&
        next.loaded &&
        previous.owner != null &&
        previous.owner == next.owner) {
      deleted.addAll(
        previous.profileIds.difference(next.profileIds),
      );
    }
    Future<ManagedExtensionsPurgeResult>? result;
    if (previous.key != next.key) {
      result = _beginPurge(
        oldScope: previous.scope,
        next: next,
      );
      // Scope terhapus yang sama dengan scope lama
      // sudah ter-purge transisi; jangan dobel.
      deleted.removeWhere(
        (id) => '${next.owner}:$id' == previous.scope,
      );
    }
    for (final id in deleted) {
      result = purgeDeletedProfile(next.owner!, id);
    }
    return result;
  }

  /// Purge scope profil yang dihapus (non-aktif).
  /// Serial dengan purge transisi; kegagalan
  /// dilaporkan jujur dan scope itu tidak pernah
  /// diklaim bersih. Baca profil aktif tidak
  /// ditutup, tetapi langkah bersama (cache index)
  /// tetap membatalkan flight lama lewat generasi
  /// fetcher.
  Future<ManagedExtensionsPurgeResult>
  purgeDeletedProfile(String owner, String profileId) {
    final scope = '$owner:$profileId';
    final identity = _readIdentity();
    final generation = _generation;
    return _enqueue(() async {
      final failed = await _runSteps(scope, identity);
      _lastFailedSteps = failed;
      return ManagedExtensionsPurgeResult(
        clean: failed.isEmpty,
        failedSteps: failed,
        generation: generation,
      );
    });
  }

  Future<ManagedExtensionsPurgeResult> _beginPurge({
    required String? oldScope,
    required ManagedExtensionsProfileIdentity next,
  }) {
    final generation = ++_generation;
    final transition = ++_transitionGeneration;
    // Tutup baca + kosongkan snapshot SINKRON,
    // sebelum await apa pun: profil baru tidak
    // pernah melihat katalog profil lama.
    _readsAllowed = false;
    for (final clear in _syncClears) {
      try {
        clear();
      } catch (_) {
        // Clear sinkron rusak tidak boleh membuka
        // gerbang; langkah async tetap berjalan
        // dan gerbang hanya dibuka purge bersih.
      }
    }
    return _enqueue(() async {
      final failed = await _runSteps(oldScope, next);
      _lastFailedSteps = failed;
      // Hanya purge transisi terbaru yang bersih
      // membuka lagi. Purge lama yang selesai
      // belakangan tidak membuka gerbang transisi
      // yang lebih baru, dan purge gagal tetap
      // tertutup sampai transisi berikutnya
      // berhasil purge.
      if (transition == _transitionGeneration) {
        _purgeFailed = failed.isNotEmpty;
        _failedOldScope =
            failed.isEmpty ? null : oldScope;
        if (failed.isEmpty) _readsAllowed = true;
      }
      return ManagedExtensionsPurgeResult(
        clean: failed.isEmpty,
        failedSteps: failed,
        generation: generation,
      );
    });
  }

  Future<List<String>> _runSteps(
    String? oldScope,
    ManagedExtensionsProfileIdentity next,
  ) async {
    final failed = <String>[];
    for (final step in _steps) {
      try {
        await step.run(oldScope, next);
      } catch (_) {
        failed.add(step.name);
      }
    }
    return List.unmodifiable(failed);
  }

  Future<ManagedExtensionsPurgeResult> _enqueue(
    Future<ManagedExtensionsPurgeResult> Function() job,
  ) {
    final result = _queue.then((_) => job());
    // Antrean tidak boleh mati karena satu purge
    // melempar (langkah sudah ditangkap; ini jaring
    // pengaman koordinator sendiri).
    _queue = result.then<void>(
      (_) {},
      onError: (Object _) {},
    );
    return result;
  }

  /// Tunggu semua purge antre selesai (test/merge;
  /// jalur produksi tidak pernah menunggu purge
  /// untuk boot/UI).
  Future<void> get settled => _queue;
}

/// Pembaca identitas produksi dari store nyata.
/// Store belum terdaftar/belum termuat untuk
/// pengguna saat ini = gated fail-closed.
ManagedExtensionsProfileIdentity
managedExtensionsProductionProfileIdentity() {
  if (!sl.isRegistered<ViewerProfileStore>()) {
    return ManagedExtensionsProfileIdentity(
      loaded: false,
      scope: null,
      owner: null,
      isKids: true,
      incognito: IncognitoMode.on,
    );
  }
  final store = sl<ViewerProfileStore>();
  final loaded = store.isLoadedForCurrentUser;
  return ManagedExtensionsProfileIdentity(
    loaded: loaded,
    scope: loaded ? store.torrentIdentity : null,
    owner: loaded ? store.ownerKey : null,
    isKids: store.activeProfile.isKids,
    incognito: IncognitoMode.on,
    profileIds: loaded
        ? store.profiles.map((p) => p.id.value).toSet()
        : const {},
  );
}

/// Gerbang produksi terlipat purge: dipakai
/// fetcher, sumber katalog, dan penjadwal boot
/// supaya ketiganya tertutup selama purge
/// pending/gagal, di atas gerbang
/// Kids/incognito/identitas yang sudah ada.
ManagedExtensionsTvGate
managedExtensionsGateWithProfilePurge() {
  final base = managedExtensionsTvGate();
  final coordinator =
      ManagedExtensionsProfilePurgeCoordinator.production;
  if (coordinator == null) return base;
  return coordinator.gateWithPurge(base);
}
