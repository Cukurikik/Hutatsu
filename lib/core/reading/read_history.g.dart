// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'read_history.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ReadEntry _$ReadEntryFromJson(Map<String, dynamic> json) => ReadEntry(
  sourceId: json['sourceId'] as SourceId,
  showId: json['showId'] as ShowId,
  showUrl: json['showUrl'] as ShowUrl?,
  title: json['title'] as String? ?? '',
  cover: json['cover'] as ImageUrl?,
  chapterId: _chapterIdFromJson(json['chapterId'] as String?),
  chapterNumber: (json['chapterNumber'] as num?)?.toDouble(),
  chapterUrl: _chapterUrlFromJson(json['chapterUrl'] as String?),
  pos: (json['pos'] as num?)?.toInt() ?? 0,
  total: (json['total'] as num?)?.toInt() ?? 0,
  updatedMs: (json['updatedMs'] as num?)?.toInt() ?? 0,
  type: readEntryTypeFromName(json['type'] as String?),
);
