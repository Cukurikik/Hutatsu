import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../hive/hive_key.dart';
import '../models/home_section.dart';
import '../models/media_item.dart';
import '../playback/list_status_store.dart';
import '../playback/my_list.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import '../profiles/viewer_profile.dart';
import '../tracker/tracker.dart';
import '../tracker/tracker_hub.dart';
import '../zmode/genre_catalog.dart';
import '../zmode/metadata_filters.dart';
import '../zmode/zmode_ids.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// D3 onboarding personal setup: genre picks, one-shot import of the
/// user's OWN library from an already-existing tracker account, and the
/// personal genre rail those picks feed on Home.
///
/// Fail-closed rules (owner, 20 Dec):
/// * Incognito on -> nothing is saved and nothing is imported. The page
///   says so and offers Continue; it never writes around the switch.
/// * Identity not loaded for the current user -> same. Profile ids alone
///   collide across accounts, so every key carries owner + data profile,
///   and a write under a half-loaded identity could land in the previous
///   account's bucket.
/// * Import reads only the connected tracker's own library
///   (`Tracker.fetchList` is the viewer's list by construction), skips
///   entries the user marked private on the tracker, never overwrites or
///   removes anything already in My List, and re-checks the gate (and
///   that the identity is still the one that started) before every add,
///   so flipping incognito or switching account mid-import stops it.
/// * My List belongs to a signed-in Hutatsu account
///   (`MyListStore.add` no-ops signed out), so import without one is an
///   honest blocked state, not a silent zero.

enum PersonalSetupBlock { none, incognito, identityNotLoaded, needsAccount }

/// Snapshot of who personal data would be written for. Compared before
/// and during import: a different snapshot means stop, not retarget.
class PersonalIdentity {
  const PersonalIdentity({required this.ownerKey, required this.profileId});

  final String ownerKey;
  final ProfileId profileId;

  @override
  bool operator ==(Object other) =>
      other is PersonalIdentity &&
      other.ownerKey == ownerKey &&
      other.profileId == profileId;

  @override
  int get hashCode => Object.hash(ownerKey, profileId);

  @override
  String toString() => '$ownerKey:$profileId';
}

const int kMaxGenrePicks = 5;
const int kMaxImportPerTracker = 200;
const int kPersonalRailCap = 20;

/// Canonicalise raw picks against [allowed]: case-insensitive match to
/// the catalogue spelling, unknown/adult dropped, duplicates collapsed,
/// order kept, capped at [kMaxGenrePicks]. Pure.
List<String> normalizeGenrePicks(
  Iterable<String> picks,
  List<String> allowed,
) {
  final byLower = {for (final g in allowed) g.toLowerCase(): g};
  final out = <String>[];
  final seen = <String>{};
  for (final raw in picks) {
    final canonical = byLower[raw.trim().toLowerCase()];
    if (canonical == null || canonical == kAdultGenre) continue;
    if (!seen.add(canonical)) continue;
    out.add(canonical);
    if (out.length >= kMaxGenrePicks) break;
  }
  return out;
}

/// Genres offered in onboarding. Adult genre is never offered here,
/// whatever the metadata switch says: this page is a first-run surface
/// shown before any privacy choice has been made.
List<String> onboardingGenres() =>
    GenreCatalog.genresFor(ZKind.anime, adult: false);

/// Identity + gate reads, injectable for tests. Production reads the
/// real stores; a missing registration is identity-not-loaded, never a
/// guessed default profile.
class PersonalSetupContext {
  PersonalSetupContext({
    required this.identityOf,
    required this.identityLoaded,
    required this.incognitoOn,
    required this.signedIn,
  });

  final PersonalIdentity Function() identityOf;
  final bool Function() identityLoaded;
  final bool Function() incognitoOn;
  final bool Function() signedIn;

  PersonalSetupBlock get block {
    if (incognitoOn()) return PersonalSetupBlock.incognito;
    if (!identityLoaded()) return PersonalSetupBlock.identityNotLoaded;
    return PersonalSetupBlock.none;
  }

  /// Import additionally needs a Hutatsu account (My List ownership).
  PersonalSetupBlock get importBlock {
    final b = block;
    if (b != PersonalSetupBlock.none) return b;
    if (!signedIn()) return PersonalSetupBlock.needsAccount;
    return PersonalSetupBlock.none;
  }
}

/// Per-owner+profile persistence in the shared `app_prefs` box.
class PersonalSetupStore {
  PersonalSetupStore(this._context);

  final PersonalSetupContext _context;

  static const String boxName = 'app_prefs';

  /// Bumped on every successful write so Home can re-merge its rail.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Adapter baca fail-closed: box bersama `app_prefs` yang terbuka
  /// dengan tipe asing (mis. `Box<List>`) atau tertutup tidak boleh throw
  /// dan membatalkan personal setup; baca jatuh ke kosong/false/null dan
  /// tulis false/zero-write sesuai doc [saveGenres]. Whitelist
  /// dynamic/Object?/Object saja, tanpa menyentuh box asing dan tanpa
  /// membuka box bersama dari sini (dibuka saat boot).
  Object? _getOrNull(String key) {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <Object? Function(String) Function()>[
      () => Hive.box<dynamic>(boxName).get,
      () => Hive.box<Object?>(boxName).get,
      () => Hive.box<Object>(boxName).get,
    ]) {
      try {
        return open()(key);
      } catch (_) {}
    }
    return null;
  }

  /// Pasangan tulis [_getOrNull]: whitelist dynamic/Object?/Object
  /// saja; tipe asing/tertutup fail-closed (false, zero write).
  Future<bool> _putOrFalse(String key, Object value) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final open in <Future<void> Function(String, Object) Function()>[
      () => Hive.box<dynamic>(boxName).put,
      () => Hive.box<Object?>(boxName).put,
      () => Hive.box<Object>(boxName).put,
    ]) {
      try {
        await open()(key, value);
        return true;
      } catch (_) {}
    }
    return false;
  }


  // Siklus197: app_prefs bersama bisa sudah terbuka
  // Box<dynamic>/Box<Object?>/Box<Object> oleh jalur lain,
  // atau tipe asing (Box<int>/skalar) - Hive.box polos throw
  // HiveError dan abort baca/tulis personal setup.
  // Baca/tulis lewat tipe yang benar-benar terbuka; tipe
  // asing/tertutup fail-closed (default, tulis ditolak,
  // box asing utuh zero-write, revision tidak naik).

  String _key(PersonalIdentity id, String leaf) => hiveKey(
    profileScopedKey(id.profileId, 'personal_setup:${id.ownerKey}:$leaf'),
  );

  /// Saved picks for the CURRENT identity, re-normalised on read so a
  /// stale/hand-edited value can never widen past the catalogue.
  /// Empty when blocked: incognito must not surface personalisation.
  List<String> get genres {
    if (_context.block != PersonalSetupBlock.none) return const [];
    final raw = _getOrNull(_key(_context.identityOf(), 'genres'));
    if (raw is! List) return const [];
    return normalizeGenrePicks(
      raw.whereType<String>(),
      onboardingGenres(),
    );
  }

  bool get setupDone {
    if (_context.block != PersonalSetupBlock.none) return false;
    return _getOrNull(_key(_context.identityOf(), 'done')) == true;
  }

  /// Returns false (and writes nothing) when the gate is closed or the
  /// box is unavailable. Callers must not claim a save that did not land.
  Future<bool> saveGenres(List<String> picks) async {
    if (_context.block != PersonalSetupBlock.none) return false;
    final id = _context.identityOf();
    if (!await _putOrFalse(
      _key(id, 'genres'),
      normalizeGenrePicks(picks, onboardingGenres()),
    )) {
      return false;
    }
    if (!await _putOrFalse(_key(id, 'done'), true)) return false;
    revision.value++;
    return true;
  }

  Future<bool> markSkipped() async {
    if (_context.block != PersonalSetupBlock.none) return false;
    if (!await _putOrFalse(_key(_context.identityOf(), 'done'), true)) {
      return false;
    }
    revision.value++;
    return true;
  }

  /// Last import outcome per tracker, for the page's honest summary on
  /// replay. Counts only — never titles.
  Map<String, int>? importSummaryFor(String trackerName) {
    if (_context.block != PersonalSetupBlock.none) return null;
    final raw = _getOrNull(
      _key(_context.identityOf(), 'import:${trackerName.toLowerCase()}'),
    );
    if (raw is! Map) return null;
    return {
      for (final e in raw.entries)
        if (e.value is num) '${e.key}': (e.value as num).toInt(),
    };
  }

  Future<void> recordImport(TrackerImportSummary summary) async {
    if (_context.block != PersonalSetupBlock.none) return;
    if (!await _putOrFalse(
      _key(
        _context.identityOf(),
        'import:${summary.trackerName.toLowerCase()}',
      ),
      summary.toCounts(),
    )) {
      return;
    }
    revision.value++;
  }
}

class TrackerImportSummary {
  const TrackerImportSummary({
    required this.trackerName,
    this.blocked = PersonalSetupBlock.none,
    this.added = 0,
    this.alreadyListed = 0,
    this.skippedPrivate = 0,
    this.overCap = 0,
    this.failed = 0,
    this.readEmpty = false,
    this.stoppedMidway = false,
  });

  final String trackerName;
  final PersonalSetupBlock blocked;
  final int added;
  final int alreadyListed;
  final int skippedPrivate;

  /// Entries past [kMaxImportPerTracker] (newest first kept). Reported,
  /// never silently dropped: re-running import picks up the next batch
  /// because already-listed entries no longer count against the cap.
  final int overCap;
  final int failed;

  /// `fetchList` returns [] both for an empty library and for any read
  /// failure, so the UI must word this as "nothing found, or the list
  /// could not be read" — never as a proven empty library.
  final bool readEmpty;

  /// Gate closed or identity changed while importing; adds already made
  /// stay (they are the user's own entries), the rest were not touched.
  final bool stoppedMidway;

  Map<String, int> toCounts() => {
    'added': added,
    'alreadyListed': alreadyListed,
    'skippedPrivate': skippedPrivate,
    'overCap': overCap,
    'failed': failed,
  };
}

/// Every identity a title can be recognised by, for import dedupe.
Set<String> mediaIdentityKeys(MediaItem m) => {
  'src:${m.sourceId}::${m.id}',
  if (m.malId != null) 'mal:${m.malId}',
  if (m.anilistId != null) 'anilist:${m.anilistId}',
  if (m.tmdbId != null) 'tmdb:${m.tmdbId}:${m.tmdbIsTv}',
  if (m.imdbId != null && m.imdbId!.isNotEmpty) 'imdb:${m.imdbId}',
};

/// One-shot import of one connected tracker's own library into My List.
class TrackerImporter {
  TrackerImporter({
    required this.context,
    required this.myList,
    required this.statusStore,
  });

  final PersonalSetupContext context;
  final MyListStore myList;
  final ListStatusStore statusStore;

  Future<TrackerImportSummary> importFrom(Tracker tracker) async {
    final name = tracker.displayName;
    final block = context.importBlock;
    if (block != PersonalSetupBlock.none) {
      return TrackerImportSummary(trackerName: name, blocked: block);
    }
    if (!tracker.isConnected) {
      // Not a block the gate knows: the page offers Connect first and
      // only calls this once connected. Report as needsAccount-shaped
      // honesty rather than a fake zero.
      return TrackerImportSummary(
        trackerName: name,
        blocked: PersonalSetupBlock.needsAccount,
      );
    }
    final startIdentity = context.identityOf();
    final library = await tracker.fetchList();
    if (library.isEmpty) {
      return TrackerImportSummary(trackerName: name, readEmpty: true);
    }

    // Newest first so the cap keeps what the user touched last.
    final sorted = [...library]
      ..sort(
        (a, b) => (b.updatedAt?.millisecondsSinceEpoch ?? 0).compareTo(
          a.updatedAt?.millisecondsSinceEpoch ?? 0,
        ),
      );

    final known = <String>{
      for (final m in myList.all()) ...mediaIdentityKeys(m),
    };
    var added = 0,
        already = 0,
        private = 0,
        overCap = 0,
        failed = 0;
    var stopped = false;

    for (final entry in sorted) {
      // Gate + identity re-check before every write.
      if (context.importBlock != PersonalSetupBlock.none ||
          context.identityOf() != startIdentity) {
        stopped = true;
        break;
      }
      if (entry.isPrivate) {
        private++;
        continue;
      }
      final keys = mediaIdentityKeys(entry.item);
      if (keys.any(known.contains)) {
        already++;
        continue;
      }
      if (added >= kMaxImportPerTracker) {
        overCap++;
        continue;
      }
      try {
        // Status first so the cloud row MyList writes carries it.
        await statusStore.setStatus(entry.item, entry.status);
        await myList.add(entry.item);
        if (!myList.contains(entry.item)) {
          // add() no-ops signed out; the gate already excludes that,
          // but a sign-out racing the import must count as failed,
          // never as added.
          failed++;
          continue;
        }
        known.addAll(keys);
        added++;
      } catch (_) {
        failed++;
      }
    }

    return TrackerImportSummary(
      trackerName: name,
      added: added,
      alreadyListed: already,
      skippedPrivate: private,
      overCap: overCap,
      failed: failed,
      stoppedMidway: stopped,
    );
  }
}

/// The personal rail's items: catalogue items matching at least one
/// picked genre, most matches first, catalogue order kept inside a
/// score, duplicates (same title in several sections) collapsed.
/// Pure; empty picks or no matches -> empty (rail hides itself).
List<MediaItem> personalRailItems(
  List<HomeSection> sections,
  List<String> genres, {
  int cap = kPersonalRailCap,
}) {
  if (genres.isEmpty || cap <= 0) return const [];
  final wanted = genres.map((g) => g.toLowerCase()).toSet();
  final seen = <String>{};
  final scored = <(int, int, MediaItem)>[];
  var order = 0;
  for (final section in sections) {
    for (final item in section.items) {
      order++;
      final matches = item.genres
          .map((g) => g.toLowerCase())
          .where(wanted.contains)
          .toSet()
          .length;
      if (matches == 0) continue;
      if (!seen.add('${item.sourceId}::${item.id}')) continue;
      scored.add((matches, order, item));
    }
  }
  scored.sort((a, b) {
    final byScore = b.$1.compareTo(a.$1);
    return byScore != 0 ? byScore : a.$2.compareTo(b.$2);
  });
  return [for (final s in scored.take(cap)) s.$3];
}

/// Production context from the real stores. [profiles] null (not yet
/// registered) reads as identity-not-loaded, fail-closed.
PersonalSetupContext productionPersonalContext({
  required ViewerProfileStore? profiles,
  // Fail-closed: a caller that cannot prove sign-in gets import blocked,
  // never assumed signed in. Genre reads do not consult this.
  bool Function() signedIn = _neverSignedIn,
}) {
  return PersonalSetupContext(
    identityOf: () => PersonalIdentity(
      ownerKey: profiles?.ownerKey ?? 'unloaded',
      profileId: profiles?.dataProfileId ?? kDefaultProfileId,
    ),
    identityLoaded: () => profiles?.isLoadedForCurrentUser ?? false,
    incognitoOn: () => IncognitoMode.on,
    signedIn: signedIn,
  );
}

bool _neverSignedIn() => false;

/// Trackers the import page may offer: every tracker the hub knows.
/// Connecting is the user's existing account only — the page never
/// prompts creating a tracker account.
List<Tracker> importableTrackers(TrackerHub hub) => hub.trackers;

