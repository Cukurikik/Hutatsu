/// Layar hub Ekstensi Terkelola deklaratif:
/// daftar ekstensi deklaratif terpasang dari rute
/// hub interpreter, dibuka dari hub sumber
/// (ponsel + TV).
///
/// Layar hanya merender keadaan jujur rute
/// ([HutatsuDeclarativeHubRoute]): gate tertutup
/// (Kids/incognito/identitas belum termuat) tanpa
/// nama entri, kosong jujur bila belum ada record
/// terpasang, label resmi/belum terverifikasi/18+/
/// karantina/nonaktif per entri. Ketukan entri
/// membuat pemanggil UI lewat factory host produksi
/// dan membuka layar katalog deklaratif; pemanggil
/// ditutup sesudah kembali. Layar tidak memasang
/// apa pun (komunitas tidak dipasang otomatis),
/// tidak mengetik URL, dan tidak menjalankan kode
/// ekstensi; kode arbitrer tetap tidak dijalankan.
library;

import 'package:flutter/material.dart';

import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_list_focusable.dart';
import 'declarative_extension_catalog_screen.dart';

class DeclarativeExtensionHubScreen
    extends StatefulWidget {
  const DeclarativeExtensionHubScreen({
    super.key,
    required this.route,
    this.isTv = false,
    this.gateListenable,
    this.onItemTap,
  });

  final HutatsuDeclarativeHubRoute route;

  /// Baris fokus D-pad TV bila benar.
  final bool isTv;

  /// Sinyal flip gate (incognito/toggle 18+/profil)
  /// dari wiring produksi: daftar dimuat ulang dan
  /// gate rute menyembunyikan nama seketika.
  final Listenable? gateListenable;

  /// Navigasi item katalog milik lapisan aplikasi.
  final void Function(HutatsuDeclarativeCatalogItem item)?
      onItemTap;

  @override
  State<DeclarativeExtensionHubScreen> createState() =>
      _DeclarativeExtensionHubScreenState();
}

class _DeclarativeExtensionHubScreenState
    extends State<DeclarativeExtensionHubScreen> {
  HutatsuDeclarativeHubResult? _result;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    widget.gateListenable?.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    widget.gateListenable?.removeListener(_reload);
    _generation++;
    super.dispose();
  }

  Future<void> _reload() async {
    final generation = ++_generation;
    final result = await widget.route.loadEntries();
    if (!mounted || generation != _generation) return;
    setState(() => _result = result);
  }

  Future<void> _openEntry(
    HutatsuDeclarativeHubEntry entry,
  ) async {
    final caller = widget.route.createCaller(entry);
    if (caller == null) {
      // Gate flip sesudah daftar dimuat: muat ulang
      // agar nama tersembunyi, jangan buka katalog.
      await _reload();
      return;
    }
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              DeclarativeExtensionCatalogScreen(
            caller: caller,
            title: entry.name,
            onItemTap: widget.onItemTap,
            contentIsAdult:
                widget.route.contentIsAdult(),
          ),
        ),
      );
    } finally {
      caller.dispose();
    }
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text('Ekstensi Terkelola'),
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final result = _result;
    if (result == null) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }
    switch (result.phase) {
      case HutatsuDeclarativeHubPhase.blocked:
        return _message(
          'Ekstensi terkelola tidak tersedia untuk '
          'profil ini.',
        );
      case HutatsuDeclarativeHubPhase.failed:
        return _message(
          'Daftar ekstensi terkelola gagal dimuat.',
          actionLabel: 'Coba lagi',
          onAction: _reload,
        );
      case HutatsuDeclarativeHubPhase.ready:
        if (result.entries.isEmpty) {
          return _message(
            'Belum ada ekstensi deklaratif terpasang. '
            'Ekstensi resmi dikelola otomatis bila '
            'tersedia; ekstensi komunitas tidak '
            'dipasang otomatis.',
            actionLabel: 'Muat ulang',
            onAction: _reload,
          );
        }
        return ListView(
          padding:
              const EdgeInsets.fromLTRB(20, 12, 20, 40),
          children: [
            for (var i = 0;
                i < result.entries.length;
                i++) ...[
              if (i > 0) const SizedBox(height: 12),
              _entryRow(result.entries[i], i == 0),
            ],
            if (result.hiddenCount > 0 ||
                result.duplicateCount > 0 ||
                result.truncated) ...[
              const SizedBox(height: 16),
              Text(
                _countsNote(result),
                style: AppText.caption,
              ),
            ],
          ],
        );
    }
  }

  String _countsNote(HutatsuDeclarativeHubResult result) {
    final parts = <String>[
      if (result.hiddenCount > 0)
        '${result.hiddenCount} ekstensi disembunyikan '
            'gate profil',
      if (result.duplicateCount > 0)
        '${result.duplicateCount} duplikat dibuang',
      if (result.truncated) 'daftar terpotong batas hub',
    ];
    return parts.join(' · ');
  }

  Widget _message(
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
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppText.body,
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 16),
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

  Widget _entryRow(
    HutatsuDeclarativeHubEntry entry,
    bool first,
  ) {
    final subtitle = [
      entry.provenanceLabel,
      if (entry.isNsfw) '18+',
      if (entry.disabledReason != null)
        entry.disabledReason!,
    ].join(' · ');
    final content = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 16,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.extension_rounded,
              color: AppColors.textSecondary,
              size: 22,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(entry.name, style: AppText.headline),
                const SizedBox(height: 3),
                Text(subtitle, style: AppText.caption),
              ],
            ),
          ),
          if (entry.isCommunityUnverified)
            const Chip(
              label: Text('Belum terverifikasi'),
              visualDensity: VisualDensity.compact,
            )
          else if (entry.tappable)
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textTertiary,
              size: 22,
            ),
        ],
      ),
    );
    if (!entry.tappable) {
      return Opacity(opacity: 0.55, child: content);
    }
    if (widget.isTv) {
      return TvListFocusable(
        autofocus: first,
        semanticLabel: entry.name,
        onTap: () => _openEntry(entry),
        child: content,
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _openEntry(entry),
      child: content,
    );
  }
}
