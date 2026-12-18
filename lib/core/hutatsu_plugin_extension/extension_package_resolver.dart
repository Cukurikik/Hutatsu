/// Seam klien R2.1: alamat publik index/paket Ekstensi Terkelola.
///
/// Hanya URL publik + validasi key cermin Worker. Nol kredensial,
/// nol API key/account ID Cloudflare, nol network di modul ini.
library;

enum HutatsuExtPackageChannel { official, community }

class HutatsuExtPackageResolver {
  HutatsuExtPackageResolver(String baseUrl) : _base = _validateBase(baseUrl);

  final Uri _base;

  static final RegExp _site = RegExp(r'^[a-z0-9][a-z0-9-]{0,63}$');
  static final RegExp _version =
      RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+(?:[-+][0-9A-Za-z.-]+)?$');
  static final RegExp _file = RegExp(r'^[a-z0-9][a-z0-9._-]*\.apk$');

  static Uri _validateBase(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw ArgumentError.value(raw, 'baseUrl', 'harus origin https publik');
    }
    return uri.replace(path: '');
  }

  Uri indexUrl(HutatsuExtPackageChannel channel) => _base.replace(
        pathSegments: ['ext-index', channel.name, 'index.json'],
      );

  /// URL paket APK apa adanya. Resmi terkelola otomatis; komunitas
  /// hanya dibangun sesudah user memilih sendiri unduh/pasang.
  Uri packageUrl({
    required HutatsuExtPackageChannel channel,
    required String siteId,
    required String version,
    required String fileName,
  }) {
    if (!_site.hasMatch(siteId) ||
        !_version.hasMatch(version) ||
        !_file.hasMatch(fileName) ||
        fileName.contains('..')) {
      throw ArgumentError('site/version/file di luar allowlist paket');
    }
    return _base.replace(pathSegments: [
      'ext-packages',
      channel.name,
      siteId,
      version,
      fileName,
    ]);
  }
}
