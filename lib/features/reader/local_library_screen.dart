/// Layar perpustakaan lokal: daftar EPUB/CBZ/PDF hasil impor profil
/// aktif, impor baru, buka, dan hapus.
///
/// Aturan gate (lebih ketat dari `canList` store, sesuai caveat C3):
/// profil Anak, incognito menyala, atau identitas belum termuat =
/// layar tertutup total — judul buku tidak tampil, tidak bisa dibuka,
/// tidak bisa dihapus, tidak bisa impor. Gate dibaca segar sebelum
/// tampil/buka/hapus/impor dan setiap profil/incognito berubah;
/// daftar yang sudah tampil dikosongkan seketika saat gate menutup
/// atau identitas berganti, supaya judul profil sebelumnya tidak
/// bocor ke profil berikutnya.
///
/// CBZ dibuka pembaca lokal berbasis provider `CbzImage` yang sama
/// dengan halaman unduhan. EPUB/PDF jujur belum punya pembaca di
/// aplikasi ini: mengetuknya menampilkan pemberitahuan itu, bukan
/// membuka apa pun yang pura-pura bisa.
library;

import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/local_library/local_book_validator.dart';
import '../../core/local_library/local_library_store.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/routing/app_navigator.dart';
import '../../core/routing/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/app_dialog.dart';
import '../../l10n/l10n.dart';
import 'local_cbz_reader_screen.dart';
import 'local_library_import.dart';

/// Alur impor yang bisa di-inject di test; produksi memakai picker.
typedef LocalBookImporter = Future<LocalBookImportResult> Function();

/// Pembuka CBZ yang bisa di-inject di test; produksi mendorong
/// [LocalCbzReaderScreen] lewat rute reader.
typedef LocalCbzOpener =
    Future<void> Function(
      BuildContext context,
      LocalBookEntry entry,
      String archivePath,
      List<int> pageIndices,
    );

class LocalLibraryScreen extends StatefulWidget {
  const LocalLibraryScreen({
    super.key,
    this.store,
    this.gateProvider,
    this.gateListenable,
    this.importer,
    this.cbzOpener,
  });

  /// Null = store produksi dari DI.
  final LocalLibraryStore? store;

  /// Null = gate segar dari store profil produksi + incognito.
  final LocalLibraryGateProvider? gateProvider;

  /// Berubah saat profil/incognito berubah. Null + gate produksi =
  /// gabungan notifier profil/incognito; null + gate inject = tidak
  /// ada listener (test menggerakkan reload lewat rebuild).
  final Listenable? gateListenable;

  final LocalBookImporter? importer;
  final LocalCbzOpener? cbzOpener;

  @override
  State<LocalLibraryScreen> createState() => _LocalLibraryScreenState();
}

class _LocalLibraryScreenState extends State<LocalLibraryScreen> {
  late final LocalLibraryStore _store;
  late final LocalLibraryGateProvider _gateProvider;
  Listenable? _gateListenable;

  List<LocalBookEntry> _entries = const [];
  LocalLibraryGate? _listedGate;
  bool _loading = true;
  bool _gateClosed = false;
  bool _busy = false;
  int _reloadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? sl<LocalLibraryStore>();
    if (widget.gateProvider != null) {
      _gateProvider = widget.gateProvider!;
      _gateListenable = widget.gateListenable;
    } else {
      final profiles = sl<ViewerProfileStore>();
      _gateProvider = () => localLibraryGateFrom(profiles);
      _gateListenable =
          widget.gateListenable ??
          Listenable.merge([
            IncognitoMode.notifier,
            profiles.active,
            profiles.contextRevision,
          ]);
    }
    _gateListenable?.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    _gateListenable?.removeListener(_reload);
    super.dispose();
  }

  /// Gate segar yang masih berhak atas daftar yang sedang tampil.
  LocalLibraryGate? _freshGateForListed() {
    final gate = _gateProvider();
    final listed = _listedGate;
    if (!gate.canImport) return null;
    if (listed != null && !gate.sameIdentity(listed)) return null;
    return gate;
  }

  Future<void> _reload() async {
    final generation = ++_reloadGeneration;
    final gate = _gateProvider();
    if (!gate.canImport) {
      // Kosongkan seketika: judul profil sebelumnya tidak boleh
      // menunggu hasil async untuk hilang.
      if (mounted) {
        setState(() {
          _entries = const [];
          _listedGate = null;
          _gateClosed = true;
          _loading = false;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        if (_listedGate == null || !gate.sameIdentity(_listedGate!)) {
          _entries = const [];
        }
        _gateClosed = false;
        _loading = true;
      });
    }
    final entries = await _store.listBooks(gate);
    if (!mounted || generation != _reloadGeneration) return;
    // Identitas bisa berganti selagi daftar dibaca; hasil lama dibuang.
    final fresh = _gateProvider();
    if (!fresh.canImport || !fresh.sameIdentity(gate)) {
      setState(() {
        _entries = const [];
        _listedGate = null;
        _gateClosed = true;
        _loading = false;
      });
      return;
    }
    setState(() {
      _entries = entries;
      _listedGate = gate;
      _gateClosed = false;
      _loading = false;
    });
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _import() async {
    if (_busy || _freshGateForListed() == null) {
      await _reload();
      return;
    }
    setState(() => _busy = true);
    try {
      final result =
          await (widget.importer?.call() ??
              importPickedLocalBook(
                store: _store,
                gateProvider: _gateProvider,
              ));
      if (!mounted) return;
      final l10n = context.l10n;
      if (result.ok) {
        _snack(
          result.alreadyPresent
              ? l10n.localLibraryAlreadyPresent
              : l10n.localLibraryImported,
        );
      } else if (result.reason == LocalBookRejectReason.gateClosed) {
        _snack(l10n.localLibraryGateClosed);
      } else {
        _snack(l10n.localLibraryImportFailed);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _reload();
  }

  Future<void> _open(LocalBookEntry entry) async {
    final gate = _freshGateForListed();
    if (gate == null) {
      await _reload();
      return;
    }
    if (entry.kind != LocalBookKind.cbz) {
      // Jujur: belum ada pembaca EPUB/PDF di aplikasi ini.
      await AppDialog.alert(
        context,
        title: context.l10n.localLibraryTitle,
        message: context.l10n.localLibraryNoReader(
          entry.kind.extension.toUpperCase(),
        ),
      );
      return;
    }
    final path = await _store.storedPathFor(entry, gate);
    final indices = path == null
        ? const <int>[]
        : await localCbzImagePageIndices(path);
    if (!mounted) return;
    // Gate dicek lagi tepat sebelum layar baca didorong.
    final fresh = _freshGateForListed();
    if (fresh == null) {
      await _reload();
      return;
    }
    if (path == null || indices.isEmpty) {
      _snack(context.l10n.localLibraryOpenFailed);
      return;
    }
    final opener = widget.cbzOpener;
    if (opener != null) {
      await opener(context, entry, path, indices);
      return;
    }
    await Navigator.of(context).pushReader<void>(
      PageBuilderRouteArgs(
        builder: (_) => LocalCbzReaderScreen(
          title: entry.displayName,
          archivePath: path,
          pageIndices: indices,
          gateProvider: _gateProvider,
          expectedGate: fresh,
          gateListenable: _gateListenable,
        ),
      ),
    );
  }

  Future<void> _delete(LocalBookEntry entry) async {
    if (_freshGateForListed() == null) {
      await _reload();
      return;
    }
    final l10n = context.l10n;
    // Dialog generik tanpa judul buku: konfirmasi tidak boleh jadi
    // jalur bocor bila profil berganti selagi dialog terbuka.
    final confirmed = await AppDialog.confirm(
      context,
      title: l10n.localLibraryDeleteTitle,
      message: l10n.localLibraryDeleteBody,
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final gate = _freshGateForListed();
    if (gate == null) {
      await _reload();
      return;
    }
    final removed = await _store.removeBook(entry.id, gate);
    if (!mounted) return;
    if (!removed) _snack(context.l10n.localLibraryDeleteFailed);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.localLibraryTitle),
        actions: [
          if (!_gateClosed)
            IconButton(
              tooltip: l10n.localLibraryImport,
              onPressed: _busy ? null : _import,
              icon: const Icon(Icons.file_upload_outlined),
            ),
        ],
      ),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final l10n = context.l10n;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_gateClosed) {
      return _CenteredMessage(
        icon: Icons.lock_outline,
        message: l10n.localLibraryGateClosed,
      );
    }
    if (_entries.isEmpty) {
      return _CenteredMessage(
        icon: Icons.library_books_outlined,
        message: l10n.localLibraryEmpty,
        actionLabel: l10n.localLibraryImport,
        onAction: _busy ? null : _import,
      );
    }
    return ListView.separated(
      itemCount: _entries.length,
      separatorBuilder: (context, index) => const Divider(
        height: 1,
        indent: 72,
        color: AppColors.hairline,
      ),
      itemBuilder: (context, index) {
        final entry = _entries[index];
        return ListTile(
          leading: Icon(_iconFor(entry.kind)),
          title: Text(
            entry.displayName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${entry.kind.extension.toUpperCase()} · '
            '${_fmtSize(entry.fileBytes)}',
          ),
          trailing: IconButton(
            tooltip: l10n.delete,
            onPressed: _busy ? null : () => _delete(entry),
            icon: const Icon(Icons.delete_outline),
          ),
          onTap: _busy ? null : () => _open(entry),
        );
      },
    );
  }

  IconData _iconFor(LocalBookKind kind) => switch (kind) {
    LocalBookKind.cbz => Icons.collections_bookmark_outlined,
    LocalBookKind.epub => Icons.menu_book_outlined,
    LocalBookKind.pdf => Icons.picture_as_pdf_outlined,
  };

  String _fmtSize(int bytes) {
    if (bytes >= 1 << 30) {
      return '${(bytes / (1 << 30)).toStringAsFixed(1)} GB';
    }
    if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).toStringAsFixed(0)} MB';
    if (bytes >= 1 << 10) return '${(bytes / (1 << 10)).toStringAsFixed(0)} KB';
    return '$bytes B';
  }
}

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: AppColors.textSecondary),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center),
            if (actionLabel != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
