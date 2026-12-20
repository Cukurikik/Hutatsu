/// Personal API tokens, read-only (D6 foundation).
///
/// A personal token lets its owner read their own data through an API
/// surface that does not exist yet: issuing one here grants nothing until
/// a server/UI round wires it up behind the owner's security decision.
/// The rules that round must inherit are fixed now, fail-closed:
///
/// * Read-only by construction. [PersonalApiScope] has no write scope, so
///   a stored record naming one is rejected, never widened.
/// * The plaintext secret is shown once at issue/rotate time and never
///   stored. Records keep only a SHA-256 hash plus a display prefix.
/// * Every token expires (at most [PersonalApiToken.maxLifetime]), can be
///   revoked, and verifies only for its owner and a granted scope.
/// * Verification is constant-time over the hash and denies on any
///   malformed input instead of guessing.
library;

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Data a personal token may read. Deliberately no write scope exists.
enum PersonalApiScope {
  libraryRead('library:read'),
  historyRead('history:read'),
  favoritesRead('favorites:read'),
  collectionsRead('collections:read'),
  statsRead('stats:read');

  const PersonalApiScope(this.wireName);

  final String wireName;

  /// Strict parse: an unknown or write scope is null, never a fallback.
  static PersonalApiScope? fromWireName(String name) {
    for (final scope in values) {
      if (scope.wireName == name) return scope;
    }
    return null;
  }
}

/// Why a presented token was denied. [ok] is the only grant.
enum PersonalApiDenial {
  ok,
  malformed,
  unknownToken,
  wrongSecret,
  wrongOwner,
  scopeNotGranted,
  expired,
  revoked,
}

/// The stored half of a token. Never contains the plaintext secret.
class PersonalApiTokenRecord {
  const PersonalApiTokenRecord({
    required this.id,
    required this.ownerId,
    required this.label,
    required this.scopes,
    required this.secretHashHex,
    required this.createdAt,
    required this.expiresAt,
    this.revokedAt,
    this.lastUsedAt,
  });

  final String id;
  final String ownerId;

  /// Owner-chosen name, sanitised and capped at issue time.
  final String label;
  final Set<PersonalApiScope> scopes;

  /// SHA-256 of the secret bytes, lowercase hex. The secret itself and
  /// any reversible form of it are never stored.
  final String secretHashHex;
  final DateTime createdAt;
  final DateTime expiresAt;
  final DateTime? revokedAt;
  final DateTime? lastUsedAt;

  /// Safe to show in a list: identifies the token, reveals no secret.
  String get displayPrefix => '${PersonalApiToken.prefix}$id';

  bool isActiveAt(DateTime now) =>
      revokedAt == null && now.isBefore(expiresAt);

  PersonalApiTokenRecord copyWith({
    DateTime? revokedAt,
    DateTime? lastUsedAt,
  }) {
    return PersonalApiTokenRecord(
      id: id,
      ownerId: ownerId,
      label: label,
      scopes: scopes,
      secretHashHex: secretHashHex,
      createdAt: createdAt,
      expiresAt: expiresAt,
      revokedAt: revokedAt ?? this.revokedAt,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'ownerId': ownerId,
        'label': label,
        'scopes': scopes.map((s) => s.wireName).toList()..sort(),
        'secretHashHex': secretHashHex,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'expiresAt': expiresAt.toUtc().toIso8601String(),
        if (revokedAt != null)
          'revokedAt': revokedAt!.toUtc().toIso8601String(),
        if (lastUsedAt != null)
          'lastUsedAt': lastUsedAt!.toUtc().toIso8601String(),
      };

  /// Strict decode for persisted records. Any malformed field, unknown
  /// scope or non-hash secret makes the whole record null: a corrupt
  /// record must deny, not partially load with wider access.
  static PersonalApiTokenRecord? fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final ownerId = json['ownerId'];
    final label = json['label'];
    final rawScopes = json['scopes'];
    final hash = json['secretHashHex'];
    final created = DateTime.tryParse('${json['createdAt']}');
    final expires = DateTime.tryParse('${json['expiresAt']}');
    if (id is! String || !PersonalApiToken._idPattern.hasMatch(id)) {
      return null;
    }
    if (ownerId is! String || ownerId.trim().isEmpty) return null;
    if (label is! String) return null;
    if (hash is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
      return null;
    }
    if (created == null || expires == null || !expires.isAfter(created)) {
      return null;
    }
    if (rawScopes is! List || rawScopes.isEmpty) return null;
    final scopes = <PersonalApiScope>{};
    for (final raw in rawScopes) {
      if (raw is! String) return null;
      final scope = PersonalApiScope.fromWireName(raw);
      if (scope == null) return null;
      scopes.add(scope);
    }
    DateTime? optional(String key) {
      final value = json[key];
      if (value == null) return null;
      return DateTime.tryParse('$value');
    }

    if (json['revokedAt'] != null && optional('revokedAt') == null) {
      return null;
    }
    if (json['lastUsedAt'] != null && optional('lastUsedAt') == null) {
      return null;
    }
    return PersonalApiTokenRecord(
      id: id,
      ownerId: ownerId,
      label: label,
      scopes: scopes,
      secretHashHex: hash,
      createdAt: created,
      expiresAt: expires,
      revokedAt: optional('revokedAt'),
      lastUsedAt: optional('lastUsedAt'),
    );
  }
}

/// A freshly issued token: [plaintext] is shown to the owner once and
/// must not be persisted; [record] is the only part that is stored.
class IssuedPersonalApiToken {
  const IssuedPersonalApiToken({required this.plaintext, required this.record});

  final String plaintext;
  final PersonalApiTokenRecord record;
}

/// Result of presenting a token: the denial reason, and on [ok] the
/// record with `lastUsedAt` touched for the caller to persist.
class PersonalApiVerification {
  const PersonalApiVerification(this.denial, [this.record]);

  final PersonalApiDenial denial;
  final PersonalApiTokenRecord? record;

  bool get granted => denial == PersonalApiDenial.ok;
}

abstract final class PersonalApiToken {
  static const String prefix = 'hut_pat_';
  static const Duration maxLifetime = Duration(days: 365);
  static const int maxActivePerOwner = 10;
  static const int maxLabelRunes = 64;

  static final RegExp _idPattern = RegExp(r'^[0-9a-f]{16}$');
  static final RegExp _secretPattern = RegExp(r'^[0-9a-f]{64}$');

  /// Issue a token. Throws [ArgumentError] on any invalid request rather
  /// than silently narrowing or widening it: empty scopes, a blank owner,
  /// or an expiry in the past / beyond [maxLifetime] never issue.
  ///
  /// [randomBytes] is injectable for deterministic tests; production
  /// callers leave it null and get [Random.secure].
  static IssuedPersonalApiToken issue({
    required String ownerId,
    required String label,
    required Set<PersonalApiScope> scopes,
    required DateTime now,
    required DateTime expiresAt,
    List<int> Function(int count)? randomBytes,
  }) {
    if (ownerId.trim().isEmpty) {
      throw ArgumentError.value(ownerId, 'ownerId', 'must not be blank');
    }
    if (scopes.isEmpty) {
      throw ArgumentError.value(scopes, 'scopes', 'must not be empty');
    }
    if (!expiresAt.isAfter(now)) {
      throw ArgumentError.value(expiresAt, 'expiresAt', 'must be future');
    }
    if (expiresAt.difference(now) > maxLifetime) {
      throw ArgumentError.value(
        expiresAt,
        'expiresAt',
        'lifetime exceeds $maxLifetime',
      );
    }
    final bytes = randomBytes ?? _secureBytes;
    final id = _hex(bytes(8));
    final secret = _hex(bytes(32));
    final record = PersonalApiTokenRecord(
      id: id,
      ownerId: ownerId.trim(),
      label: sanitizeLabel(label),
      scopes: Set<PersonalApiScope>.unmodifiable(scopes),
      secretHashHex: _hashSecret(secret),
      createdAt: now,
      expiresAt: expiresAt,
    );
    return IssuedPersonalApiToken(
      plaintext: '$prefix$id.$secret',
      record: record,
    );
  }

  /// Control characters and surrounding whitespace never reach storage;
  /// an all-blank label becomes a plain default instead of an empty row.
  static String sanitizeLabel(String label) {
    final cleaned = label
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) return 'Personal token';
    final runes = cleaned.runes.toList();
    if (runes.length <= maxLabelRunes) return cleaned;
    return String.fromCharCodes(runes.take(maxLabelRunes)).trim();
  }

  /// Split a presented token into id and secret, or null when it is not
  /// exactly our shape. No trimming inside: a padded secret is malformed.
  static ({String id, String secret})? parse(String presented) {
    final value = presented.trim();
    if (!value.startsWith(prefix)) return null;
    final rest = value.substring(prefix.length);
    final dot = rest.indexOf('.');
    if (dot < 0) return null;
    final id = rest.substring(0, dot);
    final secret = rest.substring(dot + 1);
    if (!_idPattern.hasMatch(id) || !_secretPattern.hasMatch(secret)) {
      return null;
    }
    return (id: id, secret: secret);
  }

  /// Verify a presented token against its stored [record] (null when the
  /// id is unknown). Order matters for honesty, not for access: every
  /// non-[PersonalApiDenial.ok] outcome denies.
  static PersonalApiVerification verify({
    required String presented,
    required PersonalApiTokenRecord? record,
    required String ownerId,
    required PersonalApiScope scope,
    required DateTime now,
  }) {
    final parsed = parse(presented);
    if (parsed == null) {
      return const PersonalApiVerification(PersonalApiDenial.malformed);
    }
    if (record == null || record.id != parsed.id) {
      return const PersonalApiVerification(PersonalApiDenial.unknownToken);
    }
    if (!_constantTimeEquals(_hashSecret(parsed.secret),
        record.secretHashHex)) {
      return const PersonalApiVerification(PersonalApiDenial.wrongSecret);
    }
    if (record.ownerId != ownerId.trim()) {
      return const PersonalApiVerification(PersonalApiDenial.wrongOwner);
    }
    if (record.revokedAt != null) {
      return const PersonalApiVerification(PersonalApiDenial.revoked);
    }
    if (!now.isBefore(record.expiresAt)) {
      return const PersonalApiVerification(PersonalApiDenial.expired);
    }
    if (!record.scopes.contains(scope)) {
      return const PersonalApiVerification(
          PersonalApiDenial.scopeNotGranted);
    }
    return PersonalApiVerification(
      PersonalApiDenial.ok,
      record.copyWith(lastUsedAt: now),
    );
  }

  /// Revoke is idempotent and keeps the first revocation time, so an
  /// audit trail never moves.
  static PersonalApiTokenRecord revoke(
    PersonalApiTokenRecord record, {
    required DateTime now,
  }) {
    if (record.revokedAt != null) return record;
    return record.copyWith(revokedAt: now);
  }

  static String _hashSecret(String secret) =>
      sha256.convert(utf8.encode(secret)).toString();

  static String _hex(List<int> bytes) =>
      bytes.map((b) => (b & 0xff).toRadixString(16).padLeft(2, '0')).join();

  static List<int> _secureBytes(int count) {
    final random = Random.secure();
    return List<int>.generate(count, (_) => random.nextInt(256));
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}

/// Storage seam for token records. The in-memory implementation is the
/// reference behaviour; a persisted/server store must keep the same
/// caps and purge semantics. Plaintext secrets never enter a store.
abstract interface class PersonalApiTokenStore {
  /// Store a freshly issued record. Returns false when the owner already
  /// holds [PersonalApiToken.maxActivePerOwner] active tokens or the id
  /// collides; the caller must surface that, not retry silently.
  bool add(PersonalApiTokenRecord record, {required DateTime now});

  PersonalApiTokenRecord? byId(String id);

  List<PersonalApiTokenRecord> forOwner(String ownerId);

  void save(PersonalApiTokenRecord record);

  /// Account deletion / owner purge: every record of the owner goes.
  int purgeOwner(String ownerId);
}

class InMemoryPersonalApiTokenStore implements PersonalApiTokenStore {
  final Map<String, PersonalApiTokenRecord> _byId =
      <String, PersonalApiTokenRecord>{};

  @override
  bool add(PersonalApiTokenRecord record, {required DateTime now}) {
    if (_byId.containsKey(record.id)) return false;
    final active = _byId.values
        .where((r) => r.ownerId == record.ownerId && r.isActiveAt(now))
        .length;
    if (active >= PersonalApiToken.maxActivePerOwner) return false;
    _byId[record.id] = record;
    return true;
  }

  @override
  PersonalApiTokenRecord? byId(String id) => _byId[id];

  @override
  List<PersonalApiTokenRecord> forOwner(String ownerId) {
    final owned = _byId.values.where((r) => r.ownerId == ownerId).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return List<PersonalApiTokenRecord>.unmodifiable(owned);
  }

  @override
  void save(PersonalApiTokenRecord record) {
    if (_byId.containsKey(record.id)) _byId[record.id] = record;
  }

  @override
  int purgeOwner(String ownerId) {
    final before = _byId.length;
    _byId.removeWhere((_, r) => r.ownerId == ownerId);
    return before - _byId.length;
  }
}
