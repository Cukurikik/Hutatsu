import 'package:json_annotation/json_annotation.dart';

import '../mode/content_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'smart_download.dart' show DownloadOrigin;

part 'chapter_download.g.dart';

enum ChapterDownloadStatus { queued, downloading, done, failed }

/// One saved manga or novel chapter.
///
/// Deliberately NOT part of [DownloadRecord]. That model carries quality,
/// sub/dub, subtitle sidecars and a torrent flag, and its pipeline is HLS
/// segments and a foreground service — none of which a chapter has or needs.
/// Bolting nullable fields onto it would put reading downloads in the way of
/// video downloads for no gain.
/// Only the writer is generated: [fromJson] is a tolerant static reader
/// (null on junk, stringified fields, mid-flight status remapped to
/// failed) that generated code cannot reproduce, so it stays manual.
@JsonSerializable(createFactory: false)
class ChapterDownload {
  const ChapterDownload({
    required this.id,
    required this.sourceId,
    required this.showId,
    required this.showTitle,
    required this.chapterId,
    required this.chapterUrl,
    required this.chapterTitle,
    required this.mode,
    required this.status,
    this.cover,
    this.thumbnail,
    this.pageCount = 0,
    this.pagesDone = 0,
    this.bytes = 0,
    this.error,
    this.createdAt = 0,
    this.pagePaths = const <String>[],
    this.textPath,
    this.number,
    this.archivePath,
    this.origin = DownloadOrigin.manual,
    this.profileId,
    this.pinned = false,
    this.smartAttempts = 0,
    this.nextRetryAtMs,
    this.finishedObservedAtMs,
    this.deferredMetered = false,
  });

  /// `sourceId|chapterUrl` — stable across a chapter-list refetch, which
  /// chapter ids from some sources are not.
  final EntityId id;
  final SourceId sourceId;
  final ShowId showId;
  final String showTitle;
  final ImageUrl? cover;

  /// The chapter's own image when the source has one (Mangayomi/Aniyomi
  /// previews); most manga sources and every novel leave it null.
  final ImageUrl? thumbnail;
  final ChapterId chapterId;
  final ChapterUrl chapterUrl;
  final String chapterTitle;

  /// manga or novel. Drives which reader opens it and which icon it gets;
  /// there is no separate screen per mode.
  final ContentMode mode;

  final ChapterDownloadStatus status;

  /// Manga only — novels are a single text blob, so both stay 0.
  final int pageCount;
  final int pagesDone;

  final int bytes;
  final String? error;
  final int createdAt;

  /// Absolute page files in reading order (manga). Recorded explicitly rather
  /// than listed off disk: once a chapter lands in the shared Downloads folder
  /// its files go in through MediaStore, and the app can open them by path but
  /// can't reliably list the directory back.
  ///
  /// Empty for a novel, and for chapters saved by an older build — those still
  /// resolve by listing their app-private folder.
  final List<String> pagePaths;

  /// Absolute path of the saved HTML (novel). Null for manga and for older
  /// records, same as above.
  final String? textPath;

  /// The source's chapter number, when it gives one. Only used to put a show's
  /// saved chapters back in reading order when they're opened from the
  /// downloads screen — download order isn't reading order.
  final double? number;

  /// The `.cbz` holding this chapter's pages (manga). One zip beats forty
  /// loose images: it keeps the pages out of the gallery scanner, and any
  /// comic reader can open it.
  ///
  /// Null for novels, and for manga saved by an older build — those still read
  /// from [pagePaths].
  final String? archivePath;

  // ── Smart downloads (ronde 68), additive ────────────────────────────────
  // Chapters saved before these fields existed read back as manual /
  // unpinned / no profile, so they can never be auto-evicted.
  final DownloadOrigin origin;
  final ProfileId? profileId;
  final bool pinned;
  final int smartAttempts;
  final int? nextRetryAtMs;
  final int? finishedObservedAtMs;

  /// Ditunda kebijakan metered/Wi-Fi (B8), sama seperti video:
  /// antre persisten, lanjut otomatis, bukan pause pengguna.
  final bool deferredMetered;

  @JsonKey(includeFromJson: false, includeToJson: false)
  bool get isActive =>
      status == ChapterDownloadStatus.queued ||
      status == ChapterDownloadStatus.downloading;

  @JsonKey(includeFromJson: false, includeToJson: false)
  double get progress {
    if (status == ChapterDownloadStatus.done) return 1;
    if (pageCount <= 0) return 0;
    return (pagesDone / pageCount).clamp(0.0, 1.0);
  }

  static String idFor(SourceId sourceId, ChapterUrl chapterUrl) =>
      '$sourceId|$chapterUrl';

  ChapterDownload copyWith({
    ChapterDownloadStatus? status,
    int? pageCount,
    int? pagesDone,
    int? bytes,
    String? Function()? error,
    List<String>? pagePaths,
    String? textPath,
    String? archivePath,
    DownloadOrigin? origin,
    ProfileId? Function()? profileId,
    bool? pinned,
    int? smartAttempts,
    int? Function()? nextRetryAtMs,
    int? Function()? finishedObservedAtMs,
    bool? deferredMetered,
  }) => ChapterDownload(
    number: number,
    archivePath: archivePath ?? this.archivePath,
    id: id,
    sourceId: sourceId,
    showId: showId,
    showTitle: showTitle,
    cover: cover,
    thumbnail: thumbnail,
    chapterId: chapterId,
    chapterUrl: chapterUrl,
    chapterTitle: chapterTitle,
    mode: mode,
    status: status ?? this.status,
    pageCount: pageCount ?? this.pageCount,
    pagesDone: pagesDone ?? this.pagesDone,
    bytes: bytes ?? this.bytes,
    error: error != null ? error() : this.error,
    createdAt: createdAt,
    pagePaths: pagePaths ?? this.pagePaths,
    textPath: textPath ?? this.textPath,
    origin: origin ?? this.origin,
    profileId: profileId != null ? profileId() : this.profileId,
    pinned: pinned ?? this.pinned,
    smartAttempts: smartAttempts ?? this.smartAttempts,
    nextRetryAtMs:
        nextRetryAtMs != null ? nextRetryAtMs() : this.nextRetryAtMs,
    finishedObservedAtMs: finishedObservedAtMs != null
        ? finishedObservedAtMs()
        : this.finishedObservedAtMs,
    deferredMetered: deferredMetered ?? this.deferredMetered,
  );

  // deferredMetered digabung manual supaya file generated tidak
  // perlu diubah tangan; fromJson toleran di bawah membacanya.
  Map<String, dynamic> toJson() => {
    ..._$ChapterDownloadToJson(this),
    'deferredMetered': deferredMetered,
  };

  static ChapterDownload? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    final id = m['id'];
    if (id is! String || id.isEmpty) return null;
    return ChapterDownload(
      id: EntityId(id),
      sourceId: SourceId('${m['sourceId'] ?? ''}'),
      showId: ShowId('${m['showId'] ?? ''}'),
      showTitle: '${m['showTitle'] ?? ''}',
      cover: ImageUrl.fromNullable(m['cover'] as String?),
      thumbnail: ImageUrl.fromNullable(m['thumbnail'] as String?),
      chapterId: ChapterId('${m['chapterId'] ?? ''}'),
      chapterUrl: ChapterUrl('${m['chapterUrl'] ?? ''}'),
      chapterTitle: '${m['chapterTitle'] ?? ''}',
      mode: ContentMode.values.firstWhere(
        (e) => e.name == m['mode'],
        orElse: () => ContentMode.manga,
      ),
      // Anything caught mid-flight when the app died is failed, not
      // downloading — otherwise it sits at a progress bar that never moves.
      status: switch (m['status']) {
        'done' => ChapterDownloadStatus.done,
        'failed' => ChapterDownloadStatus.failed,
        _ => ChapterDownloadStatus.failed,
      },
      pageCount: (m['pageCount'] as num?)?.toInt() ?? 0,
      pagesDone: (m['pagesDone'] as num?)?.toInt() ?? 0,
      bytes: (m['bytes'] as num?)?.toInt() ?? 0,
      error: m['error'] as String?,
      createdAt: (m['createdAt'] as num?)?.toInt() ?? 0,
      pagePaths:
          (m['pagePaths'] as List?)?.map((e) => '$e').toList() ??
          const <String>[],
      textPath: m['textPath'] as String?,
      number: (m['number'] as num?)?.toDouble(),
      archivePath: m['archivePath'] as String?,
      origin: DownloadOrigin.fromName(m['origin'] as String?),
      profileId: ProfileId.fromNullable(m['profileId'] as String?),
      pinned: m['pinned'] == true,
      smartAttempts: (m['smartAttempts'] as num?)?.toInt() ?? 0,
      nextRetryAtMs: (m['nextRetryAtMs'] as num?)?.toInt(),
      finishedObservedAtMs: (m['finishedObservedAtMs'] as num?)?.toInt(),
      deferredMetered: m['deferredMetered'] == true,
    );
  }
}
