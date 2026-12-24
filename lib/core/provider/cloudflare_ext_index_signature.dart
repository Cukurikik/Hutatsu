/// Pin kunci publik Ed25519 + verifikasi tanda tangan index
/// Cloudflare Hutatsu, dan subset kandidat bawaan (builtin).
///
/// Sumber percaya HANYA [cloudflareExtIndexPinnedPublicKeyHex]
/// yang di-pin di kode aplikasi ini. `index-pubkey.json` di
/// server yang sama tidak pernah dipercaya aplikasi; file itu
/// hanya untuk pencocokan probe/manusia. Kunci privat
/// penandatangan tidak ada di aplikasi.
///
/// Byte yang diverifikasi adalah byte `index.json` persis
/// seperti diterima dari jaringan — bukan JSON hasil
/// parse/re-serialize. Tanda tangan hilang/rusak/panjang
/// salah/kunci tak cocok/index diubah satu byte: katalog
/// ditolak utuh (fail-closed), nol parse-tepercaya, nol
/// auto-install/auto-eksekusi paket. Jalur pasang terverifikasi
/// tetap di luar file ini.
///
/// `builtin.json` TIDAK bertanda tangan sendiri, jadi isinya
/// tidak dipercaya apa adanya: hanya entri yang key + SHA-256
/// -nya sama persis dengan paket di index yang sudah lolos
/// verifikasi tanda tangan yang boleh ditandai kandidat
/// bawaan; sisanya dibuang dan dihitung jujur.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ed25519_edwards/ed25519_edwards.dart' as ed25519;

import 'cloudflare_ext_index.dart';

/// Pin kunci publik Ed25519 index Cloudflare Hutatsu, 32 byte
/// hex huruf kecil, satu-satunya definisi di aplikasi.
///
/// Nilai dari `index-pubkey.json` live 23 Des 2026 JST
/// (probe guava: algorithm Ed25519, publicKeyHex 64 hex).
/// Rotasi kunci = ganti pin ini bersamaan dengan publish
/// index bertanda tangan kunci baru; kunci lama yang bocor
/// wajib dicabut dengan mengganti pin, bukan melonggarkan
/// verifikasi.
const String cloudflareExtIndexPinnedPublicKeyHex =
    '1f6322c5f22d8ea077feee25a3ac6404f698c2545c16870ab0157930a5976a10';

/// Identitas pin di atas untuk log/UI jujur.
const String cloudflareExtIndexKeyId = 'hutatsu-ext-2026-12-23';

/// URL tanda tangan Ed25519 mentah 64 byte atas byte index.
final Uri cloudflareExtIndexSignatureUrl = Uri.parse(
  'https://hutatsu-ext.njirlah.workers.dev/index.json.sig',
);

/// URL subset kandidat bawaan fresh-install (tidak bertanda
/// tangan sendiri; hanya irisan dengan index terverifikasi
/// yang dipercaya, lihat [parseCloudflareExtBuiltinKeys]).
final Uri cloudflareExtBuiltinUrl = Uri.parse(
  'https://hutatsu-ext.njirlah.workers.dev/builtin.json',
);

/// Alasan penolakan verifikasi tanda tangan index.
enum CloudflareExtSignatureReject {
  /// Tanda tangan tidak ada / fetch-nya gagal.
  signatureMissing,

  /// Tanda tangan bukan 64 byte persis.
  signatureMalformed,

  /// Tanda tangan tidak sah untuk byte index + kunci pin.
  badSignature,

  /// Pin di aplikasi sendiri rusak (bukan 64 hex huruf kecil).
  pinMalformed,

  /// Byte index melebihi batas parser.
  indexTooLarge,
}

/// Penolakan verifikasi dengan alasan terstruktur.
class CloudflareExtSignatureException implements Exception {
  const CloudflareExtSignatureException(this.reject, this.detail);

  final CloudflareExtSignatureReject reject;
  final String detail;

  @override
  String toString() =>
      'CloudflareExtSignatureException(${reject.name}: $detail)';
}

/// Hasil verifikasi tanda tangan; tidak pernah melempar.
class CloudflareExtSignatureResult {
  const CloudflareExtSignatureResult.verified() : reject = null;
  const CloudflareExtSignatureResult.rejected(this.reject);

  final CloudflareExtSignatureReject? reject;
  bool get isVerified => reject == null;
}

final RegExp _pinHexPattern = RegExp(r'^[0-9a-f]{64}$');

Uint8List? _decodePinHex(String hex) {
  if (!_pinHexPattern.hasMatch(hex)) return null;
  final bytes = Uint8List(ed25519.PublicKeySize);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return bytes;
}

/// Verifikasi [signatureBytes] Ed25519 atas byte [indexBytes]
/// persis terhadap kunci pin. Fail-closed untuk semua
/// kegagalan; library existing `ed25519_edwards`, nol
/// kripto hand-roll.
CloudflareExtSignatureResult verifyCloudflareExtIndexSignature({
  required List<int> indexBytes,
  required List<int>? signatureBytes,
  String pinnedPublicKeyHex = cloudflareExtIndexPinnedPublicKeyHex,
}) {
  final pinnedKey = _decodePinHex(pinnedPublicKeyHex);
  if (pinnedKey == null) {
    return const CloudflareExtSignatureResult.rejected(
      CloudflareExtSignatureReject.pinMalformed,
    );
  }
  if (signatureBytes == null) {
    return const CloudflareExtSignatureResult.rejected(
      CloudflareExtSignatureReject.signatureMissing,
    );
  }
  if (signatureBytes.length != ed25519.SignatureSize) {
    return const CloudflareExtSignatureResult.rejected(
      CloudflareExtSignatureReject.signatureMalformed,
    );
  }
  bool valid;
  try {
    valid = ed25519.verify(
      ed25519.PublicKey(pinnedKey),
      Uint8List.fromList(indexBytes),
      Uint8List.fromList(signatureBytes),
    );
  } catch (_) {
    valid = false;
  }
  return valid
      ? const CloudflareExtSignatureResult.verified()
      : const CloudflareExtSignatureResult.rejected(
          CloudflareExtSignatureReject.badSignature,
        );
}

/// Penolakan skema builtin.json.
class CloudflareExtBuiltinException implements Exception {
  const CloudflareExtBuiltinException(this.detail);

  final String detail;

  @override
  String toString() => 'CloudflareExtBuiltinException($detail)';
}

/// Hasil parse builtin: kunci yang terbukti irisan index
/// terverifikasi + jumlah entri yang dibuang jujur.
class CloudflareExtBuiltinSubset {
  const CloudflareExtBuiltinSubset({
    required this.keys,
    required this.dropped,
  });

  final Set<String> keys;
  final int dropped;
}

const Set<String> _builtinRootFields = <String>{
  'schemaVersion',
  'generatedAt',
  'count',
  'note',
  'packages',
};

const Set<String> _builtinPackageFields = <String>{
  'key',
  'url',
  'sha256',
  'bytes',
  'source',
  'origin',
  'batch',
  'ext',
  'score',
};

/// Parse `builtin.json` fail-closed lalu iriskan dengan
/// [verifiedIndex]: hanya entri yang key + SHA-256-nya sama
/// persis paket index terverifikasi yang masuk [keys].
/// Entri asing/sha beda dibuang dan dihitung di
/// [CloudflareExtBuiltinSubset.dropped], tidak dipercaya.
CloudflareExtBuiltinSubset parseCloudflareExtBuiltinKeys(
  String jsonText,
  CloudflareExtIndex verifiedIndex,
) {
  Never reject(String detail) =>
      throw CloudflareExtBuiltinException(detail);

  final Object? decoded;
  try {
    decoded = jsonDecode(jsonText);
  } on FormatException catch (e) {
    reject('builtin bukan JSON sah: ${e.message}');
  }
  if (decoded is! Map) reject('builtin: bukan objek JSON');
  final root = <String, Object?>{};
  for (final entry in decoded.entries) {
    final key = entry.key;
    if (key is! String) reject('builtin: kunci bukan string');
    root[key] = entry.value;
  }
  for (final field in root.keys) {
    if (!_builtinRootFields.contains(field)) {
      reject('builtin: field tak dikenal "$field"');
    }
  }
  for (final field in _builtinRootFields) {
    if (!root.containsKey(field)) {
      reject('builtin: field wajib "$field" hilang');
    }
  }
  if (root['schemaVersion'] != 1) {
    reject('builtin: schemaVersion ${root['schemaVersion']} tidak dipahami');
  }
  if (root['generatedAt'] is! String || root['note'] is! String) {
    reject('builtin: generatedAt/note wajib string');
  }
  final rawPackages = root['packages'];
  if (rawPackages is! List) reject('builtin: "packages" bukan list');
  if (root['count'] != rawPackages.length) {
    reject('builtin: count ${root['count']} != ${rawPackages.length} paket');
  }

  final keys = <String>{};
  var dropped = 0;
  for (var i = 0; i < rawPackages.length; i++) {
    final where = 'builtin.packages[$i]';
    final raw = rawPackages[i];
    if (raw is! Map) reject('$where: bukan objek JSON');
    final entry = <String, Object?>{};
    for (final e in raw.entries) {
      final key = e.key;
      if (key is! String) reject('$where: kunci bukan string');
      entry[key] = e.value;
    }
    for (final field in entry.keys) {
      if (!_builtinPackageFields.contains(field)) {
        reject('$where: field tak dikenal "$field"');
      }
    }
    for (final field in _builtinPackageFields) {
      if (!entry.containsKey(field)) {
        reject('$where: field wajib "$field" hilang');
      }
    }
    final key = entry['key'];
    final sha256 = entry['sha256'];
    final score = entry['score'];
    if (key is! String || sha256 is! String) {
      reject('$where: key/sha256 wajib string');
    }
    if (score is! int || score < 0) {
      reject('$where: score wajib int >= 0');
    }
    final verified = verifiedIndex.packageByKey(key);
    if (verified == null || verified.sha256 != sha256) {
      dropped++;
      continue;
    }
    keys.add(key);
  }
  return CloudflareExtBuiltinSubset(
    keys: Set<String>.unmodifiable(keys),
    dropped: dropped,
  );
}

/// Katalog yang sudah lolos verifikasi tanda tangan +
/// subset builtin terpercaya.
class CloudflareExtVerifiedCatalog {
  const CloudflareExtVerifiedCatalog({
    required this.index,
    required this.builtinKeys,
    required this.builtinDropped,
    this.builtinError,
  });

  /// Index dengan `signatureVerified == true`.
  final CloudflareExtIndex index;

  /// Key paket kandidat bawaan (irisan terverifikasi saja).
  final Set<String> builtinKeys;

  /// Entri builtin yang dibuang karena tak terbukti irisan.
  final int builtinDropped;

  /// Kegagalan ambil/parse builtin, dinyatakan jujur; katalog
  /// terverifikasi tetap tampil tanpa badge bawaan.
  final String? builtinError;
}

/// Pengambil byte; pemanggil menyuntik transport existing
/// aplikasi (file ini tidak membuka koneksi sendiri).
typedef CloudflareExtBytesFetcher = Future<List<int>> Function(Uri url);

void _requireIndexHost(Uri url, String what) {
  if (url.scheme != 'https' ||
      url.host != cloudflareExtIndexHost ||
      url.userInfo.isNotEmpty ||
      url.hasFragment) {
    throw CloudflareExtIndexException(
      CloudflareExtIndexReject.badUrl,
      'URL $what wajib https di $cloudflareExtIndexHost: $url',
    );
  }
}

/// Ambil index + tanda tangan, verifikasi atas byte persis,
/// baru parse. URL luar https host index ditolak SEBELUM
/// fetch. Kegagalan verifikasi melempar
/// [CloudflareExtSignatureException] dan katalog ditolak
/// utuh. Kegagalan builtin tidak menjatuhkan katalog
/// terverifikasi; ia dicatat di
/// [CloudflareExtVerifiedCatalog.builtinError].
Future<CloudflareExtVerifiedCatalog> fetchVerifiedCloudflareExtCatalog({
  required CloudflareExtBytesFetcher fetcher,
  String pinnedPublicKeyHex = cloudflareExtIndexPinnedPublicKeyHex,
  Uri? indexUrl,
  Uri? signatureUrl,
  Uri? builtinUrl,
  bool includeBuiltin = true,
}) async {
  final targetIndex = indexUrl ?? cloudflareExtIndexUrl;
  final targetSignature = signatureUrl ?? cloudflareExtIndexSignatureUrl;
  final targetBuiltin = builtinUrl ?? cloudflareExtBuiltinUrl;
  _requireIndexHost(targetIndex, 'index');
  _requireIndexHost(targetSignature, 'tanda tangan index');
  if (includeBuiltin) _requireIndexHost(targetBuiltin, 'builtin');

  final indexBytes = await fetcher(targetIndex);
  List<int>? signatureBytes;
  try {
    signatureBytes = await fetcher(targetSignature);
  } catch (_) {
    // Tanda tangan tak terambil = hilang = fail-closed di
    // bawah, bukan katalog tanpa tanda tangan.
    signatureBytes = null;
  }
  final verdict = verifyCloudflareExtIndexSignature(
    indexBytes: indexBytes,
    signatureBytes: signatureBytes,
    pinnedPublicKeyHex: pinnedPublicKeyHex,
  );
  if (!verdict.isVerified) {
    throw CloudflareExtSignatureException(
      verdict.reject!,
      'verifikasi tanda tangan index Cloudflare gagal '
      '(${verdict.reject!.name}); katalog ditolak utuh',
    );
  }

  final String indexText;
  try {
    indexText = utf8.decode(indexBytes);
  } on FormatException catch (e) {
    throw CloudflareExtIndexException(
      CloudflareExtIndexReject.malformedJson,
      'index terverifikasi bukan UTF-8 sah: ${e.message}',
    );
  }
  final index = parseCloudflareExtIndex(indexText).withSignatureVerified();

  if (!includeBuiltin) {
    return CloudflareExtVerifiedCatalog(
      index: index,
      builtinKeys: const <String>{},
      builtinDropped: 0,
    );
  }
  try {
    final builtinBytes = await fetcher(targetBuiltin);
    final subset = parseCloudflareExtBuiltinKeys(
      utf8.decode(builtinBytes),
      index,
    );
    return CloudflareExtVerifiedCatalog(
      index: index,
      builtinKeys: subset.keys,
      builtinDropped: subset.dropped,
    );
  } catch (e) {
    return CloudflareExtVerifiedCatalog(
      index: index,
      builtinKeys: const <String>{},
      builtinDropped: 0,
      builtinError: '$e',
    );
  }
}
