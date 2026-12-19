/// Seam transport + cache paket Ekstensi Terkelola:
/// implementasi produksi untuk typedef transport/
/// cache pipeline envelope
/// (`managed_extensions_package_envelope.dart`) dan
/// perakit satu pintu pipeline -> loader
/// (`managed_extensions_pipeline_loader.dart`).
///
/// Ronde sebelumnya membuktikan verifier Ed25519 +
/// pin, pipeline hash/cap/anti-rollback, dan seam
/// pipeline -> loader, tetapi transport byte paket
/// dan cache paket device-local masih kewajiban
/// pemanggil merge. File ini menutup kewajiban itu
/// tanpa menyentuh registrasi fetcher boot, DI
/// penulis store install, atau hub UI:
///
/// - transport hanya GET HTTPS ke URL manifest apa
///   adanya: tanpa Authorization/Cookie, redirect
///   mati (3xx = gagal tertutup, bukan diikuti ke
///   host lain), cap aliran terpisah artefak
///   [hutatsuPluginArtifactMaxBytes] / entry
///   [hutatsuPluginEntryMaxBytes], deadline total
///   anti slow-drip, dan status selain 200 ditolak.
///   URL ber-userinfo/fragment atau query bernama
///   kredensial ditolak sebelum jaringan disentuh.
/// - cache paket device-local di direktori cache
///   aplikasi, terpisah per scope profil: nama
///   direktori/file adalah SHA-256 scope/pluginId
///   (nol id profil mentah, nol traversal dari
///   pluginId). Tulis atomik tmp+rename, hanya byte
///   dalam cap; baca memeriksa cap dari panjang
///   file sebelum byte dimuat dan pipeline tetap
///   memverifikasi hash ulang tiap baca.
/// - gerbang Kids/incognito/identitas belum termuat
///   fail-closed di seam ini juga (pertahanan
///   berlapis di atas pipeline): gerbang tertutup
///   atau scope profil tidak diketahui = nol fetch,
///   nol baca/tulis cache. Gerbang/scope/generasi
///   purge diperiksa sebelum, selama (tiap chunk/
///   sesudah tiap await), dan sesudah operasi;
///   pindah profil di tengah jalan membuang hasil.
/// - purge profil TIDAK digerbang (harus tetap jalan
///   saat pindah ke profil Kids/incognito): ia
///   menaikkan generasi scope sehingga fetch/tulis
///   yang masih berjalan untuk scope lama dibuang,
///   menghapus direktori cache scope itu, dan
///   membersihkan cache index device-local bersama.
///   Cache profil lama tidak pernah terbaca profil
///   lain karena direktori scope-nya berbeda dan
///   scope aktif wajib sama persis saat baca.
/// - komunitas tidak pernah otomatis dan kode
///   arbitrer tidak dijalankan di sini: seam hanya
///   menyajikan byte ke pipeline terverifikasi;
///   persetujuan manual/karantina tetap di pipeline
///   + seam loader. Pin produksi tetap kosong
///   fail-closed sampai owner/pipeline publish
///   envelope v2 pertama — tidak ada kunci karangan,
///   nol API key/account ID/kunci privat di aplikasi,
///   index v2 tidak diklaim live (index live v1
///   wajib republish sebelum 2027-01-17 07:17 UTC).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/di/injector.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import '../../core/profiles/viewer_profile.dart';
import 'managed_extensions_index_signature.dart';
import 'managed_extensions_package_envelope.dart';
import 'managed_extensions_pipeline_loader.dart';
import 'managed_extensions_production_fetcher.dart'
    show managedExtensionsIndexCacheKey;
import 'managed_extensions_tv_screen.dart';
import 'managed_extensions_tv_wiring.dart';

/// Pembaca scope cache profil aktif, mis.
/// `owner:dataProfileId`. Null/kosong = identitas
/// belum termuat: cache dan transport tertutup.
/// Nilai mentahnya tidak pernah jadi nama file/log;
/// hanya hash-nya yang dipakai seam ini.
typedef ManagedExtensionsProfileScopeReader =
    String? Function();

/// Scope profil produksi dari store nyata. Store
/// belum terdaftar atau profil belum termuat untuk
/// pengguna saat ini = null (fail-closed), bukan
/// scope tamu karangan.
String? managedExtensionsProductionProfileScope() {
  if (!sl.isRegistered<ViewerProfileStore>()) return null;
  final store = sl<ViewerProfileStore>();
  if (!store.isLoadedForCurrentUser) return null;
  return store.torrentIdentity;
}

/// Bersihkan cache index device-local bersama
/// (kunci milik fetcher produksi index). Dipakai
/// purge profil: katalog index profil lama tidak
/// tertinggal untuk profil berikutnya; fetch
/// berikutnya wajib envelope bertanda tangan lagi.
Future<void> managedExtensionsPurgeIndexCache() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(managedExtensionsIndexCacheKey);
  if (prefs.getString(managedExtensionsIndexCacheKey) !=
      null) {
    throw StateError('cache index gagal dihapus');
  }
}

const Set<String> _credentialQueryKeys = {
  'token',
  'access_token',
  'api_key',
  'apikey',
  'key',
  'secret',
  'password',
  'auth',
  'authorization',
  'signature',
  'sig',
  'credential',
  'credentials',
};

String _hashName(String value) =>
    sha256.convert(utf8.encode(value)).toString();

/// Seam transport + cache paket, sekaligus perakit
/// pipeline/loader dengan gerbang, scope, dan pin
/// yang sama persis di semua lapis. Pemanggil merge
/// cukup membuat satu instance produksi dan memakai
/// [createLoader]; tidak ada seam kedua yang hidup.
class ManagedExtensionsTransportCacheSeam {
  ManagedExtensionsTransportCacheSeam({
    http.Client Function()? clientFactory,
    Duration timeout = const Duration(seconds: 30),
    ManagedExtensionsTvGate Function()? gateReader,
    ManagedExtensionsProfileScopeReader? profileScopeReader,
    Future<Directory> Function()? cacheRootProvider,
    Future<void> Function()? purgeIndexCache,
    List<ManagedExtensionsIndexPin> pins =
        managedExtensionsIndexPinnedKeys,
  }) : _clientFactory = clientFactory ?? http.Client.new,
       _timeout = timeout,
       _gateReader = gateReader ?? managedExtensionsTvGate,
       _profileScopeReader =
           profileScopeReader ??
           managedExtensionsProductionProfileScope,
       _cacheRootProvider =
           cacheRootProvider ?? _productionCacheRoot,
       _purgeIndexCache =
           purgeIndexCache ?? managedExtensionsPurgeIndexCache,
       _pins = pins;

  final http.Client Function() _clientFactory;
  final Duration _timeout;
  final ManagedExtensionsTvGate Function() _gateReader;
  final ManagedExtensionsProfileScopeReader
  _profileScopeReader;
  final Future<Directory> Function() _cacheRootProvider;
  final Future<void> Function() _purgeIndexCache;
  final List<ManagedExtensionsIndexPin> _pins;

  /// Generasi purge per hash scope + generasi global
  /// purge-semua. Operasi yang mulai sebelum purge
  /// melihat generasinya basi dan membuang hasil,
  /// jadi cache scope lama tidak bisa hidup lagi
  /// dari fetch/tulis yang masih berjalan.
  final Map<String, int> _scopeGenerations = {};
  int _globalGeneration = 0;
  int _tmpCounter = 0;

  static Future<Directory> _productionCacheRoot() async {
    final cache = await getApplicationCacheDirectory();
    return Directory(
      '${cache.path}/managed_extensions_pkg_cache_v1',
    );
  }

  ManagedExtensionsTvGate? get _gate {
    try {
      return _gateReader();
    } catch (_) {
      return null;
    }
  }

  String? get _scope {
    try {
      final scope = _profileScopeReader();
      if (scope == null || scope.isEmpty) return null;
      return scope;
    } catch (_) {
      return null;
    }
  }

  (int, int) _generationOf(String scopeHash) => (
    _globalGeneration,
    _scopeGenerations[scopeHash] ?? 0,
  );

  /// True hanya bila gerbang terbuka, scope aktif
  /// masih [scope] persis, dan belum ada purge
  /// scope/global sejak [generation] diambil.
  bool _stillCurrent(String scope, (int, int) generation) {
    final gate = _gate;
    if (gate == null || !gate.isOpen) return false;
    if (_scope != scope) return false;
    return _generationOf(_hashName(scope)) == generation;
  }

  /// Transport artefak (cap 64 MiB) untuk pipeline.
  ManagedExtensionsPackageTransport get artifactTransport =>
      (uri) => _fetch(uri, hutatsuPluginArtifactMaxBytes);

  /// Transport entry (cap 1 MiB) untuk pipeline:
  /// entry tidak pernah dialirkan sampai cap artefak.
  ManagedExtensionsPackageTransport get entryTransport =>
      (uri) => _fetch(uri, hutatsuPluginEntryMaxBytes);

  /// Baca cache paket scope profil aktif. Gerbang
  /// tertutup/scope tak diketahui/pluginId kosong =
  /// null tanpa menyentuh disk.
  ManagedExtensionsPackageCacheRead get cacheRead =>
      _readCache;

  /// Tulis cache paket scope profil aktif. Byte di
  /// luar cap/kosong tidak ditulis; gerbang tertutup
  /// tidak menulis apa pun.
  ManagedExtensionsPackageCacheWrite get cacheWrite =>
      _writeCache;

  /// Pipeline envelope terakit seam ini: transport
  /// artefak + entry terpisah, cache scope profil,
  /// gerbang dan pin yang sama.
  ManagedExtensionsPackagePipeline createPipeline({
    DateTime Function()? now,
  }) {
    return ManagedExtensionsPackagePipeline(
      transport: artifactTransport,
      entryTransport: entryTransport,
      cacheRead: cacheRead,
      cacheWrite: cacheWrite,
      gateReader: _gateReader,
      profileScopeReader: _profileScopeReader,
      now: now,
      pins: _pins,
    );
  }

  /// Satu pintu pipeline -> loader terakit seam ini.
  ManagedExtensionsPipelineLoader createLoader({
    DateTime Function()? now,
  }) {
    return ManagedExtensionsPipelineLoader(
      pipeline: createPipeline(now: now),
      gateReader: _gateReader,
      pins: _pins,
    );
  }

  /// Purge cache satu scope profil: batalkan operasi
  /// berjalan scope itu, hapus direktorinya, dan
  /// bersihkan cache index bersama. Tidak digerbang
  /// Kids/incognito — purge wajib jalan justru saat
  /// profil berganti. Scope kosong = hanya index.
  Future<void> purgeProfileScope(String scope) async {
    Object? failure;
    if (scope.isNotEmpty) {
      final scopeHash = _hashName(scope);
      _scopeGenerations[scopeHash] =
          (_scopeGenerations[scopeHash] ?? 0) + 1;
      try {
        final root = await _cacheRootProvider();
        final dir = Directory('${root.path}/$scopeHash');
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      } catch (error) {
        failure = error;
      }
    }
    try {
      await _purgeIndexCache();
    } catch (error) {
      failure ??= error;
    }
    // Gagal purge tidak pernah diklaim bersih:
    // pemanggil wajib menahan baca fail-closed.
    if (failure != null) throw failure;
  }

  /// Purge scope profil aktif saat ini (sebelum
  /// pindah profil). Scope tak diketahui = hanya
  /// cache index bersama yang dibersihkan.
  Future<void> purgeCurrentProfile() async {
    final scope = _scope;
    if (scope == null) {
      await _purgeIndexCache();
      return;
    }
    await purgeProfileScope(scope);
  }

  /// Purge seluruh cache paket semua scope + index.
  /// Operasi berjalan semua scope dibatalkan lewat
  /// generasi global.
  Future<void> purgeAllProfiles() async {
    _globalGeneration++;
    Object? failure;
    try {
      final root = await _cacheRootProvider();
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    } catch (error) {
      failure = error;
    }
    try {
      await _purgeIndexCache();
    } catch (error) {
      failure ??= error;
    }
    if (failure != null) throw failure;
  }

  /// Purge semua scope KECUALI [keepScope] (cold-
  /// start dewasa: cache profil sesi sebelumnya
  /// dibersihkan, cache profil aktif sendiri
  /// tetap). Operasi berjalan semua scope
  /// dibatalkan lewat generasi global; index
  /// bersama tetap dibersihkan. Gagal = melempar.
  Future<void> purgeAllExcept(String keepScope) async {
    _globalGeneration++;
    Object? failure;
    try {
      final root = await _cacheRootProvider();
      if (await root.exists()) {
        final keepHash = _hashName(keepScope);
        await for (final entity in root.list()) {
          if (entity is Directory &&
              !entity.path.endsWith('/$keepHash')) {
            await entity.delete(recursive: true);
          }
        }
      }
    } catch (error) {
      failure = error;
    }
    try {
      await _purgeIndexCache();
    } catch (error) {
      failure ??= error;
    }
    if (failure != null) throw failure;
  }

  void _validateUri(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.fragment.isNotEmpty) {
      throw const FormatException('url paket ditolak');
    }
    for (final key in uri.queryParameters.keys) {
      if (_credentialQueryKeys.contains(key.toLowerCase())) {
        throw const FormatException('url paket ditolak');
      }
    }
  }

  Future<List<int>> _fetch(Uri uri, int maxBytes) async {
    _validateUri(uri);
    final gate = _gate;
    final scope = _scope;
    if (gate == null || !gate.isOpen || scope == null) {
      // Gerbang tertutup/identitas belum termuat:
      // nol fetch, client bahkan tidak dibuat.
      throw const FormatException('gerbang tertutup');
    }
    final generation = _generationOf(_hashName(scope));
    final client = _clientFactory();
    try {
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..maxRedirects = 0
        ..headers['accept'] =
            'application/octet-stream, application/json';
      final streamed = await client
          .send(request)
          .timeout(_timeout);
      if (!_stillCurrent(scope, generation)) {
        throw const FormatException('gerbang tertutup');
      }
      if (streamed.statusCode != 200) {
        // Termasuk 3xx: redirect tidak diikuti.
        throw const FormatException('status paket ditolak');
      }
      final declared = streamed.contentLength;
      if (declared != null && declared > maxBytes) {
        throw const FormatException('paket melebihi cap');
      }
      final bytes = <int>[];
      final deadline = DateTime.now().add(_timeout);
      await for (final chunk in streamed.stream.timeout(
        _timeout,
      )) {
        if (DateTime.now().isAfter(deadline) ||
            !_stillCurrent(scope, generation)) {
          throw const FormatException('fetch dibatalkan');
        }
        if (bytes.length + chunk.length > maxBytes) {
          throw const FormatException('paket melebihi cap');
        }
        bytes.addAll(chunk);
      }
      if (!_stillCurrent(scope, generation)) {
        throw const FormatException('gerbang tertutup');
      }
      return bytes;
    } finally {
      client.close();
    }
  }

  Future<Directory> _scopeDir(String scope) async {
    final root = await _cacheRootProvider();
    return Directory('${root.path}/${_hashName(scope)}');
  }

  Future<ManagedExtensionsPackageCacheEntry?> _readCache(
    String pluginId,
  ) async {
    final gate = _gate;
    final scope = _scope;
    if (gate == null ||
        !gate.isOpen ||
        scope == null ||
        pluginId.isEmpty) {
      return null;
    }
    final generation = _generationOf(_hashName(scope));
    try {
      final dir = await _scopeDir(scope);
      if (!_stillCurrent(scope, generation)) return null;
      final base = '${dir.path}/${_hashName(pluginId)}';
      final packageFile = File('$base.pkg');
      final entryFile = File('$base.entry');
      if (!await packageFile.exists() ||
          !await entryFile.exists()) {
        return null;
      }
      final packageLength = await packageFile.length();
      final entryLength = await entryFile.length();
      if (packageLength <= 0 ||
          packageLength > hutatsuPluginArtifactMaxBytes ||
          entryLength <= 0 ||
          entryLength > hutatsuPluginEntryMaxBytes) {
        // Cache rusak/melebihi cap: buang, jangan
        // sajikan, jangan muat byte-nya.
        await _deleteQuietly(packageFile);
        await _deleteQuietly(entryFile);
        return null;
      }
      final packageBytes = await packageFile.readAsBytes();
      final entryBytes = await entryFile.readAsBytes();
      if (!_stillCurrent(scope, generation) ||
          packageBytes.length != packageLength ||
          entryBytes.length != entryLength) {
        return null;
      }
      return ManagedExtensionsPackageCacheEntry(
        packageBytes: packageBytes,
        entryBytes: entryBytes,
      );
    } catch (_) {
      // Baca cache gagal = tidak ada cache; pipeline
      // lanjut kandidat jaringan terverifikasi.
      return null;
    }
  }

  Future<void> _writeCache(
    String pluginId,
    ManagedExtensionsPackageCacheEntry entry,
  ) async {
    final gate = _gate;
    final scope = _scope;
    if (gate == null ||
        !gate.isOpen ||
        scope == null ||
        pluginId.isEmpty ||
        entry.packageBytes.isEmpty ||
        entry.packageBytes.length >
            hutatsuPluginArtifactMaxBytes ||
        entry.entryBytes.isEmpty ||
        entry.entryBytes.length > hutatsuPluginEntryMaxBytes) {
      return;
    }
    final generation = _generationOf(_hashName(scope));
    final Directory dir;
    try {
      dir = await _scopeDir(scope);
    } catch (_) {
      // Root cache tidak tersedia = tidak menulis;
      // paket jaringan terverifikasi tetap sah.
      return;
    }
    if (!_stillCurrent(scope, generation)) return;
    try {
      await dir.create(recursive: true);
    } catch (_) {
      return;
    }
    if (!_stillCurrent(scope, generation)) return;
    final base = '${dir.path}/${_hashName(pluginId)}';
    final packageOk = await _writeAtomically(
      File('$base.pkg'),
      entry.packageBytes,
      scope,
      generation,
    );
    if (!packageOk) return;
    final entryOk = await _writeAtomically(
      File('$base.entry'),
      entry.entryBytes,
      scope,
      generation,
    );
    if (!entryOk) {
      // Pasangan tidak utuh tidak boleh tertinggal
      // sebagai cache yang tampak lengkap.
      await _deleteQuietly(File('$base.pkg'));
    }
  }

  Future<bool> _writeAtomically(
    File target,
    List<int> bytes,
    String scope,
    (int, int) generation,
  ) async {
    final tmp = File(
      '${target.path}.tmp-$pid-${_tmpCounter++}',
    );
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      if (!_stillCurrent(scope, generation)) {
        await _deleteQuietly(tmp);
        return false;
      }
      await tmp.rename(target.path);
      if (!_stillCurrent(scope, generation)) {
        // Purge/pindah profil menyusul rename: byte
        // scope lama tidak boleh hidup lagi.
        await _deleteQuietly(target);
        return false;
      }
      return true;
    } catch (_) {
      await _deleteQuietly(tmp);
      return false;
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best-effort: hash pipeline tetap menolak byte
      // yang tidak cocok manifest index saat ini.
    }
  }
}
