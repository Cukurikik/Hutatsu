import 'package:json_annotation/json_annotation.dart';

import '../dexgate/dex_trust.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

part 'cloudstream_models.g.dart';

/// One installable plugin from a repo's catalog (metadata only — installing it
/// downloads the `.cs3`). `id` is the file id ("internalName@version") used by
/// the host for download/grouping.
/// Only the writer is generated: [CsPluginMeta.fromMap] reads a native
/// channel map tolerantly (stringified fields, empty-string nulls),
/// which generated code cannot reproduce, so it stays manual.
@JsonSerializable(createFactory: false)
class CsPluginMeta {
  const CsPluginMeta({
    required this.internalName,
    required this.name,
    required this.url,
    required this.version,
    this.language,
    this.tvTypes = const [],
    this.iconUrl,
    this.integrityHash = const IntegrityField.absent(),
  }) : assert(version >= 0, 'plugin version is never negative');

  final String internalName;
  final String name;
  final WebUrl url; // the .cs3 download URL
  final int version;
  final String? language;
  final List<String> tvTypes;
  final ImageUrl? iconUrl;

  /// File hash declared by the plugin list, when present (none known
  /// today). Preserved so the DEX trust gate verifies it instead of
  /// dropping it; malformed stays malformed.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final IntegrityField integrityHash;

  @JsonKey(includeFromJson: false, includeToJson: false)
  EntityId get id => EntityId('$internalName@$version');

  /// Whether the repo flags this plugin adult via its TvType list —
  /// the only NSFW signal a CloudStream plugin list carries (there is
  /// no dedicated field). The catalogue hides these while the general
  /// 18+ toggle is off; a plugin that serves adult content without
  /// the flag is not caught, so absence is not a clean claim.
  @JsonKey(includeFromJson: false, includeToJson: false)
  bool get isNsfw => tvTypes.any((t) => t.toUpperCase() == 'NSFW');

  factory CsPluginMeta.fromMap(Map<dynamic, dynamic> m) => CsPluginMeta(
    internalName: (m['internalName'] ?? '').toString(),
    name: (m['name'] ?? m['internalName'] ?? '').toString(),
    url: WebUrl((m['url'] ?? '').toString()),
    version: (m['version'] is num) ? (m['version'] as num).toInt() : 1,
    language: (m['language'] as String?)?.isNotEmpty == true
        ? m['language'] as String
        : null,
    tvTypes: (m['tvTypes'] is List)
        ? [for (final t in m['tvTypes'] as List) '$t']
        : const [],
    iconUrl: ImageUrl.fromNullable((m['iconUrl'] as String?)?.isNotEmpty == true
        ? m['iconUrl'] as String
        : null),
    integrityHash: IntegrityField.parse(
      m.containsKey('integrityHash')
          ? m['integrityHash']
          : m.containsKey('sha256')
          ? m['sha256']
          : m.containsKey('hash')
          ? m['hash']
          : m['checksum'],
    ),
  );

  Map<String, dynamic> toJson() => _$CsPluginMetaToJson(this);
}

/// An available update for an installed CloudStream plugin: the repo-scoped
/// plugin identity plus its installed vs online version. Produced by the
/// READ-ONLY CloudStreamManager.checkRepoUpdates native check (no download).
class CsUpdate {
  const CsUpdate({
    required this.internalName,
    required this.name,
    required this.url,
    required this.installedVersion,
    required this.onlineVersion,
    this.integrityHash = const IntegrityField.absent(),
  }) : assert(installedVersion >= 0 && onlineVersion >= 0,
            'plugin versions are never negative');

  final String internalName;
  final String name;
  final WebUrl url; // the NEW .cs3 download URL
  final int installedVersion;
  final int onlineVersion;

  /// Hash declared by the FRESH catalogue for the new version
  /// (ronde 55: carried on the update itself so the gate never
  /// reads it from a stale persisted catalogue).
  final IntegrityField integrityHash;

  /// Persisted form (ronde 55 fix): the update list survives a
  /// restart inside the repo record, so the TTL gate can never
  /// report a false "up to date" from an empty in-memory list.
  /// A malformed hash round-trips as malformed (empty string
  /// parses back malformed), never silently absent.
  Map<String, dynamic> toMap() => {
    'internalName': internalName,
    'name': name,
    'url': url.toString(),
    'installedVersion': installedVersion,
    'onlineVersion': onlineVersion,
    if (integrityHash.malformed)
      'integrityHash': ''
    else if (integrityHash.value != null)
      'integrityHash': integrityHash.value,
  };

  /// Same deferred/available update identity (plugin + online
  /// version + download URL), as the pending-trust dedupe uses.
  bool sameUpdateAs(CsUpdate other) =>
      internalName == other.internalName &&
      onlineVersion == other.onlineVersion &&
      url == other.url;

  factory CsUpdate.fromMap(Map<dynamic, dynamic> m) => CsUpdate(
    internalName: (m['internalName'] ?? '').toString(),
    name: (m['name'] ?? m['internalName'] ?? '').toString(),
    url: WebUrl((m['url'] ?? '').toString()),
    installedVersion: (m['installedVersion'] is num)
        ? (m['installedVersion'] as num).toInt()
        : 0,
    onlineVersion: (m['onlineVersion'] is num)
        ? (m['onlineVersion'] as num).toInt()
        : 0,
    integrityHash: IntegrityField.parse(
      m.containsKey('integrityHash')
          ? m['integrityHash']
          : m.containsKey('sha256')
          ? m['sha256']
          : m.containsKey('hash')
          ? m['hash']
          : m['checksum'],
    ),
  );
}

/// Parses a persisted update list tolerantly: entries that are
/// not a real available update (blank identity/URL, online not
/// strictly newer than installed — the native outdated rule)
/// or duplicates by plugin are dropped, never resurrected.
List<CsUpdate> csParseStoredUpdates(Object? raw) {
  final out = <CsUpdate>[];
  if (raw is! List) return out;
  for (final e in raw) {
    if (e is! Map) continue;
    final u = CsUpdate.fromMap(e);
    if (u.internalName.isEmpty || u.url.isEmpty) continue;
    if (u.onlineVersion <= u.installedVersion) continue;
    if (out.any((o) => o.internalName == u.internalName)) continue;
    out.add(u);
  }
  return out;
}

/// The parsed catalog for a persisted repo record (empty if not fetched yet).
List<CsPluginMeta> csCatalogOf(Map<String, dynamic> repo) {
  final raw = repo['catalog'];
  if (raw is! List) return const [];
  return [
    for (final m in raw)
      if (m is Map) CsPluginMeta.fromMap(m),
  ];
}

CsPluginMeta csMetaForUpdate(
  List<Map<String, dynamic>> repos,
  CsUpdate update,
  WebUrl repoUrl,
) {
  for (final repo in repos) {
    if ((repo['url'] ?? '').toString() != repoUrl) continue;
    for (final meta in csCatalogOf(repo)) {
      if (meta.internalName == update.internalName) {
        return CsPluginMeta(
          internalName: meta.internalName,
          name: update.name,
          url: update.url,
          version: update.onlineVersion,
          language: meta.language,
          tvTypes: meta.tvTypes,
          iconUrl: meta.iconUrl,
          integrityHash: update.integrityHash.malformed ||
                  update.integrityHash.value != null
              ? update.integrityHash
              : meta.integrityHash,
        );
      }
    }
  }
  return CsPluginMeta(
    internalName: update.internalName,
    name: update.name,
    url: update.url,
    version: update.onlineVersion,
    integrityHash: update.integrityHash,
  );
}
