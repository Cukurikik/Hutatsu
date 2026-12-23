import 'dart:convert';

import '../aniyomi/aniyomi_repo.dart';
import '../cache/dex_index_fetch.dart';
import '../cache/index_cache.dart';
import '../dexgate/dex_trust.dart' show IntegrityField;
import '../aniyomi/source_icon_store.dart';
import '../mihon/mihon_extension_service.dart' show githubMirrors;
import 'package:hutatsu/core/types/id_url_types.dart';

/// IReader (novel DEX) repository reading, ronde 54.
///
/// The index is the legacy flat JSON array published by
/// IReaderorg/IReader-extensions on branch `repov2`
/// (`index.min.json`): one object per extension with fields
/// pkg/apk/name/id/lang/code/version/description/nsfw/sourceDir and
/// optional assetsDir. It declares no signingKey, hash,
/// contentWarning or isNovel, so a first install is always TOFU
/// behind the ronde-52 DEX trust gate — there is no indexVerified
/// path for this format unless a future index declares integrity
/// fields, which are then forwarded to the gate (malformed stays
/// malformed, never absent).
///
/// Entries map onto the shared [AniyomiRepoEntry] so the install
/// service, gate, backup and UI twins do not branch on entry type.
/// One APK is one source, so `sources` carries exactly the index
/// id/name/lang.
class IReaderRepo {
  // The wasu-code novel-compat meta-extensions are
  // novelextension-shaped packages, not `ireader.<slug>.<lang>`,
  // so they never parse through this door — that is the package
  // type proof below, not a nested-adapter block. Per owner
  // decision 14 Dec 2026 they install through the normal
  // Tsundoku path behind the full DEX gate; nested code they
  // load is outside the gate and unverified.

  /// The package shape every entry in the official index carries:
  /// `ireader.<slug>.<lang>`. A manual repo must not smuggle another
  /// ecosystem's package through the IReader door, so anything else
  /// is not an IReader entry at all.
  static final RegExp pkgPattern = RegExp(
    r'^ireader\.[a-z0-9_]+\.[a-z]{2,}$',
  );

  static bool isIReaderPkg(String pkg) => pkgPattern.hasMatch(pkg);

  /// Supported extension libVersions. The version string is
  /// `<libVersion>.<code>`; the official index is libVersion 2 with
  /// a few libVersion 1 stragglers. Anything outside 1..2 was built
  /// against a host surface this build does not vendor.
  static bool isSupportedLibVersion(String version) {
    final head = version.split('.').first;
    final lib = int.tryParse(head);
    return lib != null && lib >= 1 && lib <= 2;
  }

  /// An entry this path may install: IReader package shape and
  /// supported libVersion. Checked before any
  /// download in the install service; the loader re-proves type
  /// from the APK manifest natively.
  static bool isInstallableEntry(AniyomiRepoEntry e) =>
      isIReaderPkg(e.pkg) && isSupportedLibVersion(e.version);

  /// NSFW rule, fail closed: only an explicit boolean false is
  /// clean. True, absent, or any other shape is NSFW — the biner
  /// label is the only signal this index carries, and a missing or
  /// malformed one is not a safety claim. A future contentWarning
  /// is only clean when it explicitly declares SAFE; MIXED/NSFW/
  /// UNSPECIFIED, an unknown value, wrong case, or a malformed
  /// shape all flag the entry.
  static bool nsfwOf(Map<String, dynamic> m) {
    final warning = m['contentWarning'];
    if (warning != null &&
        warning != 'SAFE' &&
        warning != 'CONTENT_WARNING_SAFE') {
      return true;
    }
    return m['nsfw'] != false;
  }

  /// Parses the flat legacy index. Malformed entries are skipped;
  /// a non-list top level yields an empty list. Never throws.
  ///
  /// Duplicate packages dedupe to the highest `code`; on a code tie
  /// with conflicting NSFW labels the NSFW reading wins (the
  /// official index really contains such a conflict).
  static List<AniyomiRepoEntry> parseIndex(
    String json, {
    required RepoUrl repoBaseUrl,
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } catch (_) {
      return const [];
    }
    if (decoded is! List) return const [];
    final base = AniyomiRepo.normalizeBase(repoBaseUrl);
    final byPkg = <String, AniyomiRepoEntry>{};
    for (final raw in decoded) {
      if (raw is! Map<String, dynamic>) continue;
      final entry = _entryFrom(raw, base);
      if (entry == null) continue;
      final existing = byPkg[entry.pkg];
      if (existing == null || entry.code > existing.code) {
        byPkg[entry.pkg] = entry;
      } else if (entry.code == existing.code &&
          entry.nsfw &&
          !existing.nsfw) {
        byPkg[entry.pkg] = existing.withNsfw(true);
      }
    }
    return byPkg.values.toList();
  }

  static AniyomiRepoEntry? _entryFrom(Map<String, dynamic> m, String base) {
    final pkg = m['pkg'];
    final apk = m['apk'];
    final name = m['name'];
    final lang = m['lang'];
    final version = m['version'];
    final code = m['code'];
    final id = m['id'];
    if (pkg is! String ||
        apk is! String ||
        name is! String ||
        lang is! String ||
        version is! String ||
        code is! num ||
        id is! num) {
      return null;
    }
    if (!isIReaderPkg(pkg)) {
      return null;
    }
    // Three official apk names contain spaces; the download URL
    // must carry them percent-encoded or the fetch 404s.
    final apkUrl = '$base/apk/${Uri.encodeComponent(apk)}';
    return AniyomiRepoEntry(
      name: name,
      pkg: pkg,
      apk: apk,
      lang: lang,
      version: version,
      code: code.toInt(),
      nsfw: nsfwOf(m),
      sources: [
        AniyomiRepoSource(
          id: EntityNumericId(id.toInt()),
          lang: lang,
          name: name,
          baseUrl: const BaseUrl(''),
        ),
      ],
      repoBaseUrl: RepoUrl(base),
      absoluteApkUrl: DownloadUrl(apkUrl),
      // No icon field in this index; the derived icon URL simply
      // 404s to the letter tile when the repo publishes none.
      signingKey: IntegrityField.parse(m['signingKey']),
      apkHash: IntegrityField.parse(m['sha256'] ?? m['hash']),
      description: m['description'] is String
          ? m['description'] as String
          : '',
      sourceDir: m['sourceDir'] is String ? m['sourceDir'] as String : '',
      assetsDir: m['assetsDir'] is String ? m['assetsDir'] as String : '',
    );
  }

  /// Fetches `index.min.json` only — this format has no index.pb or
  /// index.json form, and guessing at them would let another
  /// ecosystem's index answer here. GitHub-raw mirrors are tried
  /// like the other DEX paths.
  static Future<List<AniyomiRepoEntry>> fetchIndex(
    RepoUrl repoBaseUrl, {
    bool force = false,
    IndexCache? indexCache,
    IndexFetcher? fetcher,
  }) async {
    final base = AniyomiRepo.normalizeBase(repoBaseUrl);
    final direct = '$base/index.min.json';
    try {
      final entries = await fetchDexIndex<AniyomiRepoEntry>(
        ecosystem: 'ireader',
        repoBaseUrl: repoBaseUrl,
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
          // parseIndex swallows shape errors into an empty list;
          // the cache validator treats empty as unusable, so a
          // broken body tries the mirrors and then fails honestly
          // instead of rendering as an empty repo, and never
          // overwrites a good cached index.
          return parseIndex(text, repoBaseUrl: RepoUrl(base));
        },
        force: force,
        indexCache: indexCache,
        fetcher: fetcher,
      );
      SourceIconStore.recordAll(entries);
      return entries;
    } on DexIndexFetchException catch (e) {
      throw e.cause ?? StateError('IReader index fetch failed');
    }
  }
}
