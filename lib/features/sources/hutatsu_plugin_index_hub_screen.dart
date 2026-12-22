import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/hutatsu_plugin/community/hutatsu_plugin_community_hub_seam.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_gate.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_fetch.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_manifest.dart';
import '../../core/hutatsu_plugin/install/hutatsu_plugin_install_wiring.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_back_button.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../core/hutatsu_plugin/runtime_quota/'
    'hutatsu_plugin_runtime_quota.dart';
import 'catalog_trust.dart';
import 'sensitive_consent_screen.dart';

/// Pemuatan index untuk layar hub; produksi diserahkan
/// wiring hub (fetcher bersama + cache device-local),
/// test menyerahkan fixture. Layar ini sendiri tidak
/// menyentuh jaringan/disk dan tidak memasang apa pun.
typedef HutatsuPluginIndexHubLoader =
    Future<HutatsuPluginIndexFetchResult> Function();

/// Entri katalog komunitas untuk layar hub. Sumber
/// nyata (loader record/fetcher komunitas) diserahkan
/// wilayahnya lewat seam ini lengkap dengan ekosistem
/// dan status cek tanda tangan/pindai/karantina; layar
/// mengevaluasinya lewat [HutatsuCommunityHubSeam],
/// tidak mengarang entri, dan tidak memasang saat
/// katalog dimuat.
typedef HutatsuPluginCommunityLoader =
    Future<List<HutatsuCommunityHubEntry>> Function();

/// Pemasangan komunitas sesudah konfirmasi eksplisit
/// pengguna di dialog label belum terverifikasi.
/// Konfirmasi dibangun layar hanya dari kandidat yang
/// benar-benar ditampilkan dan diakui pengguna.
typedef HutatsuPluginCommunityInstaller =
    Future<HutatsuPluginInstallWiringResult> Function(
      HutatsuPluginCatalogCandidate candidate,
      HutatsuPluginInstallConfirmation confirmation,
    );

enum _CommunityState { notConnected, loading, ready, failed }

/// Hub Ekstensi Terkelola untuk ponsel dan TV.
///
/// Bagian resmi menampilkan index yang dimuat rantai
/// origin publik → cache terakhir bagus device-local →
/// index bawaan, dengan sumber dan status jujur
/// (termasuk `retryAt` saat jaringan gagal/429 tetapi
/// cache tetap disajikan). Entri resmi berlabel dikelola
/// otomatis: tanpa tombol pasang manual dan tanpa isian
/// pengguna.
///
/// Bagian komunitas hanya menampilkan entri dari
/// [communityLoader] yang lolos seam komunitas
/// (ekosistem Aniyomi/Mihon, CloudStream,
/// LNReader/Shosetsu, Hayase, Shiru, dan lain-lain;
/// tanda tangan konsisten, hash tercantum, pindai
/// dasar lolos, karantina singkat lewat), selalu
/// berlabel belum terverifikasi, dan hanya dipasang
/// atas ketukan eksplisit pengguna yang mengakui label
/// itu di dialog konfirmasi (pin entry ditampilkan).
/// Entri yang ditahan cek dihitung jujur tanpa nama.
/// Memuat/menyegarkan katalog dan hasil retry latar
/// tidak pernah memasang, dan layar tidak menjalankan
/// kode arbitrer apa pun.
/// Tanpa loader/installer komunitas, bagian itu jujur
/// menyatakan belum terhubung — bukan layar kosong dan
/// bukan daftar karangan.
///
/// Gate fail-closed: identitas belum termuat/Kids/
/// incognito menampilkan status generik saja — nama
/// entri resmi maupun komunitas tidak dirender, loader
/// tidak dipanggil — dan visibilitas dievaluasi ulang
/// dari konteks segar setiap build, jadi flip
/// incognito/toggle 18+ langsung menyembunyikan entri
/// tanpa menunggu fetch baru. NSFW hanya tampil dengan
/// toggle 18+.
///
/// TV ([isTv]): baris resmi/komunitas adalah
/// [TvListFocusable] (D-pad + OK), tile pertama
/// autofocus, header (kembali + muat ulang) grup
/// traversal terpisah, dan dialog konfirmasi memakai
/// aksi yang bisa difokus D-pad dengan Batal sebagai
/// fokus awal yang aman.
class HutatsuPluginIndexHubScreen extends StatefulWidget {
  const HutatsuPluginIndexHubScreen({
    super.key,
    this.loader,
    this.contextProvider,
    this.now,
    this.retryResults,
    this.isTv = false,
    this.communityLoader,
    this.communityInstaller,
    this.profileKeyProvider,
  });

  /// Injeksi untuk test/produksi; tanpa loader layar jujur
  /// menyatakan index belum tersedia, tidak mengarang daftar.
  final HutatsuPluginIndexHubLoader? loader;

  /// Konteks profil nyata diserahkan hub lewat wiring
  /// supaya layar ini tidak menarik graf injector. Tanpa
  /// provider, konteks fail-closed (identitas belum termuat).
  final HutatsuPluginGateContext Function()? contextProvider;

  /// Jam suntikan untuk status retry; bawaan jam perangkat.
  final DateTime Function()? now;

  /// Hasil retry terjadwal latar dari hub; layar yang
  /// terbuka memperbarui daftar/status jujur saat retry
  /// selesai, tanpa menunggu muat manual pengguna dan
  /// tanpa memasang apa pun (komunitas tidak masuk
  /// index ini dan tidak dipasang otomatis).
  final Stream<HutatsuPluginIndexFetchResult>? retryResults;

  /// True dari hub TV: tata letak + fokus D-pad.
  final bool isTv;

  /// Kandidat komunitas; tanpa loader bagian komunitas
  /// jujur belum terhubung.
  final HutatsuPluginCommunityLoader? communityLoader;

  /// Pemasang komunitas; tanpa installer kandidat boleh
  /// tampil berlabel belum terverifikasi tetapi aksi
  /// pasang ditahan jujur, tidak dikarang berhasil.
  final HutatsuPluginCommunityInstaller? communityInstaller;

  /// Scope akun+profil aktif untuk grant consent
  /// sensitif; tanpa provider consent sensitif
  /// ditolak fail-closed (tidak dikarang).
  final String? Function()? profileKeyProvider;

  @override
  State<HutatsuPluginIndexHubScreen> createState() =>
      _HutatsuPluginIndexHubScreenState();
}

class _HutatsuPluginIndexHubScreenState
    extends State<HutatsuPluginIndexHubScreen> {
  HutatsuPluginIndexFetchResult? _result;
  bool _loading = false;
  int _loadGeneration = 0;
  StreamSubscription<HutatsuPluginIndexFetchResult>?
  _retrySubscription;

  _CommunityState _communityState =
      _CommunityState.notConnected;
  List<HutatsuCommunityHubEntry> _community = const [];
  int _communityOverflow = 0;
  int _communityGeneration = 0;
  String? _installingId;
  String? _installStatus;
  String? _officialStatus;
  final Set<String> _installedIds = {};
  final FocusNode _firstTileFocusNode = FocusNode(
    debugLabel: 'hub-first-tile',
  );
  bool _tvFocusClaimed = false;

  void _onRetryResult(
    HutatsuPluginIndexFetchResult result,
  ) {
    if (!mounted) return;
    // Hasil retry latar menggantikan status lama;
    // visibilitas tetap dievaluasi dari konteks segar
    // setiap build, jadi flip Kids/incognito sesudah
    // ini tetap menyembunyikan nama entri. Retry hanya
    // mengambil ulang index resmi, tidak memasang.
    _loadGeneration++;
    setState(() {
      _result = result;
      _loading = false;
    });
  }

  void _subscribeRetry() {
    _retrySubscription?.cancel();
    _retrySubscription = widget.retryResults?.listen(
      _onRetryResult,
    );
  }

  HutatsuPluginGateContext _context() {
    final injected = widget.contextProvider;
    if (injected != null) return injected();
    return HutatsuPluginGateContext(
      identityLoaded: false,
      isKids: true,
      isIncognito: false,
      adultToggle18: false,
      currentAppVersion: '0.0.0',
    );
  }

  bool _gateBlocked(HutatsuPluginGateContext c) =>
      !c.identityLoaded || c.isKids || c.isIncognito;

  DateTime _now() => (widget.now ?? DateTime.now)();

  void _onGateSignal() {
    if (!mounted) return;
    final c = _context();
    if (_gateBlocked(c)) {
      _tvFocusClaimed = false;
      // Nama komunitas/status pasang profil lama tidak
      // dipertahankan di state sesudah gate menutup.
      _communityGeneration++;
      setState(() {
        _community = const [];
        _communityOverflow = 0;
        _communityState = widget.communityLoader == null
            ? _CommunityState.notConnected
            : _CommunityState.loading;
        _installStatus = null;
        _officialStatus = null;
      });
      return;
    }
    if (_result?.status ==
        HutatsuPluginIndexFetchStatus.gateBlocked) {
      _load();
      return;
    }
    // Gate sempat menutup lalu membuka lagi sesudah
    // katalog tampil: komunitas yang dibersihkan saat
    // menutup dimuat ulang, bukan macet di status
    // memuat.
    if (_communityState == _CommunityState.loading &&
        widget.communityLoader != null) {
      unawaited(_loadCommunity());
    }
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    IncognitoMode.notifier.addListener(_onGateSignal);
    PlaybackPrefs.nsfwSourcesChanges.addListener(_onGateSignal);
    _subscribeRetry();
    _load();
  }

  @override
  void didUpdateWidget(
    HutatsuPluginIndexHubScreen oldWidget,
  ) {
    super.didUpdateWidget(oldWidget);
    if (!identical(
      oldWidget.retryResults,
      widget.retryResults,
    )) {
      _subscribeRetry();
    }
  }

  @override
  void dispose() {
    _firstTileFocusNode.dispose();
    _retrySubscription?.cancel();
    IncognitoMode.notifier.removeListener(_onGateSignal);
    PlaybackPrefs.nsfwSourcesChanges.removeListener(_onGateSignal);
    super.dispose();
  }

  Future<void> _loadCommunity() async {
    final loader = widget.communityLoader;
    if (loader == null) {
      if (mounted) {
        setState(() {
          _communityState = _CommunityState.notConnected;
          _community = const [];
          _communityOverflow = 0;
        });
      }
      return;
    }
    // Gate fail-closed: loader komunitas (cache/jaringan
    // wilayahnya) tidak dipanggil untuk Kids/incognito/
    // identitas belum termuat.
    if (_gateBlocked(_context())) {
      _communityGeneration++;
      if (mounted) {
        setState(() {
          _community = const [];
          _communityOverflow = 0;
          _communityState = _CommunityState.loading;
        });
      }
      return;
    }
    final generation = ++_communityGeneration;
    if (mounted) {
      setState(() => _communityState = _CommunityState.loading);
    }
    List<HutatsuCommunityHubEntry> entries;
    try {
      entries = await loader();
    } catch (_) {
      // Gagal jujur, nol daftar karangan; pesan mentah
      // loader tidak diteruskan (bisa memuat URL).
      if (!mounted || generation != _communityGeneration) {
        return;
      }
      setState(() {
        _community = const [];
        _communityOverflow = 0;
        _communityState = _CommunityState.failed;
      });
      return;
    }
    if (!mounted || generation != _communityGeneration) return;
    // Simpan terbatas; evaluasi seam (gate segar,
    // tanda tangan/hash/pindai/karantina, duplikat,
    // batas katalog, filter 18+) terjadi tiap build
    // supaya flip profil/toggle langsung berlaku.
    // Kelebihan di atas batas simpan dihitung sebagai
    // ditahan, tidak dirender.
    const storageCap = 1000;
    setState(() {
      _community = List.unmodifiable(
        entries.take(storageCap),
      );
      _communityOverflow = entries.length > storageCap
          ? entries.length - storageCap
          : 0;
      _communityState = _CommunityState.ready;
    });
  }

  Future<void> _load() async {
    // Gate fail-closed di layar juga: loader (cache/jaringan)
    // tidak dipanggil sama sekali untuk Kids/incognito/
    // identitas belum termuat, bukan hanya disembunyikan.
    final gate = _context();
    if (_gateBlocked(gate)) {
      _loadGeneration++;
      _communityGeneration++;
      setState(() {
        _result = const HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.gateBlocked,
        );
        _loading = false;
        _community = const [];
        _communityOverflow = 0;
        _communityState = widget.communityLoader == null
            ? _CommunityState.notConnected
            : _CommunityState.loading;
      });
      return;
    }
    unawaited(_loadCommunity());
    final loader = widget.loader;
    if (loader == null) {
      setState(() {
        _result = const HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.notConfigured,
        );
      });
      return;
    }
    final generation = ++_loadGeneration;
    setState(() => _loading = true);
    HutatsuPluginIndexFetchResult result;
    try {
      result = await loader();
    } catch (_) {
      // Loader produksi tidak melempar (fetcher menangkap
      // kegagalan transport/cache); bila seam lain melempar,
      // layar jujur gagal, tidak mengarang index.
      result = const HutatsuPluginIndexFetchResult(
        status: HutatsuPluginIndexFetchStatus.networkFailed,
      );
    }
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _result = result;
      _loading = false;
    });
  }

  bool get _retryBlocked {
    final retryAt = _result?.retryAt;
    return retryAt != null && _now().isBefore(retryAt);
  }

  String _sourceLabel(HutatsuPluginIndexSource source) {
    return switch (source) {
      HutatsuPluginIndexSource.primary => 'Index resmi terbaru',
      HutatsuPluginIndexSource.mirror => 'Index resmi dari cermin cadangan',
      HutatsuPluginIndexSource.cache =>
        'Cache terakhir bagus (offline)',
      HutatsuPluginIndexSource.bundled => 'Index bawaan aplikasi',
    };
  }

  String _statusMessage(HutatsuPluginIndexFetchStatus status) {
    return switch (status) {
      HutatsuPluginIndexFetchStatus.ok => 'Index resmi tersedia.',
      HutatsuPluginIndexFetchStatus.notConfigured =>
        'Index ekstensi resmi belum tersedia.',
      HutatsuPluginIndexFetchStatus.gateBlocked =>
        'Katalog ekstensi tidak tersedia untuk profil saat ini.',
      HutatsuPluginIndexFetchStatus.rateLimited =>
        'Server index membatasi permintaan. Coba lagi nanti.',
      HutatsuPluginIndexFetchStatus.networkFailed =>
        'Index resmi tidak dapat dihubungi dan belum ada '
            'cache yang sah.',
      HutatsuPluginIndexFetchStatus.invalidIndex =>
        'Index resmi yang diterima tidak sah dan ditolak.',
      HutatsuPluginIndexFetchStatus.rollbackRejected =>
        'Index resmi yang diterima lebih tua dari cache '
            'terakhir bagus dan ditolak.',
      HutatsuPluginIndexFetchStatus.staleOrInvalidCache =>
        'Cache index sudah basi atau rusak dan tidak ada '
            'sumber sah lain.',
      HutatsuPluginIndexFetchStatus.noSource =>
        'Tidak ada sumber index ekstensi yang tersedia.',
    };
  }

  String _kindLabel(HutatsuPluginKind kind) {
    return switch (kind) {
      HutatsuPluginKind.extension => 'Ekstensi',
      HutatsuPluginKind.player => 'Player',
      HutatsuPluginKind.reader => 'Reader',
      HutatsuPluginKind.metadata => 'Metadata',
      HutatsuPluginKind.sync => 'Sync',
      HutatsuPluginKind.download => 'Unduhan',
      HutatsuPluginKind.cast => 'Cast',
      HutatsuPluginKind.notification => 'Notifikasi',
      HutatsuPluginKind.profileSecurity => 'Keamanan Profil',
    };
  }

  String _installResultMessage(
    HutatsuPluginCatalogCandidate candidate,
    HutatsuPluginInstallWiringResult result,
  ) {
    final name = candidate.manifest.name;
    return switch (result.decision) {
      HutatsuPluginInstallWiringDecision.installed =>
        result.startsDisabled
            ? '$name terpasang dan mulai nonaktif; '
                  'aktifkan sendiri per profil bila mau.'
            : '$name terpasang.',
      HutatsuPluginInstallWiringDecision.alreadyInstalled =>
        '$name sudah terpasang.',
      HutatsuPluginInstallWiringDecision.fetchUnavailable =>
        result.fetchError ??
            'Paket $name belum bisa diambil; '
                'belum terpasang.',
      HutatsuPluginInstallWiringDecision.blocked ||
      HutatsuPluginInstallWiringDecision.managerRejected =>
        'Pemasangan $name ditolak '
            '(${result.planDecision.name}); '
            'belum terpasang.',
    };
  }

  Future<void> _confirmInstall(
    HutatsuCommunityHubEntry entry,
  ) async {
    final candidate = entry.candidate;
    final installer = widget.communityInstaller;
    if (installer == null || _installingId != null) return;
    final gate = _context();
    if (_gateBlocked(gate) ||
        (entry.effectiveNsfw && !gate.adultToggle18) ||
        HutatsuCommunityHubSeam.catalogBlock(
              entry,
              now: _now(),
            ) !=
            null) {
      setState(() {
        _installStatus =
            'Katalog ekstensi tidak tersedia untuk '
            'profil saat ini.';
      });
      return;
    }
    final plugin = candidate.manifest;
    final sensitive = plugin.sensitiveCapabilities
        .map((c) => c.wireName)
        .toList()
      ..sort();
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${plugin.name} v${plugin.version}'
          '${plugin.author == null ? '' : ' · ${plugin.author}'}'
          '${plugin.nsfw ? ' · 18+' : ''}',
          style: AppText.body,
        ),
        const SizedBox(height: 8),
        Text(
          'Jalur: ${entry.ecosystem.label} · komunitas '
          'belum terverifikasi.',
          style: AppText.caption,
        ),
        const SizedBox(height: 8),
        const Text(
          'Ekstensi komunitas ini belum terverifikasi. '
          'Pasang hanya bila kamu percaya sumbernya; '
          'ekstensi mulai nonaktif sesudah terpasang.',
        ),
        if (entry.effectiveNsfw && !plugin.nsfw) ...[
          const SizedBox(height: 8),
          Text(
            'Deklarasi 18+ tidak ada untuk entri ini; '
            'diperlakukan sebagai 18+.',
            style: AppText.caption,
          ),
        ],
        const SizedBox(height: 8),
        Text(
          'Cek katalog: pindai dasar lolos, tanda '
          'tangan konsisten'
          '${entry.signerFingerprint == null ? '' : ' (${entry.signerFingerprint})'}, '
          'hash tercantum. Cek ini tidak membuat '
          'ekstensi menjadi terverifikasi.',
          style: AppText.caption,
        ),
        if (sensitive.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Kemampuan sensitif: ${sensitive.join(', ')}',
            style: AppText.caption,
          ),
        ],
        const SizedBox(height: 8),
        Text(
          'Pin entry SHA-256: ${candidate.entrySha256Pin}',
          style: AppText.caption,
        ),
        const SizedBox(height: 4),
        Text(
          'SHA-256 artefak: ${plugin.sha256}',
          style: AppText.caption,
        ),
      ],
    );
    bool? acknowledged;
    if (widget.isTv) {
      acknowledged = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Pasang ekstensi komunitas?'),
          content: SingleChildScrollView(child: body),
          actions: [
            TvListFocusable(
              autofocus: true,
              semanticLabel: 'Batal',
              onTap: () =>
                  Navigator.of(dialogContext).pop(false),
              child: const Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Text('Batal'),
              ),
            ),
            TvListFocusable(
              semanticLabel: 'Saya paham, pasang',
              onTap: () =>
                  Navigator.of(dialogContext).pop(true),
              child: const Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Text('Saya paham, pasang'),
              ),
            ),
          ],
        ),
      );
    } else {
      acknowledged = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Pasang ekstensi komunitas?'),
          content: SingleChildScrollView(child: body),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(true),
              child: const Text('Saya paham, pasang'),
            ),
          ],
        ),
      );
    }
    if (acknowledged != true || !mounted) return;
    // Profil/cek bisa berubah selama dialog terbuka:
    // rencana seam dievaluasi ulang dengan konteks
    // segar sebelum installer disentuh, fail-closed.
    // Hanya ketukan + pengakuan dialog ini yang
    // membuat rencana siap; muat/refresh tidak bisa.
    final plan =
        HutatsuCommunityHubSeam.planExplicitInstall(
          entry,
          context: _context(),
          now: _now(),
          explicitTap: true,
          unverifiedAcknowledged: true,
        );
    if (!plan.isReady) {
      setState(() {
        _installStatus =
            'Katalog ekstensi tidak tersedia untuk '
            'profil saat ini.';
      });
      return;
    }
    var confirmation = plan.confirmation!;
    if (plugin.sensitiveCapabilities.isNotEmpty) {
      // Consent terkuat di jalur produksi: izin
      // sensitif disetujui satu per satu di layar
      // consent (tujuan/retensi/kuota nyata), terikat
      // profil+manifest persis. Tolak/batal = nol
      // install; dialog pengakuan saja tidak cukup.
      final outcome = await showSensitiveConsent(
        context,
        manifest: plugin,
        provenance:
            HutatsuExtensionProvenance.communityUnverified,
        quarantineUntilWallClockMs:
            entry.quarantineUntil?.millisecondsSinceEpoch,
        contextProvider: _context,
        profileKeyProvider:
            widget.profileKeyProvider ?? () => null,
        isTv: widget.isTv,
        // Seam katalog sudah membuktikan karantina
        // lewat sebelum tombol pasang ditawarkan.
        quarantineSatisfied: true,
      );
      if (!mounted) return;
      final grant = outcome.grant;
      if (grant == null ||
          grant.sessionOnly ||
          !grant.binding.matches(plugin) ||
          grant.profileKey !=
              widget.profileKeyProvider?.call()) {
        setState(() {
          _installStatus =
              'Izin sensitif tidak disetujui; '
              '${plugin.name} tidak dipasang.';
        });
        return;
      }
      confirmation = confirmation.withSensitiveConsent(
        approved: grant.approvedCapabilities,
        profileKey: grant.profileKey,
      );
    }
    setState(() {
      _installingId = plugin.id;
      _installStatus = null;
    });
    HutatsuPluginInstallWiringResult? result;
    var threw = false;
    try {
      result = await installer(
        candidate,
        confirmation,
      );
    } catch (_) {
      threw = true;
    }
    if (!mounted) return;
    setState(() {
      _installingId = null;
      if (threw || result == null) {
        // Pesan mentah installer tidak diteruskan.
        _installStatus =
            'Pemasangan ${plugin.name} gagal; '
            'belum terpasang. Coba lagi nanti.';
      } else {
        if (result.isInstalled) _installedIds.add(plugin.id);
        _installStatus = _installResultMessage(
          candidate,
          result,
        );
      }
    });
  }

  Widget _banner(String text) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text, style: AppText.body),
    );
  }

  Widget _sectionHeader(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(text, style: AppText.sectionTitle),
    );
  }

  Widget _trustChip(CatalogTrust trust) {
    final color = trust.isWarning
        ? AppColors.warning
        : AppColors.success;
    return Semantics(
      label: trust.semanticLabel,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 3,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              trust.isWarning
                  ? Icons.warning_amber_rounded
                  : Icons.verified_rounded,
              size: 14,
              color: color,
            ),
            const SizedBox(width: 4),
            Text(
              trust.chipLabel,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Sheet detail & catatan perubahan (UR9). Gate dicek
  /// ulang saat sheet dibangun: flip Kids/incognito
  /// sesudah ketukan tidak membocorkan nama entri.
  /// Manifest ketat belum punya field changelog, jadi
  /// sheet jujur menyatakan ketiadaannya.
  void _showDetailSheet(
    HutatsuPluginManifest plugin,
    CatalogTrust trust,
  ) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        if (_gateBlocked(_context())) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Katalog ekstensi tidak tersedia untuk '
              'profil saat ini.',
            ),
          );
        }
        final lines = catalogChangelogLines(
          version: plugin.version,
          author: plugin.author,
          minAppVersion: plugin.minAppVersion,
          nsfw: plugin.nsfw,
          capabilityLabels: [
            for (final c in plugin.capabilities) c.labelId,
          ],
        );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        plugin.name,
                        style: AppText.headline,
                      ),
                    ),
                    _trustChip(trust),
                  ],
                ),
                const SizedBox(height: 12),
                for (final line in lines) ...[
                  Text(line, style: AppText.body),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _tileBody({
    required HutatsuPluginManifest plugin,
    required String label,
    required Color labelColor,
    required CatalogTrust trust,
    bool installing = false,
    Widget? action,
    String? detail,
  }) {
    final author = plugin.author;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(plugin.name, style: AppText.headline),
              ),
              _trustChip(trust),
              const SizedBox(width: 8),
              Text(
                _kindLabel(plugin.kind),
                style: AppText.caption,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'v${plugin.version}'
            '${author == null ? '' : ' · $author'}'
            '${plugin.nsfw ? ' · 18+' : ''}',
            style: AppText.caption,
          ),
          if (detail != null) ...[
            const SizedBox(height: 4),
            Text(detail, style: AppText.caption),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ?action,
              if (!widget.isTv)
                IconButton(
                  tooltip: 'Detail & catatan perubahan',
                  icon: const Icon(Icons.info_outline_rounded),
                  onPressed: () =>
                      _showDetailSheet(plugin, trust),
                ),
            ],
          ),
          if (catalogInstallProgress(
            installing: installing,
            installed: false,
          ).showBar) ...[
            const SizedBox(height: 10),
            Semantics(
              label: 'Memasang ${plugin.name}',
              child: const LinearProgressIndicator(
                minHeight: 4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _officialTile(
    HutatsuPluginManifest plugin, {
    required bool autofocus,
  }) {
    final body = _tileBody(
      plugin: plugin,
      label: 'Resmi · dikelola otomatis',
      labelColor: AppColors.success,
      trust: catalogTrustFor(official: true),
    );
    if (!widget.isTv) return body;
    return TvListFocusable(
      key: ValueKey('hub-official-${plugin.id}'),
      autofocus: autofocus,
      focusNode: autofocus ? _firstTileFocusNode : null,
      semanticLabel:
          '${plugin.name}, resmi, dikelola otomatis',
      onTap: () => setState(() {
        _officialStatus =
            '${plugin.name} resmi dan dikelola '
            'otomatis; tidak perlu dipasang manual.';
      }),
      child: body,
    );
  }

  Widget _communityTile(
    HutatsuCommunityHubEntry entry, {
    required bool autofocus,
  }) {
    final plugin = entry.manifest;
    final installed = _installedIds.contains(plugin.id);
    final installing = _installingId == plugin.id;
    final label = installed
        ? '${entry.ecosystem.label} · Komunitas · '
              'belum terverifikasi · terpasang'
        : '${entry.ecosystem.label} · Komunitas · '
              'belum terverifikasi';
    final detail =
        'Pindai dasar lolos · tanda tangan konsisten '
        '· hash tercantum'
        '${entry.effectiveNsfw && !plugin.nsfw ? ' · 18+ tidak terdeklarasi' : ''}';
    if (widget.isTv) {
      return TvListFocusable(
        key: ValueKey('hub-community-${plugin.id}'),
        autofocus: autofocus,
        focusNode: autofocus ? _firstTileFocusNode : null,
        waitForKeyUp: true,
        semanticLabel:
            '${plugin.name}, ${entry.ecosystem.label}, '
            'komunitas, belum terverifikasi'
            '${installed ? ', terpasang' : ''}',
        onTap: () {
          if (widget.communityInstaller == null) {
            setState(() {
              _installStatus =
                  'Pemasangan komunitas belum '
                  'terhubung; ${plugin.name} belum '
                  'bisa dipasang.';
            });
            return;
          }
          if (!installed && _installingId == null) {
            unawaited(_confirmInstall(entry));
          }
        },
        child: _tileBody(
          plugin: plugin,
          label: label,
          labelColor: AppColors.warning,
          trust: catalogTrustFor(official: false),
          installing: installing,
          detail: detail,
          action: Text(
            installing
                ? 'Memasang…'
                : installed
                ? 'Terpasang'
                : 'Pasang',
            style: AppText.button,
          ),
        ),
      );
    }
    return _tileBody(
      plugin: plugin,
      label: label,
      labelColor: AppColors.warning,
      trust: catalogTrustFor(official: false),
      installing: installing,
      detail: detail,
      action: widget.communityInstaller == null
          ? Text(
              'Pemasangan belum terhubung',
              style: AppText.caption,
            )
          : FilledButton(
              onPressed: installed || _installingId != null
                  ? null
                  : () => unawaited(
                      _confirmInstall(entry),
                    ),
              child: Text(
                installing
                    ? 'Memasang…'
                    : installed
                    ? 'Terpasang'
                    : 'Pasang',
              ),
            ),
    );
  }

  List<Widget> _content({
    required bool gateBlocked,
    required List<HutatsuPluginManifest> visible,
    required List<HutatsuCommunityHubEntry>
    visibleCommunity,
    required int withheldCommunity,
    required int hiddenNsfwCommunity,
  }) {
    final result = _result;
    var autofocusAssigned = false;
    bool nextAutofocus() {
      if (!widget.isTv || autofocusAssigned) return false;
      autofocusAssigned = true;
      return true;
    }

    return [
      Text(
        'Index resmi ekstensi Hutatsu dikelola otomatis '
        'tanpa isian pengguna. Ekstensi komunitas selalu '
        'belum terverifikasi dan hanya dipasang atas '
        'ketukan eksplisit pengguna.',
        style: AppText.caption,
      ),
      const SizedBox(height: 16),
      if (gateBlocked)
        _banner(
          'Katalog ekstensi tidak tersedia untuk '
          'profil saat ini.',
        )
      else ...[
        _sectionHeader('Resmi'),
        if (result == null)
          _banner('Memuat index resmi…')
        else ...[
          if (result.isOk && result.source != null)
            _banner(
              '${_sourceLabel(result.source!)} · '
              '${visible.length} entri tampil',
            )
          else
            _banner(_statusMessage(result.status)),
          if (result.retryAt != null) ...[
            const SizedBox(height: 12),
            _banner(
              result.isOk
                  ? 'Jaringan index sedang bermasalah; '
                        'daftar di bawah dari sumber lokal. '
                        'Coba lagi sesudah '
                        '${result.retryAt!.toLocal()}.'
                  : 'Coba lagi sesudah '
                        '${result.retryAt!.toLocal()}.',
            ),
          ],
          if (_officialStatus != null) ...[
            const SizedBox(height: 12),
            _banner(_officialStatus!),
          ],
          const SizedBox(height: 16),
          if (result.isOk && visible.isEmpty)
            Text(
              'Tidak ada entri resmi yang tampil untuk '
              'profil saat ini.',
              style: AppText.caption,
            ),
          for (final plugin in visible)
            _officialTile(plugin, autofocus: nextAutofocus()),
        ],
        const SizedBox(height: 16),
        _sectionHeader('Komunitas · belum terverifikasi'),
        if (_installStatus != null) ...[
          _banner(_installStatus!),
          const SizedBox(height: 12),
        ],
        switch (_communityState) {
          _CommunityState.notConnected => _banner(
            'Katalog komunitas belum terhubung; belum '
            'ada entri komunitas yang bisa ditampilkan '
            'atau dipasang dari sini.',
          ),
          _CommunityState.loading => _banner(
            'Memuat katalog komunitas…',
          ),
          _CommunityState.failed => _banner(
            'Katalog komunitas tidak dapat dimuat; '
            'belum ada entri komunitas yang tampil. '
            'Muat ulang untuk mencoba lagi.',
          ),
          _CommunityState.ready =>
            visibleCommunity.isEmpty
                ? Text(
                    'Tidak ada entri komunitas yang '
                    'tampil untuk profil saat ini.',
                    style: AppText.caption,
                  )
                : const SizedBox.shrink(),
        },
        if (_communityState == _CommunityState.ready &&
            withheldCommunity > 0) ...[
          const SizedBox(height: 12),
          _banner(
            '$withheldCommunity entri komunitas ditahan '
            'cek tanda tangan/hash/pindai/karantina dan '
            'tidak ditawarkan untuk dipasang.',
          ),
        ],
        if (_communityState == _CommunityState.ready &&
            hiddenNsfwCommunity > 0) ...[
          const SizedBox(height: 12),
          _banner(
            '$hiddenNsfwCommunity entri komunitas '
            '18+/tidak terdeklarasi disembunyikan; '
            'aktifkan toggle 18+ untuk melihatnya.',
          ),
        ],
        if (_communityState == _CommunityState.ready &&
            visibleCommunity.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final entry in visibleCommunity)
            _communityTile(
              entry,
              autofocus: nextAutofocus(),
            ),
        ],
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final gateContext = _context();
    final gateBlocked = _gateBlocked(gateContext);
    final result = _result;
    // Visibilitas selalu dari konteks segar: hasil fetch
    // lama tidak boleh menampilkan nama sesudah profil
    // berubah menjadi Kids/incognito atau toggle 18+ mati.
    final visible = gateBlocked || result == null
        ? const <HutatsuPluginManifest>[]
        : result.visiblePlugins(gateContext);
    // Seam komunitas dievaluasi dari konteks segar
    // tiap build: gate Kids/incognito/identitas,
    // filter 18+ (termasuk tidak terdeklarasi), dan
    // cek tanda tangan/hash/pindai/karantina berlaku
    // tanpa menunggu fetch baru.
    final communityView =
        HutatsuCommunityHubSeam.evaluate(
          _community,
          context: gateContext,
          now: _now(),
        );
    final visibleCommunity = communityView.visible;
    final content = _content(
      gateBlocked: gateBlocked,
      visible: visible,
      visibleCommunity: visibleCommunity,
      withheldCommunity: gateBlocked
          ? 0
          : communityView.withheldCount +
                _communityOverflow,
      hiddenNsfwCommunity:
          communityView.hiddenNsfwCount,
    );
    final canRefresh = !_loading && !_retryBlocked;
    if (!widget.isTv) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          title: Text(
            'Katalog Ekstensi Terkelola',
            style: AppText.barTitle,
          ),
          actions: [
            IconButton(
              tooltip: 'Muat ulang index',
              onPressed: canRefresh ? _load : null,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: content,
        ),
      );
    }
    final hasTiles =
        visible.isNotEmpty || visibleCommunity.isNotEmpty;
    // Tile muncul sesudah fetch async: autofocus saja
    // kalah dari fokus header yang terlanjur ada saat
    // memuat. Klaim fokus tile pertama sekali saja
    // saat tile pertama kali tampil.
    if (hasTiles && !_tvFocusClaimed) {
      _tvFocusClaimed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _firstTileFocusNode.canRequestFocus) {
          _firstTileFocusNode.requestFocus();
        }
      });
    }
    final settledEmpty =
        !hasTiles &&
        (gateBlocked ||
            (result != null &&
                _communityState != _CommunityState.loading));
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header dan daftar grup traversal terpisah:
            // D-pad atas dari tile pertama mendarat di
            // header, bawah dari header masuk daftar.
            FocusTraversalGroup(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  40,
                  24,
                  40,
                  16,
                ),
                child: Row(
                  children: [
                    TvBackButton(
                      key: ValueKey(
                        'hub-back-$settledEmpty',
                      ),
                      autofocus: settledEmpty,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        'Katalog Ekstensi Terkelola',
                        style: AppText.largeTitle,
                      ),
                    ),
                    TvListFocusable(
                      semanticLabel: 'Muat ulang index',
                      onTap: canRefresh ? _load : null,
                      isButton: canRefresh,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Text(
                          _retryBlocked
                              ? 'Muat ulang (menunggu)'
                              : 'Muat ulang',
                          style: AppText.button,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: FocusTraversalGroup(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    40,
                    12,
                    40,
                    48,
                  ),
                  children: content,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
