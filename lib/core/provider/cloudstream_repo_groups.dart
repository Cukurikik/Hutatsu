import 'package:hutatsu/core/types/id_url_types.dart';

import 'cloudstream_channel.dart';
import 'cloudstream_models.dart';
import 'cloudstream_source.dart';

/// A persisted CloudStream repo, its installable catalog, and the loaded sources
/// that belong to it. Built by CloudStreamManager.repoGroups for the grouped
/// Providers/CloudStream UI.
///   * [url]    — the repo manifest URL (empty for the synthetic "Other" group).
///   * [name]   — the repo's advertised name.
///   * [owner]  — parsed from the URL (GitHub owner, else the host).
///   * [catalog]— every plugin the repo advertises (install one by one).
///   * [sources]— the loaded providers that belong to this repo.
class CsRepoGroup {
  const CsRepoGroup({
    required this.url,
    required this.name,
    required this.owner,
    required this.catalog,
    required this.sources,
  });

  final WebUrl url;
  final String name;
  final String owner;
  final List<CsPluginMeta> catalog;
  final List<CloudStreamProvider> sources;
}

/// Parses the repo owner from [url]: the GitHub owner for
/// `raw.githubusercontent.com/<owner>/...` or `github.com/<owner>/...`,
/// otherwise the URL host. Empty when unparseable.
String csRepoOwner(WebUrl url) {
  if (url.isEmpty) return '';
  final uri = Uri.tryParse(url);
  if (uri == null) return '';
  final host = uri.host.toLowerCase();
  if (host == 'raw.githubusercontent.com' ||
      host == 'github.com' ||
      host == 'www.github.com') {
    if (uri.pathSegments.isNotEmpty && uri.pathSegments.first.isNotEmpty) {
      return uri.pathSegments.first;
    }
  }
  return uri.host;
}

/// [all] true = every repo and plugin on the device, whoever has it (for
/// attributing a source to its repo); false = the active profile's view.
List<CsRepoGroup> csRepoGroups({
  required List<Map<String, dynamic>> repos,
  required Iterable<CloudStreamProvider> providers,
  required bool all,
  required bool Function(WebUrl url) repoVisible,
  required bool Function(CloudStreamProvider provider) owned,
}) {
  final groups = <CsRepoGroup>[];
  final claimed = <String>{}; // sourceIds already placed in a repo group

  for (final repo in repos) {
    final repoUrl = (repo['url'] ?? '').toString();
    if (!all && !repoVisible(WebUrl(repoUrl))) continue;
    final repoTag = csRepoTag(RepoUrl(repoUrl));
    final files = <String>{};
    final rawFiles = repo['files'];
    if (rawFiles is List) {
      for (final f in rawFiles) {
        files.add('$f');
      }
    }
    final catalog = csCatalogOf(repo);
    // A repo's plugins by internalName (catalog + legacy file ids) — used to
    // attribute LEGACY (un-tagged) sources, where we can't tell repos apart.
    final internalNames = <String>{
      for (final p in catalog) p.internalName,
      for (final f in files) f.split('@').first,
    };
    final sources = <CloudStreamProvider>[];
    for (final p in providers) {
      final sp = p.sourcePlugin;
      if (sp == null || claimed.contains(p.sourceId)) continue;
      if (!all && !owned(p)) continue;
      // Tagged file id → belongs to EXACTLY the repo whose url hashes to its
      // tag, so a same-named plugin from two repos no longer lands in both
      // groups (which made one toggle look like it moved the other). Legacy
      // un-tagged ids fall back to internalName matching.
      final tagged = '@'.allMatches(sp).length >= 2;
      final matches = tagged
          ? sp.endsWith('@$repoTag')
          : internalNames.contains(sp.split('@').first);
      if (matches) {
        sources.add(p);
        claimed.add(p.sourceId);
      }
    }
    groups.add(
      CsRepoGroup(
        url: WebUrl((repo['url'] ?? '').toString()),
        name: (repo['name'] ?? '').toString(),
        owner: csRepoOwner(WebUrl((repo['url'] ?? '').toString())),
        catalog: catalog,
        sources: sources,
      ),
    );
  }

  final orphans = providers
      .where((p) => !claimed.contains(p.sourceId) && (all || owned(p)))
      .toList();
  if (orphans.isNotEmpty) {
    groups.add(
      CsRepoGroup(
        url: WebUrl(''),
        name: 'Other',
        owner: '',
        catalog: const [],
        sources: orphans,
      ),
    );
  }
  return groups;
}
