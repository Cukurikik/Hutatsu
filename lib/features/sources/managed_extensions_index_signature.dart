/// Verifier Ed25519 + pin kunci publik index Ekstensi
/// Terkelola (envelope schema v2).
///
/// Aplikasi hanya hardcode alamat API publik +
/// [managedExtensionsIndexPinnedKeys] (keyId + kunci
/// publik 32 byte). Kunci privat penandatangan hanya
/// ada di pipeline publish server/CI
/// (`EXT_INDEX_SIGNING_KEY_FILE`, ronde R2 publish);
/// API key/account ID Cloudflare tidak pernah masuk
/// aplikasi dan tidak dipakai verifier ini.
///
/// Keadaan jujur saat ronde ini: kunci penandatangan
/// owner belum ada, jadi pin produksi MASIH KOSONG
/// dan verifier fail-closed — kandidat jaringan/cache
/// apa pun (bertanda tangan atau tidak) ditolak
/// sampai owner/pipeline mengisi pin dari publish
/// pertama yang sah. Tidak ada kunci produksi
/// karangan di sini. Index live v1 yang belum
/// bertanda tangan karena itu tidak lagi dipercaya
/// rantai fetcher produksi; ia tetap wajib republish
/// sebelum 2027-01-17 07:17 UTC dan v2 tidak diklaim
/// live dari branch ini.
///
/// Format envelope (satu pintu dengan pipeline
/// publish; merge dengan envelope box3 wajib
/// menyatukan format ini, jangan dua format hidup):
///
/// ```json
/// {
///   "schemaVersion": 2,
///   "keyId": "<id kunci pin>",
///   "publicKey": "<base64 kunci publik 32 byte>",
///   "index": { "...index v1 utuh..." },
///   "signature": "<base64 tanda tangan 64 byte>"
/// }
/// ```
///
/// Byte yang ditandatangani adalah JSON kanonik
/// envelope TANPA field `signature`: kunci objek
/// terurut leksikografis di semua kedalaman, tanpa
/// whitespace, string/bool/null/int apa adanya.
/// Angka non-int ditolak (enkode kanonik Dart vs
/// pipeline JS bisa berbeda untuk double, jadi
/// fail-closed). `publicKey` di envelope tidak
/// dipercaya sendiri: ia wajib sama persis byte pin
/// untuk `keyId`-nya, dan verifikasi memakai byte
/// pin, bukan byte envelope.
///
/// Kandidat asset bawaan SENGAJA dikecualikan dari
/// verifier ini oleh fetcher produksi: asset
/// dipercaya dari tanda tangan paket aplikasi,
/// bukan Ed25519 index. Pengecualian itu eksplisit
/// di fetcher + test, bukan pelonggaran diam-diam;
/// kandidat jaringan dan cache tidak pernah
/// dikecualikan.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ed25519_edwards/ed25519_edwards.dart'
    as ed25519;

import '../../core/hutatsu_plugin/hutatsu_plugin.dart';

/// Satu pin kunci publik index: [keyId] yang
/// dinyatakan envelope + [publicKeyBase64] kunci
/// publik Ed25519 32 byte ter-encode base64 kanonik.
class ManagedExtensionsIndexPin {
  const ManagedExtensionsIndexPin({
    required this.keyId,
    required this.publicKeyBase64,
  });

  final String keyId;
  final String publicKeyBase64;
}

/// Pin produksi. KOSONG sampai owner/pipeline
/// publish pertama mengisinya dengan keyId + kunci
/// publik hasil publish sah (hanya kunci publik,
/// tidak pernah kunci privat/API key/account ID).
/// Rotasi kunci = tambah pin baru di sini, publish
/// dengan keyId baru, lalu cabut pin lama sesudah
/// index lama kedaluwarsa; kunci tak dikenal selalu
/// ditolak. Mengisi pin wajib disertai memperbarui
/// test pin produksi yang menjaga kekosongan ini,
/// supaya perubahan pin selalu keputusan sadar.
const List<ManagedExtensionsIndexPin>
managedExtensionsIndexPinnedKeys = [];

const int managedExtensionsSignedIndexSchemaVersion = 2;

enum ManagedExtensionsIndexSignatureReject {
  /// Pin produksi belum diisi owner/pipeline:
  /// tidak ada kunci yang boleh dipercaya.
  pinNotConfigured,

  /// Bukan envelope bertanda tangan (mis. index v1
  /// polos tanpa field envelope).
  unsigned,

  /// keyId envelope tidak ada di pin.
  unknownKey,

  /// publicKey envelope tidak sama persis pin.
  publicKeyMismatch,

  /// Tanda tangan tidak sah untuk byte kanonik.
  badSignature,

  /// Envelope rusak: bukan objek JSON, field
  /// hilang/tak dikenal, base64/ukuran salah,
  /// angka non-int, atau melebihi cap.
  malformedEnvelope,

  /// Kunci JSON duplikat di kedalaman mana pun.
  duplicateKey,

  /// schemaVersion envelope bukan v2.
  badSchemaVersion,
}

class ManagedExtensionsIndexSignatureResult {
  const ManagedExtensionsIndexSignatureResult.ok(
    this.indexRaw, {
    required this.keyId,
  }) : reject = null;
  const ManagedExtensionsIndexSignatureResult.rejected(
    this.reject,
  ) : indexRaw = null,
       keyId = null;

  /// JSON index v1 payload yang lolos verifikasi,
  /// siap parser ketat yang sudah ada. Null bila
  /// ditolak.
  final String? indexRaw;
  final String? keyId;
  final ManagedExtensionsIndexSignatureReject? reject;
  bool get isOk => indexRaw != null;
}

const Set<String> _envelopeFields = {
  'schemaVersion',
  'keyId',
  'publicKey',
  'index',
  'signature',
};

final RegExp _keyIdPattern = RegExp(r'^[A-Za-z0-9._-]{1,64}$');

/// Byte kanonik yang ditandatangani/diverifikasi:
/// JSON [envelopeWithoutSignature] dengan kunci
/// objek terurut di semua kedalaman, tanpa
/// whitespace. Null bila ada nilai yang tidak boleh
/// masuk byte kanonik (angka non-int, kunci bukan
/// string, tipe asing) — fail-closed. Pipeline
/// publish wajib menghasilkan byte yang sama persis.
Uint8List? managedExtensionsIndexCanonicalBytes(
  Map<String, dynamic> envelopeWithoutSignature,
) {
  final buffer = StringBuffer();
  if (!_writeCanonical(envelopeWithoutSignature, buffer)) {
    return null;
  }
  return Uint8List.fromList(utf8.encode(buffer.toString()));
}

bool _writeCanonical(Object? value, StringBuffer out) {
  switch (value) {
    case null:
      out.write('null');
      return true;
    case final bool v:
      out.write(v ? 'true' : 'false');
      return true;
    case final int v:
      out.write(v.toString());
      return true;
    case final String v:
      out.write(jsonEncode(v));
      return true;
    case final List<dynamic> v:
      out.write('[');
      for (var i = 0; i < v.length; i++) {
        if (i > 0) out.write(',');
        if (!_writeCanonical(v[i], out)) return false;
      }
      out.write(']');
      return true;
    case final Map<dynamic, dynamic> v:
      final keys = <String>[];
      for (final key in v.keys) {
        if (key is! String) return false;
        keys.add(key);
      }
      keys.sort();
      out.write('{');
      for (var i = 0; i < keys.length; i++) {
        if (i > 0) out.write(',');
        out.write(jsonEncode(keys[i]));
        out.write(':');
        if (!_writeCanonical(v[keys[i]], out)) return false;
      }
      out.write('}');
      return true;
    default:
      // double dan tipe asing: tolak, jangan tebak
      // enkode kanoniknya.
      return false;
  }
}

Uint8List? _decodeBase64Exact(String raw, int byteLength) {
  Uint8List decoded;
  try {
    decoded = base64Decode(raw);
  } on FormatException {
    return null;
  }
  if (decoded.length != byteLength) return null;
  // Base64 kanonik saja: padding/alfabet longgar
  // yang ter-decode ke byte sama tetap ditolak,
  // supaya satu kunci/tanda tangan satu ejaan.
  if (base64Encode(decoded) != raw) return null;
  return decoded;
}

/// Verifikasi envelope index bertanda tangan
/// terhadap [pins] (bawaan pin produksi). Tidak
/// pernah melempar: semua kegagalan adalah reject
/// tertutup. Payload yang lolos tetap wajib lolos
/// parser index ketat pemanggil (cap, blacklist,
/// field kredensial di payload, kesegaran) —
/// verifier ini hanya membuktikan asal + keutuhan.
ManagedExtensionsIndexSignatureResult
managedExtensionsVerifySignedIndex(
  String raw, {
  List<ManagedExtensionsIndexPin> pins =
      managedExtensionsIndexPinnedKeys,
}) {
  ManagedExtensionsIndexSignatureResult rejected(
    ManagedExtensionsIndexSignatureReject reject,
  ) => ManagedExtensionsIndexSignatureResult.rejected(reject);

  if (pins.isEmpty) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.pinNotConfigured,
    );
  }
  if (raw.length > hutatsuPluginIndexMaxBytes ||
      utf8.encode(raw).length > hutatsuPluginIndexMaxBytes) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.malformedEnvelope,
    );
  }
  final keyScan = hutatsuPluginScanJsonKeys(raw);
  if (keyScan == HutatsuPluginJsonKeyScan.duplicate) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.duplicateKey,
    );
  }
  if (keyScan == HutatsuPluginJsonKeyScan.malformed) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.malformedEnvelope,
    );
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return rejected(
      ManagedExtensionsIndexSignatureReject.malformedEnvelope,
    );
  }
  if (decoded is! Map<String, dynamic>) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.malformedEnvelope,
    );
  }
  // Index polos tanpa field envelope = tak
  // bertanda tangan, dinyatakan apa adanya.
  final hasEnvelopeField = decoded.keys.any(
    (key) =>
        key == 'signature' ||
        key == 'keyId' ||
        key == 'publicKey' ||
        key == 'index',
  );
  if (!hasEnvelopeField) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.unsigned,
    );
  }
  for (final key in decoded.keys) {
    if (!_envelopeFields.contains(key)) {
      return rejected(
        ManagedExtensionsIndexSignatureReject.malformedEnvelope,
      );
    }
  }
  for (final field in _envelopeFields) {
    if (!decoded.containsKey(field)) {
      return rejected(
        field == 'signature'
            ? ManagedExtensionsIndexSignatureReject.unsigned
            : ManagedExtensionsIndexSignatureReject
                  .malformedEnvelope,
      );
    }
  }
  if (decoded['schemaVersion'] is! int ||
      decoded['schemaVersion'] !=
          managedExtensionsSignedIndexSchemaVersion) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.badSchemaVersion,
    );
  }
  final keyId = decoded['keyId'];
  if (keyId is! String || !_keyIdPattern.hasMatch(keyId)) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.malformedEnvelope,
    );
  }
  ManagedExtensionsIndexPin? pin;
  for (final candidate in pins) {
    if (candidate.keyId == keyId) {
      pin = candidate;
      break;
    }
  }
  if (pin == null) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.unknownKey,
    );
  }
  final pinnedKey = _decodeBase64Exact(
    pin.publicKeyBase64,
    ed25519.PublicKeySize,
  );
  if (pinnedKey == null) {
    // Pin rusak di aplikasi sendiri tetap
    // fail-closed, bukan percaya envelope.
    return rejected(
      ManagedExtensionsIndexSignatureReject.pinNotConfigured,
    );
  }
  final publicKeyRaw = decoded['publicKey'];
  final signatureRaw = decoded['signature'];
  final indexPayload = decoded['index'];
  if (publicKeyRaw is! String ||
      signatureRaw is! String ||
      indexPayload is! Map<String, dynamic>) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.malformedEnvelope,
    );
  }
  final envelopeKey = _decodeBase64Exact(
    publicKeyRaw,
    ed25519.PublicKeySize,
  );
  final signature = _decodeBase64Exact(
    signatureRaw,
    ed25519.SignatureSize,
  );
  if (envelopeKey == null || signature == null) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.malformedEnvelope,
    );
  }
  var keyMatches = true;
  for (var i = 0; i < pinnedKey.length; i++) {
    if (envelopeKey[i] != pinnedKey[i]) keyMatches = false;
  }
  if (!keyMatches) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.publicKeyMismatch,
    );
  }
  final unsignedEnvelope = Map<String, dynamic>.of(decoded)
    ..remove('signature');
  final canonical = managedExtensionsIndexCanonicalBytes(
    unsignedEnvelope,
  );
  if (canonical == null) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.malformedEnvelope,
    );
  }
  bool valid;
  try {
    valid = ed25519.verify(
      ed25519.PublicKey(pinnedKey),
      canonical,
      signature,
    );
  } catch (_) {
    valid = false;
  }
  if (!valid) {
    return rejected(
      ManagedExtensionsIndexSignatureReject.badSignature,
    );
  }
  return ManagedExtensionsIndexSignatureResult.ok(
    jsonEncode(indexPayload),
    keyId: keyId,
  );
}
