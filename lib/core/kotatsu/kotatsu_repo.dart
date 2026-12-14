import 'dart:convert';

import '../cache/dex_index_fetch.dart';
import '../cache/index_cache.dart';
import '../dexgate/dex_trust.dart' show IntegrityField, isSafeDexIdentityPart;
import '../mihon/mihon_extension_service.dart' show githubMirrors;
import 'kotatsu_repo_url.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Kotatsu classic plugin-JAR repository reading (ronde 57).
///
/// The one supported shape, proven live by index fetch only: a
/// Mihon-legacy style `index.min.json` array of plugin entries
/// `{name, pkg, version, code, apk, lang, nsfw, sha256,
/// sources[]}` where `apk` names a JAR under `apk/` in the repo
/// (verified: `apk/plugin.jar` answers, the repo-root spelling
/// 404s) and each `sources[]` entry is `{runtimeKey, name, lang,
/// contentType}` with `runtimeKey` the `MangaParserSource` enum
/// constant name inside the JAR. The JAR is unsigned and the
/// index carries no `signingKey`; its `sha256` proves the
/// download matches the index that was fetched, not the
/// publisher, so the DEX gate treats a first install as explicit
/// TOFU even when the hash matches (see dex_install).
///
/// Other Kotatsu shapes are rejected honestly before any
/// artifact download: the signed parsers-api v1 bundle
/// (`parsers-v1.json`), the native Kototoro
/// `ContentParserFactoryKt` plugin, compile-time libraries, and
/// the site catalogues (`{"sites":[...]}`) the owner's
/// documentation lists — none of those parse as entries here.
class KotatsuIndexSource {
  const KotatsuIndexSource({
    required this.runtimeKey,
    required this.name,
    required this.lang,
    required this.contentType,
    required this.nsfw,
    required this.novel,
  });

  final String runtimeKey;
  final String name;
  final String lang;
  final String contentType;

  /// Fail-closed: only an explicit manga-family content type is
  /// clean. HENTAI_MANGA/HENTAI, unknown and malformed are NSFW.
  final bool nsfw;

  /// NOVEL/BOOK text sources are outside the manga scope and
  /// are filtered out, never shown as broken manga.
  final bool novel;
}

class KotatsuRepoEntry {
  const KotatsuRepoEntry({
    required this.name,
    required this.pkg,
    required this.version,
    required this.code,
    required this.lang,
    required this.nsfw,
    required this.jarUrl,
    required this.sha256,
    required this.sources,
    required this.repoBaseUrl,
  });

  final String name;
  final String pkg;
  final String version;
  final int code;
  final String lang;

  /// Plugin-level label, fail-closed (only explicit 0/false is
  /// clean). Per-source labels live on [sources]; the plugin
  /// label alone never cleans a source.
  final bool nsfw;
  final String jarUrl;
  final IntegrityField sha256;
  final List<KotatsuIndexSource> sources;
  final RepoUrl repoBaseUrl;

  String get repoTag => kotatsuRepoTag(kotatsuRepoUrlKey(repoBaseUrl));
  String get artifactKey => kotatsuArtifactKey(repoTag, pkg);
  int get mangaSourceCount =>
      sources.where((s) => !s.novel).length;
  int get novelSourceCount => sources.where((s) => s.novel).length;
}

/// Thrown when an index is not the supported classic plugin-JAR
/// shape, so the UI can say so instead of showing an empty repo.
class KotatsuUnsupportedIndex implements Exception {
  const KotatsuUnsupportedIndex(this.shape);
  final String shape;
  @override
  String toString() =>
      'Unsupported Kotatsu repository shape ($shape). Only the '
      'classic plugin JAR index (index.min.json with plugin '
      'entries) is supported.';
}

class KotatsuRepo {
  static const Set<String> _cleanTypes = {
    'MANGA',
    'MANHWA',
    'MANHUA',
    'COMICS',
    'ONE_SHOT',
  };
  static const Set<String> _novelTypes = {'NOVEL', 'BOOK'};

  static bool isNovelType(String contentType) =>
      _novelTypes.contains(contentType.toUpperCase());

  static bool nsfwOfType(String contentType) =>
      !_cleanTypes.contains(contentType.toUpperCase());

  /// Plugin-level label: only explicit `0`/`false` is clean.
  static bool pluginNsfwOf(Object? raw) => raw != 0 && raw != false;

  /// Parses the classic plugin index. Throws
  /// [KotatsuUnsupportedIndex] for a recognisably different
  /// shape (site catalogue, parsers-v1 bundle manifest, HTML,
  /// non-list JSON) and returns entries for the supported one.
  /// Malformed entries inside a supported index are skipped;
  /// a malformed `sha256` stays malformed for the gate.
  static List<KotatsuRepoEntry> parseIndex(
    String json, {
    required RepoUrl repoBaseUrl,
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } catch (_) {
      throw const KotatsuUnsupportedIndex('not-json');
    }
    if (decoded is Map) {
      if (decoded.containsKey('sites')) {
        throw const KotatsuUnsupportedIndex('site-catalogue');
      }
      if (decoded.containsKey('parsers') ||
          decoded.containsKey('bundle') ||
          decoded.containsKey('version') &&
              decoded.containsKey('signature')) {
        throw const KotatsuUnsupportedIndex('parsers-v1-bundle');
      }
      throw const KotatsuUnsupportedIndex('object');
    }
    if (decoded is! List) {
      throw const KotatsuUnsupportedIndex('not-a-list');
    }
    final base = kotatsuRepoBaseUrl(repoBaseUrl);
    final byPkg = <String, KotatsuRepoEntry>{};
    for (final raw in decoded) {
      if (raw is! Map<String, dynamic>) continue;
      final entry = _entryFrom(raw, base);
      if (entry == null) continue;
      final existing = byPkg[entry.pkg];
      if (existing == null || entry.code > existing.code) {
        byPkg[entry.pkg] = entry;
      } else if (entry.code == existing.code) {
        // Same code, conflicting labels: NSFW reading wins per
        // source (sticky union), never the clean one.
        byPkg[entry.pkg] = _mergeSameCode(existing, entry);
      }
    }
    return byPkg.values.toList();
  }

  static KotatsuRepoEntry _mergeSameCode(
    KotatsuRepoEntry a,
    KotatsuRepoEntry b,
  ) {
    final bByKey = {for (final s in b.sources) s.runtimeKey: s};
    return KotatsuRepoEntry(
      name: a.name,
      pkg: a.pkg,
      version: a.version,
      code: a.code,
      lang: a.lang,
      nsfw: a.nsfw || b.nsfw,
      jarUrl: a.jarUrl,
      sha256: a.sha256.malformed ? a.sha256 : b.sha256,
      sources: [
        for (final s in a.sources)
          KotatsuIndexSource(
            runtimeKey: s.runtimeKey,
            name: s.name,
            lang: s.lang,
            contentType: s.contentType,
            nsfw: s.nsfw || (bByKey[s.runtimeKey]?.nsfw ?? true),
            novel: s.novel,
          ),
      ],
      repoBaseUrl: a.repoBaseUrl,
    );
  }

  static KotatsuRepoEntry? _entryFrom(
    Map<String, dynamic> m,
    String base,
  ) {
    final pkg = m['pkg'];
    final apk = m['apk'];
    final name = m['name'];
    final version = m['version'];
    final code = m['code'];
    if (pkg is! String ||
        apk is! String ||
        name is! String ||
        version is! String ||
        code is! num) {
      return null;
    }
    if (!isSafeDexIdentityPart(pkg) || code.toInt() <= 0) return null;
    // The artifact field must name a plain JAR file; traversal,
    // absolute URLs and other extensions are a different shape.
    if (apk.contains('/') ||
        apk.contains(r'\') ||
        apk.contains('..') ||
        !apk.toLowerCase().endsWith('.jar')) {
      return null;
    }
    final sources = <KotatsuIndexSource>[];
    final rawSources = m['sources'];
    if (rawSources is List) {
      for (final raw in rawSources) {
        if (raw is! Map<String, dynamic>) continue;
        final key = raw['runtimeKey'];
        if (key is! String || key.isEmpty) continue;
        final type = raw['contentType'] is String
            ? raw['contentType'] as String
            : '';
        sources.add(
          KotatsuIndexSource(
            runtimeKey: key,
            name: raw['name'] is String ? raw['name'] as String : key,
            lang: raw['lang'] is String ? raw['lang'] as String : '',
            contentType: type,
            nsfw: nsfwOfType(type),
            novel: isNovelType(type),
          ),
        );
      }
    }
    // A plugin entry with no usable source list is not the
    // supported shape (a native Kototoro entry or a foreign
    // index must not install as an empty bundle).
    if (sources.isEmpty) return null;
    return KotatsuRepoEntry(
      name: name,
      pkg: pkg,
      version: version,
      code: code.toInt(),
      lang: m['lang'] is String ? m['lang'] as String : '',
      nsfw: pluginNsfwOf(m['nsfw']),
      // Verified layout: index at repo root, artifact under apk/.
      jarUrl: '$base/apk/${Uri.encodeComponent(apk)}',
      sha256: IntegrityField.parse(m['sha256'] ?? m['hash']),
      sources: sources,
      repoBaseUrl: RepoUrl(base),
    );
  }

  /// Fetches `index.min.json` only, through the ronde-55 index
  /// cache (12h TTL, ETag, stale-on-error labelled, validator =
  /// this parser, so an unsupported shape never overwrites a
  /// good cached index). GitHub-raw mirrors like the other DEX
  /// paths. Throws on fetch failure / unsupported shape.
  static Future<List<KotatsuRepoEntry>> fetchIndex(
    RepoUrl repoBaseUrl, {
    bool force = false,
    IndexCache? indexCache,
    IndexFetcher? fetcher,
  }) async {
    final base = kotatsuRepoBaseUrl(repoBaseUrl);
    final direct = '$base/index.min.json';
    final entries = await fetchDexIndex<KotatsuRepoEntry>(
      ecosystem: 'kotatsu',
      repoBaseUrl: RepoUrl(base),
      candidateGroups: [
        [
          (url: direct, isPb: false),
          for (final mirror in githubMirrors(WebUrl(direct)))
            (url: mirror, isPb: false),
        ],
      ],
      parse: (bytes, isPb) {
        final text = dexIndexText(bytes);
        if (text.trim().isEmpty) return const [];
        return parseIndex(text, repoBaseUrl: RepoUrl(base));
      },
      force: force,
      indexCache: indexCache,
      fetcher: fetcher,
    );
    if (entries.isEmpty) {
      throw const KotatsuUnsupportedIndex('no-usable-entries');
    }
    return entries;
  }
}
