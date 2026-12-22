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
      for (var page = 2; page <= maxPages; page++) {
        try {
          final result = await _fetchPage(startSec, endSec, page);
          if (result.partial) lastFetchPartial = true;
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
            if (e.altTitle != null &&
                normalizeTitle(e.altTitle!).isNotEmpty)
              normalizeTitle(e.altTitle!),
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
            a.altTitle == null ? '' : normalizeTitle(a.altTitle!);
        final altB =
            b.altTitle == null ? '' : normalizeTitle(b.altTitle!);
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
  Future<({List<AiringEntry> entries, bool hasNext, bool partial})>
      _fetchPage(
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
    final totalLastContradiction = (totalRaw is int &&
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
    if (schedules is List) {
      int? prevAiringAt;
      for (final raw in schedules) {
        final at = (raw is Map) ? raw['airingAt'] : null;
        if (at is! int) continue;
        if (prevAiringAt != null && at < prevAiringAt) {
          sortOrderContradiction = true;
          break;
        }
        prevAiringAt = at;
      }
    }
    final partial = hasNextRaw is! bool ||
        pageInfoContradiction ||
        pageShapeContradiction ||
        totalContradiction ||
        perPageContradiction ||
        totalLastContradiction ||
        sortOrderContradiction ||
        schedules is! List ||
        inWindow.length != parsed.length ||
        (errors != null && (errors is! List || errors.isNotEmpty));
    return (
      entries: inWindow,
      hasNext: hasNext,
      partial: partial,
    );
  }
}
