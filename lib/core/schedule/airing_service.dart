import 'package:dio/dio.dart';

import '../anilist/anilist_graphql.dart';
import '../models/media_item.dart' show normalizeTitle;
import '../error/network_failure.dart';
import '../time/calendar_day.dart';
import 'schedule_models.dart';
import 'package:hutatsu/core/null_if_empty.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

const ApiUrl _kAniListEndpoint = AniListGraphql.endpoint;

/// UTC-epoch-seconds window: local midnight today .. +7 days.
({int startSec, int endSec}) weekWindowUtc(DateTime nowLocal) {
  final startLocal = localDayOf(nowLocal);
  // Calendar days, not 168 elapsed hours: across a DST change the
  // window is 167/169 hours and must still end at local midnight.
  final endLocal = addCalendarDays(startLocal, 7);
  return (
    startSec: startLocal.toUtc().millisecondsSinceEpoch ~/ 1000,
    endSec: endLocal.toUtc().millisecondsSinceEpoch ~/ 1000,
  );
}

/// Maps `data['Page']['airingSchedules']` → entries (SFW, valid media only).
///
/// Per-entry fail-closed: one malformed entry never loses the whole range
/// (the caller turns a throw into an empty schedule). Broken optional
/// fields degrade to null/0/empty; an entry with no usable title or an
/// out-of-range [airingAt] is dropped alone, siblings survive.
List<AiringEntry> parseAiringSchedules(Map<Object?, Object?> data) {
  final page = data['Page'];
  final list = (page is Map) ? page['airingSchedules'] : null;
  if (list is! List) return const [];
  // Type-checked, never cast: a wrong-typed optional field is absent,
  // not a reason to throw away every other entry in the range.
  String? str(Object? v) => (v is String && v.trim().isNotEmpty) ? v : null;
  final out = <AiringEntry>[];
  for (final raw in list) {
    if (raw is! Map) continue;
    final media = raw['media'];
    if (media is! Map) continue;
    // Siklus107+108: isAdult bukan bool
    // ("true"/1/null) atau ABSEN status
    // adult-nya tak terbukti — query selalu
    // meminta bool (probe nyata segar 23 Des
    // luna bool 81/81 absent 0), bentuk lain
    // respons rusak buang fail-closed SFW;
    // partial lewat malformedDrop siklus106.
    if (media['isAdult'] is! bool) continue;
    if (media['isAdult'] == true) continue;
    final titleMap = media['title'];
    final english = (titleMap is Map) ? str(titleMap['english']) : null;
    final romaji = (titleMap is Map) ? str(titleMap['romaji']) : null;
    final title = english ?? romaji ?? '';
    if (title.isEmpty) continue;
    final airingAt = raw['airingAt'];
    // Epoch seconds, bounded to a plausible airing window (1970..2100):
    // an unbounded value overflows the x1000 millisecond conversion.
    if (airingAt is! int || airingAt < 0 || airingAt > 4102444800) continue;
    final coverMap = media['coverImage'];
    final cover = (coverMap is Map) ? str(coverMap['large']) : null;
    // Siklus82: altTitle yang normalize-nya kosong
    // (tanda baca saja) atau sama dengan english bukan
    // alias — kunci kosong bersama menelan acara beda
    // di dedupe dan match judul kosong di FollowedShows.
    final alt = (english != null &&
            romaji != null &&
            normalizeTitle(romaji).isNotEmpty &&
            normalizeTitle(romaji) != normalizeTitle(english))
        ? romaji
        : null;
    final idMal = media['idMal'];
    final episode = raw['episode'];
    out.add(AiringEntry(
      altTitle: alt,
      malId: (idMal is int && idMal > 0) ? MalId(idMal) : null,
      title: title,
      coverUrl: ImageUrl.fromNullable(cover),
      episode: (episode is int && episode > 0) ? episode : 0,
      airsAtLocal:
          DateTime.fromMillisecondsSinceEpoch(airingAt * 1000).toLocal(),
      format: str(media['format']) ?? '',
      bannerUrl: ImageUrl.fromNullable(str(media['bannerImage'])),
      synopsis: _cleanDescription(str(media['description'])),
    ));
  }
  return out;
}

/// AniList descriptions carry lightweight HTML (`<br>`, `<i>`, `<b>`). Strip
/// tags + collapse whitespace so it fits a two-line card synopsis. Null/empty → null.
String? _cleanDescription(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final text = raw
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return text.nullIfEmpty;
}

/// Groups entries by their local calendar day, each day's list time-sorted.
Map<DateTime, List<AiringEntry>> groupByLocalDay(List<AiringEntry> entries) {
  final map = <DateTime, List<AiringEntry>>{};
  for (final e in entries) {
    final day = localDayOf(e.airsAtLocal);
    (map[day] ??= []).add(e);
  }
  for (final entry in map.entries) {
    // Same air time is common; title, episode, then MAL id decide.
    map[entry.key] = stableSorted(
      entry.value,
      ((AiringEntry a, AiringEntry b) =>
              a.airsAtLocal.compareTo(b.airsAtLocal))
          .thenBy((e) => e.title.toLowerCase())
          .thenBy((e) => e.episode)
          .thenBy((e) => e.malId ?? 0),
    );
  }
  return map;
}

List<AiringEntry> filterByMalIds(List<AiringEntry> entries, Set<MalId> malIds) =>
    entries.where((e) => e.malId != null && malIds.contains(e.malId)).toList();

/// The shows the "My List" filter should keep.
///
/// MAL ids alone were not enough. A list entry only carries a malId once
/// metadata enrichment has run, and an item added straight from a source
/// usually has none — so the set came out empty, nothing matched, and the
/// schedule claimed you follow nothing while the very same show sat in the
/// unfiltered list. (Verified against BLACK TORCH: AniList publishes
/// `idMal: 61169` for it, so the airing side was fine; the list side had no
/// id to match with.)
///
/// Titles are the fallback, normalized so case and punctuation can't break it.
class FollowedShows {
  const FollowedShows({this.malIds = const {}, this.titles = const {}});

  final Set<MalId> malIds;

  /// Already normalized via [normalizeTitle].
  final Set<String> titles;

  bool get isEmpty => malIds.isEmpty && titles.isEmpty;

  bool matches(AiringEntry e) {
    if (e.malId != null && malIds.contains(e.malId)) return true;
    if (titles.isEmpty) return false;
    // Siklus82: judul/altTitle normalize-kosong tidak
    // pernah match, walau titles memuat '' dari entri
    // daftar berjudul tanda-baca saja.
    final title = normalizeTitle(e.title);
    if (title.isNotEmpty && titles.contains(title)) return true;
    final alt = e.altTitle;
    if (alt == null) return false;
    final altNorm = normalizeTitle(alt);
    return altNorm.isNotEmpty && titles.contains(altNorm);
  }
}

List<AiringEntry> filterByFollowed(
  List<AiringEntry> entries,
  FollowedShows followed,
) =>
    entries.where(followed.matches).toList();

/// Fetches this week's anime airing schedule from AniList (public, no auth).
class AiringService {
  AiringService(this._dio);
  final Dio _dio;

  static const String _query = r'''
query ($start: Int, $end: Int, $page: Int) {
  Page(page: $page, perPage: 50) {
    pageInfo { hasNextPage currentPage lastPage total perPage }
    airingSchedules(airingAt_greater: $start, airingAt_lesser: $end, sort: TIME) {
      episode
      airingAt
      media {
        idMal
        title { romaji english }
        coverImage { large }
        bannerImage
        description(asHtml: false)
        format
        isAdult
      }
    }
  }
}''';

  /// Returns every SFW airing event in the next 7 days, or `[]` on any error.
  /// Whether the LAST attempt failed because nothing could reach the network.
  ///
  /// This service returns `[]` for every failure so a bad response never
  /// breaks the screen — which also means the caller cannot tell "offline"
  /// from "genuinely nothing scheduled". Reset at the start of each attempt
  /// and read straight after, so the two can be told apart without changing
  /// the return type everything already depends on.
  bool lastFailureOffline = false;

  /// Whether the LAST attempt returned a partial schedule:
  /// page 1 arrived but at least one rest page failed and
  /// was dropped alone (siklus78 per-page fail-closed).
  /// Reset at the start of each attempt, read straight
  /// after — the caller can tell a complete week from a
  /// silently truncated one (siklus79).
  bool lastFetchPartial = false;

  Future<List<AiringEntry>> weekAiring({DateTime? now}) {
    lastFailureOffline = false;
    lastFetchPartial = false;
    final win = weekWindowUtc(now ?? DateTime.now());
    return _fetchRange(win.startSec, win.endSec, maxPages: 10);
  }

  /// Every SFW airing event in the local week starting at [weekStart]
  /// (local midnight, Monday), for the UX12 weekly calendar's week
  /// navigation. Same contract as [weekAiring]: `[]` on any error, with
  /// [lastFailureOffline] saying whether the network was unreachable.
  Future<List<AiringEntry>> airingForWeek(DateTime weekStart) {
    lastFailureOffline = false;
    lastFetchPartial = false;
    final startLocal = DateTime(weekStart.year, weekStart.month, weekStart.day);
    final endLocal = DateTime(startLocal.year, startLocal.month, startLocal.day + 7);
    return _fetchRange(
      startLocal.toUtc().millisecondsSinceEpoch ~/ 1000,
      endLocal.toUtc().millisecondsSinceEpoch ~/ 1000,
      maxPages: 10,
    );
  }

  /// Paginated AniList airingSchedules fetch for a UTC-epoch-seconds window.
  /// Fetches pages in order and stops after a page reports
  /// hasNextPage=false (siklus84: the old parallel batch
  /// always fired pages 2..[maxPages] — 9 wasted requests
  /// against AniList's 30/minute limit when page 2 was
  /// already last, probe siklus83 total 88). A failed rest
  /// page is dropped alone and fetching continues with the
  /// next page (siklus78 per-page fail-closed), since its
  /// hasNextPage is unknown. Never throws — `[]` on error.
  Future<List<AiringEntry>> _fetchRange(
    int startSec,
    int endSec, {
    required int maxPages,
  }) async {
    try {
      final first = await _fetchPage(startSec, endSec, 1);
      // Siklus84: GraphQL errors bersama data.Page parsial
      // — entri tiba tapi tidak lengkap, tandai partial.
      if (first.partial) lastFetchPartial = true;
      if (maxPages <= 1 || !first.hasNext) return first.entries;
      // Per-page fail-closed (siklus78): one rest page failing
      // (429/500/network) drops that page alone, fetching
      // continues (hasNextPage halaman gagal tak diketahui).
      // Siklus84: berhenti sesudah hasNextPage=false —
      // hemat ratelimit 30/menit, bukan selalu 9 request.
      final rest = <List<AiringEntry>>[];
      var cappedWithNext = false;
      // Siklus96: akhir airingAt mentah halaman
      // terakhir yang berhasil, untuk cek urutan
      // antar-halaman sort:TIME di bawah.
      var prevLastAiringAt = first.lastAiringAt;
      // Siklus98: total/lastPage halaman terakhir
      // yang berhasil untuk cek silang antar-halaman
      // di bawah.
      var prevTotal = first.total;
      var prevLastPage = first.lastPage;
      for (var page = 2; page <= maxPages; page++) {
        try {
          final result = await _fetchPage(startSec, endSec, page);
          if (result.partial) lastFetchPartial = true;
          // Siklus96: halaman berikut mulai sebelum
          // akhir halaman sebelumnya melanggar
          // sort:TIME antar-halaman (probe nyata
          // 23 Des luna: page2 first 1798273800 >=
          // page1 last 1798272000). Partial
          // fail-closed, entri utuh, request tidak
          // ditambah. Tie first==last sah; halaman
          // kosong/gagal tidak menggeser pembanding.
          final firstAiringAt = result.firstAiringAt;
          final prevLast = prevLastAiringAt;
          if (firstAiringAt != null &&
              prevLast != null &&
              firstAiringAt < prevLast) {
            lastFetchPartial = true;
          }
          if (result.lastAiringAt != null) {
            prevLastAiringAt = result.lastAiringAt;
          }
          // Siklus98: total/lastPage berubah antar-
          // halaman uncapped (dua-duanya total int
          // <5000; capped page1 5000/last100 ->
          // uncapped page2 88/last2 bentuk probe
          // nyata tidak dinilai) adalah jadwal
          // bergeser antar-request, entri bisa
          // hilang/berlebih senyap. Partial
          // fail-closed, entri utuh, request tidak
          // ditambah. Halaman gagal/absen total tidak
          // menggeser pembanding.
          // Siklus99: arah sebaliknya uncapped akurat
          // -> capped 5000/last100 juga bukan bentuk
          // probe (capped hanya estimasi awal yang
          // menjadi akurat sesudahnya, bukan muncul
          // sesudah total akurat) — jadwal bergeser/
          // respons rusak yang sama, partial
          // fail-closed. Capped->capped dan
          // capped->uncapped bentuk probe tetap utuh.
          // Siklus101: capped -> capped yang
          // total/lastPage-nya berubah juga bukan
          // bentuk probe (probe nyata segar 23 Des
          // luna: capped hanya 5000/100 awal lalu
          // uncapped 88/2) — jadwal bergeser antar-
          // request yang sama. Capped sama persis
          // dan capped -> uncapped tetap utuh.
          final resultTotal = result.total;
          if (prevTotal != null &&
              resultTotal != null &&
              ((prevTotal < 5000 &&
                      (resultTotal >= 5000 ||
                          resultTotal != prevTotal ||
                          (prevLastPage != null &&
                              result.lastPage != null &&
                              result.lastPage != prevLastPage))) ||
                  (prevTotal >= 5000 &&
                      resultTotal >= 5000 &&
                      (resultTotal != prevTotal ||
                          (prevLastPage != null &&
                              result.lastPage != null &&
                              result.lastPage != prevLastPage))))) {
            lastFetchPartial = true;
          }
          // Siklus103: lastPage berubah
          // antar-halaman selagi total absen di
          // salah satu/kedua halaman juga jadwal
          // bergeser (probe AniList nyata segar
          // 23 Des luna: lastPage hanya berubah
          // capped 5000/100 -> uncapped 88/2
          // dengan total hadir dua-duanya).
          // Cek siklus98-101 di atas hanya jalan
          // bila kedua total hadir, jadi bentuk
          // total-absen ini lolos senyap. Partial
          // fail-closed, entri utuh, request
          // tidak ditambah. LastPage stabil /
          // absen dan capped->uncapped bentuk
          // probe tetap utuh; pembanding lastPage
          // digeser walau total absen.
          final resultLastPage = result.lastPage;
          if (prevLastPage != null &&
              resultLastPage != null &&
              resultLastPage != prevLastPage &&
              (prevTotal == null || result.total == null) &&
              // Pin siklus91 bentuk probe last
              // 100 -> uncapped total absen utuh.
              !(prevLastPage == 100 && resultLastPage < 100)) {
            lastFetchPartial = true;
          }
          if (result.total != null) {
            prevTotal = result.total;
          }
          if (result.lastPage != null) {
            prevLastPage = result.lastPage;
          }
          rest.add(result.entries);
          if (!result.hasNext) break;
          // Siklus86: berhenti karena cap maxPages
          // padahal AniList masih bilang ada halaman
          // berikut = jadwal terpotong; tandai partial
          // agar banner siklus81 muncul, bukan senyap
          // sekelas pageInfo rusak siklus85. Request
          // tidak ditambah (hemat ratelimit siklus84).
          if (page == maxPages) cappedWithNext = true;
        } catch (_) {
          lastFetchPartial = true;
          rest.add(const []);
        }
      }
      if (cappedWithNext) lastFetchPartial = true;
      // Dedupe exact repeats across pages (siklus79):
      // pagination can shift under sort:TIME ties, so the
      // same airing event lands on two pages and showed
      // twice. Key carries the title too — distinct shows
      // sharing malId/episode/time, and null-idMal entries
      // (6 of 88 in the 22 Dec probe), never collapse.
      // Siklus82: malId null bukan alias 0. Acara sama
      // antar-halaman bisa kehilangan idMal di satu
      // halaman (mal vs null tetap duplikat), dan dua
      // acara beda null-mal berjudul english sama
      // dibedakan altTitle romaji-nya (alt beda = acara
      // beda, tidak ditelan). Alias normalize-kosong
      // tidak ikut kunci.
      Set<String> aliases(AiringEntry e) => {
            if (normalizeTitle(e.title).isNotEmpty)
              normalizeTitle(e.title),
            if (e.altTitle case final alt?
                when normalizeTitle(alt).isNotEmpty)
              normalizeTitle(alt),
          };
      bool sameEvent(AiringEntry a, AiringEntry b) {
        if (a.episode != b.episode ||
            a.airsAtLocal.millisecondsSinceEpoch !=
                b.airsAtLocal.millisecondsSinceEpoch) {
          return false;
        }
        if (a.malId != null && b.malId != null && a.malId != b.malId) {
          return false;
        }
        final altA =
            a.altTitle == null ? '' : normalizeTitle(a.altTitle ?? '');
        final altB =
            b.altTitle == null ? '' : normalizeTitle(b.altTitle ?? '');
        if (altA.isNotEmpty && altB.isNotEmpty && altA != altB) {
          return false;
        }
        return aliases(a).intersection(aliases(b)).isNotEmpty;
      }

      final out = <AiringEntry>[];
      for (final e in [
        ...first.entries,
        for (final entries in rest) ...entries,
      ]) {
        if (out.any((kept) => sameEvent(kept, e))) continue;
        out.add(e);
      }
      return out;
    } catch (e) {
      lastFailureOffline = await isOfflineErrorConfirmed(e);
      // Siklus83: page1 gagal bukan-offline (429/4xx/
      // GraphQL errors) adalah jadwal terpotong kosong,
      // bukan minggu kosong sah — tandai partial agar
      // banner siklus81 muncul, bukan senyap.
      if (!lastFailureOffline) lastFetchPartial = true;
      return const [];
    }
  }

  /// One AniList page → its entries plus whether AniList claims more pages.
  Future<
      ({
        List<AiringEntry> entries,
        bool hasNext,
        bool partial,
        int? firstAiringAt,
        int? lastAiringAt,
        int? total,
        int? lastPage
      })> _fetchPage(
    int startSec,
    int endSec,
    int page,
  ) async {
    final res = await _dio.post<Object?>(
      _kAniListEndpoint,
      data: {
        'query': _query,
        // Siklus87: airingAt_greater/lesser AniList
        // strict dua-duanya (probe nyata 23 Des:
        // greater==t dan lesser==t tidak memuat event
        // t). Kirim startSec-1 (detik bulat =>
        // airingAt >= startSec), endSec tetap (lesser
        // => airingAt < endSec): jendela persis
        // [startSec, endSec), event tepat tengah malam
        // lokal tidak lagi hilang dua minggu.
        'variables': {'start': startSec - 1, 'end': endSec, 'page': page},
      },
      options: Options(
        headers: AniListGraphql.headers,
        validateStatus: (s) => s != null && s < 500,
      ),
    );
    // Siklus83: validateStatus <500 di atas membuat
    // 429/4xx tidak melempar DioException; tanpa cek ini
    // halaman terpotong senyap (entries kosong, partial
    // tetap false). AniList ratelimit nyata 30/menit
    // (probe 23 Des) dan fetch minggu = sampai 10 halaman,
    // jadi 429 jalur nyata. GraphQL errors 200 tanpa
    // data.Page sama senyapnya. Keduanya gagal halaman:
    // rest page ditandai partial oleh safePage, page1
    // ditandai partial di catch _fetchRange. Halaman
    // kosong sah (Page ada, airingSchedules []) utuh.
    final status = res.statusCode ?? 0;
    final data = res.data;
    final root = (data is Map<Object?, Object?> &&
            data['data'] is Map<Object?, Object?>)
        ? data['data'] as Map<Object?, Object?>
        : const <Object?, Object?>{};
    if (status >= 400 || root['Page'] is! Map) {
      throw StateError('AniList airing page $page failed: '
          'HTTP $status');
    }
    final page0 = root['Page'];
    // Siklus85: pageInfo/hasNextPage rusak (hilang,
    // bukan Map, bukan bool) senyap fail-open jadi
    // hasNext=false tanpa partial — jadwal terpotong
    // tanpa banner. Query selalu meminta pageInfo
    // { hasNextPage } bool, jadi bentuk lain = respons
    // rusak: partial fail-closed, entri utuh, request
    // tidak ditambah (hemat ratelimit siklus84).
    // Bentuk rusak sekelas: airingSchedules bukan List
    // (entri hilang senyap) dan errors bukan List
    // non-null bersama Page.
    final pageInfo = (page0 is Map) ? page0['pageInfo'] : null;
    final hasNextRaw = (pageInfo is Map) ? pageInfo['hasNextPage'] : null;
    // Siklus88: hasNextPage=false palsu dini memotong
    // senyap (sisa siklus87). Probe AniList nyata
    // 23 Des dari luna: page1 50 entri hasNext=true
    // lastPage=100 total capped 5000, page2 38 entri
    // hasNext=false total=88 lastPage=2 currentPage
    // cocok. Cek silang: lastPage>page mengalahkan
    // hasNext=false (halaman berikut tetap diambil,
    // cap maxPages siklus86 tetap), kontradiksi /
    // currentPage tak cocok = partial fail-closed.
    // lastPage/currentPage absen (respons lama) tidak
    // ditandai — hanya kontradiksi terbukti.
    final lastPageRaw = (pageInfo is Map) ? pageInfo['lastPage'] : null;
    final currentPageRaw =
        (pageInfo is Map) ? pageInfo['currentPage'] : null;
    // Siklus89: arah sebaliknya + tipe rusak. Probe
    // AniList nyata 23 Des dari luna: page1 50 entri
    // hasNext=true lastPage=100 total capped 5000,
    // page2 38 hasNext=false lastPage=2 total=88,
    // page3 0 entri lastPage=3, jendela kosong
    // lastPage=1 total=0 — lastPage/currentPage
    // selalu int >=1. hasNext=true palsu padahal
    // lastPage<=page membuat fetch halaman hantu
    // sampai cap maxPages (buang ratelimit) tanpa
    // partial; lastPage<=page mengalahkan hasNext
    // dua arah seperti siklus88. Hadir tapi bukan
    // int positif = cek silang mati senyap, partial
    // fail-closed sekelas hasNext bukan-bool
    // siklus85. Absen tetap tidak ditandai.
    final lastPageSaysMore = lastPageRaw is int && lastPageRaw > page;
    final lastPageSaysEnd = lastPageRaw is int && lastPageRaw <= page;
    final hasNext =
        (hasNextRaw == true || lastPageSaysMore) && !lastPageSaysEnd;
    final pageInfoContradiction =
        (hasNextRaw == false && lastPageSaysMore) ||
            (hasNextRaw == true && lastPageSaysEnd) ||
            (lastPageRaw != null &&
                (lastPageRaw is! int || lastPageRaw <= 0)) ||
            (currentPageRaw != null &&
                (currentPageRaw is! int || currentPageRaw <= 0)) ||
            (currentPageRaw is int && currentPageRaw != page);
    final schedules = (page0 is Map) ? page0['airingSchedules'] : null;
    // Siklus84: errors non-kosong bersama Page = parsial.
    final errors = (data is Map) ? data['errors'] : null;
    // Siklus90: jendela [startSec, endSec) siklus87 hanya
    // dijaga server (probe AniList nyata 23 Des dari luna:
    // page1 50 entri lastPage=100 total=5000, page2 38
    // lastPage=2 total=88, page3 0 lastPage=3, semua
    // airingAt dalam jendela). Respons bergeser yang
    // memuat entri sebelum start / >= end masuk jadwal
    // minggu ini + hari asing groupByLocalDay tanpa
    // partial. Saring klien ke jendela persis, buang luar
    // jendela = partial fail-closed, request tidak
    // ditambah (hemat ratelimit siklus84).
    final parsed = parseAiringSchedules(root);
    final inWindow = parsed
        .where((e) {
          final sec = e.airsAtLocal.millisecondsSinceEpoch ~/ 1000;
          return sec >= startSec && sec < endSec;
        })
        .toList();
    // Siklus91: bentuk pageInfo vs isi halaman.
    // Probe AniList nyata 23 Des dari luna: page1 50
    // entri hasNext=true last=100 total capped 5000
    // perPage=50, page2 38 hasNext=false last=2
    // total=88, page3 0 entri current=3 last=3,
    // kosong last=1 total=0. Query meminta perPage:50
    // jadi halaman mentah >50 entri (sebelum saring
    // adult/jendela) adalah respons bergeser/proksi
    // yang menggabung halaman; page melewati lastPage
    // (currentPage absen lolos cek siklus88/89) juga
    // respons bergeser. Keduanya partial fail-closed
    // sekelas kontradiksi pageInfo, entri utuh,
    // request tidak ditambah. Halaman pendek+hasNext
    // TIDAK ditandai: pin lama siklus79-89 memodelkan
    // halaman abstrak 1 entri, dinyatakan jujur.
    // Penuh 50+hasNext / pendek terakhir / kosong
    // last==page bentuk probe tetap utuh.
    final pageShapeContradiction =
        (schedules is List && schedules.length > 50) ||
            (lastPageRaw is int && page > lastPageRaw);
    // Siklus92: pageInfo.total dicek silang isi.
    // Probe AniList nyata 23 Des dari luna: page1 50
    // entri hasNext=true last=100 total=5000 capped
    // perPage=50, page2 38 hasNext=false last=2
    // total=88 (<= kapasitas 2*50). Total lebih kecil
    // dari isi halaman mentah ini saja, atau akhir
    // diklaim (hasNext=false/lastPage<=page) padahal
    // total melewati kapasitas terambil page*50,
    // adalah entri hilang senyap; total hadir tapi
    // bukan int >=0 cek silang mati senyap sekelas
    // lastPage rusak siklus89. Partial fail-closed,
    // entri utuh, request tidak ditambah. Total
    // capped page1 hasNext=true dan total absen
    // (respons lama) tidak ditandai.
    final totalRaw = (pageInfo is Map) ? pageInfo['total'] : null;
    final endClaimed = hasNextRaw == false || lastPageSaysEnd;
    final totalContradiction = (totalRaw != null &&
            (totalRaw is! int || totalRaw < 0)) ||
        (totalRaw is int &&
            schedules is List &&
            totalRaw < schedules.length) ||
        (totalRaw is int && endClaimed && totalRaw > page * 50);
    // Siklus93: pageInfo.perPage dicek silang query.
    // Probe AniList nyata 23 Des dari luna: page1 50
    // entri hasNext=true last=100 total=5000
    // perPage=50, page2 38 hasNext=false last=2
    // total=88 perPage=50. Query meminta perPage:50;
    // perPage respons bukan 50 berarti ukuran
    // halaman bergeser (kapasitas page*50 cek total
    // siklus92 tidak cocok isi), hadir tapi bukan
    // int positif cek silang mati senyap sekelas
    // lastPage rusak siklus89, isi mentah melewati
    // perPage diklaim respons menggabung halaman.
    // Partial fail-closed, entri utuh, request
    // tidak ditambah. PerPage absen (respons lama)
    // tidak ditandai.
    final perPageRaw = (pageInfo is Map) ? pageInfo['perPage'] : null;
    final perPageContradiction = (perPageRaw != null &&
            (perPageRaw is! int || perPageRaw != 50)) ||
        (perPageRaw is int &&
            schedules is List &&
            schedules.length > perPageRaw);
    // Siklus94: hubungan total x lastPage x isi
    // halaman akhir. Probe AniList nyata 23 Des
    // dari luna: page1 50 hasNext=true last=100
    // total=5000 capped, page2 38 hasNext=false
    // last=2 total=88 (38 = 88-50 persis), page3
    // 0 last=3 total=100, kosong 0 last=1 total=0.
    // LastPage melewati ceil(total/50) selagi
    // halaman hantu masih di depan (page<lastPage,
    // total tak capped) dan isi mentah akhir tidak
    // sama sisa total adalah entri hilang/berlebih
    // senyap. Partial fail-closed, entri utuh,
    // hasNext tidak diubah, request tidak
    // ditambah. Total capped/absen tidak dinilai.
    // Siklus100: total capped (>=5000) yang
    // melewati kapasitas lastPage*50 (probe
    // nyata segar 23 Des luna: capped 5000
    // last=100 kapasitas persis, uncapped 88
    // last=2) adalah bentuk campuran capped/
    // accurate yang tidak pernah bentuk probe —
    // jadwal bergeser/respons rusak, partial
    // fail-closed sekelas cek siklus94, entri
    // utuh, hasNext tidak diubah, request tidak
    // ditambah. Capped 5000/100 dan total/last
    // absen tidak dinilai.
    // Siklus102: capped satu halaman yang bukan
    // pasangan persis 5000/100 (5000/101,
    // 5100/102) juga bukan bentuk probe (probe
    // nyata segar 23 Des luna: page1 capped
    // persis 5000/100, page2 uncapped 88/2,
    // page3 0/3/100) — lolos cek kapasitas
    // siklus100 dan capped->uncapped siklus101
    // senyap. Partial fail-closed sekelas,
    // entri utuh, hasNext tidak diubah, request
    // tidak ditambah. Capped persis dan
    // total/last absen tidak dinilai.
    final cappedTotalLastContradiction = totalRaw is int &&
        totalRaw >= 5000 &&
        lastPageRaw is int &&
        !(totalRaw == 5000 && lastPageRaw == 100);
    final totalLastContradiction = cappedTotalLastContradiction ||
        (totalRaw is int &&
            totalRaw > 0 &&
            totalRaw < 5000 &&
            lastPageRaw is int &&
            page < lastPageRaw &&
            lastPageRaw > (totalRaw + 49) ~/ 50) ||
        (totalRaw is int &&
            totalRaw >= 0 &&
            totalRaw < 5000 &&
            endClaimed &&
            schedules is List &&
            schedules.length != totalRaw - (page - 1) * 50 &&
            // Halaman sesudah akhir kosong sah (probe
            // page3 bentuk total membengkak): sisa
            // negatif + isi nol bukan kontradiksi.
            !(totalRaw - (page - 1) * 50 < 0 &&
                schedules.isEmpty));
    // Siklus104: isi halaman persis
    // menghabiskan total uncapped tapi
    // hasNextPage=true selagi lastPage absen
    // (probe AniList nyata segar 23 Des luna:
    // page2 38 = 88-50 persis, hasNext=false;
    // lastPage hadir bentuk ini sudah kena
    // cek ceil siklus94 / kontradiksi
    // siklus89) adalah halaman hantu senyap
    // + request terbuang. Partial fail-closed,
    // entri utuh, hasNext tidak diubah,
    // request tidak ditambah. Total capped/
    // absen dan isi belum menghabiskan total
    // tidak dinilai.
    // Siklus105: isi MELEBIHI sisa total
    // uncapped tapi hasNextPage=true bentuk
    // yang sama (probe nyata segar 23 Des
    // luna: page2 31 = 81-50 persis sisa,
    // hasNext=false) — cek total siklus92
    // hanya total < isi halaman ini saja.
    final totalExhaustedHasNextContradiction =
        totalRaw is int &&
            totalRaw > 0 &&
            totalRaw < 5000 &&
            hasNextRaw == true &&
            schedules is List &&
            schedules.length >= totalRaw - (page - 1) * 50;
    // Siklus110: halaman pendek (<50) yang
    // mengaku masih ada halaman berikut
    // selagi total melewati kapasitas
    // halaman ini (total > page*50) berarti
    // entri halaman ini hilang senyap —
    // halaman berikut mulai di offset
    // page*50 (probe AniList nyata segar
    // 23 Des luna: page1 50 penuh
    // hasNext=true total=5000 capped,
    // page2 30 hasNext=false total=80,
    // page3 0 hasNext=false total=100).
    // Partial fail-closed, entri utuh,
    // hasNext tidak diubah, request tidak
    // ditambah. Penuh+hasNext, pendek
    // terakhir, dan pendek+hasNext total
    // absen (pin abstrak lama) utuh.
    // Siklus111: bentuk yang sama selagi
    // total ABSEN tapi lastPage > page
    // membuktikan halaman berikut ada
    // (probe AniList nyata segar 23 Des
    // luna: page1 50 penuh hasNext=true
    // last=100 total=5000 capped adult=6,
    // page2 30 hasNext=false last=2
    // total=80, page3 0 hasNext=false
    // last=3 total=100) — persempitan
    // sisa siklus110. Dipersempit
    // perPage==50 hadir (query selalu
    // meminta perPage, probe perPage=50)
    // agar pin abstrak lama siklus89
    // pendek+hasNext+lastPage>page
    // total+perPage absen dan pin
    // total+lastPage absen tetap sah.
    final shortPageContradiction = hasNext &&
        schedules is List &&
        schedules.length < 50 &&
        ((totalRaw is int && totalRaw > page * 50) ||
            (totalRaw == null &&
                perPageRaw == 50 &&
                lastPageRaw is int &&
                lastPageRaw > page));
    // Siklus95: urutan airingAt mentah x sort:TIME.
    // Probe AniList nyata 23 Des dari luna: page1
    // 50 sorted menaik last=100 total=5000 capped,
    // page2 38 sorted menaik last=2 total=88,
    // page3 0 last=3, kosong last=1 total=0.
    // AiringAt int menurun dalam halaman adalah
    // respons bergeser yang melanggar sort:TIME.
    // Partial fail-closed, entri utuh, hasNext
    // tidak diubah, request tidak ditambah.
    // Tie sama persis dan airingAt bukan int
    // (dibuang parse per-entri) tidak dinilai.
    var sortOrderContradiction = false;
    int? firstAiringAt;
    int? lastAiringAt;
    if (schedules is List) {
      int? prevAiringAt;
      for (final raw in schedules) {
        final at = (raw is Map) ? raw['airingAt'] : null;
        if (at is! int) continue;
        firstAiringAt ??= at;
        lastAiringAt = at;
        if (prevAiringAt != null && at < prevAiringAt) {
          sortOrderContradiction = true;
        }
        prevAiringAt = at;
      }
    }
    // Siklus97: halaman mentah kosong yang mengaku
    // hasNextPage=true (probe AniList nyata 23 Des
    // dari luna: page3 0 hasNext=false last=3
    // total=100, jendela kosong 0 hasNext=false
    // last=1 total=0, page1 50 hasNext=true,
    // page2 38 hasNext=false) adalah entri halaman
    // itu hilang senyap. Partial fail-closed, entri
    // utuh, hasNext tidak diubah, request tidak
    // ditambah. Halaman pendek+hasNext tetap tidak
    // ditandai (pin abstrak lama), dinyatakan jujur.
    final emptyPageContradiction =
        schedules is List && schedules.isEmpty && hasNextRaw == true;
    // Siklus106: entri mentah non-adult yang
    // rusak (media/judul/airingAt tak sah)
    // dibuang parse per-entri senyap —
    // jadwal tidak lengkap tanpa banner
    // (probe AniList nyata segar 23 Des
    // luna: page1 50 adult=6
    // malformedNonAdult=0, page2 31
    // adult=0 malformed=0, page3 0).
    // Adult dibuang SFW sengaja tidak
    // dihitung. Partial fail-closed, entri
    // sah utuh, hasNext tidak diubah,
    // request tidak ditambah.
    var adultCount = 0;
    if (schedules is List) {
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == true) adultCount++;
      }
    }
    final malformedDropContradiction = schedules is List &&
        schedules.length - adultCount > parsed.length;
    // Siklus112: episode bukan int positif
    // non-adult (string/0/negatif/absen)
    // degrade episode 0 senyap tanpa
    // partial — query selalu meminta
    // episode (probe AniList nyata segar
    // 23 Des luna int>=1 80/80). Entri
    // tetap utuh episode 0 (pin77
    // degrade per-entry tidak dilemahkan),
    // partial fail-closed saja, hasNext
    // tidak diubah, request tidak
    // ditambah. Adult episode rusak
    // tetap dibuang SFW tanpa partial.
    var episodeContradiction = false;
    if (schedules is List) {
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final ep = (raw as Map)['episode'];
          if (ep is! int || ep <= 0) episodeContradiction = true;
        }
      }
    }
    // Siklus113: idMal hadir non-null bukan
    // int positif non-adult (string/0/
    // negatif) degrade malId null senyap
    // tanpa partial — query selalu meminta
    // idMal (probe AniList nyata segar
    // 23 Des luna int75 null5 bad0, null
    // sah AniList). Entri tetap utuh malId
    // null (pin77 degrade per-entry tidak
    // dilemahkan), partial fail-closed
    // saja, hasNext tidak diubah, request
    // tidak ditambah. Adult idMal rusak
    // tetap dibuang SFW tanpa partial.
    var idMalContradiction = false;
    if (schedules is List) {
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final idMal = media['idMal'];
          if (idMal != null && (idMal is! int || idMal <= 0)) {
            idMalContradiction = true;
          }
        }
      }
    }
    // Siklus114: coverImage hadir bukan Map
    // atau coverImage.large hadir non-null
    // bukan string non-kosong non-adult
    // degrade coverUrl null senyap tanpa
    // partial — query selalu meminta
    // coverImage { large } (probe AniList
    // nyata segar 23 Des luna cover.large
    // str83 null0 bad0). Entri tetap utuh
    // coverUrl null (pin77 degrade
    // per-entry tidak dilemahkan), partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Cover large null/absen pin abstrak
    // lama tanpa partial, adult cover
    // rusak tetap dibuang SFW tanpa
    // partial.
    var coverContradiction = false;
    if (schedules is List) {
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final cover = media['coverImage'];
          if (cover != null && cover is! Map) {
            coverContradiction = true;
          } else if (cover is Map) {
            final large = cover['large'];
            if (large != null &&
                (large is! String || large.trim().isEmpty)) {
              coverContradiction = true;
            }
          }
        }
      }
    }
    // Siklus115: bannerImage/description/
    // format hadir non-null bukan string
    // non-kosong non-adult degrade
    // bannerUrl/synopsis null dan format
    // kosong senyap tanpa partial — query
    // selalu meminta ketiganya (probe
    // AniList nyata segar 23 Des luna
    // banner str33/null50 desc str82/null1
    // format str83 bad0). Entri tetap utuh
    // degrade (pin77 per-entry tidak
    // dilemahkan), partial fail-closed
    // saja, hasNext tidak diubah, request
    // tidak ditambah. Null/absen pin
    // abstrak lama tanpa partial, adult
    // rusak tetap dibuang SFW tanpa
    // partial.
    var optionalFieldContradiction = false;
    if (schedules is List) {
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          for (final field in const [
            'bannerImage',
            'description',
            'format',
          ]) {
            final value = media[field];
            if (value != null &&
                (value is! String || value.trim().isEmpty)) {
              optionalFieldContradiction = true;
            }
          }
        }
      }
    }
    // Siklus116: title hadir bukan Map
    // atau romaji/english hadir non-null
    // bukan string non-kosong non-adult
    // degrade judul/altTitle senyap tanpa
    // partial bila judul lain sah
    // menyelamatkan entri — query selalu
    // meminta title { romaji english }
    // (probe AniList nyata segar 23 Des
    // luna titleMap80 romaji str80 english
    // str55/null25 bad0). Entri tetap utuh
    // degrade (pin77 per-entry tidak
    // dilemahkan), partial fail-closed
    // saja, hasNext tidak diubah, request
    // tidak ditambah. English/romaji
    // null/absen sah probe/pin abstrak lama
    // tanpa partial, adult rusak tetap
    // dibuang SFW tanpa partial.
    var titleContradiction = false;
    if (schedules is List) {
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final title = media['title'];
          if (title != null && title is! Map) {
            titleContradiction = true;
          } else if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value != null &&
                  (value is! String || value.trim().isEmpty)) {
                titleContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus117: coverImage.large /
    // bannerImage hadir string non-kosong
    // non-adult tapi bukan URL absolut
    // http/https berhost tanpa whitespace
    // lolos sebagai coverUrl/bannerUrl
    // rusak senyap tanpa partial — query
    // selalu meminta keduanya (probe
    // AniList nyata segar 23 Des luna
    // cover https80 host s4.anilist.co
    // bad0, banner https32/null48 bad0).
    // Entri tetap utuh (pin77 degrade
    // per-entry tidak dilemahkan), partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Null/absen sah probe dan http pin
    // lama tanpa partial, adult rusak
    // tetap dibuang SFW tanpa partial.
    bool imageUrlBroken(Object? value) {
      if (value is! String || value.trim().isEmpty) {
        return false;
      }
      if (value.trim() != value ||
          RegExp(r'\s').hasMatch(value)) {
        return true;
      }
      final uri = Uri.tryParse(value);
      return uri == null ||
          (uri.scheme != 'http' && uri.scheme != 'https') ||
          uri.host.isEmpty;
    }

    var imageUrlContradiction = false;
    if (schedules is List) {
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final cover = media['coverImage'];
          if ((cover is Map && imageUrlBroken(cover['large'])) ||
              imageUrlBroken(media['bannerImage'])) {
            imageUrlContradiction = true;
          }
        }
      }
    }
    // Siklus128: coverImage.large/
    // bannerImage hadir string non-kosong
    // non-adult URL http/https berhost
    // tapi ber-userinfo, port eksplisit
    // bukan default skema, host IP literal
    // v4/v6, atau localhost lolos sebagai
    // coverUrl/bannerUrl rusak senyap
    // tanpa partial — imageUrlBroken
    // siklus117 hanya skema/host/
    // whitespace, query selalu meminta
    // keduanya (probe AniList nyata segar
    // 23 Des luna cover80 banner32 host
    // s4.anilist.co userinfo/port/ip0).
    // Entri tetap utuh URL apa adanya,
    // partial fail-closed saja, hasNext
    // tidak diubah, request tidak
    // ditambah. https://x + http://x +
    // port default + null/absen pin lama
    // tanpa partial baru, adult rusak
    // tetap dibuang SFW tanpa partial.
    bool imageUrlAuthorityBroken(Object? value) {
      if (value is! String || value.trim().isEmpty) {
        return false;
      }
      final uri = Uri.tryParse(value);
      if (uri == null ||
          (uri.scheme != 'http' && uri.scheme != 'https') ||
          uri.host.isEmpty) {
        return false;
      }
      final defaultPort = uri.scheme == 'https' ? 443 : 80;
      final host = uri.host.toLowerCase();
      return uri.userInfo.isNotEmpty ||
          (uri.hasPort && uri.port != defaultPort) ||
          host == 'localhost' ||
          host.endsWith('.localhost') ||
          host.contains(':') ||
          RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host);
    }

    var imageUrlAuthorityContradiction = false;
    if (schedules is List) {
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final cover = media['coverImage'];
          if ((cover is Map &&
                  imageUrlAuthorityBroken(cover['large'])) ||
              imageUrlAuthorityBroken(media['bannerImage'])) {
            imageUrlAuthorityContradiction = true;
          }
        }
      }
    }
    // Siklus118: format hadir string
    // non-kosong non-adult tapi bukan
    // anggota enum MediaFormat AniList
    // lolos sebagai format rusak senyap
    // tanpa partial — query selalu
    // meminta format (probe AniList nyata
    // segar 23 Des luna format TV43/
    // ONA21/TV_SHORT10/OVA6 dari 80, asing
    // 0). Entri tetap utuh format apa
    // adanya (pin77 degrade per-entry
    // tidak dilemahkan), partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Null/absen/kosong/bukan-string pin
    // siklus115 tanpa partial baru, adult
    // format asing tetap dibuang SFW
    // tanpa partial. Enum baru AniList di
    // masa depan = partial jujur, entri
    // tidak dibuang.
    var formatContradiction = false;
    if (schedules is List) {
      const knownFormats = {
        'TV',
        'TV_SHORT',
        'MOVIE',
        'SPECIAL',
        'OVA',
        'ONA',
        'MUSIC',
        'MANGA',
        'NOVEL',
        'ONE_SHOT',
      };
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final format = media['format'];
          if (format is String &&
              format.trim().isNotEmpty &&
              !knownFormats.contains(format)) {
            formatContradiction = true;
          }
        }
      }
    }
    // Siklus119: description hadir string
    // non-kosong non-adult tapi sesudah
    // strip tag HTML _cleanDescription
    // null (<br><br>/<i></i>/<b> </b>)
    // degrade synopsis null senyap tanpa
    // partial — query selalu meminta
    // description(asHtml: false) (probe
    // AniList nyata segar 23 Des luna
    // descClean79/descNull1/descTagOnly0
    // dari 80). Entri tetap utuh synopsis
    // null (pin77 degrade per-entry tidak
    // dilemahkan), partial fail-closed
    // saja, hasNext tidak diubah, request
    // tidak ditambah. Null/absen/kosong/
    // bukan-string pin siklus115 tanpa
    // partial baru, description berteks
    // sesudah tag utuh, adult tag-saja
    // tetap dibuang SFW tanpa partial.
    var descriptionTagOnlyContradiction = false;
    if (schedules is List) {
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              _cleanDescription(description) == null) {
            descriptionTagOnlyContradiction = true;
          }
        }
      }
    }
    // Siklus120: description hadir string
    // non-kosong non-adult tapi sesudah
    // strip tag HTML _cleanDescription
    // hanya tanda-baca/simbol tanpa huruf/
    // angka (.../---/***) degrade synopsis
    // tanda-baca senyap tanpa partial —
    // query selalu meminta
    // description(asHtml: false) (probe
    // AniList nyata segar 23 Des luna
    // descClean79/descNull1/descPunctOnly0
    // dari 80). Entri tetap utuh synopsis
    // apa adanya (pin77 degrade per-entry
    // tidak dilemahkan), partial fail-closed
    // saja, hasNext tidak diubah, request
    // tidak ditambah. Null/absen/kosong/
    // bukan-string pin siklus115 dan
    // tag-saja siklus119 tanpa partial
    // baru, description berhuruf/angka
    // sesudah tag utuh, adult tanda-baca-
    // saja tetap dibuang SFW tanpa partial.
    var descriptionPunctuationOnlyContradiction = false;
    if (schedules is List) {
      final letterOrDigit =
          RegExp(r'[\p{L}\p{N}]', unicode: true);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty) {
            final cleaned = _cleanDescription(description);
            if (cleaned != null &&
                !letterOrDigit.hasMatch(cleaned)) {
              descriptionPunctuationOnlyContradiction = true;
            }
          }
        }
      }
    }
    // Siklus121: title.romaji/english
    // hadir string non-kosong non-adult
    // tapi hanya tanda-baca/simbol tanpa
    // huruf/angka (.../---) degrade
    // judul/altTitle tanda-baca senyap
    // tanpa partial — query selalu meminta
    // title { romaji english } (probe
    // AniList nyata segar 23 Des luna
    // romajiAlnum80 englishAlnum55/
    // null25 punctOnly0 dari 80). Entri
    // tetap utuh judul apa adanya,
    // partial fail-closed saja,
    // hasNext tidak diubah, request tidak
    // ditambah. Null/absen/kosong/bukan-
    // string pin siklus116 tanpa partial
    // baru, title berhuruf/angka utuh,
    // adult tanda-baca-saja tetap dibuang
    // SFW tanpa partial.
    var titlePunctuationOnlyContradiction = false;
    if (schedules is List) {
      final letterOrDigit =
          RegExp(r'[\p{L}\p{N}]', unicode: true);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  !letterOrDigit.hasMatch(value)) {
                titlePunctuationOnlyContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus122: title.romaji/english
    // hadir string non-kosong non-adult
    // tapi ber-whitespace tepi degrade
    // judul/altTitle berpadding senyap
    // tanpa partial — query selalu meminta
    // title { romaji english } (probe
    // AniList nyata segar 23 Des luna
    // romaji str80/padded0 english
    // str55/null25/padded0 dari 80).
    // Entri tetap utuh judul apa adanya,
    // partial fail-closed saja, hasNext
    // tidak diubah, request tidak
    // ditambah. Null/absen/kosong/bukan-
    // string pin siklus116 tanpa partial
    // baru, title tanpa padding utuh,
    // adult berpadding tetap dibuang SFW
    // tanpa partial.
    var titleWhitespaceEdgeContradiction = false;
    if (schedules is List) {
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  value != value.trim()) {
                titleWhitespaceEdgeContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus123: title.romaji/english
    // hadir string non-kosong non-adult
    // tapi memuat karakter kontrol C0/DEL
    // atau zero-width/bidi format degrade
    // judul/altTitle rusak senyap tanpa
    // partial — query selalu meminta
    // title { romaji english } (probe
    // AniList nyata segar 23 Des luna
    // romaji str80 english str55/null25
    // ctrl0/zwbidi0 dari 80). Entri tetap
    // utuh judul apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Null/absen/kosong/bukan-string pin
    // siklus116 dan whitespace-tepi
    // siklus122 tanpa partial baru, title
    // unicode/punct normal utuh, adult
    // ber-kontrol tetap dibuang SFW tanpa
    // partial.
    var titleControlFormatContradiction = false;
    if (schedules is List) {
      bool hasControlFormat(String value) =>
          value.codeUnits.any((unit) =>
              unit < 0x20 ||
              unit == 0x7f ||
              unit == 0x200b ||
              unit == 0x200c ||
              unit == 0x200d ||
              unit == 0xfeff ||
              (unit >= 0x202a && unit <= 0x202e) ||
              (unit >= 0x2066 && unit <= 0x2069));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasControlFormat(value)) {
                titleControlFormatContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus124: description hadir string
    // non-kosong non-adult tapi memuat
    // karakter kontrol C0 selain
    // tab/newline/CR atau DEL atau
    // zero-width/bidi format degrade
    // synopsis rusak senyap tanpa
    // partial — query selalu meminta
    // description(asHtml: false) (probe
    // AniList nyata segar 23 Des luna
    // descStr79/descNull1
    // descCtrlExclTabNlCr0/descZwBidi0/
    // descNl58 dari 80). Entri tetap utuh
    // synopsis apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Null/absen/kosong/bukan-string pin
    // siklus115 dan tag-saja siklus119/
    // tanda-baca siklus120 tanpa partial
    // baru, description newline/tab/
    // unicode normal utuh, adult
    // ber-kontrol tetap dibuang SFW tanpa
    // partial.
    var descriptionControlFormatContradiction = false;
    if (schedules is List) {
      bool hasControlFormat(String value) =>
          value.codeUnits.any((unit) =>
              (unit < 0x20 &&
                  unit != 0x09 &&
                  unit != 0x0a &&
                  unit != 0x0d) ||
              unit == 0x7f ||
              unit == 0x200b ||
              unit == 0x200c ||
              unit == 0x200d ||
              unit == 0xfeff ||
              (unit >= 0x202a && unit <= 0x202e) ||
              (unit >= 0x2066 && unit <= 0x2069));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasControlFormat(description)) {
            descriptionControlFormatContradiction = true;
          }
        }
      }
    }
    // Siklus125: title romaji/english
    // hadir string non-kosong non-adult
    // tapi memuat tag HTML lengkap atau
    // entitas HTML tampil mentah rusak
    // senyap tanpa partial — query selalu
    // meminta title { romaji english }
    // plain (probe AniList nyata segar
    // 23 Des luna titleStr135
    // titleAngle0/titleEntity0 dari 80).
    // Entri tetap utuh judul apa adanya,
    // partial fail-closed saja, hasNext
    // tidak diubah, request tidak
    // ditambah. Judul unicode/tanda baca
    // biasa (termasuk <3 dan & telanjang)
    // + english null/absen pin lama tanpa
    // partial baru, adult ber-markup
    // tetap dibuang SFW tanpa partial.
    var titleMarkupEntityContradiction = false;
    if (schedules is List) {
      final markupEntity = RegExp(
          r'</?[a-zA-Z][a-zA-Z0-9]*(\s[^>]*)?/?>'
          r'|&(#\d+|#x[0-9a-fA-F]+|[a-zA-Z][a-zA-Z0-9]+);');
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  markupEntity.hasMatch(value)) {
                titleMarkupEntityContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus126: description hadir string
    // non-kosong non-adult tapi memuat
    // entitas HTML tampil mentah di
    // synopsis rusak senyap tanpa partial
    // — _cleanDescription strip tag tapi
    // tidak decode entitas, query selalu
    // meminta description(asHtml: false)
    // (probe AniList nyata segar 23 Des
    // luna descStr79/descNull1
    // descEntity0/descAmpBare0/descTag73
    // dari 80). Entri tetap utuh synopsis
    // apa adanya, partial fail-closed
    // saja, hasNext tidak diubah, request
    // tidak ditambah. Description tag
    // biasa + & telanjang + null/absen
    // pin lama tanpa partial baru, adult
    // ber-entitas tetap dibuang SFW tanpa
    // partial.
    var descriptionEntityContradiction = false;
    if (schedules is List) {
      final entity = RegExp(
          r'&(#\d+|#x[0-9a-fA-F]+|[a-zA-Z][a-zA-Z0-9]+);');
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              entity.hasMatch(description)) {
            descriptionEntityContradiction = true;
          }
        }
      }
    }
    // Siklus127: description hadir string
    // non-kosong non-adult tapi memuat
    // markdown (**bold**/[link](url)/
    // ~~strike~~/~!spoiler!~/`code`)
    // tampil mentah di synopsis rusak
    // senyap tanpa partial —
    // _cleanDescription strip tag HTML
    // saja tanpa render markdown, query
    // selalu meminta
    // description(asHtml: false) (probe
    // AniList nyata segar 23 Des luna
    // descStr79/descNull1 descTag73
    // markdown0 dari 80). Entri tetap
    // utuh synopsis apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Description tag biasa + bintang/
    // underscore telanjang + null/absen
    // pin lama tanpa partial baru, adult
    // ber-markdown tetap dibuang SFW
    // tanpa partial.
    var descriptionMarkdownContradiction = false;
    if (schedules is List) {
      final markdown = RegExp(
          r'\*\*[^*]+\*\*'
          r'|\[[^\]]+\]\([^)]+\)'
          r'|~~[^~]+~~'
          r'|~![^!]+!~'
          r'|`[^`]+`');
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              markdown.hasMatch(description)) {
            descriptionMarkdownContradiction = true;
          }
        }
      }
    }
    // Siklus129: title romaji/english
    // hadir string non-kosong non-adult
    // tapi memuat markdown
    // (**bold**/[link](url)/~~strike~~/
    // ~!spoiler!~/`code`) tampil mentah
    // judul/altTitle rusak senyap tanpa
    // partial — sekelas description
    // markdown siklus127, title markup/
    // entitas siklus125 belum markdown,
    // query selalu meminta title plain
    // (probe AniList nyata segar 23 Des
    // luna titleStr135 titleMarkdown0
    // dari 80). Entri tetap utuh judul
    // apa adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah. Title
    // bintang/underscore telanjang +
    // english null/absen pin lama tanpa
    // partial baru, adult ber-markdown
    // tetap dibuang SFW tanpa partial.
    var titleMarkdownContradiction = false;
    if (schedules is List) {
      final markdown = RegExp(
          r'\*\*[^*]+\*\*'
          r'|\[[^\]]+\]\([^)]+\)'
          r'|~~[^~]+~~'
          r'|~![^!]+!~'
          r'|`[^`]+`');
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  markdown.hasMatch(value)) {
                titleMarkdownContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus130: title romaji/english
    // hadir string non-kosong non-adult
    // tapi memuat U+FFFD replacement-char
    // (mojibake/decode rusak) tampil
    // mentah judul/altTitle rusak senyap
    // tanpa partial — sekelas title
    // control/format siklus123 yang
    // tidak mencakup FFFD, title
    // markdown siklus129, query selalu
    // meminta title plain (probe AniList
    // nyata segar 23 Des luna titleStr135
    // titleFFFD0 dari 80). Entri tetap
    // utuh judul apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Title unicode/tanda-baca normal +
    // english null/absen pin lama tanpa
    // partial baru, adult ber-FFFD tetap
    // dibuang SFW tanpa partial,
    // description FFFD sisa berikutnya
    // dinyatakan.
    var titleFffdContradiction = false;
    if (schedules is List) {
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  value.contains('\uFFFD')) {
                titleFffdContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus131: description hadir
    // string non-kosong non-adult tapi
    // memuat U+FFFD replacement-char
    // (mojibake/decode rusak) tampil
    // mentah synopsis rusak senyap
    // tanpa partial — sekelas title
    // FFFD siklus130, description
    // control/format siklus124, entity
    // siklus126, markdown siklus127
    // yang tidak mencakup FFFD,
    // _cleanDescription tidak membuang
    // FFFD, query selalu meminta
    // description(asHtml: false)
    // (probe AniList nyata segar 23 Des
    // luna descStr79/null1 descFFFD0
    // dari 80). Entri tetap utuh
    // synopsis apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Description unicode/tag biasa +
    // null/absen pin lama tanpa
    // partial baru, adult ber-FFFD
    // tetap dibuang SFW tanpa partial.
    var descriptionFffdContradiction = false;
    if (schedules is List) {
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              description.contains('\uFFFD')) {
            descriptionFffdContradiction = true;
          }
        }
      }
    }
    // Siklus132: description hadir
    // string non-kosong non-adult tapi
    // memuat tag HTML tak tertutup
    // (<i/<br/<a href=... tanpa >
    // penutup sebelum tag berikutnya
    // atau akhir) lolos
    // _cleanDescription (regex
    // <[^>]+> tidak menstrip) tampil
    // mentah synopsis rusak senyap
    // tanpa partial — description
    // tag-lengkap/tag-saja siklus119,
    // entity siklus126, markdown
    // siklus127, FFFD siklus131 tidak
    // mencakup tag tak tertutup, query
    // selalu meminta
    // description(asHtml: false)
    // (probe AniList nyata segar 23 Des
    // luna descStr79/null1 descTag73
    // descUnclosed0 dari 80). Entri
    // tetap utuh synopsis apa adanya,
    // partial fail-closed saja, hasNext
    // tidak diubah, request tidak
    // ditambah. Description tag
    // lengkap + <3 + a < b + null/absen
    // pin lama tanpa partial baru,
    // adult bertag tak tertutup tetap
    // dibuang SFW tanpa partial.
    var descriptionUnclosedTagContradiction = false;
    if (schedules is List) {
      final unclosedTag = RegExp(
          r'</?[a-zA-Z][a-zA-Z0-9]*(\s[^<>]*)?(?=<|$)');
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              unclosedTag.hasMatch(description)) {
            descriptionUnclosedTagContradiction = true;
          }
        }
      }
    }
    // Siklus133: title romaji/english
    // hadir string non-kosong non-adult
    // tapi memuat tag HTML tak tertutup
    // (<i/<br/<a href=... tanpa >
    // penutup sebelum tag berikutnya
    // atau akhir) tampil mentah judul/
    // altTitle rusak senyap tanpa
    // partial — title markup lengkap
    // siklus125 dan description tak
    // tertutup siklus132 tidak
    // mencakup title tak tertutup,
    // query selalu meminta title
    // { romaji english } plain
    // (probe AniList nyata segar
    // 23 Des luna titleStr135
    // titleUnclosed0 titleAngle0
    // dari 80). Entri tetap utuh
    // judul apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Title unicode/tanda-baca + <3 +
    // a < b + english null/absen pin
    // lama tanpa partial baru, adult
    // bertitle tak tertutup tetap
    // dibuang SFW tanpa partial.
    var titleUnclosedTagContradiction = false;
    if (schedules is List) {
      final unclosedTag = RegExp(
          r'</?[a-zA-Z][a-zA-Z0-9]*(\s[^<>]*)?(?=<|$)');
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  unclosedTag.hasMatch(value)) {
                titleUnclosedTagContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus134: title romaji/english
    // atau description hadir string
    // non-kosong non-adult tapi memuat
    // surrogate tak berpasangan (high
    // D800-DBFF tanpa low DC00-DFFF
    // sesudahnya atau low telanjang)
    // tampil mentah judul/altTitle/
    // synopsis rusak senyap tanpa
    // partial — control/format
    // siklus123/124 dan FFFD
    // siklus130/131 tidak mencakup
    // surrogate, query selalu meminta
    // title { romaji english } +
    // description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna titleStr135
    // titleUnpaired0 descStr79
    // descUnpaired0 dari 80). Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Pasangan surrogate sah emoji/
    // unicode + english null/absen pin
    // lama tanpa partial baru, adult
    // ber-surrogate tetap dibuang SFW
    // tanpa partial.
    var unpairedSurrogateContradiction = false;
    if (schedules is List) {
      bool hasUnpairedSurrogate(String value) {
        final units = value.codeUnits;
        for (var i = 0; i < units.length; i++) {
          final unit = units[i];
          if (unit >= 0xd800 && unit <= 0xdbff) {
            if (i + 1 >= units.length ||
                units[i + 1] < 0xdc00 ||
                units[i + 1] > 0xdfff) {
              return true;
            }
            i++;
          } else if (unit >= 0xdc00 && unit <= 0xdfff) {
            return true;
          }
        }
        return false;
      }

      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnpairedSurrogate(description)) {
            unpairedSurrogateContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnpairedSurrogate(value)) {
                unpairedSurrogateContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus135: title romaji/english
    // atau description hadir string
    // non-kosong non-adult tapi memuat
    // noncharacter Unicode (FDD0-FDEF
    // atau code point berakhir
    // FFFE/FFFF tiap plane) tampil
    // mentah judul/altTitle/synopsis
    // rusak senyap tanpa partial —
    // control/format siklus123/124,
    // FFFD siklus130/131 dan surrogate
    // siklus134 tidak mencakup
    // noncharacter, query selalu
    // meminta title { romaji english }
    // + description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna titleStr135
    // titleNonchar0 descStr79
    // descNonchar0 dari 80). Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Emoji/unicode sah + private-use
    // + english null/absen pin lama
    // tanpa partial baru, adult
    // ber-noncharacter tetap dibuang
    // SFW tanpa partial.
    var noncharacterContradiction = false;
    if (schedules is List) {
      bool hasNoncharacter(String value) => value.runes.any(
          (rune) =>
              (rune >= 0xfdd0 && rune <= 0xfdef) ||
              (rune & 0xfffe) == 0xfffe);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasNoncharacter(description)) {
            noncharacterContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasNoncharacter(value)) {
                noncharacterContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus136: title romaji/english
    // atau description hadir string
    // non-kosong non-adult tapi memuat
    // kontrol C1 Unicode
    // U+0080-U+009F tampil mentah
    // judul/altTitle/synopsis rusak
    // senyap tanpa partial —
    // control/format siklus123/124
    // hanya C0/DEL/zero-width/bidi,
    // FFFD siklus130/131, surrogate
    // siklus134 dan noncharacter
    // siklus135 tidak mencakup C1,
    // query selalu meminta title
    // { romaji english } +
    // description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna titleStr135
    // titleC1=0 descStr79 descC1=0
    // dari 80). Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // NBSP/unicode/emoji sah +
    // english null/absen pin lama
    // tanpa partial baru, adult
    // ber-C1 tetap dibuang SFW tanpa
    // partial.
    var c1ControlContradiction = false;
    if (schedules is List) {
      bool hasC1Control(String value) => value.codeUnits
          .any((unit) => unit >= 0x80 && unit <= 0x9f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasC1Control(description)) {
            c1ControlContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasC1Control(value)) {
                c1ControlContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus137: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // format tak-terlihat
    // U+2060-U+2064 (word joiner/
    // invisible operator) atau
    // U+206A-U+206F (deprecated
    // format) tampil mentah judul/
    // altTitle/synopsis rusak senyap
    // tanpa partial — control/format
    // siklus123/124 hanya C0/DEL/
    // 200B-200D/FEFF/202A-202E/
    // 2066-2069 dan C1 siklus136
    // tidak mencakup kelas ini,
    // private-use ter-pin sah
    // siklus135, query selalu meminta
    // title { romaji english } +
    // description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna titleStr135
    // titleInvis=0 descStr79
    // descInvis=0 dari 80). Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // NBSP/unicode/emoji/private-use
    // sah + english null/absen pin
    // lama tanpa partial baru, adult
    // ber-format-tak-terlihat tetap
    // dibuang SFW tanpa partial.
    var invisibleFormatContradiction = false;
    if (schedules is List) {
      bool hasInvisibleFormat(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0x2060 && unit <= 0x2064) ||
              (unit >= 0x206a && unit <= 0x206f));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasInvisibleFormat(description)) {
            invisibleFormatContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasInvisibleFormat(value)) {
                invisibleFormatContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus138: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // pemisah baris/paragraf
    // U+2028/U+2029 tampil mentah
    // judul/altTitle/synopsis rusak
    // senyap tanpa partial — kelas
    // belum tercakup siklus77-137,
    // private-use ter-pin sah
    // siklus135, query selalu meminta
    // title { romaji english } +
    // description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna titleStr135
    // titleSep=0 descStr79
    // descSep=0 dari 80). Entri tetap
    // utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // NBSP/unicode/emoji/private-use
    // sah + english null/absen pin
    // lama tanpa partial baru, adult
    // ber-pemisah tetap dibuang SFW
    // tanpa partial.
    var separatorContradiction = false;
    if (schedules is List) {
      bool hasSeparator(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x2028 || unit == 0x2029);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasSeparator(description)) {
            separatorContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasSeparator(value)) {
                separatorContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus139: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // tanda bidi tak-terlihat
    // U+061C/U+200E/U+200F tampil
    // mentah judul/altTitle/synopsis
    // rusak senyap tanpa partial —
    // kelas belum tercakup
    // siklus77-138 (control/format
    // 200B-200D/FEFF/202A-202E/
    // 2066-2069, format tak-terlihat
    // 2060-2064/206A-206F, pemisah
    // 2028/2029 siklus138),
    // private-use ter-pin sah
    // siklus135, query selalu meminta
    // title { romaji english } +
    // description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna titleStr135
    // kelas=0 descStr79 kelas=0 dari
    // 80). Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // NBSP/unicode/emoji/private-use/
    // soft-hyphen sah + english
    // null/absen pin lama tanpa
    // partial baru, adult bertanda-
    // bidi tetap dibuang SFW tanpa
    // partial.
    var bidiMarkContradiction = false;
    if (schedules is List) {
      bool hasBidiMark(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x061c ||
              unit == 0x200e ||
              unit == 0x200f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasBidiMark(description)) {
            bidiMarkContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasBidiMark(value)) {
                bidiMarkContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus140: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // interlinear annotation / object
    // replacement U+FFF9-U+FFFC tampil
    // mentah judul/altTitle/synopsis
    // rusak senyap tanpa partial —
    // kelas belum tercakup
    // siklus77-139, soft-hyphen
    // U+00AD ter-pin sah siklus139,
    // private-use ter-pin sah
    // siklus135, query selalu meminta
    // title { romaji english } +
    // description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna titleStr135
    // kelas=0 descStr79 kelas=0 dari
    // 80). Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // NBSP/unicode/emoji/private-use/
    // soft-hyphen sah + english
    // null/absen pin lama tanpa
    // partial baru, adult ber-FFF9-
    // FFFC tetap dibuang SFW tanpa
    // partial.
    var annotationObjectContradiction = false;
    if (schedules is List) {
      bool hasAnnotationObject(String value) =>
          value.codeUnits.any((unit) =>
              // Siklus149: unassigned
              // U+FFF0-U+FFF8 sekelas
              // FFF9-FFFC siklus140.
              unit >= 0xfff0 && unit <= 0xfffc);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasAnnotationObject(description)) {
            annotationObjectContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasAnnotationObject(value)) {
                annotationObjectContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus141: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // Mongolian vowel separator
    // U+180E format tak-terlihat
    // tampil mentah judul/altTitle/
    // synopsis rusak senyap tanpa
    // partial — kelas belum tercakup
    // siklus77-140, tag
    // U+E0001/U+E0020-E007F kandidat
    // berikutnya, query selalu
    // meminta title { romaji english }
    // + description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna titleStr86+49
    // kelasE0000/tag=0 descStr
    // 49+30 kelas=0). Entri tetap
    // utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // NBSP/unicode/emoji/private-use/
    // soft-hyphen sah + english
    // null/absen pin lama tanpa
    // partial baru, adult ber-180E
    // tetap dibuang SFW tanpa
    // partial.
    var mongolianSeparatorContradiction = false;
    if (schedules is List) {
      bool hasMongolianSeparator(String value) =>
          value.codeUnits.any((unit) => unit == 0x180e);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasMongolianSeparator(description)) {
            mongolianSeparatorContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasMongolianSeparator(value)) {
                mongolianSeparatorContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus142+143+144: title
    // romaji/english atau description
    // hadir string non-kosong
    // non-adult memuat karakter tag
    // U+E0001 atau U+E0020-U+E007F
    // (142) atau U+E0000 reserved
    // Tags block (143) atau sisa
    // reserved Tags U+E0002-E001F/
    // U+E0080-E00FF (144) format
    // tak-terlihat tampil
    // mentah judul/altTitle/synopsis
    // rusak senyap tanpa partial —
    // kelas belum tercakup
    // siklus77-141/142/143,
    // query selalu meminta
    // title { romaji english } +
    // description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna titleStr86+49
    // kelasE0000/tag=0 descStr
    // 49+30 kelas=0). Entri tetap
    // utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // NBSP/unicode/emoji/private-use/
    // soft-hyphen sah + english
    // null/absen pin lama tanpa
    // partial baru, adult ber-tag
    // tetap dibuang SFW tanpa
    // partial.
    var tagCharacterContradiction = false;
    if (schedules is List) {
      bool hasTagCharacter(String value) => value.runes
          .any((rune) =>
              rune == 0xe0000 ||
              rune == 0xe0001 ||
              (rune >= 0xe0002 && rune <= 0xe001f) ||
              (rune >= 0xe0020 && rune <= 0xe007f) ||
              (rune >= 0xe0080 && rune <= 0xe00ff));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasTagCharacter(description)) {
            tagCharacterContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasTagCharacter(value)) {
                tagCharacterContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus145: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // karakter filler/joiner
    // tak-terlihat U+034F/U+115F/
    // U+1160/U+17B4/U+17B5/U+FFA0
    // tampil mentah judul/altTitle/
    // synopsis rusak senyap tanpa
    // partial — kelas belum tercakup
    // siklus77-144, query selalu
    // meminta title { romaji english }
    // + description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna titleStr86+49
    // kelasFiller=0 descStr49+30
    // kelas=0). Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah. NBSP/
    // unicode/emoji/private-use/
    // soft-hyphen sah + english
    // null/absen pin lama tanpa
    // partial baru, adult ber-filler
    // tetap dibuang SFW tanpa
    // partial.
    var fillerCharacterContradiction = false;
    if (schedules is List) {
      bool hasFillerCharacter(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x034f ||
              unit == 0x115f ||
              unit == 0x1160 ||
              unit == 0x17b4 ||
              unit == 0x17b5 ||
              unit == 0xffa0 ||
              // Siklus147: blank filler
              // U+3164/U+2800.
              unit == 0x3164 ||
              unit == 0x2800) ||
          // Siklus148: astral format
          // control tak-terlihat
          // U+1BCA0-U+1BCA3 shorthand +
          // U+1D173-U+1D17A musical —
          // codeUnits BMP tak menjangkau,
          // runes wajib; emoji/private-use
          // astral sah tetap lolos.
          value.runes.any((rune) =>
              (rune >= 0x1bca0 && rune <= 0x1bca3) ||
              (rune >= 0x1d173 && rune <= 0x1d17a));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasFillerCharacter(description)) {
            fillerCharacterContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasFillerCharacter(value)) {
                fillerCharacterContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus146: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // Mongolian free variation
    // selector tak-terlihat
    // U+180B/U+180C/U+180D/U+180F
    // tampil mentah judul/altTitle/
    // synopsis rusak senyap tanpa
    // partial — kelas belum tercakup
    // siklus77-145 (180E separator
    // siklus141 terpisah), query selalu
    // meminta title { romaji english }
    // + description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna titleStr86+51
    // kelasFVS=0 descStr49+31
    // kelas=0). Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // NBSP/unicode/emoji/private-use/
    // soft-hyphen sah + english
    // null/absen pin lama tanpa
    // partial baru, adult ber-FVS
    // tetap dibuang SFW tanpa
    // partial.
    var mongolianFvsContradiction = false;
    if (schedules is List) {
      bool hasMongolianFvs(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x180b ||
              unit == 0x180c ||
              unit == 0x180d ||
              unit == 0x180f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasMongolianFvs(description)) {
            mongolianFvsContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasMongolianFvs(value)) {
                mongolianFvsContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus150: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned U+2065 tampil mentah
    // judul/altTitle/synopsis rusak
    // senyap tanpa partial — celah
    // antara invisible format
    // 2060-2064 siklus137 dan bidi
    // isolate 2066-2069 siklus123,
    // grep 2065 nol sebelum kode,
    // query selalu meminta title
    // { romaji english } +
    // description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna page1 50 kelas=0
    // page2 31 kelas=0 page3 0).
    // Entri tetap utuh apa adanya,
    // partial fail-closed saja,
    // hasNext tidak diubah, request
    // tidak ditambah. NBSP/unicode/
    // emoji/private-use/soft-hyphen
    // sah + english null/absen pin
    // lama tanpa partial baru, adult
    // ber-2065 tetap dibuang SFW
    // tanpa partial.
    var unassigned2065Contradiction = false;
    if (schedules is List) {
      bool hasUnassigned2065(String value) =>
          value.codeUnits.any((unit) => unit == 0x2065);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassigned2065(description)) {
            unassigned2065Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassigned2065(value)) {
                unassigned2065Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus151: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // Arabic/Syriac format Cf
    // U+0600-U+0605/U+06DD/U+070F/
    // U+0890-U+0891/U+08E2 tampil
    // mentah judul/altTitle/synopsis
    // rusak senyap tanpa partial —
    // grep 0600/0605/06dd/070f/0890/
    // 0891/08e2 nol sebelum kode,
    // query selalu meminta title
    // { romaji english } +
    // description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna page1 50 kelas=0
    // page2 31 kelas=0 page3 0).
    // Entri tetap utuh apa adanya,
    // partial fail-closed saja,
    // hasNext tidak diubah, request
    // tidak ditambah. Huruf Arab
    // sah/NBSP/unicode/emoji/
    // private-use/soft-hyphen sah +
    // english null/absen pin lama
    // tanpa partial baru, adult
    // ber-Cf tetap dibuang SFW
    // tanpa partial.
    var arabicSyriacFormatContradiction = false;
    if (schedules is List) {
      bool hasArabicSyriacFormat(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0x0600 && unit <= 0x0605) ||
              unit == 0x06dd ||
              unit == 0x070f ||
              unit == 0x0890 ||
              unit == 0x0891 ||
              unit == 0x08e2);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasArabicSyriacFormat(description)) {
            arabicSyriacFormatContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasArabicSyriacFormat(value)) {
                arabicSyriacFormatContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus152: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // astral format Cf U+110BD/
    // U+110CD/U+13430-U+1343F tampil
    // mentah judul/altTitle/synopsis
    // rusak senyap tanpa partial —
    // grep 110bd/110cd/13430 nol
    // sebelum kode, query selalu
    // meminta title { romaji english }
    // + description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna page1 50 kelas=0
    // page2 31 kelas=0 page3 0).
    // Entri tetap utuh apa adanya,
    // partial fail-closed saja,
    // hasNext tidak diubah, request
    // tidak ditambah. Emoji/private-
    // use astral/huruf Brahmi +
    // hieroglif sah/NBSP/soft-hyphen
    // + english null/absen pin tanpa
    // partial baru, adult ber-Cf
    // tetap dibuang SFW tanpa partial.
    var astralCfFormatContradiction = false;
    if (schedules is List) {
      bool hasAstralCfFormat(String value) =>
          value.runes.any((rune) =>
              rune == 0x110bd ||
              rune == 0x110cd ||
              (rune >= 0x13430 && rune <= 0x1343f));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasAstralCfFormat(description)) {
            astralCfFormatContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasAstralCfFormat(value)) {
                astralCfFormatContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus153: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned CJK description/
    // stroke U+2FFC-U+2FFF + U+31EF
    // tampil mentah judul/altTitle/
    // synopsis glyph hilang rusak
    // senyap tanpa partial — grep
    // 2ffc/2fff/31ef nol sebelum
    // kode, query selalu meminta
    // title { romaji english } +
    // description(asHtml: false)
    // (probe AniList nyata segar
    // 23 Des luna page1 50 kelas=0
    // page2 31 kelas=0 page3 0).
    // Entri tetap utuh apa adanya,
    // partial fail-closed saja,
    // hasNext tidak diubah, request
    // tidak ditambah. U+2FF0/U+31C0
    // sah/emoji/private-use/NBSP/
    // soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedCjkContradiction = false;
    if (schedules is List) {
      bool hasUnassignedCjk(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0x2ffc && unit <= 0x2fff) ||
              unit == 0x31ef);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedCjk(description)) {
            unassignedCjkContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedCjk(value)) {
                unassignedCjkContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus154: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned CJK Radicals
    // Supplement U+2E9A + U+2EF4-U+2EFF
    // tampil mentah glyph hilang rusak
    // senyap tanpa partial — grep
    // 2e9a/2ef4/2eff nol sebelum kode,
    // Cn terverifikasi unicodedata
    // luna, probe AniList nyata segar
    // 23 Des luna p1 50 kelas=0 p2 31
    // kelas=0 p3 0. Entri tetap utuh
    // apa adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // U+2E99/U+2E9B/U+2EF3/U+2F00 sah/
    // emoji/private-use/NBSP/
    // soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedRadicalContradiction = false;
    if (schedules is List) {
      bool hasUnassignedRadical(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x2e9a ||
              (unit >= 0x2ef4 && unit <= 0x2eff));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedRadical(description)) {
            unassignedRadicalContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedRadical(value)) {
                unassignedRadicalContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus155: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Kangxi gap
    // U+2FD6-U+2FEF tampil mentah
    // glyph hilang rusak senyap
    // tanpa partial — grep 2fd6/2fef
    // nol sebelum kode, Cn
    // terverifikasi unicodedata luna,
    // probe AniList nyata segar
    // 23 Des luna p1 50 kelas=0 p2 31
    // kelas=0 p3 0. Entri tetap utuh
    // apa adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // U+2FD5/U+2FF0 sah/emoji/
    // private-use/NBSP/soft-hyphen +
    // english null/absen pin tanpa
    // partial baru, adult ber-kelas
    // tetap dibuang SFW tanpa
    // partial.
    var unassignedKangxiContradiction = false;
    if (schedules is List) {
      bool hasUnassignedKangxi(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x2fd6 && unit <= 0x2fef);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedKangxi(description)) {
            unassignedKangxiContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedKangxi(value)) {
                unassignedKangxiContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus156: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned CJK stroke extension
    // U+31E4-U+31EE tampil mentah
    // glyph hilang rusak senyap
    // tanpa partial — grep 31e4/31ee
    // nol sebelum kode, Cn
    // terverifikasi unicodedata luna,
    // probe AniList nyata segar
    // 23 Des luna p1 50 kelas=0 p2 31
    // kelas=0 p3 0. Entri tetap utuh
    // apa adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // U+31E3/U+31F0 sah/emoji/
    // private-use/NBSP/soft-hyphen +
    // english null/absen pin tanpa
    // partial baru, adult ber-kelas
    // tetap dibuang SFW tanpa
    // partial.
    var unassignedCjkStrokeContradiction = false;
    if (schedules is List) {
      bool hasUnassignedCjkStroke(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x31e4 && unit <= 0x31ee);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedCjkStroke(description)) {
            unassignedCjkStrokeContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedCjkStroke(value)) {
                unassignedCjkStrokeContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus157: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned kana/bopomofo/hangul/
    // enclosed gap U+3040 +
    // U+3097-U+3098 + U+3100-U+3104 +
    // U+3130 + U+318F + U+321F tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial — grep 3040/3097/
    // 3100/3130/318f/321f nol sebelum
    // kode, Cn terverifikasi
    // unicodedata luna, probe AniList
    // nyata segar 23 Des luna p1 50
    // kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Entri tetap
    // utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah U+303F/U+3041/
    // U+3096/U+3099/U+30FF/U+3105/
    // U+312F/U+3131/U+318E/U+3190/
    // U+321E/U+3220/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedKanaGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedKanaGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x3040 ||
              (unit >= 0x3097 && unit <= 0x3098) ||
              (unit >= 0x3100 && unit <= 0x3104) ||
              unit == 0x3130 ||
              unit == 0x318f ||
              unit == 0x321f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedKanaGap(description)) {
            unassignedKanaGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedKanaGap(value)) {
                unassignedKanaGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus158: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Yi gap
    // U+A48D-U+A48F + U+A4C7-U+A4CF
    // tampil mentah glyph hilang rusak
    // senyap tanpa partial — grep
    // a48d/a48f/a4c7/a4cf nol sebelum
    // kode, Cn terverifikasi
    // unicodedata 15.0 luna, probe
    // AniList nyata segar 23 Des luna
    // p1 50 kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Entri tetap
    // utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah U+A48C/U+A490/
    // U+A4C6/U+A4D0/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedYiGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedYiGap(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0xa48d && unit <= 0xa48f) ||
              (unit >= 0xa4c7 && unit <= 0xa4cf));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedYiGap(description)) {
            unassignedYiGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedYiGap(value)) {
                unassignedYiGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus159: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Vai gap
    // U+A62C-U+A63F tampil mentah
    // glyph hilang rusak senyap tanpa
    // partial — grep a62c/a63f nol
    // sebelum kode, Cn terverifikasi
    // unicodedata 15.0 luna, probe
    // AniList nyata segar 23 Des luna
    // p1 50 kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Entri tetap
    // utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah U+A62B/U+A640/
    // emoji/private-use/NBSP/
    // soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedVaiGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedVaiGap(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0xa62c && unit <= 0xa63f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedVaiGap(description)) {
            unassignedVaiGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedVaiGap(value)) {
                unassignedVaiGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus160: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Latin Extended-D gap
    // U+A7CB-U+A7CF/U+A7D2/U+A7D4/
    // U+A7DA-U+A7F1 tampil mentah
    // glyph hilang rusak senyap tanpa
    // partial - grep a7cb/a7d2 nol
    // sebelum kode, Cn terverifikasi
    // unicodedata 15.0.0 luna, probe
    // AniList nyata segar 23 Des luna
    // p1 50 kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Entri tetap
    // utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah U+A7CA/U+A7D0/
    // U+A7D1/U+A7D3/U+A7D5/U+A7D9/
    // U+A7F2/emoji/private-use/NBSP/
    // soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedLatinExtDGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedLatinExtDGap(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0xa7cb && unit <= 0xa7cf) ||
              unit == 0xa7d2 ||
              unit == 0xa7d4 ||
              (unit >= 0xa7da && unit <= 0xa7f1));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedLatinExtDGap(description)) {
            unassignedLatinExtDGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedLatinExtDGap(value)) {
                unassignedLatinExtDGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus161: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Greek gap
    // U+0378-U+0383/U+038B/U+038D/
    // U+03A2 tampil mentah glyph
    // hilang rusak senyap tanpa
    // partial - grep 0378/03a2 nol
    // sebelum kode, Cn terverifikasi
    // unicodedata 15.0.0 luna, probe
    // AniList nyata segar 24 Des luna
    // p1 50 kelasTarget=0 p2 28
    // kelasTarget=0 p3 0. Entri tetap
    // utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah U+0377/U+0384/
    // U+038A/U+038C/U+038E/U+03A1/
    // U+03A3/emoji/private-use/NBSP/
    // soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedGreekGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGreekGap(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0x0378 && unit <= 0x0383) ||
              unit == 0x038b ||
              unit == 0x038d ||
              unit == 0x03a2);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGreekGap(description)) {
            unassignedGreekGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGreekGap(value)) {
                unassignedGreekGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus162: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Hebrew gap
    // U+05EB-U+05EE/U+05F5-U+05FF
    // tampil mentah glyph hilang rusak
    // senyap tanpa partial - grep
    // 05eb/05f5/05ff nol sebelum kode,
    // Cn terverifikasi unicodedata
    // 15.0.0 luna, probe AniList nyata
    // segar 24 Des luna p1 50
    // kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Entri tetap
    // utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah U+05EA/U+05EF/
    // U+05F4/emoji/private-use/NBSP/
    // soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedHebrewGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedHebrewGap(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0x05eb && unit <= 0x05ee) ||
              (unit >= 0x05f5 && unit <= 0x05ff));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedHebrewGap(description)) {
            unassignedHebrewGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedHebrewGap(value)) {
                unassignedHebrewGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus163: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Syriac gap
    // U+070E/U+074B-U+074C tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep
    // 070e/074b/074c nol sebelum kode,
    // Cn terverifikasi unicodedata
    // 15.0.0 luna (Arabic Cn nol),
    // probe AniList nyata segar 24 Des
    // luna p1 50 kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Entri tetap
    // utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah U+070D/U+074A/
    // U+074D/emoji/private-use/NBSP/
    // soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedSyriacGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedSyriacGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x070e ||
              (unit >= 0x074b && unit <= 0x074c));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedSyriacGap(description)) {
            unassignedSyriacGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedSyriacGap(value)) {
                unassignedSyriacGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus164: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Thaana gap
    // U+07B2-U+07BF tampil mentah
    // glyph hilang rusak senyap tanpa
    // partial - grep 07b2/07bf nol
    // sebelum kode, Cn terverifikasi
    // unicodedata 15.0.0 luna,
    // probe AniList nyata segar 24 Des
    // luna p1 50 kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Entri tetap
    // utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah U+07B0/U+07B1/
    // U+07C0/emoji/private-use/NBSP/
    // soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedThaanaGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedThaanaGap(String value) =>
          value.codeUnits
              .any((unit) => unit >= 0x07b2 && unit <= 0x07bf);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedThaanaGap(description)) {
            unassignedThaanaGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedThaanaGap(value)) {
                unassignedThaanaGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus165: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned NKo gap
    // U+07FB-U+07FC tampil mentah
    // glyph hilang rusak senyap tanpa
    // partial - grep 07fb/07fc nol
    // sebelum kode, Cn terverifikasi
    // unicodedata luna, probe AniList
    // nyata segar 24 Des luna p1 50
    // kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Entri tetap
    // utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah U+07FA/U+07FD/
    // U+07FE/emoji/private-use/NBSP/
    // soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedNKoGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedNKoGap(String value) =>
          value.codeUnits
              .any((unit) => unit >= 0x07fb && unit <= 0x07fc);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedNKoGap(description)) {
            unassignedNKoGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedNKoGap(value)) {
                unassignedNKoGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus166: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Mandaic gap
    // U+085C-U+085D+U+085F tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep
    // 085c/085d/085f nol sebelum kode,
    // Cn terverifikasi unicodedata
    // luna, probe AniList nyata segar
    // 24 Des luna p1 50 kelasTarget=0
    // p2 31 kelasTarget=0 p3 0.
    // Koreksi kandidat Samaritan: blok
    // ini Mandaic, U+085E Po sah wajib
    // dikecualikan. Entri tetap utuh
    // apa adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah U+085B/U+085E/
    // U+0860/emoji/private-use/NBSP/
    // soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedMandaicGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedMandaicGap(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0x085c && unit <= 0x085d) ||
              unit == 0x085f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedMandaicGap(description)) {
            unassignedMandaicGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedMandaicGap(value)) {
                unassignedMandaicGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus167: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Samaritan gap
    // U+082E-U+082F+U+083F tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep
    // 082e/082f/083f nol sebelum kode,
    // Cn terverifikasi unicodedata
    // luna, probe AniList nyata segar
    // 24 Des luna p1 50 kelasTarget=0
    // p2 31 kelasTarget=0 p3 0.
    // Blok Samaritan U+0800-083F,
    // U+0830-083E Po sah wajib
    // dikecualikan. Entri tetap utuh
    // apa adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah U+082D/U+0830/
    // U+083E/U+0840/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedSamaritanGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedSamaritanGap(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0x082e && unit <= 0x082f) ||
              unit == 0x083f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedSamaritanGap(description)) {
            unassignedSamaritanGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedSamaritanGap(value)) {
                unassignedSamaritanGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus168: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Syriac Supplement
    // gap U+086B-U+086F tampil mentah
    // glyph hilang rusak senyap tanpa
    // partial - grep 086b/086f nol
    // sebelum kode, Cn terverifikasi
    // unicodedata luna, probe AniList
    // nyata segar 24 Des luna p1 50
    // kelasTarget=0 p2 28 kelasTarget=0
    // p3 0. Blok Syriac Supplement
    // U+0860-086A Lo sah wajib
    // dikecualikan. Entri tetap utuh
    // apa adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah U+086A/U+0870/
    // emoji/private-use/NBSP/
    // soft-hyphen + english null/absen
    // pin tanpa partial baru, adult
    // ber-kelas tetap dibuang SFW
    // tanpa partial.
    var unassignedSyriacSupplementGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedSyriacSupplementGap(String value) =>
          value.codeUnits.any(
              (unit) => unit >= 0x086b && unit <= 0x086f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedSyriacSupplementGap(description)) {
            unassignedSyriacSupplementGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedSyriacSupplementGap(value)) {
                unassignedSyriacSupplementGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus169: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Arabic Extended-B
    // gap U+088F + U+0892-U+0897
    // tampil mentah glyph hilang
    // rusak senyap tanpa partial -
    // grep 088f/0892/0897 nol sebelum
    // kode, Cn terverifikasi
    // unicodedata 15.0.0 luna (Arabic
    // Supplement/Extended-A/Arabic Cn
    // nol), probe AniList nyata segar
    // 24 Des luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Tetangga
    // sah U+088E Lo/U+0898 Mn wajib
    // dikecualikan; U+0890-U+0891 Cf
    // di antara gap sudah kelas
    // partial siklus151. Entri tetap
    // utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedArabicExtendedBGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedArabicExtendedBGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x088f ||
              (unit >= 0x0892 && unit <= 0x0897));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedArabicExtendedBGap(description)) {
            unassignedArabicExtendedBGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedArabicExtendedBGap(value)) {
                unassignedArabicExtendedBGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus170: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Bengali gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep
    // bengali/0984/098d/09cf nol
    // sebelum kode, Cn terverifikasi
    // unicodedata 15.0.0 luna (Arabic
    // Extended-A/Devanagari Cn nol),
    // probe AniList nyata segar 24 Des
    // luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Tetangga sah
    // U+0983 Mc/U+0985 Lo/U+09D7 Mc/
    // U+09FE Mn wajib dikecualikan
    // eksplisit rentang persis. Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedBengaliGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedBengaliGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x0984 ||
              (unit >= 0x098d && unit <= 0x098e) ||
              (unit >= 0x0991 && unit <= 0x0992) ||
              unit == 0x09a9 ||
              unit == 0x09b1 ||
              (unit >= 0x09b3 && unit <= 0x09b5) ||
              (unit >= 0x09ba && unit <= 0x09bb) ||
              (unit >= 0x09c5 && unit <= 0x09c6) ||
              (unit >= 0x09c9 && unit <= 0x09ca) ||
              (unit >= 0x09cf && unit <= 0x09d6) ||
              (unit >= 0x09d8 && unit <= 0x09db) ||
              unit == 0x09de ||
              (unit >= 0x09e4 && unit <= 0x09e5) ||
              unit == 0x09ff);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedBengaliGap(description)) {
            unassignedBengaliGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedBengaliGap(value)) {
                unassignedBengaliGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus171: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Gurmukhi gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep
    // gurmukhi/0a00/0a04/0a77 nol
    // sebelum kode, Cn terverifikasi
    // unicodedata 15.0.0 luna, probe
    // AniList nyata segar 24 Des luna
    // jendela 1797984000..1798588800
    // p1 50 kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Tetangga sah
    // U+0A01 Mn/U+0A05 Lo/U+0A66 Nd/
    // U+0A76 Po wajib dikecualikan
    // eksplisit rentang persis. Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedGurmukhiGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGurmukhiGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x0a00 ||
              unit == 0x0a04 ||
              (unit >= 0x0a0b && unit <= 0x0a0e) ||
              (unit >= 0x0a11 && unit <= 0x0a12) ||
              unit == 0x0a29 ||
              unit == 0x0a31 ||
              unit == 0x0a34 ||
              unit == 0x0a37 ||
              (unit >= 0x0a3a && unit <= 0x0a3b) ||
              unit == 0x0a3d ||
              (unit >= 0x0a43 && unit <= 0x0a46) ||
              (unit >= 0x0a49 && unit <= 0x0a4a) ||
              (unit >= 0x0a4e && unit <= 0x0a50) ||
              (unit >= 0x0a52 && unit <= 0x0a58) ||
              unit == 0x0a5d ||
              (unit >= 0x0a5f && unit <= 0x0a65) ||
              (unit >= 0x0a77 && unit <= 0x0a7f));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGurmukhiGap(description)) {
            unassignedGurmukhiGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGurmukhiGap(value)) {
                unassignedGurmukhiGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus172: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Gujarati gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep
    // gujarati/0a80/0a84/0af2 nol
    // sebelum kode, Cn terverifikasi
    // unicodedata 15.0.0 luna, probe
    // AniList nyata segar 24 Des luna
    // jendela 1797984000..1798588800
    // p1 50 kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Tetangga sah
    // U+0A81 Mn/U+0AE6 Nd/U+0AF1 Sc/
    // U+0AF9 Lo wajib dikecualikan
    // eksplisit rentang persis. Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedGujaratiGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGujaratiGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x0a80 ||
              unit == 0x0a84 ||
              unit == 0x0a8e ||
              unit == 0x0a92 ||
              unit == 0x0aa9 ||
              unit == 0x0ab1 ||
              unit == 0x0ab4 ||
              (unit >= 0x0aba && unit <= 0x0abb) ||
              unit == 0x0ac6 ||
              unit == 0x0aca ||
              (unit >= 0x0ace && unit <= 0x0acf) ||
              (unit >= 0x0ad1 && unit <= 0x0adf) ||
              (unit >= 0x0ae4 && unit <= 0x0ae5) ||
              (unit >= 0x0af2 && unit <= 0x0af8));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGujaratiGap(description)) {
            unassignedGujaratiGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGujaratiGap(value)) {
                unassignedGujaratiGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus173: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Oriya gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep
    // oriya/0b00/0b04/0b78 nol
    // sebelum kode, Cn terverifikasi
    // unicodedata 15.0.0 luna, probe
    // AniList nyata segar 24 Des luna
    // jendela 1797984000..1798588800
    // p1 50 kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Tetangga sah
    // U+0B01 Mn/U+0B66 Nd/U+0B70 So/
    // U+0B77 No wajib dikecualikan
    // eksplisit rentang persis. Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedOriyaGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedOriyaGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x0b00 ||
              unit == 0x0b04 ||
              (unit >= 0x0b0d && unit <= 0x0b0e) ||
              (unit >= 0x0b11 && unit <= 0x0b12) ||
              unit == 0x0b29 ||
              unit == 0x0b31 ||
              unit == 0x0b34 ||
              (unit >= 0x0b3a && unit <= 0x0b3b) ||
              (unit >= 0x0b45 && unit <= 0x0b46) ||
              (unit >= 0x0b49 && unit <= 0x0b4a) ||
              (unit >= 0x0b4e && unit <= 0x0b54) ||
              (unit >= 0x0b58 && unit <= 0x0b5b) ||
              unit == 0x0b5e ||
              (unit >= 0x0b64 && unit <= 0x0b65) ||
              (unit >= 0x0b78 && unit <= 0x0b7f));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedOriyaGap(description)) {
            unassignedOriyaGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedOriyaGap(value)) {
                unassignedOriyaGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus174: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Tamil gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep tamil nol
    // sebelum kode, Cn terverifikasi
    // unicodedata 15.0.0 luna (56 gap),
    // probe AniList nyata segar 24 Des
    // luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Tetangga sah
    // U+0B82 Mn/U+0B85 Lo/U+0BE6 Nd/
    // U+0BF0 No/U+0BFA So wajib
    // dikecualikan eksplisit rentang
    // persis. Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedTamilGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedTamilGap(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0x0b80 && unit <= 0x0b81) ||
              unit == 0x0b84 ||
              (unit >= 0x0b8b && unit <= 0x0b8d) ||
              unit == 0x0b91 ||
              (unit >= 0x0b96 && unit <= 0x0b98) ||
              unit == 0x0b9b ||
              unit == 0x0b9d ||
              (unit >= 0x0ba0 && unit <= 0x0ba2) ||
              (unit >= 0x0ba5 && unit <= 0x0ba7) ||
              (unit >= 0x0bab && unit <= 0x0bad) ||
              (unit >= 0x0bba && unit <= 0x0bbd) ||
              (unit >= 0x0bc3 && unit <= 0x0bc5) ||
              unit == 0x0bc9 ||
              (unit >= 0x0bce && unit <= 0x0bcf) ||
              (unit >= 0x0bd1 && unit <= 0x0bd6) ||
              (unit >= 0x0bd8 && unit <= 0x0be5) ||
              (unit >= 0x0bfb && unit <= 0x0bff));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedTamilGap(description)) {
            unassignedTamilGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedTamilGap(value)) {
                unassignedTamilGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus175: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Telugu gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep telugu nol
    // sebelum kode, Cn terverifikasi
    // unicodedata 15.0.0 luna (28 gap),
    // probe AniList nyata segar 24 Des
    // luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Tetangga sah
    // U+0C00 Mn/U+0C05 Lo/U+0C66 Nd/
    // U+0C7E No/U+0C7F So wajib
    // dikecualikan eksplisit rentang
    // persis. Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedTeluguGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedTeluguGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x0c0d ||
              unit == 0x0c11 ||
              unit == 0x0c29 ||
              (unit >= 0x0c3a && unit <= 0x0c3b) ||
              unit == 0x0c45 ||
              unit == 0x0c49 ||
              (unit >= 0x0c4e && unit <= 0x0c54) ||
              unit == 0x0c57 ||
              (unit >= 0x0c5b && unit <= 0x0c5c) ||
              (unit >= 0x0c5e && unit <= 0x0c5f) ||
              (unit >= 0x0c64 && unit <= 0x0c65) ||
              (unit >= 0x0c70 && unit <= 0x0c76));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedTeluguGap(description)) {
            unassignedTeluguGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedTeluguGap(value)) {
                unassignedTeluguGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus176: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Kannada gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep kannada nol
    // sebelum kode, Cn terverifikasi
    // unicodedata 15.0.0 luna (37 gap),
    // probe AniList nyata segar 24 Des
    // luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Tetangga sah
    // U+0C80 Lo/U+0C81 Mn/U+0C85 Lo/
    // U+0CE6 Nd/U+0CF1 Lo/U+0CF3 Mc
    // wajib dikecualikan eksplisit
    // rentang persis. Entri tetap utuh
    // apa adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedKannadaGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedKannadaGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x0c8d ||
              unit == 0x0c91 ||
              unit == 0x0ca9 ||
              unit == 0x0cb4 ||
              (unit >= 0x0cba && unit <= 0x0cbb) ||
              unit == 0x0cc5 ||
              unit == 0x0cc9 ||
              (unit >= 0x0cce && unit <= 0x0cd4) ||
              (unit >= 0x0cd7 && unit <= 0x0cdc) ||
              unit == 0x0cdf ||
              (unit >= 0x0ce4 && unit <= 0x0ce5) ||
              unit == 0x0cf0 ||
              (unit >= 0x0cf4 && unit <= 0x0cff));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedKannadaGap(description)) {
            unassignedKannadaGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedKannadaGap(value)) {
                unassignedKannadaGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus177: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Malayalam gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep malayalam
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (10 gap U+0D0D, U+0D11,
    // U+0D45, U+0D49, U+0D50-U+0D53,
    // U+0D64-U+0D65), probe AniList
    // nyata segar 24 Des luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Tetangga sah
    // U+0D00 Mn/U+0D05 Lo/U+0D0C Lo/
    // U+0D0E Lo/U+0D44 Mn/U+0D46 Mc/
    // U+0D4F So/U+0D54 Lo/U+0D63 Mn/
    // U+0D66 Nd/U+0D7A Lo wajib
    // dikecualikan eksplisit rentang
    // persis. Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedMalayalamGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedMalayalamGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x0d0d ||
              unit == 0x0d11 ||
              unit == 0x0d45 ||
              unit == 0x0d49 ||
              (unit >= 0x0d50 && unit <= 0x0d53) ||
              (unit >= 0x0d64 && unit <= 0x0d65));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedMalayalamGap(description)) {
            unassignedMalayalamGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedMalayalamGap(value)) {
                unassignedMalayalamGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus178: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Sinhala gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep sinhala
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (37 gap U+0D80, U+0D84,
    // U+0D97-U+0D99, U+0DB2, U+0DBC,
    // U+0DBE-U+0DBF, U+0DC7-U+0DC9,
    // U+0DCB-U+0DCE, U+0DD5, U+0DD7,
    // U+0DE0-U+0DE5, U+0DF0-U+0DF1,
    // U+0DF5-U+0DFF), probe AniList
    // nyata segar 24 Des luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Tetangga sah
    // U+0D81 Mn/U+0D83 Mc/U+0D85 Lo/
    // U+0D96 Lo/U+0D9A Lo/U+0DB1 Lo/
    // U+0DB3 Lo/U+0DBB Lo/U+0DBD Lo/
    // U+0DC0 Lo/U+0DC6 Lo/U+0DCA Mn/
    // U+0DCF Mc/U+0DD4 Mn/U+0DD6 Mn/
    // U+0DD8 Mc/U+0DDF Mc/U+0DE6 Nd/
    // U+0DEF Nd/U+0DF2 Mc/U+0DF4 Po
    // wajib dikecualikan eksplisit
    // rentang persis. Entri tetap utuh
    // apa adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedSinhalaGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedSinhalaGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x0d80 ||
              unit == 0x0d84 ||
              (unit >= 0x0d97 && unit <= 0x0d99) ||
              unit == 0x0db2 ||
              unit == 0x0dbc ||
              (unit >= 0x0dbe && unit <= 0x0dbf) ||
              (unit >= 0x0dc7 && unit <= 0x0dc9) ||
              (unit >= 0x0dcb && unit <= 0x0dce) ||
              unit == 0x0dd5 ||
              unit == 0x0dd7 ||
              (unit >= 0x0de0 && unit <= 0x0de5) ||
              (unit >= 0x0df0 && unit <= 0x0df1) ||
              (unit >= 0x0df5 && unit <= 0x0dff));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedSinhalaGap(description)) {
            unassignedSinhalaGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedSinhalaGap(value)) {
                unassignedSinhalaGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus179: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Thai gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep thai
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (41 gap U+0E00,
    // U+0E3B-U+0E3E, U+0E5C-U+0E7F),
    // probe AniList nyata segar
    // 24 Des luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Tetangga sah
    // U+0E01 Lo/U+0E3A Mn/U+0E3F Sc/
    // U+0E5B Po wajib dikecualikan
    // eksplisit rentang persis. Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedThaiGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedThaiGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x0e00 ||
              (unit >= 0x0e3b && unit <= 0x0e3e) ||
              (unit >= 0x0e5c && unit <= 0x0e7f));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedThaiGap(description)) {
            unassignedThaiGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedThaiGap(value)) {
                unassignedThaiGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus180: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Lao gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep lao
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (45 gap U+0E80, U+0E83,
    // U+0E85, U+0E8B, U+0EA4, U+0EA6,
    // U+0EBE-U+0EBF, U+0EC5, U+0EC7,
    // U+0ECF, U+0EDA-U+0EDB,
    // U+0EE0-U+0EFF), probe AniList
    // nyata segar 24 Des luna jendela
    // 1798041600..1798646400 p1 50
    // kelasTarget=0 p2 26
    // kelasTarget=0 p3 0. Tetangga sah
    // U+0E81 Lo/U+0E82 Lo/U+0E84 Lo/
    // U+0E86 Lo/U+0EC6 Lm/U+0EC8 Mn/
    // U+0ED0 Nd/U+0EDF Lo/U+0F00 Lo
    // wajib dikecualikan eksplisit
    // rentang persis. Entri tetap utuh
    // apa adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedLaoGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedLaoGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x0e80 ||
              unit == 0x0e83 ||
              unit == 0x0e85 ||
              unit == 0x0e8b ||
              unit == 0x0ea4 ||
              unit == 0x0ea6 ||
              (unit >= 0x0ebe && unit <= 0x0ebf) ||
              unit == 0x0ec5 ||
              unit == 0x0ec7 ||
              unit == 0x0ecf ||
              (unit >= 0x0eda && unit <= 0x0edb) ||
              (unit >= 0x0ee0 && unit <= 0x0eff));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedLaoGap(description)) {
            unassignedLaoGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedLaoGap(value)) {
                unassignedLaoGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus181: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Tibetan gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep tibetan
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (45 gap U+0F48,
    // U+0F6D-U+0F70, U+0F98, U+0FBD,
    // U+0FCD, U+0FDB-U+0FFF), probe
    // AniList nyata segar 24 Des luna
    // jendela 1798041600..1798646400
    // p1 50 kelasTarget=0 p2 26
    // kelasTarget=0 p3 0. Tetangga sah
    // U+0F47 Lo/U+0F49 Lo/U+0F6C Lo/
    // U+0F71 Mn/U+0F97 Mn/U+0F99 Mn/
    // U+0FBC Mn/U+0FBE So/U+0FCC So/
    // U+0FCE So/U+0FDA Po/U+1000 Lo
    // wajib dikecualikan eksplisit
    // rentang persis. Entri tetap utuh
    // apa adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedTibetanGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedTibetanGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x0f48 ||
              (unit >= 0x0f6d && unit <= 0x0f70) ||
              unit == 0x0f98 ||
              unit == 0x0fbd ||
              unit == 0x0fcd ||
              (unit >= 0x0fdb && unit <= 0x0fff));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedTibetanGap(description)) {
            unassignedTibetanGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedTibetanGap(value)) {
                unassignedTibetanGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus182: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Georgian gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep georgian
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (8 gap U+10C6,
    // U+10C8-U+10CC, U+10CE-U+10CF;
    // Myanmar gap 0 Cn dilewati),
    // probe AniList nyata segar 24 Des
    // luna jendela
    // 1798038000..1798642800 p1 50
    // kelasTarget=0 p2 28
    // kelasTarget=0 p3 0. Tetangga sah
    // U+10C5 Lu/U+10C7 Lu/U+10CD Lu/
    // U+10D0 Ll wajib dikecualikan
    // eksplisit rentang persis. Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedGeorgianGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGeorgianGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x10c6 ||
              (unit >= 0x10c8 && unit <= 0x10cc) ||
              (unit >= 0x10ce && unit <= 0x10cf));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGeorgianGap(description)) {
            unassignedGeorgianGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGeorgianGap(value)) {
                unassignedGeorgianGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus183: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Ethiopic gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep ethiopic
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (26 gap U+1249,
    // U+124E-U+124F, U+1257, U+1259,
    // U+125E-U+125F, U+1289,
    // U+128E-U+128F, U+12B1,
    // U+12B6-U+12B7, U+12BF, U+12C1,
    // U+12C6-U+12C7, U+12D7, U+1311,
    // U+1316-U+1317, U+135B-U+135C,
    // U+137D-U+137F; Hangul Jamo gap
    // 0 Cn dilewati), probe AniList
    // nyata segar 24 Des luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Tetangga sah
    // U+1248/U+124A/U+124D/U+1250/
    // U+137C/U+1380 wajib dikecualikan
    // eksplisit rentang persis. Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedEthiopicGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedEthiopicGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x1249 ||
              (unit >= 0x124e && unit <= 0x124f) ||
              unit == 0x1257 ||
              unit == 0x1259 ||
              (unit >= 0x125e && unit <= 0x125f) ||
              unit == 0x1289 ||
              (unit >= 0x128e && unit <= 0x128f) ||
              unit == 0x12b1 ||
              (unit >= 0x12b6 && unit <= 0x12b7) ||
              unit == 0x12bf ||
              unit == 0x12c1 ||
              (unit >= 0x12c6 && unit <= 0x12c7) ||
              unit == 0x12d7 ||
              unit == 0x1311 ||
              (unit >= 0x1316 && unit <= 0x1317) ||
              (unit >= 0x135b && unit <= 0x135c) ||
              (unit >= 0x137d && unit <= 0x137f));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedEthiopicGap(description)) {
            unassignedEthiopicGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedEthiopicGap(value)) {
                unassignedEthiopicGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus184: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Ethiopic Supplement
    // gap tampil mentah glyph hilang
    // rusak senyap tanpa partial -
    // grep supplement nol sebelum
    // kode, Cn terverifikasi
    // unicodedata 15.0.0 luna (6 gap
    // U+139A-U+139F), probe AniList
    // nyata segar 24 Des luna jendela
    // 1798070400..1798675200 p1 50
    // kelasTarget=0 p2 26
    // kelasTarget=0 p3 0. Tetangga sah
    // U+1399/U+13A0 wajib dikecualikan
    // eksplisit rentang persis. Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedEthiopicSupplementGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedEthiopicSupplementGap(String value) =>
          value.codeUnits.any(
              (unit) => unit >= 0x139a && unit <= 0x139f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedEthiopicSupplementGap(description)) {
            unassignedEthiopicSupplementGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedEthiopicSupplementGap(value)) {
                unassignedEthiopicSupplementGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus185: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Cherokee gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep cherokee
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (4 gap U+13F6-U+13F7/
    // U+13FE-U+13FF), probe AniList
    // nyata segar 24 Des luna jendela
    // 1798070400..1798675200 p1 50
    // kelasTarget=0 p2 26
    // kelasTarget=0 p3 0. Tetangga sah
    // U+13F5/U+13F8/U+13FD/U+1400
    // wajib dikecualikan eksplisit
    // rentang persis. Entri tetap utuh
    // apa adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah. Tetangga
    // sah/emoji/private-use/NBSP/
    // soft-hyphen + english null/absen
    // pin tanpa partial baru, adult
    // ber-kelas tetap dibuang SFW
    // tanpa partial.
    var unassignedCherokeeGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedCherokeeGap(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0x13f6 && unit <= 0x13f7) ||
              (unit >= 0x13fe && unit <= 0x13ff));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedCherokeeGap(description)) {
            unassignedCherokeeGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedCherokeeGap(value)) {
                unassignedCherokeeGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus186: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Ogham gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep ogham
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (3 gap U+169D-U+169F;
    // Canadian Aboriginal nol Cn),
    // probe AniList nyata segar 24 Des
    // luna jendela
    // 1798070400..1798675200 p1 50
    // kelasTarget=0 p2 26
    // kelasTarget=0 p3 0. Tetangga sah
    // U+169C/U+16A0 wajib
    // dikecualikan eksplisit rentang
    // persis. Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah. Tetangga
    // sah/emoji/private-use/NBSP/
    // soft-hyphen + english null/absen
    // pin tanpa partial baru, adult
    // ber-kelas tetap dibuang SFW
    // tanpa partial.
    var unassignedOghamGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedOghamGap(String value) =>
          value.codeUnits.any(
              (unit) => unit >= 0x169d && unit <= 0x169f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedOghamGap(description)) {
            unassignedOghamGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedOghamGap(value)) {
                unassignedOghamGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus187: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Runic gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep runic
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (7 gap U+16F9-U+16FF),
    // probe AniList nyata segar 24 Des
    // luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31
    // kelasTarget=0 p3 0. Tetangga sah
    // U+16F8/U+1700 wajib
    // dikecualikan eksplisit rentang
    // persis. Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah. Tetangga
    // sah/emoji/private-use/NBSP/
    // soft-hyphen + english null/absen
    // pin tanpa partial baru, adult
    // ber-kelas tetap dibuang SFW
    // tanpa partial.
    var unassignedRunicGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedRunicGap(String value) =>
          value.codeUnits.any(
              (unit) => unit >= 0x16f9 && unit <= 0x16ff);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedRunicGap(description)) {
            unassignedRunicGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedRunicGap(value)) {
                unassignedRunicGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus188: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Tagalog gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep tagalog
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (9 gap U+1716-U+171E),
    // probe AniList nyata segar 24 Des
    // luna jendela
    // 1798038000..1798642800 p1 50
    // kelasTarget=0 p2 28
    // kelasTarget=0 p3 0. Tetangga sah
    // U+1715/U+171F wajib
    // dikecualikan eksplisit rentang
    // persis. Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah. Tetangga
    // sah/emoji/private-use/NBSP/
    // soft-hyphen + english null/absen
    // pin tanpa partial baru, adult
    // ber-kelas tetap dibuang SFW
    // tanpa partial.
    var unassignedTagalogGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedTagalogGap(String value) =>
          value.codeUnits.any(
              (unit) => unit >= 0x1716 && unit <= 0x171e);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedTagalogGap(description)) {
            unassignedTagalogGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedTagalogGap(value)) {
                unassignedTagalogGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus189: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Hanunoo gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep hanunoo
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (9 gap U+1737-U+173F),
    // probe AniList nyata segar 24 Des
    // luna jendela
    // 1798038000..1798642800 p1 50
    // kelasTarget=0 p2 28
    // kelasTarget=0 p3 0. Tetangga sah
    // U+1736/U+1740 wajib
    // dikecualikan eksplisit rentang
    // persis. Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah. Tetangga
    // sah/emoji/private-use/NBSP/
    // soft-hyphen + english null/absen
    // pin tanpa partial baru, adult
    // ber-kelas tetap dibuang SFW
    // tanpa partial.
    var unassignedHanunooGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedHanunooGap(String value) =>
          value.codeUnits.any(
              (unit) => unit >= 0x1737 && unit <= 0x173f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedHanunooGap(description)) {
            unassignedHanunooGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedHanunooGap(value)) {
                unassignedHanunooGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus190: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Buhid gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep buhid
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (12 gap U+1754-U+175F),
    // probe AniList nyata segar 24 Des
    // luna jendela
    // 1798053155..1798657955 p1 50
    // kelasTarget=0 p2 26
    // kelasTarget=0 p3 0. Tetangga sah
    // U+1753/U+1760 wajib
    // dikecualikan eksplisit rentang
    // persis. Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah. Tetangga
    // sah/emoji/private-use/NBSP/
    // soft-hyphen + english null/absen
    // pin tanpa partial baru, adult
    // ber-kelas tetap dibuang SFW
    // tanpa partial.
    var unassignedBuhidGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedBuhidGap(String value) =>
          value.codeUnits.any(
              (unit) => unit >= 0x1754 && unit <= 0x175f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedBuhidGap(description)) {
            unassignedBuhidGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedBuhidGap(value)) {
                unassignedBuhidGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus191: title romaji/english
    // atau description hadir string
    // non-kosong non-adult memuat
    // unassigned Tagbanwa gap tampil
    // mentah glyph hilang rusak senyap
    // tanpa partial - grep tagbanwa
    // nol sebelum kode, Cn
    // terverifikasi unicodedata 15.0.0
    // luna (12 gap U+1774-U+177F),
    // probe AniList nyata segar 24 Des
    // luna jendela
    // 1798053634..1798658434 p1 50
    // kelasTarget=0 p2 26
    // kelasTarget=0 p3 0. Tetangga sah
    // U+1773/U+1780 wajib
    // dikecualikan eksplisit rentang
    // persis, lubang internal
    // U+176D/U+1771 residual. Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedTagbanwaGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedTagbanwaGap(String value) =>
          value.codeUnits.any(
              (unit) => unit >= 0x1774 && unit <= 0x177f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedTagbanwaGap(description)) {
            unassignedTagbanwaGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedTagbanwaGap(value)) {
                unassignedTagbanwaGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus192 RB3 luna: title
    // romaji/english atau description
    // hadir string non-kosong
    // non-adult memuat unassigned
    // Khmer gap tampil mentah glyph
    // hilang rusak senyap tanpa
    // partial - Cn terverifikasi
    // unicodedata 15.0.0 luna (6 gap
    // U+17FA-U+17FF), probe AniList
    // nyata segar 24 Des luna
    // jendela 1798054118..1798658918
    // p1 50 kelasTarget=0 p2 26
    // kelasTarget=0 p3 0. Tetangga
    // sah U+17F9/U+1800 wajib
    // dikecualikan eksplisit rentang
    // persis, lubang internal
    // U+17DE-U+17DF/U+17EA-U+17EF
    // residual. Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedKhmerGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedKhmerGap(String value) =>
          value.codeUnits.any(
              (unit) => unit >= 0x17fa && unit <= 0x17ff);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedKhmerGap(description)) {
            unassignedKhmerGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedKhmerGap(value)) {
                unassignedKhmerGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus193 RB3 luna: title
    // romaji/english atau description
    // hadir string non-kosong
    // non-adult memuat unassigned
    // Mongolian gap tampil mentah
    // glyph hilang rusak senyap
    // tanpa partial - Cn
    // terverifikasi unicodedata
    // 15.0.0 luna (5 gap
    // U+18AB-U+18AF), probe AniList
    // nyata segar 24 Des luna
    // jendela 1798054919..1798659719
    // p1 50 kelasTarget=0 p2 26
    // kelasTarget=0 p3 0. Tetangga
    // sah U+18AA/U+18B0 wajib
    // dikecualikan eksplisit rentang
    // persis, lubang internal
    // U+181A-U+181F/U+1879-U+187F
    // residual. Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedMongolianGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedMongolianGap(String value) =>
          value.codeUnits.any(
              (unit) => unit >= 0x18ab && unit <= 0x18af);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedMongolianGap(description)) {
            unassignedMongolianGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedMongolianGap(value)) {
                unassignedMongolianGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Canadian Syllabics Extended
    // gap tampil mentah glyph hilang
    // rusak senyap tanpa partial - Cn
    // terverifikasi unicodedata
    // 15.0.0 luna (10 gap
    // U+18F6-U+18FF), probe AniList
    // nyata segar luna jendela
    // 1798038000..1798642800 p1 50
    // kelasTarget=0 p2 28
    // kelasTarget=0 p3 0. Tetangga
    // sah U+18F5/U+1900 wajib
    // dikecualikan eksplisit rentang
    // persis. Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedCanadianSyllabicsExtendedGapContradiction =
        false;
    if (schedules is List) {
      bool hasUnassignedCanadianSyllabicsExtendedGap(
              String value) =>
          value.codeUnits.any(
              (unit) => unit >= 0x18f6 && unit <= 0x18ff);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedCanadianSyllabicsExtendedGap(
                  description)) {
            unassignedCanadianSyllabicsExtendedGapContradiction =
                true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedCanadianSyllabicsExtendedGap(
                      value)) {
                unassignedCanadianSyllabicsExtendedGapContradiction =
                    true;
              }
            }
          }
        }
      }
    }
    // Limbu gap tampil mentah glyph
    // hilang rusak senyap tanpa
    // partial - Cn terverifikasi
    // unicodedata 15.0.0 luna (12 gap
    // U+191F+U+192C-U+192F+U+193C-
    // U+193F+U+1941-U+1943), probe
    // AniList nyata segar luna jendela
    // 1798060958..1798665758 p1 50
    // kelasTarget=0 p2 26
    // kelasTarget=0. Tetangga sah
    // U+191E/U+1920/U+192B/U+1930/
    // U+193B/U+1940/U+1944/U+1900/
    // U+194F/U+1950 wajib
    // dikecualikan eksplisit rentang
    // persis. Entri tetap utuh apa
    // adanya, partial fail-closed
    // saja, hasNext tidak diubah,
    // request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedLimbuGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedLimbuGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x191f ||
              (unit >= 0x192c && unit <= 0x192f) ||
              (unit >= 0x193c && unit <= 0x193f) ||
              (unit >= 0x1941 && unit <= 0x1943));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedLimbuGap(description)) {
            unassignedLimbuGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedLimbuGap(value)) {
                unassignedLimbuGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Tai Le gap tampil mentah glyph
    // hilang rusak senyap tanpa
    // partial - Cn terverifikasi
    // unicodedata 15.0.0 luna (13 gap
    // U+196E-U+196F+U+1975-U+197F),
    // probe AniList nyata segar luna
    // jendela 1797802590..1798407390
    // p1 50 kelasTarget=0 p2 44
    // kelasTarget=0. Tetangga sah
    // U+1950/U+196D/U+1970/U+1974/
    // U+1980 wajib dikecualikan
    // eksplisit rentang persis. Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedTaiLeGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedTaiLeGap(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0x196e && unit <= 0x196f) ||
              (unit >= 0x1975 && unit <= 0x197f));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedTaiLeGap(description)) {
            unassignedTaiLeGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedTaiLeGap(value)) {
                unassignedTaiLeGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // New Tai Lue gap tampil mentah glyph
    // hilang rusak senyap tanpa
    // partial - Cn terverifikasi
    // unicodedata 15.0.0 luna (13 gap
    // U+19AC-U+19AF+U+19CA-U+19CF+
    // U+19DB-U+19DD),
    // probe AniList nyata segar luna
    // jendela 1798062495..1798667295
    // p1 50 kelasTarget=0 p2 26
    // kelasTarget=0. Tetangga sah
    // U+19AB/U+19B0/U+19C9/U+19D0/
    // U+19DA/U+19DE wajib dikecualikan
    // eksplisit rentang persis. Entri
    // tetap utuh apa adanya, partial
    // fail-closed saja, hasNext tidak
    // diubah, request tidak ditambah.
    // Tetangga sah/emoji/private-use/
    // NBSP/soft-hyphen + english
    // null/absen pin tanpa partial
    // baru, adult ber-kelas tetap
    // dibuang SFW tanpa partial.
    var unassignedNewTaiLueGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedNewTaiLueGap(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0x19ac && unit <= 0x19af) ||
              (unit >= 0x19ca && unit <= 0x19cf) ||
              (unit >= 0x19db && unit <= 0x19dd));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedNewTaiLueGap(description)) {
            unassignedNewTaiLueGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedNewTaiLueGap(value)) {
                unassignedNewTaiLueGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus198: unassigned Buginese gap (Khmer Symbols
    // Cn=0 dilewati; 2 Cn U+1A1C-U+1A1D unicodedata
    // 15.0.0 luna, tetangga sah U+1A1B/U+1A1E
    // dikecualikan rentang persis; probe AniList nyata
    // segar luna jendela 1798063556..1798668356 p1 50
    // kelasTarget=0 p2 26 kelasTarget=0) di title
    // romaji/english/description non-adult tampil mentah
    // glyph hilang tanpa partial; entri utuh, partial
    // fail-closed saja sekelas New Tai Lue siklus197.
    var unassignedBugineseGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedBugineseGap(String value) =>
          value.codeUnits.any((unit) => unit >= 0x1a1c && unit <= 0x1a1d);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedBugineseGap(description)) {
            unassignedBugineseGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedBugineseGap(value)) {
                unassignedBugineseGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus199: unassigned Tai Tham gap (17 Cn
    // U+1A5F/U+1A7D-U+1A7E/U+1A8A-U+1A8F/
    // U+1A9A-U+1A9F/U+1AAE-U+1AAF unicodedata
    // 15.0.0 luna, tetangga sah U+1A5E/U+1A60/
    // U+1A7C/U+1A7F/U+1A89/U+1A90/U+1A99/U+1AA0/
    // U+1AAD/U+1AB0 dikecualikan rentang persis;
    // probe AniList nyata segar luna jendela
    // 1797984000..1798588800 p1 50 kelasTarget=0
    // p2 31 kelasTarget=0) di title romaji/english/
    // description non-adult tampil mentah glyph
    // hilang tanpa partial; entri utuh, partial
    // fail-closed saja sekelas Buginese siklus198.
    var unassignedTaiThamGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedTaiThamGap(String value) =>
          value.codeUnits.any((unit) =>
              unit == 0x1a5f ||
              (unit >= 0x1a7d && unit <= 0x1a7e) ||
              (unit >= 0x1a8a && unit <= 0x1a8f) ||
              (unit >= 0x1a9a && unit <= 0x1a9f) ||
              (unit >= 0x1aae && unit <= 0x1aaf));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedTaiThamGap(description)) {
            unassignedTaiThamGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedTaiThamGap(value)) {
                unassignedTaiThamGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus200: unassigned Combining Diacritical
    // Marks Extended gap (49 Cn U+1ACF-U+1AFF
    // unicodedata 15.0.0 luna, tetangga sah
    // U+1ACE/U+1B00 dikecualikan rentang persis;
    // probe AniList nyata segar luna jendela
    // 1797984000..1798588800 p1 50 kelasTarget=0
    // p2 31 kelasTarget=0) di title romaji/english/
    // description non-adult tampil mentah glyph
    // hilang tanpa partial; entri utuh, partial
    // fail-closed saja sekelas Tai Tham siklus199.
    var unassignedCombiningExtendedGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedCombiningExtendedGap(String value) =>
          value.codeUnits
              .any((unit) => unit >= 0x1acf && unit <= 0x1aff);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedCombiningExtendedGap(description)) {
            unassignedCombiningExtendedGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedCombiningExtendedGap(value)) {
                unassignedCombiningExtendedGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus201: unassigned Balinese gap
    // (4 Cn U+1B4D-U+1B4F + U+1B7F
    // unicodedata 15.0.0 luna, tetangga sah
    // U+1B4C/U+1B50/U+1B7E/U+1B80
    // dikecualikan rentang persis; probe
    // AniList nyata segar luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31 kelasTarget=0) di
    // title romaji/english/description
    // non-adult tampil mentah glyph hilang
    // tanpa partial; entri utuh, partial
    // fail-closed saja sekelas Combining
    // Extended siklus200.
    var unassignedBalineseGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedBalineseGap(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0x1b4d && unit <= 0x1b4f) || unit == 0x1b7f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedBalineseGap(description)) {
            unassignedBalineseGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedBalineseGap(value)) {
                unassignedBalineseGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus202: unassigned Batak gap
    // (8 Cn U+1BF4-U+1BFB
    // unicodedata 15.0.0 luna, tetangga sah
    // U+1BF3/U+1BFC
    // dikecualikan rentang persis; probe
    // AniList nyata segar luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31 kelasTarget=0) di
    // title romaji/english/description
    // non-adult tampil mentah glyph hilang
    // tanpa partial; entri utuh, partial
    // fail-closed saja sekelas Balinese
    // siklus201.
    var unassignedBatakGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedBatakGap(String value) =>
          value.codeUnits.any(
              (unit) => unit >= 0x1bf4 && unit <= 0x1bfb);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedBatakGap(description)) {
            unassignedBatakGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedBatakGap(value)) {
                unassignedBatakGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus203: unassigned Lepcha gap
    // (6 Cn U+1C38-U+1C3A + U+1C4A-U+1C4C
    // unicodedata 15.0.0 luna, tetangga sah
    // U+1C37/U+1C3B/U+1C49/U+1C4D
    // dikecualikan rentang persis; probe
    // AniList nyata segar luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31 kelasTarget=0) di
    // title romaji/english/description
    // non-adult tampil mentah glyph hilang
    // tanpa partial; entri utuh, partial
    // fail-closed saja sekelas Batak
    // siklus202.
    var unassignedLepchaGapContradiction = false;
    if (schedules is List) {
      bool hasUnassignedLepchaGap(String value) =>
          value.codeUnits.any((unit) =>
              (unit >= 0x1c38 && unit <= 0x1c3a) ||
              (unit >= 0x1c4a && unit <= 0x1c4c));
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedLepchaGap(description)) {
            unassignedLepchaGapContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedLepchaGap(value)) {
                unassignedLepchaGapContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus204: unassigned Cyrillic
    // Extended-C gap (7 Cn
    // U+1C89-U+1C8F unicodedata 15.0.0
    // luna, tetangga sah U+1C88 Ll/
    // U+1C90 Lu dikecualikan rentang
    // persis; probe AniList nyata segar
    // luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31 kelasTarget=0)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas Lepcha siklus203.
    var unassignedCyrillicExtendedCGapContradiction =
        false;
    if (schedules is List) {
      bool hasUnassignedCyrillicExtendedCGap(
              String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x1c89 && unit <= 0x1c8f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedCyrillicExtendedCGap(
                  description)) {
            unassignedCyrillicExtendedCGapContradiction =
                true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedCyrillicExtendedCGap(value)) {
                unassignedCyrillicExtendedCGapContradiction =
                    true;
              }
            }
          }
        }
      }
    }
    // Siklus205: unassigned Georgian
    // Mtavruli gap (2 Cn
    // U+1CBB-U+1CBC unicodedata 15.0.0
    // luna, tetangga sah U+1CBA Lu/
    // U+1CBD Lu dikecualikan rentang
    // persis; probe AniList nyata segar
    // luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31 kelasTarget=0)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas Cyrillic Extended-C siklus204.
    var unassignedGeorgianMtavruliGapContradiction =
        false;
    if (schedules is List) {
      bool hasUnassignedGeorgianMtavruliGap(
              String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x1cbb && unit <= 0x1cbc);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGeorgianMtavruliGap(
                  description)) {
            unassignedGeorgianMtavruliGapContradiction =
                true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGeorgianMtavruliGap(value)) {
                unassignedGeorgianMtavruliGapContradiction =
                    true;
              }
            }
          }
        }
      }
    }
    // Siklus206 RB3 luna: unassigned
    // gap Cn U+1CC8-U+1CCF (8 titik
    // unicodedata 15.0.0 luna,
    // tetangga sah U+1CC7 Po/
    // U+1CD0 Mn dikecualikan rentang
    // persis; probe AniList nyata segar
    // luna jendela
    // 1798068270..1798673070 p1 50
    // kelasTarget=0 p2 26 kelasTarget=0)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas Georgian Mtavruli
    // siklus205.
    var unassignedGap1cc8Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1cc8(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x1cc8 && unit <= 0x1ccf);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1cc8(description)) {
            unassignedGap1cc8Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1cc8(value)) {
                unassignedGap1cc8Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus207 RB3 luna: unassigned
    // gap Cn U+1CFB-U+1CFF (5 titik
    // unicodedata 15.0.0 luna,
    // tetangga sah U+1CFA Lo/
    // U+1D00 Ll dikecualikan rentang
    // persis; probe AniList nyata segar
    // luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31 kelasTarget=0)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1CC8 siklus206.
    var unassignedGap1cfbContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1cfb(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x1cfb && unit <= 0x1cff);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1cfb(description)) {
            unassignedGap1cfbContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1cfb(value)) {
                unassignedGap1cfbContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus208 RB3 luna: unassigned
    // gap Cn U+1F16-U+1F17 (2 titik
    // unicodedata 15.0.0 luna,
    // tetangga sah U+1F15 Ll/
    // U+1F18 Lu dikecualikan rentang
    // persis; probe AniList nyata segar
    // luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31 kelasTarget=0)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1CFB siklus207.
    var unassignedGap1f16Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1f16(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x1f16 && unit <= 0x1f17);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1f16(description)) {
            unassignedGap1f16Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1f16(value)) {
                unassignedGap1f16Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus209 RB3 luna: unassigned
    // gap Cn U+1F1E-U+1F1F (2 titik
    // unicodedata 15.0.0 luna,
    // tetangga sah U+1F1D Lu/
    // U+1F20 Ll dikecualikan rentang
    // persis; probe AniList nyata segar
    // luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31 kelasTarget=0)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1F16 siklus208.
    var unassignedGap1f1eContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1f1e(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x1f1e && unit <= 0x1f1f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1f1e(description)) {
            unassignedGap1f1eContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1f1e(value)) {
                unassignedGap1f1eContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus210 RB3 luna: unassigned
    // gap Cn U+1F46-U+1F47 (2 titik
    // unicodedata 15.0.0 luna; tetangga
    // sah U+1F45 Ll/U+1F48 Lu
    // dikecualikan rentang persis; probe
    // AniList nyata segar luna jendela
    // 1797984000..1798588800 p1 50
    // kelasTarget=0 p2 31 kelasTarget=0)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1F1E siklus209.
    var unassignedGap1f46Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1f46(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x1f46 && unit <= 0x1f47);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1f46(description)) {
            unassignedGap1f46Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1f46(value)) {
                unassignedGap1f46Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus211 RB3 luna: unassigned
    // gap Cn U+1F4E-U+1F4F (2 titik
    // unicodedata 15.0.0 luna; tetangga
    // sah U+1F4D Lu/U+1F50 Ll
    // dikecualikan rentang persis; probe
    // AniList nyata segar luna jendela
    // 1798070400..1798675200 p1 50
    // kelasTarget=0 p2 26 kelasTarget=0)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1F46 siklus210.
    var unassignedGap1f4eContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1f4e(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x1f4e && unit <= 0x1f4f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1f4e(description)) {
            unassignedGap1f4eContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1f4e(value)) {
                unassignedGap1f4eContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus212 RB3 luna: unassigned
    // gap Cn U+1F58 (1 titik tunggal
    // unicodedata 15.0.0 luna; tetangga
    // sah U+1F57 Ll/U+1F59 Lu
    // dikecualikan rentang persis; probe
    // AniList nyata segar luna jendela
    // 1798070400..1798675200 p1 50
    // kelasTarget=0 p2 26 kelasTarget=0)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1F4E siklus211.
    var unassignedGap1f58Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1f58(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x1f58 && unit <= 0x1f58);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1f58(description)) {
            unassignedGap1f58Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1f58(value)) {
                unassignedGap1f58Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus213 RB3 luna: unassigned
    // gap Cn U+1F5A (1 titik tunggal
    // unicodedata 15.0.0 luna; tetangga
    // sah U+1F59 Lu/U+1F5B Lu
    // dikecualikan rentang persis; probe
    // AniList nyata segar luna jendela
    // geser 1798156800..1798761600
    // p1 50 kelasTarget=0 p2 19
    // kelasTarget=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1F58 siklus212.
    var unassignedGap1f5aContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1f5a(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x1f5a && unit <= 0x1f5a);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1f5a(description)) {
            unassignedGap1f5aContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1f5a(value)) {
                unassignedGap1f5aContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus214 RB3 luna: unassigned
    // gap Cn U+1F5C (1 titik tunggal
    // unicodedata 15.0.0 luna; tetangga
    // sah U+1F5B Lu/U+1F5D Lu
    // dikecualikan rentang persis; probe
    // AniList nyata segar luna jendela
    // geser 1798243200..1798848000
    // p1 50 kelasTarget=0 p2 18
    // kelasTarget=0 total68)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1F5A siklus213.
    var unassignedGap1f5cContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1f5c(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x1f5c && unit <= 0x1f5c);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1f5c(description)) {
            unassignedGap1f5cContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1f5c(value)) {
                unassignedGap1f5cContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus215 RB3 luna: unassigned
    // gap Cn U+1F5E (1 titik tunggal
    // unicodedata 15.0.0 luna; tetangga
    // sah U+1F5D Lu/U+1F5F Lu
    // dikecualikan rentang persis; probe
    // AniList nyata segar luna jendela
    // geser 1798329600..1798934400
    // p1 50 kelasTarget=0 p2 12
    // kelasTarget=0 total62)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1F5C siklus214.
    var unassignedGap1f5eContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1f5e(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x1f5e && unit <= 0x1f5e);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1f5e(description)) {
            unassignedGap1f5eContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1f5e(value)) {
                unassignedGap1f5eContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus216 RB3 luna: unassigned
    // gap Cn U+1F7E-U+1F7F (2 titik
    // berurutan unicodedata 15.0.0 luna;
    // tetangga sah U+1F7D Ll/U+1F80 Ll
    // dikecualikan rentang persis; probe
    // AniList nyata segar luna jendela
    // geser 1798416000..1799020800
    // p1 50 kelasTarget=0 p2 4
    // kelasTarget=0 total54)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1F5E siklus215.
    var unassignedGap1f7eContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1f7e(String value) =>
          value.codeUnits.any((unit) =>
              unit >= 0x1f7e && unit <= 0x1f7f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1f7e(description)) {
            unassignedGap1f7eContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1f7e(value)) {
                unassignedGap1f7eContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus217 RB3 luna: unassigned
    // gap Cn U+1FB5 (tunggal
    // unicodedata 15.0.0 luna;
    // tetangga sah U+1FB4 Ll/U+1FB6 Ll
    // dikecualikan rentang persis; probe
    // AniList nyata segar luna jendela
    // geser 1798502400..1799107200
    // p1 50 kelas1FB5=0 p2 5
    // kelas1FB5=0 total55)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1F7E siklus216.
    var unassignedGap1fb5Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1fb5(String value) =>
          value.codeUnits.any((unit) => unit == 0x1fb5);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1fb5(description)) {
            unassignedGap1fb5Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1fb5(value)) {
                unassignedGap1fb5Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus218 RB3 luna: unassigned
    // gap Cn U+1FC5 (tunggal
    // unicodedata 15.0.0 luna;
    // tetangga sah U+1FC4 Ll/U+1FC6 Ll
    // dikecualikan rentang persis; probe
    // AniList nyata segar luna jendela
    // 1798079765..1798684565
    // p1 50 kelas1FC5=0 p2 27
    // kelas1FC5=0 total77)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1FB5 siklus217.
    var unassignedGap1fc5Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1fc5(String value) =>
          value.codeUnits.any((unit) => unit == 0x1fc5);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1fc5(description)) {
            unassignedGap1fc5Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1fc5(value)) {
                unassignedGap1fc5Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus219 RB3 luna: unassigned
    // gap Cn U+1FD4-U+1FD5 (2 titik
    // berurutan unicodedata 15.0.0 luna;
    // tetangga sah U+1FD3 Ll/U+1FD6 Ll
    // dikecualikan rentang persis; probe
    // AniList nyata segar luna jendela
    // 1798080499..1798685299
    // p1 50 kelas1FD4=0 kelas1FD5=0
    // p2 27 kelasTarget=0 total77)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1FC5 siklus218.
    var unassignedGap1fd4Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1fd4(String value) =>
          value.codeUnits.any(
              (unit) => unit == 0x1fd4 || unit == 0x1fd5);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1fd4(description)) {
            unassignedGap1fd4Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1fd4(value)) {
                unassignedGap1fd4Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus220 RB3 luna: unassigned
    // gap Cn U+1FDC (1 titik
    // unicodedata 15.0.0 luna;
    // tetangga sah U+1FDB Lu/U+1FDD Sk
    // dikecualikan persis; probe
    // AniList nyata segar luna jendela
    // 1798070400..1798675200
    // p1 50 kelas1FDC=0
    // p2 26 kelas1FDC=0 total76)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1FD4 siklus219.
    var unassignedGap1fdcContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1fdc(String value) =>
          value.codeUnits.any((unit) => unit == 0x1fdc);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1fdc(description)) {
            unassignedGap1fdcContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1fdc(value)) {
                unassignedGap1fdcContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus221 RB3 luna: unassigned
    // gap Cn U+1FF0-U+1FF1 (2 titik
    // unicodedata 15.0.0 luna;
    // tetangga sah U+1FEF Sk/U+1FF2 Ll
    // dikecualikan persis; probe
    // AniList nyata segar luna jendela
    // 1798082365..1798687165
    // p1 50 kelas1FF0=0 kelas1FF1=0
    // p2 28 kelas1FF0=0 kelas1FF1=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1FDC siklus220.
    var unassignedGap1ff0Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1ff0(String value) =>
          value.codeUnits.any(
              (unit) => unit == 0x1ff0 || unit == 0x1ff1);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1ff0(description)) {
            unassignedGap1ff0Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1ff0(value)) {
                unassignedGap1ff0Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus222 RB3 luna: unassigned
    // gap Cn U+1FF5 (1 titik
    // unicodedata 15.0.0 luna;
    // tetangga sah U+1FF4 Ll/U+1FF6 Ll
    // dikecualikan persis; probe
    // AniList nyata segar luna jendela
    // 1798083452..1798688252
    // p1 50 kelas1FF5=0
    // p2 28 kelas1FF5=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1FF0 siklus221.
    var unassignedGap1ff5Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1ff5(String value) =>
          value.codeUnits.any((unit) => unit == 0x1ff5);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1ff5(description)) {
            unassignedGap1ff5Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1ff5(value)) {
                unassignedGap1ff5Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus223 RB3 luna: unassigned
    // gap Cn U+1FFF (1 titik
    // unicodedata 15.0.0 luna;
    // tetangga sah U+1FFE Sk/U+2000 Zs
    // dikecualikan persis; probe
    // AniList nyata segar luna jendela
    // 1798084612..1798689412
    // p1 50 kelas1fff=0
    // p2 28 kelas1fff=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa partial;
    // entri utuh, partial fail-closed
    // saja sekelas gap U+1FF5 siklus222.
    var unassignedGap1fffContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap1fff(String value) =>
          value.codeUnits.any((unit) => unit == 0x1fff);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap1fff(description)) {
            unassignedGap1fffContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap1fff(value)) {
                unassignedGap1fffContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus224 RB3 luna: unassigned
    // gap Cn U+2072 (unicodedata
    // 15.0.0 luna; U+2065 sudah
    // tuntas siklus150, tetangga
    // U+2064/U+2066 Cf pemicu partial
    // kelas lain; tetangga sah
    // U+2071 Lm/U+2074 No
    // dikecualikan persis, U+2073 Cn
    // berikutnya belum dinilai; probe
    // AniList nyata segar luna jendela
    // 1798085572..1798690372
    // p1 50 kelas2072=0 kelas2065=0
    // p2 28 kelas2072=0 kelas2065=0
    // total78) di title romaji/
    // english/description non-adult
    // tampil mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+1FFF siklus223.
    var unassignedGap2072Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2072(String value) =>
          value.codeUnits.any((unit) => unit == 0x2072);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2072(description)) {
            unassignedGap2072Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2072(value)) {
                unassignedGap2072Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus225 RB3 luna: unassigned
    // gap Cn U+2073 (unicodedata
    // 15.0.0 luna; grep implementasi
    // 2073 nol sebelum kode hanya
    // komentar residual siklus224;
    // tetangga U+2072 Cn gap
    // siklus224 pemicu partial kelas
    // sendiri, U+2074 No sah
    // dikecualikan persis, Cn
    // berikutnya U+208F belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798086318..1798691118
    // p1 50 kelas2073=0
    // p2 28 kelas2073=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2072 siklus224.
    var unassignedGap2073Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2073(String value) =>
          value.codeUnits.any((unit) => unit == 0x2073);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2073(description)) {
            unassignedGap2073Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2073(value)) {
                unassignedGap2073Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus226 RB3 luna: unassigned
    // gap Cn U+208F (unicodedata luna;
    // grep implementasi 208F nol
    // sebelum kode hanya komentar
    // residual siklus225; tetangga
    // U+208E Pe/U+2090 Lm sah
    // dikecualikan persis, Cn
    // berikutnya U+209D belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798087158..1798691958
    // p1 50 kelas208F=0
    // p2 28 kelas208F=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2073 siklus225.
    var unassignedGap208fContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap208f(String value) =>
          value.codeUnits.any((unit) => unit == 0x208f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap208f(description)) {
            unassignedGap208fContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap208f(value)) {
                unassignedGap208fContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus227 RB3 luna: unassigned
    // gap Cn U+209D (unicodedata luna;
    // grep implementasi 209D nol
    // sebelum kode hanya komentar
    // residual siklus226; tetangga
    // U+209C Lm sah dikecualikan
    // persis, Cn berikutnya
    // U+209E belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798088087..1798692887
    // p1 50 kelas209D=0
    // p2 28 kelas209D=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+208F siklus226.
    var unassignedGap209dContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap209d(String value) =>
          value.codeUnits.any((unit) => unit == 0x209d);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap209d(description)) {
            unassignedGap209dContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap209d(value)) {
                unassignedGap209dContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus228 RB3 luna: unassigned
    // gap Cn U+209E (unicodedata luna;
    // grep implementasi 209E nol
    // sebelum kode hanya komentar
    // residual siklus227; tetangga
    // U+209D Cn sudah siklus227,
    // Cn berikutnya
    // U+209F belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798089202..1798694002
    // p1 50 kelas209E=0
    // p2 28 kelas209E=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+209D siklus227.
    var unassignedGap209eContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap209e(String value) =>
          value.codeUnits.any((unit) => unit == 0x209e);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap209e(description)) {
            unassignedGap209eContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap209e(value)) {
                unassignedGap209eContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus229 RB3 luna: unassigned
    // gap Cn U+209F (unicodedata luna;
    // grep implementasi 209F nol
    // sebelum kode hanya komentar
    // residual siklus228; tetangga
    // U+209E Cn sudah siklus228,
    // Cn berikutnya
    // U+20A0 Sc sah, Cn bebas
    // berikutnya U+20C1 belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798090603..1798695403
    // p1 50 kelas209F=0
    // p2 28 kelas209F=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+209E siklus228.
    var unassignedGap209fContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap209f(String value) =>
          value.codeUnits.any((unit) => unit == 0x209f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap209f(description)) {
            unassignedGap209fContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap209f(value)) {
                unassignedGap209fContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus230 RB3 luna: unassigned
    // gap Cn U+20C1 (unicodedata luna;
    // grep implementasi 20C1 nol
    // sebelum kode hanya komentar
    // residual siklus229; tetangga
    // U+20C0 Sc sah, Cn bebas
    // berikutnya U+20C2 belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798092341..1798697141
    // p1 50 kelas20C1=0
    // p2 28 kelas20C1=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20C1 siklus229.
    var unassignedGap20c1Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20c1(String value) =>
          value.codeUnits.any((unit) => unit == 0x20c1);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20c1(description)) {
            unassignedGap20c1Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20c1(value)) {
                unassignedGap20c1Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus231 RB3 luna: unassigned
    // gap Cn U+20C2 (unicodedata luna;
    // grep implementasi 20C2 nol
    // sebelum kode hanya komentar
    // residual siklus230; tetangga
    // U+20C1 Cn sudah siklus230,
    // Cn bebas berikutnya
    // U+20C3 belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798094599..1798699399
    // p1 50 kelas20C2=0
    // p2 28 kelas20C2=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20C1 siklus230.
    var unassignedGap20c2Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20c2(String value) =>
          value.codeUnits.any((unit) => unit == 0x20c2);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20c2(description)) {
            unassignedGap20c2Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20c2(value)) {
                unassignedGap20c2Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus232 RB3 luna: unassigned
    // gap Cn U+20C3 (unicodedata luna;
    // grep implementasi 20C3 nol
    // sebelum kode hanya komentar
    // residual siklus231; tetangga
    // U+20C2 Cn sudah siklus231,
    // Cn bebas berikutnya
    // U+20C4 belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798070400..1798675200
    // p1 50 kelas20C3=0
    // p2 26 kelas20C3=0 total76)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20C2 siklus231.
    var unassignedGap20c3Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20c3(String value) =>
          value.codeUnits.any((unit) => unit == 0x20c3);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20c3(description)) {
            unassignedGap20c3Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20c3(value)) {
                unassignedGap20c3Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus233 RB3 luna: unassigned
    // gap Cn U+20C4 (unicodedata luna;
    // grep implementasi 20C4 nol
    // sebelum kode hanya komentar
    // residual siklus232; tetangga
    // U+20C3 Cn sudah siklus232,
    // Cn bebas berikutnya
    // U+20C5 belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798070400..1798675200
    // p1 50 kelas20C4=0
    // p2 26 kelas20C4=0 total76)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20C3 siklus232.
    var unassignedGap20c4Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20c4(String value) =>
          value.codeUnits.any((unit) => unit == 0x20c4);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20c4(description)) {
            unassignedGap20c4Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20c4(value)) {
                unassignedGap20c4Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus234 RB3 luna: unassigned
    // gap Cn U+20C5 (unicodedata luna;
    // grep implementasi 20C5 nol
    // sebelum kode hanya komentar
    // residual siklus233; tetangga
    // U+20C4 Cn sudah siklus233,
    // Cn bebas berikutnya
    // U+20C6 belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798070400..1798675200
    // p1 50 kelas20C5=0
    // p2 26 kelas20C5=0 total76)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20C4 siklus233.
    var unassignedGap20c5Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20c5(String value) =>
          value.codeUnits.any((unit) => unit == 0x20c5);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20c5(description)) {
            unassignedGap20c5Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20c5(value)) {
                unassignedGap20c5Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus235 RB3 luna: unassigned
    // gap Cn U+20C6 (unicodedata luna;
    // grep implementasi 20C6 nol
    // sebelum kode hanya komentar
    // residual siklus234; tetangga
    // U+20C5 Cn sudah siklus234,
    // Cn bebas berikutnya
    // U+20C7 belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798070400..1798675200
    // p1 50 kelas20C6=0
    // p2 26 kelas20C6=0 total76)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20C5 siklus234.
    var unassignedGap20c6Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20c6(String value) =>
          value.codeUnits.any((unit) => unit == 0x20c6);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20c6(description)) {
            unassignedGap20c6Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20c6(value)) {
                unassignedGap20c6Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus236 RB3 luna: unassigned
    // gap Cn U+20C7 (unicodedata luna;
    // grep implementasi 20C7 nol
    // sebelum kode hanya komentar
    // residual siklus235; tetangga
    // U+20C6 Cn sudah siklus235,
    // Cn bebas berikutnya
    // U+20C8 belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798070400..1798675200
    // p1 50 kelas20C7=0
    // p2 26 kelas20C7=0 total76)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20C6 siklus235.
    var unassignedGap20c7Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20c7(String value) =>
          value.codeUnits.any((unit) => unit == 0x20c7);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20c7(description)) {
            unassignedGap20c7Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20c7(value)) {
                unassignedGap20c7Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus237 RB3 luna: unassigned
    // gap Cn U+20C8 (unicodedata luna;
    // grep implementasi 20C8 nol
    // sebelum kode hanya komentar
    // residual siklus236; tetangga
    // U+20C7 Cn sudah siklus236,
    // Cn bebas berikutnya
    // U+20C9 belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798070400..1798675200
    // p1 50 kelas20C8=0
    // p2 26 kelas20C8=0 total76)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20C7 siklus236.
    var unassignedGap20c8Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20c8(String value) =>
          value.codeUnits.any((unit) => unit == 0x20c8);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20c8(description)) {
            unassignedGap20c8Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20c8(value)) {
                unassignedGap20c8Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus238 RB3 luna: unassigned
    // gap Cn U+20C9 (unicodedata luna;
    // grep implementasi 20C9 nol
    // sebelum kode hanya komentar
    // residual siklus237; tetangga
    // U+20C8 Cn sudah siklus237,
    // Cn bebas berikutnya
    // U+20CA belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798102127..1798706927
    // p1 50 kelas20C9=0
    // p2 28 kelas20C9=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20C8 siklus237.
    var unassignedGap20c9Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20c9(String value) =>
          value.codeUnits.any((unit) => unit == 0x20c9);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20c9(description)) {
            unassignedGap20c9Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20c9(value)) {
                unassignedGap20c9Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus239 RB3 luna: unassigned
    // gap Cn U+20CA (unicodedata luna;
    // grep implementasi 20CA nol
    // sebelum kode hanya komentar
    // residual siklus238; tetangga
    // U+20C9 Cn sudah siklus238,
    // Cn bebas berikutnya
    // U+20CB belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798103291..1798708091
    // p1 50 kelas20CA=0
    // p2 28 kelas20CA=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20C9 siklus238.
    var unassignedGap20caContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20ca(String value) =>
          value.codeUnits.any((unit) => unit == 0x20ca);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20ca(description)) {
            unassignedGap20caContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20ca(value)) {
                unassignedGap20caContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus240 RB3 luna: unassigned
    // gap Cn U+20CB (unicodedata luna;
    // grep implementasi 20CB nol
    // sebelum kode hanya komentar
    // residual siklus239; tetangga
    // U+20CA Cn sudah siklus239,
    // Cn bebas berikutnya
    // U+20CC belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798104378..1798709178
    // p1 50 kelas20CB=0
    // p2 28 kelas20CB=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20CA siklus239.
    var unassignedGap20cbContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20cb(String value) =>
          value.codeUnits.any((unit) => unit == 0x20cb);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20cb(description)) {
            unassignedGap20cbContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20cb(value)) {
                unassignedGap20cbContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus241 RB3 luna: unassigned
    // gap Cn U+20CC (unicodedata luna;
    // grep implementasi 20CC nol
    // sebelum kode hanya komentar
    // residual siklus240; tetangga
    // U+20CB Cn sudah siklus240,
    // Cn bebas berikutnya
    // U+20CD belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798105784..1798710584
    // p1 50 kelas20CC=0
    // p2 28 kelas20CC=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20CB siklus240.
    var unassignedGap20ccContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20cc(String value) =>
          value.codeUnits.any((unit) => unit == 0x20cc);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20cc(description)) {
            unassignedGap20ccContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20cc(value)) {
                unassignedGap20ccContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus242 RB3 luna: unassigned
    // gap Cn U+20CD (unicodedata luna;
    // grep implementasi 20CD nol
    // sebelum kode hanya komentar
    // residual siklus241; tetangga
    // U+20CC Cn sudah siklus241,
    // Cn bebas berikutnya
    // U+20CE belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798106818..1798711618
    // p1 50 kelas20CD=0
    // p2 28 kelas20CD=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20CC siklus241.
    var unassignedGap20cdContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20cd(String value) =>
          value.codeUnits.any((unit) => unit == 0x20cd);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20cd(description)) {
            unassignedGap20cdContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20cd(value)) {
                unassignedGap20cdContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus243 RB3 luna: unassigned
    // gap Cn U+20CE (unicodedata luna;
    // grep implementasi 20CE nol
    // sebelum kode hanya komentar
    // residual siklus242; tetangga
    // U+20CD Cn sudah siklus242,
    // Cn bebas berikutnya
    // U+20CF belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798108278..1798713078
    // p1 50 kelas20CE=0
    // p2 28 kelas20CE=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20CD siklus242.
    var unassignedGap20ceContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20ce(String value) =>
          value.codeUnits.any((unit) => unit == 0x20ce);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20ce(description)) {
            unassignedGap20ceContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20ce(value)) {
                unassignedGap20ceContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus244 RB3 luna: unassigned
    // gap Cn U+20CF (unicodedata luna;
    // grep implementasi 20CF nol
    // sebelum kode hanya komentar
    // residual siklus243; tetangga
    // U+20CE Cn sudah siklus243,
    // Cn bebas berikutnya
    // U+20F1 belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798109148..1798713948
    // p1 50 kelas20CF=0
    // p2 28 kelas20CF=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20CD siklus243.
    var unassignedGap20cfContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20cf(String value) =>
          value.codeUnits.any((unit) => unit == 0x20cf);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20cf(description)) {
            unassignedGap20cfContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20cf(value)) {
                unassignedGap20cfContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus245 RB3 luna: unassigned
    // gap Cn U+20F1 (unicodedata luna;
    // grep implementasi 20F1 nol
    // sebelum kode hanya komentar
    // residual siklus244; tetangga
    // U+20F0 Mn, U+20CF Cn sudah
    // siklus244, Cn bebas berikutnya
    // U+20F2 belum dinilai;
    // probe AniList nyata
    // segar luna jendela
    // 1798110372..1798715172
    // p1 50 kelas20F1=0
    // p2 28 kelas20F1=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20CF siklus244.
    var unassignedGap20f1Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20f1(String value) =>
          value.codeUnits.any((unit) => unit == 0x20f1);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20f1(description)) {
            unassignedGap20f1Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20f1(value)) {
                unassignedGap20f1Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus246 RB3 luna: unassigned
    // gap Cn U+20F2 (unicodedata luna;
    // grep implementasi 20F2 nol
    // sebelum kode hanya komentar
    // residual siklus245; tetangga
    // U+20F1 Cn sudah siklus245, Cn
    // bebas berikutnya U+20F3 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798111851..1798716651
    // p1 50 kelas20F2=0
    // p2 28 kelas20F2=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20F2 siklus246.
    var unassignedGap20f2Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20f2(String value) =>
          value.codeUnits.any((unit) => unit == 0x20f2);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20f2(description)) {
            unassignedGap20f2Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20f2(value)) {
                unassignedGap20f2Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus247 RB3 luna: unassigned
    // gap Cn U+20F3 (unicodedata luna;
    // grep implementasi 20F3 nol
    // sebelum kode hanya komentar
    // residual siklus246; tetangga
    // U+20F2 Cn sudah siklus246, Cn
    // bebas berikutnya U+20F4 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798113033..1798717833
    // p1 50 kelas20F3=0
    // p2 28 kelas20F3=0 total78)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20F2 siklus246.
    var unassignedGap20f3Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20f3(String value) =>
          value.codeUnits.any((unit) => unit == 0x20f3);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20f3(description)) {
            unassignedGap20f3Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20f3(value)) {
                unassignedGap20f3Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus248 RB3 luna: unassigned
    // gap Cn U+20F4 (unicodedata luna;
    // grep implementasi 20F4 nol
    // sebelum kode hanya komentar
    // residual siklus247; tetangga
    // U+20F3 Cn sudah siklus247, Cn
    // bebas berikutnya U+20F5 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798114203..1798719003
    // p1 50 kelas20F4=0
    // p2 29 kelas20F4=0 total79)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20F3 siklus247.
    var unassignedGap20f4Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20f4(String value) =>
          value.codeUnits.any((unit) => unit == 0x20f4);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20f4(description)) {
            unassignedGap20f4Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20f4(value)) {
                unassignedGap20f4Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus249 RB3 luna: unassigned
    // gap Cn U+20F5 (unicodedata luna;
    // grep implementasi 20F5 nol
    // sebelum kode hanya komentar
    // residual siklus248; tetangga
    // U+20F4 Cn sudah siklus248, Cn
    // bebas berikutnya U+20F6 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798115095..1798719895
    // p1 50 kelas20F5=0
    // p2 29 kelas20F5=0 total79)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20F4 siklus248.
    var unassignedGap20f5Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20f5(String value) =>
          value.codeUnits.any((unit) => unit == 0x20f5);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20f5(description)) {
            unassignedGap20f5Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20f5(value)) {
                unassignedGap20f5Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus250 RB3 luna: unassigned
    // gap Cn U+20F6 (unicodedata luna;
    // grep implementasi 20F6 nol
    // sebelum kode hanya komentar
    // residual siklus249; tetangga
    // U+20F5 Cn sudah siklus249, Cn
    // bebas berikutnya U+20F7 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1797510899..1798720499
    // p1 50 kelas20F6=0
    // p2 50 kelas20F6=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20F5 siklus249.
    var unassignedGap20f6Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20f6(String value) =>
          value.codeUnits.any((unit) => unit == 0x20f6);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20f6(description)) {
            unassignedGap20f6Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20f6(value)) {
                unassignedGap20f6Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus251 RB3 luna: unassigned
    // gap Cn U+20F7 (unicodedata luna;
    // grep implementasi 20F7 nol
    // sebelum kode hanya komentar
    // residual siklus250; tetangga
    // U+20F6 Cn sudah siklus250, Cn
    // bebas berikutnya U+20F8 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798110000..1799320000
    // p1 50 kelas20F7=0
    // p2 50 kelas20F7=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20F6 siklus250.
    var unassignedGap20f7Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20f7(String value) =>
          value.codeUnits.any((unit) => unit == 0x20f7);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20f7(description)) {
            unassignedGap20f7Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20f7(value)) {
                unassignedGap20f7Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus252 RB3 luna: unassigned
    // gap Cn U+20F8 (unicodedata luna;
    // grep implementasi 20F8 nol
    // sebelum kode hanya komentar
    // residual siklus251; tetangga
    // U+20F7 Cn sudah siklus251, Cn
    // bebas berikutnya U+20F9 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798117132..1799326732
    // p1 50 kelas20F8=0
    // p2 50 kelas20F8=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20F7 siklus251.
    var unassignedGap20f8Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20f8(String value) =>
          value.codeUnits.any((unit) => unit == 0x20f8);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20f8(description)) {
            unassignedGap20f8Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20f8(value)) {
                unassignedGap20f8Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus253 RB3 luna: unassigned
    // gap Cn U+20F9 (unicodedata luna;
    // grep implementasi 20F9 nol
    // sebelum kode hanya komentar
    // residual siklus252; tetangga
    // U+20F8 Cn sudah siklus252, Cn
    // bebas berikutnya U+20FA belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798117774..1799327374
    // p1 50 kelas20F9=0
    // p2 50 kelas20F9=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20F8 siklus252.
    var unassignedGap20f9Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20f9(String value) =>
          value.codeUnits.any((unit) => unit == 0x20f9);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20f9(description)) {
            unassignedGap20f9Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20f9(value)) {
                unassignedGap20f9Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus254 RB3 luna: unassigned
    // gap Cn U+20FA (unicodedata luna;
    // grep implementasi 20FA nol
    // sebelum kode hanya komentar
    // residual siklus253; tetangga
    // U+20F9 Cn sudah siklus253, Cn
    // bebas berikutnya U+20FB belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798118477..1799328077
    // p1 50 kelas20FA=0
    // p2 50 kelas20FA=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20F9 siklus253.
    var unassignedGap20faContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20fa(String value) =>
          value.codeUnits.any((unit) => unit == 0x20fa);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20fa(description)) {
            unassignedGap20faContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20fa(value)) {
                unassignedGap20faContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus255 RB3 luna: unassigned
    // gap Cn U+20FB (unicodedata luna;
    // grep implementasi 20FB nol
    // sebelum kode hanya komentar
    // residual siklus254; tetangga
    // U+20FA Cn sudah siklus254, Cn
    // bebas berikutnya U+20FC belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798119356..1799328956
    // p1 50 kelas20FB=0
    // p2 50 kelas20FB=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20FA siklus254.
    var unassignedGap20fbContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20fb(String value) =>
          value.codeUnits.any((unit) => unit == 0x20fb);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20fb(description)) {
            unassignedGap20fbContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20fb(value)) {
                unassignedGap20fbContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus256 RB3 luna: unassigned
    // gap Cn U+20FC (unicodedata luna;
    // grep implementasi 20FC nol
    // sebelum kode hanya komentar
    // residual siklus255; tetangga
    // U+20FB Cn sudah siklus255, Cn
    // bebas berikutnya U+20FD belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798119989..1799329589
    // p1 50 kelas20FC=0
    // p2 50 kelas20FC=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20FB siklus255.
    var unassignedGap20fcContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20fc(String value) =>
          value.codeUnits.any((unit) => unit == 0x20fc);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20fc(description)) {
            unassignedGap20fcContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20fc(value)) {
                unassignedGap20fcContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus257 RB3 luna: unassigned
    // gap Cn U+20FD (unicodedata luna;
    // grep implementasi 20FD nol
    // sebelum kode hanya komentar
    // residual siklus256; tetangga
    // U+20FC Cn sudah siklus256, Cn
    // bebas berikutnya U+20FE belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798121255..1799330855
    // p1 50 kelas20FD=0
    // p2 50 kelas20FD=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20FC siklus256.
    var unassignedGap20fdContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20fd(String value) =>
          value.codeUnits.any((unit) => unit == 0x20fd);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20fd(description)) {
            unassignedGap20fdContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20fd(value)) {
                unassignedGap20fdContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus258 RB3 luna: unassigned
    // gap Cn U+20FE (unicodedata luna;
    // grep implementasi 20FE nol
    // sebelum kode hanya komentar
    // residual siklus257; tetangga
    // U+20FD Cn sudah siklus257, Cn
    // bebas berikutnya U+20FF belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798122293..1799331893
    // p1 50 kelas20FE=0
    // p2 50 kelas20FE=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20FD siklus257.
    var unassignedGap20feContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20fe(String value) =>
          value.codeUnits.any((unit) => unit == 0x20fe);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20fe(description)) {
            unassignedGap20feContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20fe(value)) {
                unassignedGap20feContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus259 RB3 luna: unassigned
    // gap Cn U+20FF (unicodedata luna;
    // grep implementasi 20FF nol
    // sebelum kode hanya komentar
    // residual siklus258; tetangga
    // U+20FE Cn sudah siklus258, Cn
    // bebas berikutnya U+218C belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798036855..1799246455
    // p1 50 kelas20FF=0
    // p2 50 kelas20FF=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20FE siklus258.
    var unassignedGap20ffContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap20ff(String value) =>
          value.codeUnits.any((unit) => unit == 0x20ff);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap20ff(description)) {
            unassignedGap20ffContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap20ff(value)) {
                unassignedGap20ffContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus260 RB3 luna: unassigned
    // gap Cn U+218C (unicodedata luna;
    // grep implementasi 218C nol
    // sebelum kode hanya komentar
    // residual siklus259; tetangga
    // U+20FF Cn sudah siklus259, Cn
    // bebas berikutnya U+218D belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798124708..1799334308
    // p1 50 kelas218C=0
    // p2 50 kelas218C=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+20FF siklus259.
    var unassignedGap218cContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap218c(String value) =>
          value.codeUnits.any((unit) => unit == 0x218c);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap218c(description)) {
            unassignedGap218cContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap218c(value)) {
                unassignedGap218cContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus261 RB3 luna: unassigned
    // gap Cn U+218D (unicodedata luna;
    // grep implementasi 218D nol
    // sebelum kode hanya komentar
    // residual siklus260; tetangga
    // U+218C Cn sudah siklus260, Cn
    // bebas berikutnya U+218E belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798039209..1799248809
    // p1 50 kelas218D=0
    // p2 50 kelas218D=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+218C siklus260.
    var unassignedGap218dContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap218d(String value) =>
          value.codeUnits.any((unit) => unit == 0x218d);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap218d(description)) {
            unassignedGap218dContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap218d(value)) {
                unassignedGap218dContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus262 RB3 luna: unassigned
    // gap Cn U+218E (unicodedata luna;
    // grep implementasi 218E nol
    // sebelum kode hanya komentar
    // residual siklus261; tetangga
    // U+218D Cn sudah siklus261, Cn
    // bebas berikutnya U+218F belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798126965..1799336565
    // p1 50 kelas218E=0
    // p2 50 kelas218E=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+218D siklus261.
    var unassignedGap218eContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap218e(String value) =>
          value.codeUnits.any((unit) => unit == 0x218e);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap218e(description)) {
            unassignedGap218eContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap218e(value)) {
                unassignedGap218eContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus263 RB3 luna: unassigned
    // gap Cn U+218F (unicodedata luna;
    // grep implementasi 218E nol
    // sebelum kode hanya komentar
    // residual siklus262; tetangga
    // U+218E Cn sudah siklus262, Cn
    // bebas berikutnya U+2427 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798127988..1799337588
    // p1 50 kelas218F=0
    // p2 50 kelas218F=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+218E siklus262.
    var unassignedGap218fContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap218f(String value) =>
          value.codeUnits.any((unit) => unit == 0x218f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap218f(description)) {
            unassignedGap218fContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap218f(value)) {
                unassignedGap218fContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus264 RB3 luna: unassigned
    // gap Cn U+2427 (unicodedata luna;
    // grep implementasi 2427 nol
    // sebelum kode hanya komentar
    // residual siklus263; tetangga
    // U+2426 So sah, Cn bebas
    // berikutnya U+2428 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798128820..1799338420
    // p1 50 kelas2427=0
    // p2 50 kelas2427=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+218F siklus263.
    var unassignedGap2427Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2427(String value) =>
          value.codeUnits.any((unit) => unit == 0x2427);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2427(description)) {
            unassignedGap2427Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2427(value)) {
                unassignedGap2427Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus265 RB3 luna: unassigned
    // gap Cn U+2428 (unicodedata luna;
    // grep implementasi 2428 nol
    // sebelum kode hanya komentar
    // residual siklus264; tetangga
    // U+2426 So sah/U+2427 Cn sudah siklus264, Cn bebas
    // berikutnya U+2429 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798129685..1799339285
    // p1 50 kelas2428=0
    // p2 50 kelas2428=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2427 siklus264.
    var unassignedGap2428Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2428(String value) =>
          value.codeUnits.any((unit) => unit == 0x2428);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2428(description)) {
            unassignedGap2428Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2428(value)) {
                unassignedGap2428Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus266 RB3 luna: unassigned
    // gap Cn U+2429 (unicodedata luna;
    // grep implementasi 2429 nol
    // sebelum kode hanya komentar
    // residual siklus265; tetangga
    // U+2426 So sah/U+2427-U+2428 Cn sudah siklus264-265, Cn bebas
    // berikutnya U+242A belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798131174..1799340774
    // p1 50 kelas2429=0
    // p2 50 kelas2429=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2428 siklus265.
    var unassignedGap2429Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2429(String value) =>
          value.codeUnits.any((unit) => unit == 0x2429);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2429(description)) {
            unassignedGap2429Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2429(value)) {
                unassignedGap2429Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus267 RB3 luna: unassigned
    // gap Cn U+242a (unicodedata luna;
    // grep implementasi 242a nol
    // sebelum kode hanya komentar
    // residual siklus266; tetangga
    // U+2426 So sah/U+2427-U+2429 Cn sudah siklus264-266, Cn bebas
    // berikutnya U+242B belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798132466..1799342066
    // p1 50 kelas242a=0
    // p2 50 kelas242a=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+242a siklus266.
    var unassignedGap242aContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap242a(String value) =>
          value.codeUnits.any((unit) => unit == 0x242a);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap242a(description)) {
            unassignedGap242aContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap242a(value)) {
                unassignedGap242aContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus288 RB3 luna: unassigned
    // gap Cn U+243F (unicodedata luna;
    // grep implementasi 243f nol
    // sebelum kode hanya komentar
    // residual siklus287; tetangga
    // U+2426 So sah/U+2427-U+243E Cn sudah siklus264-287, So sah
    // berikutnya U+2440 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798159489..1798764289
    // p1 50 kelas243F=0
    // p2 19 kelas243F=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+243E siklus287.
    var unassignedGap243fContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap243f(String value) =>
          value.codeUnits.any((unit) => unit == 0x243F);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap243f(description)) {
            unassignedGap243fContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap243f(value)) {
                unassignedGap243fContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus294 RB3 luna: unassigned
    // gap Cn U+244F (unicodedata
    // 15.0.0 luna; grep implementasi
    // 244f hanya komentar residual;
    // tetangga U+244B/U+244C/U+244D/U+244E
    // Cn tertutup siklus290/291/292/293,
    // U+2460 digit No sah, Cn berikutnya
    // U+2450 belum dinilai; probe
    // basis293 pin294 RED_EXIT=1
    // partial=false kontrol
    // 2440/244A/2460 partial=false
    // adult partial=false) di title
    // romaji/english/description
    // non-adult tampil mentah glyph
    // hilang tanpa partial; entri
    // utuh, partial fail-closed saja.
    var unassignedGap244fContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap244f(String value) =>
          value.codeUnits.any((unit) => unit == 0x244F);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap244f(description)) {
            unassignedGap244fContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap244f(value)) {
                unassignedGap244fContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus293 RB3 luna: unassigned
    // gap Cn U+244E (unicodedata
    // 15.0.0 luna; grep implementasi
    // 244e hanya komentar residual;
    // tetangga U+244B/U+244C/U+244D Cn
    // tertutup siklus290/291/292, U+2460
    // digit No sah, Cn berikutnya
    // U+244F belum dinilai; probe
    // basis292 pin293 partial=false
    // kontrol 2440/244A/2460
    // partial=false adult len1
    // partial=false; probe basis292
    // pin293 RED_EXIT=1
    // partial=false kontrol
    // 2440/244A/2460 partial=false
    // adult partial=false
    // kelas244E=0) di title
    // romaji/english/description
    // non-adult tampil mentah glyph
    // hilang tanpa partial; entri
    // utuh, partial fail-closed saja.
    var unassignedGap244eContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap244e(String value) =>
          value.codeUnits.any((unit) => unit == 0x244E);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap244e(description)) {
            unassignedGap244eContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap244e(value)) {
                unassignedGap244eContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus292 RB3 luna: unassigned
    // gap Cn U+244D (unicodedata
    // 15.0.0 luna; grep implementasi
    // 244d hanya komentar residual;
    // tetangga U+244B/U+244C Cn
    // tertutup siklus290/291, U+2460
    // digit No sah, Cn berikutnya
    // U+244E belum dinilai; probe
    // basis291 pin292 partial=false
    // kontrol 2440/244A/2460
    // partial=false adult len1
    // partial=false; AniList nyata
    // segar jendela
    // 1798156800..1798761600 p1 50
    // hasNext true p2 19 hasNext
    // false total69 non-adult
    // kelas244D=0) di title
    // romaji/english/description
    // non-adult tampil mentah glyph
    // hilang tanpa partial; entri
    // utuh, partial fail-closed saja.
    var unassignedGap244dContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap244d(String value) =>
          value.codeUnits.any((unit) => unit == 0x244D);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap244d(description)) {
            unassignedGap244dContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap244d(value)) {
                unassignedGap244dContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus291 RB3 luna: unassigned
    // gap Cn U+244C (unicodedata
    // 15.0.0 luna; grep implementasi
    // 244c hanya komentar residual;
    // tetangga U+244B Cn tertutup
    // siklus290, U+2460 circled
    // digit No sah, Cn berikutnya
    // U+244D belum dinilai; probe
    // basis290 pin291 partial=false
    // kontrol 2440/244A/2460
    // partial=false adult len1
    // partial=false; AniList nyata
    // segar jendela
    // 1798166231..1798771031 p1 50
    // hasNext true p2 19 hasNext
    // false total69 non-adult
    // kelas244C=0) di title
    // romaji/english/description
    // non-adult tampil mentah glyph
    // hilang tanpa partial; entri
    // utuh, partial fail-closed saja.
    var unassignedGap244cContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap244c(String value) =>
          value.codeUnits.any((unit) => unit == 0x244C);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap244c(description)) {
            unassignedGap244cContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap244c(value)) {
                unassignedGap244cContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus290 RB3 luna: unassigned
    // gap Cn U+244B (unicodedata
    // 15.0.0 luna; grep implementasi
    // 244b nol sebelum kode; tetangga
    // U+2440-U+244A OCR So sah,
    // U+2460 circled digit No sah,
    // Cn berikutnya U+244C belum
    // dinilai; probe basis289
    // romaji/english/description
    // partial=false kontrol
    // 2440/244A/2460 partial=false
    // adult len1 partial=false;
    // AniList nyata segar jendela
    // 1798164617..1798769417 p1 50
    // hasNext true p2 19 hasNext
    // false total69 non-adult
    // kelas244B=0) di title
    // romaji/english/description
    // non-adult tampil mentah glyph
    // hilang tanpa partial; entri
    // utuh, partial fail-closed saja.
    var unassignedGap244bContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap244b(String value) =>
          value.codeUnits.any((unit) => unit == 0x244B);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap244b(description)) {
            unassignedGap244bContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap244b(value)) {
                unassignedGap244bContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus289 RB3 luna: variation
    // selector Mn tanpa basis
    // (U+FE00-U+FE0F + astral
    // U+E0100-U+E01EF di awal string
    // atau sesudah whitespace;
    // unicodedata 15.0.0 luna; grep
    // implementasi variationSelector
    // nol sebelum kode; blok Cn
    // selesai U+2440 So sah bukan
    // gap tidak dipaksa; probe
    // AniList nyata segar jendela
    // 1798162455..1798767255 p1 50
    // hasNext true p2 19 hasNext
    // false total69 non-adult
    // vs_total=0 baseless=0) di
    // title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja. VS berbasis
    // (hati+FE0F, CJK+astral VS)
    // sah tidak ditandai.
    var baselessVariationSelectorContradiction = false;
    if (schedules is List) {
      bool hasBaselessVariationSelector(String value) {
        final runes = value.runes.toList();
        for (var i = 0; i < runes.length; i++) {
          final rune = runes[i];
          final isSelector = (rune >= 0xFE00 && rune <= 0xFE0F) ||
              (rune >= 0xE0100 && rune <= 0xE01EF);
          if (!isSelector) continue;
          if (i == 0) return true;
          final prev = runes[i - 1];
          if (prev == 0x20 ||
              prev == 0x09 ||
              prev == 0x0A ||
              prev == 0x0D ||
              prev == 0x00A0) {
            return true;
          }
        }
        return false;
      }

      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasBaselessVariationSelector(description)) {
            baselessVariationSelectorContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasBaselessVariationSelector(value)) {
                baselessVariationSelectorContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus287 RB3 luna: unassigned
    // gap Cn U+243E (unicodedata luna;
    // grep implementasi 243e nol
    // sebelum kode hanya komentar
    // residual siklus286; tetangga
    // U+2426 So sah/U+2427-U+243D Cn sudah siklus264-286, Cn bebas
    // berikutnya U+243F belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798158161..1798762961
    // p1 50 kelas243E=0
    // p2 19 kelas243E=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+243D siklus286.
    var unassignedGap243eContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap243e(String value) =>
          value.codeUnits.any((unit) => unit == 0x243E);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap243e(description)) {
            unassignedGap243eContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap243e(value)) {
                unassignedGap243eContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus286 RB3 luna: unassigned
    // gap Cn U+243D (unicodedata luna;
    // grep implementasi 243d nol
    // sebelum kode hanya komentar
    // residual siklus285; tetangga
    // U+2426 So sah/U+2427-U+243C Cn sudah siklus264-285, Cn bebas
    // berikutnya U+243D belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798157016..1798761816
    // p1 50 kelas243D=0
    // p2 19 kelas243D=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+243C siklus285.
    var unassignedGap243dContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap243d(String value) =>
          value.codeUnits.any((unit) => unit == 0x243D);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap243d(description)) {
            unassignedGap243dContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap243d(value)) {
                unassignedGap243dContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus285 RB3 luna: unassigned
    // gap Cn U+243C (unicodedata luna;
    // grep implementasi 243c nol
    // sebelum kode hanya komentar
    // residual siklus284; tetangga
    // U+2426 So sah/U+2427-U+243B Cn sudah siklus264-284, Cn bebas
    // berikutnya U+243C belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798156090..1798760890
    // p1 50 kelas243C=0
    // p2 19 kelas243C=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+243B siklus284.
    var unassignedGap243cContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap243c(String value) =>
          value.codeUnits.any((unit) => unit == 0x243C);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap243c(description)) {
            unassignedGap243cContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap243c(value)) {
                unassignedGap243cContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus284 RB3 luna: unassigned
    // gap Cn U+243B (unicodedata luna;
    // grep implementasi 243b nol
    // sebelum kode hanya komentar
    // residual siklus283; tetangga
    // U+2426 So sah/U+2427-U+243A Cn sudah siklus264-283, Cn bebas
    // berikutnya U+243B belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798154790..1798759590
    // p1 50 kelas243B=0
    // p2 19 kelas243B=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2439 siklus283.
    var unassignedGap243bContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap243b(String value) =>
          value.codeUnits.any((unit) => unit == 0x243B);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap243b(description)) {
            unassignedGap243bContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap243b(value)) {
                unassignedGap243bContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus283 RB3 luna: unassigned
    // gap Cn U+243A (unicodedata luna;
    // grep implementasi 243a nol
    // sebelum kode hanya komentar
    // residual siklus282; tetangga
    // U+2426 So sah/U+2427-U+2439 Cn sudah siklus264-282, Cn bebas
    // berikutnya U+243B belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798153786..1798758586
    // p1 50 kelas243A=0
    // p2 19 kelas243A=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2439 siklus282.
    var unassignedGap243aContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap243a(String value) =>
          value.codeUnits.any((unit) => unit == 0x243A);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap243a(description)) {
            unassignedGap243aContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap243a(value)) {
                unassignedGap243aContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus282 RB3 luna: unassigned
    // gap Cn U+2439 (unicodedata luna;
    // grep implementasi 2439 nol
    // sebelum kode hanya komentar
    // residual siklus281; tetangga
    // U+2426 So sah/U+2427-U+2438 Cn sudah siklus264-281, Cn bebas
    // berikutnya U+243A belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798152081..1798756881
    // p1 50 kelas2439=0
    // p2 19 kelas2439=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2438 siklus281.
    var unassignedGap2439Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2439(String value) =>
          value.codeUnits.any((unit) => unit == 0x2439);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2439(description)) {
            unassignedGap2439Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2439(value)) {
                unassignedGap2439Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus281 RB3 luna: unassigned
    // gap Cn U+2438 (unicodedata luna;
    // grep implementasi 2438 nol
    // sebelum kode hanya komentar
    // residual siklus280; tetangga
    // U+2426 So sah/U+2427-U+2438 Cn sudah siklus264-280, Cn bebas
    // berikutnya U+2439 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798150552..1798755352
    // p1 50 kelas2438=0
    // p2 19 kelas2438=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2438 siklus280.
    var unassignedGap2438Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2438(String value) =>
          value.codeUnits.any((unit) => unit == 0x2438);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2438(description)) {
            unassignedGap2438Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2438(value)) {
                unassignedGap2438Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus280 RB3 luna: unassigned
    // gap Cn U+2437 (unicodedata luna;
    // grep implementasi 2437 nol
    // sebelum kode hanya komentar
    // residual siklus279; tetangga
    // U+2426 So sah/U+2427-U+2436 Cn sudah siklus264-279, Cn bebas
    // berikutnya U+2438 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798149094..1798753894
    // p1 50 kelas2437=0
    // p2 19 kelas2437=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2436 siklus279.
    var unassignedGap2437Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2437(String value) =>
          value.codeUnits.any((unit) => unit == 0x2437);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2437(description)) {
            unassignedGap2437Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2437(value)) {
                unassignedGap2437Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus279 RB3 luna: unassigned
    // gap Cn U+2436 (unicodedata luna;
    // grep implementasi 2436 nol
    // sebelum kode hanya komentar
    // residual siklus278; tetangga
    // U+2426 So sah/U+2427-U+2435 Cn sudah siklus264-278, Cn bebas
    // berikutnya U+2437 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798147492..1798752292
    // p1 50 kelas2436=0
    // p2 19 kelas2436=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2436 siklus272.
    var unassignedGap2436Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2436(String value) =>
          value.codeUnits.any((unit) => unit == 0x2436);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2436(description)) {
            unassignedGap2436Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2436(value)) {
                unassignedGap2436Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus278 RB3 luna: unassigned
    // gap Cn U+2435 (unicodedata luna;
    // grep implementasi 2435 nol
    // sebelum kode hanya komentar
    // residual siklus277; tetangga
    // U+2426 So sah/U+2427-U+2434 Cn sudah siklus264-277, Cn bebas
    // berikutnya U+2436 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798146217..1798751017
    // p1 50 kelas2435=0
    // p2 19 kelas2435=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2435 siklus272.
    var unassignedGap2435Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2435(String value) =>
          value.codeUnits.any((unit) => unit == 0x2435);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2435(description)) {
            unassignedGap2435Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2435(value)) {
                unassignedGap2435Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus277 RB3 luna: unassigned
    // gap Cn U+2434 (unicodedata luna;
    // grep implementasi 2434 nol
    // sebelum kode hanya komentar
    // residual siklus276; tetangga
    // U+2426 So sah/U+2427-U+2433 Cn sudah siklus264-276, Cn bebas
    // berikutnya U+2435 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798145337..1798750137
    // p1 50 kelas2434=0
    // p2 19 kelas2434=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2434 siklus272.
    var unassignedGap2434Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2434(String value) =>
          value.codeUnits.any((unit) => unit == 0x2434);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2434(description)) {
            unassignedGap2434Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2434(value)) {
                unassignedGap2434Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus276 RB3 luna: unassigned
    // gap Cn U+2433 (unicodedata luna;
    // grep implementasi 2433 nol
    // sebelum kode hanya komentar
    // residual siklus275; tetangga
    // U+2426 So sah/U+2427-U+2432 Cn sudah siklus264-275, Cn bebas
    // berikutnya U+2434 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798144372..1798749172
    // p1 50 kelas2433=0
    // p2 19 kelas2433=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2433 siklus272.
    var unassignedGap2433Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2433(String value) =>
          value.codeUnits.any((unit) => unit == 0x2433);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2433(description)) {
            unassignedGap2433Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2433(value)) {
                unassignedGap2433Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus275 RB3 luna: unassigned
    // gap Cn U+2432 (unicodedata luna;
    // grep implementasi 2432 nol
    // sebelum kode hanya komentar
    // residual siklus274; tetangga
    // U+2426 So sah/U+2427-U+2431 Cn sudah siklus264-274, Cn bebas
    // berikutnya U+2433 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798143389..1798748189
    // p1 50 kelas2432=0
    // p2 19 kelas2432=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2432 siklus272.
    var unassignedGap2432Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2432(String value) =>
          value.codeUnits.any((unit) => unit == 0x2432);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2432(description)) {
            unassignedGap2432Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2432(value)) {
                unassignedGap2432Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus274 RB3 luna: unassigned
    // gap Cn U+2431 (unicodedata luna;
    // grep implementasi 2431 nol
    // sebelum kode hanya komentar
    // residual siklus273; tetangga
    // U+2426 So sah/U+2427-U+2430 Cn sudah siklus264-273, Cn bebas
    // berikutnya U+2432 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798142389..1798747189
    // p1 50 kelas2431=0
    // p2 19 kelas2431=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2431 siklus272.
    var unassignedGap2431Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2431(String value) =>
          value.codeUnits.any((unit) => unit == 0x2431);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2431(description)) {
            unassignedGap2431Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2431(value)) {
                unassignedGap2431Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus273 RB3 luna: unassigned
    // gap Cn U+2430 (unicodedata luna;
    // grep implementasi 2430 nol
    // sebelum kode hanya komentar
    // residual siklus272; tetangga
    // U+2426 So sah/U+2427-U+242F Cn sudah siklus264-272, Cn bebas
    // berikutnya U+2431 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798140814..1798745614
    // p1 50 kelas2430=0
    // p2 19 kelas2430=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+2430 siklus272.
    var unassignedGap2430Contradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap2430(String value) =>
          value.codeUnits.any((unit) => unit == 0x2430);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap2430(description)) {
            unassignedGap2430Contradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap2430(value)) {
                unassignedGap2430Contradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus272 RB3 luna: unassigned
    // gap Cn U+242f (unicodedata luna;
    // grep implementasi 242f nol
    // sebelum kode hanya komentar
    // residual siklus271; tetangga
    // U+2426 So sah/U+2427-U+242E Cn sudah siklus264-271, Cn bebas
    // berikutnya U+2430 belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798139266..1798744066
    // p1 50 kelas242f=0
    // p2 19 kelas242f=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+242f siklus271.
    var unassignedGap242fContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap242f(String value) =>
          value.codeUnits.any((unit) => unit == 0x242f);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap242f(description)) {
            unassignedGap242fContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap242f(value)) {
                unassignedGap242fContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus271 RB3 luna: unassigned
    // gap Cn U+242e (unicodedata luna;
    // grep implementasi 242e nol
    // sebelum kode hanya komentar
    // residual siklus270; tetangga
    // U+2426 So sah/U+2427-U+242D Cn sudah siklus264-270, Cn bebas
    // berikutnya U+242F belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798137183..1798741983
    // p1 50 kelas242e=0
    // p2 19 kelas242e=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+242e siklus270.
    var unassignedGap242eContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap242e(String value) =>
          value.codeUnits.any((unit) => unit == 0x242e);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap242e(description)) {
            unassignedGap242eContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap242e(value)) {
                unassignedGap242eContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus270 RB3 luna: unassigned
    // gap Cn U+242d (unicodedata luna;
    // grep implementasi 242d nol
    // sebelum kode hanya komentar
    // residual siklus269; tetangga
    // U+2426 So sah/U+2427-U+242C Cn sudah siklus264-269, Cn bebas
    // berikutnya U+242E belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798135402..1798740202
    // p1 50 kelas242d=0
    // p2 19 kelas242d=0 total69)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+242d siklus269.
    var unassignedGap242dContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap242d(String value) =>
          value.codeUnits.any((unit) => unit == 0x242d);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap242d(description)) {
            unassignedGap242dContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap242d(value)) {
                unassignedGap242dContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus269 RB3 luna: unassigned
    // gap Cn U+242c (unicodedata luna;
    // grep implementasi 242c nol
    // sebelum kode hanya komentar
    // residual siklus268; tetangga
    // U+2426 So sah/U+2427-U+242B Cn sudah siklus264-268, Cn bebas
    // berikutnya U+242D belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798134470..1799344070
    // p1 50 kelas242c=0
    // p2 50 kelas242c=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+242b siklus268.
    var unassignedGap242cContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap242c(String value) =>
          value.codeUnits.any((unit) => unit == 0x242c);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap242c(description)) {
            unassignedGap242cContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap242c(value)) {
                unassignedGap242cContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus268 RB3 luna: unassigned
    // gap Cn U+242b (unicodedata luna;
    // grep implementasi 242b nol
    // sebelum kode hanya komentar
    // residual siklus267; tetangga
    // U+2426 So sah/U+2427-U+242A Cn sudah siklus264-267, Cn bebas
    // berikutnya U+242C belum
    // dinilai; probe AniList nyata
    // segar luna jendela
    // 1798133570..1799343170
    // p1 50 kelas242b=0
    // p2 50 kelas242b=0 total100)
    // di title romaji/english/
    // description non-adult tampil
    // mentah glyph hilang tanpa
    // partial; entri utuh, partial
    // fail-closed saja sekelas gap
    // U+242a siklus267.
    var unassignedGap242bContradiction = false;
    if (schedules is List) {
      bool hasUnassignedGap242b(String value) =>
          value.codeUnits.any((unit) => unit == 0x242b);
      for (final raw in schedules) {
        final media = (raw is Map) ? raw['media'] : null;
        if (media is Map && media['isAdult'] == false) {
          final description = media['description'];
          if (description is String &&
              description.trim().isNotEmpty &&
              hasUnassignedGap242b(description)) {
            unassignedGap242bContradiction = true;
          }
          final title = media['title'];
          if (title is Map) {
            for (final field in const ['romaji', 'english']) {
              final value = title[field];
              if (value is String &&
                  value.trim().isNotEmpty &&
                  hasUnassignedGap242b(value)) {
                unassignedGap242bContradiction = true;
              }
            }
          }
        }
      }
    }
    // Siklus109: duplikat persis dalam satu
    // halaman (probe AniList nyata segar
    // 23 Des luna dupExact 0/81) tampil dua
    // kali di jalur halaman tunggal —
    // dedupe siklus79 hanya jalur multi-
    // halaman — dan satu slot termakan
    // duplikat. Dedupe persis di halaman,
    // partial fail-closed, hasNext tidak
    // diubah, request tidak ditambah. Tie
    // acara beda / episode beda utuh.
    final seenKeys = <String>{};
    final deduped = <AiringEntry>[];
    for (final e in inWindow) {
      final key = '${e.airsAtLocal.millisecondsSinceEpoch}'
          '|${e.episode}|${e.malId}|${e.title}|${e.altTitle}';
      if (seenKeys.add(key)) deduped.add(e);
    }
    final duplicatePageContradiction =
        deduped.length != inWindow.length;
    final partial = hasNextRaw is! bool ||
        emptyPageContradiction ||
        malformedDropContradiction ||
        episodeContradiction ||
        idMalContradiction ||
        coverContradiction ||
        optionalFieldContradiction ||
        titleContradiction ||
        imageUrlContradiction ||
        imageUrlAuthorityContradiction ||
        formatContradiction ||
        descriptionTagOnlyContradiction ||
        descriptionPunctuationOnlyContradiction ||
        titlePunctuationOnlyContradiction ||
        titleWhitespaceEdgeContradiction ||
        titleControlFormatContradiction ||
        descriptionControlFormatContradiction ||
        titleMarkupEntityContradiction ||
        descriptionEntityContradiction ||
        descriptionMarkdownContradiction ||
        titleMarkdownContradiction ||
        titleFffdContradiction ||
        descriptionFffdContradiction ||
        descriptionUnclosedTagContradiction ||
        titleUnclosedTagContradiction ||
        unpairedSurrogateContradiction ||
        noncharacterContradiction ||
        c1ControlContradiction ||
        invisibleFormatContradiction ||
        separatorContradiction ||
        bidiMarkContradiction ||
        annotationObjectContradiction ||
        mongolianSeparatorContradiction ||
        tagCharacterContradiction ||
        fillerCharacterContradiction ||
        mongolianFvsContradiction ||
        unassigned2065Contradiction ||
        arabicSyriacFormatContradiction ||
        astralCfFormatContradiction ||
        unassignedCjkContradiction ||
        unassignedRadicalContradiction ||
        unassignedKangxiContradiction ||
        unassignedCjkStrokeContradiction ||
        unassignedKanaGapContradiction ||
        unassignedYiGapContradiction ||
        unassignedVaiGapContradiction ||
        unassignedLatinExtDGapContradiction ||
        unassignedGreekGapContradiction ||
        unassignedHebrewGapContradiction ||
        unassignedSyriacGapContradiction ||
        unassignedThaanaGapContradiction ||
        unassignedNKoGapContradiction ||
        unassignedMandaicGapContradiction ||
        unassignedSamaritanGapContradiction ||
        unassignedSyriacSupplementGapContradiction ||
        unassignedArabicExtendedBGapContradiction ||
        unassignedBengaliGapContradiction ||
        unassignedGurmukhiGapContradiction ||
        unassignedGujaratiGapContradiction ||
        unassignedOriyaGapContradiction ||
        unassignedTamilGapContradiction ||
        unassignedTeluguGapContradiction ||
        unassignedKannadaGapContradiction ||
        unassignedMalayalamGapContradiction ||
        unassignedSinhalaGapContradiction ||
        unassignedThaiGapContradiction ||
        unassignedLaoGapContradiction ||
        unassignedTibetanGapContradiction ||
        unassignedGeorgianGapContradiction ||
        unassignedEthiopicGapContradiction ||
        unassignedEthiopicSupplementGapContradiction ||
        unassignedCherokeeGapContradiction ||
        unassignedOghamGapContradiction ||
        unassignedRunicGapContradiction ||
        unassignedTagalogGapContradiction ||
        unassignedHanunooGapContradiction ||
        unassignedBuhidGapContradiction ||
        unassignedTagbanwaGapContradiction ||
        unassignedKhmerGapContradiction ||
        unassignedMongolianGapContradiction ||
        unassignedCanadianSyllabicsExtendedGapContradiction ||
        unassignedLimbuGapContradiction ||
        unassignedTaiLeGapContradiction ||
        unassignedNewTaiLueGapContradiction ||
        unassignedBugineseGapContradiction ||
        unassignedTaiThamGapContradiction ||
        unassignedCombiningExtendedGapContradiction ||
        unassignedBalineseGapContradiction ||
        unassignedBatakGapContradiction ||
        unassignedLepchaGapContradiction ||
        unassignedCyrillicExtendedCGapContradiction ||
        unassignedGeorgianMtavruliGapContradiction ||
        unassignedGap1cc8Contradiction ||
        unassignedGap1cfbContradiction ||
        unassignedGap1f16Contradiction ||
        unassignedGap1f1eContradiction ||
        unassignedGap1f46Contradiction ||
        unassignedGap1f4eContradiction ||
        unassignedGap1f58Contradiction ||
        unassignedGap1f5aContradiction ||
        unassignedGap1f5cContradiction ||
        unassignedGap1f5eContradiction ||
        unassignedGap1f7eContradiction ||
        unassignedGap1fb5Contradiction ||
        unassignedGap1fc5Contradiction ||
        unassignedGap1fd4Contradiction ||
        unassignedGap1fdcContradiction ||
        unassignedGap1ff0Contradiction ||
        unassignedGap1ff5Contradiction ||
        unassignedGap1fffContradiction ||
        unassignedGap2072Contradiction ||
        unassignedGap2073Contradiction ||
        unassignedGap208fContradiction ||
        unassignedGap209dContradiction ||
        unassignedGap209eContradiction ||
        unassignedGap209fContradiction ||
        unassignedGap20c1Contradiction ||
        unassignedGap20c2Contradiction ||
        unassignedGap20c3Contradiction ||
        unassignedGap20c4Contradiction ||
        unassignedGap20c5Contradiction ||
        unassignedGap20c6Contradiction ||
        unassignedGap20c7Contradiction ||
        unassignedGap20c8Contradiction ||
        unassignedGap20c9Contradiction ||
        unassignedGap20caContradiction ||
        unassignedGap20cbContradiction ||
        unassignedGap20ccContradiction ||
        unassignedGap20cdContradiction ||
        unassignedGap20ceContradiction ||
        unassignedGap20cfContradiction ||
        unassignedGap20f1Contradiction ||
        unassignedGap20f2Contradiction ||
        unassignedGap20f3Contradiction ||
        unassignedGap20f4Contradiction ||
        unassignedGap20f5Contradiction ||
        unassignedGap20f6Contradiction ||
        unassignedGap20f7Contradiction ||
        unassignedGap20f8Contradiction ||
        unassignedGap20f9Contradiction ||
        unassignedGap20faContradiction ||
        unassignedGap20fbContradiction ||
        unassignedGap20fcContradiction ||
        unassignedGap20fdContradiction ||
        unassignedGap20feContradiction ||
        unassignedGap20ffContradiction ||
        unassignedGap218cContradiction ||
        unassignedGap218dContradiction ||
        unassignedGap218eContradiction ||
        unassignedGap218fContradiction ||
        unassignedGap2427Contradiction ||
        unassignedGap2428Contradiction ||
        unassignedGap2429Contradiction ||
        unassignedGap242aContradiction ||
        unassignedGap242bContradiction ||
        unassignedGap242cContradiction ||
        unassignedGap242dContradiction ||
        unassignedGap242eContradiction ||
        unassignedGap242fContradiction ||
        unassignedGap2430Contradiction ||
        unassignedGap2431Contradiction ||
        unassignedGap2432Contradiction ||
        unassignedGap2434Contradiction ||
        unassignedGap2435Contradiction ||
        unassignedGap243fContradiction ||
        baselessVariationSelectorContradiction ||
        unassignedGap244bContradiction ||
        unassignedGap244fContradiction ||
        unassignedGap244eContradiction ||
        unassignedGap244dContradiction ||
        unassignedGap244cContradiction ||
        unassignedGap243eContradiction ||
        unassignedGap243dContradiction ||
        unassignedGap243cContradiction ||
        unassignedGap243bContradiction ||
        unassignedGap243aContradiction ||
        unassignedGap2439Contradiction ||
        unassignedGap2438Contradiction ||
        unassignedGap2437Contradiction ||
        unassignedGap2436Contradiction ||
        unassignedGap2433Contradiction ||
        duplicatePageContradiction ||
        pageInfoContradiction ||
        pageShapeContradiction ||
        totalContradiction ||
        perPageContradiction ||
        totalLastContradiction ||
        totalExhaustedHasNextContradiction ||
        shortPageContradiction ||
        sortOrderContradiction ||
        schedules is! List ||
        inWindow.length != parsed.length ||
        (errors != null && (errors is! List || errors.isNotEmpty));
    return (
      entries: deduped,
      hasNext: hasNext,
      partial: partial,
      firstAiringAt: firstAiringAt,
      lastAiringAt: lastAiringAt,
      // Siklus98: hanya int sah yang jadi pembanding
      // antar-halaman; rusak/absen = null (sudah
      // partial fail-closed di cek per-halaman).
      total: (totalRaw is int && totalRaw >= 0) ? totalRaw : null,
      lastPage:
          (lastPageRaw is int && lastPageRaw > 0) ? lastPageRaw : null,
    );
  }
}
