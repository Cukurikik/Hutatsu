import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/hutatsu_ext/hutatsu_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';

/// Navigasi main-frame yang boleh di player embed film.
///
/// Server film bawaan (MuviPro: lk21/klikxxi) tidak memberi stream
/// langsung — yang terbukti nyata 21 Des 2026 dari lime adalah
/// halaman embed per server (streamasia/hexload/luplaylu/hgcloud
/// menjawab 200 halaman player, voe.sx 403). Memaksa URL embed ke
/// player internal (mpv) hanya akan gagal parse HTML, jadi embed
/// diputar apa adanya di WebView ini dan labelnya jujur: nama
/// server + host embed, bukan diklaim stream internal.
///
/// Hanya http(s) yang boleh; skema lain (intent:, market:, file:,
/// javascript:) dan host blacklist ditolak supaya halaman embed
/// tidak bisa melempar pengguna keluar aplikasi.
bool filmEmbedNavigationAllowed(String url) {
  if (url == 'about:blank') return true;
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  if (uri.scheme != 'https' && uri.scheme != 'http') return false;
  if (uri.host.isEmpty) return false;
  return !isHutatsuExtBlacklistedHost(uri.host);
}

/// Player WebView jujur untuk satu server embed film bawaan.
class FilmEmbedPlayerScreen extends StatefulWidget {
  const FilmEmbedPlayerScreen({
    super.key,
    required this.title,
    required this.source,
    this.referer,
    this.bodyBuilder,
  });

  final String title;
  final HutatsuExtSource source;

  /// Halaman detail asal embed; sebagian host embed menolak tanpa
  /// Referer situs sumber.
  final Uri? referer;

  /// Seam test: menggantikan platform WebView (tidak ada di
  /// flutter test). Produksi selalu null.
  final WidgetBuilder? bodyBuilder;

  @override
  State<FilmEmbedPlayerScreen> createState() => _FilmEmbedPlayerScreenState();
}

class _FilmEmbedPlayerScreenState extends State<FilmEmbedPlayerScreen> {
  WebViewController? _controller;
  int _progress = 0;
  String? _error;
  final ValueNotifier<int> _revision = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    if (widget.bodyBuilder != null) return;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setUserAgent(HutatsuExtClient.userAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) _update(() => _progress = p);
          },
          onPageStarted: (_) {
            if (mounted) {
              _update(() {
                _error = null;
                _progress = 0;
              });
            }
          },
          onPageFinished: (_) {
            if (mounted) _update(() => _progress = 100);
          },
          onWebResourceError: (e) {
            // Hanya error main-frame yang menggagalkan layar;
            // subresource iklan/tracker yang gagal itu biasa di
            // halaman embed dan tidak boleh menutup player.
            if (e.isForMainFrame != true || !mounted) return;
            _update(() {
              _error =
                  'Server ${widget.source.label} (${widget.source.url.host}) '
                  'gagal dimuat: ${e.description}. '
                  'Coba server lain di daftar sebelumnya.';
            });
          },
          onNavigationRequest: (request) =>
              filmEmbedNavigationAllowed(request.url)
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ),
      )
      ..loadRequest(
        widget.source.url,
        headers: <String, String>{
          if (widget.referer != null) 'Referer': widget.referer.toString(),
        },
      );
  }

  @override
  void dispose() {
    // Hentikan halaman embed supaya audio/timer-nya tidak hidup
    // sesudah layar ditutup. Best-effort seperti TurnstileWidget.
    _controller
        ?.loadRequest(Uri.parse('about:blank'))
        .catchError((Object _) {});
    _revision.dispose();
    super.dispose();
  }

  /// Mutasi state layar lewat ValueNotifier: jalankan perubahan
  /// field biasa, lalu naikkan revisi supaya ValueListenableBuilder
  /// di build menggambar ulang. Guard mounted sama seperti
  /// sebelumnya — callback async yang tiba sesudah dispose tidak
  /// menyentuh notifier yang sudah dibuang.
  void _update(void Function() fn) {
    if (!mounted) return;
    fn();
    _revision.value++;
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: _revision,
    builder: (context, _, _) => _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    final error = _error;
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.title,
              style: AppText.barTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              '${widget.source.label} · ${widget.source.url.host} · embed',
              style: AppText.caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Muat ulang server',
            onPressed: controller?.reload,
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child:
                widget.bodyBuilder?.call(context) ??
                (controller == null
                    ? const SizedBox.shrink()
                    : WebViewWidget(controller: controller)),
          ),
          if (_progress < 100 && error == null)
            LinearProgressIndicator(value: _progress / 100),
          if (error != null)
            Positioned.fill(
              child: ColoredBox(
                color: AppColors.bg,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          error,
                          style: AppText.body,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () {
                            _update(() => _error = null);
                            _controller?.reload();
                          },
                          child: const Text('Coba lagi'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Pilih server lain'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
