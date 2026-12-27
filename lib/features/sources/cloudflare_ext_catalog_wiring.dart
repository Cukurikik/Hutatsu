/// Wiring produksi katalog paket Hutatsu Cloudflare:
/// transport `package:http` existing aplikasi disuntikkan ke
/// jalur terverifikasi pin Ed25519, dan pemasang plugin
/// CloudStream `.cs3` disuntikkan ke layar katalog.
///
/// Worker index menolak request tanpa User-Agent (403,
/// terbukti probe), jadi UA Hutatsu dinyatakan eksplisit.
/// Host dibatasi sebelum fetch oleh
/// `fetchVerifiedCloudflareExtCatalog`; file ini tidak
/// membuka URL lain.
///
/// Pasang cs3 memakai jalur existing persis
/// (`CloudStreamManager.installPlugin`): unduh dari URL R2
/// katalog, sha256 index terverifikasi tanda tangan menjadi
/// integrityHash gerbang DEX, konfirmasi kepercayaan dari
/// layar, repoUrl = URL index katalog supaya file cache
/// ter-tag katalog ini. Tidak ada jalur pasang baru dan
/// tidak ada auto-install.
library;

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../../core/dexgate/dex_trust.dart';
import '../../core/locator/service_locator.dart' show sl;
import '../../core/provider/cloudflare_ext_index.dart';
import '../../core/provider/cloudflare_ext_index_signature.dart';
import '../../core/provider/cloudstream_manager.dart';
import '../../core/provider/cloudstream_models.dart';
import '../../core/types/id_url_types.dart';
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

/// Pasang satu plugin CloudStream dari katalog lewat manager
/// existing; hanya dipanggil layar untuk paket
/// `installableFromCatalog` sesudah peringatan komunitas.
Future<void> installCloudflareExtPackage(
  CloudflareExtPackage pkg,
  DexTrustConfirm confirm,
) {
  return sl<CloudStreamManager>().installPlugin(
    CsPluginMeta(
      internalName: pkg.csInternalName,
      name: pkg.displayName,
      url: WebUrl(pkg.url.toString()),
      version: pkg.csVersion,
      integrityHash: IntegrityField.valid(pkg.sha256),
    ),
    repoUrl: RepoUrl(cloudflareExtIndexUrl.toString()),
    confirm: confirm,
  );
}

/// Layar katalog siap dibuka dari hub penyedia, fresh-install
/// tanpa input pengguna.
Widget cloudflareExtCatalogScreen() {
  return CloudflareExtCatalogScreen(
    loader: loadCloudflareExtCatalog,
    installer: installCloudflareExtPackage,
  );
}
