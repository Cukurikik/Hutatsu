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
/// - the gate context defaults to closed (identity unloaded,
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
    // Fused key family (siklus 41 audit, same root as the
    // portable scrub review-38 jarum): a map key
    // `licensekey`/`hmac_key` (normalized `hmackey`) was
    // neither stripped nor rejected. Innocent fused words
    // (`monkey`, `keyboard`, `hockey`) contain no needle.
    'licensekey',
    'sshkey',
    'gpgkey',
    'pgpkey',
    'servicekey',
    'consumerkey',
    'webhookkey',
    'sharedkey',
    'rootkey',
    'adminkey',
    'devicekey',
    'backupkey',
    'recoverykey',
    'vaultkey',
    'appkey',
    'serverkey',
    'masterkey',
    'clientkey',
    'signingkey',
    'encryptionkey',
    'accesskey',
    'refreshkey',
    'hmackey',
    'tlskey',
    // Siklus42 (review silang 41 jarum): `auth` is
    // exact-only and `sessionid` does not cover the fused
    // `authkey`/`sessionkey` map keys, which leaked.
    'authkey',
    'sessionkey',
    'secretkey',
    // Siklus54 (review silang 53 jarum 1, decided
    // written): `passkey` is credential material
    // (WebAuthn), judged on both layers; innocent
    // pair words (`monkey123`, `hotkey123`) contain
    // no needle and stand.
    'passkey',
    // Siklus56 (keputusan tertulis, simetris portable):
    // `keychain` penyimpan kredensial, judge.
    'keychain',
    // Siklus57 (keputusan tertulis, simetris
    // portable): passcode/passphrase/totp materi
    // kredensial.
    'passcode',
    'passphrase',
    'totp',
  ];
  // Siklus44 audit: `jwt`/`pwd`/`bearer` were judged
  // by the portable scrub but not here - same
  // cross-layer gap class as siklus43 `tokenx`.
  static const Set<String> _credentialExact = {
    'auth',
    'pin',
    'otp',
    'jwt',
    'pwd',
    'bearer',
  };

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
  /// password, so an incognito/unloaded-identity refusal never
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


  // Siklus55 (review silang 54 jarum 1): fold every
  // spelling a normalising receiver reads as the
  // plain name - JSON unicode escapes, fullwidth,
  // homoglyph confusables (Cyrillic/Greek),
  // mathematical/circled letters, circled/
  // superscript digits - and drop format marks
  // (ZWNJ/ZWJ/bidi/VS/tag/combining) that carry no
  // name identity. Judging below is unchanged, so
  // innocent folded names stand by the same rules.
  static String _foldCredentialSpelling(String name) {
    var text = name;
    // Siklus56: escape varian yang sama dibaca penerima
    // yang men-decode - \\u{74}, \\U00000074, entitas
    // HTML &#116;/&#x74; - di-decode di pintu yang sama.
    for (var pass = 0; pass < 3; pass++) {
      // Siklus57: escape lain yang dibaca penerima -
      // \x74, CSS \74<spasi>, oktal \164 - di pintu
      // yang sama. CSS (terminator spasi) sebelum
      // oktal: \164<spasi> adalah CSS, \164oken oktal.
      var next = text.replaceAllMapped(
        RegExp(r'\\x([0-9A-Fa-f]{2})'),
        (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
      );
      // Siklus58: CSS 6 digit tanpa terminator
      // (\000074oken) dan CSS pendek tanpa terminator
      // (\74oken, \6fken) dibaca penerima CSS yang
      // sama; dua lapis (\5c 74oken -> \74oken)
      // ter-decode oleh loop pass yang sama.
      next = next.replaceAllMapped(
        RegExp(r'\\([0-9A-Fa-f]{6})(?![0-9A-Fa-f])'),
        (m) {
          final c = int.parse(m.group(1)!, radix: 16);
          return c <= 0x10FFFF ? String.fromCharCode(c) : ' ';
        },
      );
      // Siklus58: CSS 6 digit tanpa terminator
      // (\000074oken) dan CSS pendek tanpa terminator
      // (\74oken, \6fken) dibaca penerima CSS yang
      // sama; dua lapis (\5c 74oken -> \74oken)
      // ter-decode oleh loop pass yang sama.
      next = next.replaceAllMapped(
        RegExp(r'\\([0-9A-Fa-f]{6})(?![0-9A-Fa-f])'),
        (m) {
          final c = int.parse(m.group(1)!, radix: 16);
          return c <= 0x10FFFF ? String.fromCharCode(c) : ' ';
        },
      );
      next = next.replaceAllMapped(
        RegExp(r'\\([0-9A-Fa-f]{1,6})[ \t]'),
        (m) {
          final c = int.parse(m.group(1)!, radix: 16);
          return c <= 0x10FFFF ? String.fromCharCode(c) : ' ';
        },
      );
      next = next.replaceAllMapped(
        RegExp(r'\\([0-3][0-7]{2})(?![0-9])'),
        (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 8)),
      );
      next = next.replaceAllMapped(
        RegExp(r'\\([0-9A-Fa-f]{1,2})(?![0-9A-Fa-f \t])'),
        (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
      );
      next = next.replaceAllMapped(
        RegExp(r'\\([0-9A-Fa-f]{1,2})(?![0-9A-Fa-f \t])'),
        (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
      );
      next = next.replaceAllMapped(
        RegExp(r'\\u\{([0-9A-Fa-f]{1,6})\}'),
        (m) {
          final c = int.parse(m.group(1)!, radix: 16);
          return c <= 0x10FFFF ? String.fromCharCode(c) : ' ';
        },
      );
      next = next.replaceAllMapped(
        RegExp(r'\\U([0-9A-Fa-f]{8})'),
        (m) {
          final c = int.parse(m.group(1)!, radix: 16);
          return c <= 0x10FFFF ? String.fromCharCode(c) : ' ';
        },
      );
      next = next.replaceAllMapped(
        RegExp(r'&#(?:[xX]([0-9A-Fa-f]{1,6})|([0-9]{1,7}));'),
        (m) {
          final c = m.group(1) != null
              ? int.parse(m.group(1)!, radix: 16)
              : int.parse(m.group(2)!);
          return c <= 0x10FFFF ? String.fromCharCode(c) : ' ';
        },
      );
      next = next.replaceAllMapped(
        RegExp(r'\\u([0-9A-Fa-f]{4})'),
        (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
      );
      if (next == text) break;
      text = next;
    }
    final out = StringBuffer();
    for (final c in text.runes) {
      if ((c >= 0x0300 && c <= 0x036F) ||
          c == 0x061C ||
          c == 0x180E ||
          (c >= 0x200B && c <= 0x200F) ||
          (c >= 0x202A && c <= 0x202E) ||
          (c >= 0x2060 && c <= 0x2064) ||
          (c >= 0x2066 && c <= 0x206F) ||
          c == 0xFEFF ||
          c == 0x00AD ||
          (c >= 0xFE00 && c <= 0xFE0F) ||
          c == 0xE0001 ||
          (c >= 0xE0020 && c <= 0xE007F) ||
          // Siklus56: VS supplement, Mongolian FVS,
          // interlinear annotation, combining enclosing
          // (keycap) - format tanpa identitas nama.
          (c >= 0xE0100 && c <= 0xE01EF) ||
          (c >= 0x180B && c <= 0x180D) ||
          (c >= 0xFFF9 && c <= 0xFFFB) ||
          (c >= 0x20D0 && c <= 0x20F0)) {
        continue;
      }
      // Siklus58: lipatan banyak huruf - sharp-s
      // (pass-word ejaan Jerman), ligatur ff/fi/fl/
      // ffi/ffl/st, ae/oe; innocent profile/pasta/
      // office berdiri oleh judging yang sama.
      final multi = const {
        0x00DF: 'ss', 0x1E9E: 'ss',
        0x00E6: 'ae', 0x00C6: 'ae',
        0x0153: 'oe', 0x0152: 'oe',
        0xFB00: 'ff', 0xFB01: 'fi', 0xFB02: 'fl',
        0xFB03: 'ffi', 0xFB04: 'ffl', 0xFB05: 'st',
        0xFB06: 'st',
      }[c];
      if (multi != null) {
        out.write(multi);
        continue;
      }
      final confusable = _confusableFold[c];
      if (confusable != null) {
        out.writeCharCode(confusable);
        continue;
      }
      if (c >= 0xFF01 && c <= 0xFF5E) {
        out.writeCharCode(c - 0xFEE0);
        continue;
      }
      // Siklus57: parenthesized/squared/regional
      // indicator letters membawa hurufnya.
      if (c >= 0x249C && c <= 0x24B5) {
        out.writeCharCode(0x61 + c - 0x249C);
        continue;
      }
      if (c >= 0x1F1E6 && c <= 0x1F1FF) {
        out.writeCharCode(0x41 + c - 0x1F1E6);
        continue;
      }
      if (c >= 0x1F130 && c <= 0x1F149) {
        out.writeCharCode(0x41 + c - 0x1F130);
        continue;
      }
      if (c >= 0x1F170 && c <= 0x1F189) {
        out.writeCharCode(0x41 + c - 0x1F170);
        continue;
      }
      if (c >= 0x24B6 && c <= 0x24CF) {
        out.writeCharCode(0x41 + c - 0x24B6);
        continue;
      }
      if (c >= 0x24D0 && c <= 0x24E9) {
        out.writeCharCode(0x61 + c - 0x24D0);
        continue;
      }
      if (c >= 0x2460 && c <= 0x2468) {
        out.writeCharCode(0x31 + c - 0x2460);
        continue;
      }
      if (c == 0x24EA || c == 0x2070) {
        out.writeCharCode(0x30);
        continue;
      }
      if (c == 0x00B9 || c == 0x00B2 || c == 0x00B3) {
        out.writeCharCode(c == 0x00B9 ? 0x31 : (c == 0x00B2 ? 0x32 : 0x33));
        continue;
      }
      if (c >= 0x2074 && c <= 0x2079) {
        out.writeCharCode(0x34 + c - 0x2074);
        continue;
      }
      if (c >= 0x2080 && c <= 0x2089) {
        out.writeCharCode(0x30 + c - 0x2080);
        continue;
      }
      var math = -1;
      for (final base in const [
        0x1D400, 0x1D434, 0x1D468, 0x1D49C, 0x1D4D0,
        0x1D504, 0x1D538, 0x1D56C, 0x1D5A0, 0x1D5D4,
        0x1D608, 0x1D63C, 0x1D670,
      ]) {
        if (c >= base && c < base + 52) {
          final offset = c - base;
          math = offset < 26 ? 0x41 + offset : 0x61 + offset - 26;
        }
      }
      if (c >= 0x1D7CE && c <= 0x1D7FF) {
        math = 0x30 + (c - 0x1D7CE) % 10;
      }
      out.writeCharCode(math >= 0 ? math : c);
    }
    return out.toString();
  }

  // Homoglyph letters a receiver (or a reader)
  // reads as the Latin letter: Cyrillic and Greek
  // lookalikes of the letters credential names use.
  static const Map<int, int> _confusableFold = {
    0x0430: 0x61, 0x0435: 0x65, 0x043E: 0x6F, 0x0440: 0x70,
    0x0441: 0x63, 0x0443: 0x79, 0x0445: 0x78, 0x0456: 0x69,
    0x0458: 0x6A, 0x0455: 0x73, 0x04BB: 0x68, 0x043A: 0x6B,
    0x043C: 0x6D, 0x043D: 0x68, 0x0442: 0x74, 0x0432: 0x62,
    0x0410: 0x41, 0x0412: 0x42, 0x0415: 0x45, 0x041A: 0x4B,
    0x041C: 0x4D, 0x041D: 0x48, 0x041E: 0x4F, 0x0420: 0x50,
    0x0421: 0x43, 0x0422: 0x54, 0x0425: 0x58, 0x0406: 0x49,
    0x0408: 0x4A, 0x0405: 0x53, 0x04BA: 0x48,
    0x03B1: 0x61, 0x03B5: 0x65, 0x03B9: 0x69, 0x03BA: 0x6B,
    0x03BD: 0x76, 0x03BF: 0x6F, 0x03C1: 0x70, 0x03C4: 0x74,
    0x03C5: 0x75, 0x03C7: 0x78, 0x03C9: 0x77, 0x03B3: 0x79,
    0x03BC: 0x75, 0x03C0: 0x6E,
    0x0391: 0x41, 0x0392: 0x42, 0x0395: 0x45, 0x0397: 0x48,
    0x0399: 0x49, 0x039A: 0x4B, 0x039C: 0x4D, 0x039D: 0x4E,
    0x039F: 0x4F, 0x03A1: 0x50, 0x03A4: 0x54, 0x03A7: 0x58,
    0x0396: 0x5A,
    0x0251: 0x61, 0x0261: 0x67, 0x2113: 0x6C,
    // Siklus56: small caps, Cherokee dan Armenian
    // lookalike huruf nama kredensial.
    0x1D00: 0x61, 0x0299: 0x62, 0x1D04: 0x63,
    0x1D05: 0x64, 0x1D07: 0x65, 0xA730: 0x66,
    0x0262: 0x67, 0x029C: 0x68, 0x026A: 0x69,
    0x1D0A: 0x6A, 0x1D0B: 0x6B, 0x029F: 0x6C,
    0x1D0D: 0x6D, 0x0274: 0x6E, 0x1D0F: 0x6F,
    0x1D18: 0x70, 0xA7AF: 0x71, 0x0280: 0x72,
    0xA731: 0x73, 0x1D1B: 0x74, 0x1D1C: 0x75,
    0x1D20: 0x76, 0x1D21: 0x77, 0x028F: 0x79,
    0x1D22: 0x7A, 0x1D2C: 0x41,
    0x13AA: 0x41, 0x13F4: 0x42, 0x13DF: 0x43,
    0x13AC: 0x45, 0x13BB: 0x48, 0x13A2: 0x49,
    0x13AB: 0x4A, 0x13E6: 0x4B, 0x13B7: 0x4D,
    0x13BE: 0x4F, 0x13E2: 0x50, 0x13DA: 0x53,
    0x13D6: 0x54, 0x13D9: 0x56, 0x13B3: 0x57,
    0x13A9: 0x59, 0x13C3: 0x5A,
    0x0585: 0x6F, 0x0578: 0x6E, 0x0561: 0x61,
    0x057D: 0x75, 0x0580: 0x72, 0x057F: 0x74,
    0x0565: 0x65, 0x0573: 0x63, 0x057A: 0x70,
    0x0571: 0x64, 0x057B: 0x6A, 0x0570: 0x68,
    // Siklus57: modifier letter + long s lookalike
    // huruf nama kredensial.
    0x1D43: 0x61, 0x1D47: 0x62, 0x1D9C: 0x63,
    0x1D48: 0x64, 0x1D49: 0x65, 0x1D4F: 0x6B,
    0x02E1: 0x6C, 0x1D50: 0x6D, 0x207F: 0x6E,
    0x1D52: 0x6F, 0x1D56: 0x70, 0x02B3: 0x72,
    0x02E2: 0x73, 0x1D57: 0x74, 0x1D58: 0x75,
    0x2C7D: 0x76, 0x02B7: 0x77, 0x02E3: 0x78,
    0x02B8: 0x79, 0x017F: 0x73,
    // Siklus58: Deseret/Osage/Georgian (kapital +
    // kecil + Mtavruli/Nuskhuri) dan huruf Latin-1
    // beraksen dilipat ke huruf dasarnya; innocent
    // Georgian tema berdiri oleh judging yang sama.
    0x10400: 0x69, 0x10401: 0x65, 0x10402: 0x61, 0x10403: 0x61,
    0x10404: 0x6F, 0x10405: 0x75, 0x10406: 0x69, 0x10407: 0x65,
    0x10408: 0x61, 0x10409: 0x61, 0x1040A: 0x6F, 0x1040B: 0x75,
    0x1040C: 0x61, 0x1040D: 0x6F, 0x1040E: 0x77, 0x1040F: 0x79,
    0x10410: 0x68, 0x10411: 0x70, 0x10412: 0x62, 0x10413: 0x74,
    0x10414: 0x64, 0x10415: 0x63, 0x10416: 0x6A, 0x10417: 0x6B,
    0x10418: 0x67, 0x10419: 0x66, 0x1041A: 0x76, 0x1041B: 0x64,
    0x1041C: 0x74, 0x1041D: 0x73, 0x1041E: 0x7A, 0x1041F: 0x73,
    0x10420: 0x7A, 0x10421: 0x72, 0x10422: 0x6C, 0x10423: 0x6D,
    0x10424: 0x6E, 0x10425: 0x6E, 0x10426: 0x6F, 0x10427: 0x75,
    0x10428: 0x69, 0x10429: 0x65, 0x1042A: 0x61, 0x1042B: 0x61,
    0x1042C: 0x6F, 0x1042D: 0x75, 0x1042E: 0x69, 0x1042F: 0x65,
    0x10430: 0x61, 0x10431: 0x61, 0x10432: 0x6F, 0x10433: 0x75,
    0x10434: 0x61, 0x10435: 0x6F, 0x10436: 0x77, 0x10437: 0x79,
    0x10438: 0x68, 0x10439: 0x70, 0x1043A: 0x62, 0x1043B: 0x74,
    0x1043C: 0x64, 0x1043D: 0x63, 0x1043E: 0x6A, 0x1043F: 0x6B,
    0x10440: 0x67, 0x10441: 0x66, 0x10442: 0x76, 0x10443: 0x64,
    0x10444: 0x74, 0x10445: 0x73, 0x10446: 0x7A, 0x10447: 0x73,
    0x10448: 0x7A, 0x10449: 0x72, 0x1044A: 0x6C, 0x1044B: 0x6D,
    0x1044C: 0x6E, 0x1044D: 0x6E, 0x1044E: 0x6F, 0x1044F: 0x75,
    0x104B0: 0x61, 0x104B1: 0x61, 0x104B2: 0x61, 0x104B3: 0x61,
    0x104B4: 0x62, 0x104B5: 0x63, 0x104B6: 0x63, 0x104B7: 0x65,
    0x104B8: 0x65, 0x104B9: 0x68, 0x104BA: 0x68, 0x104BB: 0x69,
    0x104BC: 0x6B, 0x104BD: 0x6B, 0x104BE: 0x6B, 0x104BF: 0x6C,
    0x104C0: 0x6D, 0x104C1: 0x6E, 0x104C2: 0x6F, 0x104C3: 0x6F,
    0x104C4: 0x70, 0x104C5: 0x70, 0x104C6: 0x73, 0x104C7: 0x73,
    0x104C8: 0x74, 0x104C9: 0x74, 0x104CA: 0x74, 0x104CB: 0x74,
    0x104CC: 0x74, 0x104CD: 0x64, 0x104CE: 0x75, 0x104CF: 0x77,
    0x104D0: 0x6B, 0x104D1: 0x67, 0x104D2: 0x7A, 0x104D3: 0x7A,
    0x104D8: 0x61, 0x104D9: 0x61, 0x104DA: 0x61, 0x104DB: 0x61,
    0x104DC: 0x62, 0x104DD: 0x63, 0x104DE: 0x63, 0x104DF: 0x65,
    0x104E0: 0x65, 0x104E1: 0x68, 0x104E2: 0x68, 0x104E3: 0x69,
    0x104E4: 0x6B, 0x104E5: 0x6B, 0x104E6: 0x6B, 0x104E7: 0x6C,
    0x104E8: 0x6D, 0x104E9: 0x6E, 0x104EA: 0x6F, 0x104EB: 0x6F,
    0x104EC: 0x70, 0x104ED: 0x70, 0x104EE: 0x73, 0x104EF: 0x73,
    0x104F0: 0x74, 0x104F1: 0x74, 0x104F2: 0x74, 0x104F3: 0x74,
    0x104F4: 0x74, 0x104F5: 0x64, 0x104F6: 0x75, 0x104F7: 0x77,
    0x104F8: 0x6B, 0x104F9: 0x67, 0x104FA: 0x7A, 0x104FB: 0x7A,
    0x10A0: 0x61, 0x10A1: 0x62, 0x10A2: 0x67, 0x10A3: 0x64,
    0x10A4: 0x65, 0x10A5: 0x76, 0x10A6: 0x7A, 0x10A7: 0x74,
    0x10A8: 0x69, 0x10A9: 0x6B, 0x10AA: 0x6C, 0x10AB: 0x6D,
    0x10AC: 0x6E, 0x10AD: 0x6F, 0x10AE: 0x70, 0x10AF: 0x7A,
    0x10B0: 0x72, 0x10B1: 0x73, 0x10B2: 0x74, 0x10B3: 0x75,
    0x10B4: 0x70, 0x10B5: 0x6B, 0x10B6: 0x67, 0x10B7: 0x71,
    0x10B8: 0x73, 0x10B9: 0x63, 0x10BA: 0x63, 0x10BB: 0x6A,
    0x10BC: 0x63, 0x10BD: 0x63, 0x10BE: 0x78, 0x10BF: 0x6A,
    0x10C0: 0x68, 0x10C1: 0x68, 0x10C2: 0x69, 0x10C3: 0x77,
    0x10C4: 0x68, 0x10C5: 0x6F, 0x10D0: 0x61, 0x10D1: 0x62,
    0x10D2: 0x67, 0x10D3: 0x64, 0x10D4: 0x65, 0x10D5: 0x76,
    0x10D6: 0x7A, 0x10D7: 0x74, 0x10D8: 0x69, 0x10D9: 0x6B,
    0x10DA: 0x6C, 0x10DB: 0x6D, 0x10DC: 0x6E, 0x10DD: 0x6F,
    0x10DE: 0x70, 0x10DF: 0x7A, 0x10E0: 0x72, 0x10E1: 0x73,
    0x10E2: 0x74, 0x10E3: 0x75, 0x10E4: 0x70, 0x10E5: 0x6B,
    0x10E6: 0x67, 0x10E7: 0x71, 0x10E8: 0x73, 0x10E9: 0x63,
    0x10EA: 0x63, 0x10EB: 0x6A, 0x10EC: 0x63, 0x10ED: 0x63,
    0x10EE: 0x78, 0x10EF: 0x6A, 0x10F0: 0x68, 0x10F1: 0x68,
    0x10F2: 0x69, 0x10F3: 0x77, 0x10F4: 0x68, 0x10F5: 0x6F,
    0x1C90: 0x61, 0x1C91: 0x62, 0x1C92: 0x67, 0x1C93: 0x64,
    0x1C94: 0x65, 0x1C95: 0x76, 0x1C96: 0x7A, 0x1C97: 0x74,
    0x1C98: 0x69, 0x1C99: 0x6B, 0x1C9A: 0x6C, 0x1C9B: 0x6D,
    0x1C9C: 0x6E, 0x1C9D: 0x6F, 0x1C9E: 0x70, 0x1C9F: 0x7A,
    0x1CA0: 0x72, 0x1CA1: 0x73, 0x1CA2: 0x74, 0x1CA3: 0x75,
    0x1CA4: 0x70, 0x1CA5: 0x6B, 0x1CA6: 0x67, 0x1CA7: 0x71,
    0x1CA8: 0x73, 0x1CA9: 0x63, 0x1CAA: 0x63, 0x1CAB: 0x6A,
    0x1CAC: 0x63, 0x1CAD: 0x63, 0x1CAE: 0x78, 0x1CAF: 0x6A,
    0x1CB0: 0x68, 0x1CB1: 0x68, 0x1CB2: 0x69, 0x1CB3: 0x77,
    0x1CB4: 0x68, 0x1CB5: 0x6F, 0x2D00: 0x61, 0x2D01: 0x62,
    0x2D02: 0x67, 0x2D03: 0x64, 0x2D04: 0x65, 0x2D05: 0x76,
    0x2D06: 0x7A, 0x2D07: 0x74, 0x2D08: 0x69, 0x2D09: 0x6B,
    0x2D0A: 0x6C, 0x2D0B: 0x6D, 0x2D0C: 0x6E, 0x2D0D: 0x6F,
    0x2D0E: 0x70, 0x2D0F: 0x7A, 0x2D10: 0x72, 0x2D11: 0x73,
    0x2D12: 0x74, 0x2D13: 0x75, 0x2D14: 0x70, 0x2D15: 0x6B,
    0x2D16: 0x67, 0x2D17: 0x71, 0x2D18: 0x73, 0x2D19: 0x63,
    0x2D1A: 0x63, 0x2D1B: 0x6A, 0x2D1C: 0x63, 0x2D1D: 0x63,
    0x2D1E: 0x78, 0x2D1F: 0x6A, 0x2D20: 0x68, 0x2D21: 0x68,
    0x2D22: 0x69, 0x2D23: 0x77, 0x2D24: 0x68, 0x2D25: 0x6F,
    0x10F6: 0x66, 0x10F7: 0x79, 0x10F9: 0x67, 0x10FA: 0x61,
    0x10FD: 0x61, 0xE0: 0x61, 0xC0: 0x61, 0xE1: 0x61, 0xC1: 0x61,
    0xE2: 0x61, 0xC2: 0x61, 0xE3: 0x61, 0xC3: 0x61, 0xE4: 0x61,
    0xC4: 0x61, 0xE5: 0x61, 0xC5: 0x61, 0x101: 0x61, 0x100: 0x61,
    0x103: 0x61, 0x102: 0x61, 0x105: 0x61, 0x104: 0x61, 0x1CE: 0x61,
    0x1CD: 0x61, 0x201: 0x61, 0x200: 0x61, 0x203: 0x61, 0x202: 0x61,
    0x1EA1: 0x61, 0x1EA0: 0x61, 0x1EA3: 0x61, 0x1EA2: 0x61,
    0x1EA5: 0x61, 0x1EA4: 0x61, 0x1EA7: 0x61, 0x1EA6: 0x61,
    0x1EA9: 0x61, 0x1EA8: 0x61, 0x1EAB: 0x61, 0x1EAA: 0x61,
    0x1EAD: 0x61, 0x1EAC: 0x61, 0x1EAF: 0x61, 0x1EAE: 0x61,
    0x1EB1: 0x61, 0x1EB0: 0x61, 0x1EB3: 0x61, 0x1EB2: 0x61,
    0x1EB5: 0x61, 0x1EB4: 0x61, 0x1EB7: 0x61, 0x1EB6: 0x61, 0xE8: 0x65,
    0xC8: 0x65, 0xE9: 0x65, 0xC9: 0x65, 0xEA: 0x65, 0xCA: 0x65,
    0xEB: 0x65, 0xCB: 0x65, 0x113: 0x65, 0x112: 0x65, 0x115: 0x65,
    0x114: 0x65, 0x117: 0x65, 0x116: 0x65, 0x119: 0x65, 0x118: 0x65,
    0x11B: 0x65, 0x11A: 0x65, 0x205: 0x65, 0x204: 0x65, 0x207: 0x65,
    0x206: 0x65, 0x1EB9: 0x65, 0x1EB8: 0x65, 0x1EBB: 0x65,
    0x1EBA: 0x65, 0x1EBD: 0x65, 0x1EBC: 0x65, 0x1EBF: 0x65,
    0x1EBE: 0x65, 0x1EC1: 0x65, 0x1EC0: 0x65, 0x1EC3: 0x65,
    0x1EC2: 0x65, 0x1EC5: 0x65, 0x1EC4: 0x65, 0x1EC7: 0x65,
    0x1EC6: 0x65, 0xEC: 0x69, 0xCC: 0x69, 0xED: 0x69, 0xCD: 0x69,
    0xEE: 0x69, 0xCE: 0x69, 0xEF: 0x69, 0xCF: 0x69, 0x129: 0x69,
    0x128: 0x69, 0x12B: 0x69, 0x12A: 0x69, 0x12D: 0x69, 0x12C: 0x69,
    0x12F: 0x69, 0x12E: 0x69, 0x131: 0x69, 0x49: 0x49, 0x1D0: 0x69,
    0x1CF: 0x69, 0x209: 0x69, 0x208: 0x69, 0x20B: 0x69, 0x20A: 0x69,
    0x1ECB: 0x69, 0x1ECA: 0x69, 0x1EC9: 0x69, 0x1EC8: 0x69, 0xF2: 0x6F,
    0xD2: 0x6F, 0xF3: 0x6F, 0xD3: 0x6F, 0xF4: 0x6F, 0xD4: 0x6F,
    0xF5: 0x6F, 0xD5: 0x6F, 0xF6: 0x6F, 0xD6: 0x6F, 0xF8: 0x6F,
    0xD8: 0x6F, 0x14D: 0x6F, 0x14C: 0x6F, 0x14F: 0x6F, 0x14E: 0x6F,
    0x151: 0x6F, 0x150: 0x6F, 0x1D2: 0x6F, 0x1D1: 0x6F, 0x20D: 0x6F,
    0x20C: 0x6F, 0x20F: 0x6F, 0x20E: 0x6F, 0x1ECD: 0x6F, 0x1ECC: 0x6F,
    0x1ECF: 0x6F, 0x1ECE: 0x6F, 0x1ED1: 0x6F, 0x1ED0: 0x6F,
    0x1ED3: 0x6F, 0x1ED2: 0x6F, 0x1ED5: 0x6F, 0x1ED4: 0x6F,
    0x1ED7: 0x6F, 0x1ED6: 0x6F, 0x1ED9: 0x6F, 0x1ED8: 0x6F,
    0x1EDB: 0x6F, 0x1EDA: 0x6F, 0x1EDD: 0x6F, 0x1EDC: 0x6F,
    0x1EDF: 0x6F, 0x1EDE: 0x6F, 0x1EE1: 0x6F, 0x1EE0: 0x6F,
    0x1EE3: 0x6F, 0x1EE2: 0x6F, 0x1A1: 0x6F, 0x1A0: 0x6F, 0xF9: 0x75,
    0xD9: 0x75, 0xFA: 0x75, 0xDA: 0x75, 0xFB: 0x75, 0xDB: 0x75,
    0xFC: 0x75, 0xDC: 0x75, 0x169: 0x75, 0x168: 0x75, 0x16B: 0x75,
    0x16A: 0x75, 0x16D: 0x75, 0x16C: 0x75, 0x16F: 0x75, 0x16E: 0x75,
    0x171: 0x75, 0x170: 0x75, 0x173: 0x75, 0x172: 0x75, 0x1D4: 0x75,
    0x1D3: 0x75, 0x215: 0x75, 0x214: 0x75, 0x217: 0x75, 0x216: 0x75,
    0x1EE5: 0x75, 0x1EE4: 0x75, 0x1EE7: 0x75, 0x1EE6: 0x75,
    0x1EE9: 0x75, 0x1EE8: 0x75, 0x1EEB: 0x75, 0x1EEA: 0x75,
    0x1EED: 0x75, 0x1EEC: 0x75, 0x1EEF: 0x75, 0x1EEE: 0x75,
    0x1EF1: 0x75, 0x1EF0: 0x75, 0x1B0: 0x75, 0x1AF: 0x75, 0xFD: 0x79,
    0xDD: 0x79, 0xFF: 0x79, 0x178: 0x79, 0x177: 0x79, 0x176: 0x79,
    0x1EF3: 0x79, 0x1EF2: 0x79, 0x1EF5: 0x79, 0x1EF4: 0x79,
    0x1EF7: 0x79, 0x1EF6: 0x79, 0x1EF9: 0x79, 0x1EF8: 0x79, 0xF1: 0x6E,
    0xD1: 0x6E, 0x144: 0x6E, 0x143: 0x6E, 0x146: 0x6E, 0x145: 0x6E,
    0x148: 0x6E, 0x147: 0x6E, 0xE7: 0x63, 0xC7: 0x63, 0x107: 0x63,
    0x106: 0x63, 0x109: 0x63, 0x108: 0x63, 0x10B: 0x63, 0x10A: 0x63,
    0x10D: 0x63, 0x10C: 0x63, 0xF0: 0x64, 0xD0: 0x64, 0x10F: 0x64,
    0x10E: 0x64, 0x111: 0x64, 0x110: 0x64, 0x11D: 0x67, 0x11C: 0x67,
    0x11F: 0x67, 0x11E: 0x67, 0x121: 0x67, 0x120: 0x67, 0x123: 0x67,
    0x122: 0x67, 0x125: 0x68, 0x124: 0x68, 0x127: 0x68, 0x126: 0x68,
    0x135: 0x6A, 0x134: 0x6A, 0x137: 0x6B, 0x136: 0x6B, 0x13A: 0x6C,
    0x139: 0x6C, 0x13C: 0x6C, 0x13B: 0x6C, 0x13E: 0x6C, 0x13D: 0x6C,
    0x140: 0x6C, 0x13F: 0x6C, 0x142: 0x6C, 0x141: 0x6C, 0x155: 0x72,
    0x154: 0x72, 0x157: 0x72, 0x156: 0x72, 0x159: 0x72, 0x158: 0x72,
    0x15B: 0x73, 0x15A: 0x73, 0x15D: 0x73, 0x15C: 0x73, 0x15F: 0x73,
    0x15E: 0x73, 0x161: 0x73, 0x160: 0x73, 0x219: 0x73, 0x218: 0x73,
    0x163: 0x74, 0x162: 0x74, 0x165: 0x74, 0x164: 0x74, 0x167: 0x74,
    0x166: 0x74, 0x21B: 0x74, 0x21A: 0x74, 0x17A: 0x7A, 0x179: 0x7A,
    0x17C: 0x7A, 0x17B: 0x7A, 0x17E: 0x7A, 0x17D: 0x7A,
  };

  static bool _innocentCounterTail(String normalized) {
    final m = RegExp(
      r'^(spinal|shipping|author|secretary|secretaries|'
      r'secretariat|tokenizer|spindle|opinion|happiness|'
      r'pinpoint|spinster|spinnaker|pincer|spinning|'
      r'spinner|spinach|spindly|opinionated|'
      r'opinionatedly|spindrift|spineless|spinet|'
      r'pinpointed|authority|authentic|secretive|'
      r'passwordless|keystone|keynote|keyword)[0-9]+([a-z]+)$',
    ).firstMatch(normalized);
    if (m == null) return false;
    final tail = m.group(2)!;
    return !const [
      'token', 'password', 'passwd', 'secret', 'auth',
      'session', 'cookie', 'credential', 'passkey',
      'keychain', 'pin', 'otp', 'jwt', 'pwd',
      'passcode', 'passphrase', 'totp', 'sessionid',
      'authorization', 'bearer',
    ].any(tail.contains);
  }

  static bool _isCredentialKey(String key) {
    // Siklus54/55: fold fullwidth/confusable/escape
    // spellings before judging (they normalised to
    // empty or a fragment and leaked); format chars
    // vanish in the fold and the strip below.
    final folded = _foldCredentialSpelling(key);
    final normalized =
        folded.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    // Siklus45 (review silang 44 jarum 1): innocent
    // whole words stand by explicit exception on this
    // layer too - `author`/`secretly`/`secretary`/
    // `tokenize`/`pine`/`pined`/`pinboard` - so the
    // portable map form (stripped through here) matches
    // the portable string form. The secretly
    // string-vs-map asymmetry is decided: same both
    // ways, by exception list, not substring luck.
    if (const {
      'author',
      'authors',
      'secretly',
      'secretary',
      'tokenize',
      'pine',
      'pines',
      'pined',
      'pinboard',
      // Siklus46 (review silang 45 jarum 1): innocent
      // derivatives of the exact exceptions, named
      // exactly (never by prefix, which would shelter
      // variants) - `tokenized`/`tokenizer(s)`/
      // `tokenization`/`tokenisation`, `secretaries`,
      // `sessional`, plus the already-standing
      // `authorship`/`pineapple`/`pinhead` pinned
      // here for symmetry with portable.
      'tokenized',
      'tokenizer',
      'tokenizers',
      'tokenization',
      'tokenisation',
      // Siklus47 (review silang 46 jarum 1): the
      // next exact derivatives - the substring
      // needle rejected them here while portable
      // already let them stand.
      'tokenizations',
      'tokeniser',
      'tokenisers',
      // Siklus48 (review silang 47 jarum 1): the next
      // exact derivatives - substring needles rejected
      // them here while portable let them stand.
      'tokenisations',
      'secretaryship',
      'sessionalities',
      'secretaries',
      'sessional',
      'authorship',
      'pineapple',
      'pinhead',
      // Siklus49 (review silang 48 jarum 1): the next
      // exact derivatives, plus innocent words that
      // contain a short head / `auth` - they stand by
      // name while the variant shapes judge unbounded.
      'sessionality',
      'secretaryships',
      'pinscher',
      'pinschers',
      'pinstripe',
      'pinstripes',
      'footpath',
      'footpaths',
      'hotplate',
      'hotplates',
      'hotpot',
      'hotpots',
      'inauthentic',
      'inauthentically',
      'inauthenticity',
      // Siklus50 (review silang 49 jarum 1): next exact
      // innocent derivatives/words, symmetric portable.
      'authenticity', 'authority', 'secretarial',
      'tokenistic', 'tokenism', 'footprint',
      'footprints', 'shotput', 'shotputs', 'footpad',
      'footpads', 'potpourri', 'intersession',
      'intersessions', 'hairpin', 'hairpins',
      'kingpin', 'kingpins', 'linchpin', 'linchpins',
      'clothespin', 'clothespins', 'pushpin',
      'pushpins', 'underpin', 'underpins', 'shipping',
      // Siklus51 (review silang 50 jarum 1): next exact
      // derivatives + wrap-pin innocent family,
      // symmetric portable.
      'authenticities', 'authorities',
      'secretarially', 'tokenistically',
      'terrapin', 'terrapins', 'sculpin', 'sculpins',
      'happiness', 'spindle', 'opinion',
      // Siklus52: next wrap-pin innocent family,
      // symmetric portable.
      'spinal', 'spinals', 'opinionated', 'opinions',
      'shippings', 'spindles', 'spinning', 'spinner',
      'spinners', 'spinach', 'spindly', 'pinpoint',
      'pinpoints',
      // Siklus53: next wrap-pin innocent family,
      // symmetric portable. (pincushion already
      // stands unlisted on both layers.)
      'spinster', 'spinsters', 'spinnaker',
      'spinnakers', 'pincer', 'pincers',
      'opinionatedly',
      // Siklus54: next wrap-pin innocent family,
      // symmetric portable.
      'spindrift', 'spindrifts', 'spineless',
      'spinet', 'spinets', 'pinpointed',
        // Siklus57: secretive/passwordless deskriptor
        // innocent, simetris portable.
        'secretive', 'secretives', 'passwordless',
        'passwordlesses',
        // Siklus58: frasa deskriptor innocent
        // passwordless auth/authentication berdiri
        // simetris portable; needle password di
        // dalamnya bukan materi.
        'passwordlessauth', 'passwordlessauthentication',
    }.contains(normalized)) {
      return false;
    }
    // Siklus53 (review silang 52 jarum 1): an innocent
    // word with a trailing counter (spinal1,
    // shipping2, author123) was rejected here while
    // portable already let it stand (its core strips
    // trailing digits before the exact check). Same
    // root: judge the digit-stripped core against the
    // same exact family - no credential core is on
    // that list, so pin123/token2 still judge.
    if (const {
      'author', 'authors', 'secretary', 'secretaries',
      'shipping', 'shippings', 'spinal', 'spinals',
      'spindle', 'spindles', 'opinion', 'opinions',
      'opinionated', 'happiness', 'pinpoint',
      'pinpoints', 'spinster', 'spinsters',
      'spinnaker', 'spinnakers', 'pincer', 'pincers',
      'opinionatedly', 'spinning', 'spinner',
      'spinners', 'spinach', 'spindly',
      // Siklus57: innocent berdigit berikutnya.
      'authority', 'authentic', 'secretive',
      'passwordless', 'keystone', 'keynote', 'keyword',
    }.contains(
        normalized.replaceAll(RegExp(r'[0-9]+$'), ''))) {
      return false;
    }
    // Siklus54: innocent word + counter + short tail
    // (`spinal1zz`, `author123zz`, `secretary123zz`)
    // was rejected by the wrap/needle rules while
    // portable let the string form stand. Same
    // family and 3-letter tail cap as portable.
    // Siklus56: ekor berapa pun panjangnya berdiri
    // (`spinal1zzzz`), kecuali ekor membawa head
    // kredensial; keluarga tokenizer/secretariat sama.
    if (_innocentCounterTail(normalized)) {
      return false;
    }
    if (_credentialExact.contains(normalized)) return true;
    // Siklus45: plural/session-tail names (`sessions`,
    // `mysession`, `mysessions`) - no needle covered
    // the bare `session` tail where portable already
    // judged it; `tokens`/`secrets`/`passwords` judge
    // via their substring needles below, `pins` via
    // the short-head rule.
    if (normalized.endsWith('session') ||
        normalized.endsWith('sessions')) {
      return true;
    }
    // Siklus50 (review silang 49 jarum 1): `pin` fused
    // tail (`userpin`, `vwxyzpin`) leaked here too;
    // innocent pin-words stand by exact name above.
    if (normalized.endsWith('pin') ||
        normalized.endsWith('pins')) {
      return true;
    }
    // Siklus51 (review silang 50 jarum 1): wrap
    // prefix+pin+tail (`vwxyzpinzz`, `userpin123`,
    // `mypin1234` - digits survive normalization here)
    // leaked on this layer too; the innocent family
    // stands by exact name above. Siklus52: digits
    // in the prefix (`user123pinzz`) and head+digits
    // (`pin123zz`, short-head rule below) leaked too.
    if (RegExp(r'^[a-z0-9]+pins?[a-z0-9]+$')
        .hasMatch(normalized)) {
      return true;
    }
    // Siklus44 (review silang 43 jarum 1 + audit): the
    // boundary is decided consciously - a 1-2 letter
    // remainder on a credential head is a variant, a
    // whole-word remainder stands. `auth` is exact-only
    // and `sessionid`/`sessionkey` do not cover the
    // short variants `authxy`/`sessionxy`; `author`
    // (auth+or) is the innocent word that stands.
    if (normalized != 'author' &&
        (RegExp(r'^auth[a-z]{1,3}$').hasMatch(normalized) ||
            RegExp(r'^session[a-z]{1,3}$').hasMatch(normalized) ||
            // Exact-only short heads, same boundary.
            RegExp(r'^(pin|otp|jwt|pwd|auth|session)[0-9]+[a-z0-9]*$')
                .hasMatch(normalized) ||
            // Siklus57: bearer/keys + digit judge;
            // bare keys innocent (keputusan tertulis).
            RegExp(r'^(bearer|keys)[0-9]+[a-z0-9]*$')
                .hasMatch(normalized) ||
            RegExp(r'^(pin|otp|jwt|pwd)[a-z]{1,3}$')
                .hasMatch(normalized) ||
            // Siklus46: plural + short tail
            // (`sessionsxyz`, `pinsxyz`) - the plural
            // `s` pushed the remainder past the
            // 3-letter boundary (portable same fix).
            // Siklus47 (review silang 46 jarum 1):
            // 4-letter tail on the long heads
            // (`sessionsxyzz` leaked here too).
            // Siklus48 (review silang 47 jarum 1):
            // 5-letter tail too (`sessionsxyzzz`);
            // only `pin` keeps 1-3 (`pinscher` stands,
            // `pinsxyzz` is the price) - the other
            // short heads judge s+1-5 (`otpsxyzz`).
            // Siklus49 (review silang 48 jarum 1): the
            // 6-letter tail leaked (`sessionsxyzzzz`,
            // `otpsxyzzz`) - plural+tail judges at any
            // length, `pin` by exact exception
            // (`pinscher(s)`/`pinstripe(s)` above) so
            // `pinsxyzz` judges; prefix+short-head
            // (`xyzotp`, `xyzotpzz`, `xyotpszz`) and
            // prefix+auth/session+tail judge like
            // portable (short heads keep the 4/4 bound,
            // innocent `footpath`/`hotplate` exact).
            RegExp(r'^(auth|session)s[a-z]+$')
                .hasMatch(normalized) ||
            RegExp(r'^pins[a-z]+$').hasMatch(normalized) ||
            RegExp(r'^(otp|jwt|pwd)s[a-z]+$')
                .hasMatch(normalized) ||
            RegExp(r'^[a-z0-9]+(otp|jwt|pwd)s?[a-z0-9]*$')
                .hasMatch(normalized) ||
            RegExp(r'^[a-z0-9]+(auth|session)s?[a-z0-9]+$')
                .hasMatch(normalized))) {
      return true;
    }
    for (final needle in _credentialNeedles) {
      if (!needle.endsWith('key')) {
        if (normalized.contains(needle)) return true;
        continue;
      }
      // Fused-key needles match at a boundary, not as a raw
      // substring (siklus42, review silang 41 over-reject
      // probe): `appkeyboard` contains `appkey` but is an
      // innocent layout key and must not reject a legit
      // backup. Exact/plural, a credential tail
      // (`mylicensekey`), or a credential remainder
      // (`licensekeyvalue`, `apikey2`) still judge.
      if (normalized == needle ||
          normalized == '${needle}s' ||
          normalized.endsWith(needle) ||
          normalized.endsWith('${needle}s')) {
        return true;
      }
      if (normalized.startsWith(needle)) {
        final rest = normalized.substring(needle.length);
        if (const {'id', 'value', 'hash', 'code', 'file'}.contains(rest) ||
            RegExp(r'^[0-9]+[a-z0-9]*$').hasMatch(rest) ||
            // Siklus43/44/45 (review silang 42 jarum 1,
            // 43 jarum 1, 44 jarum 1): a 1-3 letter
            // remainder (`apikeyx`, `apikeyxy`,
            // `apikeyxyz`) is a credential variant, not
            // an innocent word - innocent remainders
            // are whole words (`appkeyboard` ->
            // `board`, 5 letters) or explicit
            // exceptions above. That is the decided
            // boundary: 4+ letter remainders stand
            // unless they are a known credential tail.
            RegExp(r'^[a-z]{1,3}$').hasMatch(rest) ||
            // Siklus46: plural + short tail on a
            // fused-key needle (`apikeysxyz`).
            // Siklus47: 4-letter tail too
            // (`apikeysxyzz`, portable same fix).
            // Siklus48: 5-letter tail too
            // (`apikeysxyzzz`, portable same fix).
            // Siklus49: any tail length, same root.
            // Siklus54: plural + digit tail too
            // (`apikeys123zz` map key leaked where
            // the portable pair form already judged).
            RegExp(r'^s[a-z0-9]+$').hasMatch(rest)) {
          return true;
        }
      }
      // Short letters around the needle (`xapikeyx`,
      // siklus44 `xyapikeyxy`, siklus45
      // `xyzapikeyxyz`) are the same variant shape;
      // no innocent word wraps a fused credential
      // name that way. Siklus47 (review silang 46
      // jarum 1): wrap boundary 4 letters each side,
      // matching portable (`wxyzapikey` already
      // judged here by the tail form). Siklus49
      // (review silang 48 jarum 1): prefix 5 wrapped
      // leaked (`vwxyzapikeyz`) - the wrap judges at
      // any length, matching portable.
      final at = normalized.indexOf(needle);
      if (at >= 1 &&
          normalized.length - at - needle.length >= 1 &&
          RegExp(r'^[a-z0-9]+$').hasMatch(normalized)) {
        return true;
      }
    }
    return false;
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
      if (node is String) {
        // Siklus66 jarum66: nilai string equals-scheme
        // (`authorization=Bearer ...`) disapu sama
        // seperti portable; strip key saja bocor.
        // Siklus67: proxy/x-authorization + skema
        // tak dikenal + berkutip/map, struktur
        // bersarang map/list sama seperti portable.
        // Siklus69: underscore/skema-aneh sama.
        // Siklus70: camelCase/CRLF/CR/NBSP sama.
        // Siklus71: whitespace lain sama.
        // Siklus72: nama bertitik sama.
        // Siklus73: nama tetangga + tak-terlihat sama.
        // Siklus76 jarum75: nama double-encoded
        // (%2561), %uXXXX, UTF-8/fullwidth huruf
        // pertama + skema/nilai %uXXXX sama akar;
        // innocent double/%u theme berdiri.
        // Siklus75 jarum74: nama/skema/nilai
        // ter-encode huruf (%61uthorization,
        // auth%6Frization, nama%20=, %42earer,
        // nilai %52...) sama akar; %20 di nilai
        // tetap pemisah, innocent %74heme berdiri.
        // Siklus74: URL-encoded %3D/%3A/%20/+
        // + skema baris-berikut berindentasi sama.
        return node.replaceAllMapped(
          RegExp(
            r'(?:^|([^A-Za-z0-9_]))((?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)(?:\.|%2E|%252E|%u002E|．|%EF%BC%8E)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:\.|%2E|%252E|%u002E|．|%EF%BC%8E)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:\.|%2E|%252E|%u002E|．|%EF%BC%8E)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:\.|%2E|%252E|%u002E|．|%EF%BC%8E)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:\.|%2E|%252E|%u002E|．|%EF%BC%8E)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)'
            r'|(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)(?:A|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:A|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:A|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:K|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:c|%63|%43|%2563|%2543|%u0063|%u0043|ｃ|Ｃ|%EF%BD%83|%EF%BC%A3)(?:c|%63|%43|%2563|%2543|%u0063|%u0043|ｃ|Ｃ|%EF%BD%83|%EF%BC%A3)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:s|%73|%53|%2573|%2553|%u0073|%u0053|ｓ|Ｓ|%EF%BD%93|%EF%BC%B3)(?:s|%73|%53|%2573|%2553|%u0073|%u0053|ｓ|Ｓ|%EF%BD%93|%EF%BC%B3)(?:T|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)'
            r'|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:S|%73|%53|%2573|%2553|%u0073|%u0053|ｓ|Ｓ|%EF%BD%93|%EF%BC%B3)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:c|%63|%43|%2563|%2543|%u0063|%u0043|ｃ|Ｃ|%EF%BD%83|%EF%BC%A3)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:A|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:T|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)(?:[-_]|%2D|%5F|%252D|%255F|%u002D|%u005F|－|＿|%EF%BC%8D|%EF%BC%BF)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:[-_]|%2D|%5F|%252D|%255F|%u002D|%u005F|－|＿|%EF%BC%8D|%EF%BC%BF)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)'
            r'|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:z|%7A|%5A|%257A|%255A|%u007A|%u005A|ｚ|Ｚ|%EF%BD%9A|%EF%BC%BA)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:u|%75|%55|%2575|%2555|%u0075|%u0055|ｕ|Ｕ|%EF%BD%95|%EF%BC%B5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:h|%68|%48|%2568|%2548|%u0068|%u0048|ｈ|Ｈ|%EF%BD%88|%EF%BC%A8)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:c|%63|%43|%2563|%2543|%u0063|%u0043|ｃ|Ｃ|%EF%BD%83|%EF%BC%A3)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)|(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:[-_]|%2D|%5F|%252D|%255F|%u002D|%u005F|－|＿|%EF%BC%8D|%EF%BC%BF)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)'
            r'|(?:x|%78|%58|%2578|%2558|%u0078|%u0058|ｘ|Ｘ|%EF%BD%98|%EF%BC%B8)(?:[-_]|%2D|%5F|%252D|%255F|%u002D|%u005F|－|＿|%EF%BC%8D|%EF%BC%BF)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:i|%69|%49|%2569|%2549|%u0069|%u0049|ｉ|Ｉ|%EF%BD%89|%EF%BC%A9)(?:[-_]|%2D|%5F|%252D|%255F|%u002D|%u005F|－|＿|%EF%BC%8D|%EF%BC%BF)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:y|%79|%59|%2579|%2559|%u0079|%u0059|ｙ|Ｙ|%EF%BD%99|%EF%BC%B9)|(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:k|%6B|%4B|%256B|%254B|%u006B|%u004B|ｋ|Ｋ|%EF%BD%8B|%EF%BC%AB)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:n|%6E|%4E|%256E|%254E|%u006E|%u004E|ｎ|Ｎ|%EF%BD%8E|%EF%BC%AE)|(?:s|%73|%53|%2573|%2553|%u0073|%u0053|ｓ|Ｓ|%EF%BD%93|%EF%BC%B3)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:c|%63|%43|%2563|%2543|%u0063|%u0043|ｃ|Ｃ|%EF%BD%83|%EF%BC%A3)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:e|%65|%45|%2565|%2545|%u0065|%u0045|ｅ|Ｅ|%EF%BD%85|%EF%BC%A5)(?:t|%74|%54|%2574|%2554|%u0074|%u0054|ｔ|Ｔ|%EF%BD%94|%EF%BC%B4)|(?:p|%70|%50|%2570|%2550|%u0070|%u0050|ｐ|Ｐ|%EF%BD%90|%EF%BC%B0)(?:a|%61|%41|%2561|%2541|%u0061|%u0041|ａ|Ａ|%EF%BD%81|%EF%BC%A1)(?:s|%73|%53|%2573|%2553|%u0073|%u0053|ｓ|Ｓ|%EF%BD%93|%EF%BC%B3)(?:s|%73|%53|%2573|%2553|%u0073|%u0053|ｓ|Ｓ|%EF%BD%93|%EF%BC%B3)(?:w|%77|%57|%2577|%2557|%u0077|%u0057|ｗ|Ｗ|%EF%BD%97|%EF%BC%B7)(?:o|%6F|%4F|%256F|%254F|%u006F|%u004F|ｏ|Ｏ|%EF%BD%8F|%EF%BC%AF)(?:r|%72|%52|%2572|%2552|%u0072|%u0052|ｒ|Ｒ|%EF%BD%92|%EF%BC%B2)(?:d|%64|%44|%2564|%2544|%u0064|%u0044|ｄ|Ｄ|%EF%BD%84|%EF%BC%A4))["\x27]?(?:[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]|%20)*'
            r'(?:==|:=|[=:]|%3[da]|%253[da]|%u003[da])(?:[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]|%20)*(?:\r?\n|\r)?[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*["\x27]?[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*'
            r'(?:Bearer|Basic|token|Digest|Negotiate|NTLM|HOBA'
            r'|(?:[A-Za-z]|(?:%(?!20)[0-9A-Fa-f]{2}|%u[0-9A-Fa-f]{4}))(?:[A-Za-z0-9._-]|(?:%(?!20)[0-9A-Fa-f]{2}|%u[0-9A-Fa-f]{4})){0,63})'
            r'(?:(?:[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]|%20|\+)+|[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*\r?\n[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*|[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*\r[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*)["\x27]?'
            r'((?:[A-Za-z0-9._~+/=-]|(?:%(?!20)[0-9A-Fa-f]{2}|%u[0-9A-Fa-f]{4}))+)(?![A-Za-z0-9._~+/=-]*[ \t\u000B\u000C\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\u200B-\u200D\uFEFF]*:)',
            caseSensitive: false,
          ),
          (m) {
            removed++;
            return '${m.group(1) ?? ''}${m.group(2)!}';
          },
        );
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
