import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// D2 shared collection public link: foundation only.
///
/// A share link grants READ-ONLY access to a redacted snapshot of one
/// collection and can be revoked by its owner at any time. This file is
/// the pure core policy: token issue/verify/revoke/rotate, expiry,
/// snapshot redaction and strict (fail-closed) persistence shape.
///
/// Deliberately NOT here: any UI, server route, database table or
/// publishing path. Turning a link on in production is a privacy gate
/// for the owner; until then nothing in the app creates these records.
///
/// Security invariants, all pinned by tests:
///  * The plaintext token exists only in the value returned once by
///    [SharedCollectionLink.issue]/[SharedCollectionLink.rotate]. The
///    record stores only its SHA-256 hex digest, and [toJson] never
///    contains the token. [SharedCollectionLink.fromJson] refuses a
///    payload that carries a plaintext `token` field at all.
///  * There is no write scope to represent: the only scope is
///    [SharedCollectionScope.readOnly], and a persisted scope naming
///    anything else is refused, never downgraded silently.
///  * Expiry is mandatory and bounded; a link is dead at and after
///    `expiresAt`, and revocation is idempotent (first revoke wins).
///  * Every non-active outcome maps to the same public answer
///    ([SharedCollectionAccess.denied]) so a caller cannot tell a
///    wrong token from a revoked or expired one.
///  * The public snapshot carries display fields only: title, kind,
///    year and a sanitized cover URL. Notes, progress, scores, local
///    paths and source URLs have no field to ride in.
abstract final class SharedCollectionCaps {
  static const int maxNameLength = 60;
  static const int maxTitleLength = 200;
  static const int maxItems = 500;
  static const int maxIdLength = 128;
  static const int tokenBytes = 32;
  static const Duration maxLifetime = Duration(days: 90);
  static const int minYear = 1900;
  static const int maxYear = 2100;
}

/// The one and only scope a shared collection link can hold.
enum SharedCollectionScope { readOnly }

/// Why a presented token does or does not open the snapshot. Internal
/// detail for the owner's own surfaces; the public answer is always
/// [SharedCollectionAccess] so outsiders get no oracle.
enum SharedCollectionVerdict { active, mismatch, expired, revoked }

/// The only two answers a public caller ever sees.
enum SharedCollectionAccess { granted, denied }

/// Media kinds a snapshot item may name. Anything else is refused at
/// construction and at import, never rendered as a mystery kind.
enum SharedCollectionItemKind { anime, movie, manga, novel }

bool _hasUnsafeChars(String text) => text.runes.any(
      (r) =>
          r < 0x20 ||
          (r >= 0x7f && r <= 0x9f) ||
          r == 0x061c ||
          r == 0x200e ||
          r == 0x200f ||
          (r >= 0x202a && r <= 0x202e) ||
          (r >= 0x2066 && r <= 0x2069) ||
          r == 0xfeff,
    );

final RegExp _idPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$');
final RegExp _hashPattern = RegExp(r'^[0-9a-f]{64}$');

/// Query keys that must never ride in a public cover URL: they are
/// credentials or signatures, not artwork addressing.
const Set<String> _secretQueryKeys = {
  'token',
  'access_token',
  'api_key',
  'apikey',
  'key',
  'auth',
  'authorization',
  'signature',
  'sig',
  'expires',
  'password',
  'secret',
  'session',
};

/// Sanitizes a cover URL for the public snapshot, or returns null when
/// it cannot be shown safely: https only, no userinfo, no fragment,
/// and secret-looking query parameters stripped. A local path or a
/// non-https URL is dropped, never published as-is.
String? sanitizeSharedCoverUrl(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  if (uri.userInfo.isNotEmpty) return null;
  final kept = <String, String>{
    for (final e in uri.queryParameters.entries)
      if (!_secretQueryKeys.contains(e.key.toLowerCase())) e.key: e.value,
  };
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: uri.path,
    queryParameters: kept.isEmpty ? null : kept,
  ).toString();
}

/// One display-only row of the public snapshot.
final class SharedCollectionItem {
  SharedCollectionItem({
    required String title,
    required this.kind,
    this.year,
    String? coverUrl,
  })  : title = title.trim(),
        coverUrl = sanitizeSharedCoverUrl(coverUrl) {
    if (this.title.isEmpty ||
        this.title.length > SharedCollectionCaps.maxTitleLength ||
        _hasUnsafeChars(this.title)) {
      throw ArgumentError.value(title, 'title', 'invalid snapshot title');
    }
    final y = year;
    if (y != null &&
        (y < SharedCollectionCaps.minYear ||
            y > SharedCollectionCaps.maxYear)) {
      throw ArgumentError.value(year, 'year', 'year out of range');
    }
  }

  final String title;
  final SharedCollectionItemKind kind;
  final int? year;

  /// Already sanitized by [sanitizeSharedCoverUrl]; null when the
  /// source cover could not be published safely.
  final String? coverUrl;

  Map<String, Object?> toJson() => {
        'title': title,
        'kind': kind.name,
        if (year != null) 'year': year,
        if (coverUrl != null) 'coverUrl': coverUrl,
      };

  /// Strict parse: unknown kind, bad title or bad year refuse the
  /// whole item (null), never a partially trusted row.
  static SharedCollectionItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final title = raw['title'];
    final kindName = raw['kind'];
    final year = raw['year'];
    final cover = raw['coverUrl'];
    if (title is! String || kindName is! String) return null;
    if (year != null && year is! int) return null;
    if (cover != null && cover is! String) return null;
    final kind = SharedCollectionItemKind.values
        .where((k) => k.name == kindName)
        .firstOrNull;
    if (kind == null) return null;
    try {
      return SharedCollectionItem(
        title: title,
        kind: kind,
        year: year as int?,
        coverUrl: cover as String?,
      );
    } on ArgumentError {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is SharedCollectionItem &&
      other.title == title &&
      other.kind == kind &&
      other.year == year &&
      other.coverUrl == coverUrl;

  @override
  int get hashCode => Object.hash(title, kind, year, coverUrl);
}

/// What a granted public caller sees: name + display snapshot only.
/// No collection id, no owner identity, no token material.
final class SharedCollectionPublicView {
  SharedCollectionPublicView({
    required this.name,
    required List<SharedCollectionItem> items,
    required this.expiresAt,
  }) : items = List.unmodifiable(items);

  final String name;
  final List<SharedCollectionItem> items;
  final DateTime expiresAt;
}

/// An issued shared-collection link record (internal, owner-side).
final class SharedCollectionLink {
  SharedCollectionLink._({
    required this.id,
    required this.collectionId,
    required this.name,
    required List<SharedCollectionItem> items,
    required this.tokenHash,
    required this.createdAt,
    required this.expiresAt,
    required this.revokedAt,
  }) : items = List.unmodifiable(items);

  /// Opaque record id (not the token, not the collection id).
  final String id;

  /// Internal collection this snapshot was taken from. Never exposed
  /// in [SharedCollectionPublicView].
  final String collectionId;

  final String name;
  final List<SharedCollectionItem> items;

  /// SHA-256 hex of the plaintext token. The token itself is never
  /// stored anywhere in this record.
  final String tokenHash;

  final DateTime createdAt;
  final DateTime expiresAt;
  final DateTime? revokedAt;

  SharedCollectionScope get scope => SharedCollectionScope.readOnly;
  bool get isRevoked => revokedAt != null;

  static String _hashToken(String token) =>
      sha256.convert(utf8.encode(token)).toString();

  static String _mintToken(List<int> bytes) {
    if (bytes.length != SharedCollectionCaps.tokenBytes) {
      throw ArgumentError.value(
          bytes.length, 'bytes', 'token entropy must be exactly '
              '${SharedCollectionCaps.tokenBytes} bytes');
    }
    return 'hutatsu_cs_${base64Url.encode(bytes).replaceAll('=', '')}';
  }

  static List<int> _secureBytes() {
    final random = Random.secure();
    return List.generate(
        SharedCollectionCaps.tokenBytes, (_) => random.nextInt(256));
  }

  static void _validateShape({
    required String id,
    required String collectionId,
    required String name,
    required List<SharedCollectionItem> items,
    required DateTime createdAt,
    required DateTime expiresAt,
  }) {
    if (!_idPattern.hasMatch(id)) {
      throw ArgumentError.value(id, 'id', 'invalid link id');
    }
    if (!_idPattern.hasMatch(collectionId)) {
      throw ArgumentError.value(
          collectionId, 'collectionId', 'invalid collection id');
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty ||
        trimmed.length > SharedCollectionCaps.maxNameLength ||
        _hasUnsafeChars(trimmed)) {
      throw ArgumentError.value(name, 'name', 'invalid collection name');
    }
    if (items.length > SharedCollectionCaps.maxItems) {
      throw ArgumentError.value(
          items.length, 'items', 'snapshot exceeds item cap');
    }
    if (!expiresAt.isAfter(createdAt)) {
      throw ArgumentError.value(
          expiresAt, 'expiresAt', 'expiry must be after creation');
    }
    if (expiresAt.difference(createdAt) > SharedCollectionCaps.maxLifetime) {
      throw ArgumentError.value(
          expiresAt, 'expiresAt', 'lifetime exceeds the maximum');
    }
  }

  /// Issues a new link. Returns the record plus the plaintext token,
  /// which the caller shows to the owner exactly once and never
  /// persists. [entropy] is injectable for deterministic tests; in
  /// production it must stay null so [Random.secure] is used.
  static (SharedCollectionLink, String) issue({
    required String id,
    required String collectionId,
    required String name,
    required List<SharedCollectionItem> items,
    required DateTime createdAt,
    required DateTime expiresAt,
    List<int>? entropy,
  }) {
    _validateShape(
      id: id,
      collectionId: collectionId,
      name: name,
      items: items,
      createdAt: createdAt,
      expiresAt: expiresAt,
    );
    final token = _mintToken(entropy ?? _secureBytes());
    final link = SharedCollectionLink._(
      id: id,
      collectionId: collectionId,
      name: name.trim(),
      items: items,
      tokenHash: _hashToken(token),
      createdAt: createdAt,
      expiresAt: expiresAt,
      revokedAt: null,
    );
    return (link, token);
  }

  /// Constant-time digest comparison: the loop always walks the full
  /// stored digest, so timing does not reveal a matching prefix.
  bool _tokenMatches(String presented) {
    final digest = _hashToken(presented);
    var diff = digest.length ^ tokenHash.length;
    final n = min(digest.length, tokenHash.length);
    for (var i = 0; i < n; i++) {
      diff |= digest.codeUnitAt(i) ^ tokenHash.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Internal verdict for [presentedToken] at [now]. Revocation and
  /// expiry are checked before the token so an owner surface can say
  /// "revoked"/"expired" honestly; outsiders only see [accessFor].
  SharedCollectionVerdict verdictFor(String presentedToken, DateTime now) {
    // Hash first, always: short-circuiting on revoked/expired before
    // the digest would let timing distinguish those states from a
    // plain mismatch for a public caller.
    final matches = _tokenMatches(presentedToken);
    if (isRevoked) return SharedCollectionVerdict.revoked;
    if (!now.isBefore(expiresAt)) return SharedCollectionVerdict.expired;
    if (!matches) return SharedCollectionVerdict.mismatch;
    return SharedCollectionVerdict.active;
  }

  /// The public answer: granted only for an active, matching token.
  SharedCollectionAccess accessFor(String presentedToken, DateTime now) =>
      verdictFor(presentedToken, now) == SharedCollectionVerdict.active
          ? SharedCollectionAccess.granted
          : SharedCollectionAccess.denied;

  /// The redacted snapshot for a granted caller, else null. Wrong,
  /// expired and revoked tokens are indistinguishable here.
  SharedCollectionPublicView? publicView(String presentedToken, DateTime now) {
    if (accessFor(presentedToken, now) != SharedCollectionAccess.granted) {
      return null;
    }
    return SharedCollectionPublicView(
      name: name,
      items: items,
      expiresAt: expiresAt,
    );
  }

  /// Revokes the link. Idempotent: revoking an already revoked link
  /// keeps the first revocation instant.
  SharedCollectionLink revoke(DateTime now) {
    if (isRevoked) return this;
    return SharedCollectionLink._(
      id: id,
      collectionId: collectionId,
      name: name,
      items: items,
      tokenHash: tokenHash,
      createdAt: createdAt,
      expiresAt: expiresAt,
      revokedAt: now,
    );
  }

  /// Rotates the token: the old token stops working immediately and
  /// the new plaintext is returned once. A revoked or expired link
  /// cannot be resurrected by rotation (returns null); the owner
  /// issues a fresh link instead.
  (SharedCollectionLink, String)? rotate(DateTime now, {List<int>? entropy}) {
    if (isRevoked || !now.isBefore(expiresAt)) return null;
    final token = _mintToken(entropy ?? _secureBytes());
    final link = SharedCollectionLink._(
      id: id,
      collectionId: collectionId,
      name: name,
      items: items,
      tokenHash: _hashToken(token),
      createdAt: createdAt,
      expiresAt: expiresAt,
      revokedAt: null,
    );
    return (link, token);
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'collectionId': collectionId,
        'name': name,
        'scope': scope.name,
        'items': [for (final item in items) item.toJson()],
        'tokenHash': tokenHash,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'expiresAt': expiresAt.toUtc().toIso8601String(),
        if (revokedAt != null)
          'revokedAt': revokedAt!.toUtc().toIso8601String(),
      };

  /// Strict, fail-closed parse. Refuses (null) on: a plaintext
  /// `token` field, any scope other than readOnly, malformed ids or
  /// digest, over-cap snapshot, unparseable dates, expiry not after
  /// creation, or a lifetime beyond the cap.
  static SharedCollectionLink? fromJson(Object? raw) {
    if (raw is! Map) return null;
    if (raw.containsKey('token')) return null;
    if (raw['scope'] != SharedCollectionScope.readOnly.name) return null;
    final id = raw['id'];
    final collectionId = raw['collectionId'];
    final name = raw['name'];
    final tokenHash = raw['tokenHash'];
    final rawItems = raw['items'];
    if (id is! String || collectionId is! String || name is! String) {
      return null;
    }
    if (tokenHash is! String || !_hashPattern.hasMatch(tokenHash)) {
      return null;
    }
    if (rawItems is! List || rawItems.length > SharedCollectionCaps.maxItems) {
      return null;
    }
    final items = <SharedCollectionItem>[];
    for (final rawItem in rawItems) {
      final item = SharedCollectionItem.fromJson(rawItem);
      if (item == null) return null;
      items.add(item);
    }
    final createdAt = DateTime.tryParse('${raw['createdAt']}');
    final expiresAt = DateTime.tryParse('${raw['expiresAt']}');
    if (createdAt == null || expiresAt == null) return null;
    DateTime? revokedAt;
    if (raw['revokedAt'] != null) {
      revokedAt = DateTime.tryParse('${raw['revokedAt']}');
      if (revokedAt == null) return null;
    }
    if (revokedAt != null && revokedAt.isBefore(createdAt)) return null;
    try {
      _validateShape(
        id: id,
        collectionId: collectionId,
        name: name,
        items: items,
        createdAt: createdAt,
        expiresAt: expiresAt,
      );
    } on ArgumentError {
      return null;
    }
    return SharedCollectionLink._(
      id: id,
      collectionId: collectionId,
      name: name.trim(),
      items: items,
      tokenHash: tokenHash,
      createdAt: createdAt,
      expiresAt: expiresAt,
      revokedAt: revokedAt,
    );
  }
}
