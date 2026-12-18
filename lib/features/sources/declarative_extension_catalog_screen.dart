/// Layar katalog ekstensi deklaratif: permukaan UI
/// pemanggil interpreter deklaratif.
///
/// Layar ini hanya menampilkan keadaan jujur dari
/// [HutatsuDeclarativeUiCaller] (loading/ready/
/// blocked/failed + pesan host + label belum
/// terverifikasi komunitas + hitungan dibuang/
/// terpotong) dan meneruskan maksud pengguna
/// (cari, halaman berikut, coba lagi, ketuk item)
/// ke pemanggil. Layar tidak membuat rencana, tidak
/// mengetik URL fetch, tidak menjalankan kode
/// ekstensi, dan tidak membuka URL item sendiri:
/// ketukan item diserahkan ke [onItemTap] lapisan
/// aplikasi yang memutuskan navigasi. Kode pihak
/// ketiga arbitrer tetap tidak dijalankan; gerbang
/// owner Tahap 4 tidak dibuka.
library;

import 'package:flutter/material.dart';

import '../../core/hutatsu_plugin/hutatsu_plugin.dart';

class DeclarativeExtensionCatalogScreen
    extends StatefulWidget {
  const DeclarativeExtensionCatalogScreen({
    super.key,
    required this.caller,
    required this.title,
    this.onItemTap,
    this.searchEnabled = true,
    this.autoLoadCatalog = true,
    this.contentIsAdult = false,
  });

  final HutatsuDeclarativeUiCaller caller;

  /// Nama ekstensi dari record terverifikasi.
  final String title;

  /// Navigasi item milik lapisan aplikasi; layar
  /// tidak membuka URL item sendiri.
  final void Function(HutatsuDeclarativeCatalogItem item)?
      onItemTap;

  /// Tampilkan kotak pencarian bila hook search
  /// bisa dipanggil dari record.
  final bool searchEnabled;

  /// Muat katalog halaman 1 saat layar dibuka bila
  /// hook catalog bisa dipanggil dan keadaan idle.
  final bool autoLoadCatalog;

  /// Opt-in konten dewasa eksplisit dari lapisan
  /// profil (toggle 18+); bawaan tertutup. Gate host
  /// tetap memeriksa Kids/incognito/toggle segar.
  final bool contentIsAdult;

  @override
  State<DeclarativeExtensionCatalogScreen>
      createState() =>
          _DeclarativeExtensionCatalogScreenState();
}

class _DeclarativeExtensionCatalogScreenState
    extends State<DeclarativeExtensionCatalogScreen> {
  final TextEditingController _searchController =
      TextEditingController();
  late HutatsuDeclarativeUiState _state;

  bool get _canSearch =>
      widget.searchEnabled &&
      widget.caller.record.callableHooks.contains(
        HutatsuPluginCapability.searchProvide,
      );

  bool get _canCatalog =>
      widget.caller.record.callableHooks.contains(
        HutatsuPluginCapability.catalogProvide,
      );

  @override
  void initState() {
    super.initState();
    _state = widget.caller.state;
    widget.caller.addListener(_onState);
    if (widget.autoLoadCatalog &&
        _canCatalog &&
        _state.phase == HutatsuDeclarativeUiPhase.idle) {
      // Sesudah frame pertama: listener sudah terpasang.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.caller.loadCatalog(
            contentIsAdult: widget.contentIsAdult,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    widget.caller.removeListener(_onState);
    _searchController.dispose();
    super.dispose();
  }

  void _onState(HutatsuDeclarativeUiState next) {
    if (!mounted) return;
    setState(() => _state = next);
  }

  void _submitSearch() {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    widget.caller.search(
      query,
      contentIsAdult: widget.contentIsAdult,
    );
  }

  @override
  Widget build(BuildContext context) {
    final unverified = _state.unverifiedCommunityLabel ||
        widget.caller.record.isCommunityUnverified;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (unverified)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: Chip(
                  label: Text('Belum terverifikasi'),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_canSearch)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      textInputAction: TextInputAction.search,
                      decoration: const InputDecoration(
                        hintText: 'Cari di ekstensi ini',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _submitSearch(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed:
                        _state.isLoading ? null : _submitSearch,
                    child: const Text('Cari'),
                  ),
                ],
              ),
            ),
          Expanded(child: _buildBody(context)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    switch (_state.phase) {
      case HutatsuDeclarativeUiPhase.idle:
        return _message(
          context,
          _canCatalog
              ? 'Katalog belum dimuat.'
              : 'Ekstensi ini tidak menyediakan katalog '
                  'deklaratif.',
          actionLabel: _canCatalog ? 'Muat katalog' : null,
          onAction: _canCatalog
              ? () => widget.caller.loadCatalog(
                    contentIsAdult:
                        widget.contentIsAdult,
                  )
              : null,
        );
      case HutatsuDeclarativeUiPhase.loading:
        return const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Memuat data ekstensi…'),
            ],
          ),
        );
      case HutatsuDeclarativeUiPhase.blocked:
      case HutatsuDeclarativeUiPhase.failed:
      case HutatsuDeclarativeUiPhase.disposed:
        return _message(
          context,
          _state.messageId.isEmpty
              ? 'Operasi ekstensi gagal.'
              : _state.messageId,
          actionLabel:
              _state.phase == HutatsuDeclarativeUiPhase.disposed
                  ? null
                  : 'Coba lagi',
          onAction:
              _state.phase == HutatsuDeclarativeUiPhase.disposed
                  ? null
                  : () => widget.caller.retry(),
        );
      case HutatsuDeclarativeUiPhase.ready:
        return _buildReady(context);
    }
  }

  Widget _message(
    BuildContext context,
    String text, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: onAction,
                child: Text(actionLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildReady(BuildContext context) {
    final items = _state.items;
    return Column(
      children: [
        if (_state.droppedCount > 0 || _state.truncated)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Text(
              [
                if (_state.droppedCount > 0)
                  '${_state.droppedCount} item tidak sah '
                      'dibuang.',
                if (_state.truncated)
                  'Hasil terpotong batas host.',
              ].join(' '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        Expanded(
          child: items.isEmpty
              ? _message(context, 'Tidak ada hasil.')
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final subtitle = [
                      if (item.number != null)
                        'Nomor ${item.number}',
                      if (item.language != null)
                        item.language!,
                      if (item.nsfw) '18+',
                    ].join(' • ');
                    return ListTile(
                      leading: item.coverUrl == null
                          ? const Icon(Icons.extension)
                          : Image.network(
                              item.coverUrl!,
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                              errorBuilder:
                                  (context, error, stack) =>
                                      const Icon(
                                Icons.broken_image,
                              ),
                            ),
                      title: Text(item.title),
                      subtitle: subtitle.isEmpty
                          ? null
                          : Text(subtitle),
                      onTap: widget.onItemTap == null
                          ? null
                          : () => widget.onItemTap!(item),
                    );
                  },
                ),
        ),
        if (_state.hasNext)
          Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton(
              onPressed: () => widget.caller.loadNextPage(),
              child: const Text('Halaman berikut'),
            ),
          ),
      ],
    );
  }
}
