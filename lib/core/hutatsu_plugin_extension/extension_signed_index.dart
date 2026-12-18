/// Index paket Ekstensi Terkelola bertanda tangan (R2.2).
///
/// Envelope schema v2 ditandatangani Ed25519 oleh pipeline publish
/// server/CI. Aplikasi hanya memegang kunci PUBLIK yang di-pin
/// pemanggil (hardcode saat deploy) + keyId yang diharapkan;
/// publicKey di dalam envelope hanya untuk rotasi/diagnostik dan
/// TIDAK dipercaya — harus sama persis dengan pin, kalau tidak
/// seluruh index ditolak. Resmi verified:true terkelola otomatis;
/// komunitas verified:false + quarantineUntil, user memilih
/// sendiri unduh/pasang dan paketnya di prefix karantina yang
/// tidak disajikan Worker. Nol kredensial, nol network di modul.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ed25519_edwards/ed25519_edwards.dart' as ed;

import 'extension_manifest.dart';
import 'extension_package_resolver.dart';
import 'extension_validation.dart';

const int hutatsuExtSignedIndexSchemaVersion = 2;
const int hutatsuExtSignedIndexMaxBytes = 2 * 1024 * 1024;
const int hutatsuExtSignedIndexMaxEntries = 512;
const Duration hutatsuExtSignedIndexMaxAge = Duration(days: 30);
const Duration hutatsuExtSignedIndexFutureSkew = Duration(minutes: 5);

enum HutatsuExtSignedIndexReject {
  malformedJson,
  duplicateKey,
  notAnObject,
  unknownField,
  credentialField,
  missingField,
  wrongType,
  unsupportedSchemaVersion,
  badChannel,
  badGeneratedAt,
  generatedAtFuture,
  generatedAtStale,
  entriesNotAList,
  badEntry,
  duplicateEntry,
  badSignature,
  untrustedKey,
  tooLarge,
}

class HutatsuExtSignedIndexException implements Exception {
  const HutatsuExtSignedIndexException(this.reason, this.detail);
  final HutatsuExtSignedIndexReject reason;
  final String detail;
  @override
  String toString() =>
      'HutatsuExtSignedIndexException(${reason.name}: $detail)';
}

class HutatsuExtSignedEntry {
  const HutatsuExtSignedEntry({
    required this.channel,
    required this.siteId,
    required this.version,
    required this.fileName,
    required this.sha256,
    required this.size,
    required this.nsfw,
    required this.key,
    required this.verified,
    required this.quarantineUntil,
  });
  final HutatsuExtPackageChannel channel;
  final String siteId;
  final String version;
  final String fileName;
  final String sha256;
  final int size;
  final bool nsfw;
  final String key;
  final bool verified;
  final DateTime? quarantineUntil;
}

class HutatsuExtSignedIndex {
  const HutatsuExtSignedIndex({
    required this.channel,
    required this.generatedAt,
    required this.entries,
    required this.keyId,
  });
  final HutatsuExtPackageChannel channel;
  final DateTime generatedAt;
  final List<HutatsuExtSignedEntry> entries;
  final String keyId;
}

/// JSON kanonik cermin publish.mjs: kunci objek terurut, tanpa spasi.
String hutatsuExtCanonicalJson(Object? value) {
  if (value == null || value is num || value is bool || value is String) {
    return jsonEncode(value);
  }
  if (value is List) {
    return '[${value.map(hutatsuExtCanonicalJson).join(',')}]';
  }
  if (value is Map) {
    final keys = value.keys.map((k) => '$k').toList()..sort();
    return '{${keys.map((k) => '${jsonEncode(k)}:'
        '${hutatsuExtCanonicalJson(value[k])}').join(',')}}';
  }
  throw ArgumentError('nilai tidak bisa dikanonikkan: $value');
}

Never _reject(HutatsuExtSignedIndexReject r, String d) =>
    throw HutatsuExtSignedIndexException(r, d);

const Set<String> _rootFields = {
  'schemaVersion', 'channel', 'generatedAt', 'entries', 'signature',
};
const Set<String> _entryFields = {
  'channel', 'siteId', 'version', 'fileName', 'sha256', 'size',
  'nsfw', 'key', 'verified', 'quarantineUntil',
};
const Set<String> _signatureFields = {'alg', 'keyId', 'value', 'publicKey'};
const Set<String> _blacklistSites = {
  'animeindo', 'animeindo-cloud', 'myanimeku',
};
final RegExp _siteRe = RegExp(r'^[a-z0-9][a-z0-9-]{0,63}$');
final RegExp _versionRe =
    RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+(?:[-+][0-9A-Za-z.-]+)?$');
final RegExp _fileRe = RegExp(r'^[a-z0-9][a-z0-9._-]*\.apk$');
final RegExp _shaRe = RegExp(r'^[0-9a-f]{64}$');
final RegExp _keyIdRe = RegExp(r'^[a-z0-9][a-z0-9-]{0,63}$');

Map<String, Object?> _object(Object? v, String where) {
  if (v is! Map) _reject(HutatsuExtSignedIndexReject.notAnObject, where);
  final out = <String, Object?>{};
  for (final e in v.entries) {
    if (e.key is! String) {
      _reject(HutatsuExtSignedIndexReject.wrongType, '$where: kunci');
    }
    out[e.key as String] = e.value;
  }
  return out;
}

void _fields(Map<String, Object?> o, Set<String> allowed, String where) {
  for (final k in o.keys) {
    // Field allowlist (signature/publicKey) sah; kredensial hanya
    // untuk field asing yang mencoba menyelinap.
    if (!allowed.contains(k) && hutatsuExtPluginFieldIsCredential(k)) {
      _reject(HutatsuExtSignedIndexReject.credentialField, '$where: $k');
    }
    if (!allowed.contains(k)) {
      _reject(HutatsuExtSignedIndexReject.unknownField, '$where: $k');
    }
  }
  for (final k in allowed) {
    if (!o.containsKey(k)) {
      _reject(HutatsuExtSignedIndexReject.missingField, '$where: $k');
    }
  }
}

String _str(Map<String, Object?> o, String k, String where) {
  final v = o[k];
  if (v is! String) {
    _reject(HutatsuExtSignedIndexReject.wrongType, '$where.$k');
  }
  return v;
}

DateTime _time(String raw, String where) {
  final t = DateTime.tryParse(raw);
  if (t == null || !raw.endsWith('Z')) {
    _reject(HutatsuExtSignedIndexReject.badGeneratedAt, '$where: $raw');
  }
  return t.toUtc();
}

/// Parse + verifikasi envelope. [expectedPublicKey] 32 byte mentah
/// dan [expectedKeyId] adalah pin aplikasi; envelope yang tidak
/// cocok keduanya ditolak sebelum entri dipercaya.
HutatsuExtSignedIndex parseHutatsuExtSignedIndex(
  String jsonText, {
  required List<int> expectedPublicKey,
  required String expectedKeyId,
  required HutatsuExtPackageChannel expectedChannel,
  DateTime? now,
}) {
  if (expectedPublicKey.length != 32 || !_keyIdRe.hasMatch(expectedKeyId)) {
    throw ArgumentError('pin kunci publik/keyId tidak valid');
  }
  if (utf8.encode(jsonText).length > hutatsuExtSignedIndexMaxBytes) {
    _reject(HutatsuExtSignedIndexReject.tooLarge, 'index > 2 MiB');
  }
  if (hutatsuExtPluginJsonHasDuplicateKeys(jsonText)) {
    _reject(HutatsuExtSignedIndexReject.duplicateKey, 'kunci duplikat');
  }
  Object? decoded;
  try {
    decoded = jsonDecode(jsonText);
  } on FormatException catch (e) {
    _reject(HutatsuExtSignedIndexReject.malformedJson, e.message);
  }
  final root = _object(decoded, 'index');
  _fields(root, _rootFields, 'index');
  if (root['schemaVersion'] != hutatsuExtSignedIndexSchemaVersion) {
    _reject(HutatsuExtSignedIndexReject.unsupportedSchemaVersion,
        '${root['schemaVersion']}');
  }
  final channelRaw = _str(root, 'channel', 'index');
  final channel = HutatsuExtPackageChannel.values
      .where((c) => c.name == channelRaw)
      .firstOrNull;
  if (channel == null || channel != expectedChannel) {
    _reject(HutatsuExtSignedIndexReject.badChannel, channelRaw);
  }
  final generatedAt = _time(_str(root, 'generatedAt', 'index'), 'generatedAt');
  final effectiveNow = (now ?? DateTime.now()).toUtc();
  if (generatedAt
      .isAfter(effectiveNow.add(hutatsuExtSignedIndexFutureSkew))) {
    _reject(HutatsuExtSignedIndexReject.generatedAtFuture, '$generatedAt');
  }
  if (generatedAt
      .isBefore(effectiveNow.subtract(hutatsuExtSignedIndexMaxAge))) {
    _reject(HutatsuExtSignedIndexReject.generatedAtStale,
        'index basi > ${hutatsuExtSignedIndexMaxAge.inDays} hari; '
        'republish terjadwal wajib jalan');
  }
  final sig = _object(root['signature'], 'signature');
  _fields(sig, _signatureFields, 'signature');
  if (_str(sig, 'alg', 'signature') != 'Ed25519' ||
      _str(sig, 'keyId', 'signature') != expectedKeyId) {
    _reject(HutatsuExtSignedIndexReject.untrustedKey, 'alg/keyId');
  }
  List<int> embeddedKey;
  List<int> signatureBytes;
  try {
    embeddedKey = base64Decode(_str(sig, 'publicKey', 'signature'));
    signatureBytes = base64Decode(_str(sig, 'value', 'signature'));
  } on FormatException {
    _reject(HutatsuExtSignedIndexReject.badSignature, 'base64 rusak');
  }
  if (embeddedKey.length != 32 || signatureBytes.length != 64) {
    _reject(HutatsuExtSignedIndexReject.badSignature, 'panjang kunci/sig');
  }
  for (var i = 0; i < 32; i++) {
    if (embeddedKey[i] != expectedPublicKey[i]) {
      _reject(HutatsuExtSignedIndexReject.untrustedKey,
          'publicKey envelope != pin aplikasi');
    }
  }
  final payload = Map<String, Object?>.from(root)..remove('signature');
  final canonical = hutatsuExtCanonicalJson(payload);
  final ok = ed.verify(
    ed.PublicKey(Uint8List.fromList(expectedPublicKey)),
    Uint8List.fromList(utf8.encode(canonical)),
    Uint8List.fromList(signatureBytes),
  );
  if (!ok) {
    _reject(HutatsuExtSignedIndexReject.badSignature, 'Ed25519 gagal');
  }
  final rawEntries = root['entries'];
  if (rawEntries is! List) {
    _reject(HutatsuExtSignedIndexReject.entriesNotAList, 'entries');
  }
  if (rawEntries.length > hutatsuExtSignedIndexMaxEntries) {
    _reject(HutatsuExtSignedIndexReject.tooLarge, 'entries > 512');
  }
  final entries = <HutatsuExtSignedEntry>[];
  final seen = <String>{};
  for (var i = 0; i < rawEntries.length; i++) {
    final where = 'entries[$i]';
    final e = _object(rawEntries[i], where);
    _fields(e, _entryFields, where);
    final siteId = _str(e, 'siteId', where);
    final version = _str(e, 'version', where);
    final fileName = _str(e, 'fileName', where);
    final sha256 = _str(e, 'sha256', where);
    final key = _str(e, 'key', where);
    final size = e['size'];
    final nsfw = e['nsfw'];
    final verified = e['verified'];
    if (_str(e, 'channel', where) != channel.name ||
        !_siteRe.hasMatch(siteId) ||
        _blacklistSites.contains(siteId) ||
        !_versionRe.hasMatch(version) ||
        !_fileRe.hasMatch(fileName) ||
        fileName.contains('..') ||
        !_shaRe.hasMatch(sha256) ||
        size is! int ||
        size <= 0 ||
        size > 512 * 1024 * 1024 ||
        nsfw is! bool ||
        verified is! bool) {
      _reject(HutatsuExtSignedIndexReject.badEntry, where);
    }
    final prefix =
        channel == HutatsuExtPackageChannel.official
            ? 'ext-packages'
            : 'ext-quarantine';
    final expectedKey =
        '$prefix/${channel.name}/$siteId/$version/$fileName';
    final quarantineRaw = e['quarantineUntil'];
    DateTime? quarantineUntil;
    if (channel == HutatsuExtPackageChannel.official) {
      if (!verified || quarantineRaw != null) {
        _reject(HutatsuExtSignedIndexReject.badEntry,
            '$where: resmi wajib verified tanpa karantina');
      }
    } else {
      if (verified || quarantineRaw is! String) {
        _reject(HutatsuExtSignedIndexReject.badEntry,
            '$where: komunitas wajib belum verified + karantina');
      }
      quarantineUntil = _time(quarantineRaw, '$where.quarantineUntil');
    }
    if (key != expectedKey) {
      _reject(HutatsuExtSignedIndexReject.badEntry, '$where: key $key');
    }
    if (!seen.add('$siteId@$version')) {
      _reject(HutatsuExtSignedIndexReject.duplicateEntry, '$siteId@$version');
    }
    entries.add(HutatsuExtSignedEntry(
      channel: channel, siteId: siteId, version: version,
      fileName: fileName, sha256: sha256, size: size, nsfw: nsfw,
      key: key, verified: verified, quarantineUntil: quarantineUntil,
    ));
  }
  return HutatsuExtSignedIndex(
    channel: channel, generatedAt: generatedAt,
    entries: List.unmodifiable(entries), keyId: expectedKeyId,
  );
}
