// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'chapter_download.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Map<String, dynamic> _$ChapterDownloadToJson(ChapterDownload instance) =>
    <String, dynamic>{
      'id': instance.id,
      'sourceId': instance.sourceId,
      'showId': instance.showId,
      'showTitle': instance.showTitle,
      'cover': instance.cover,
      'thumbnail': instance.thumbnail,
      'chapterId': instance.chapterId,
      'chapterUrl': instance.chapterUrl,
      'chapterTitle': instance.chapterTitle,
      'mode': _$ContentModeEnumMap[instance.mode]!,
      'status': _$ChapterDownloadStatusEnumMap[instance.status]!,
      'pageCount': instance.pageCount,
      'pagesDone': instance.pagesDone,
      'bytes': instance.bytes,
      'error': instance.error,
      'createdAt': instance.createdAt,
      'pagePaths': instance.pagePaths,
      'textPath': instance.textPath,
      'number': instance.number,
      'archivePath': instance.archivePath,
      'origin': _$DownloadOriginEnumMap[instance.origin]!,
      'profileId': instance.profileId,
      'pinned': instance.pinned,
      'smartAttempts': instance.smartAttempts,
      'nextRetryAtMs': instance.nextRetryAtMs,
      'finishedObservedAtMs': instance.finishedObservedAtMs,
    };

const _$ContentModeEnumMap = {
  ContentMode.anime: 'anime',
  ContentMode.manga: 'manga',
  ContentMode.novel: 'novel',
};

const _$ChapterDownloadStatusEnumMap = {
  ChapterDownloadStatus.queued: 'queued',
  ChapterDownloadStatus.downloading: 'downloading',
  ChapterDownloadStatus.done: 'done',
  ChapterDownloadStatus.failed: 'failed',
};

const _$DownloadOriginEnumMap = {
  DownloadOrigin.manual: 'manual',
  DownloadOrigin.smart: 'smart',
};
