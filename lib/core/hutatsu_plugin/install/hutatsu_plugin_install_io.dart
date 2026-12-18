/// Implementasi nyata seam pemasangan plugin: record di
/// Hive (pola storage repo lewat [openBoxSafely]), byte
/// artefak di file app-support, fetch lewat transport
/// index repo ([dioIndexFetcher] public-https-only: cap
/// byte selama membaca, redirect diikuti manual dan
/// setiap hop wajib https publik, status diperiksa).
///
/// Caveat jujur: resolusi DNS tidak di-pin (nama publik
/// yang me-resolve ke alamat privat di luar cek literal
/// ini, sama seperti batas public-https repo lain), dan
/// artefak/entry yang diambil tidak pernah dijalankan.
library;

import 'dart:io';

import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';

import '../../cache/index_cache.dart';
import '../../hive/safe_box.dart';
import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_url.dart';
import 'hutatsu_plugin_install.dart';

/// Record terpasang di Hive box sendiri, satu dokumen
/// JSON di bawah satu kunci.
class HutatsuPluginHiveInstallStore
    implements HutatsuPluginInstallStore {
  static const String boxName = 'hutatsu_plugins';
  static const String _key = 'installed_v1';

  Future<Box<dynamic>> _box() async => Hive.isBoxOpen(boxName)
      ? Hive.box<dynamic>(boxName)
      : openBoxSafely<dynamic>(boxName);

  @override
  Future<String?> read() async {
    final box = await _box();
    final value = box.get(_key);
    if (value == null) return null;
    if (value is! String) {
      // Tipe rusak = dokumen korup; manager menghitungnya
      // sebagai record dibuang, bukan kosong diam-diam.
      throw StateError('dokumen plugin tersimpan rusak');
    }
    return value;
  }

  @override
  Future<void> write(String document) async {
    final box = await _box();
    await box.put(_key, document);
  }
}

/// Byte artefak per plugin di app-support. Nama file dari
/// hash id (id manifest tidak pernah jadi path mentah),
/// tulis atomik lewat file sementara + rename.
class HutatsuPluginFileArtifactStore
    implements HutatsuPluginArtifactStore {
  HutatsuPluginFileArtifactStore({Future<Directory> Function()? root})
      : _root = root ?? _defaultRoot;

  final Future<Directory> Function() _root;

  static Future<Directory> _defaultRoot() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}/hutatsu_plugins');
  }

  Future<File> _file(String pluginId) async {
    final root = await _root();
    final name = hutatsuPluginSha256Hex(pluginId.codeUnits);
    return File('${root.path}/$name.artifact');
  }

  @override
  Future<void> write(String pluginId, List<int> bytes) async {
    final file = await _file(pluginId);
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path);
  }

  @override
  Future<List<int>?> read(String pluginId) async {
    final file = await _file(pluginId);
    if (!await file.exists()) return null;
    final length = await file.length();
    if (length > hutatsuPluginInstallArtifactMaxBytes) {
      // File membengkak di luar cap install: jangan baca
      // ke memori; aktivasi fail-closed lewat hash gate
      // tidak tercapai, jadi nyatakan tidak tersedia.
      return null;
    }
    return file.readAsBytes();
  }

  @override
  Future<void> delete(String pluginId) async {
    final file = await _file(pluginId);
    if (await file.exists()) await file.delete();
    final temp = File('${file.path}.tmp');
    if (await temp.exists()) await temp.delete();
  }

  @override
  String keyFor(String pluginId) =>
      hutatsuPluginSha256Hex(pluginId.codeUnits);

  static final RegExp _keyPattern = RegExp(r'^[0-9a-f]{64}$');

  @override
  Future<List<String>> listKeys() async {
    final root = await _root();
    if (!await root.exists()) return const [];
    final keys = <String>[];
    await for (final entity in root.list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (!name.endsWith('.artifact')) continue;
      final key = name.substring(0, name.length - '.artifact'.length);
      // Hanya file berbentuk kunci kita sendiri yang
      // boleh masuk daftar sapuan; file asing di folder
      // yang sama tidak pernah disentuh.
      if (_keyPattern.hasMatch(key)) keys.add(key);
    }
    return keys;
  }

  @override
  Future<void> deleteKey(String key) async {
    if (!_keyPattern.hasMatch(key)) return;
    final root = await _root();
    final file = File('${root.path}/$key.artifact');
    if (await file.exists()) await file.delete();
    final temp = File('${file.path}.tmp');
    if (await temp.exists()) await temp.delete();
  }
}

/// Fetcher nyata seam pemasangan. URL wajib lolos
/// klasifikasi fondasi (https kanonik bersih, host
/// publik, bukan blacklist) sebelum request apa pun;
/// transport repo menegakkan https publik + cap byte +
/// validasi redirect per hop selama transfer.
class HutatsuPluginDioFetcher implements HutatsuPluginFetcher {
  HutatsuPluginDioFetcher({IndexFetcher Function(int maxBytes)? transport})
      : _transport = transport ?? _defaultTransport;

  final IndexFetcher Function(int maxBytes) _transport;

  static IndexFetcher _defaultTransport(int maxBytes) => dioIndexFetcher(
        maxBytes: maxBytes,
        timeout: const Duration(seconds: 30),
        publicHttpsOnly: true,
        maxRedirects: 3,
      );

  @override
  Future<List<int>> fetch(String url, {required int maxBytes}) async {
    final canonical = hutatsuPluginCanonicalHttpsUrl(
      url,
      role: HutatsuPluginUrlRole.entryOrArtifact,
    );
    if (canonical == null ||
        canonical != url ||
        hutatsuPluginClassifyUrl(
              url,
              role: HutatsuPluginUrlRole.entryOrArtifact,
            ) !=
            HutatsuPluginUrlClass.ok) {
      throw const HutatsuPluginFetchException(
        HutatsuPluginFetchFailure.invalidUrl,
      );
    }
    final IndexFetchResponse response;
    try {
      response = await _transport(maxBytes)(Uri.parse(url), const {});
    } on IndexCacheException catch (error) {
      final tooLarge = error.message.contains('too large');
      throw HutatsuPluginFetchException(
        tooLarge
            ? HutatsuPluginFetchFailure.tooLarge
            : HutatsuPluginFetchFailure.network,
        status: error.status,
      );
    }
    if (response.status != 200) {
      throw HutatsuPluginFetchException(
        HutatsuPluginFetchFailure.httpStatus,
        status: response.status,
      );
    }
    // Redirect tidak boleh mendarat di host blacklist
    // walau transport menegakkan https publik per hop.
    // Query pada URL akhir redirect (CDN bertanda tangan)
    // sah: isi tetap terpin hash manifest/index ketat.
    final finalHost = response.finalUrl?.host;
    if (finalHost != null &&
        hutatsuPluginIsBlacklistedHost(finalHost)) {
      throw const HutatsuPluginFetchException(
        HutatsuPluginFetchFailure.invalidUrl,
      );
    }
    if (response.bytes.length > maxBytes) {
      throw const HutatsuPluginFetchException(
        HutatsuPluginFetchFailure.tooLarge,
      );
    }
    return response.bytes;
  }
}
