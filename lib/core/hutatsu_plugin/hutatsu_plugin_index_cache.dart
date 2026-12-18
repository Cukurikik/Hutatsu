/// Cache device-local index Ekstensi Terkelola: salinan
/// terakhir bagus (last-known-good) untuk seam fetch
/// index produksi.
///
/// Letak: direktori cache aplikasi
/// (`getApplicationCacheDirectory`) + subdirektori tetap
/// [hutatsuPluginIndexCacheSubdir] + nama file tetap.
/// Direktori cache berada di luar backup aplikasi
/// (Android cacheDir tidak ikut Auto Backup/transfer
/// perangkat; iOS/tvOS Library/Caches tidak ikut backup),
/// jadi index tidak pernah berpindah perangkat lewat
/// backup. Harga jujurnya: OS boleh membersihkan cache
/// saat penyimpanan tertekan; rantai fetch lalu jatuh ke
/// jaringan/index bawaan seperti biasa.
///
/// Format envelope biner versi 1:
/// `HTIDX1\n` + header JSON satu baris + `\n` + byte
/// index persis. Header hanya memuat versi format, ETag
/// (bila bentuknya sah), `generatedAt` index, panjang
/// byte, dan SHA-256 byte index. Nol kredensial/token/
/// query/judul pengguna: satu-satunya isi adalah index
/// publik yang sama untuk semua profil, dan parser index
/// ketat menolak field kredensial sebelum tulis.
///
/// Ketahanan:
/// - Tulis atomik: byte ditulis ke file temp unik di
///   direktori yang sama (flush), lalu rename menimpa
///   file cache; pembaca tidak pernah melihat file
///   setengah tertulis. Gagal di tengah jalan hanya
///   menyisakan temp, cache bagus lama utuh.
/// - Cap ukuran sebelum/saat tulis-baca: index di atas
///   cap parser (1 MiB) ditolak sebelum menyentuh disk;
///   file cache di atas cap envelope ditolak dari ukuran
///   stat sebelum body dibaca.
/// - Integritas: panjang + SHA-256 + `generatedAt`
///   header wajib cocok dengan body; korup/terpotong/
///   metadata tak cocok ditolak (throw) tanpa menimpa
///   atau menghapus file, dan fetcher memperlakukannya
///   sebagai cache tidak sah jujur.
/// - Anti-rollback lapis dua: tulis menolak index lebih
///   tua dari (atau segenerasi tetapi beda isi dengan)
///   cache yang ada, dan [floor] menyerahkan
///   `generatedAt`+hash cache ke fetcher sebagai garis
///   bawah walau index cache sudah basi untuk disajikan
///   (mis. jam perangkat mundur membuat cache tampak
///   dari masa depan). Hash adalah integritas terhadap
///   korup/terpotong, bukan tanda tangan: autentisitas
///   index tetap urusan origin HTTPS ter-pin + parser
///   ketat + seam verifier Ed25519 saat merge.
/// - Symlink pada direktori/file cache ditolak; nama
///   path tetap, nol masukan pengguna di path.
/// - Gate Kids/incognito/identitas tidak dilemahkan:
///   fetcher memeriksa gate sebelum membaca cache sama
///   sekali dan `visiblePlugins` menyaring per konteks
///   segar. [purge] disediakan agar hub bisa menghapus
///   cache saat pindah ke profil Kids/incognito bila
///   kebijakan hub menuntutnya; cache sendiri tidak
///   memuat data per-profil.
///
/// Nol unduh/eksekusi ekstensi atau konten nyata: modul
/// ini hanya menyimpan byte index yang sudah lolos
/// parser. Resmi terkelola otomatis vs komunitas manual
/// tidak berubah; tidak ada yang dipasang dari sini.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'hutatsu_plugin_artifact.dart';
import 'hutatsu_plugin_index.dart';
import 'hutatsu_plugin_index_fetch.dart';
import 'hutatsu_plugin_index_http_transport.dart';
import 'hutatsu_plugin_strict_json.dart';

/// Subdirektori tetap di bawah direktori cache aplikasi.
const String hutatsuPluginIndexCacheSubdir = 'hutatsu_plugin_index';

/// Nama file cache tetap.
const String hutatsuPluginIndexCacheFileName = 'index-cache-v1.bin';

const String _magic = 'HTIDX1\n';
const int _formatVersion = 1;
const int _maxHeaderBytes = 4096;
const int _maxEtagChars = 256;

/// Cap total file envelope: cap index parser + header.
const int hutatsuPluginIndexCacheMaxFileBytes =
    hutatsuPluginIndexMaxBytes + _maxHeaderBytes + 16;

final RegExp _etagPattern = RegExp(r'^(W/)?"[^"\r\n]*"$');
const Set<String> _headerFields = {
  'v',
  'etag',
  'generatedAt',
  'length',
  'sha256',
};

class _Envelope {
  const _Envelope({
    required this.bytes,
    required this.etag,
    required this.generatedAt,
    required this.sha256Hex,
  });

  final List<int> bytes;
  final String? etag;
  final DateTime generatedAt;
  final String sha256Hex;
}

/// Penyimpanan cache index device-local.
///
/// [directoryProvider] mengembalikan direktori cache
/// khusus index (sudah termasuk subdirektori tetap);
/// produksi lewat [HutatsuPluginIndexDeviceCache.production],
/// test menyuntikkan direktori temp.
class HutatsuPluginIndexDeviceCache {
  HutatsuPluginIndexDeviceCache({
    required Future<Directory> Function() directoryProvider,
    DateTime Function()? now,
  })  : _directoryProvider = directoryProvider,
        _now = now ?? DateTime.now;

  /// Produksi: direktori cache aplikasi (di luar backup)
  /// + subdirektori tetap. Nol path dari masukan pengguna.
  factory HutatsuPluginIndexDeviceCache.production({
    DateTime Function()? now,
  }) {
    return HutatsuPluginIndexDeviceCache(
      directoryProvider: () async {
        final cache = await getApplicationCacheDirectory();
        return Directory(
          '${cache.path}/$hutatsuPluginIndexCacheSubdir',
        );
      },
      now: now,
    );
  }

  final Future<Directory> Function() _directoryProvider;
  final DateTime Function() _now;

  /// Serialisasi tulis per path dalam proses ini: dua
  /// instance cache/fetcher tidak boleh saling menimpa
  /// dengan urutan terbalik (cek anti-rollback lalu
  /// rename harus satu rangkaian). Antar-proses tidak
  /// dikunci; rename tetap atomik dan fetcher produksi
  /// wajib satu instance bersama dari hub.
  static final Map<String, Future<void>> _writeChains = {};
  static int _tempCounter = 0;

  Future<Directory> _directory({required bool create}) async {
    final dir = await _directoryProvider();
    final type = await FileSystemEntity.type(
      dir.path,
      followLinks: false,
    );
    if (type == FileSystemEntityType.link) {
      throw const FileSystemException(
        'direktori cache index adalah symlink, ditolak',
      );
    }
    if (type == FileSystemEntityType.notFound) {
      if (!create) return dir;
      await dir.create(recursive: true);
    } else if (type != FileSystemEntityType.directory) {
      throw const FileSystemException(
        'path cache index bukan direktori, ditolak',
      );
    }
    if (type == FileSystemEntityType.notFound && !create) {
      return dir;
    }
    // Kanonikalisasi induk (mis. /tmp symlink di macOS)
    // agar kunci serialisasi tulis sama untuk alias path
    // yang sama; direktori cache sendiri yang symlink
    // sudah ditolak di atas.
    return Directory(await dir.resolveSymbolicLinks());
  }

  File _cacheFile(Directory dir) =>
      File('${dir.path}/$hutatsuPluginIndexCacheFileName');

  /// Baca cache untuk seam fetcher. Null bila belum ada
  /// cache. Throw bila file ada tetapi korup/terpotong/
  /// melebihi cap/symlink: fetcher mencatatnya sebagai
  /// cache tidak sah, bukan menyajikan byte rusak.
  /// Kesegaran (basi) diputuskan parser fetcher, bukan
  /// di sini, agar garis bawah anti-rollback tetap ada.
  Future<({List<int> bytes, String? etag})?> read() async {
    final envelope = await _readEnvelope();
    if (envelope == null) return null;
    return (bytes: envelope.bytes, etag: envelope.etag);
  }

  /// Garis bawah anti-rollback dari cache yang ada:
  /// `generatedAt` + SHA-256 byte index, walau index
  /// sudah basi untuk disajikan. Null bila tidak ada
  /// cache sah secara integritas.
  Future<HutatsuPluginIndexCacheFloor?> floor() async {
    final envelope = await _readEnvelope();
    if (envelope == null) return null;
    return (
      generatedAt: envelope.generatedAt,
      sha256Hex: envelope.sha256Hex,
    );
  }

  Future<_Envelope?> _readEnvelope() async {
    final dir = await _directory(create: false);
    final file = _cacheFile(dir);
    final type = await FileSystemEntity.type(
      file.path,
      followLinks: false,
    );
    if (type == FileSystemEntityType.notFound) return null;
    if (type != FileSystemEntityType.file) {
      throw const FileSystemException(
        'file cache index bukan file biasa, ditolak',
      );
    }
    // Cap dari stat sebelum body dibaca ke memori.
    final length = await file.length();
    if (length > hutatsuPluginIndexCacheMaxFileBytes) {
      throw const FormatException(
        'file cache index melebihi cap ukuran, ditolak',
      );
    }
    // Baca sebagai aliran bercap: file yang tumbuh di
    // antara stat dan baca tidak bisa memenuhi memori.
    final raw = <int>[];
    await for (final chunk in file.openRead()) {
      raw.addAll(chunk);
      if (raw.length > hutatsuPluginIndexCacheMaxFileBytes) {
        throw const FormatException(
          'file cache index melebihi cap ukuran, ditolak',
        );
      }
    }
    return _decodeEnvelope(raw);
  }

  _Envelope _decodeEnvelope(List<int> raw) {
    FormatException corrupt() => const FormatException(
          'cache index korup atau terpotong, ditolak',
        );
    final magicBytes = utf8.encode(_magic);
    if (raw.length <= magicBytes.length) throw corrupt();
    for (var i = 0; i < magicBytes.length; i++) {
      if (raw[i] != magicBytes[i]) throw corrupt();
    }
    final headerEnd = raw.indexOf(0x0A, magicBytes.length);
    if (headerEnd < 0 ||
        headerEnd - magicBytes.length > _maxHeaderBytes) {
      throw corrupt();
    }
    final String headerRaw;
    try {
      headerRaw = utf8.decode(
        raw.sublist(magicBytes.length, headerEnd),
      );
    } on FormatException {
      throw corrupt();
    }
    if (hutatsuPluginScanJsonKeys(headerRaw) !=
        HutatsuPluginJsonKeyScan.ok) {
      throw corrupt();
    }
    Object? decoded;
    try {
      decoded = jsonDecode(headerRaw);
    } on FormatException {
      throw corrupt();
    }
    if (decoded is! Map<String, dynamic>) throw corrupt();
    for (final key in decoded.keys) {
      if (!_headerFields.contains(key)) throw corrupt();
    }
    for (final key in _headerFields) {
      if (!decoded.containsKey(key)) throw corrupt();
    }
    if (decoded['v'] != _formatVersion) throw corrupt();
    final etagRaw = decoded['etag'];
    final String? etag;
    if (etagRaw == null) {
      etag = null;
    } else if (etagRaw is String &&
        etagRaw.length <= _maxEtagChars &&
        _etagPattern.hasMatch(etagRaw)) {
      etag = etagRaw;
    } else {
      throw corrupt();
    }
    final generatedRaw = decoded['generatedAt'];
    final generatedAt = generatedRaw is String
        ? hutatsuPluginParseStrictDateTime(generatedRaw)
        : null;
    if (generatedAt == null) throw corrupt();
    final declaredLength = decoded['length'];
    final shaRaw = decoded['sha256'];
    if (declaredLength is! int ||
        declaredLength <= 0 ||
        declaredLength > hutatsuPluginIndexMaxBytes ||
        shaRaw is! String ||
        !hutatsuPluginIsSha256(shaRaw)) {
      throw corrupt();
    }
    final body = raw.sublist(headerEnd + 1);
    if (body.length != declaredLength) throw corrupt();
    if (!hutatsuPluginHasValidByteValues(body)) throw corrupt();
    final digest = hutatsuPluginSha256Hex(body);
    if (!_constantTimeEquals(digest, shaRaw)) throw corrupt();
    // Metadata header wajib terikat ke body: generatedAt
    // body persis sama momennya, bukan sekadar klaim
    // header. Kesegaran tidak dinilai di sini.
    final bodyGeneratedAt = _bodyGeneratedAt(body);
    if (bodyGeneratedAt == null ||
        !bodyGeneratedAt.isAtSameMomentAs(generatedAt)) {
      throw corrupt();
    }
    return _Envelope(
      bytes: List.unmodifiable(body),
      etag: etag,
      generatedAt: generatedAt,
      sha256Hex: digest,
    );
  }

  DateTime? _bodyGeneratedAt(List<int> bytes) {
    final String raw;
    try {
      raw = utf8.decode(bytes);
    } on FormatException {
      return null;
    }
    if (hutatsuPluginScanJsonKeys(raw) !=
        HutatsuPluginJsonKeyScan.ok) {
      return null;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    final generatedRaw = decoded['generatedAt'];
    if (generatedRaw is! String) return null;
    return hutatsuPluginParseStrictDateTime(generatedRaw);
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Tulis index jaringan sah sebagai cache terakhir
  /// bagus. Index tidak sah/basi/lebih tua/segenerasi
  /// beda isi ditolak (throw) dan cache lama utuh;
  /// fetcher menangkap throw ini sehingga gagal tulis
  /// tidak membatalkan index jaringan sah. ETag bentuk
  /// tidak sah dibuang (disimpan null), tidak pernah
  /// disimpan apa adanya.
  Future<void> write(List<int> bytes, String? etag) async {
    // Cap + validitas byte sebelum menyentuh disk.
    if (bytes.isEmpty ||
        bytes.length > hutatsuPluginIndexMaxBytes ||
        !hutatsuPluginHasValidByteValues(bytes)) {
      throw const FormatException(
        'index melebihi cap atau bukan byte sah, '
        'cache tidak ditulis',
      );
    }
    final String raw;
    try {
      raw = utf8.decode(bytes);
    } on FormatException {
      throw const FormatException(
        'index bukan UTF-8 sah, cache tidak ditulis',
      );
    }
    final parsed = hutatsuPluginParseIndex(raw, now: _now());
    final index = parsed.index;
    if (index == null) {
      throw const FormatException(
        'index tidak lolos parser ketat, cache tidak ditulis',
      );
    }
    final safeEtag = etag != null &&
            etag.length <= _maxEtagChars &&
            _etagPattern.hasMatch(etag)
        ? etag
        : null;
    final digest = hutatsuPluginSha256Hex(bytes);
    final header = jsonEncode({
      'v': _formatVersion,
      'etag': safeEtag,
      'generatedAt': index.generatedAt.toUtc().toIso8601String(),
      'length': bytes.length,
      'sha256': digest,
    });
    final envelope = <int>[
      ...utf8.encode(_magic),
      ...utf8.encode(header),
      0x0A,
      ...bytes,
    ];
    if (envelope.length > hutatsuPluginIndexCacheMaxFileBytes) {
      throw const FormatException(
        'envelope cache melebihi cap, cache tidak ditulis',
      );
    }

    final dir = await _directory(create: true);
    final target = _cacheFile(dir);
    await _serialized(
      target.absolute.path,
      () => _writeAtomically(
        dir: dir,
        target: target,
        envelope: envelope,
        generatedAt: index.generatedAt,
        digest: digest,
      ),
    );
  }

  /// Jalankan [operation] sesudah operasi tulis/purge
  /// sebelumnya untuk path yang sama selesai. Rantai
  /// hanya serialisasi: error disampaikan ke pemanggil
  /// operasi ini saja, bukan ke operasi berikutnya
  /// (dan completer tanpa pendengar tidak boleh menjadi
  /// unhandled async error).
  Future<void> _serialized(
    String key,
    Future<void> Function() operation,
  ) async {
    final previous = _writeChains[key] ?? Future<void>.value();
    final completer = Completer<void>();
    _writeChains[key] = completer.future;
    try {
      await previous;
      await operation();
    } finally {
      completer.complete();
      if (identical(_writeChains[key], completer.future)) {
        _writeChains.remove(key);
      }
    }
  }

  Future<void> _writeAtomically({
    required Directory dir,
    required File target,
    required List<int> envelope,
    required DateTime generatedAt,
    required String digest,
  }) async {
    // Anti-rollback lapis penyimpanan: cache sah yang
    // ada tidak boleh ditimpa index lebih tua atau
    // segenerasi beda isi, walau pemanggil melewati
    // fetcher. Cache korup tidak menghalangi tulis
    // index sah baru (ia memang tidak bisa dipercaya).
    _Envelope? existing;
    try {
      existing = await _readEnvelope();
    } on FormatException {
      existing = null;
    } on FileSystemException {
      existing = null;
    }
    if (existing != null) {
      if (generatedAt.isBefore(existing.generatedAt) ||
          (generatedAt.isAtSameMomentAs(existing.generatedAt) &&
              !_constantTimeEquals(digest, existing.sha256Hex))) {
        throw const FormatException(
          'index lebih tua dari cache terakhir bagus, '
          'cache tidak ditimpa',
        );
      }
    }
    final type = await FileSystemEntity.type(
      target.path,
      followLinks: false,
    );
    if (type == FileSystemEntityType.link ||
        (type != FileSystemEntityType.notFound &&
            type != FileSystemEntityType.file)) {
      throw const FileSystemException(
        'file cache index bukan file biasa, ditolak',
      );
    }
    _tempCounter++;
    final random = Random.secure().nextInt(1 << 32);
    final temp = File(
      '${dir.path}/.$hutatsuPluginIndexCacheFileName'
      '.tmp-$pid-$_tempCounter-$random',
    );
    try {
      await temp.writeAsBytes(envelope, flush: true);
      // Rename dalam direktori yang sama: atomik di
      // POSIX (Android/iOS/tvOS), pembaca melihat file
      // lama utuh atau file baru utuh, tidak pernah
      // setengah.
      await temp.rename(target.path);
    } catch (_) {
      try {
        if (await temp.exists()) await temp.delete();
      } catch (_) {
        // Temp yatim dibersihkan write berikutnya.
      }
      rethrow;
    }
    await _cleanupStaleTemps(dir);
  }

  /// Hapus temp yatim lama (crash di tengah tulis).
  /// Temp segar milik tulis lain yang sedang berjalan
  /// tidak disentuh.
  Future<void> _cleanupStaleTemps(Directory dir) async {
    try {
      final cutoff = _now().subtract(const Duration(hours: 1));
      await for (final entity in dir.list(followLinks: false)) {
        final name = entity.path.split(Platform.pathSeparator).last;
        if (!name.startsWith(
          '.$hutatsuPluginIndexCacheFileName.tmp-',
        )) {
          continue;
        }
        if (entity is! File) continue;
        final modified = await entity.lastModified();
        if (modified.isBefore(cutoff)) {
          await entity.delete();
        }
      }
    } catch (_) {
      // Pembersihan best-effort; cache sah sudah tertulis.
    }
  }

  /// Hapus cache + temp-nya. Untuk hub saat pindah ke
  /// profil Kids/incognito atau reset ekstensi; sesudah
  /// purge garis bawah anti-rollback ikut hilang, jadi
  /// index bawaan/jaringan menjadi garis dasar lagi.
  Future<void> purge() async {
    final dir = await _directory(create: false);
    final target = _cacheFile(dir);
    // Serial dengan tulis yang sedang berjalan: purge
    // tidak boleh disusul tulis lama yang menghidupkan
    // lagi cache sesudah pindah profil.
    await _serialized(target.absolute.path, () async {
      await _purgeNow(dir, target);
    });
  }

  Future<void> _purgeNow(Directory dir, File target) async {
    final type = await FileSystemEntity.type(
      target.path,
      followLinks: false,
    );
    if (type != FileSystemEntityType.notFound) {
      await target.delete();
    }
    try {
      await for (final entity in dir.list(followLinks: false)) {
        final name = entity.path.split(Platform.pathSeparator).last;
        if (name.startsWith(
          '.$hutatsuPluginIndexCacheFileName.tmp-',
        )) {
          await entity.delete();
        }
      }
    } on FileSystemException {
      // Direktori belum ada: tidak ada yang dihapus.
    }
  }
}

/// Fetcher produksi siap suntik: origin publik R2 +
/// transport HTTP tanpa redirect/kredensial + cache
/// device-local di luar backup. Hub wajib menyuntikkan
/// [client] bersama (kepemilikan/penutupan di hub),
/// memakai satu instance fetcher bersama, dan tetap
/// menyediakan index bawaan/verifier/UI status lewat
/// seam masing-masing. [cache] bisa disuntikkan agar
/// hub memegang instance yang sama untuk [HutatsuPluginIndexDeviceCache.purge].
HutatsuPluginIndexFetcher hutatsuPluginIndexProductionFetcher({
  required http.Client client,
  HutatsuPluginIndexDeviceCache? cache,
  HutatsuPluginIndexFetchConfig? config,
  HutatsuPluginIndexBundledRead? bundledRead,
  HutatsuPluginIndexVerifier? verifier,
  DateTime Function()? now,
}) {
  final deviceCache =
      cache ?? HutatsuPluginIndexDeviceCache.production(now: now);
  return HutatsuPluginIndexFetcher(
    config: config ?? HutatsuPluginIndexFetchConfig.production(),
    transport: hutatsuPluginIndexHttpTransport(client),
    cacheRead: deviceCache.read,
    cacheWrite: deviceCache.write,
    cacheFloorRead: deviceCache.floor,
    bundledRead: bundledRead,
    verifier: verifier,
    now: now,
  );
}
