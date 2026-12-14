import '../network/public_https_url.dart';
import 'hayase_repo_url.dart';

/// Hayase index/manifest parsing (ronde 58).
///
/// One index URL is a JSON array of extension manifests
/// (`manifestVersion: 2`). The format carries no hash, no
/// signature, and no NSFW flag — trust is TOFU against the index
/// host and the `code` host, and adult gating comes from the
/// repo identity plus name signals, never from a manifest claim
/// of cleanliness.
///
/// Only `type: torrent` registers in v1. `nzb` needs a Usenet
/// client (NNTP + credentials) Hutatsu does not have, and
/// `subtitle`/`http` (WebSeed) have no proven integration point
/// yet; all three are filtered out and counted, stated in the
/// UI, never silently dropped. Real entries omit `description`
/// despite the wiki requiring it, so parsing is tolerant per
/// entry: one broken entry never sinks the index, and a broken
/// first entry never swallows a valid second entry with the
/// same id.
class HayaseExtensionInfo {
  const HayaseExtensionInfo({
    required this.id,
    required this.name,
    required this.codeUrl,
    this.description = '',
    this.version = '',
    this.accuracy = 'low',
    this.media = 'both',
    this.languages = const [],
    this.icon,
    this.deprecated = false,
    this.isNsfw = false,
    this.optionDefaults = const {},
    this.credentialOptionCount = 0,
    this.rateLimit,
  });

  final String id;
  final String name;
  final String description;
  final String version;

  /// `high` | `medium` | `low` — how exactly the extension
  /// matches (ID-exact vs title search). Ranking input only.
  final String accuracy;

  /// `sub` | `dub` | `both` — informational in the format; used
  /// here only to label results sub/dub.
  final String media;
  final List<String> languages;

  /// Public-https URL of the extension's JS bundle. Fetched only
  /// when the user switches the extension on.
  final String codeUrl;
  final String? icon;
  final bool deprecated;
  final bool isNsfw;

  /// Manifest `options` defaults that are safe to hand the
  /// extension (string/number/boolean). Credential-shaped
  /// options (API keys, tokens, passwords) are never collected,
  /// stored, or passed — Hutatsu holds no Hayase credentials —
  /// and are counted in [credentialOptionCount] instead.
  final Map<String, Object?> optionDefaults;
  final int credentialOptionCount;

  /// Manifest `rateLimit` (max requests/second), honoured by
  /// spacing extension calls. Null when undeclared.
  final double? rateLimit;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'version': version,
    'accuracy': accuracy,
    'media': media,
    'languages': languages,
    'codeUrl': codeUrl,
    'icon': icon,
    'deprecated': deprecated,
    'isNsfw': isNsfw,
    'optionDefaults': optionDefaults,
    'credentialOptionCount': credentialOptionCount,
    'rateLimit': rateLimit,
  };

  factory HayaseExtensionInfo.fromJson(Map<dynamic, dynamic> json) {
    final defaults = <String, Object?>{};
    var droppedCredentials = 0;
    final rawDefaults = json['optionDefaults'];
    if (rawDefaults is Map) {
      for (final e in rawDefaults.entries.take(hayaseMaxOptions)) {
        final key = '${e.key}';
        // Stored defaults are re-filtered on the way back in
        // (ronde 58 review LOW 6): a credential-shaped key saved
        // by an older build never reaches the extension again.
        if (isHayaseCredentialOptionKey(key)) {
          droppedCredentials++;
          continue;
        }
        final v = e.value;
        if (v is String) {
          defaults[key] = _cap(v, 256);
        } else if (v is num && v.isFinite) {
          defaults[key] = v;
        } else if (v is bool) {
          defaults[key] = v;
        }
      }
    }
    return HayaseExtensionInfo(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      description: '${json['description'] ?? ''}',
      version: '${json['version'] ?? ''}',
      accuracy: '${json['accuracy'] ?? 'low'}',
      media: '${json['media'] ?? 'both'}',
      languages: [
        for (final l in (json['languages'] as List? ?? const [])) '$l',
      ],
      codeUrl: '${json['codeUrl'] ?? ''}',
      icon: json['icon'] as String?,
      deprecated: json['deprecated'] == true,
      isNsfw: json['isNsfw'] == true,
      optionDefaults: defaults,
      credentialOptionCount:
          ((json['credentialOptionCount'] as num?)?.toInt() ?? 0) +
          droppedCredentials,
      rateLimit: (json['rateLimit'] as num?)?.toDouble(),
    );
  }
}

class HayaseFormatException implements Exception {
  const HayaseFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

const int hayaseMaxIndexEntries = 500;
const int hayaseMaxOptions = 50;

final RegExp _idPattern = RegExp(r'^[A-Za-z0-9._-]{1,128}$');
final RegExp _credentialKey = RegExp(
  r'(api[_-]?key|access[_-]?key|private[_-]?key|api$|token|secret|'
  r'password|passwd|passcode|cookie|credential|session|username|'
  r'user[_-]?name|bearer|jwt)',
  caseSensitive: false,
);

/// Whether an option key is credential-shaped. Tokenises
/// camelCase/snake_case so a bare `key`, `accessKey`,
/// `privateKey`, `session`, `passcode`, or `username` is refused
/// while innocent keys that merely contain those letters
/// (`monkey`, `keyboard`) are not (ronde 58 review LOW 6).
bool isHayaseCredentialOptionKey(String key) {
  if (_credentialKey.hasMatch(key)) return true;
  final spaced = key.replaceAllMapped(
    RegExp(r'([a-z0-9])([A-Z])'),
    (m) => '${m[1]}_${m[2]}',
  );
  final tokens = spaced
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty);
  const credentialTokens = {
    'key',
    'token',
    'secret',
    'password',
    'passwd',
    'passcode',
    'passphrase',
    'pass',
    'pwd',
    'session',
    'cookie',
    'credential',
    'credentials',
    'auth',
    'authentication',
    'authorization',
    'authenticator',
    'username',
    'login',
    'otp',
    'totp',
    '2fa',
    'bearer',
    'jwt',
    'pin',
  };
  return tokens.any(credentialTokens.contains);
}

bool _nsfwSignal(String text) {
  final t = text.toLowerCase();
  return t.contains('hentai') ||
      t.contains('sukebei') ||
      t.contains('nsfw') ||
      t.contains('adult') ||
      t.contains('18+');
}

String _cap(Object? raw, int max) {
  if (raw is! String) return '';
  final trimmed = raw.trim();
  return trimmed.length > max ? trimmed.substring(0, max) : trimmed;
}

/// Parses one Hayase index. [repoUrl] decides the adult-repo
/// signal. Returns the supported (torrent) extensions plus
/// filtered-out counts by reason/type.
({List<HayaseExtensionInfo> extensions, Map<String, int> filteredCounts})
parseHayaseIndex(Object? decoded, {required String repoUrl}) {
  if (decoded is! List) {
    throw const HayaseFormatException(
      'That URL did not return a Hayase extension index.',
    );
  }
  final repoAdult = hayaseRepoUrlIsAdult(repoUrl);
  final extensions = <HayaseExtensionInfo>[];
  final seen = <String>{};
  final filtered = <String, int>{};
  void count(String reason) => filtered[reason] = (filtered[reason] ?? 0) + 1;

  for (final entry in decoded.take(hayaseMaxIndexEntries)) {
    if (entry is! Map) {
      count('invalid');
      continue;
    }
    final version = entry['manifestVersion'];
    if (version is! num || version != 2) {
      count('unsupported-version');
      continue;
    }
    final type = _cap(entry['type'], 32);
    if (type != 'torrent') {
      // nzb / subtitle / http / anything future: filtered and
      // counted by its declared type, never registered.
      count(type.isEmpty ? 'invalid' : type);
      continue;
    }
    final id = _cap(entry['id'], 128);
    final name = _cap(entry['name'], 200);
    final code = _cap(entry['code'], 2048);
    final codeUri = Uri.tryParse(code);
    if (!_idPattern.hasMatch(id) ||
        name.isEmpty ||
        codeUri == null ||
        !isPublicHttpsUrl(codeUri)) {
      count('invalid');
      continue;
    }
    if (!seen.add(id)) {
      count('duplicate');
      continue;
    }
    final iconRaw = _cap(entry['icon'], 2048);
    final iconUri = Uri.tryParse(iconRaw);
    final accuracyRaw = _cap(entry['accuracy'], 16);
    final mediaRaw = _cap(entry['media'], 16);
    final languages = <String>[];
    final rawLanguages = entry['languages'];
    if (rawLanguages is List) {
      for (final l in rawLanguages.take(20)) {
        final lang = _cap(l, 8);
        if (lang.isNotEmpty) languages.add(lang);
      }
    }
    // Options: defaults only, credential-shaped keys refused.
    final defaults = <String, Object?>{};
    var credentialCount = 0;
    final rawOptions = entry['options'];
    if (rawOptions is Map) {
      for (final e in rawOptions.entries.take(hayaseMaxOptions)) {
        final key = '${e.key}';
        if (key.isEmpty || key.length > 64) continue;
        if (isHayaseCredentialOptionKey(key)) {
          credentialCount++;
          continue;
        }
        final spec = e.value;
        if (spec is! Map) continue;
        final fallback = spec['default'];
        if (fallback is String) {
          defaults[key] = _cap(fallback, 256);
        } else if (fallback is num && fallback.isFinite) {
          defaults[key] = fallback;
        } else if (fallback is bool) {
          defaults[key] = fallback;
        }
      }
    }
    final rateRaw = entry['rateLimit'];
    final description = _cap(entry['description'], 1000);
    extensions.add(
      HayaseExtensionInfo(
        id: id,
        name: name,
        description: description,
        version: _cap(entry['version'], 64),
        accuracy: const {'high', 'medium', 'low'}.contains(accuracyRaw)
            ? accuracyRaw
            : 'low',
        media: const {'sub', 'dub', 'both'}.contains(mediaRaw)
            ? mediaRaw
            : 'both',
        languages: languages,
        codeUrl: code,
        icon: iconUri != null && isPublicHttpsUrl(iconUri) ? iconRaw : null,
        deprecated: entry['deprecated'] == true,
        isNsfw:
            repoAdult ||
            _nsfwSignal(id) ||
            _nsfwSignal(name) ||
            _nsfwSignal(description),
        optionDefaults: defaults,
        credentialOptionCount: credentialCount,
        rateLimit: rateRaw is num && rateRaw > 0 && rateRaw.isFinite
            ? rateRaw.toDouble()
            : null,
      ),
    );
  }
  return (extensions: extensions, filteredCounts: filtered);
}
