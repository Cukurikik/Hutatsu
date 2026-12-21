import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:crypto/crypto.dart' as crypto;

import 'backup_payload.dart';

/// Encrypted backup envelope (`hutatsuEncryptedV1`): Argon2id key
/// derivation + XChaCha20-Poly1305 AEAD from package:cryptography.
///
/// Fail-closed by construction:
/// - the gate context defaults to closed (identity unloaded, Kids,
///   incognito, unconfirmed) and is checked before any parsing;
/// - export refuses payloads carrying credential-shaped keys at any
///   depth, so a backup file never becomes a credential carrier;
/// - import only ever returns an unapplied candidate; applying needs
///   a separate fresh-context authorization with a user-confirmed
///   SHA-256 pin of the exact envelope bytes;
/// - salt and nonce are fresh `Random.secure` bytes per export;
/// - the header (format, version, KDF parameters, salt, nonce) is
///   AEAD associated data, so tampering with any of it fails the MAC;
/// - KDF parameters from a file are range-checked before deriving,
///   so a hostile file cannot demand unbounded memory/time, and
///   parameters weaker than the OWASP floor are refused;
/// - errors carry only a reject reason, never payload, password or
///   key material; nothing here logs.
enum EncryptedBackupReject {
  identityNotLoaded,
  incognito,
  notConfirmed,
  weakPassword,
  passwordTooLong,
  payloadTooLarge,
  envelopeTooLarge,
  credentialField,
  malformedEnvelope,
  unsupportedFormat,
  unsupportedVersion,
  weakKdfParameters,
  excessiveKdfParameters,
  authenticationFailed,
  malformedPlaintext,
  pinMismatch,
}

class EncryptedBackupException implements Exception {
  const EncryptedBackupException(this.reason);
  final EncryptedBackupReject reason;
  @override
  String toString() => 'EncryptedBackupException(${reason.name})';
}

/// Gate context. Every default is the closed value; callers must
/// positively establish identity, non-incognito and an explicit
/// user confirmation for this operation. No age gate: any loaded
/// profile may back up (owner removed the age gate 20 Dec).
class EncryptedBackupContext {
  const EncryptedBackupContext({
    this.identityLoaded = false,
    this.incognito = true,
    this.userConfirmed = false,
  });
  final bool identityLoaded;
  final bool incognito;
  final bool userConfirmed;
}

/// A decrypted import candidate. Holding one applies nothing; the
/// host must show [sha256Hex] to the user and call
/// [EncryptedBackup.authorizeApply] with a fresh context and the
/// user-confirmed pin before restoring anything.
class DecryptedBackupCandidate {
  const DecryptedBackupCandidate({
    required this.payload,
    required this.sha256Hex,
    required this.envelopeBytes,
  });
  final Map<String, dynamic> payload;
  final String sha256Hex;
  final int envelopeBytes;
}

class EncryptedBackup {
  const EncryptedBackup();

  static const String format = 'hutatsuEncryptedV1';
  static const int version = 1;
  static const String kdfAlgorithm = 'argon2id';
  static const String cipherAlgorithm = 'xchacha20-poly1305';

  /// OWASP floor for Argon2id (19 MiB, 2 iterations, parallelism 1).
  static const int kdfMemoryKiB = 19456;
  static const int kdfIterations = 2;
  static const int kdfParallelism = 1;
  static const int _kdfMaxMemoryKiB = 262144; // 256 MiB import cap
  static const int _kdfMaxIterations = 10;
  static const int _kdfMaxParallelism = 4;
  static const int _saltBytes = 16;
  static const int _nonceBytes = 24; // XChaCha20 nonce
  static const int _macBytes = 16; // Poly1305 tag
  static const int _keyBytes = 32;
  static const int maxPlaintextBytes = 32 * 1024 * 1024;
  static const int maxEnvelopeBytes = 48 * 1024 * 1024;
  static const int minPasswordBytes = 8;
  static const int maxPasswordBytes = 1024;

  static const Set<String> _envelopeKeys = {
    'format',
    'version',
    'kdf',
    'cipher',
    'salt',
    'nonce',
    'ciphertext',
    'mac',
  };
  static const Set<String> _kdfKeys = {
    'algorithm',
    'memoryKiB',
    'iterations',
    'parallelism',
  };

  static const List<String> _credentialNeedles = [
    'password',
    'passwd',
    'secret',
    'token',
    'apikey',
    'authorization',
    'cookie',
    'privatekey',
    'credential',
    'sessionid',
    'refreshtoken',
    'accesstoken',
  ];
  static const Set<String> _credentialExact = {'auth', 'pin', 'otp'};

  void _gate(EncryptedBackupContext context) {
    if (!context.identityLoaded) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.identityNotLoaded,
      );
    }
    if (context.incognito) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.incognito,
      );
    }
    if (!context.userConfirmed) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.notConfirmed,
      );
    }
  }

  /// Throws [EncryptedBackupException] when [context] is closed.
  /// Hosts call this BEFORE building a payload or prompting for a
  /// password, so a Kids/incognito/unloaded-identity refusal never
  /// touches backup data at all. [export]/[importCandidate] re-check.
  void ensureGateOpen(EncryptedBackupContext context) => _gate(context);

  /// SHA-256 hex of exact envelope [bytes] — the pin shown to the
  /// user after export and confirmed by them before apply.
  static String sha256Hex(List<int> bytes) =>
      crypto.sha256.convert(bytes).toString();

  /// Envelope bytes as text in any encoding a re-save can
  /// produce (UTF-8, UTF-8 BOM, UTF-16LE/BE+BOM). The pin
  /// and AEAD associated data never depend on this text:
  /// the pin hashes the exact input bytes and the AAD is
  /// rebuilt from parsed fields, so transcoding the file
  /// cannot weaken either check.
  static String _envelopeText(List<int> bytes) {
    final text = decodeBackupBytes(bytes);
    return text.startsWith('\uFEFF') ? text.substring(1) : text;
  }

  /// Header sniff only: true when [bytes] parse as a JSON object
  /// whose `format` is this envelope. Used by the host to route a
  /// picked file to the encrypted flow vs the legacy plaintext flow;
  /// it grants nothing — [importCandidate] re-validates everything
  /// behind the gate. Oversized or unparseable input is not ours.
  static bool looksLikeEncryptedEnvelope(List<int> bytes) {
    if (bytes.length > maxEnvelopeBytes) return false;
    try {
      // A Windows editor re-save (UTF-16LE/BE+BOM, or UTF-8
      // BOM) must still route here: sniffing raw UTF-8 sent
      // a good encrypted backup to the legacy plaintext
      // restore, which then failed it as not-a-backup.
      final decoded = jsonDecode(_envelopeText(bytes));
      return decoded is Map && decoded['format'] == format;
    } catch (_) {
      return false;
    }
  }

  static bool _isCredentialKey(String key) {
    final normalized = key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return _credentialExact.contains(normalized) ||
        _credentialNeedles.any(normalized.contains);
  }

  /// Source-side cleaning for export: returns a deep copy of
  /// [payload] with every credential-shaped key removed (any depth)
  /// plus how many keys were removed, so the host can tell the user
  /// credentials were excluded rather than silently carried. This
  /// never loosens the scan: [export] still rejects anything that
  /// slips through, and import still rejects foreign payloads.
  static (Map<String, dynamic>, int) stripCredentialFields(
    Map<String, dynamic> payload,
  ) {
    var removed = 0;
    Object? clean(Object? node, int depth) {
      if (depth > 64) {
        throw const EncryptedBackupException(
          EncryptedBackupReject.malformedPlaintext,
        );
      }
      if (node is Map) {
        final out = <String, dynamic>{};
        for (final entry in node.entries) {
          final key = entry.key;
          if (key is! String) {
            throw const EncryptedBackupException(
              EncryptedBackupReject.malformedPlaintext,
            );
          }
          if (_isCredentialKey(key)) {
            removed++;
            continue;
          }
          out[key] = clean(entry.value, depth + 1);
        }
        return out;
      }
      if (node is List) {
        return [for (final item in node) clean(item, depth + 1)];
      }
      return node;
    }

    final cleaned = clean(payload, 0) as Map<String, dynamic>;
    return (cleaned, removed);
  }

  List<int> _passwordBytes(String password) {
    final bytes = utf8.encode(password);
    if (bytes.length < minPasswordBytes ||
        password.trim().isEmpty) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.weakPassword,
      );
    }
    if (bytes.length > maxPasswordBytes) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.passwordTooLong,
      );
    }
    return bytes;
  }

  /// Recursive credential scan over maps/lists. Keys are normalized
  /// to lowercase alphanumerics so `api_key`, `apiKey` and
  /// `API-KEY` all match. Values are never inspected or reported.
  void _rejectCredentials(Object? node, int depth) {
    if (depth > 64) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.malformedPlaintext,
      );
    }
    if (node is Map) {
      for (final entry in node.entries) {
        final key = entry.key;
        if (key is! String) {
          throw const EncryptedBackupException(
            EncryptedBackupReject.malformedPlaintext,
          );
        }
        if (_isCredentialKey(key)) {
          throw const EncryptedBackupException(
            EncryptedBackupReject.credentialField,
          );
        }
        _rejectCredentials(entry.value, depth + 1);
      }
    } else if (node is List) {
      for (final item in node) {
        _rejectCredentials(item, depth + 1);
      }
    }
  }

  List<int> _associatedData({
    required int memoryKiB,
    required int iterations,
    required int parallelism,
    required String saltB64,
    required String nonceB64,
  }) =>
      utf8.encode(
        '$format|$version|$kdfAlgorithm|$memoryKiB|$iterations|'
        '$parallelism|$cipherAlgorithm|$saltB64|$nonceB64',
      );

  Future<SecretKey> _deriveKey(
    List<int> passwordBytes,
    List<int> salt, {
    required int memoryKiB,
    required int iterations,
    required int parallelism,
  }) {
    final kdf = Argon2id(
      parallelism: parallelism,
      memory: memoryKiB,
      iterations: iterations,
      hashLength: _keyBytes,
    );
    return kdf.deriveKey(
      secretKey: SecretKey(passwordBytes),
      nonce: salt,
    );
  }

  /// Encrypts [payload] into envelope bytes. The payload must be a
  /// JSON object without credential-shaped keys; the password is
  /// used only for derivation and never stored or logged.
  Future<Uint8List> export(
    Map<String, dynamic> payload, {
    required String password,
    required EncryptedBackupContext context,
  }) async {
    _gate(context);
    _rejectCredentials(payload, 0);
    final List<int> plaintext;
    try {
      plaintext = utf8.encode(jsonEncode(payload));
    } catch (_) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.malformedPlaintext,
      );
    }
    if (plaintext.length > maxPlaintextBytes) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.payloadTooLarge,
      );
    }
    final passwordBytes = _passwordBytes(password);
    final random = Random.secure();
    final salt = List<int>.generate(_saltBytes, (_) => random.nextInt(256));
    final nonce =
        List<int>.generate(_nonceBytes, (_) => random.nextInt(256));
    final saltB64 = base64Encode(salt);
    final nonceB64 = base64Encode(nonce);
    final SecretKey key;
    try {
      key = await _deriveKey(
        passwordBytes,
        salt,
        memoryKiB: kdfMemoryKiB,
        iterations: kdfIterations,
        parallelism: kdfParallelism,
      );
    } finally {
      passwordBytes.fillRange(0, passwordBytes.length, 0);
    }
    try {
      final box = await Xchacha20.poly1305Aead().encrypt(
        plaintext,
        secretKey: key,
        nonce: nonce,
        aad: _associatedData(
          memoryKiB: kdfMemoryKiB,
          iterations: kdfIterations,
          parallelism: kdfParallelism,
          saltB64: saltB64,
          nonceB64: nonceB64,
        ),
      );
      final envelope = <String, dynamic>{
        'format': format,
        'version': version,
        'kdf': <String, dynamic>{
          'algorithm': kdfAlgorithm,
          'memoryKiB': kdfMemoryKiB,
          'iterations': kdfIterations,
          'parallelism': kdfParallelism,
        },
        'cipher': cipherAlgorithm,
        'salt': saltB64,
        'nonce': nonceB64,
        'ciphertext': base64Encode(box.cipherText),
        'mac': base64Encode(box.mac.bytes),
      };
      final bytes = utf8.encode(jsonEncode(envelope));
      if (bytes.length > maxEnvelopeBytes) {
        throw const EncryptedBackupException(
          EncryptedBackupReject.envelopeTooLarge,
        );
      }
      return Uint8List.fromList(bytes);
    } finally {
      key.destroy();
    }
  }

  List<int> _decodeField(Object? value, int expectedBytes) {
    if (value is! String) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.malformedEnvelope,
      );
    }
    final List<int> decoded;
    try {
      decoded = base64Decode(value);
    } catch (_) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.malformedEnvelope,
      );
    }
    // Canonical base64 only: re-encoding must reproduce the input,
    // so alternate spellings of the same bytes are refused.
    if (base64Encode(decoded) != value) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.malformedEnvelope,
      );
    }
    if (expectedBytes >= 0 && decoded.length != expectedBytes) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.malformedEnvelope,
      );
    }
    return decoded;
  }

  /// Decrypts [envelopeBytes] into an unapplied candidate. Wrong
  /// password and tampered bytes are indistinguishable
  /// ([EncryptedBackupReject.authenticationFailed]).
  Future<DecryptedBackupCandidate> importCandidate(
    List<int> envelopeBytes, {
    required String password,
    required EncryptedBackupContext context,
  }) async {
    _gate(context);
    if (envelopeBytes.length > maxEnvelopeBytes) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.envelopeTooLarge,
      );
    }
    final String envelopeText;
    final Object? decoded;
    try {
      envelopeText = _envelopeText(envelopeBytes);
      decoded = jsonDecode(envelopeText);
    } catch (_) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.malformedEnvelope,
      );
    }
    if (decoded is! Map<String, dynamic> ||
        decoded.keys.toSet().length != _envelopeKeys.length ||
        !decoded.keys.toSet().containsAll(_envelopeKeys)) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.malformedEnvelope,
      );
    }
    // Duplicate keys: jsonDecode keeps the last, other parsers may
    // keep the first. Base64 values cannot contain a quote, so a
    // raw count of each key spelling is exact for this envelope.
    final rawText = envelopeText;
    for (final key in [..._envelopeKeys, ..._kdfKeys]) {
      if ('"$key"'.allMatches(rawText).length != 1) {
        throw const EncryptedBackupException(
          EncryptedBackupReject.malformedEnvelope,
        );
      }
    }
    if (decoded['format'] != format) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.unsupportedFormat,
      );
    }
    if (decoded['version'] != version) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.unsupportedVersion,
      );
    }
    if (decoded['cipher'] != cipherAlgorithm) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.unsupportedFormat,
      );
    }
    final kdf = decoded['kdf'];
    if (kdf is! Map<String, dynamic> ||
        kdf.keys.toSet().length != _kdfKeys.length ||
        !kdf.keys.toSet().containsAll(_kdfKeys) ||
        kdf['algorithm'] != kdfAlgorithm) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.malformedEnvelope,
      );
    }
    final memoryKiB = kdf['memoryKiB'];
    final iterations = kdf['iterations'];
    final parallelism = kdf['parallelism'];
    if (memoryKiB is! int || iterations is! int || parallelism is! int) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.malformedEnvelope,
      );
    }
    if (memoryKiB < kdfMemoryKiB ||
        iterations < kdfIterations ||
        parallelism < kdfParallelism) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.weakKdfParameters,
      );
    }
    if (memoryKiB > _kdfMaxMemoryKiB ||
        iterations > _kdfMaxIterations ||
        parallelism > _kdfMaxParallelism) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.excessiveKdfParameters,
      );
    }
    final salt = _decodeField(decoded['salt'], _saltBytes);
    final nonce = _decodeField(decoded['nonce'], _nonceBytes);
    final mac = _decodeField(decoded['mac'], _macBytes);
    final cipherText = _decodeField(decoded['ciphertext'], -1);
    if (cipherText.length > maxPlaintextBytes) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.payloadTooLarge,
      );
    }
    final passwordBytes = _passwordBytes(password);
    final SecretKey key;
    try {
      key = await _deriveKey(
        passwordBytes,
        salt,
        memoryKiB: memoryKiB,
        iterations: iterations,
        parallelism: parallelism,
      );
    } finally {
      passwordBytes.fillRange(0, passwordBytes.length, 0);
    }
    final List<int> plaintext;
    try {
      plaintext = await Xchacha20.poly1305Aead().decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
        aad: _associatedData(
          memoryKiB: memoryKiB,
          iterations: iterations,
          parallelism: parallelism,
          saltB64: decoded['salt'] as String,
          nonceB64: decoded['nonce'] as String,
        ),
      );
    } on SecretBoxAuthenticationError {
      throw const EncryptedBackupException(
        EncryptedBackupReject.authenticationFailed,
      );
    } finally {
      key.destroy();
    }
    final Object? payload;
    try {
      payload = jsonDecode(utf8.decode(plaintext));
    } catch (_) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.malformedPlaintext,
      );
    }
    if (payload is! Map<String, dynamic>) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.malformedPlaintext,
      );
    }
    // Defense in depth: a foreign producer must not smuggle
    // credentials past the export-side scan.
    _rejectCredentials(payload, 0);
    return DecryptedBackupCandidate(
      payload: payload,
      sha256Hex: crypto.sha256.convert(envelopeBytes).toString(),
      envelopeBytes: envelopeBytes.length,
    );
  }

  /// Authorizes applying [candidate] only under a fresh gate
  /// context and the exact SHA-256 pin the user confirmed. Returns
  /// the payload to restore; throws otherwise. This is the only
  /// path from candidate to apply, and it installs nothing itself.
  Map<String, dynamic> authorizeApply(
    DecryptedBackupCandidate candidate, {
    required EncryptedBackupContext freshContext,
    required String userConfirmedSha256Hex,
  }) {
    _gate(freshContext);
    final pin = userConfirmedSha256Hex.trim().toLowerCase();
    if (pin.length != 64 ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(pin) ||
        pin != candidate.sha256Hex) {
      throw const EncryptedBackupException(
        EncryptedBackupReject.pinMismatch,
      );
    }
    return candidate.payload;
  }
}
