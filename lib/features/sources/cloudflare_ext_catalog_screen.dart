/// Layar katalog paket Hutatsu dari index Cloudflare
/// terverifikasi tanda tangan Ed25519.
///
/// Layar ini hanya menampilkan katalog yang sudah lolos
/// verifikasi pin kunci publik aplikasi
/// (`fetchVerifiedCloudflareExtCatalog`): status tanda
/// tangan jujur, pencarian, saringan source/ext/batch,
/// badge + prioritas kandidat bawaan (builtin subset
/// terverifikasi), dan keadaan loading/error/kosong yang
/// dibedakan jujur — gagal verifikasi bukan katalog kosong.
///
/// Nol auto-install/auto-eksekusi: tombol Pasang tampil
/// disabled dengan keterangan jujur sampai jalur pasang
/// terverifikasi dibangun ronde tersendiri. Layar bisa
/// dibuka fresh-install tanpa input pengguna; loader
/// disuntik lapisan wiring.
library;

import 'package:flutter/material.dart';

import '../../core/provider/cloudflare_ext_index.dart';
import '../../core/provider/cloudflare_ext_index_signature.dart';

/// Batas baris yang dirender sekali tampil; katalog live
/// belasan ribu paket, sisanya dipersempit lewat pencarian/
/// saringan (dinyatakan jujur di layar).
const int cloudflareExtCatalogMaxRows = 200;

class CloudflareExtCatalogScreen extends StatefulWidget {
  const CloudflareExtCatalogScreen({super.key, required this.loader});

  /// Pengambil katalog terverifikasi; melempar
  /// [CloudflareExtSignatureException] bila tanda tangan
  /// gagal, yang ditampilkan sebagai error verifikasi.
  final Future<CloudflareExtVerifiedCatalog> Function() loader;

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
    return Column(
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
              hintText: 'Cari paket atau sumber…',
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
                label: ext,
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
                label: batch,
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
            for (final source in _topKeys(index.groupBySource()))
              _chip(
                key: ValueKey('cf-source-$source'),
                label: source,
                selected: _source == source,
                onSelected: () => setState(() {
                  _source = source;
                  _sourceMissing = false;
                }),
              ),
            if ((index.groupBySource()[''] ?? const []).isNotEmpty)
              _chip(
                key: const ValueKey('cf-source-tanpa'),
                label: 'Tanpa sumber',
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
          child: Text(
            visible.length > rows.length
                ? 'Menampilkan ${rows.length} pertama dari '
                    '${visible.length} paket cocok — persempit '
                    'pencarian/saringan. Pasang belum tersedia '
                    'dari katalog ini.'
                : '${visible.length} paket cocok. Pasang belum '
                    'tersedia dari katalog ini.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? const Center(
                  child: Text(
                    'Tidak ada paket cocok dengan pencarian/saringan.',
                  ),
                )
              : ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, i) =>
                      _packageRow(context, catalog, rows[i]),
                ),
        ),
      ],
    );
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

  Widget _chipRow({required String label, required List<Widget> children}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Row(
        children: [
          SizedBox(width: 56, child: Text(label)),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: children),
            ),
          ),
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
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        key: key,
        label: Text(label),
        selected: selected,
        onSelected: (_) => onSelected(),
      ),
    );
  }

  Widget _packageRow(
    BuildContext context,
    CloudflareExtVerifiedCatalog catalog,
    CloudflareExtPackage pkg,
  ) {
    final name = pkg.key.split('/').last;
    final isBuiltin = catalog.builtinKeys.contains(pkg.key);
    final sizeKb = (pkg.bytes / 1024).toStringAsFixed(0);
    return ListTile(
      dense: true,
      title: Row(
        children: [
          Expanded(child: Text(name, overflow: TextOverflow.ellipsis)),
          if (isBuiltin) ...[
            const SizedBox(width: 8),
            const Chip(
              label: Text('Bawaan'),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ],
      ),
      subtitle: Text(
        '${pkg.source ?? 'tanpa sumber'} · ${pkg.ext} · '
        '${pkg.batch} · $sizeKb KB',
        overflow: TextOverflow.ellipsis,
      ),
      // Jalur pasang terverifikasi belum dibangun: disabled
      // jujur, bukan tombol karangan dan bukan auto-install.
      trailing: const TextButton(onPressed: null, child: Text('Pasang')),
    );
  }
}
