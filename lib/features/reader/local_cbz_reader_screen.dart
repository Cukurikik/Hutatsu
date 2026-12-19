/// Pembaca CBZ perpustakaan lokal.
///
/// Seam reader yang sudah ada adalah provider gambar `CbzImage`
/// (indeks entri arsip), bukan layar `MangaReaderScreen` — layar itu
/// memuat halaman lewat `SourceRepository` yang terikat catatan
/// unduhan sumber, jadi buku lokal tidak bisa dipaksakan masuk tanpa
/// catatan unduhan palsu. Layar ini memakai provider yang sama persis
/// dengan halaman unduhan, tanpa jaringan, tanpa progres/tracker:
/// buku lokal tidak punya identitas sumber yang boleh ditulis ke
/// riwayat atau tracker mana pun.
///
/// Gate dicek sebelum tampil dan setiap gate berubah: profil Anak,
/// incognito, identitas belum termuat, atau identitas berganti
/// mengosongkan layar (judul dan halaman hilang) — fail-closed.
library;

import 'dart:io';

import 'package:archive/archive.dart';
import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/collections/stable_sort.dart';
import '../../core/download/cbz_image.dart';
import '../../core/local_library/local_library_store.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/l10n.dart';
import 'local_library_import.dart';

/// Ekstensi gambar yang diakui validator CBZ; entri metadata
/// (ComicInfo.xml dsb.) bukan halaman.
const Set<String> _imageExtensions = {
  'jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'avif', 'jxl', 'tif',
  'tiff',
};

/// Indeks entri gambar di dalam CBZ [path], dalam urutan baca.
///
/// `CbzImage` mengindeks SEMUA berkas arsip terurut nama, jadi indeks
/// halaman harus menunjuk posisi entri gambar di urutan yang sama —
/// bukan nomor halaman ke-n. CBZ dengan `ComicInfo.xml` di depan
/// tidak boleh menggeser halaman pertama jadi XML. Kosong bila arsip
/// tidak terbaca atau tidak punya gambar (fail-closed).
Future<List<int>> localCbzImagePageIndices(String path) async {
  if (!await File(path).exists()) return const [];
  final stream = InputFileStream(path);
  try {
    final files = stableSorted(
      ZipDecoder()
          .decodeStream(stream)
          .files
          .where((f) => f.isFile)
          .toList(),
      (a, b) => a.name.compareTo(b.name),
    );
    return [
      for (var i = 0; i < files.length; i++)
        if (_imageExtensions.contains(_extensionOf(files[i].name))) i,
    ];
  } catch (_) {
    return const [];
  } finally {
    await stream.close();
  }
}

String _extensionOf(String name) {
  final base = name.split('/').last;
  final dot = base.lastIndexOf('.');
  if (dot <= 0 || dot == base.length - 1) return '';
  return base.substring(dot + 1).toLowerCase();
}

/// Layar baca CBZ lokal: halaman per halaman, tanpa persist apa pun.
class LocalCbzReaderScreen extends StatefulWidget {
  const LocalCbzReaderScreen({
    super.key,
    required this.title,
    required this.archivePath,
    required this.pageIndices,
    required this.gateProvider,
    required this.expectedGate,
    this.gateListenable,
  });

  final String title;
  final String archivePath;

  /// Indeks entri gambar dari [localCbzImagePageIndices].
  final List<int> pageIndices;

  /// Gate segar; dibaca ulang saat layar dibuka dan tiap berubah.
  final LocalLibraryGateProvider gateProvider;

  /// Identitas yang membuka buku ini; identitas lain tidak boleh
  /// mewarisi layar yang sudah terbuka.
  final LocalLibraryGate expectedGate;

  /// Berubah saat profil/incognito berubah (produksi), supaya layar
  /// mengosongkan diri tanpa menunggu interaksi berikutnya.
  final Listenable? gateListenable;

  @override
  State<LocalCbzReaderScreen> createState() => _LocalCbzReaderScreenState();
}

class _LocalCbzReaderScreenState extends State<LocalCbzReaderScreen> {
  final PageController _controller = PageController();
  int _page = 0;

  bool get _gateOpen {
    final gate = widget.gateProvider();
    return gate.canImport && gate.sameIdentity(widget.expectedGate);
  }

  @override
  void initState() {
    super.initState();
    widget.gateListenable?.addListener(_onGateChanged);
  }

  @override
  void dispose() {
    widget.gateListenable?.removeListener(_onGateChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onGateChanged() {
    if (mounted) setState(() {});
  }

  void _turn(int delta) {
    final next = (_page + delta).clamp(0, widget.pageIndices.length - 1);
    if (next == _page) return;
    _controller.animateToPage(
      next,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowRight ||
        event.logicalKey == LogicalKeyboardKey.pageDown) {
      _turn(1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
        event.logicalKey == LogicalKeyboardKey.pageUp) {
      _turn(-1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (!_gateOpen || widget.pageIndices.isEmpty) {
      // Fail-closed: judul buku tidak ikut tampil saat gate tertutup.
      return Scaffold(
        appBar: AppBar(title: Text(l10n.localLibraryTitle)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              l10n.localLibraryGateClosed,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: AppColors.textPrimary,
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: PageView.builder(
          controller: _controller,
          itemCount: widget.pageIndices.length,
          onPageChanged: (page) => setState(() => _page = page),
          itemBuilder: (context, index) => InteractiveViewer(
            minScale: 1,
            maxScale: 4,
            child: Image(
              image: CbzImage(widget.archivePath, widget.pageIndices[index]),
              fit: BoxFit.contain,
              errorBuilder: (context, error, stack) => const Center(
                child: Icon(
                  Icons.broken_image_outlined,
                  color: AppColors.textSecondary,
                  size: 48,
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            l10n.chapterPagesProgress(_page + 1, widget.pageIndices.length),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
      ),
    );
  }
}
