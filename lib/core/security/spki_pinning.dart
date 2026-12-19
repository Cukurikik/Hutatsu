import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// SPKI certificate pinning seam for Hutatsu's own backend (C7).
///
/// Honest shipped state: **monitor/unconfigured, nothing is enforced.**
/// Probing the live own-backend hosts on 2026-12-19 showed shared
/// wildcard leaf certificates the owner does not control the keys for
/// (Supabase `CN=supabase.co`, ~90-day Google Trust Services leaf;
/// Cloudflare Workers `CN=njirlah.workers.dev`, ~90-day Let's Encrypt
/// leaf). Enforcing a leaf SPKI pin there would brick installed apps on
/// the next routine rotation, and no owner-controlled backup pin exists
/// to ship beside it — exactly the failure mode pinning guidance warns
/// about. Enforcement therefore stays off until ALL of these hold:
///
/// * the host is on an owner-controlled domain (not a shared
///   `*.supabase.co` / `*.workers.dev` wildcard),
/// * at least two pins are configured (current + backup/next key),
/// * the pin set has a future expiry, after which it stops enforcing
///   instead of bricking the app.
///
/// When those hold and mode is [SpkiPinningMode.enforce], validation is
/// fail-closed: an unparseable certificate or a pin mismatch rejects.
/// Provider/extension/stream hosts are never pinned — they are not ours
/// to pin, and pinning them would break sources wholesale.
enum SpkiPinningMode { monitor, enforce }

enum SpkiPinVerdict {
  /// Host is not an own-backend host; pinning does not apply.
  notPinned,

  /// Own-backend host, but no usable pin set is configured yet.
  unconfigured,

  /// Pin matches a configured pin.
  match,

  /// Certificate parsed but no configured pin matches.
  mismatch,

  /// Certificate bytes could not be parsed for SPKI extraction.
  unparseable,
}

class SpkiPinSet {
  const SpkiPinSet({required this.pins, required this.expiresAt});

  /// Base64 SHA-256 of the DER SubjectPublicKeyInfo, current first,
  /// backup/next second. Fewer than two is never enforceable.
  final List<String> pins;
  final DateTime expiresAt;

  bool get enforceable => pins.length >= 2;
  bool isExpiredAt(DateTime now) => !now.isBefore(expiresAt);
}

class SpkiPinPolicy {
  const SpkiPinPolicy({
    this.mode = SpkiPinningMode.monitor,
    this.ownBackendHosts = defaultOwnBackendHosts,
    this.pinSets = const {},
  });

  /// The shipped policy: own hosts known, no pins, monitor only.
  static const SpkiPinPolicy shipped = SpkiPinPolicy();

  /// Hosts that belong to Hutatsu's own backend. Staging overrides via
  /// --dart-define change the URL but not this list; a staging host is
  /// simply not pinned (monitor), never silently enforced.
  static const Set<String> defaultOwnBackendHosts = {
    'zibmauudqtmuxfudfuyc.supabase.co',
    'hutatsu-sync.njirlah.workers.dev',
    'hutatsu-assets.njirlah.workers.dev',
  };

  final SpkiPinningMode mode;
  final Set<String> ownBackendHosts;
  final Map<String, SpkiPinSet> pinSets;

  bool isOwnBackendHost(String host) =>
      ownBackendHosts.contains(host.toLowerCase());

  /// True only when this policy would actually reject a bad certificate
  /// for [host] at [now]. The shipped policy is never enforcing.
  bool isEnforcing(String host, {DateTime? now}) {
    if (mode != SpkiPinningMode.enforce) return false;
    final set = pinSets[host.toLowerCase()];
    if (set == null || !set.enforceable) return false;
    return !set.isExpiredAt(now ?? DateTime.now());
  }

  SpkiPinVerdict evaluate(String host, List<int> certDer, {DateTime? now}) {
    final normalized = host.toLowerCase();
    if (!isOwnBackendHost(normalized)) return SpkiPinVerdict.notPinned;
    final set = pinSets[normalized];
    if (set == null || set.pins.isEmpty || set.isExpiredAt(now ?? DateTime.now())) {
      return SpkiPinVerdict.unconfigured;
    }
    final pin = spkiPinFromCertDer(certDer);
    if (pin == null) return SpkiPinVerdict.unparseable;
    return set.pins.contains(pin)
        ? SpkiPinVerdict.match
        : SpkiPinVerdict.mismatch;
  }

  /// Certificate-validation decision for a TLS callback.
  ///
  /// Returns true (accept) for non-own hosts and whenever enforcement
  /// is not active — platform CA/hostname/expiry validation has
  /// already run before this callback in Dart's HttpClient, and this
  /// seam must never *weaken* it. When enforcing, only an exact pin
  /// match accepts; mismatch and unparseable both reject
  /// (fail-closed). [onVerdict] lets the caller count/log monitor-mode
  /// mismatches without this file depending on app logging.
  bool validateCertificate(
    String host,
    List<int> certDer, {
    DateTime? now,
    void Function(SpkiPinVerdict verdict)? onVerdict,
  }) {
    final verdict = evaluate(host, certDer, now: now);
    onVerdict?.call(verdict);
    if (!isEnforcing(host, now: now)) return true;
    return verdict == SpkiPinVerdict.match;
  }
}

/// Base64 SHA-256 SPKI pin for a DER X.509 certificate, or null when
/// the bytes are not a parseable certificate. Extracts the
/// subjectPublicKeyInfo SEQUENCE from TBSCertificate with a minimal
/// DER walker — no dependency, and it never trusts lengths blindly:
/// every length is bounds-checked against the buffer.
String? spkiPinFromCertDer(List<int> certDer) {
  final spki = extractSpkiDer(certDer);
  if (spki == null) return null;
  return base64.encode(sha256.convert(spki).bytes);
}

/// The raw DER bytes of subjectPublicKeyInfo, or null if unparseable.
///
/// Certificate ::= SEQUENCE { tbsCertificate, signatureAlgorithm,
/// signatureValue }; TBSCertificate fields in order: [0] version
/// (optional), serialNumber, signature, issuer, validity, subject,
/// subjectPublicKeyInfo, ...
Uint8List? extractSpkiDer(List<int> certDer) {
  final bytes = certDer is Uint8List ? certDer : Uint8List.fromList(certDer);
  final cert = _readTlv(bytes, 0, bytes.length);
  if (cert == null || cert.tag != 0x30) return null;
  final tbs = _readTlv(bytes, cert.contentStart, cert.end);
  if (tbs == null || tbs.tag != 0x30) return null;

  var offset = tbs.contentStart;
  // Optional [0] EXPLICIT version.
  final first = _readTlv(bytes, offset, tbs.end);
  if (first == null) return null;
  if (first.tag == 0xa0) offset = first.end;
  // serialNumber, signature, issuer, validity, subject = 5 fields.
  for (var i = 0; i < 5; i++) {
    final field = _readTlv(bytes, offset, tbs.end);
    if (field == null) return null;
    offset = field.end;
  }
  final spki = _readTlv(bytes, offset, tbs.end);
  if (spki == null || spki.tag != 0x30) return null;
  return Uint8List.sublistView(bytes, spki.start, spki.end);
}

class _Tlv {
  const _Tlv(this.tag, this.start, this.contentStart, this.end);
  final int tag;
  final int start;
  final int contentStart;
  final int end;
}

/// Reads one DER TLV at [offset], bounded by [limit]. Rejects
/// indefinite lengths, multi-byte tags, and lengths that overrun.
_Tlv? _readTlv(Uint8List bytes, int offset, int limit) {
  if (offset < 0 || offset + 2 > limit || limit > bytes.length) return null;
  final tag = bytes[offset];
  if (tag & 0x1f == 0x1f) return null; // multi-byte tag: not in certs here
  final lengthByte = bytes[offset + 1];
  var contentStart = offset + 2;
  final int length;
  if (lengthByte & 0x80 == 0) {
    length = lengthByte;
  } else {
    final count = lengthByte & 0x7f;
    if (count == 0 || count > 4) return null; // indefinite / absurd
    if (contentStart + count > limit) return null;
    var value = 0;
    for (var i = 0; i < count; i++) {
      value = (value << 8) | bytes[contentStart + i];
    }
    length = value;
    contentStart += count;
  }
  final end = contentStart + length;
  if (end > limit) return null;
  return _Tlv(tag, offset, contentStart, end);
}
