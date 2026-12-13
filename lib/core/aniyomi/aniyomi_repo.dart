import 'dart:convert';

import 'package:dio/dio.dart';

import '../di/injector.dart';
import '../hive/source_icon_store.dart';
// The manga twin's fetcher already walks index.pb → index.json →
// index.min.json and hands back this same entry type, so reuse its parsers
// rather than keeping a second copy of the wire logic here. Dart allows the
// import cycle; there are no top-level initialisers to order.
import '../mihon/mihon_repo.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../dexgate/dex_trust.dart' show IntegrityField;

/// A single anime source entry within a repo index entry.
class AniyomiRepoSource {
  const AniyomiRepoSource({
    required this.id,
    required this.lang,
    required this.name,
    required this.baseUrl,
  });

  final EntityNumericId id;
  final String lang;
  final String name;
  final BaseUrl baseUrl;

  factory AniyomiRepoSource.fromJson(Map<String, dynamic> json) {
    // Present value versus missing/null fallback per field; a
    // wrong-typed value still throws through the original cast.
    // (A whole-map pattern would not match when a key is absent,
    // while absent keys legitimately default here.)
    return AniyomiRepoSource(
      id: EntityNumericId(switch (json['id']) {
        num value => value.toInt(),
        final other => (other as num).toInt(),
      }),
      lang: switch (json['lang']) {
        String value => value,
        null => '',
        final other => (other as String?) ?? '',
      },
      name: switch (json['name']) {
        String value => value,
        null => '',
        final other => (other as String?) ?? '',
      },
      baseUrl: BaseUrl(switch (json['baseUrl']) {
        String value => value,
        null => '',
        final other => (other as String?) ?? '',
      }),
    );
  }
}

/// One extension entry from an Aniyomi repository `index.min.json`.
///
/// [apkUrl] is computed from [repoBaseUrl] and [apk] and is not stored in the
/// JSON itself.
class AniyomiRepoEntry {
  AniyomiRepoEntry({
    required this.name,
    required this.pkg,
    required this.apk,
    required this.lang,
    required this.version,
    required this.code,
    required this.nsfw,
    required this.sources,
    required RepoUrl repoBaseUrl,
    DownloadUrl absoluteApkUrl = const DownloadUrl(''),
    ImageUrl absoluteIconUrl = const ImageUrl(''),
    this.signingKey = const IntegrityField.absent(),
    this.apkHash = const IntegrityField.absent(),
    this.isNovel,
    this.contentWarningUnspecified = false,
    this.description = '',
    this.sourceDir = '',
    this.assetsDir = '',
  })  : apkUrl = DownloadUrl(absoluteApkUrl.startsWith('http')
            ? absoluteApkUrl
            : '${AniyomiRepo.normalizeBase(repoBaseUrl)}/apk/$apk'),
        iconUrl = ImageUrl(absoluteIconUrl.startsWith('http')
            ? absoluteIconUrl
            : '${AniyomiRepo.normalizeBase(repoBaseUrl)}/icon/$pkg.png');

  final String name;
  final String pkg;
  final String apk;
  final String lang;
  final String version;
  final int code;

  /// [nsfw] is stored as 0/1 int in `index.min.json`; mapped to bool here.
  final bool nsfw;
  final List<AniyomiRepoSource> sources;

  /// Full URL to download the extension APK.
  ///
  /// Normally derived from the repo base + [apk]
  /// (`https://raw.githubusercontent.com/owner/repo/branch/apk/ext-v1.0.apk`),
  /// which is where repos have historically kept their APKs. When the index
  /// carries an absolute link of its own that wins instead: Keiyoushi now
  /// publishes to GitHub Releases under a per-build tag
  /// (`.../releases/download/88e1412-0/ext-v1.6.4.apk`) that cannot be
  /// reconstructed from the base — rebuilding the old path 404s on all ~1400
  /// of its extensions, so nothing installs.
  final DownloadUrl apkUrl;

  /// Full URL to the extension's icon.
  ///
  /// Repos keep these in an `icon/` folder named after the package, which is
  /// how the picker gets a real logo instead of a letter tile. The newer
  /// index carries its own absolute link (same reason as [apkUrl]) and that
  /// wins when present. Not every repo publishes icons — a 404 here is
  /// expected and just falls back to the letter.
  final ImageUrl iconUrl;

  /// Repo-level signer fingerprint declared by a modern index
  /// (`signingKey`), absent on legacy indexes, malformed when the index
  /// declares a value that is not a SHA-256 fingerprint. The DEX trust
  /// gate compares the downloaded APK's signer against this on install.
  final IntegrityField signingKey;

  /// Per-extension file hash declared by the index, when a format ever
  /// provides one. No current Aniyomi/Mihon index does; the field exists
  /// so a future declaration is verified instead of dropped.
  final IntegrityField apkHash;

  /// NovelSourcery fork field `isNovel` (protobuf field 8000 / JSON key).
  /// Null when the index does not declare it (legacy indexes); the
  /// Tsundoku path then falls back to the `novelextension` package
  /// segment, and the Mihon path must never treat true as manga.
  final bool? isNovel;

  /// True when a modern index declares contentWarning UNSPECIFIED.
  /// Mihon keeps its historical unflagged treatment; Tsundoku treats
  /// unspecified as NSFW (fail closed, ronde 53).
  final bool contentWarningUnspecified;

  /// IReader index fields (ronde 54), carried for display/provenance
  /// only; empty for every other ecosystem's index.
  final String description;
  final String sourceDir;
  final String assetsDir;

  /// Copy with a different NSFW flag, preserving every install field.
  AniyomiRepoEntry withNsfw(bool value) => AniyomiRepoEntry(
    name: name,
    pkg: pkg,
    apk: apk,
    lang: lang,
    version: version,
    code: code,
    nsfw: value,
    sources: sources,
    repoBaseUrl: RepoUrl(apkUrl),
    absoluteApkUrl: apkUrl,
    absoluteIconUrl: iconUrl,
    signingKey: signingKey,
    apkHash: apkHash,
    isNovel: isNovel,
    contentWarningUnspecified: contentWarningUnspecified,
    description: description,
    sourceDir: sourceDir,
    assetsDir: assetsDir,
  );
}

/// Utilities for reading Aniyomi extension repository index files.
class AniyomiRepo {
  /// Index file names in preference order, the same list the Mihon fetcher
  /// walks.
  ///
  /// `index.pb` first: it is the same data as `index.json` (~13x smaller on the
  /// wire) and modern AniYomi repos publish it. `index.min.json` is last
  /// because it is the legacy Tachiyomi shape and its maintainers commonly
  /// reduce it to a stub — e.g. `Secozzi/aniyomi-extensions` serves a
  /// one-line "switch to Animiru 0.20+" there while `index.json` still lists 3
  /// real extensions, so reading ONLY this file made that repo look empty.
  static const List<String> _indexFiles = [
    'index.pb',
    'index.json',
    'index.min.json',
  ];

  /// Normalises a repo base URL to the DIRECTORY that holds `index.min.json`
  /// and the `apk/` folder. Users (and older saved repos) sometimes store the
  /// full index URL (`.../main/index.min.json`) instead of the directory
  /// (`.../main`); left as-is that produces a broken `.../index.min.json/apk/…`
  /// download URL that 404s on every mirror. Strips a trailing index filename
  /// — `/index.min.json`, `/index.json` or `/index.pb` — and any trailing
  /// slash. Shared with Mihon, which prefers `index.pb`.
  static String normalizeBase(String base) {
    var b = base.trim();
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    // People paste the link to the index file itself, not the folder holding
    // it, so strip a trailing index filename. Listed longest-first so
    // `index.min.json` isn't half-matched by `index.json`. `index.pb` belongs
    // here too — it's the file the fetcher now prefers, so it's the most
    // likely thing to be pasted; leaving it out meant the app asked for
    // `.../index.pb/index.pb` and the repo just 404'd.
    for (final name in const [
      '/index.min.json',
      '/index.json',
      '/index.pb',
    ]) {
      if (b.endsWith(name)) {
        b = b.substring(0, b.length - name.length);
        break;
      }
    }
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    return b;
  }

  /// Parses an `index.min.json` JSON array string into a list of
  /// [AniyomiRepoEntry].
  ///
  /// Malformed individual entries are skipped; a totally invalid [json] string
  /// returns an empty list. Never throws.
  static List<AniyomiRepoEntry> parseIndex(
    String json, {
    required RepoUrl repoBaseUrl,
  }) {
    final entries = <AniyomiRepoEntry>[];
    try {
      // A non-list top level still fails through the original cast
      // and is swallowed by the outer catch as an empty list.
      final list = switch (jsonDecode(json)) {
        List<dynamic> value => value,
        final other => other as List<dynamic>,
      };
      for (final raw in list) {
        try {
          final m = switch (raw) {
            Map<String, dynamic> value => value,
            final other => other as Map<String, dynamic>,
          };
          final sources = <AniyomiRepoSource>[];
          // Missing/null/non-list sources keep the old empty list;
          // only a real list is walked, skipping malformed sources.
          if (m['sources'] case final List<dynamic> rawSources) {
            for (final s in rawSources) {
              try {
                sources.add(
                  AniyomiRepoSource.fromJson(switch (s) {
                    Map<String, dynamic> value => value,
                    final other => other as Map<String, dynamic>,
                  }),
                );
              } catch (_) {
                // skip malformed source entry
              }
            }
          }
          entries.add(
            AniyomiRepoEntry(
              name: switch (m['name']) {
                String value => value,
                null => '',
                final other => (other as String?) ?? '',
              },
              pkg: switch (m['pkg']) {
                String value => value,
                null => '',
                final other => (other as String?) ?? '',
              },
              apk: switch (m['apk']) {
                String value => value,
                null => '',
                final other => (other as String?) ?? '',
              },
              lang: switch (m['lang']) {
                String value => value,
                null => '',
                final other => (other as String?) ?? '',
              },
              version: switch (m['version']) {
                String value => value,
                null => '',
                final other => (other as String?) ?? '',
              },
              code: switch (m['code']) {
                num value => value.toInt(),
                null => 0,
                final other => (other as num?)?.toInt() ?? 0,
              },
              nsfw: switch (m['nsfw']) {
                num value when value.toInt() != 0 => true,
                num _ => false,
                null => false,
                final other => ((other as num?)?.toInt() ?? 0) != 0,
              },
              sources: sources,
              repoBaseUrl: repoBaseUrl,
              // Legacy indexes normally declare no integrity, but when a
              // field is present it is read and verified, never dropped
              // (R52 review MEDIUM-2). Empty/malformed stays malformed.
              signingKey: IntegrityField.parse(m['signingKey']),
              apkHash: IntegrityField.parse(
                m.containsKey('sha256')
                    ? m['sha256']
                    : m.containsKey('hash')
                    ? m['hash']
                    : m['checksum'],
              ),
              // Legacy novel indexes carry no isNovel field; the
              // novelextension package segment is their type marker.
              isNovel: (m['pkg'] as String? ?? '').contains(
                '.novelextension.',
              )
                  ? true
                  : null,
            ),
          );
        } catch (_) {
          // skip malformed entry; continue with the rest
        }
      }
    } catch (_) {
      // totally invalid JSON - return empty
    }
    return entries;
  }

  /// Fetches and parses the index for [repoBaseUrl].
  ///
  /// Tries `index.pb`, then `index.json`, then `index.min.json` — each direct
  /// first and then through the jsDelivr mirror when the host is
  /// `raw.githubusercontent.com` (blocked on some devices; non-githubusercontent
  /// bases skip the fallback).
  ///
  /// Only an *unreachable* file (network error, 404, any non-2xx, empty body)
  /// falls through to the next one, so `index.min.json` is reached exactly when
  /// the repo never published a modern index — the case that fallback exists
  /// for. A reachable but unparseable `index.pb` also falls through (it is just
  /// a mirror of `index.json`), but a reachable, non-empty JSON index that won't
  /// parse THROWS [MihonRepoException] instead: that is a schema change and it
  /// must be seen rather than hidden behind a legacy stub.
  ///
  /// Like the Mihon fetcher, this no longer degrades to an empty list — an
  /// empty repo and a broken one have to look different to the user.
  static Future<List<AniyomiRepoEntry>> fetchIndex(RepoUrl repoBaseUrl) async {
    final dio = sl<Dio>();
    final base = normalizeBase(repoBaseUrl);
    // jsDelivr answers with `application/json`, which Dio would helpfully
    // decode into a Map and then fail to cast to String — force plain text.
    final text = Options(responseType: ResponseType.plain);

    /// jsDelivr mirror of [url], or null when it isn't a github-raw file.
    RepoUrl? jsDelivrUrl(WebUrl url) {
      final uri = Uri.tryParse(url);
      if (uri == null) return null;
      if (uri.host != 'raw.githubusercontent.com') return null;
      // Path segments: ['', owner, repo, branch, ...rest]
      final segs = uri.pathSegments;
      if (segs.length < 3) return null;
      final owner = segs[0];
      final repo = segs[1];
      final branch = segs[2];
      return RepoUrl('https://gcore.jsdelivr.net/gh/$owner/$repo@$branch/'
          '${segs.skip(3).join('/')}');
    }

    Object? lastError;
    for (final file in _indexFiles) {
      final isPb = file.endsWith('.pb');
      final direct = '$base/$file';
      final mirror = jsDelivrUrl(WebUrl(direct));
      for (final url in <String>[direct, ?mirror]) {
        if (isPb) {
          List<int>? bytes;
          try {
            final resp = await dio.get<List<int>>(
              url,
              options: Options(responseType: ResponseType.bytes),
            );
            if ((resp.statusCode ?? 0) < 300) bytes = resp.data;
          } catch (e) {
            lastError = e;
            continue;
          }
          if (bytes == null || bytes.isEmpty) continue;
          // Unlike the JSON below, a pb that won't decode does NOT fail the
          // repo: it's a smaller mirror of the identical index.json, so on any
          // decode error fall through.
          try {
            final entries = MihonRepo.parsePbIndex(bytes, repoBaseUrl: RepoUrl(base));
            // A pb that inflates to nothing decodes to zero entries rather than
            // throwing (Dart's gzip is lenient about garbage), and the same
            // data in index.json would have produced a repo. Falling through
            // here is what keeps that from being read as an empty repo.
            if (entries.isEmpty) {
              lastError = 'index.pb held no extensions';
              break;
            }
            // The index is the only place an extension's logo is named, so keep
            // the icon URLs on the way past — the source picker has no other
            // way to get one for an installed extension.
            SourceIconStore.recordAll(entries);
            return entries;
          } catch (e) {
            lastError = e;
            break; // give up on pb mirrors; move on to index.json
          }
        }

        String? body;
        try {
          final resp = await dio.get<String>(url, options: text);
          if ((resp.statusCode ?? 0) < 300) body = resp.data;
        } catch (e) {
          lastError = e;
          continue;
        }
        if (body == null || body.trim().isEmpty) continue;
        // Reachable and non-empty: this IS the repo's index, so a parse failure
        // is the answer and it propagates. Falling through to index.min.json
        // here would hide the next schema change behind whatever legacy stub
        // the repo still serves.
        final entries = MihonRepo.parseIndex(body, repoBaseUrl: RepoUrl(base));
        SourceIconStore.recordAll(entries);
        return entries;
      }
    }

    throw MihonRepoException(
      "couldn't read this repo's index — ${lastError ?? 'no response'}",
    );
  }
}
