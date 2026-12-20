import 'package:hutatsu/core/types/id_url_types.dart';

import 'smart_download.dart' show DownloadOrigin;
/// Lifecycle of one downloaded episode/movie.
enum DownloadStatus {
  queued, // accepted, waiting to resolve a source
  resolving, // calling the provider to find a direct-file stream
  downloading,
  // Bytes are all fetched; the file is still being joined, remuxed and moved.
  // Its own state because that work rewrites the whole file — a minute or more
  // on a big episode — and showing 100% through it reads as a stuck download.
  finalizing,
  paused,
  done,
  failed,
  unsupported, // no direct-file (e.g. HLS-only) source — phase 2
  canceled,
}

DownloadStatus _statusFromName(String? n) => DownloadStatus.values.firstWhere(
  (s) => s.name == n,
  orElse: () => DownloadStatus.queued,
);

/// A subtitle track saved to disk alongside a download, so soft-subbed sources
/// (e.g. HiAnime — the video stream carries no burned-in text) still have
/// subtitles offline. [path] is a local file the player loads via
/// `SubtitleTrack.uri`.
class OfflineSubtitle {
  const OfflineSubtitle({
    required this.lang,
    this.label,
    required this.path,
    this.publicPath,
    this.isDefault = false,
  });

  final String lang;
  final String? label;
  final String path;

  /// Public sidecar copy, discoverable by players that scan the video folder.
  /// Null for older records or when publication has not succeeded.
  final String? publicPath;
  final bool isDefault;

  Map<String, dynamic> toMap() => {
    'lang': lang,
    'label': label,
    'path': path,
    'publicPath': publicPath,
    'default': isDefault,
  };

  factory OfflineSubtitle.fromMap(Map raw) {
    final m = Map<String, dynamic>.from(raw);
    return OfflineSubtitle(
      lang: m['lang'] as String? ?? 'Sub',
      label: m['label'] as String?,
      path: m['path'] as String? ?? '',
      publicPath: m['publicPath'] as String?,
      isDefault: m['default'] == true,
    );
  }

  OfflineSubtitle copyWith({String? publicPath}) => OfflineSubtitle(
    lang: lang,
    label: label,
    path: path,
    publicPath: publicPath ?? this.publicPath,
    isDefault: isDefault,
  );
}

/// A single download, persisted in the Hive `downloads` box (as a Map) so the
/// library survives restarts. [id] doubles as the background_downloader task id
/// and is deterministic per (source, episode) so re-downloads are idempotent.
class DownloadRecord {
  const DownloadRecord({
    required this.id,
    required this.sourceId,
    required this.showId,
    required this.showTitle,
    this.cover,
    this.coverHeaders,
    required this.showUrl,
    required this.episodeId,
    required this.episodeUrl,
    this.episodeNumber,
    this.episodeSeason,
    required this.episodeTitle,
    this.episodeThumbnail,
    required this.category,
    required this.quality,
    this.status = DownloadStatus.queued,
    this.progress = 0,
    this.bytesTotal = 0,
    this.partialBytes = 0,
    this.filePath,
    this.supersededPath,
    this.error,
    this.subtitles = const [],
    this.malId,
    this.isTorrent = false,
    this.isHls = false,
    required this.createdAt,
    this.origin = DownloadOrigin.manual,
    this.profileId,
    this.pinned = false,
    this.smartAttempts = 0,
    this.nextRetryAtMs,
    this.finishedObservedAtMs,
    this.deferredMetered = false,
    this.queuePriority,
  });

  final EntityId id;
  final SourceId sourceId;
  final ShowId showId;
  final String showTitle;
  final ImageUrl? cover;
  final Map<String, String>? coverHeaders;
  final ShowUrl showUrl;
  final EpisodeId episodeId;
  final EpisodeUrl episodeUrl;
  final double? episodeNumber;

  /// Source-reported season for offline ordering; absent on older downloads.
  final int? episodeSeason;
  final String episodeTitle;

  /// This episode's own still, when the source or TMDB had one. Falls back to
  /// [cover] in the UI; null on records saved before it was captured.
  final ImageUrl? episodeThumbnail;
  final String category; // sub/dub — kept for re-resolution + offline history
  final String quality; // requested quality label (e.g. '1080p' / 'best')
  final DownloadStatus status;
  final double progress; // 0..1
  final int bytesTotal; // expected file size in bytes (0 when unknown)

  /// Measured partial bytes left on disk when this download was
  /// canceled (progress × expected total at cancel time). Cancel
  /// resets [progress] to 0, which used to erase the only size
  /// signal and read as unknown-size to the smart budget gate
  /// forever; this keeps the measured figure. 0 = unmeasured
  /// (HLS/torrent with no known total), never "free". Cleared
  /// when the download (re)starts or completes.
  final int partialBytes;
  final String? filePath; // final shared-storage path once complete

  /// File left behind by the download this one replaced, deleted once this one
  /// lands. Persisted rather than held in memory: a re-download killed halfway
  /// would otherwise forget the old file and strand it for good, which is the
  /// leak this whole thing exists to stop.
  final String? supersededPath;
  final String? error;
  final List<OfflineSubtitle> subtitles; // soft-sub files saved for offline use
  final MalId? malId; // anime MAL id → AniList auto-scrobble on offline playback
  // Downloaded via the torrent engine rather than background_downloader.
  final bool isTorrent;
  // Downloaded via the HLS foreground-service isolate rather than
  // background_downloader. Persisted so the Live Activity stale window
  // can be honest about which transfers iOS may suspend (ronde 72).
  final bool isHls;
  final int createdAt;

  // ── Smart downloads (ronde 68), additive ────────────────────────────────
  // Records saved before these fields existed read back as manual /
  // unpinned / no profile, so they can never be auto-evicted.
  final DownloadOrigin origin;

  /// Owning profile when [origin] is smart; null for manual/legacy.
  final ProfileId? profileId;

  /// Pinned by the user: smart eviction never touches a pinned item.
  final bool pinned;

  /// Automatic smart retry bookkeeping (bounded, with backoff).
  final int smartAttempts;
  final int? nextRetryAtMs;

  /// When the smart planner first observed this episode inferred-finished.
  final int? finishedObservedAtMs;

  /// Ditunda kebijakan metered/Wi-Fi (B8): record antre, mesin belum
  /// mulai, lanjut otomatis saat jaringan mengizinkan. Bukan pause
  /// pengguna — pause tetap tidak pernah auto-resume.
  final bool deferredMetered;

  /// Prioritas antrean tunggu (UX6): kecil = lebih awal, diseret
  /// pengguna di Pusat Unduhan. Null = legacy/belum pernah
  /// diurutkan, antre menurut waktu dibuat sesudah yang berprioritas.
  final int? queuePriority;

  bool get isActive =>
      status == DownloadStatus.queued ||
      status == DownloadStatus.resolving ||
      status == DownloadStatus.downloading ||
      status == DownloadStatus.paused;

  DownloadRecord copyWith({
    DownloadStatus? status,
    double? progress,
    int? bytesTotal,
    int? partialBytes,
    String? Function()? filePath,
    String? Function()? supersededPath,
    String? Function()? error,
    List<OfflineSubtitle>? subtitles,
    bool? isTorrent,
    bool? isHls,
    DownloadOrigin? origin,
    ProfileId? Function()? profileId,
    bool? pinned,
    int? smartAttempts,
    int? Function()? nextRetryAtMs,
    int? Function()? finishedObservedAtMs,
    bool? deferredMetered,
    int? Function()? queuePriority,
  }) => DownloadRecord(
    id: id,
    sourceId: sourceId,
    showId: showId,
    showTitle: showTitle,
    cover: cover,
    coverHeaders: coverHeaders,
    showUrl: showUrl,
    episodeId: episodeId,
    episodeUrl: episodeUrl,
    episodeNumber: episodeNumber,
    episodeSeason: episodeSeason,
    episodeTitle: episodeTitle,
    episodeThumbnail: episodeThumbnail,
    category: category,
    quality: quality,
    status: status ?? this.status,
    progress: progress ?? this.progress,
    bytesTotal: bytesTotal ?? this.bytesTotal,
    partialBytes:
        partialBytes ??
        (status == DownloadStatus.queued ||
                status == DownloadStatus.resolving ||
                status == DownloadStatus.downloading ||
                status == DownloadStatus.finalizing ||
                status == DownloadStatus.done
            ? 0
            : this.partialBytes),
    filePath: filePath != null ? filePath() : this.filePath,
    supersededPath: supersededPath != null
        ? supersededPath()
        : this.supersededPath,
    error: error != null ? error() : this.error,
    subtitles: subtitles ?? this.subtitles,
    malId: malId,
    isTorrent: isTorrent ?? this.isTorrent,
    isHls: isHls ?? this.isHls,
    createdAt: createdAt,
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
    queuePriority: queuePriority != null ? queuePriority() : this.queuePriority,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'sourceId': sourceId,
    'showId': showId,
    'showTitle': showTitle,
    'cover': cover,
    'coverHeaders': coverHeaders,
    'showUrl': showUrl,
    'episodeId': episodeId,
    'episodeUrl': episodeUrl,
    'episodeNumber': episodeNumber,
    'episodeSeason': episodeSeason,
    'episodeTitle': episodeTitle,
    'episodeThumbnail': episodeThumbnail,
    'category': category,
    'quality': quality,
    'status': status.name,
    'progress': progress,
    'bytesTotal': bytesTotal,
    'partialBytes': partialBytes,
    'filePath': filePath,
    'supersededPath': supersededPath,
    'error': error,
    'subtitles': subtitles.map((s) => s.toMap()).toList(),
    'malId': malId,
    'isTorrent': isTorrent,
    'isHls': isHls,
    'createdAt': createdAt,
    'origin': origin.name,
    'profileId': profileId,
    'pinned': pinned,
    'smartAttempts': smartAttempts,
    'nextRetryAtMs': nextRetryAtMs,
    'finishedObservedAtMs': finishedObservedAtMs,
    'deferredMetered': deferredMetered,
    'queuePriority': queuePriority,
  };

  factory DownloadRecord.fromMap(Map raw) {
    final m = Map<String, dynamic>.from(raw);
    return DownloadRecord(
      id: EntityId(m['id'] as String),
      sourceId: SourceId(m['sourceId'] as String? ?? ''),
      showId: ShowId(m['showId'] as String? ?? ''),
      showTitle: m['showTitle'] as String? ?? '',
      cover: ImageUrl.fromNullable(m['cover'] as String?),
      coverHeaders: (m['coverHeaders'] as Map?)?.map(
        (k, v) => MapEntry('$k', '$v'),
      ),
      showUrl: ShowUrl(m['showUrl'] as String? ?? ''),
      episodeId: EpisodeId(m['episodeId'] as String? ?? ''),
      episodeUrl: EpisodeUrl(m['episodeUrl'] as String? ?? ''),
      episodeNumber: (m['episodeNumber'] as num?)?.toDouble(),
      episodeSeason: (m['episodeSeason'] as num?)?.toInt(),
      episodeTitle: m['episodeTitle'] as String? ?? '',
      episodeThumbnail: ImageUrl.fromNullable(m['episodeThumbnail'] as String?),
      category: m['category'] as String? ?? 'sub',
      quality: m['quality'] as String? ?? 'best',
      status: _statusFromName(m['status'] as String?),
      progress: (m['progress'] as num?)?.toDouble() ?? 0,
      bytesTotal: (m['bytesTotal'] as num?)?.toInt() ?? 0,
      partialBytes: (m['partialBytes'] as num?)?.toInt() ?? 0,
      filePath: m['filePath'] as String?,
      supersededPath: m['supersededPath'] as String?,
      error: m['error'] as String?,
      subtitles: ((m['subtitles'] as List?) ?? const [])
          .whereType<Map>()
          .map(OfflineSubtitle.fromMap)
          .where((s) => s.path.isNotEmpty)
          .toList(),
      malId: MalId.fromNullable((m['malId'] as num?)?.toInt()),
      isTorrent: (m['isTorrent'] as bool?) ?? false,
      isHls: m['isHls'] == true,
      createdAt: (m['createdAt'] as num?)?.toInt() ?? 0,
      origin: DownloadOrigin.fromName(m['origin'] as String?),
      profileId: ProfileId.fromNullable(m['profileId'] as String?),
      pinned: m['pinned'] == true,
      smartAttempts: (m['smartAttempts'] as num?)?.toInt() ?? 0,
      nextRetryAtMs: (m['nextRetryAtMs'] as num?)?.toInt(),
      finishedObservedAtMs: (m['finishedObservedAtMs'] as num?)?.toInt(),
      deferredMetered: m['deferredMetered'] == true,
      queuePriority: (m['queuePriority'] as num?)?.toInt(),
    );
  }
}
