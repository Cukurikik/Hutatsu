/// Wiring produksi katalog paket Hutatsu Cloudflare:
/// transport `package:http` existing aplikasi disuntikkan ke
/// jalur terverifikasi pin Ed25519.
///
/// Worker index menolak request tanpa User-Agent (403,
/// terbukti probe), jadi UA Hutatsu dinyatakan eksplisit.
/// Host dibatasi sebelum fetch oleh
/// `fetchVerifiedCloudflareExtCatalog`; file ini tidak
/// membuka URL lain dan tidak memasang paket apa pun.
library;

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../../core/provider/cloudflare_ext_index_signature.dart';
import 'cloudflare_ext_catalog_screen.dart';

const String _userAgent = 'Hutatsu/2.3.7';
const Duration _timeout = Duration(seconds: 30);

Future<List<int>> _fetchBytes(Uri url) async {
  final response = await http
      .get(url, headers: const {'User-Agent': _userAgent})
      .timeout(_timeout);
  if (response.statusCode != 200) {
    throw StateError('GET $url -> ${response.statusCode}');
  }
  return response.bodyBytes;
}

/// Ambil katalog terverifikasi lewat transport produksi.
Future<CloudflareExtVerifiedCatalog> loadCloudflareExtCatalog() {
  return fetchVerifiedCloudflareExtCatalog(fetcher: _fetchBytes);
}

/// Layar katalog siap dibuka dari hub penyedia, fresh-install
/// tanpa input pengguna.
Widget cloudflareExtCatalogScreen() {
  return CloudflareExtCatalogScreen(loader: loadCloudflareExtCatalog);
}
