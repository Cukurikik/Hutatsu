/// Klien ekstensi film/drakor bawaan Hutatsu (P0 RB2, 21 Des 2026).
///
/// Berbeda dari seam artefak terkelola (index belum diterbitkan),
/// ekstensi bawaan ini mengambil data langsung dari website sumber
/// resmi klaster C — nol input pengguna, nol unduhan artefak.
/// Mekanisme terbukti ke situs asli 21 Des 2026 dari mesin lime:
/// * lk21layarkacafilm (redirect lk21layarkaca21film.com): katalog
///   GET `/`, detail `/trending/SLUG-TAHUN/`, penanda
///   `#muvipro_player_content_id` data-id, lalu POST
///   `/wp-admin/admin-ajax.php` `action=muvipro_player_content&
///   tab=pN&post_id=ID` -> iframe embed per server (3 server
///   terbukti: abyssplayer, morencius, hgcloud).
/// * klikxxi.app: pola MuviPro sama, 5 tab, POST terbukti
///   mengembalikan iframe streamasia.
/// * bioskopkeren.top: katalog `article.bk-kartu` terbukti;
///   halaman detail menjawab 403 ke klien non-browser saat probe,
///   jadi servernya dilaporkan jujur kosong, bukan dikarang.
/// * drakorid.to: katalog `/nonton/SLUG-TAHUN/`, detail memuat
///   nomor episode 1..N; HLS per episode diambil segar.
///
/// P0 RB2 isi ulang 10 (21 Des 2026, probe ulang dari lime):
/// sebelumnya katalog film hanya halaman pertama, judul di
/// luar itu tidak terjangkau. Cari WordPress `/?s=<kata>`
/// terbukti nyata: lk21 15 hasil avengers, klikxxi.app 8,
/// kitanonton2 14, idlix 9, indoxxidlix 27 (15 kartu archive
/// + sidebar), klikxxi-cc 30; kata kosong: `.no-results`
/// (lk21/idlix/indoxxidlix) atau nol generik
/// (klikxxi.app/kitanonton2), tetapi sidebar bocor di
/// klikxxi-cc (28) dan indoxxidlix (12) — parser cari
/// men-scope ke `.gmr-box-archive`. drakorid mengabaikan
/// query (katalog 5 item apa pun katanya) dan bioskopkeren
/// menjawab 403 untuk cari: keduanya dijawab jujur, bukan
/// dikarang. Pagination cari `/page/N/?s=<kata>` terbukti
/// indoxxidlix halaman 2 = 5 kartu, halaman 3 = 404.
///
/// Fetcher diinjeksi supaya test memakai fake; produksi memakai Dio
/// aplikasi. Host blacklist tidak pernah diambil.
library;

import 'hutatsu_ext_catalog.dart';
import 'hutatsu_ext_html.dart';

/// Satu respons HTTP mentah dari fetcher.
class HutatsuExtHttpResponse {
  const HutatsuExtHttpResponse({
    required this.statusCode,
    required this.body,
    required this.finalUrl,
  });
  final int statusCode;
  final String body;
  final Uri finalUrl;
  bool get ok => statusCode >= 200 && statusCode < 300;
}

/// Fetcher GET/POST form. Produksi: Dio; test: fake.
typedef HutatsuExtFetcher = Future<HutatsuExtHttpResponse> Function(
  Uri url, {
  Map<String, String>? formBody,
  String? referer,
});

/// Hasil katalog satu situs bawaan.
class HutatsuExtCatalogResult {
  const HutatsuExtCatalogResult({
    required this.entry,
    required this.items,
    required this.error,
    this.page = 1,
    this.hasNext = false,
  });
  final HutatsuExtCatalogEntry entry;
  final List<HutatsuExtListItem> items;

  /// Pesan jujur bila gagal/kosong; null bila ada item.
  final String? error;

  /// Halaman hasil ini (cari; katalog selalu 1 dari UI).
  final int page;

  /// Pagination situs menyatakan halaman berikutnya ada.
  final bool hasNext;
}

/// Hasil detail + server satu judul.
class HutatsuExtWatchResult {
  const HutatsuExtWatchResult({
    required this.detail,
    required this.sources,
    required this.error,
  });
  final HutatsuExtDetail? detail;
  final List<HutatsuExtSource> sources;
  final String? error;
}

class HutatsuExtClient {
  HutatsuExtClient({required HutatsuExtFetcher fetch}) : _fetch = fetch;

  final HutatsuExtFetcher _fetch;

  static const String userAgent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
      'Chrome/120 Mobile Safari/537.36';

  /// Katalog halaman pertama situs [entry]; [page] > 1 memakai
  /// pola WordPress `/page/N/` yang terlihat di pagination situs.
  Future<HutatsuExtCatalogResult> catalog(
    HutatsuExtCatalogEntry entry, {
    int page = 1,
  }) async {
    final base = entry.primaryBaseUrl;
    if (isHutatsuExtBlacklistedHost(base.host)) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Situs blacklist, tidak diambil.',
      );
    }
    final url = page <= 1 ? base : base.resolve('/page/$page/');
    try {
      final res = await _fetch(url);
      if (!res.ok) {
        return HutatsuExtCatalogResult(
          entry: entry,
          items: const [],
          error: '${entry.name} menjawab HTTP ${res.statusCode}.',
        );
      }
      final items = parseHutatsuExtListPage(res.body, res.finalUrl);
      return HutatsuExtCatalogResult(
        entry: entry,
        items: items,
        error: items.isEmpty
            ? '${entry.name} tidak memberi item katalog yang terbaca.'
            : null,
      );
    } catch (e) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Gagal mengambil katalog ${entry.name}: $e',
      );
    }
  }

  /// Cari judul di situs (`/?s=<kata>` WordPress terbukti
  /// nyata isi ulang 10; halaman berikutnya
  /// `/page/N/?s=<kata>`). Kata kosong tidak diambil ke
  /// jaringan; cari tanpa hasil menjawab jujur (sidebar
  /// bukan hasil, lihat [parseHutatsuExtSearchPage]).
  Future<HutatsuExtCatalogResult> search(
    HutatsuExtCatalogEntry entry,
    String query, {
    int page = 1,
  }) async {
    final keyword = query.trim();
    final pageNo = page < 1 ? 1 : page;
    if (keyword.isEmpty) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Kata kunci pencarian kosong.',
        page: pageNo,
      );
    }
    final base = entry.primaryBaseUrl;
    if (isHutatsuExtBlacklistedHost(base.host)) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Situs blacklist, tidak diambil.',
        page: pageNo,
      );
    }
    final url = pageNo <= 1
        ? base.replace(queryParameters: {'s': keyword})
        : base.resolve(
            '/page/$pageNo/?s=${Uri.encodeQueryComponent(keyword)}',
          );
    try {
      final res = await _fetch(url);
      if (!res.ok) {
        return HutatsuExtCatalogResult(
          entry: entry,
          items: const [],
          error: '${entry.name} menjawab HTTP ${res.statusCode} '
              'untuk pencarian.',
          page: pageNo,
        );
      }
      final items = parseHutatsuExtSearchPage(res.body, res.finalUrl, keyword);
      return HutatsuExtCatalogResult(
        entry: entry,
        items: items,
        error: items.isEmpty
            ? pageNo > 1
                ? 'Tidak ada hasil lagi untuk "$keyword" di ${entry.name}.'
                : 'Tidak ada film yang cocok dengan "$keyword" di '
                    '${entry.name}.'
            : null,
        page: pageNo,
        hasNext: items.isNotEmpty &&
            hutatsuExtSearchHasNext(res.body, pageNo),
      );
    } catch (e) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Gagal mencari di ${entry.name}: $e',
        page: pageNo,
      );
    }
  }

  /// Detail satu judul + server putarnya. MuviPro: satu POST ajax
  /// per tab server; embed langsung: iframe/data-embed di HTML.
  Future<HutatsuExtWatchResult> watch(
    HutatsuExtCatalogEntry entry,
    Uri detailUrl,
  ) async {
    if (isHutatsuExtBlacklistedHost(detailUrl.host)) {
      return const HutatsuExtWatchResult(
        detail: null,
        sources: [],
        error: 'Situs blacklist, tidak diambil.',
      );
    }
    try {
      final res = await _fetch(detailUrl);
      if (!res.ok) {
        return HutatsuExtWatchResult(
          detail: null,
          sources: const [],
          error: 'Detail menjawab HTTP ${res.statusCode} dari '
              '${detailUrl.host}.',
        );
      }
      final detail = parseHutatsuExtDetailPage(res.body, res.finalUrl);
      final sources = <HutatsuExtSource>[
        ...parseHutatsuExtSources(res.body, res.finalUrl),
      ];
      final markers = parseHutatsuExtMuviProMarkers(res.body);
      for (final marker in markers) {
        final ajaxUrl = res.finalUrl.resolve(
          HutatsuExtMuviProMarker.ajaxEndpointPath,
        );
        for (final tab in marker.tabs) {
          try {
            final ajax = await _fetch(
              ajaxUrl,
              formBody: marker.ajaxBody(tab),
              referer: res.finalUrl.toString(),
            );
            if (!ajax.ok) continue;
            for (final s in parseHutatsuExtSources(ajax.body, ajaxUrl)) {
              sources.add(
                HutatsuExtSource(
                  label: 'Server ${tab.replaceFirst('p', '')}',
                  url: s.url,
                  kind: s.kind,
                ),
              );
            }
          } catch (_) {
            // Satu tab gagal tidak menggugurkan server lain.
          }
        }
      }
      final seen = <String>{};
      final unique = <HutatsuExtSource>[
        for (final s in sources)
          if (seen.add(s.url.toString())) s,
      ];
      return HutatsuExtWatchResult(
        detail: detail,
        sources: List.unmodifiable(unique),
        error: unique.isEmpty
            ? 'Server putar belum terbaca dari halaman ini '
                '(mekanisme ${entry.mechanism.name}).'
            : null,
      );
    } catch (e) {
      return HutatsuExtWatchResult(
        detail: null,
        sources: const [],
        error: 'Gagal mengambil detail: $e',
      );
    }
  }
}
