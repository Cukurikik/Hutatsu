import 'dart:io';

import '../../core/di/injector.dart';
import '../../core/download/chapter_download.dart';
import '../../core/download/chapter_download_store.dart';
import '../../core/hutatsu_ext/hutatsu_ext.dart';
import '../../core/mode/content_mode.dart';
import '../../core/models/provider_info.dart';
import '../../core/reading/read_history.dart';
import '../../core/reading/read_store.dart';
import '../../core/types/id_url_types.dart';

/// Unduh chapter novel bawaan -> baca offline -> bookmark/history
/// -> hapus, memakai store yang sama dengan novel/manga provider
/// (ChapterDownloadStore text.html, ReadStore, ReadHistory).
/// Sebelumnya reader katalog novel bawaan tidak menyentuh satu pun
/// store itu: teks hanya hidup selama layar terbuka, tidak ada
/// unduhan, bookmark, maupun history (P0 RB2 isi ulang 5).
class NovelChapterOffline {
  NovelChapterOffline({
    required this.store,
    this.readStore,
    this.readHistory,
  });

  final ChapterDownloadStore store;
  final ReadStore? readStore;
  final ReadHistory? readHistory;

  /// Null bila store belum terdaftar (test lama / boot belum
  /// selesai) — layar tetap membaca online seperti sebelumnya.
  static NovelChapterOffline? fromSlOrNull() {
    if (!sl.isRegistered<ChapterDownloadStore>()) return null;
    return NovelChapterOffline(
      store: sl<ChapterDownloadStore>(),
      readStore: sl.isRegistered<ReadStore>() ? sl<ReadStore>() : null,
      readHistory:
          sl.isRegistered<ReadHistory>() ? sl<ReadHistory>() : null,
    );
  }

  SourceId sourceId(HutatsuNovelSite site) =>
      SourceId('hutatsu-ext-novel:${site.id}');
  ShowId showId(HutatsuNovelItem item) => ShowId(item.detailUrl.toString());
  ChapterId chapterId(HutatsuNovelChapter chapter) =>
      ChapterId(chapter.url.toString());

  EntityId _id(HutatsuNovelSite site, HutatsuNovelChapter chapter) =>
      EntityId(ChapterDownload.idFor(
        sourceId(site),
        ChapterUrl(chapter.url.toString()),
      ));

  bool isDownloaded(HutatsuNovelSite site, HutatsuNovelChapter chapter) =>
      store.isDownloaded(
        sourceId(site),
        ChapterUrl(chapter.url.toString()),
      );

  ChapterDownload _record(
    HutatsuNovelSite site,
    HutatsuNovelItem item,
    HutatsuNovelChapter chapter,
    int index,
  ) =>
      ChapterDownload(
        id: _id(site, chapter),
        sourceId: sourceId(site),
        showId: showId(item),
        showTitle: item.title,
        cover: item.coverUrl == null
            ? null
            : ImageUrl(item.coverUrl.toString()),
        chapterId: chapterId(chapter),
        chapterUrl: ChapterUrl(chapter.url.toString()),
        chapterTitle: chapter.title,
        mode: ContentMode.novel,
        status: ChapterDownloadStatus.downloading,
        number: (index + 1).toDouble(),
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );

  /// Ambil teks nyata dari situs, simpan sebagai text.html lewat
  /// jalur staging .part -> rename -> publish yang sama dengan
  /// ChapterDownloader, lalu catat done. Null = berhasil; selain
  /// itu pesan error jujur untuk ditampilkan.
  Future<String?> download({
    required HutatsuNovelClient client,
    required HutatsuNovelSite site,
    required HutatsuNovelItem item,
    required HutatsuNovelChapter chapter,
    required int index,
  }) async {
    final result = await client.chapterText(chapter.url);
    if (result.paragraphs.isEmpty) {
      return result.error ?? 'Teks chapter kosong, tidak diunduh.';
    }
    var rec = _record(site, item, chapter, index);
    try {
      final dir = await store.dirFor(rec);
      final part = Directory('${dir.path}${ChapterDownloadStore.partSuffix}');
      await ChapterDownloadStore.deleteDir(part);
      await part.create(recursive: true);
      final file = File('${part.path}/${ChapterDownloadStore.textFile}');
      await file.writeAsString(
        novelParagraphsToHtml(result.paragraphs),
        flush: true,
      );
      rec = rec.copyWith(bytes: await file.length());
      await ChapterDownloadStore.deleteDir(dir);
      await part.rename(dir.path);
      rec = await store.publish(rec, dir);
      rec = rec.copyWith(status: ChapterDownloadStatus.done);
      final saved = await store.put(rec);
      return saved ? null : 'Penyimpanan lokal tidak tersedia.';
    } catch (e) {
      return 'Unduhan gagal disimpan: $e';
    }
  }

  /// Paragraf dari unduhan lokal, atau null bila belum diunduh /
  /// berkas hilang (pemanggil jatuh ke jaringan, bukan layar kosong).
  Future<List<String>?> offlineParagraphs(
    HutatsuNovelSite site,
    HutatsuNovelChapter chapter,
  ) async {
    final rec = store.get(_id(site, chapter));
    if (rec == null || rec.status != ChapterDownloadStatus.done) {
      return null;
    }
    final html = await store.localText(rec);
    if (html == null) return null;
    final paragraphs = novelParagraphsFromHtml(html);
    return paragraphs.isEmpty ? null : paragraphs;
  }

  Future<void> delete(
    HutatsuNovelSite site,
    HutatsuNovelChapter chapter,
  ) =>
      store.remove(_id(site, chapter));

  bool isBookmarked(
    HutatsuNovelSite site,
    HutatsuNovelItem item,
    HutatsuNovelChapter chapter,
  ) =>
      readStore?.isBookmarked(
        sourceId(site),
        showId(item),
        chapterId(chapter),
      ) ??
      false;

  Future<void> toggleBookmark(
    HutatsuNovelSite site,
    HutatsuNovelItem item,
    HutatsuNovelChapter chapter,
  ) async {
    final rs = readStore;
    if (rs == null) return;
    await rs.setBookmarked(
      sourceId(site),
      showId(item),
      chapterId(chapter),
      bookmarked: !isBookmarked(site, item, chapter),
    );
  }

  /// Catat history novel + posisi awal (permille novel total=1000,
  /// konvensi reader novel provider). Posisi lama tidak ditimpa.
  Future<void> recordHistory({
    required HutatsuNovelSite site,
    required HutatsuNovelItem item,
    required HutatsuNovelChapter chapter,
    required int index,
  }) async {
    final rs = readStore;
    if (rs != null &&
        rs.get(sourceId(site), showId(item), chapterId(chapter)) == null) {
      await rs.save(
        sourceId(site),
        showId(item),
        chapterId(chapter),
        pos: 0,
        total: 1000,
      );
    }
    await readHistory?.save(
      ReadEntry(
        sourceId: sourceId(site),
        showId: showId(item),
        showUrl: ShowUrl(item.detailUrl.toString()),
        title: item.title,
        cover: item.coverUrl == null
            ? null
            : ImageUrl(item.coverUrl.toString()),
        chapterId: chapterId(chapter),
        chapterNumber: (index + 1).toDouble(),
        chapterUrl: ChapterUrl(chapter.url.toString()),
        pos: 0,
        total: 1000,
        updatedMs: DateTime.now().millisecondsSinceEpoch,
        type: ProviderType.novel,
      ),
      flush: true,
    );
  }
}

String novelParagraphsToHtml(List<String> paragraphs) => paragraphs
    .map((p) => '<p>${p.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')}</p>')
    .join('\n');

List<String> novelParagraphsFromHtml(String html) {
  final out = <String>[];
  for (final m in RegExp(r'<p[^>]*>(.*?)</p>', dotAll: true).allMatches(html)) {
    final inner = m.group(1);
    if (inner == null) continue;
    final text = inner
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&')
        .trim();
    if (text.isNotEmpty) out.add(text);
  }
  return out;
}
