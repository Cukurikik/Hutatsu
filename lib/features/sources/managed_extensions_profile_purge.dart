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
/// SATU pemilik transisi: koordinator ini.
/// Langkah tambahan (store/consent terikat profil,
/// cache umum) didaftarkan ke koordinator yang sama
/// lewat konstruktor/DI atau [registerStep] pada
/// instance produksi — bukan koordinator transisi
/// kedua yang hidup tanpa urutan. Implementasi
/// store/consent dan cache umum tidak diimpor/
/// diduplikasi di sini; merge menyerahkan port-nya
/// lewat adapter di file ini. Sampai langkah nyata
/// itu terdaftar, data mereka tidak diklaim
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

/// Prioritas langkah purge bawaan/adapter. Kecil
/// jalan dulu; seri dipecah nama unik, jadi urutan
/// deterministik tanpa peduli urutan registrasi.
abstract final class ManagedExtensionsPurgePriorities {
  static const int fetcherIndex = 100;
  static const int packageCache = 200;
  static const int storeConsent = 300;
  static const int generalCache = 400;

  /// Langkah tambahan tanpa prioritas eksplisit.
  static const int additionalDefault = 500;

  /// Timer boot dijadwal ulang paling akhir, di
  /// belakang gerbang yang sudah diputuskan purge.
  static const int bootTimer = 900;
}

/// Jenis purge yang sedang berjalan.
enum ManagedExtensionsPurgeKind {
  /// Transisi identitas: gerbang baca ditutup
  /// sinkron sebelum langkah apa pun.
  transition,

  /// Hapus profil non-aktif: scope terhapus
  /// di-purge tanpa menutup baca profil aktif.
  deletedProfile,
}

/// Konteks satu purge yang diserahkan ke langkah/
/// port. [oldScope] scope profil lama yang
/// diketahui; null berarti tidak diketahui
/// (cold-start): bila [newIdentity] gated, port
/// wajib purge semua data terikat profil; bila
/// dewasa termuat, purge semua kecuali scope
/// [newIdentity] sendiri. Untuk
/// [ManagedExtensionsPurgeKind.deletedProfile],
/// [oldScope] adalah scope terhapus dan hanya
/// scope itu yang di-purge.
///
/// Langkah wajib idempoten: purge yang sama bisa
/// jalan lagi (retry, registrasi terlambat,
/// transisi beruntun) dengan scope yang sama.
///
/// [isStale] true bila purge yang lebih baru sudah
/// dimulai sesudah purge ini: hasil async yang
/// menyeberangi purge (fetch/cache/tulis) wajib
/// dibuang, bukan disajikan/ditulis di bawah
/// profil baru. Penghapusan idempoten WAJIB tetap
/// diselesaikan walau stale — isStale hanya
/// membuang hasil/tulis, bukan melewatkan purge.
class ManagedExtensionsPurgeContext {
  const ManagedExtensionsPurgeContext({
    required this.oldScope,
    required this.newIdentity,
    required this.kind,
    required this.generation,
    required bool Function() isCurrent,
  }) : _isCurrent = isCurrent;

  final String? oldScope;
  final ManagedExtensionsProfileIdentity newIdentity;
  final ManagedExtensionsPurgeKind kind;

  /// Nomor urut purge (naik tiap purge dimulai).
  final int generation;

  final bool Function() _isCurrent;

  bool get isCurrent => _isCurrent();
  bool get isStale => !_isCurrent();
}

/// Satu langkah purge bernama unik. Melempar =
/// gagal; koordinator tetap menjalankan langkah
/// lain dan tidak mengklaim bersih.
class ManagedExtensionsPurgeStep {
  const ManagedExtensionsPurgeStep({
    required this.name,
    required this.run,
    this.priority =
        ManagedExtensionsPurgePriorities
            .additionalDefault,
  }) : runWithContext = null;

  const ManagedExtensionsPurgeStep.withContext({
    required this.name,
    required this.runWithContext,
    this.priority =
        ManagedExtensionsPurgePriorities
            .additionalDefault,
  }) : run = null;

  /// Nama unik stabil, pola
  /// `^[a-z0-9][a-z0-9._-]{0,63}$`. Duplikat
  /// ditolak, yang pertama menang.
  final String name;
  final int priority;

  /// Bentuk lama: scope lama + identitas baru.
  final Future<void> Function(
    String? oldScope,
    ManagedExtensionsProfileIdentity newIdentity,
  )?
  run;

  /// Bentuk adapter: konteks penuh (jenis purge,
  /// generasi, [ManagedExtensionsPurgeContext.isStale]).
  final Future<void> Function(
    ManagedExtensionsPurgeContext context,
  )?
  runWithContext;

  Future<void> execute(
    ManagedExtensionsPurgeContext context,
  ) {
    final withContext = runWithContext;
    if (withContext != null) return withContext(context);
    return run!(context.oldScope, context.newIdentity);
  }

  /// Registrasi yang sama persis (nama, prioritas,
  /// fungsi yang sama) = idempoten, bukan duplikat
  /// yang ditolak.
  bool sameRegistrationAs(
    ManagedExtensionsPurgeStep other,
  ) =>
      name == other.name &&
      priority == other.priority &&
      run == other.run &&
      runWithContext == other.runWithContext;
}

/// Port purge milik wilayah lain (store/consent,
/// cache umum). Implementasinya hidup di wilayah
/// pemiliknya; koordinator ini hanya memanggilnya
/// di dalam satu transisi yang sama. Kontrak:
/// idempoten, melempar bila gagal (tidak pernah
/// mengklaim bersih diam-diam), hasil yang
/// menyeberangi purge dibuang lewat
/// [ManagedExtensionsPurgeContext.isStale] (tetap
/// menghapus walau stale), dan tidak menjalankan
/// kode arbitrer/ekstensi.
abstract interface class ManagedExtensionsPurgePort {
  Future<void> purge(
    ManagedExtensionsPurgeContext context,
  );
}

/// Adapter port dari fungsi biasa, untuk pemilik
/// yang belum punya kelas port.
class ManagedExtensionsFunctionPurgePort
    implements ManagedExtensionsPurgePort {
  const ManagedExtensionsFunctionPurgePort(this._purge);

  final Future<void> Function(
    ManagedExtensionsPurgeContext context,
  )
  _purge;

  @override
  Future<void> purge(
    ManagedExtensionsPurgeContext context,
  ) => _purge(context);
}

/// Langkah dari port apa pun dengan nama/prioritas
/// eksplisit.
ManagedExtensionsPurgeStep
managedExtensionsPurgeStepFromPort({
  required String name,
  required int priority,
  required ManagedExtensionsPurgePort port,
}) => ManagedExtensionsPurgeStep.withContext(
  name: name,
  priority: priority,
  runWithContext: port.purge,
);

/// Adapter siap pakai langkah store/consent
/// terikat profil (wilayah store/install). Merge
/// mendaftarkan port nyatanya; tanpa registrasi
/// itu consent/record tidak diklaim ter-purge.
ManagedExtensionsPurgeStep
managedExtensionsStoreConsentPurgeStep(
  ManagedExtensionsPurgePort port,
) => managedExtensionsPurgeStepFromPort(
  name: 'store-consent',
  priority:
      ManagedExtensionsPurgePriorities.storeConsent,
  port: port,
);

/// Adapter siap pakai langkah cache umum (cache
/// bersama di luar rantai Ekstensi Terkelola).
/// Merge mendaftarkan port nyatanya ke koordinator
/// ini, bukan koordinator transisi kedua.
ManagedExtensionsPurgeStep
managedExtensionsGeneralCachePurgeStep(
  ManagedExtensionsPurgePort port,
) => managedExtensionsPurgeStepFromPort(
  name: 'general-cache',
  priority:
      ManagedExtensionsPurgePriorities.generalCache,
  port: port,
);

enum ManagedExtensionsPurgeStepRegistrationStatus {
  /// Terdaftar; ikut transisi berikutnya, atau
  /// purge ulang langsung bila registrasi
  /// terlambat (lihat hasil registrasi).
  registered,

  /// Langkah yang sama persis sudah terdaftar;
  /// tidak dijalankan dua kali.
  alreadyRegistered,

  /// Nama sudah dipakai langkah lain: ditolak,
  /// yang pertama menang, langkah ini tidak
  /// pernah jalan.
  duplicateRejected,

  /// Nama tidak memenuhi pola nama unik: ditolak.
  invalidNameRejected,

  /// Tidak ada koordinator produksi yang hidup:
  /// ditolak jujur, tidak diantrekan diam-diam.
  /// Serahkan langkah lewat DI saat registrasi
  /// fetcher produksi, atau daftarkan sesudah
  /// koordinator terpasang.
  noCoordinatorRejected,
}

/// Hasil jujur registrasi langkah tambahan.
class ManagedExtensionsPurgeStepRegistration {
  const ManagedExtensionsPurgeStepRegistration({
    required this.status,
    required this.name,
    this.purge,
  });

  final ManagedExtensionsPurgeStepRegistrationStatus
  status;
  final String name;

  /// Purge ulang yang dipicu registrasi terlambat
  /// (gerbang sudah ditutup sinkron sebelum hasil
  /// ini kembali); null bila registrasi tepat
  /// waktu/idempoten/ditolak.
  final Future<ManagedExtensionsPurgeResult>? purge;

  bool get accepted =>
      status ==
          ManagedExtensionsPurgeStepRegistrationStatus
              .registered ||
      status ==
          ManagedExtensionsPurgeStepRegistrationStatus
              .alreadyRegistered;
}

/// Hasil jujur satu purge. [clean] hanya true
/// bila semua langkah selesai tanpa lemparan.
class ManagedExtensionsPurgeResult {
  const ManagedExtensionsPurgeResult({
    required this.clean,
    required this.failedSteps,
    required this.generation,
    this.kind = ManagedExtensionsPurgeKind.transition,
  });

  final bool clean;
  final List<String> failedSteps;
  final int generation;
  final ManagedExtensionsPurgeKind kind;
}

/// Koordinator purge jalur profil: satu-satunya
/// pemilik transisi. Satu instance produksi
/// (dipegang [production]); test membuat instance
/// sendiri dengan langkah suntikan. Langkah
/// tambahan wilayah lain didaftarkan ke instance
/// ini, bukan koordinator kedua.
class ManagedExtensionsProfilePurgeCoordinator {
  ManagedExtensionsProfilePurgeCoordinator({
    required ManagedExtensionsProfileIdentityReader
    identityReader,
    required List<ManagedExtensionsPurgeStep> steps,
    List<void Function()> syncClears = const [],
  }) : _identityReader = identityReader,
       _syncClears = List.unmodifiable(syncClears) {
    for (final step in steps) {
      _registerInitial(step);
    }
  }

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

  static final RegExp _stepNamePattern = RegExp(
    r'^[a-z0-9][a-z0-9._-]{0,63}$',
  );

  /// Nama langkah gagal sinkron mengosongkan
  /// snapshot katalog; dinamai seperti langkah
  /// lain, gerbang tidak dibuka karenanya.
  static const String syncClearStepName = 'sync-clear';

  final ManagedExtensionsProfileIdentityReader
  _identityReader;
  final List<void Function()> _syncClears;
  final Map<String, ManagedExtensionsPurgeStep>
  _stepsByName = {};
  final List<String> _rejectedStepNames = [];

  ManagedExtensionsProfileIdentity? _last;
  var _generation = 0;

  /// Generasi transisi saja: hanya purge transisi
  /// terbaru yang membuka gerbang. Purge hapus
  /// profil tidak menaikkan ini, jadi hapus profil
  /// di tengah transisi tidak mengunci gerbang
  /// selamanya.
  var _transitionGeneration = 0;

  /// Scope lama + identitas purge transisi
  /// terakhir, untuk retry dan registrasi
  /// terlambat.
  String? _lastTransitionOldScope;
  ManagedExtensionsProfileIdentity? _lastTransitionNext;
  String? _failedOldScope;
  var _purgeFailed = false;
  var _readsAllowed = true;
  List<String> _transitionFailedSteps = const [];
  final Map<String, List<String>>
  _deletedFailedByScope = {};
  final Set<String> _deletedScopesSeen = {};
  Future<void> _queue = Future<void>.value();
  final List<(Listenable, VoidCallback)> _attached = [];

  /// Baca cache/index hanya boleh bila tidak ada
  /// purge pending/gagal. Gerbang Kids/incognito/
  /// identitas tetap diperiksa terpisah di tiap
  /// lapis; ini gerbang tambahan transisi.
  bool get readsAllowed => _readsAllowed;

  int get generation => _generation;

  /// Nama langkah terdaftar dalam urutan jalan
  /// deterministik (prioritas, lalu nama). Merge
  /// memeriksa ini untuk membuktikan langkah
  /// nyatanya benar-benar terdaftar.
  List<String> get registeredStepNames =>
      List.unmodifiable(
        _orderedSteps().map((step) => step.name),
      );

  bool hasStep(String name) =>
      _stepsByName.containsKey(name);

  /// Nama langkah konstruktor yang ditolak
  /// (duplikat/nama tidak valid, pertama menang).
  List<String> get rejectedStepNames =>
      List.unmodifiable(_rejectedStepNames);

  /// Langkah yang gagal pada purge terakhir
  /// (transisi + hapus profil, urutan registrasi).
  /// Tidak pernah berisi pesan mentah/scope.
  List<String> get lastFailedSteps {
    final failed = <String>{
      ..._transitionFailedSteps,
      for (final steps in _deletedFailedByScope.values)
        ...steps,
    };
    return List.unmodifiable([
      if (failed.contains(syncClearStepName))
        syncClearStepName,
      for (final name in registeredStepNames)
        if (failed.contains(name)) name,
      // Jaring pengaman nama di luar registry:
      for (final name in failed)
        if (name != syncClearStepName &&
            !_stepsByName.containsKey(name))
          name,
    ]);
  }

  /// Jumlah scope hapus-profil yang purge-nya
  /// masih gagal (scope sendiri tidak diekspos).
  int get failedDeletedPurgeCount =>
      _deletedFailedByScope.length;

  bool get hasFailedPurge =>
      _purgeFailed || _deletedFailedByScope.isNotEmpty;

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

  void _registerInitial(
    ManagedExtensionsPurgeStep step,
  ) {
    if (!_stepNamePattern.hasMatch(step.name) ||
        _stepsByName.containsKey(step.name)) {
      _rejectedStepNames.add(step.name);
      return;
    }
    _stepsByName[step.name] = step;
  }

  List<ManagedExtensionsPurgeStep> _orderedSteps() {
    final steps = _stepsByName.values.toList()
      ..sort((a, b) {
        final byPriority = a.priority.compareTo(
          b.priority,
        );
        return byPriority != 0
            ? byPriority
            : a.name.compareTo(b.name);
      });
    return List.unmodifiable(steps);
  }

  /// Daftarkan langkah purge tambahan ke pemilik
  /// transisi yang sama.
  ///
  /// - Nama unik: duplikat ditolak, pertama
  ///   menang; langkah yang sama persis idempoten.
  /// - Urutan jalan deterministik prioritas/nama,
  ///   bukan urutan registrasi.
  /// - Tepat waktu (belum ada transisi/hapus
  ///   profil): ikut purge berikutnya, tanpa
  ///   purge sekarang.
  /// - Terlambat (transisi/hapus profil sudah
  ///   pernah jalan, sedang jalan, atau gagal):
  ///   gerbang ditutup SINKRON dan purge ulang
  ///   scope lama terakhir + scope terhapus yang
  ///   pernah terlihat diantrekan serial, supaya
  ///   langkah baru tidak pernah terlewat lalu
  ///   gerbang dibuka mengklaim bersih. Hasil
  ///   registrasi membawa future purge itu; hanya
  ///   purge ulang terbaru yang bersih membuka
  ///   gerbang lagi.
  /// - Snapshot langkah diambil saat purge
  ///   dimulai: registrasi di tengah purge tidak
  ///   mengubah purge berjalan, melainkan memicu
  ///   purge ulang di belakangnya.
  ManagedExtensionsPurgeStepRegistration registerStep(
    ManagedExtensionsPurgeStep step,
  ) {
    if (!_stepNamePattern.hasMatch(step.name)) {
      return ManagedExtensionsPurgeStepRegistration(
        status:
            ManagedExtensionsPurgeStepRegistrationStatus
                .invalidNameRejected,
        name: step.name,
      );
    }
    final existing = _stepsByName[step.name];
    if (existing != null) {
      return ManagedExtensionsPurgeStepRegistration(
        status: existing.sameRegistrationAs(step)
            ? ManagedExtensionsPurgeStepRegistrationStatus
                  .alreadyRegistered
            : ManagedExtensionsPurgeStepRegistrationStatus
                  .duplicateRejected,
        name: step.name,
      );
    }
    _stepsByName[step.name] = step;
    final late =
        _transitionGeneration > 0 ||
        _deletedScopesSeen.isNotEmpty;
    if (!late) {
      return ManagedExtensionsPurgeStepRegistration(
        status:
            ManagedExtensionsPurgeStepRegistrationStatus
                .registered,
        name: step.name,
      );
    }
    final purges = <Future<ManagedExtensionsPurgeResult>>[
      if (_transitionGeneration > 0)
        _beginPurge(
          oldScope: _lastTransitionOldScope,
          next: _last ?? _lastTransitionNext!,
        ),
      for (final scope in _deletedScopesSeen)
        if (scope != _lastTransitionOldScope)
          _purgeDeletedScope(scope),
    ];
    return ManagedExtensionsPurgeStepRegistration(
      status:
          ManagedExtensionsPurgeStepRegistrationStatus
              .registered,
      name: step.name,
      purge: _combine(purges),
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
    final deleted = <String>{};
    if (previous.loaded &&
        next.loaded &&
        previous.owner != null &&
        previous.owner == next.owner) {
      deleted.addAll(
        previous.profileIds.difference(next.profileIds),
      );
    }
    if (previous.key != next.key) {
      final purges = <Future<ManagedExtensionsPurgeResult>>[
        _beginPurge(
          oldScope: previous.scope,
          next: next,
        ),
      ];
      // Scope terhapus yang sama dengan scope lama
      // sudah ter-purge transisi; jangan dobel.
      deleted.removeWhere(
        (id) => '${next.owner}:$id' == previous.scope,
      );
      for (final id in deleted) {
        purges.add(
          purgeDeletedProfile(next.owner!, id),
        );
      }
      return _combine(purges);
    }
    // Identitas sama mendarat lagi: jalur pulih
    // purge gagal (transisi dan/atau hapus
    // profil), bukan tetap terkunci tanpa retry.
    // Hapus profil baru pada identitas sama tetap
    // di-purge tanpa menutup baca aktif.
    final purges = <Future<ManagedExtensionsPurgeResult>>[];
    if (_purgeFailed && !_readsAllowed) {
      purges.add(
        _beginPurge(
          oldScope: _failedOldScope,
          next: next,
        ),
      );
    }
    final deletedScopes = {
      for (final id in deleted) '${next.owner}:$id',
    };
    for (final id in deleted) {
      purges.add(purgeDeletedProfile(next.owner!, id));
    }
    for (final scope
        in _deletedFailedByScope.keys.toList()) {
      if (!deletedScopes.contains(scope)) {
        purges.add(_purgeDeletedScope(scope));
      }
    }
    if (purges.isEmpty) return null;
    return _combine(purges);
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
    return _purgeDeletedScope('$owner:$profileId');
  }

  Future<ManagedExtensionsPurgeResult>
  _purgeDeletedScope(String scope) {
    _deletedScopesSeen.add(scope);
    final identity = _last ?? _readIdentity();
    final generation = ++_generation;
    final steps = _orderedSteps();
    final context = ManagedExtensionsPurgeContext(
      oldScope: scope,
      newIdentity: identity,
      kind: ManagedExtensionsPurgeKind.deletedProfile,
      generation: generation,
      isCurrent: () => generation == _generation,
    );
    return _enqueue(() async {
      final failed = await _runSteps(steps, context);
      if (failed.isEmpty) {
        _deletedFailedByScope.remove(scope);
      } else {
        _deletedFailedByScope[scope] = failed;
      }
      return ManagedExtensionsPurgeResult(
        clean: failed.isEmpty,
        failedSteps: failed,
        generation: generation,
        kind: ManagedExtensionsPurgeKind.deletedProfile,
      );
    });
  }

  /// Coba lagi purge yang gagal (transisi lebih
  /// dulu, lalu hapus profil), serial di antrean
  /// yang sama. Null bila tidak ada yang gagal —
  /// tidak mengklaim bersih untuk purge yang
  /// tidak pernah jalan. Gerbang transisi hanya
  /// dibuka retry transisi terbaru yang bersih;
  /// kegagalan hapus profil tidak mengunci baca
  /// aktif tetapi hasil gabungan tetap tidak
  /// bersih dan langkahnya dinamai.
  Future<ManagedExtensionsPurgeResult>?
  retryFailedPurges() {
    final purges = <Future<ManagedExtensionsPurgeResult>>[];
    if (_purgeFailed) {
      purges.add(
        _beginPurge(
          oldScope: _failedOldScope,
          next: _last ?? _lastTransitionNext!,
        ),
      );
    }
    for (final scope
        in _deletedFailedByScope.keys.toList()) {
      purges.add(_purgeDeletedScope(scope));
    }
    if (purges.isEmpty) return null;
    return _combine(purges);
  }

  Future<ManagedExtensionsPurgeResult> _beginPurge({
    required String? oldScope,
    required ManagedExtensionsProfileIdentity next,
  }) {
    final generation = ++_generation;
    final transition = ++_transitionGeneration;
    _lastTransitionOldScope = oldScope;
    _lastTransitionNext = next;
    // Snapshot langkah SINKRON: registrasi di
    // tengah purge tidak mengubah purge ini;
    // registrasi terlambat memicu purge ulang
    // sendiri di belakangnya.
    final steps = _orderedSteps();
    // Tutup baca + kosongkan snapshot SINKRON,
    // sebelum await/langkah apa pun: profil baru
    // tidak pernah melihat katalog profil lama.
    _readsAllowed = false;
    var syncClearFailed = false;
    for (final clear in _syncClears) {
      try {
        clear();
      } catch (_) {
        // Snapshot yang gagal dikosongkan dinamai
        // dan menahan gerbang: purge bersih tidak
        // boleh membuka baca di atas snapshot lama.
        syncClearFailed = true;
      }
    }
    final context = ManagedExtensionsPurgeContext(
      oldScope: oldScope,
      newIdentity: next,
      kind: ManagedExtensionsPurgeKind.transition,
      generation: generation,
      isCurrent: () =>
          transition == _transitionGeneration,
    );
    return _enqueue(() async {
      final stepFailed = await _runSteps(steps, context);
      final failed = List<String>.unmodifiable([
        if (syncClearFailed) syncClearStepName,
        ...stepFailed,
      ]);
      // Hanya purge transisi terbaru yang bersih
      // membuka lagi. Purge lama yang selesai
      // belakangan tidak membuka gerbang transisi
      // yang lebih baru, dan purge gagal tetap
      // tertutup sampai retry/transisi berikutnya
      // berhasil purge.
      if (transition == _transitionGeneration) {
        _transitionFailedSteps = failed;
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

  /// Semua langkah snapshot jalan serial walau
  /// satu gagal; kegagalan dinamai urutan jalan.
  Future<List<String>> _runSteps(
    List<ManagedExtensionsPurgeStep> steps,
    ManagedExtensionsPurgeContext context,
  ) async {
    final failed = <String>[];
    for (final step in steps) {
      try {
        await step.execute(context);
      } catch (_) {
        failed.add(step.name);
      }
    }
    return List.unmodifiable(failed);
  }

  /// Gabungan hasil beberapa purge antre: bersih
  /// hanya bila semuanya bersih, kegagalan
  /// dinamai tanpa duplikat urutan registrasi.
  Future<ManagedExtensionsPurgeResult> _combine(
    List<Future<ManagedExtensionsPurgeResult>> purges,
  ) async {
    final results = await Future.wait(purges);
    if (results.length == 1) return results.single;
    final failed = <String>{
      for (final result in results)
        ...result.failedSteps,
    };
    return ManagedExtensionsPurgeResult(
      clean: results.every((result) => result.clean),
      failedSteps: List.unmodifiable([
        if (failed.contains(syncClearStepName))
          syncClearStepName,
        for (final name in registeredStepNames)
          if (failed.contains(name)) name,
      ]),
      generation: results.last.generation,
      kind: results.last.kind,
    );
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

/// Daftarkan langkah tambahan ke koordinator
/// produksi yang hidup (satu pemilik transisi).
/// Tanpa koordinator: ditolak jujur
/// [ManagedExtensionsPurgeStepRegistrationStatus
/// .noCoordinatorRejected], tidak diantrekan
/// diam-diam — serahkan langkah lewat DI
/// registrasi fetcher produksi atau daftarkan
/// sesudah koordinator terpasang.
ManagedExtensionsPurgeStepRegistration
registerManagedExtensionsProductionPurgeStep(
  ManagedExtensionsPurgeStep step,
) {
  final coordinator =
      ManagedExtensionsProfilePurgeCoordinator.production;
  if (coordinator == null) {
    return ManagedExtensionsPurgeStepRegistration(
      status:
          ManagedExtensionsPurgeStepRegistrationStatus
              .noCoordinatorRejected,
      name: step.name,
    );
  }
  return coordinator.registerStep(step);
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
