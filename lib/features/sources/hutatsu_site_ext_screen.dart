import 'package:flutter/material.dart';

import '../../core/hutatsu_ext/hutatsu_ext.dart';
import '../../core/hutatsu_site_ext/hutatsu_site_ext.dart';
import 'film_catalog_screen.dart';
import 'novel_catalog_screen.dart';
import '../../core/hutatsu_site_ext/hutatsu_site_ext_hive.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';

/// Layar ekstensi per-situs Hutatsu (katalog resmi klaster A+C).
///
/// Seam UI jujur: katalog + status + install/enable/disable/
/// uninstall lewat [HutatsuSiteExtManager] dengan gate
/// Kids/incognito/NSFW fail-closed. Index resmi belum
/// diterbitkan, jadi install saat ini menolak dengan pesan
/// jujur dari fetcher bawaan — layar ini tidak mengklaim ada
/// ekstensi hidup atau konten yang bisa diputar dari sini.
class HutatsuSiteExtScreen extends StatefulWidget {
  const HutatsuSiteExtScreen({
    super.key,
    this.manager,
    this.contextProvider,
    this.onAdultToggleChanged,
  });

  /// Injeksi untuk test; bawaan memakai store Hive + fetcher
  /// jujur-belum-tersedia.
  final HutatsuSiteExtManager? manager;

  /// Konteks profil nyata diserahkan pemanggil (hub) lewat
  /// hutatsu_site_ext_wiring.dart supaya layar ini tidak
  /// menarik graf injector. Tanpa provider, konteks
  /// fail-closed (identitas belum termuat).
  final HutatsuSiteExtContext Function()? contextProvider;

  /// Mengubah toggle 18+ nyata (persetujuan + gate profil
  /// dewasa) diserahkan pemanggil lewat wiring, sama seperti
  /// [contextProvider], supaya layar ini tidak menarik graf
  /// injector. Tanpa callback, sakelar tampil nonaktif jujur
  /// (keadaan tetap dibaca dari konteks).
  final Future<void> Function(BuildContext context, bool value)?
  onAdultToggleChanged;

  @override
  State<HutatsuSiteExtScreen> createState() => _HutatsuSiteExtScreenState();
}

class _HutatsuSiteExtScreenState extends State<HutatsuSiteExtScreen> {
  late final HutatsuSiteExtManager _manager =
      widget.manager ??
      HutatsuSiteExtManager(store: HiveHutatsuSiteExtStore());
  final TextEditingController _search = TextEditingController();
  String _query = '';
  String? _busyId;
  bool _ready = false;

  HutatsuSiteExtContext _context() {
    final injected = widget.contextProvider;
    if (injected != null) return injected();
    return const HutatsuSiteExtContext(
      identityLoaded: false,
      isKids: true,
      incognito: false,
      adultToggleEnabled: false,
      profileKey: null,
    );
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    IncognitoMode.notifier.addListener(_refresh);
    PlaybackPrefs.nsfwSourcesChanges.addListener(_refresh);
    _manager.load().then((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    IncognitoMode.notifier.removeListener(_refresh);
    PlaybackPrefs.nsfwSourcesChanges.removeListener(_refresh);
    _search.dispose();
    super.dispose();
  }

  Future<void> _run(
    HutatsuSiteExtDescriptor descriptor,
    Future<HutatsuSiteExtResult> Function() action,
    String successMessage,
  ) async {
    if (_busyId != null) return;
    setState(() => _busyId = descriptor.id);
    final result = await action();
    if (!mounted) return;
    setState(() => _busyId = null);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result.ok ? successMessage : result.error!)),
    );
  }

  String _statusLabel(
    HutatsuSiteExtDescriptor descriptor,
    HutatsuSiteExtStatus status,
  ) {
    final record = _manager.recordFor(descriptor.id);
    return switch (status) {
      HutatsuSiteExtStatus.notInstalled => 'Belum terpasang',
      HutatsuSiteExtStatus.held => 'Ditahan — sumber belum terbukti',
      HutatsuSiteExtStatus.installedDisabled =>
        'Terpasang v${record!.version} · nonaktif',
      HutatsuSiteExtStatus.enabled => 'Terpasang v${record!.version} · aktif',
      HutatsuSiteExtStatus.enabledButBlocked =>
        'Terpasang v${record!.version} · aktif tetapi terblokir '
            'konteks profil saat ini',
    };
  }

  Widget _tile(
    HutatsuSiteExtDescriptor descriptor,
    HutatsuSiteExtContext extContext,
  ) {
    final status = _manager.statusFor(descriptor, extContext);
    final busy = _busyId == descriptor.id;
    final installed = _manager.recordFor(descriptor.id) != null;
    final enabled =
        status == HutatsuSiteExtStatus.enabled ||
        status == HutatsuSiteExtStatus.enabledButBlocked;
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
              Expanded(child: Text(descriptor.name, style: AppText.headline)),
              Text(descriptor.categoryLabel, style: AppText.caption),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            descriptor.baseHosts.join(' · '),
            style: AppText.caption,
          ),
          const SizedBox(height: 4),
          Text(descriptor.validationLabel, style: AppText.caption),
          if (descriptor.needsAdultToggle) ...[
            const SizedBox(height: 4),
            Text(
              descriptor.rating == HutatsuSiteExtRating.unassessed
                  ? 'Belum dinilai kontennya (bukan berarti 18+): '
                        'butuh toggle 18+ profil dewasa di atas.'
                  : 'Konten khusus dewasa (18+): butuh toggle 18+ '
                        'profil dewasa di atas.',
              style: TextStyle(color: AppColors.warning, fontSize: 12),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            _statusLabel(descriptor, status),
            style: TextStyle(
              color: status == HutatsuSiteExtStatus.enabled
                  ? AppColors.success
                  : AppColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              if (descriptor.cluster ==
                  HutatsuSiteExtCluster.filmDrakor)
                FilledButton(
                  onPressed: () {
                    final entry = hutatsuExtClusterCCatalog
                        .where((e) => e.id == descriptor.id)
                        .firstOrNull;
                    if (entry == null) return;
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => FilmCatalogScreen(entry: entry),
                      ),
                    );
                  },
                  child: const Text('Lihat katalog'),
                ),
              if (descriptor.cluster == HutatsuSiteExtCluster.novel)
                FilledButton(
                  onPressed: () {
                    final site = hutatsuNovelSites
                        .where((e) => e.id == descriptor.id)
                        .firstOrNull;
                    if (site == null) return;
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => NovelCatalogScreen(site: site),
                      ),
                    );
                  },
                  child: const Text('Lihat katalog'),
                ),
              if (!installed)
                FilledButton(
                  onPressed: busy
                      ? null
                      : () => _run(
                          descriptor,
                          () => _manager.install(descriptor, _context()),
                          '${descriptor.name} terpasang (nonaktif).',
                        ),
                  child: Text(busy ? 'Memproses…' : 'Pasang'),
                ),
              if (installed && !enabled)
                FilledButton(
                  onPressed: busy
                      ? null
                      : () => _run(
                          descriptor,
                          () => _manager.setEnabled(
                            descriptor,
                            _context(),
                            enabled: true,
                          ),
                          '${descriptor.name} diaktifkan untuk profil ini.',
                        ),
                  child: const Text('Aktifkan'),
                ),
              if (installed && enabled)
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => _run(
                          descriptor,
                          () => _manager.setEnabled(
                            descriptor,
                            _context(),
                            enabled: false,
                          ),
                          '${descriptor.name} dinonaktifkan.',
                        ),
                  child: const Text('Nonaktifkan'),
                ),
              if (installed)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => _run(
                          descriptor,
                          () => _manager.uninstall(descriptor.id),
                          '${descriptor.name} dihapus.',
                        ),
                  child: const Text('Hapus'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Sakelar 18+ di layar ini sendiri: situs belum-dinilai/18+
  /// tidak lagi terkunci tanpa jalan. Menyalakan tetap lewat
  /// persetujuan + gate profil dewasa di wiring; Kids/
  /// incognito/identitas belum termuat tidak bisa menyalakan,
  /// mematikan selalu bisa.
  Widget _adultToggleCard(HutatsuSiteExtContext extContext) {
    final on = extContext.adultToggleEnabled;
    final canEnable =
        extContext.identityLoaded &&
        !extContext.isKids &&
        !extContext.incognito;
    final callback = widget.onAdultToggleChanged;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sumber 18+ / belum dinilai', style: AppText.body),
                const SizedBox(height: 2),
                Text(
                  on
                      ? 'Aktif untuk profil dewasa ini. Situs '
                            'belum-dinilai dan 18+ bisa dipasang '
                            'bila index resmi terbit.'
                      : 'Mati. Situs yang belum dinilai kontennya '
                            '(bukan berarti 18+) dan situs 18+ '
                            'terkunci sampai sakelar ini dinyalakan '
                            'profil dewasa.',
                  style: AppText.caption,
                ),
              ],
            ),
          ),
          Switch(
            value: on,
            onChanged: callback == null || (!on && !canEnable)
                ? null
                : (value) async {
                    await callback(context, value);
                    _refresh();
                  },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final extContext = _context();
    final catalog = hutatsuSiteExtCatalog();
    final query = _query.trim().toLowerCase();
    final visible = <HutatsuSiteExtDescriptor>[
      for (final descriptor in catalog)
        if (!(extContext.isKids && descriptor.needsAdultToggle) &&
            (query.isEmpty ||
            descriptor.name.toLowerCase().contains(query) ||
                descriptor.baseHosts.any((host) => host.contains(query))))
          descriptor,
    ];
    final banner = !extContext.identityLoaded
        ? 'Profil belum termuat — pemasangan dan aktivasi ditahan.'
        : extContext.isKids
        ? 'Profil Anak: hanya situs yang sudah dinilai aman '
              'yang tampil, dan pemasangan/aktivasi ditahan. '
              'Menonaktifkan/menghapus tetap bisa.'
        : extContext.incognito
        ? 'Mode samaran aktif: pemasangan dan aktivasi ditahan. '
              'Menonaktifkan/menghapus tetap bisa.'
        : null;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Ekstensi per Situs', style: AppText.barTitle),
      ),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
              children: [
                Text(
                  'Katalog resmi situs anime, donghua, film, dan '
                  'drakor. Film/drakor bawaan langsung bisa dibuka '
                  'katalognya tanpa memasang apa pun; index artefak '
                  'resmi belum diterbitkan untuk pemasangan.',
                  style: AppText.caption,
                ),
                const SizedBox(height: 12),
                _adultToggleCard(extContext),
                if (banner != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surface2,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(banner, style: AppText.body),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _search,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: const InputDecoration(
                    hintText: 'Cari situs…',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 16),
                if (visible.isEmpty)
                  Text(
                    'Tidak ada situs yang cocok.',
                    style: AppText.caption,
                  ),
                for (final descriptor in visible)
                  _tile(descriptor, extContext),
              ],
            ),
    );
  }
}
