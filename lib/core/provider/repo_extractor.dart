import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// A single extractor entry declared in an optional sibling `extractors.json`
/// manifest next to a provider repo's `index.json`.
///
/// Kept as a sibling file so bare-array `index.json` manifests (like
/// `hutatsu-extensions`) remain 100% backward-compatible with older clients.
class RepoExtractor {
  const RepoExtractor({
    required this.id,
    required this.name,
    required this.version,
    required this.file,
    required this.hosts,
  });

  final EntityId id;
  final String name;
  final String version;
  final String file;
  final List<String> hosts;

  factory RepoExtractor.fromJson(Map<String, Object?> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final name = (json['name'] as String?)?.trim() ?? '';
    final version = (json['version'] as String?)?.trim() ?? '1.0.0';
    final file = (json['file'] as String?)?.trim() ?? '';
    final rawHosts = json['hosts'];
    if (id.isEmpty) {
      throw const FormatException('extractor missing required field: id');
    }
    if (name.isEmpty) {
      throw FormatException('extractor $id missing required field: name');
    }
    if (file.isEmpty) {
      throw FormatException('extractor $id missing required field: file');
    }
    if (rawHosts is! List || rawHosts.isEmpty) {
      throw FormatException('extractor $id must declare a non-empty hosts list');
    }
    final hosts = rawHosts
        .whereType<String>()
        .map((h) => h.trim().toLowerCase().replaceFirst(RegExp(r'^www\.'), ''))
        .where((h) => h.isNotEmpty)
        .toList(growable: false);
    if (hosts.isEmpty) {
      throw FormatException('extractor $id has no valid host strings');
    }
    return RepoExtractor(
      id: EntityId(id),
      name: name,
      version: version,
      file: file,
      hosts: hosts,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'version': version,
        'file': file,
        'hosts': hosts,
      };
}

/// Parses a bare-array `extractors.json` manifest body into [RepoExtractor]s.
List<RepoExtractor> parseExtractorsManifest(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! List) {
    throw const FormatException('extractors.json must be a JSON array');
  }
  return decoded
      .whereType<Map>()
      .map((m) => RepoExtractor.fromJson({for (final e in m.entries) '${e.key}': e.value}))
      .toList(growable: false);
}

/// Returns the sibling `extractors.json` URL for a given provider repo
/// manifest URL (e.g. `.../main/index.json` -> `.../main/extractors.json`).
WebUrl resolveExtractorIndexUrl(WebUrl manifestUrl) {
  final uri = Uri.parse(manifestUrl.trim());
  final segs = List<String>.from(uri.pathSegments);
  if (segs.isNotEmpty) segs.removeLast();
  final dir = segs.isEmpty ? '' : '${segs.join('/')}/';
  return WebUrl(uri.replace(path: '/${dir}extractors.json').toString());
}

/// Resolves an extractor's relative [RepoExtractor.file] against the manifest
/// directory, or passes through an absolute `http(s)` URL.
DownloadUrl resolveExtractorFileUrl(
  WebUrl manifestUrl,
  RepoExtractor extractor,
) {
  if (extractor.file.startsWith('http://') ||
      extractor.file.startsWith('https://')) {
    return DownloadUrl(extractor.file);
  }
  final uri = Uri.parse(manifestUrl.trim());
  final segs = List<String>.from(uri.pathSegments);
  if (segs.isNotEmpty) segs.removeLast();
  final dir = segs.isEmpty ? '' : '${segs.join('/')}/';
  return DownloadUrl(
    uri.replace(path: '/$dir${extractor.file}').toString(),
  );
}

/// Hosts already claimed by the bundled extractors loaded in the
/// injector (okru, mp4upload, streamlare, doodstream, blogger,
/// example_embed). A repo extractor declaring any of these is
/// skipped whole: repo code must never shadow a bundled extractor.
/// Normalized like [RepoExtractor.fromJson] (lowercase, no `www.`).
const Set<String> kBundledExtractorHosts = {
  'ok.ru', 'm.ok.ru', 'mobile.ok.ru', 'odnoklassniki.ru',
  'mp4upload.com',
  'streamlare.com', 'slwatch.co', 'slmaxed.com', 'sltube.org',
  'streamlare.cc',
  'dood.to', 'dood.so', 'dood.ws', 'dood.la', 'dood.li', 'dood.cx',
  'dood.sh', 'dood.wf', 'dood.yt', 'dood.pm', 'dood.re', 'dood.watch',
  'dood.work', 'doodstream.com', 'doods.pro', 'dsvplay.com',
  'ds2play.com', 'ds2video.com', 'd000d.com', 'd0000d.com',
  'dooood.com', 'vide0.net',
  'blogger.com',
  'embed.test',
};

/// Upper bound for one repo extractor JS file. Bundled extractors
/// are 0.7-2.8 KB; 512 KiB is two orders of magnitude of headroom
/// while still refusing a payload that is not an extractor script.
/// (IndexCache.defaultMaxBodyBytes, 16 MiB, is sized for whole
/// catalogues, not a single script.)
const int kMaxRepoExtractorJsBytes = 512 * 1024;

/// Outcome of [syncRepoExtractors].
class ExtractorSyncResult {
  const ExtractorSyncResult({
    required this.loaded,
    required this.failed,
    required this.notFound,
    this.skippedReserved = 0,
    this.fromCache = 0,
    this.skippedRemoved = false,
  });

  final int loaded;
  final int failed;
  final bool notFound;

  /// Extractors skipped because a declared host is bundled-owned.
  final int skippedReserved;

  /// Extractors loaded from the offline cache instead of the wire.
  final int fromCache;

  /// True when sync was skipped because the user removed the repo
  /// (seed marker done but repo no longer registered).
  final bool skippedRemoved;
}

/// Optionally fetches a repo's sibling `extractors.json` and loads each
/// extractor JS file through [onLoadExtractor].
///
/// HTTP 404 is treated as "repo declares no extractors" ([notFound] = true,
/// zero failures) so existing repos without `extractors.json` continue to
/// work unchanged.
Future<ExtractorSyncResult> syncRepoExtractors({
  required Dio dio,
  required WebUrl manifestUrl,
  required Future<void> Function(ExtractorId id, String jsSource) onLoadExtractor,
  Set<String> reservedHosts = kBundledExtractorHosts,
  int maxJsBytes = kMaxRepoExtractorJsBytes,
  Future<void> Function(RepoExtractor extractor, String jsSource)?
      onCacheExtractor,
}) async {
  final indexUrl = resolveExtractorIndexUrl(manifestUrl);
  final Response<String> indexRes;
  try {
    indexRes = await dio.get<String>(
      indexUrl,
      options: Options(responseType: ResponseType.plain),
    );
  } on DioException catch (e) {
    if (e.response?.statusCode == 404) {
      return const ExtractorSyncResult(loaded: 0, failed: 0, notFound: true);
    }
    return const ExtractorSyncResult(loaded: 0, failed: 1, notFound: false);
  }
  final body = indexRes.data ?? '';
  final List<RepoExtractor> extractors;
  try {
    extractors = parseExtractorsManifest(body);
  } on FormatException {
    return const ExtractorSyncResult(loaded: 0, failed: 1, notFound: false);
  }
  var loaded = 0;
  var failed = 0;
  var skippedReserved = 0;
  for (final ex in extractors) {
    if (ex.hosts.any(reservedHosts.contains)) {
      skippedReserved++;
      continue;
    }
    try {
      final fileUrl = resolveExtractorFileUrl(manifestUrl, ex);
      final jsRes = await dio.get<String>(
        fileUrl,
        options: Options(responseType: ResponseType.plain),
      );
      final jsSource = jsRes.data ?? '';
      if (jsSource.trim().isEmpty ||
          utf8.encode(jsSource).length > maxJsBytes) {
        failed++;
        continue;
      }
      await onLoadExtractor(ExtractorId(ex.id), jsSource);
      if (onCacheExtractor != null) {
        await onCacheExtractor(ex, jsSource);
      }
      loaded++;
    } catch (_) {
      failed++;
    }
  }
  return ExtractorSyncResult(
    loaded: loaded,
    failed: failed,
    notFound: false,
    skippedReserved: skippedReserved,
  );
}
