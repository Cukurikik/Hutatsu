import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart'
    show aniyomiBaseUrlUsable;
import 'package:hutatsu/core/types/id_url_types.dart';

import 'kotatsu_repo_url.dart';

/// One manga source inside an installed Kotatsu plugin JAR, as
/// listed by the native bridge and enriched by the Dart service
/// (index NSFW label union, installed version).
class KotatsuSourceInfo {
  const KotatsuSourceInfo({
    required this.artifactKey,
    required this.runtimeKey,
    required this.name,
    required this.lang,
    required this.baseUrl,
    required this.pkg,
    required this.nsfw,
    this.contentType = '',
    this.broken = false,
    this.headers = const {},
    this.version = '',
    this.versionCode = 0,
  });

  /// `<repoTag>@<pkg>` of the owning plugin artifact.
  final String artifactKey;

  /// Enum constant name in the JAR (`MangaParserSource`), the
  /// stable key the index `sources[].runtimeKey` also carries.
  final String runtimeKey;
  final String name;
  final String lang;
  final BaseUrl baseUrl;

  /// False for non-HTTP/user-configured sources: kept, labelled
  /// not-usable-by-default, never used as Referer/fallback URL.
  /// Siklus73 RB2 parity with Aniyomi/MihonSourceInfo (same
  /// one-definition normalisation, siklus68/70/71/72).
  bool get hasUsableBaseUrl => aniyomiBaseUrlUsable(baseUrl);
  final String pkg;

  /// Effective NSFW flag: union of the index per-source label
  /// (sticky) and the native enum content type, fail-closed.
  final bool nsfw;

  /// Native enum content type name (MANGA/HENTAI/NOVEL/...).
  final String contentType;

  /// `@Broken` in the JAR. Broken sources are filtered out of
  /// registration; the flag stays visible for counting.
  final bool broken;
  final Map<String, String> headers;
  final String version;
  final int versionCode;

  String get repoTag =>
      parseKotatsuArtifactKey(artifactKey)?.repoTag ?? '';

  SourceId get sourceId =>
      SourceId(kotatsuSourceId(repoTag, runtimeKey));

  /// Channel key the native bridge resolves: artifact + runtime.
  String get channelKey => '$artifactKey/$runtimeKey';

  KotatsuSourceInfo withNsfw(bool value) => KotatsuSourceInfo(
    artifactKey: artifactKey,
    runtimeKey: runtimeKey,
    name: name,
    lang: lang,
    baseUrl: baseUrl,
    pkg: pkg,
    nsfw: value,
    contentType: contentType,
    broken: broken,
    headers: headers,
    version: version,
    versionCode: versionCode,
  );
}
