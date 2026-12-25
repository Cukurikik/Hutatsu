/// Assembles the "Because You…" row from data already on the device
/// (ronde 71). Candidates are only the catalogue sections Home has
/// already loaded (including the remembered-home cache paint) —
/// this file makes no request of any kind. Seeds and exclusions
/// come from the ACTIVE profile alone: its My List + local status
/// mirror, its activity ledger, and its watch/read history.
///
/// Two scope decisions, written down because both leaked once:
///
///  * The tracker library is the ACCOUNT owner's taste, not a
///    profile's. It seeds and excludes ONLY for the default profile
///    when that profile is not a Kids profile (the default can be
///    edited into one); for every other profile (Kids included —
///    Kids-default too — and the guest bucket) it never seeds,
///    excludes, or is quoted, so a cached library can never form
///    another profile's row. Its one remaining use there is
///    veto-only: when adult is not allowed, an adult tracker copy
///    vetoes the clean seed/candidate of the same title (fail-
///    closed suppression only — it can remove a pick or a reason,
///    never add one).
///  * A ledger row seeds only with adult proof. Rows recorded since
///    the flag existed carry the saved title's `isAdult`; legacy
///    rows carry null, which is unknown, not safe. When adult is
///    not allowed (Kids / adult metadata off) an unknown or adult
///    ledger row neither seeds nor is quoted in a reason; only an
///    explicit `isAdult == false` may seed there. When adult is
///    allowed, legacy rows seed as before. And a `true` anywhere —
///    another daily ledger row, a My List / tracker copy, or an
///    adult copy sitting in the candidate sections themselves —
///    vetoes BOTH the clean candidate copy and the clean seed that
///    would be quoted for the same title when adult is not
///    allowed: one snapshot saying false never outvotes adult
///    evidence.
///
/// Nothing personal is cached persistently; the only memo is one
/// in-memory result keyed by profile + a content fingerprint of
/// every input (never a box length or a list identity alone), so a
/// profile switch, a Kids profile, an adult-metadata change,
/// incognito, the per-profile opt-out, or an in-place content
/// change can never be served another state's picks.
library;

import 'dart:convert';

import 'package:hive/hive.dart';

import '../../../core/di/injector.dart';
import '../../../core/models/home_row.dart';
import '../../../core/models/home_section.dart';
import '../../../core/models/media_item.dart';
import '../../../core/models/provider_info.dart';
import '../../../core/models/watch_status.dart';
import '../../../core/playback/list_status_store.dart';
import '../../../core/playback/my_list.dart';
import '../../../core/playback/playback_prefs.dart';
import '../../../core/playback/watch_history.dart';
import '../../../core/privacy/incognito_mode.dart';
import '../../../core/recommendation/reco_quality.dart';
import '../../../core/profiles/profile_scope.dart';
import '../../../core/profiles/viewer_profile.dart';
import '../../../core/reading/read_history.dart';
import '../../../core/stats/activity_ledger.dart';
import '../../../core/tracker/tracker.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../../../core/zmode/zmode_ids.dart';
import '../because_you_feedback.dart';
import '../because_you_prefs.dart';
import 'because_you_scorer.dart';

ProviderType _typeFor(ZKind kind) => switch (kind) {
  ZKind.anime => ProviderType.anime,
  ZKind.manga => ProviderType.manga,
  ZKind.novel => ProviderType.novel,
  ZKind.movie || ZKind.tv => ProviderType.movie,
};

bool _readingKind(ZKind kind) => kind == ZKind.manga || kind == ZKind.novel;

/// The tagged identity (`id:<id>` / `url:<url>`) inside a ledger
/// row's JSON identity key, or '' when it does not parse. The
/// canonical external id hides in there for zm titles.
String _identityTaggedId(String identityKey) {
  try {
    final decoded = jsonDecode(identityKey);
    if (decoded is List && decoded.length == 3) {
      final tagged = '${decoded[2]}';
      if (tagged.startsWith('id:')) return tagged.substring(3);
      if (tagged.startsWith('url:')) return tagged.substring(4);
    }
  } catch (_) {
    // A corrupt identity key carries no twin evidence; the exact
    // source+id exclusion above still applies.
  }
  return '';
}

String _seedKey(MediaItem item) {
  final external = becauseYouExternalKeys(item);
  if (external.isNotEmpty) return (external.toList()..sort()).first;
  return '${item.sourceId}::${item.id}';
}

BecauseYouSeed? _librarySeed(
  MediaItem item,
  WatchStatus? status, {
  required ZKind kind,
  int? progress,
}) {
  if (item.type != _typeFor(kind)) return null;
  final completed = status == WatchStatus.completed;
  final watching = status == WatchStatus.watching;
  if (!completed && !watching) return null;
  // A tracker "watching" entry with no progress is a plan wearing
  // the wrong label; it must not seed taste. The own list carries
  // no progress, so null there means "not reported", not zero.
  if (watching && progress != null && progress <= 0) return null;
  return BecauseYouSeed(
    key: _seedKey(item),
    title: item.title,
    genres: item.genres,
    tags: item.tags,
    creators: item.creators,
    completed: completed,
    weight: completed
        ? becauseYouCompletedWeight
        : becauseYouWatchingWeight,
    reading: _readingKind(kind),
    isAdult: item.isAdult,
    englishTitle: item.englishTitle,
    identityKeys: becauseYouItemIdentities(item),
  );
}

/// A dropped title as a negative seed (v2): same identity/adult
/// shape as a positive seed, dropped weight, never quoted. Paused
/// is deliberately NOT negative — pausing is ambiguous, dropping
/// is the explicit "not for me" the user already recorded.
BecauseYouSeed? _droppedSeed(
  MediaItem item,
  WatchStatus? status, {
  required ZKind kind,
}) {
  if (item.type != _typeFor(kind)) return null;
  if (status != WatchStatus.dropped) return null;
  return BecauseYouSeed(
    key: _seedKey(item),
    title: item.title,
    genres: item.genres,
    tags: item.tags,
    creators: item.creators,
    completed: false,
    weight: becauseYouDroppedWeight,
    reading: _readingKind(kind),
    isAdult: item.isAdult,
    englishTitle: item.englishTitle,
    identityKeys: becauseYouItemIdentities(item),
  );
}

/// Whole days between a ledger row's stored local date and today,
/// or null when the stored date does not parse (no invented age).
int? _ledgerAgeDays(String localDate) {
  final parsed = DateTime.tryParse(localDate);
  if (parsed == null) return null;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(parsed.year, parsed.month, parsed.day);
  final age = today.difference(day).inDays;
  return age < 0 ? 0 : age;
}

String? _memoKey;
List<BecauseYouPick> _memoPicks = const [];

/// Content fingerprint of one catalogue item: every field the
/// scorer or the rendered pick can read. Identity alone is not
/// enough (a list mutated in place keeps its identity), and neither
/// is length (a genre flip keeps both).
int _itemFingerprint(MediaItem item) => Object.hashAll([
  item.sourceId,
  item.id,
  item.title,
  item.englishTitle,
  item.url,
  item.type,
  item.isAdult,
  item.score,
  item.malId,
  item.anilistId,
  item.tmdbId,
  item.tmdbIsTv,
  item.imdbId,
  item.cover,
  Object.hashAll(item.genres),
  Object.hashAll(item.tags),
  Object.hashAll(item.creators),
]);

/// Fingerprint of a Hive box's rows for [profileId]: key + stored
/// object identity + shape. A row overwritten in place (the ledger
/// genre flip) replaces the stored map, so this moves even when the
/// box length does not; the store revisions in the memo key cover
/// changes made through the store APIs (pending ledger credit).
// Siklus239: box bisa terbuka Object?/Object jalur lain atau
// tipe asing; fallback Hive.box polos throw di becauseYouPicks
// Home. Whitelist Map/dynamic/Object?/Object saja; asing/
// tertutup fingerprint fail-closed konstan zero-write, box
// asing utuh tanpa reopen, gate incognito/profil utuh.
_FingerprintBox? _openBox(String boxName) {
  for (final open in <_FingerprintBox Function()>[
    () => _FingerprintBox.of(Hive.box<Map>(boxName)),
    () => _FingerprintBox.of(Hive.box<dynamic>(boxName)),
    () => _FingerprintBox.of(Hive.box<Object?>(boxName)),
    () => _FingerprintBox.of(Hive.box<Object>(boxName)),
  ]) {
    try {
      return open();
    } catch (_) {
      // Wrong box type; try the next whitelisted type.
    }
  }
  return null;
}

class _FingerprintBox {
  _FingerprintBox(this.keys, this.get);

  static _FingerprintBox of<E>(Box<E> box) =>
      _FingerprintBox(box.keys, box.get);

  final Iterable<dynamic> keys;
  final Object? Function(dynamic key) get;
}

int _boxFingerprint(String boxName, ProfileId profileId) {
  if (!Hive.isBoxOpen(boxName)) return -1;
  final box = _openBox(boxName);
  if (box == null) return -2;
  return Object.hashAll([
    for (final key in box.keys)
      if (profileOwnsKey(key, profileId)) ...[
        key,
        identityHashCode(box.get(key)),
        if (box.get(key) is Map) (box.get(key) as Map).length,
        if (box.get(key) is String || box.get(key) is num)
          box.get(key).hashCode,
      ],
  ]);
}

/// The picks for [sections] under [kind], or empty when the row
/// must be absent. [trackerLibrary] is the library Home already
/// holds for this kind (null when none was fetched — the row then
/// seeds from the own list and ledger alone, and a later load with
/// the library re-merges with full exclusions).
List<BecauseYouPick> becauseYouPicks({
  required List<HomeSection> sections,
  required ZKind kind,
  List<TrackerListItem>? trackerLibrary,
}) {
  // Incognito hides the row outright: past taste is not paraded
  // while recording is paused, and nothing here writes anything.
  if (IncognitoMode.on) return const [];

  final profiles = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  // Fail-closed on an unknown profile (no store registered, or
  // registered but not yet loaded for the current user): we
  // cannot prove whose taste this is or that it is not a Kids
  // profile, so no row — the same shape the statistics gate uses.
  // A store that has not loaded still reports the default
  // (non-Kids) profile, so registration alone is not proof.
  if (profiles == null || !profiles.isLoadedForCurrentUser) return const [];
  final profileId = profiles.dataProfileId;
  if (!BecauseYouPrefs.enabledFor(profileId)) return const [];

  // Fail-closed adult gate, the same shape the metadata repository
  // enforces: the global adult-metadata switch AND a non-Kids
  // profile. Either missing/off means adult seeds and candidates
  // are dropped by the scorer, independently.
  final adultMetadata =
      sl.isRegistered<PlaybackPrefs>() &&
      Hive.isBoxOpen(PlaybackPrefs.boxName) &&
      sl<PlaybackPrefs>().adultMetadata;
  final adultAllowed =
      adultMetadata && profiles.adultMetadataAllowed;

  final myList = sl.isRegistered<MyListStore>() ? sl<MyListStore>() : null;
  final statusStore = sl.isRegistered<ListStatusStore>()
      ? sl<ListStatusStore>()
      : null;
  // The tracker library seeds/excludes only for the default profile
  // when it is not a Kids profile (see the scope decision above);
  // the default profile can be edited into a Kids profile, so the
  // id alone is not proof the owner is looking. For any other
  // profile it contributes adult-veto evidence only, and it is
  // fingerprinted either way: a tracker copy flipping to adult
  // must bust the memo, or the veto would arrive one paint late.
  // The fingerprint is an in-memory memo key, never shown or kept.
  final isKids = profiles.activeProfile.isKids;
  // AY31: "Less like this" was recorded (UX11) but never read back —
  // the scorer's hidden/penalty inputs had no production caller, so
  // rejected titles kept returning. Read this profile's feedback
  // under the same gate that recorded it (Kids/blocked reads empty;
  // incognito already returned above, so no session feedback here).
  final feedback = BecauseYouFeedbackStore.read(
    profileId,
    becauseYouFeedbackMode(
      identityLoaded: true,
      isKids: isKids,
      incognito: false,
    ),
  );
  final tracker = profileId == kDefaultProfileId && !isKids
      ? trackerLibrary
      : null;
  final now = DateTime.now();
  final memoKey = [
    profileId,
    kind.name,
    // Decay is date-driven: crossing the decay boundary at
    // midnight must bust the memo even when no input changed.
    '${now.year}-${now.month}-${now.day}',
    adultAllowed,
    isKids,
    feedback.fingerprint,
    Object.hashAll([
      for (final section in sections) ...[
        section.title,
        for (final item in section.items) _itemFingerprint(item),
      ],
    ]),
    trackerLibrary == null
        ? -1
        : Object.hashAll([
            for (final entry in trackerLibrary) ...[
              _itemFingerprint(entry.item),
              entry.status,
              entry.progress,
            ],
          ]),
    myList?.revision.value ?? -1,
    statusStore?.revision.value ?? -1,
    WatchHistory.revision.value,
    ReadHistory.revision.value,
    ActivityLedger.revision,
    _boxFingerprint(MyListStore.boxName, profileId),
    _boxFingerprint(ListStatusStore.boxName, profileId),
    _boxFingerprint(WatchHistory.boxName, profileId),
    _boxFingerprint(ReadHistory.boxName, profileId),
    _boxFingerprint(ActivityLedger.boxName, profileId),
  ].join('|');
  if (memoKey == _memoKey) return _memoPicks;

  final seeds = <BecauseYouSeed>[];
  final negativeSeeds = <BecauseYouSeed>[];
  final exclusions = BecauseYouExclusions();
  // Adult evidence from any row/source, for the veto below: this
  // profile's My List and ledger, the tracker library (veto-only
  // when it may not seed), and adult copies in the sections
  // themselves. Applied to seeds here and handed to the scorer,
  // which applies it to clean candidates too.
  final adultVeto = <String>{};
  if (!adultAllowed) {
    if (trackerLibrary != null) {
      for (final entry in trackerLibrary) {
        if (entry.item.isAdult) {
          adultVeto.addAll(becauseYouItemIdentities(entry.item));
        }
      }
    }
    // Section copies of ANY kind: an adult copy filtered out of
    // this kind's pool by type is still adult evidence for the
    // same title's clean copy or seed inside the pool.
    for (final section in sections) {
      for (final item in section.items) {
        if (item.isAdult) {
          adultVeto.addAll(becauseYouItemIdentities(item));
        }
      }
    }
  }

  if (myList != null && Hive.isBoxOpen(MyListStore.boxName)) {
    final statusOpen = Hive.isBoxOpen(ListStatusStore.boxName);
    for (final item in myList.all()) {
      exclusions.addItem(item);
      if (item.isAdult) adultVeto.addAll(becauseYouItemIdentities(item));
      final status = statusOpen && statusStore != null
          ? statusStore.statusOf(item)
          : null;
      final seed = _librarySeed(item, status, kind: kind);
      if (seed != null) seeds.add(seed);
      final dropped = _droppedSeed(item, status, kind: kind);
      if (dropped != null) negativeSeeds.add(dropped);
    }
  }

  if (tracker != null) {
    for (final entry in tracker) {
      exclusions.addItem(entry.item);
      final seed = _librarySeed(
        entry.item,
        entry.status,
        kind: kind,
        progress: entry.progress,
      );
      if (seed != null) seeds.add(seed);
      final dropped = _droppedSeed(entry.item, entry.status, kind: kind);
      if (dropped != null) negativeSeeds.add(dropped);
    }
  }

  if (sl.isRegistered<ActivityLedger>()) {
    final ledger = sl<ActivityLedger>().entriesFor(profileId);
    final format = _typeFor(kind).name;
    for (final entry in ledger.entries) {
      exclusions.addExact(entry.sourceId, entry.showId);
      // Twin evidence the row carries: the external keys snapshot
      // from My List, plus the canonical id spelled in the show id /
      // identity key (legacy rows have only the spelling).
      final formatIsTv = entry.format == 'tv'
          ? true
          : entry.format == 'movie'
          ? false
          : null;
      final rowExternalKeys = <String>{
        for (final key in entry.externalKeys)
          ?becauseYouNormalizeExternalKey(key),
        ...becauseYouCanonicalExternalKeys(
          entry.showId,
          tmdbIsTv: formatIsTv,
        ),
        if (entry.identityKey != null)
          ...becauseYouCanonicalExternalKeys(
            _identityTaggedId(entry.identityKey!),
            tmdbIsTv: formatIsTv,
          ),
      };
      exclusions.addExternalKeys(rowExternalKeys);
      final rowIdentities = <String>{
        ...rowExternalKeys,
        if (entry.showId.trim().isNotEmpty)
          becauseYouExactKey(entry.sourceId, entry.showId),
        ?becauseYouTitleIdentity(entry.title),
      };
      // Adult evidence vetoes across daily rows and sources alike,
      // whatever this row's own completion/format: a title the
      // catalogue once marked adult does not seed Kids / adult-off
      // through a clean snapshot.
      if (entry.isAdult == true) adultVeto.addAll(rowIdentities);
      if (!entry.completed || entry.format != format) continue;
      // Fail-closed adult proof: unknown (legacy) ledger rows do
      // not seed — and are never quoted — unless adult is allowed;
      // only an explicit false seeds a Kids / adult-off row. An
      // explicit true still reaches the scorer as an adult seed so
      // its veto there matches the one applied below.
      if (!adultAllowed && entry.isAdult == null) continue;
      seeds.add(
        BecauseYouSeed(
          key: becauseYouExactKey(entry.sourceId, entry.showId),
          title: entry.title,
          genres: entry.genres,
          // A completed ledger UNIT (episode/chapter), not a
          // finished title: the reason says watched/read, and
          // seedCompleted stays false so no caller can claim more.
          completed: false,
          weight: becauseYouLedgerWeight,
          reading: _readingKind(kind),
          isAdult: entry.isAdult ?? false,
          identityKeys: rowIdentities,
          ageDays: _ledgerAgeDays(entry.localDate),
          signal: _readingKind(kind)
              ? BecauseYouSignal.read
              : BecauseYouSignal.watched,
        ),
      );
    }
  }

  if (sl.isRegistered<WatchHistory>() &&
      Hive.isBoxOpen(WatchHistory.boxName)) {
    for (final entry in sl<WatchHistory>().all()) {
      exclusions.addExact(entry.sourceId, entry.showId);
      final mal = entry.malId;
      if (mal != null) exclusions.externalKeys.add('mal:$mal');
      // Canonical id spelled in the show id / url (al:/tmdb:/imdb:)
      // is twin evidence too, not only the MAL field. The episode
      // url counts as well: a legacy row with an empty showUrl and
      // a bare `tmdb:<n>` showId still carries its kind in the
      // episode link (`zm://tv/tmdb:<n>/ep/1`), and without it the
      // namespace is unknowable and the twin slips through.
      exclusions.addExternalKeys(
        becauseYouCanonicalExternalKeys(entry.showId),
      );
      exclusions.addExternalKeys(
        becauseYouCanonicalExternalKeys(entry.showUrl),
      );
      exclusions.addExternalKeys(
        becauseYouCanonicalExternalKeys(entry.episodeUrl),
      );
    }
  }
  if (sl.isRegistered<ReadHistory>() && Hive.isBoxOpen(ReadHistory.boxName)) {
    for (final entry in sl<ReadHistory>().all()) {
      exclusions.addExact(entry.sourceId, entry.showId);
      exclusions.addExternalKeys(
        becauseYouCanonicalExternalKeys(entry.showId),
      );
      final showUrl = entry.showUrl;
      if (showUrl != null) {
        exclusions.addExternalKeys(
          becauseYouCanonicalExternalKeys(showUrl),
        );
      }
      exclusions.addExternalKeys(
        becauseYouCanonicalExternalKeys(entry.detailUrl),
      );
      // The chapter url is twin evidence too: a legacy row with an
      // opaque showId and an empty showUrl still spells its
      // canonical id in the chapter link (`zm://manga/al:<n>/c1`),
      // the read-side mirror of the watch episodeUrl above.
      exclusions.addExternalKeys(
        becauseYouCanonicalExternalKeys(entry.chapterUrl),
      );
    }
  }

  // Apply the adult veto across rows/sources before scoring (the
  // scorer applies the same veto among the seeds it receives).
  if (!adultAllowed && adultVeto.isNotEmpty) {
    seeds.removeWhere(
      (seed) => becauseYouSeedIdentities(seed).any(adultVeto.contains),
    );
  }

  final type = _typeFor(kind);
  final candidateItems = [
    for (final section in sections)
      for (final item in section.items)
        if (item.type == type) item,
  ];
  final signals = becauseYouCandidateSignals(candidateItems);
  // Audit B9: MMR diversity re-rank over the scorer's already-gated
  // picks (lambda 0.8 keeps taste dominant; top pick stays first).
  // Reorders only — it can never admit a candidate the scorer gated.
  final picks = diversifyBecauseYou(scoreBecauseYou(
    candidates: candidateItems,
    seeds: seeds,
    exclusions: exclusions,
    adultAllowed: adultAllowed,
    adultVetoIdentities: adultVeto,
    negativeSeeds: negativeSeeds,
    // AY11 jarum: AY31 membaca feedback + fingerprint saja;
    // hidden/penalty tidak pernah dioper, jadi "Less like this"
    // tetap tidak bekerja. Dioper sekarang, di bawah gate yang
    // sama yang membacanya di atas.
    hiddenIdentities: feedback.hiddenIdentities,
    lessLikeGenrePenalty: feedback.genrePenalty,
    candidateTags: signals.tags,
    candidateCreators: signals.creators,
  ));
  _memoKey = memoKey;
  _memoPicks = picks;
  return picks;
}

/// AY11: candidate tag/creator signals keyed by candidate item id,
/// from data the catalogue payload already carried onto the row
/// ([MediaItem.tags]/[MediaItem.creators]) — no request, no detail
/// fetch. Trimmed, case-insensitively deduped (first spelling
/// wins), capped; items stating neither are absent, never empty
/// lists the scorer would have to second-guess.
({Map<String, List<String>> tags, Map<String, List<String>> creators})
becauseYouCandidateSignals(Iterable<MediaItem> items) {
  List<String> clean(List<String> raw, int cap) {
    final seen = <String>{};
    final out = <String>[];
    for (final value in raw) {
      final trimmed = value.trim();
      if (trimmed.isEmpty || !seen.add(trimmed.toLowerCase())) continue;
      out.add(trimmed);
      if (out.length >= cap) break;
    }
    return out;
  }

  final tags = <String, List<String>>{};
  final creators = <String, List<String>>{};
  for (final item in items) {
    final t = clean(item.tags, 12);
    if (t.isNotEmpty) tags[item.id.value] = t;
    final c = clean(item.creators, 4);
    if (c.isNotEmpty) creators[item.id.value] = c;
  }
  return (tags: tags, creators: creators);
}
