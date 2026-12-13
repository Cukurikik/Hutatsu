import 'dart:convert';

import 'suggested_repo_health.dart';
import 'suggested_repos.dart';

/// The bundled Stremio addon directory (ronde 50): the owner's
/// documented addon list as a searchable in-app directory, minus the
/// entries whose documented URL embeds a personal configuration or
/// token segment — those are never bundled, because republishing a
/// configured URL would hand someone's personal secret to every
/// install. Placeholder-configuration entries (an empty `{}`-style
/// segment) stay listed with an honest badge and a confirmation
/// before install; they are never installed silently as-is.
///
/// The directory is data, not activation: opening, searching, or
/// filtering it fetches and installs nothing, and no entry becomes
/// active until the user taps it, which runs the exact manual
/// install path. Cinemeta stays the only built-in addon and the
/// curated ronde-47 suggestions stay prominent in their own section;
/// the same eight also appear here once, badged Recommended.
///
/// Evidence is three-tier and never mixed:
/// * proven — the curated manifest verification (ronde 47) or a
///   manifest fetched lazily for that one entry (ronde 48 checker);
/// * suspected — a name/URL signal recorded in the bundled data,
///   always labelled as suspected;
/// * unknown — no badge and no safety claim. A hint the manifest
///   never declared is null, and null is never read as false.
enum StremioDirectorySignal {
  adultName,
  torrentName,
  subtitleName,
  indonesiaName,
  outdatedName,
  placeholderConfig,
  configSegment,
}

StremioDirectorySignal? _signalFromName(String name) => switch (name) {
  'adult-name' => StremioDirectorySignal.adultName,
  'torrent-name' => StremioDirectorySignal.torrentName,
  'subtitle-name' => StremioDirectorySignal.subtitleName,
  'indonesia-name' => StremioDirectorySignal.indonesiaName,
  'outdated-name' => StremioDirectorySignal.outdatedName,
  'placeholder-config' => StremioDirectorySignal.placeholderConfig,
  'config-segment' => StremioDirectorySignal.configSegment,
  _ => null,
};

/// How strongly a badge claim is evidenced. Unknown is represented
/// by the absence of a badge (null), never by a "safe" claim.
enum StremioEvidence { suspected, proven }

/// Filter chips over the directory. Every chip is a signal or
/// evidence filter and is labelled as such in the UI; there is no
/// function filter, because the bundled data carries no proven
/// function for most entries and guessing one would be a claim.
enum StremioDirectoryFilter {
  all,
  recommended,
  indonesia,
  subtitles,
  torrent,
  needsConfig,
  adult,
}

class StremioDirectoryEntry {
  const StremioDirectoryEntry({
    required this.name,
    required this.url,
    required this.signals,
    required this.aliases,
    required this.sourceIndex,
    required this.curated,
    required this.nameKey,
    required this.searchKey,
  });

  /// Name as documented (not translated). For a curated entry the
  /// tile shows [displayName] instead and this name stays searchable
  /// through [aliases]/[searchKey].
  final String name;

  /// The exact documented manifest URL handed to the manual install
  /// path on tap.
  final String url;

  /// Name/URL signals recorded at bundle time (suspected evidence).
  final Set<StremioDirectorySignal> signals;

  /// Names of duplicate spellings merged into this entry, kept
  /// searchable so a merge never makes an addon unfindable.
  final List<String> aliases;

  /// Position in the bundled data; the stable tie-break for search
  /// ranking and the list order when no query is typed.
  final int sourceIndex;

  /// The ronde-47 curated suggestion for this same URL, when one
  /// exists: proven manifest hints plus the Recommended badge.
  final SuggestedRepo? curated;

  /// Normalised display name, computed once at parse time.
  final String nameKey;

  /// Normalised searchable text (names, host, signal keywords),
  /// computed once at parse time. URL path/query segments are never
  /// in here, so an embedded configuration segment cannot leak
  /// through search.
  final String searchKey;

  bool get recommended => curated != null;

  String get displayName => curated?.name ?? name;

  String get host => Uri.tryParse(url)?.host ?? '';

  /// Dedupe/comparison key, the ronde-47 scheme-forced normalisation.
  String get key => suggestedRepoUrlKey(SuggestedRepoFormat.stremio, url);

  bool get hasPlaceholderConfig =>
      signals.contains(StremioDirectorySignal.placeholderConfig);

  /// This entry as a [SuggestedRepo], so the ronde-48 health checker
  /// and the digest-based Added comparison apply unchanged. Hints
  /// come from the curated verification only; directory signals are
  /// suspected evidence and are never written into the proven hint
  /// fields.
  SuggestedRepo toSuggestedRepo() => SuggestedRepo(
    name: displayName,
    format: SuggestedRepoFormat.stremio,
    kind: SuggestedRepoKind.streaming,
    url: url,
    nsfw: SuggestedRepoNsfw.unverified,
    manifestId: curated?.manifestId,
    stremioFunction: curated?.stremioFunction,
    configurable: curated?.configurable,
    configurationRequired: curated?.configurationRequired,
    p2p: curated?.p2p,
    adult: curated?.adult,
    freemium: curated?.freemium ?? false,
  );
}

class StremioDirectoryData {
  const StremioDirectoryData({required this.entries, required this.quarantined});

  final List<StremioDirectoryEntry> entries;

  /// Rows dropped at parse time (malformed, non-https, not a
  /// manifest URL, empty name). A damaged asset degrades to a
  /// shorter or empty directory, never a crash.
  final int quarantined;
}

class _EntryBuilder {
  _EntryBuilder(this.name, this.url, this.sourceIndex);

  final String name;
  final String url;
  final int sourceIndex;
  final Set<StremioDirectorySignal> signals = {};
  final List<String> aliases = [];
}

/// Parses the bundled directory JSON. Duplicate spellings of one
/// addon (scheme/trailing-slash/fragment variants under the
/// ronde-47 key) merge into the first entry, unioning signals and
/// keeping merged names searchable; a different host, configuration
/// segment, path capitalisation, query, or port stays a separate
/// entry, exactly as the manual install path treats it.
StremioDirectoryData parseStremioDirectory(
  String jsonText, {
  List<SuggestedRepo>? curated,
}) {
  final curatedByKey = <String, SuggestedRepo>{
    for (final repo
        in curated ?? suggestedReposFor(SuggestedRepoFormat.stremio))
      suggestedRepoUrlKey(repo.format, repo.url): repo,
  };
  Object? decoded;
  try {
    decoded = jsonDecode(jsonText);
  } on FormatException {
    return const StremioDirectoryData(entries: [], quarantined: 0);
  }
  if (decoded is! List) {
    return const StremioDirectoryData(entries: [], quarantined: 0);
  }
  var quarantined = 0;
  final builders = <String, _EntryBuilder>{};
  final order = <_EntryBuilder>[];
  for (var i = 0; i < decoded.length; i++) {
    final row = decoded[i];
    if (row is! Map) {
      quarantined++;
      continue;
    }
    final name = row['name'];
    final url = row['url'];
    final uri = url is String ? Uri.tryParse(url) : null;
    if (name is! String ||
        name.trim().isEmpty ||
        url is! String ||
        uri == null ||
        uri.scheme != 'https' ||
        !uri.path.endsWith('/manifest.json')) {
      quarantined++;
      continue;
    }
    final key = suggestedRepoUrlKey(SuggestedRepoFormat.stremio, url);
    var builder = builders[key];
    if (builder == null) {
      builder = _EntryBuilder(name.trim(), url, i);
      builders[key] = builder;
      order.add(builder);
    } else if (name.trim() != builder.name) {
      builder.aliases.add(name.trim());
    }
    final signals = row['signals'];
    if (signals is List) {
      for (final signal in signals) {
        if (signal is String) {
          final parsed = _signalFromName(signal);
          if (parsed != null) builder.signals.add(parsed);
        }
      }
    }
  }
  final entries = <StremioDirectoryEntry>[];
  for (final builder in order) {
    final key = suggestedRepoUrlKey(
      SuggestedRepoFormat.stremio,
      builder.url,
    );
    final curatedRepo = curatedByKey[key];
    final displayName = curatedRepo?.name ?? builder.name;
    final keywords = <String>[
      builder.name,
      displayName,
      ...builder.aliases,
      Uri.tryParse(builder.url)?.host ?? '',
      if (curatedRepo != null) 'recommended',
      for (final signal in builder.signals)
        switch (signal) {
          StremioDirectorySignal.adultName => 'adult 18',
          StremioDirectorySignal.torrentName => 'torrent p2p',
          StremioDirectorySignal.subtitleName => 'subtitle subtitles',
          StremioDirectorySignal.indonesiaName => 'indonesia indonesian',
          StremioDirectorySignal.outdatedName => 'outdated retired',
          StremioDirectorySignal.placeholderConfig => 'configuration config',
          StremioDirectorySignal.configSegment => 'configuration config',
        },
    ];
    entries.add(
      StremioDirectoryEntry(
        name: builder.name,
        url: builder.url,
        signals: Set.unmodifiable(builder.signals),
        aliases: List.unmodifiable(builder.aliases),
        sourceIndex: builder.sourceIndex,
        curated: curatedRepo,
        nameKey: normalizeStremioDirectoryText(displayName),
        searchKey: normalizeStremioDirectoryText(keywords.join(' ')),
      ),
    );
  }
  return StremioDirectoryData(
    entries: List.unmodifiable(entries),
    quarantined: quarantined,
  );
}

const Map<String, String> _diacriticFolds = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a',
  'æ': 'ae', 'ç': 'c', 'ć': 'c', 'č': 'c', 'ď': 'd', 'đ': 'd', 'è': 'e',
  'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ė': 'e', 'ę': 'e', 'ğ': 'g',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ı': 'i', 'ł': 'l',
  'ñ': 'n', 'ń': 'n', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
  'ø': 'o', 'ō': 'o', 'œ': 'oe', 'ŕ': 'r', 'ř': 'r', 'ś': 's', 'ş': 's',
  'š': 's', 'ß': 'ss', 'ť': 't', 'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
  'ū': 'u', 'ý': 'y', 'ÿ': 'y', 'ź': 'z', 'ż': 'z', 'ž': 'z',
};

final RegExp _nonWordRun = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// Search normalisation: case-folded, common diacritics folded,
/// emoji/symbols/punctuation collapsed to single spaces. RTL names
/// keep their letters and stay searchable in their own script.
/// Applied to entry keys once at parse time and to the query once
/// per filter run — never per entry per query.
String normalizeStremioDirectoryText(String text) {
  final lowered = text.toLowerCase();
  final folded = StringBuffer();
  for (final rune in lowered.runes) {
    final char = String.fromCharCode(rune);
    folded.write(_diacriticFolds[char] ?? char);
  }
  return folded
      .toString()
      .replaceAll(_nonWordRun, ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
}

/// The badge claims for one entry, resolved from the strongest
/// evidence available. A null field means no badge: either the
/// manifest proved the hint false or nothing is known — the tile
/// never claims an addon is safe, torrent-free, or config-free.
class StremioDirectoryBadges {
  const StremioDirectoryBadges({
    this.adult,
    this.p2p,
    this.needsConfig,
    this.configurableProven = false,
    this.freemium = false,
    this.recommended = false,
    this.outdatedSuspected = false,
  });

  final StremioEvidence? adult;
  final StremioEvidence? p2p;
  final StremioEvidence? needsConfig;
  final bool configurableProven;
  final bool freemium;
  final bool recommended;
  final bool outdatedSuspected;
}

/// Resolves badges for [entry]. [lazyHints] are the behaviorHints a
/// manifest fetched for this entry declared; they outrank both the
/// curated snapshot and name signals in both directions — a lazy
/// `adult: false` clears a suspected badge, a lazy `adult: true`
/// proves one. A hint absent from the manifest stays null and
/// proves nothing either way.
StremioDirectoryBadges stremioDirectoryBadges(
  StremioDirectoryEntry entry, {
  StremioManifestHints? lazyHints,
}) {
  StremioEvidence? resolve(bool? proven, bool suspected) {
    if (proven != null) return proven ? StremioEvidence.proven : null;
    return suspected ? StremioEvidence.suspected : null;
  }

  final curated = entry.curated;
  return StremioDirectoryBadges(
    adult: resolve(
      lazyHints?.adult ?? curated?.adult,
      entry.signals.contains(StremioDirectorySignal.adultName),
    ),
    p2p: resolve(
      lazyHints?.p2p ?? curated?.p2p,
      entry.signals.contains(StremioDirectorySignal.torrentName),
    ),
    needsConfig: resolve(
      lazyHints?.configurationRequired ?? curated?.configurationRequired,
      entry.signals.contains(StremioDirectorySignal.placeholderConfig) ||
          entry.signals.contains(StremioDirectorySignal.configSegment),
    ),
    configurableProven:
        (lazyHints?.configurable ?? curated?.configurable) == true,
    freemium: curated?.freemium ?? false,
    recommended: entry.recommended,
    outdatedSuspected: entry.signals.contains(
      StremioDirectorySignal.outdatedName,
    ),
  );
}

/// The gated, searched, filtered directory list. Pure: no fetch, no
/// re-parse, keys precomputed at parse time.
///
/// The 18+ gate runs first, before search, filter, and any count
/// derived from the result: while [nsfwEnabled] is false an entry
/// whose adult evidence is suspected or proven is absent from the
/// list, from search results (even an exact-name query), from every
/// filter, and from chip counts. The gate covers the directory
/// only — installed addons and the curated section are untouched.
///
/// Search is multi-word AND over the precomputed key (names, host,
/// signal keywords), case/diacritic-insensitive. Ranking is
/// deterministic: name-prefix, then name substring, then keyword or
/// host match, ties by bundled order.
List<StremioDirectoryEntry> filterStremioDirectory(
  List<StremioDirectoryEntry> entries, {
  String query = '',
  StremioDirectoryFilter filter = StremioDirectoryFilter.all,
  required bool nsfwEnabled,
  Map<String, StremioManifestHints> hintsByKey = const {},
}) {
  final normalizedQuery = normalizeStremioDirectoryText(query);
  final tokens = normalizedQuery.isEmpty
      ? const <String>[]
      : normalizedQuery.split(' ');
  final matched = <(int, StremioDirectoryEntry)>[];
  for (final entry in entries) {
    final badges = stremioDirectoryBadges(
      entry,
      lazyHints: hintsByKey[entry.key],
    );
    if (!nsfwEnabled && badges.adult != null) continue;
    final inFilter = switch (filter) {
      StremioDirectoryFilter.all => true,
      StremioDirectoryFilter.recommended => badges.recommended,
      StremioDirectoryFilter.indonesia =>
        entry.signals.contains(StremioDirectorySignal.indonesiaName),
      StremioDirectoryFilter.subtitles =>
        entry.signals.contains(StremioDirectorySignal.subtitleName),
      StremioDirectoryFilter.torrent => badges.p2p != null,
      StremioDirectoryFilter.needsConfig => badges.needsConfig != null,
      StremioDirectoryFilter.adult => badges.adult != null,
    };
    if (!inFilter) continue;
    if (tokens.isNotEmpty &&
        !tokens.every((token) => entry.searchKey.contains(token))) {
      continue;
    }
    final rank = normalizedQuery.isEmpty
        ? 0
        : entry.nameKey.startsWith(normalizedQuery)
        ? 0
        : entry.nameKey.contains(normalizedQuery)
        ? 1
        : 2;
    matched.add((rank, entry));
  }
  matched.sort((a, b) {
    final byRank = a.$1.compareTo(b.$1);
    return byRank != 0
        ? byRank
        : a.$2.sourceIndex.compareTo(b.$2.sourceIndex);
  });
  return [for (final match in matched) match.$2];
}

/// Entry count for one chip, after the 18+ gate: a hidden adult
/// entry never leaks into a count while the toggle is off.
int stremioDirectoryFilterCount(
  List<StremioDirectoryEntry> entries,
  StremioDirectoryFilter filter, {
  required bool nsfwEnabled,
  Map<String, StremioManifestHints> hintsByKey = const {},
}) => filterStremioDirectory(
  entries,
  filter: filter,
  nsfwEnabled: nsfwEnabled,
  hintsByKey: hintsByKey,
).length;
