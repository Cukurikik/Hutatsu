import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/hutatsu_plugin/hutatsu_plugin_gate.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_fetch.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_manifest.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';

/// Pemuatan index untuk layar hub; produksi diserahkan
/// wiring hub (fetcher bersama + cache device-local),
/// test menyerahkan fixture. Layar ini sendiri tidak
/// menyentuh jaringan/disk dan tidak memasang apa pun.
typedef HutatsuPluginIndexHubLoader =
    Future<HutatsuPluginIndexFetchResult> Function();

/// Layar katalog index Ekstensi Terkelola dari hub.
///
/// Menampilkan index resmi yang dimuat rantai origin publik
/// → cache terakhir bagus device-local → index bawaan,
/// dengan sumber dan status jujur (termasuk `retryAt` saat
/// jaringan gagal/429 tetapi cache tetap disajikan).
/// Entri index resmi berlabel dikelola otomatis: tanpa
/// tombol pasang manual dan tanpa isian pengguna.
/// Komunitas tidak masuk index resmi ini dan tidak pernah
/// dipasang otomatis dari layar ini.
///
/// Gate fail-closed: identitas belum termuat/Kids/incognito
/// menampilkan status generik saja — nama entri tidak
/// dirender — dan visibilitas dievaluasi ulang dari konteks
/// segar setiap build, jadi flip incognito/toggle 18+
/// langsung menyembunyikan entri tanpa menunggu fetch baru.
class HutatsuPluginIndexHubScreen extends StatefulWidget {
  const HutatsuPluginIndexHubScreen({
    super.key,
    this.loader,
    this.contextProvider,
    this.now,
    this.retryResults,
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

  void _onRetryResult(
    HutatsuPluginIndexFetchResult result,
  ) {
    if (!mounted) return;
    // Hasil retry latar menggantikan status lama;
    // visibilitas tetap dievaluasi dari konteks segar
    // setiap build, jadi flip Kids/incognito sesudah
    // ini tetap menyembunyikan nama entri.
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

  DateTime _now() => (widget.now ?? DateTime.now)();

  void _onGateSignal() {
    if (!mounted) return;
    final c = _context();
    final blocked = !c.identityLoaded || c.isKids || c.isIncognito;
    if (!blocked &&
        _result?.status == HutatsuPluginIndexFetchStatus.gateBlocked) {
      _load();
      return;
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
    _retrySubscription?.cancel();
    IncognitoMode.notifier.removeListener(_onGateSignal);
    PlaybackPrefs.nsfwSourcesChanges.removeListener(_onGateSignal);
    super.dispose();
  }

  Future<void> _load() async {
    // Gate fail-closed di layar juga: loader (cache/jaringan)
    // tidak dipanggil sama sekali untuk Kids/incognito/
    // identitas belum termuat, bukan hanya disembunyikan.
    final gate = _context();
    if (!gate.identityLoaded || gate.isKids || gate.isIncognito) {
      _loadGeneration++;
      setState(() {
        _result = const HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.gateBlocked,
        );
        _loading = false;
      });
      return;
    }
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

  Widget _tile(HutatsuPluginManifest plugin) {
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
          const SizedBox(height: 8),
          Text(
            'Resmi · dikelola otomatis',
            style: TextStyle(
              color: AppColors.success,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gateContext = _context();
    final gateBlocked =
        !gateContext.identityLoaded ||
        gateContext.isKids ||
        gateContext.isIncognito;
    final result = _result;
    // Visibilitas selalu dari konteks segar: hasil fetch
    // lama tidak boleh menampilkan nama sesudah profil
    // berubah menjadi Kids/incognito atau toggle 18+ mati.
    final visible = gateBlocked || result == null
        ? const <HutatsuPluginManifest>[]
        : result.visiblePlugins(gateContext);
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
            onPressed: _loading || _retryBlocked ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading && result == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
              children: [
                Text(
                  'Index resmi ekstensi Hutatsu. Entri resmi '
                  'dikelola otomatis tanpa isian pengguna; '
                  'ekstensi komunitas tidak masuk index ini '
                  'dan hanya dipasang atas pilihan eksplisit '
                  'pengguna di jalurnya sendiri.',
                  style: AppText.caption,
                ),
                const SizedBox(height: 12),
                if (gateBlocked)
                  _banner(
                    'Katalog ekstensi tidak tersedia untuk '
                    'profil saat ini.',
                  )
                else if (result == null)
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
                                'daftar di atas dari sumber lokal. '
                                'Coba lagi sesudah '
                                '${result.retryAt!.toLocal()}.'
                          : 'Coba lagi sesudah '
                                '${result.retryAt!.toLocal()}.',
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (result.isOk && visible.isEmpty)
                    Text(
                      'Tidak ada entri yang tampil untuk '
                      'profil saat ini.',
                      style: AppText.caption,
                    ),
                  for (final plugin in visible) _tile(plugin),
                ],
              ],
            ),
    );
  }
}
