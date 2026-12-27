/// Layar katalog paket Hutatsu dari index Cloudflare
/// terverifikasi tanda tangan Ed25519.
///
/// Layar ini hanya menampilkan katalog yang sudah lolos
/// verifikasi pin kunci publik aplikasi
/// (`fetchVerifiedCloudflareExtCatalog`): status tanda
/// tangan jujur, pencarian, saringan format/batch/sumber,
/// badge + prioritas kandidat bawaan (builtin subset
/// terverifikasi), dan keadaan loading/error/kosong yang
/// dibedakan jujur — gagal verifikasi bukan katalog kosong.
///
/// Permukaan bersih (keluhan ulasan video owner 27 Des 2026):
/// nama berkas hash, URL jsdelivr/raw mentah, dan batch mentah
/// tidak pernah tampil; baris paket memakai metadata turunan
/// index (nama bersih, ikon tipe, bahasa, tipe konten, label
/// sumber, versi, ukuran — lihat `CloudflareExtPackage`).
/// Chip saringan memakai Wrap supaya tidak tabrakan/kepotong
/// scroll horizontal, dan 0 hasil punya empty state + tombol
/// reset filter.
///
/// Pasang: plugin CloudStream `.cs3` dipasang lewat jalur
/// existing (`CloudStreamManager.installPlugin`, disuntik
/// wiring) sesudah peringatan komunitas wajib + konfirmasi
/// gerbang DEX R52 — nol auto-install. Paket lain (APK
/// Aniyomi/Mihon/IReader, JS LNReader, Aidoku, Seanime) butuh
/// metadata pkg/site yang tidak ada di index, jadi tombolnya
/// Info dengan penjelasan jujur, bukan Pasang karangan.
/// Layar bisa dibuka fresh-install tanpa input pengguna.
library;

import 'package:flutter/material.dart';

import '../../core/dexgate/dex_trust.dart';
import '../../core/provider/cloudflare_ext_index.dart';
import '../../core/provider/cloudflare_ext_index_signature.dart';
import 'community_install_warning_dialog.dart';
import 'dex_trust_dialog.dart';

/// Batas baris yang dirender sekali tampil; katalog live
/// 7491 paket, sisanya dipersempit lewat pencarian/
/// saringan (dinyatakan jujur di layar).
const int cloudflareExtCatalogMaxRows = 200;

/// Pemasang paket katalog lewat jalur install existing;
/// melempar bila gagal/ditolak gerbang. [confirm] adalah
/// konfirmasi gerbang DEX yang ditampilkan layar ini.
typedef CloudflareExtInstaller =
    Future<void> Function(CloudflareExtPackage pkg, DexTrustConfirm confirm);

class CloudflareExtCatalogScreen extends StatefulWidget {
  const CloudflareExtCatalogScreen({
    super.key,
    required this.loader,
    this.installer,
  });

  /// Pengambil katalog terverifikasi; melempar
  /// [CloudflareExtSignatureException] bila tanda tangan
  /// gagal, yang ditampilkan sebagai error verifikasi.
  final Future<CloudflareExtVerifiedCatalog> Function() loader;

  /// Pemasang cs3 produksi dari wiring; null berarti tombol
  /// Pasang tidak ditawarkan (Info jujur saja).
  final CloudflareExtInstaller? installer;

  @override
  State<CloudflareExtCatalogScreen> createState() =>
      _CloudflareExtCatalogScreenState();
}

class _CloudflareExtCatalogScreenState
    extends State<CloudflareExtCatalogScreen> {
  final TextEditingController _searchController = TextEditingController();
  CloudflareExtVerifiedCatalog? _catalog;
  Object? _error;
  bool _loading = true;
  String _query = '';
  String? _ext;
  String? _batch;
  String? _source;
  bool _sourceMissing = false;
  final Set<String> _installing = <String>{};
  final Set<String> _installed = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final catalog = await widget.loader();
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  bool get _filterActive =>
      _query.trim().isNotEmpty ||
      _ext != null ||
      _batch != null ||
      _source != null ||
      _sourceMissing;

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _ext = null;
      _batch = null;
      _source = null;
      _sourceMissing = false;
    });
  }

  List<String> _topKeys(Map<String, List<CloudflareExtPackage>> groups) {
    final entries = groups.entries.where((e) => e.key.isNotEmpty).toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    return entries.take(8).map((e) => e.key).toList(growable: false);
  }

  List<CloudflareExtPackage> _visible(CloudflareExtVerifiedCatalog catalog) {
    final filtered = catalog.index.filter(
      source: _source,
      ext: _ext,
      batch: _batch,
      query: _query,
      sourceMissing: _sourceMissing,
    );
    // Kandidat bawaan diprioritaskan, urutan index utuh di
    // dalam tiap kelompok.
    final builtin = <CloudflareExtPackage>[];
    final rest = <CloudflareExtPackage>[];
    for (final pkg in filtered) {
      (catalog.builtinKeys.contains(pkg.key) ? builtin : rest).add(pkg);
    }
    return [...builtin, ...rest];
  }

  Future<void> _install(CloudflareExtPackage pkg) async {
    final installer = widget.installer;
    if (installer == null || _installing.contains(pkg.key)) return;
    // Peringatan wajib ekstensi komunitas sebelum unduh apa pun;
    // Batal berarti tidak ada yang dipasang.
    final proceed = await showCommunityInstallWarning(
      context,
      name: pkg.displayName,
      signer: '',
      repo: pkg.sourceLabel,
    );
    if (!proceed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _installing.add(pkg.key));
    try {
      await installer(pkg, (c) => showDexTrustConfirm(context, c));
      if (!mounted) return;
      setState(() => _installed.add(pkg.key));
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text('${pkg.displayName} terpasang.')),
        );
    } catch (e) {
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              e is DexTrustRefused
                  ? '${pkg.displayName} ditolak gerbang kepercayaan '
                        '(${e.reason.name}); tidak ada yang dipasang.'
                  : '${pkg.displayName} gagal dipasang: $e',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _installing.remove(pkg.key));
    }
  }

  void _showInfo(CloudflareExtPackage pkg) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _packageIcon(context, pkg),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    pkg.displayName,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(_subtitle(pkg)),
            const SizedBox(height: 12),
            Text(
              pkg.installableFromCatalog
                  ? 'Paket CloudStream ini bisa dipasang langsung '
                        'dari katalog dengan tombol Pasang.'
                  : 'Paket ini belum bisa dipasang langsung dari '
                        'katalog: index katalog tidak membawa metadata '
                        'pemasangan ekosistemnya (nama paket/situs), '
                        'jadi Hutatsu tidak mengarangnya. Pasang lewat '
                        'repositori ${pkg.typeLabel.split(' · ').last} '
                        'di Pengaturan Sumber.',
            ),
          ],
        ),
      ),
    );
  }

  String _subtitle(CloudflareExtPackage pkg) {
    final sizeKb = (pkg.bytes / 1024).toStringAsFixed(0);
    return <String>[
      pkg.typeLabel,
      if (pkg.languageLabel != null) pkg.languageLabel!,
      pkg.sourceLabel,
      if (pkg.versionLabel != null) pkg.versionLabel!,
      '$sizeKb KB',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Katalog Paket Hutatsu')),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Mengambil katalog dan memverifikasi tanda tangan…'),
          ],
        ),
      );
    }
    final error = _error;
    if (error != null) {
      final isSignature = error is CloudflareExtSignatureException;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.gpp_bad_outlined, size: 48),
              const SizedBox(height: 16),
              Text(
                isSignature
                    ? 'Katalog ditolak: verifikasi tanda tangan gagal. '
                          'Index tidak dipercaya dan tidak ditampilkan.'
                    : 'Katalog gagal diambil.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text('$error', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              TextButton(onPressed: _load, child: const Text('Coba lagi')),
            ],
          ),
        ),
      );
    }
    final catalog = _catalog!;
    final index = catalog.index;
    final visible = _visible(catalog);
    final rows = visible.take(cloudflareExtCatalogMaxRows).toList();
    final sourceGroups = index.groupBySource();
    // Header (status+cari+chip Wrap) + daftar dalam satu scroll:
    // chip Wrap bertambah tinggi di layar sempit dan tidak boleh
    // menjepit daftar sampai overflow.
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    Icon(
                      index.signatureVerified
                          ? Icons.verified_outlined
                          : Icons.gpp_bad_outlined,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        index.signatureVerified
                            ? 'Tanda tangan Ed25519 terverifikasi '
                                  '($cloudflareExtIndexKeyId) · '
                                  '${index.count} paket · '
                                  '${catalog.builtinKeys.length} kandidat bawaan'
                            : 'Tanda tangan belum terverifikasi',
                      ),
                    ),
                  ],
                ),
              ),
              if (catalog.builtinError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Text(
                    'Daftar kandidat bawaan gagal diambil; katalog '
                    'terverifikasi tetap tampil tanpa badge bawaan.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: TextField(
                  key: const ValueKey('cf-catalog-search'),
                  controller: _searchController,
                  decoration: const InputDecoration(
                    hintText: 'Cari nama, bahasa, tipe, atau sumber…',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              _chipRow(
                label: 'Format',
                children: [
                  _chip(
                    key: const ValueKey('cf-ext-semua'),
                    label: 'Semua',
                    selected: _ext == null,
                    onSelected: () => setState(() => _ext = null),
                  ),
                  for (final ext in _topKeys(index.groupByExt()))
                    _chip(
                      key: ValueKey('cf-ext-$ext'),
                      label: ext.toUpperCase(),
                      selected: _ext == ext,
                      onSelected: () => setState(() => _ext = ext),
                    ),
                ],
              ),
              _chipRow(
                label: 'Batch',
                children: [
                  _chip(
                    key: const ValueKey('cf-batch-semua'),
                    label: 'Semua',
                    selected: _batch == null,
                    onSelected: () => setState(() => _batch = null),
                  ),
                  for (final batch in _topKeys(_groupByBatch(index)))
                    _chip(
                      key: ValueKey('cf-batch-$batch'),
                      label: _batchLabel(batch),
                      selected: _batch == batch,
                      onSelected: () => setState(() => _batch = batch),
                    ),
                ],
              ),
              _chipRow(
                label: 'Sumber',
                children: [
                  _chip(
                    key: const ValueKey('cf-source-semua'),
                    label: 'Semua',
                    selected: _source == null && !_sourceMissing,
                    onSelected: () => setState(() {
                      _source = null;
                      _sourceMissing = false;
                    }),
                  ),
                  for (final source in _topKeys(sourceGroups))
                    _chip(
                      key: ValueKey('cf-source-$source'),
                      // Label bersih dari paket pertama kelompok ini;
                      // URL sumber mentah tidak pernah jadi chip.
                      label: sourceGroups[source]!.first.sourceLabel,
                      selected: _source == source,
                      onSelected: () => setState(() {
                        _source = source;
                        _sourceMissing = false;
                      }),
                    ),
                  if ((sourceGroups[''] ?? const []).isNotEmpty)
                    _chip(
                      key: const ValueKey('cf-source-tanpa'),
                      label: 'Tanpa label sumber',
                      selected: _sourceMissing,
                      onSelected: () => setState(() {
                        _source = null;
                        _sourceMissing = true;
                      }),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        visible.length > rows.length
                            ? 'Menampilkan ${rows.length} pertama dari '
                                  '${visible.length} paket cocok — persempit '
                                  'pencarian/saringan.'
                            : '${visible.length} paket cocok.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    if (_filterActive)
                      TextButton(
                        key: const ValueKey('cf-reset-filter'),
                        onPressed: _resetFilters,
                        child: const Text('Reset filter'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (rows.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.search_off_outlined, size: 48),
                    const SizedBox(height: 16),
                    const Text(
                      'Tidak ada paket cocok dengan pencarian/saringan.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.tonal(
                      key: const ValueKey('cf-empty-reset-filter'),
                      onPressed: _resetFilters,
                      child: const Text('Reset filter'),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) => _packageRow(context, catalog, rows[i]),
          ),
      ],
    );
  }

  /// `batch1` -> `Batch 1`; batch tak dikenal tampil apa adanya.
  String _batchLabel(String batch) {
    final match = RegExp(r'^batch(\d+)([a-z]?)$').firstMatch(batch);
    if (match == null) return batch;
    return 'Batch ${match.group(1)}${match.group(2)}';
  }

  Map<String, List<CloudflareExtPackage>> _groupByBatch(
    CloudflareExtIndex index,
  ) {
    final groups = <String, List<CloudflareExtPackage>>{};
    for (final pkg in index.packages) {
      groups.putIfAbsent(pkg.batch, () => []).add(pkg);
    }
    return groups;
  }

  /// Baris chip Wrap: chip turun ke baris berikutnya, tidak
  /// tabrakan dan tidak kepotong scroll horizontal.
  Widget _chipRow({required String label, required List<Widget> children}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 56,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(label),
            ),
          ),
          Expanded(child: Wrap(spacing: 8, runSpacing: 4, children: children)),
        ],
      ),
    );
  }

  Widget _chip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    return ChoiceChip(
      key: key,
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
    );
  }

  /// Ikon tipe konten + inisial nama; index tidak membawa URL
  /// ikon per paket, jadi tidak ada ikon jaringan karangan.
  Widget _packageIcon(BuildContext context, CloudflareExtPackage pkg) {
    final icon = switch (pkg.typeLabel.split(' · ').first) {
      'Anime' => Icons.animation_outlined,
      'Manga' => Icons.menu_book_outlined,
      'Novel' || 'Novel & manga' => Icons.book_outlined,
      'Film & serial' => Icons.movie_outlined,
      'Ikon' => Icons.image_outlined,
      _ => Icons.extension_outlined,
    };
    return CircleAvatar(
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(icon, size: 20),
          Positioned(
            right: 0,
            bottom: 0,
            child: Text(
              pkg.displayName.characters.first.toUpperCase(),
              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _packageRow(
    BuildContext context,
    CloudflareExtVerifiedCatalog catalog,
    CloudflareExtPackage pkg,
  ) {
    final isBuiltin = catalog.builtinKeys.contains(pkg.key);
    final canInstall = pkg.installableFromCatalog && widget.installer != null;
    final installing = _installing.contains(pkg.key);
    final installed = _installed.contains(pkg.key);
    return ListTile(
      dense: true,
      leading: _packageIcon(context, pkg),
      title: Row(
        children: [
          Expanded(
            child: Text(pkg.displayName, overflow: TextOverflow.ellipsis),
          ),
          if (isBuiltin) ...[
            const SizedBox(width: 8),
            const Chip(
              label: Text('Bawaan'),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ],
      ),
      subtitle: Text(_subtitle(pkg), overflow: TextOverflow.ellipsis),
      trailing: canInstall
          ? TextButton(
              key: ValueKey('cf-install-${pkg.key}'),
              onPressed: installing || installed ? null : () => _install(pkg),
              child: Text(
                installed
                    ? 'Terpasang'
                    : installing
                    ? 'Memasang…'
                    : 'Pasang',
              ),
            )
          : TextButton(
              key: ValueKey('cf-info-${pkg.key}'),
              onPressed: () => _showInfo(pkg),
              child: const Text('Info'),
            ),
    );
  }
}
