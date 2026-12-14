import 'dart:convert';

import 'package:hive/hive.dart';

import '../cache/index_cache.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// One entry from the LNReader plugin index (`plugins.min.json`) — a novel
/// source plugin's install metadata. The novel-side twin of
/// `MihonSourceInfo` (`lib/core/mihon/mihon_source_info.dart`), but simpler:
/// Hive-serializable as a plain Map (see [toMap]/[fromMap]) rather than a
/// registered TypeAdapter, same choice `ProviderRegistryEntry`
/// (`lib/core/provider/provider_registry.dart`) makes for its box.
class LnReaderPluginMeta {
  const LnReaderPluginMeta({
    required this.id,
    required this.name,
    required this.site,
    required this.lang,
    required this.version,
    required this.url,
    required this.iconUrl,
  });

  final EntityId id;
  final String name;
  final String site;
  final String lang;
  final String version;

  /// The plugin's JS source file — what [LnReaderExtensionService.install]
  /// downloads.
  final WebUrl url;
  final ImageUrl iconUrl;

  factory LnReaderPluginMeta.fromMap(Map<dynamic, dynamic> j) =>
      LnReaderPluginMeta(
        id: EntityId((j['id'] as String?) ?? ''),
        name: (j['name'] as String?) ?? '',
        site: (j['site'] as String?) ?? '',
        lang: (j['lang'] as String?) ?? '',
        version: (j['version'] as String?) ?? '',
        url: WebUrl((j['url'] as String?) ?? ''),
        iconUrl: ImageUrl((j['iconUrl'] as String?) ?? ''),
      );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'site': site,
    'lang': lang,
    'version': version,
    'url': url,
    'iconUrl': iconUrl,
  };
}

/// Fetches a user-added LNReader plugin index and installs/stores novel-source
/// plugins in the `lnreader_plugins` Hive box — the novel twin of
/// `MihonExtensionService`'s repo-index + install tracking. Deliberately
/// duplicated rather than shared, same rationale as every other *Reader/
/// *Mihon twin in this codebase (see `mihon_extension_service.dart`).
///
/// Ships with no built-in catalog and seeds no repository — the add-repo
/// dialog's one-tap suggestion only adds on an explicit tap, like every
/// other source ecosystem in this app. [fetchIndex] only ever reads a URL
/// the user added themselves (tracked in the `lnreader_repos` Hive box by
/// `LnReaderSourcesScreen`, `lib/features/sources/lnreader_sources_screen.dart`).
///
/// Unlike Mihon (native APKs, installed through a MethodChannel), an
/// LNReader plugin is just a JS source file: [install] downloads it via
/// [httpGet] and stores the source itself (not just a path) in the box,
/// keyed by plugin id, so `LnReaderManager` can load it into the QuickJS
/// runtime without a second network round trip.
///
/// [httpGet] is injected — rather than reaching for a shared Dio/http client
/// directly — so this class and its tests stay decoupled from the app's HTTP
/// stack. Task 6 wires the real implementation.
///
/// Assumes the [boxName] box is already open (opened by
/// `LnReaderManager.init()`); this class never opens or closes it itself.
class LnReaderExtensionService {
  LnReaderExtensionService({
    required this.httpGet,
    IndexCache? indexCache,
    IndexFetcher? indexFetcher,
  }) : _indexCache = indexCache,
       _indexFetcher = indexFetcher;

  final Future<String> Function(WebUrl url) httpGet;

  /// Ronde 55 persistent index cache. Null keeps the plain
  /// [httpGet] path (unit tests); production injects the shared
  /// cache + Dio transport for TTL/ETag/stale-on-error.
  final IndexCache? _indexCache;
  final IndexFetcher? _indexFetcher;
  final Map<String, IndexCacheFreshness> _indexStatus = {};

  IndexCacheFreshness? indexStatus(ApiUrl indexUrl) =>
      _indexStatus[indexUrl];
  bool indexIsStale(ApiUrl indexUrl) =>
      _indexStatus[indexUrl] == IndexCacheFreshness.stale;

  static List<LnReaderPluginMeta> parseIndexBody(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! List) {
      throw const FormatException('LNReader index is not a JSON array');
    }
    return decoded.whereType<Map>().map(LnReaderPluginMeta.fromMap).toList();
  }

  /// Hive box name for installed plugins. Each entry is a Map:
  /// `{id, name, site, lang, version, url, iconUrl, js}`, keyed by
  /// [LnReaderPluginMeta.id].
  static const String boxName = 'lnreader_plugins';

  Box<Map> get _box => Hive.box<Map>(boxName);

  /// Fetches and parses the plugin index at [indexUrl] — a JSON array of
  /// `{id, name, site, lang, version, url, iconUrl}`, same shape the LNReader
  /// app's own repos publish (e.g. `.../plugins/v3.0.0/.dist/plugins.min.json`).
  Future<List<LnReaderPluginMeta>> fetchIndex(
    ApiUrl indexUrl, {
    bool force = false,
  }) async {
    final cache = _indexCache;
    if (cache == null) {
      return parseIndexBody(await httpGet(WebUrl(indexUrl)));
    }
    final uri = Uri.tryParse(indexUrl);
    if (uri == null || uri.host.isEmpty) {
      throw const FormatException('LNReader index URL is not valid');
    }
    List<LnReaderPluginMeta>? parsed;
    final result = await cache.getOrFetch(
      ecosystem: 'lnreader',
      url: uri,
      ttl: IndexCacheTtl.jsIndex,
      force: force,
      fetcher: _indexFetcher,
      validate: (bytes) {
        parsed = parseIndexBody(utf8.decode(bytes));
        // An empty index never overwrites a good one.
        return parsed!.isNotEmpty;
      },
    );
    _indexStatus[indexUrl] = result.freshness;
    cache.recordRepoStatus('lnreader', indexUrl, result.freshness);
    return parsed ?? parseIndexBody(utf8.decode(result.bytes));
  }

  /// Downloads [meta.url]'s JS source and stores it alongside [meta] in the
  /// box, keyed by [meta.id]. Overwrites any existing install of the same id.
  Future<void> install(LnReaderPluginMeta meta) async {
    final js = await httpGet(meta.url);
    await _box.put(meta.id, {...meta.toMap(), 'js': js});
  }

  /// All installed plugins' metadata (without their JS source).
  List<LnReaderPluginMeta> installed() =>
      _box.values.map(LnReaderPluginMeta.fromMap).toList();

  /// Removes the installed plugin with [id], if any.
  Future<void> uninstall(EntityId id) => _box.delete(id);

  /// The stored JS source for the installed plugin [id], or null when not
  /// installed.
  String? jsFor(EntityId id) => _box.get(id)?['js'] as String?;
}
