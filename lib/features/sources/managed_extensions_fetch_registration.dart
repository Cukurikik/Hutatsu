/// Registrasi seam fetch Ekstensi Terkelola: kelas
/// sumber katalog ([ManagedExtensionsTvCatalogSource])
/// dari seam fetch index, supaya layar TV/phone
/// membaca snapshot hidup yang sama. Fungsi
/// registrasi DI-nya di
/// `lib/core/di/managed_extensions_fetch_di.dart`
/// (semua registrasi GetIt hidup di core/di).
///
/// Lapisan ini TIDAK mengambil index sendiri. Fetch
/// nyata (origin publik R2, cap aliran, timeout,
/// redirect mati, blacklist, 429/Retry-After, cache
/// terakhir bagus, anti-rollback, verifikasi
/// Ed25519/hash) adalah kontrak ronde fetch/cache
/// yang sudah PASS di branch-nya; di sini seam itu
/// diserahkan sebagai [ManagedExtensionsIndexFetch]
/// dan hasilnya dipetakan jujur ke snapshot katalog.
/// Adapter satu baris saat merge menyambungkan
/// fetcher produksi ke typedef ini; sampai itu
/// produksi tetap kosong jujur "index belum
/// diterbitkan" dan tidak ada klaim live.
///
/// Aturan lapisan registrasi (pertahanan berlapis,
/// tidak melemahkan kontrak fetch):
/// - gerbang profil diperiksa sebelum fetch dimulai
///   DAN sesudah hasil kembali: identitas belum
///   termuat/Kids/incognito = nol fetch, hasil yang
///   kembali sesudah gerbang tertutup dibuang;
/// - backoff dihormati: refresh sebelum `retryAt`
///   (termasuk Retry-After 429) tidak menembak fetch;
/// - satu fetch berjalan: refresh konkuren berbagi
///   hasil yang sama, tidak menimpa urutan;
/// - kandidat rusak/basi/rollback tidak menimpa
///   katalog terakhir bagus: kegagalan hanya
///   mengubah status offline + jadwal retry;
/// - anti-rollback lapisan registrasi: index lebih
///   tua dari yang tampil, atau segenerasi tetapi
///   sidik sumber berbeda, ditolak;
/// - resmi terkelola otomatis tidak pernah sampai ke
///   callback pasang komunitas; komunitas hanya
///   diteruskan bila manual, gerbang terbuka, dan
///   katalog tidak offline — pilihan eksplisit user
///   + dialog konfirmasi tetap milik layar.
library;

import 'dart:async';

import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import 'managed_extensions_offline_status.dart';
import 'managed_extensions_tv_screen.dart';
import 'managed_extensions_tv_wiring.dart';

/// Jenis kegagalan fetch index di seam registrasi.
/// Memetakan status terstruktur rantai fetch PASS
/// (notConfigured/gateBlocked/rateLimited/
/// networkFailed/invalidIndex/rollbackRejected/
/// staleOrInvalidCache/noSource) tanpa pesan mentah:
/// URL index tidak pernah sampai lapisan ini.
enum ManagedExtensionsFetchFailure {
  none,
  notConfigured,
  gateBlocked,
  rateLimited,
  network,
  invalidIndex,

  /// Envelope index ditolak verifier Ed25519/pin:
  /// tak bertanda tangan, kunci tak dikenal, tanda
  /// tangan salah, atau pin produksi belum diisi.
  signatureRejected,
  rollbackRejected,
  staleOrInvalidCache,
  noSource,
}

/// Hasil satu fetch index dari seam host. [sources]
/// adalah sumber katalog yang sudah direncanakan
/// host (resmi hanya lahir dari verifikasi host,
/// komunitas berlabel belum terverifikasi); lapisan
/// registrasi tidak mengarang kepercayaan sendiri.
class ManagedExtensionsFetchOutcome {
  const ManagedExtensionsFetchOutcome({
    this.sources = const [],
    this.statuses = const {},
    this.permissionsBySourceId = const {},
    this.provenance = ManagedExtIndexProvenance.none,
    this.failure = ManagedExtensionsFetchFailure.none,
    this.indexGeneratedAt,
    this.retryAt,
    this.quarantinedCount = 0,
  });

  final List<HutatsuPluginExtCatalogPlanSource> sources;
  final Map<String, ManagedExtensionTvStatus> statuses;
  final Map<String, Set<HutatsuPluginCapability>>
      permissionsBySourceId;
  final ManagedExtIndexProvenance provenance;
  final ManagedExtensionsFetchFailure failure;
  final DateTime? indexGeneratedAt;
  final DateTime? retryAt;
  final int quarantinedCount;

  /// Ada katalog sah yang boleh menggantikan yang
  /// tampil: asal diketahui dan bukan kegagalan
  /// konfigurasi/gerbang. Kegagalan refresh dengan
  /// katalog cache/bawaan tetap membawa katalog itu.
  bool get hasCatalog =>
      provenance != ManagedExtIndexProvenance.none &&
      failure != ManagedExtensionsFetchFailure.notConfigured &&
      failure != ManagedExtensionsFetchFailure.gateBlocked;
}

/// Seam fetch index milik host. Implementasi produksi
/// adalah rantai fetch/cache PASS (cap, timeout,
/// redirect mati, blacklist animeindo.cloud +
/// myanimeku.com, 429 dihormati, anti-rollback,
/// verifikasi hash/Ed25519); typedef ini hanya
/// kontrak hasilnya.
typedef ManagedExtensionsIndexFetch =
    Future<ManagedExtensionsFetchOutcome> Function();

/// Sumber katalog terdaftar dari seam fetch: memegang
/// katalog terakhir bagus + status offline jujur,
/// dan menyajikannya sebagai snapshot TV/phone.
class ManagedExtensionsFetchCatalogSource
    implements ManagedExtensionsTvCatalogSource {
  ManagedExtensionsFetchCatalogSource({
    required ManagedExtensionsIndexFetch fetch,
    ManagedExtensionsTvGate Function()? gateReader,
    void Function(HutatsuPluginExtCatalogPlanSource source)?
        onInstallCommunity,
    void Function(
      HutatsuPluginExtCatalogPlanSource source,
      bool enable,
    )?
        onToggleEnabled,
    DateTime Function()? now,
  })  : _fetch = fetch,
        _gateReader = gateReader ?? managedExtensionsTvGate,
        _onInstallCommunity = onInstallCommunity,
        _onToggleEnabled = onToggleEnabled,
        _now = now ?? DateTime.now;

  final ManagedExtensionsIndexFetch _fetch;
  final ManagedExtensionsTvGate Function() _gateReader;
  final void Function(HutatsuPluginExtCatalogPlanSource source)?
      _onInstallCommunity;
  final void Function(
    HutatsuPluginExtCatalogPlanSource source,
    bool enable,
  )? _onToggleEnabled;
  final DateTime Function() _now;

  ManagedExtensionsTvCatalogSnapshot _current =
      ManagedExtensionsTvCatalogSnapshot.empty;
  DateTime? _retryAt;
  String? _fingerprint;
  Future<void>? _inFlight;
  var _generation = 0;

  ManagedExtensionsTvGate? get _gate {
    try {
      return _gateReader();
    } catch (_) {
      // Pembaca gerbang rusak = tertutup, fail-closed.
      return null;
    }
  }

  bool get _gateOpen => _gate?.isOpen ?? false;

  bool get _backoffActive {
    final at = _retryAt;
    return at != null && _now().isBefore(at);
  }

  @override
  ManagedExtensionsTvCatalogSnapshot snapshot() {
    // Gerbang tertutup (Kids/incognito/identitas
    // belum termuat): nama sumber tidak keluar dari
    // seam sama sekali, bukan hanya disembunyikan
    // layar. Katalog kembali saat gerbang terbuka.
    if (!_gateOpen) {
      return ManagedExtensionsTvCatalogSnapshot.empty;
    }
    return _current;
  }

  /// Minta refresh index. Nol fetch bila gerbang
  /// tertutup atau backoff (429/Retry-After) belum
  /// lewat; panggilan konkuren berbagi fetch yang
  /// sama. Tidak pernah melempar ke pemanggil UI:
  /// kegagalan fetch menjadi status offline jujur.
  Future<void> refresh() {
    final running = _inFlight;
    if (running != null) return running;
    if (!_gateOpen || _backoffActive) {
      return Future<void>.value();
    }
    final generation = _generation;
    final future = _runFetch(generation);
    _inFlight = future;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
  }

  Future<void> _runFetch(int generation) async {
    _setLoading(true);
    ManagedExtensionsFetchOutcome outcome;
    try {
      outcome = await _fetch();
    } catch (_) {
      // Seam melempar = kegagalan jaringan jujur,
      // pesan mentah tidak diteruskan.
      outcome = const ManagedExtensionsFetchOutcome(
        failure: ManagedExtensionsFetchFailure.network,
      );
    }
    // Pindah profil/clear saat fetch berjalan, atau
    // gerbang tertutup sesudah hasil kembali: hasil
    // dibuang, katalog lama tidak disentuh.
    if (generation != _generation || !_gateOpen) {
      _setLoading(false);
      return;
    }
    _apply(outcome);
  }

  void _setLoading(bool loading) {
    final status = _current.offlineStatus;
    if (status.loading == loading) return;
    _current = ManagedExtensionsTvCatalogSnapshot(
      sources: _current.sources,
      statuses: _current.statuses,
      permissionsBySourceId: _current.permissionsBySourceId,
      indexState: _current.indexState,
      offlineStatus: ManagedExtensionsOfflineStatus(
        provenance: status.provenance,
        failure: status.failure,
        indexGeneratedAt: status.indexGeneratedAt,
        retryAt: status.retryAt,
        loading: loading,
        quarantinedCount: status.quarantinedCount,
      ),
      onRetryIndex: _current.onRetryIndex,
      onInstallCommunity: _current.onInstallCommunity,
      onToggleEnabled: _current.onToggleEnabled,
    );
  }

  /// Jadwal retry efektif: kegagalan tanpa retryAt
  /// masa depan diberi lantai 1 menit (anti loop
  /// hantam jaringan, sejalan lantai Retry-After
  /// rantai fetch), dan retryAt dipotong cap 7 hari
  /// supaya seam rusak tidak mengunci refresh.
  DateTime? _effectiveRetryAt(
    ManagedExtensionsFetchFailure failure,
    DateTime? retryAt,
  ) {
    final now = _now();
    var at = retryAt;
    if (failure != ManagedExtensionsFetchFailure.none &&
        (at == null || !at.isAfter(now))) {
      at = now.add(const Duration(minutes: 1));
    }
    final cap = now.add(const Duration(days: 7));
    if (at != null && at.isAfter(cap)) at = cap;
    return at;
  }

  void _apply(ManagedExtensionsFetchOutcome outcome) {
    // Belum terkonfigurasi/gerbang host tertutup:
    // kosong jujur belum terbit, bukan katalog lama
    // yang diklaim hidup dan bukan daftar karangan.
    if (outcome.failure ==
            ManagedExtensionsFetchFailure.notConfigured ||
        outcome.failure ==
            ManagedExtensionsFetchFailure.gateBlocked) {
      _retryAt = _effectiveRetryAt(
        outcome.failure,
        outcome.retryAt,
      );
      _fingerprint = null;
      _current = ManagedExtensionsTvCatalogSnapshot.empty;
      return;
    }
    if (outcome.hasCatalog &&
        outcome.sources.length >
            managedExtensionsTvMaxSources) {
      // Melebihi cap katalog: kandidat dianggap
      // rusak, katalog terakhir bagus tidak ditimpa
      // dan daftar raksasa tidak dirender.
      _applyFailure(
        ManagedExtensionsFetchFailure.invalidIndex,
        outcome.retryAt,
        outcome.quarantinedCount,
      );
      return;
    }
    if (outcome.hasCatalog) {
      final fingerprint = _fingerprintOf(outcome);
      final currentAt =
          _current.offlineStatus.indexGeneratedAt;
      final candidateAt = outcome.indexGeneratedAt;
      // Anti-rollback lapisan registrasi: kandidat
      // lebih tua, atau segenerasi beda isi, tidak
      // menimpa katalog terakhir bagus.
      final rollback = currentAt != null &&
          candidateAt != null &&
          (candidateAt.isBefore(currentAt) ||
              (candidateAt.isAtSameMomentAs(currentAt) &&
                  _fingerprint != null &&
                  fingerprint != _fingerprint));
      if (rollback) {
        _applyFailure(
          ManagedExtensionsFetchFailure.rollbackRejected,
          outcome.retryAt,
          outcome.quarantinedCount,
        );
        return;
      }
      _fingerprint = fingerprint;
      _retryAt = _effectiveRetryAt(
        outcome.failure,
        outcome.retryAt,
      );
      final live =
          outcome.provenance ==
                  ManagedExtIndexProvenance.livePrimary ||
              outcome.provenance ==
                  ManagedExtIndexProvenance.liveMirror;
      _current = ManagedExtensionsTvCatalogSnapshot(
        sources: outcome.sources,
        statuses: outcome.statuses,
        permissionsBySourceId: outcome.permissionsBySourceId,
        // Katalog live tetap ready walau refresh
        // terakhir gagal (status offline menyatakan
        // kegagalannya); cache/bawaan selalu offline.
        indexState: live
            ? ManagedExtensionsTvIndexState.ready
            : ManagedExtensionsTvIndexState.offline,
        offlineStatus: ManagedExtensionsOfflineStatus(
          provenance: outcome.provenance,
          failure: _mapFailure(outcome.failure),
          indexGeneratedAt: outcome.indexGeneratedAt,
          retryAt: _retryAt,
          quarantinedCount: outcome.quarantinedCount < 0
              ? 0
              : outcome.quarantinedCount,
        ),
        onRetryIndex: _retry,
        onInstallCommunity:
            _onInstallCommunity == null ? null : _installCommunity,
        onToggleEnabled:
            _onToggleEnabled == null ? null : _toggleEnabled,
      );
      return;
    }
    _applyFailure(
      outcome.failure == ManagedExtensionsFetchFailure.none
          ? ManagedExtensionsFetchFailure.noSource
          : outcome.failure,
      outcome.retryAt,
      outcome.quarantinedCount,
    );
  }

  /// Kegagalan tanpa katalog kandidat: katalog
  /// terakhir bagus tetap tampil sebagai offline
  /// dengan status gagal + jadwal retry; tanpa
  /// katalog lama, keadaan semua-gagal jujur.
  void _applyFailure(
    ManagedExtensionsFetchFailure failure,
    DateTime? retryAt,
    int quarantinedCount,
  ) {
    _retryAt = _effectiveRetryAt(failure, retryAt);
    final previous = _current;
    final hadCatalog = previous.sources.isNotEmpty ||
        previous.offlineStatus.provenance !=
            ManagedExtIndexProvenance.none;
    _current = ManagedExtensionsTvCatalogSnapshot(
      sources: hadCatalog ? previous.sources : const [],
      statuses: hadCatalog ? previous.statuses : const {},
      permissionsBySourceId: hadCatalog
          ? previous.permissionsBySourceId
          : const {},
      indexState: ManagedExtensionsTvIndexState.offline,
      offlineStatus: ManagedExtensionsOfflineStatus(
        provenance: hadCatalog
            ? previous.offlineStatus.provenance
            : ManagedExtIndexProvenance.none,
        failure: _mapFailure(failure),
        indexGeneratedAt:
            previous.offlineStatus.indexGeneratedAt,
        retryAt: _retryAt,
        quarantinedCount:
            quarantinedCount < 0 ? 0 : quarantinedCount,
      ),
      onRetryIndex: _retry,
      onInstallCommunity:
          _onInstallCommunity == null ? null : _installCommunity,
      onToggleEnabled:
          _onToggleEnabled == null ? null : _toggleEnabled,
    );
  }

  ManagedExtIndexFailure _mapFailure(
    ManagedExtensionsFetchFailure failure,
  ) {
    return switch (failure) {
      ManagedExtensionsFetchFailure.none =>
        ManagedExtIndexFailure.none,
      // 429 dinyatakan sebagai kegagalan jaringan
      // dengan jadwal retry jujur; UI tidak perlu
      // membedakan penyebab untuk menghormati backoff.
      ManagedExtensionsFetchFailure.rateLimited ||
      ManagedExtensionsFetchFailure.network =>
        ManagedExtIndexFailure.network,
      // UI menyatakan index tidak sah; rincian
      // penolakan tanda tangan tetap di seam/host,
      // bukan pesan mentah ke layar.
      ManagedExtensionsFetchFailure.invalidIndex ||
      ManagedExtensionsFetchFailure.signatureRejected =>
        ManagedExtIndexFailure.invalidIndex,
      ManagedExtensionsFetchFailure.rollbackRejected =>
        ManagedExtIndexFailure.rollbackRejected,
      ManagedExtensionsFetchFailure.staleOrInvalidCache =>
        ManagedExtIndexFailure.staleOrInvalidCache,
      ManagedExtensionsFetchFailure.noSource ||
      ManagedExtensionsFetchFailure.notConfigured ||
      ManagedExtensionsFetchFailure.gateBlocked =>
        ManagedExtIndexFailure.noSource,
    };
  }

  /// Sidik isi katalog untuk anti-rollback segenerasi:
  /// id + label kepercayaan + URL index tiap sumber,
  /// terurut. Bukan hash kriptografis — verifikasi
  /// hash/Ed25519 tetap milik rantai fetch.
  String _fingerprintOf(ManagedExtensionsFetchOutcome outcome) {
    final parts = [
      for (final source in outcome.sources)
        '${source.id}|${source.siteId}|${source.label}|'
            '${source.trustLabel.name}|${source.indexUrl}|'
            '${source.nsfw}|${source.autoManaged}|'
            '${source.autoUpdate}|'
            '${source.manualInstallOnly}|'
            '${source.categories.map((c) => c.name).join(',')}|'
            '${source.languages.join(',')}',
    ]..sort();
    return parts.join('\n');
  }

  void _retry() {
    // Retry manual layar tetap tunduk gerbang +
    // backoff di refresh(); tidak ada jalan pintas.
    unawaited(refresh());
  }

  void _installCommunity(
    HutatsuPluginExtCatalogPlanSource source,
  ) {
    final install = _onInstallCommunity;
    if (install == null) return;
    // Pertahanan berlapis: resmi terkelola otomatis
    // dan sumber non-manual tidak pernah sampai ke
    // callback pasang; gerbang + offline diperiksa
    // ulang tepat saat aksi.
    if (source.isVerifiedOfficial ||
        !source.manualInstallOnly ||
        source.autoManaged) {
      return;
    }
    final gate = _gate;
    if (gate == null || !gate.isOpen) return;
    if (source.nsfw && !gate.adultToggle) return;
    if (_current.indexState !=
        ManagedExtensionsTvIndexState.ready) {
      return;
    }
    // Sumber wajib benar-benar ada di katalog tampil
    // sebagai komunitas manual; objek palsu ber-id
    // sama tidak diteruskan.
    final known = _current.sources.any(
      (s) =>
          s.id == source.id &&
          !s.isVerifiedOfficial &&
          s.manualInstallOnly,
    );
    if (!known) return;
    install(source);
  }

  void _toggleEnabled(
    HutatsuPluginExtCatalogPlanSource source,
    bool enable,
  ) {
    final gate = _gate;
    if (gate == null || !gate.isOpen) return;
    if (source.nsfw && !gate.adultToggle) return;
    if (!_current.sources.any((s) => s.id == source.id)) {
      return;
    }
    _onToggleEnabled?.call(source, enable);
  }

  /// Kosongkan katalog tampil (pindah profil
  /// Kids/incognito/reset): hasil fetch yang masih
  /// berjalan dibuang lewat penanda generasi, dan
  /// snapshot kembali kosong jujur belum terbit.
  /// Cache device-local milik rantai fetch; purge
  ///-nya tetap kewajiban hub saat merge.
  void clear() {
    _generation++;
    _retryAt = null;
    _fingerprint = null;
    _current = ManagedExtensionsTvCatalogSnapshot.empty;
  }
}
